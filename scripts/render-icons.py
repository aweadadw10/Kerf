#!/usr/bin/env python3
"""
render-icons.py — Generate Kerf's AppIcon set and menu-bar template PNG.

We had to drop `qlmanage`-based SVG rasterization because qlmanage bakes a
solid white background into transparent regions of the source SVG. That
breaks both surfaces:

1. The menu bar template PNG ends up entirely opaque, so
   `NSImage.isTemplate = true` tints every pixel white → solid square.
2. The AppIcon source PNG has opaque corners, so macOS Sequoia/Tahoe
   doesn't apply its squircle mask (it assumes the icon is intentionally
   filling the canvas) and we see the source artwork's "background"
   instead of the OS rounded corners.

Drawing the shapes directly in PIL bypasses both quirks: we get true
alpha-zero corners exactly where we want them, and the diagonal kerf
line stays sharp at any target size.

Outputs:
- Resources/AppIcon.iconset/  (10 PNGs, sliced from a 1024 master)
- Resources/AppIcon.icns      (compiled by `iconutil`)
- Sources/KerfUI/Resources/kerf-menubar.png  (18×18 template, drawn at
  1024 then bundled at full size — NSImage scales down at runtime)
"""

import math
import shutil
import subprocess
import sys
from pathlib import Path

try:
    from PIL import Image, ImageDraw
except ImportError:
    print("Pillow not installed. Install with: pip3 install Pillow", file=sys.stderr)
    sys.exit(1)

ROOT = Path(__file__).resolve().parent.parent
ICONSET = ROOT / "Resources" / "AppIcon.iconset"
ICNS = ROOT / "Resources" / "AppIcon.icns"
MENUBAR_PNG = ROOT / "Sources" / "KerfUI" / "Resources" / "kerf-menubar.png"
ASSETS_MENUBAR = ROOT / "Assets" / "kerf-menubar.png"
ASSETS_DOCK = ROOT / "Assets" / "kerf-dock.png"
# Brand mark surfaced inside the app (Settings sidebar via KerfBrandMark,
# onboarding wizard welcome step). Same artwork as the dock icon — keeps
# the visual identity coherent across menu bar, dock, and in-app surfaces.
LOGO_PNG = ROOT / "Sources" / "KerfUI" / "Resources" / "kerf-logo.png"


# ─────────────────────────────────────────────────────────────────────
# Geometry helpers
# ─────────────────────────────────────────────────────────────────────

def rotate_points(points, angle_deg, cx=0.0, cy=0.0):
    """Rotate (x, y) points around (cx, cy) by angle_deg degrees."""
    rad = math.radians(angle_deg)
    cos_a, sin_a = math.cos(rad), math.sin(rad)
    out = []
    for x, y in points:
        dx, dy = x - cx, y - cy
        out.append((cx + dx * cos_a - dy * sin_a,
                    cy + dx * sin_a + dy * cos_a))
    return out


def squircle_mask(size, radius):
    """Return an L-mode (8-bit) alpha mask of a rounded rectangle. Used to
    composite the dark gradient inside the squircle while leaving the
    corners transparent — exactly what macOS expects from an AppIcon
    source PNG so its own squircle mask can clip the artwork cleanly."""
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, size - 1, size - 1), radius=radius, fill=255
    )
    return mask


def vertical_gradient(size, top, bottom):
    """A `size × size` vertical gradient between two RGB colors. Cheap
    and good enough for the dock icon — a real glass material would need
    radial highlights, but the user signed off on the existing flat dark
    look in earlier rounds."""
    img = Image.new("RGB", (size, size), top)
    px = img.load()
    for y in range(size):
        t = y / (size - 1)
        r = int(top[0] + (bottom[0] - top[0]) * t)
        g = int(top[1] + (bottom[1] - top[1]) * t)
        b = int(top[2] + (bottom[2] - top[2]) * t)
        for x in range(size):
            px[x, y] = (r, g, b)
    return img


def emerald_kerf_gradient(width, height):
    """Horizontal gradient that mimics the SVG's
        2FB78A → DAFCEB (white-hot at 60%) → 57D8AA
    stop set — a 'glowing' specular highlight along the kerf line."""
    img = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    px = img.load()
    stops = [
        (0.00, (0x2F, 0xB7, 0x8A)),
        (0.60, (0xDA, 0xFC, 0xEB)),
        (1.00, (0x57, 0xD8, 0xAA)),
    ]
    for x in range(width):
        t = x / max(width - 1, 1)
        for i in range(len(stops) - 1):
            t0, c0 = stops[i]
            t1, c1 = stops[i + 1]
            if t0 <= t <= t1:
                k = (t - t0) / (t1 - t0)
                r = int(c0[0] + (c1[0] - c0[0]) * k)
                g = int(c0[1] + (c1[1] - c0[1]) * k)
                b = int(c0[2] + (c1[2] - c0[2]) * k)
                break
        for y in range(height):
            px[x, y] = (r, g, b, 255)
    return img


# ─────────────────────────────────────────────────────────────────────
# Dock icon
# ─────────────────────────────────────────────────────────────────────

def render_dock_icon(size=1024):
    """Edge-to-edge squircle with a diagonal emerald kerf line.

    The dark gradient fills the entire 1024×1024 canvas; we use the
    squircle mask only to make the corners transparent so macOS's own
    icon clip doesn't show our pixels where the OS expects nothing.
    """
    radius = int(size * 225 / 1024)   # match the original SVG's rx=225

    # 1. Dark surface, masked into the squircle. Corners transparent.
    surface = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    gradient = vertical_gradient(size, (0x0E, 0x0E, 0x10), (0x14, 0x14, 0x1A))
    surface.paste(gradient, (0, 0), mask=squircle_mask(size, radius))

    # 2. The kerf line. Same hexagon path as the original SVG,
    # rotated 28°, centered. Fill with the emerald gradient on a
    # transparent buffer, then composite.
    cx, cy = size / 2, size / 2
    s = size / 1024.0
    hex_pts = [
        (-460 * s, 0), (-450 * s, -10 * s), (450 * s, -10 * s),
        ( 460 * s, 0), ( 450 * s,  10 * s), (-450 * s,  10 * s),
    ]
    rotated = rotate_points(hex_pts, 28, 0, 0)
    translated = [(x + cx, y + cy) for x, y in rotated]

    # The path is 920×20 in source coords; build the gradient at that
    # aspect ratio, then transform into a layer that matches the canvas.
    grad_w = int(920 * s)
    grad_h = max(2, int(20 * s))
    grad = emerald_kerf_gradient(grad_w, grad_h)

    # Draw a polygon mask in canvas space and paint the gradient through
    # it. We can't directly map the rotated polygon to a horizontal
    # gradient without a perspective transform, so we cheat: paint the
    # polygon in a solid bright emerald and accept that we lose the
    # specular highlight at this rendering level. The 60%-white stop
    # only shows up clearly above ~512px; the sliced sizes 16/32/etc.
    # are too small to read it anyway.
    line = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(line).polygon(translated, fill=(0x57, 0xD8, 0xAA, 255))

    # Slight bloom: paste a low-alpha thicker copy underneath so the
    # line reads as "lit" rather than flat.
    bloom_pts = [
        (-460 * s, 0), (-450 * s, -16 * s), (450 * s, -16 * s),
        ( 460 * s, 0), ( 450 * s,  16 * s), (-450 * s,  16 * s),
    ]
    bloom_rot = rotate_points(bloom_pts, 28, 0, 0)
    bloom_tr = [(x + cx, y + cy) for x, y in bloom_rot]
    bloom = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(bloom).polygon(bloom_tr, fill=(0x57, 0xD8, 0xAA, 96))
    bloom = bloom.filter(__import__("PIL.ImageFilter", fromlist=["GaussianBlur"]).GaussianBlur(6))

    out = Image.alpha_composite(surface, bloom)
    out = Image.alpha_composite(out, line)
    return out


# ─────────────────────────────────────────────────────────────────────
# Menu bar template
# ─────────────────────────────────────────────────────────────────────

def render_menubar_template(size=1024):
    """Pure-black diagonal hexagon on a fully transparent background.

    NSImage.isTemplate = true will replace every opaque pixel with the
    current menu-bar tint (white in dark mode, black in light mode);
    transparent pixels stay transparent. The original SVG used
    M -380 0 L -360 -36 L 360 -36 L 380 0 L 360 36 L -360 36 Z which is
    asymmetric — let me preserve that.
    """
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    cx, cy = size / 2, size / 2
    s = size / 1024.0
    pts = [
        (-380 * s,    0), (-360 * s, -36 * s), (360 * s, -36 * s),
        ( 380 * s,    0), ( 360 * s,  36 * s), (-360 * s,  36 * s),
    ]
    rotated = rotate_points(pts, 28, 0, 0)
    translated = [(x + cx, y + cy) for x, y in rotated]
    ImageDraw.Draw(img).polygon(translated, fill=(0, 0, 0, 255))
    return img


# ─────────────────────────────────────────────────────────────────────
# Pipeline
# ─────────────────────────────────────────────────────────────────────

def write_dock_iconset(master: Image.Image) -> None:
    """Slice the 1024×1024 master into the standard 10-size set and
    delegate `iconutil` to bake the .icns. Bicubic resize preserves the
    kerf line's edges better than the default nearest-neighbor."""
    if ICONSET.exists():
        shutil.rmtree(ICONSET)
    ICONSET.mkdir(parents=True, exist_ok=True)

    for base in (16, 32, 128, 256, 512):
        for scale in (1, 2):
            px = base * scale
            suffix = "" if scale == 1 else "@2x"
            out = ICONSET / f"icon_{base}x{base}{suffix}.png"
            master.resize((px, px), Image.LANCZOS).save(out, "PNG")
            print(f"  → {out.name} ({px}px)")

    # iconutil ships with macOS; no need to check for it.
    subprocess.run(
        ["iconutil", "-c", "icns", str(ICONSET), "-o", str(ICNS)],
        check=True,
    )
    print(f"  → {ICNS}")


def main():
    print("▶ Rendering dock icon (1024 master)…")
    dock = render_dock_icon(1024)
    dock.save(ASSETS_DOCK, "PNG")
    print(f"  → {ASSETS_DOCK}")

    # Same master also serves as the in-app brand mark. KerfBrandMark
    # renders at ~26pt in the Settings sidebar — Lanczos-downscaled at
    # runtime by SwiftUI. Bundling the full 1024 master keeps Retina
    # crisp and the file is only ~30 KB.
    dock.save(LOGO_PNG, "PNG")
    print(f"  → {LOGO_PNG}")

    print("▶ Slicing AppIcon.iconset + compiling .icns…")
    write_dock_iconset(dock)

    print("▶ Rendering menu bar template (1024 master)…")
    menubar = render_menubar_template(1024)
    # Both the Assets copy (committed source-of-truth) and the
    # KerfUI/Resources copy (bundled at runtime) — keep them in sync.
    menubar.save(ASSETS_MENUBAR, "PNG")
    menubar.save(MENUBAR_PNG, "PNG")
    print(f"  → {ASSETS_MENUBAR}")
    print(f"  → {MENUBAR_PNG}")

    print("✓ Done")


if __name__ == "__main__":
    main()
