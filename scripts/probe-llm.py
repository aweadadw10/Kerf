#!/usr/bin/env python3
"""
probe-llm.py — Time an OpenAI-compatible chat completion end-to-end.

Designed to help you (or anyone helping diagnose Kerf latency) tell the
difference between Kerf-side overhead and provider-side slowness:

  - Reads the API key out of macOS Keychain by default (the same item
    Kerf uses, `com.kerf.app / provider.apiKey`), or takes `--key`.
  - Hits the same `/chat/completions` endpoint Kerf does.
  - Measures separately: connect, time-to-first-byte (TTFB), total.
  - Sends the same `disable_thinking` triple Kerf sends, with a flag to
    turn it off so you can compare both behaviors.
  - Runs N iterations and prints min / median / max — single-shot
    timing on a cold connection lies; this gives you the real story.

Stdlib only — no `pip install` required.

Examples
--------
    # Default: 3 runs against your current Kerf config, with the same
    # disable-thinking flags Kerf sends.
    ./scripts/probe-llm.py

    # Turn off the disable flags to compare apples-to-apples.
    ./scripts/probe-llm.py --no-disable-thinking

    # Use a different model / base URL.
    ./scripts/probe-llm.py \\
        --base-url https://api.deepseek.com/v1 \\
        --model deepseek-chat

    # 10 runs, custom text.
    ./scripts/probe-llm.py -n 10 --text "今天会议改到三点"

    # Explicit API key (no Keychain lookup).
    ./scripts/probe-llm.py --key sk-...
"""

from __future__ import annotations

import argparse
import json
import statistics
import subprocess
import sys
import time
import urllib.error
import urllib.request
from typing import Any


# ─────────────────────────────────────────────────────────────────────
# Defaults match Kerf's persisted ProviderConfig
# ─────────────────────────────────────────────────────────────────────

DEFAULT_BASE_URL = "https://api.openai.com/v1"
DEFAULT_MODEL = "gpt-4o-mini"
DEFAULT_TEMPERATURE = 0.3
DEFAULT_INPUT = "哦今天会议改到三点"

# Kerf's actual system + scene preamble would be ~1.4 KB. We mirror its
# structure (role, rules, USER_INPUT tags) so the probe latency tracks
# real polish latency. Trim or replace if you want to isolate variables.
KERF_SYSTEM = """你是 Kerf 文本润色助手。用户在任意输入框打字后按全局快捷键触发你；
你的任务是把那段文字按场景指令整理，让结果可以直接发送、提交或保存。

# 通用规则
1. 贴近原文：措辞优先用原句字面词；只修正与整理，不重写、不扩写。
2. 保留视角：原文是"我"就用"我"。
3. 保留事实：不添加用户没写过的事实、字段、承诺、数字。
4. 匹配原文语言：原文中文就输出中文。

# 禁止事项
1. 不输出修改说明、原文对比、自我解释。
2. 不输出原文。
3. 不加代码围栏、markdown 元注释。
4. 不加铺垫语（"以下是润色后的版本"、"经过优化"）。
5. 不加 AI 自评（"综合来看"、"经过分析"）。

直接输出最终文本正文。
"""

KERF_SCENE = """# 任务：日常润色

在保留原意、语气、表达习惯的前提下，把以下文本整理成自然顺畅的中文。
**输出长度必须贴近原文字数（± 20% 以内）。润色 ≠ 扩写。**

────────────────────────────────────────
请按上面的任务说明，**只处理** <USER_INPUT> 标签内的文本本身。
"""


# ─────────────────────────────────────────────────────────────────────
# Keychain
# ─────────────────────────────────────────────────────────────────────

def read_keychain_key() -> str | None:
    """Fetch the API key Kerf stored in macOS Keychain (best-effort)."""
    try:
        out = subprocess.check_output(
            ["security", "find-generic-password",
             "-s", "com.kerf.app",
             "-a", "provider.apiKey",
             "-w"],
            stderr=subprocess.DEVNULL,
            text=True,
        )
        return out.strip() or None
    except subprocess.CalledProcessError:
        return None


# ─────────────────────────────────────────────────────────────────────
# Request
# ─────────────────────────────────────────────────────────────────────

def build_body(
    model: str,
    system: str,
    user: str,
    temperature: float,
    disable_thinking: bool,
) -> dict[str, Any]:
    body: dict[str, Any] = {
        "model": model,
        "messages": [
            {"role": "system", "content": system},
            {"role": "user", "content": user},
        ],
        "temperature": temperature,
        "stream": False,
    }
    if disable_thinking:
        # Three families of vendors, three flag names. Lenient OpenAI-
        # compatible servers ignore unknown fields; strict ones may
        # reject — pass `--no-disable-thinking` to find out.
        body["reasoning_effort"] = "low"
        body["enable_thinking"] = False
        body["thinking"] = {"type": "disabled"}
    return body


def call_once(
    base_url: str,
    api_key: str,
    body: dict[str, Any],
    timeout: float,
) -> tuple[dict[str, Any], dict[str, float]]:
    """One round-trip. Returns (response_json, timings_dict)."""
    url = base_url.rstrip("/") + "/chat/completions"
    data = json.dumps(body).encode()
    req = urllib.request.Request(
        url,
        data=data,
        headers={
            "Content-Type": "application/json",
            "Authorization": f"Bearer {api_key}",
        },
        method="POST",
    )

    t0 = time.perf_counter()
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            t_first = time.perf_counter()  # headers received
            raw = resp.read()
            t_done = time.perf_counter()
    except urllib.error.HTTPError as e:
        raise RuntimeError(f"HTTP {e.code}: {e.read().decode('utf-8', 'replace')[:300]}")
    except urllib.error.URLError as e:
        raise RuntimeError(f"URL error: {e.reason}")

    try:
        parsed = json.loads(raw)
    except json.JSONDecodeError as e:
        raise RuntimeError(f"Bad JSON: {e}; body preview: {raw[:300]!r}")

    return parsed, {
        "ttfb_ms":  (t_first - t0) * 1000,
        "total_ms": (t_done  - t0) * 1000,
        "bytes":     float(len(raw)),
    }


# ─────────────────────────────────────────────────────────────────────
# Main
# ─────────────────────────────────────────────────────────────────────

def main() -> int:
    p = argparse.ArgumentParser(
        description="Probe an OpenAI-compatible endpoint, time the round trip.",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=__doc__.split("Examples")[1] if "Examples" in __doc__ else "",
    )
    p.add_argument("--base-url", default=DEFAULT_BASE_URL,
                   help=f"endpoint root (default: {DEFAULT_BASE_URL})")
    p.add_argument("--model", default=DEFAULT_MODEL,
                   help=f"model id (default: {DEFAULT_MODEL})")
    p.add_argument("--temperature", type=float, default=DEFAULT_TEMPERATURE,
                   help=f"sampling temperature (default: {DEFAULT_TEMPERATURE})")
    p.add_argument("--text", default=DEFAULT_INPUT,
                   help="content to send as the user input")
    p.add_argument("-n", "--runs", type=int, default=3,
                   help="how many times to repeat the call (default: 3)")
    p.add_argument("--timeout", type=float, default=120.0,
                   help="per-request timeout in seconds (default: 120)")
    p.add_argument("--key", default=None,
                   help="API key (falls back to Keychain item com.kerf.app/provider.apiKey)")
    p.add_argument("--no-disable-thinking", dest="disable_thinking",
                   action="store_false", default=True,
                   help="omit the disable-thinking flags (compare to default)")
    p.add_argument("--minimal", action="store_true",
                   help="skip Kerf's system/scene preamble — bare user message only")
    args = p.parse_args()

    api_key = args.key or read_keychain_key()
    if not api_key:
        print("❌ No API key (pass --key or store one in Keychain at "
              "com.kerf.app/provider.apiKey).", file=sys.stderr)
        return 1

    if args.minimal:
        system = ""
        user = args.text
    else:
        system = KERF_SYSTEM
        user = (
            KERF_SCENE
            + "\n<USER_INPUT>\n" + args.text + "\n</USER_INPUT>"
        )

    body_template = build_body(
        model=args.model,
        system=system,
        user=user,
        temperature=args.temperature,
        disable_thinking=args.disable_thinking,
    )

    print(f"▶ Endpoint        : {args.base_url}")
    print(f"▶ Model           : {args.model}")
    print(f"▶ Input text      : {args.text!r}  ({len(args.text)} chars)")
    print(f"▶ System prompt   : {len(system)} chars"
          + ("  (skipped — --minimal)" if args.minimal else ""))
    print(f"▶ User prompt     : {len(user)} chars")
    print(f"▶ Disable thinking: {args.disable_thinking}"
          + ("  → reasoning_effort=low, enable_thinking=false, thinking.type=disabled"
             if args.disable_thinking else "  (flags omitted)"))
    print(f"▶ Runs            : {args.runs}")
    print()

    timings: list[dict[str, float]] = []
    for i in range(1, args.runs + 1):
        try:
            resp, t = call_once(args.base_url, api_key, body_template, args.timeout)
        except RuntimeError as e:
            print(f"  run {i}: ❌ {e}")
            continue

        choice = (resp.get("choices") or [{}])[0]
        content = (choice.get("message") or {}).get("content") or ""
        usage = resp.get("usage") or {}
        reasoning_tokens = (usage.get("completion_tokens_details") or {}).get("reasoning_tokens")
        prompt_tokens = usage.get("prompt_tokens")
        completion_tokens = usage.get("completion_tokens")

        timings.append(t)
        out_preview = content.replace("\n", " ")[:80]
        tok_per_sec = (completion_tokens or 0) * 1000.0 / max(t["total_ms"], 1)
        print(
            f"  run {i}: "
            f"ttfb={t['ttfb_ms']/1000:5.2f}s  "
            f"total={t['total_ms']/1000:5.2f}s  "
            f"in={prompt_tokens or '?':>4}  "
            f"out={completion_tokens or '?':>4}  "
            f"reasoning={reasoning_tokens if reasoning_tokens is not None else '?':>3}  "
            f"≈{tok_per_sec:5.1f} tok/s  "
            f"| {out_preview!r}"
        )

    if not timings:
        print("\n(no successful runs)")
        return 1

    print()
    print("=== Summary ===")
    totals = [t["total_ms"] / 1000 for t in timings]
    ttfbs  = [t["ttfb_ms"]  / 1000 for t in timings]
    print(f"  total : min={min(totals):.2f}s  median={statistics.median(totals):.2f}s  max={max(totals):.2f}s")
    print(f"  ttfb  : min={min(ttfbs):.2f}s  median={statistics.median(ttfbs):.2f}s  max={max(ttfbs):.2f}s")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
