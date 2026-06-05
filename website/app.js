/* ═══════════════════════════════════════════════════════════════════════
   Kerf — landing page client behavior

   Three responsibilities only:
     1. Bilingual toggle (zh ⇄ en) with localStorage persistence
     2. Scroll-stagger reveals via IntersectionObserver
     3. Active-section nav highlight (best-effort)

   No build step, no framework. Plain ES2017+ with light progressive
   enhancement.
   ═══════════════════════════════════════════════════════════════════════ */

(function () {
    "use strict";

    const STORAGE_KEY = "kerf.lang";
    const SUPPORTED = ["zh", "en"];
    const root = document.documentElement;

    // ──────────────────────────────────────────────────────────────────
    // 1. Language
    //
    // Two element shapes coexist:
    //   • Single-language placeholders (only data-en *or* only data-zh) —
    //     hidden by CSS based on html[data-lang]. JS leaves these alone.
    //   • Dual-language nodes (both data-en *and* data-zh) — JS rewrites
    //     textContent on every switch. We cache the initial textContent
    //     so we never lose pre-rendered HTML on first paint.
    // ──────────────────────────────────────────────────────────────────

    const dualLangNodes = Array.from(
        document.querySelectorAll("[data-en][data-zh]")
    );

    function applyLanguage(lang) {
        if (!SUPPORTED.includes(lang)) lang = "zh";
        root.setAttribute("data-lang", lang);
        root.setAttribute("lang", lang === "zh" ? "zh-Hans" : "en");

        // Swap textContent for dual nodes.
        for (const el of dualLangNodes) {
            const txt = el.getAttribute(lang === "zh" ? "data-zh" : "data-en");
            if (txt != null) el.textContent = txt;
        }

        // Update toggle button states.
        for (const btn of document.querySelectorAll("[data-lang-set]")) {
            const isActive = btn.getAttribute("data-lang-set") === lang;
            btn.classList.toggle("is-active", isActive);
            btn.setAttribute("aria-pressed", String(isActive));
        }

        // Update title bar.
        document.title =
            lang === "zh"
                ? "Kerf — 任意 App、任意输入框，一个快捷键润色当前文本"
                : "Kerf — Polish any text in any app, with one keystroke";

        try { localStorage.setItem(STORAGE_KEY, lang); } catch (_) {}
    }

    // Wire up toggle buttons.
    for (const btn of document.querySelectorAll("[data-lang-set]")) {
        btn.addEventListener("click", () => {
            applyLanguage(btn.getAttribute("data-lang-set"));
        });
    }

    // Initial language: localStorage > browser preference > default zh.
    let initialLang = "zh";
    try {
        const stored = localStorage.getItem(STORAGE_KEY);
        if (stored && SUPPORTED.includes(stored)) {
            initialLang = stored;
        } else {
            const browser = (navigator.language || "").toLowerCase();
            if (browser.startsWith("en")) initialLang = "en";
        }
    } catch (_) {}
    applyLanguage(initialLang);

    // ──────────────────────────────────────────────────────────────────
    // 2. Stagger reveals
    //
    // Anything with [data-stagger] starts opacity:0 + translateY (CSS),
    // then we add `is-in` when it enters viewport. CSS handles motion.
    // Each element animates on its own — no parent-group staggering, since
    // the cards are wide enough that they reveal at distinguishably
    // different scroll positions anyway.
    // ──────────────────────────────────────────────────────────────────

    const prefersReducedMotion =
        window.matchMedia &&
        window.matchMedia("(prefers-reduced-motion: reduce)").matches;

    const staggerNodes = document.querySelectorAll("[data-stagger]");

    if (prefersReducedMotion) {
        // Skip the choreography entirely.
        staggerNodes.forEach((el) => el.classList.add("is-in"));
    } else if ("IntersectionObserver" in window) {
        const io = new IntersectionObserver(
            (entries) => {
                for (const e of entries) {
                    if (e.isIntersecting) {
                        e.target.classList.add("is-in");
                        io.unobserve(e.target);
                    }
                }
            },
            {
                rootMargin: "0px 0px -8% 0px",
                threshold: 0.12,
            }
        );
        staggerNodes.forEach((el) => io.observe(el));
    } else {
        // No IO support — just reveal everything.
        staggerNodes.forEach((el) => el.classList.add("is-in"));
    }

    // ──────────────────────────────────────────────────────────────────
    // 3. Smooth-scroll offset for sticky nav
    //
    // CSS handles scroll-behavior: smooth, but the sticky nav (64px)
    // covers the top of anchored sections. We add the offset via
    // scroll-margin-top in CSS too, but JS catches edge cases where the
    // browser doesn't honor it (older Safari).
    // ──────────────────────────────────────────────────────────────────

    document.querySelectorAll('a[href^="#"]').forEach((a) => {
        a.addEventListener("click", (e) => {
            const id = a.getAttribute("href").slice(1);
            if (!id) return;
            const target = document.getElementById(id);
            if (!target) return;
            e.preventDefault();
            const navHeight = 64;
            const y =
                target.getBoundingClientRect().top + window.pageYOffset - navHeight - 8;
            window.scrollTo({ top: y, behavior: prefersReducedMotion ? "auto" : "smooth" });
        });
    });
})();
