#!/usr/bin/env python3
"""Write the site's icons and social preview images, drawn from the brand icon.

Writes into public/:
  favicon.svg           the app icon (rounded square) as SVG: the icon browsers use
  favicon.ico           16 and 32 px, drawn with Pillow, for older browsers and feed readers
  apple-touch-icon.png  180 x 180, square and opaque: iOS rounds the corners itself
  og.png, og-en.png     1200 x 630 social previews with no text: the jade gradient, the white
                        glyph on the left and the home screen (pt-PT, English) in a phone frame

    python3 tools/make_icons.py             # everything
    python3 tools/make_icons.py --og-only   # only og.png and og-en.png (after a new home screen)

Needs Pillow with WebP support (the Mac's python3 has it). Run it again when the icon changes,
or after export_screens.py when the home screenshots change.
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

try:
    from PIL import Image, ImageDraw, ImageFilter
except ImportError:  # pragma: no cover
    sys.exit("make_icons.py needs Pillow (python3 -m pip install Pillow).")

SITE = Path(__file__).resolve().parent.parent
PUBLIC = SITE / "public"
SCREENS = PUBLIC / "img" / "screens"
TOUCH_RENDER = SITE.parent / "design" / "directions" / "A" / "renders" / "A-icon-default-180.png"

# The brand icon on its 1024 grid (site/design/brief.md).
STOPS = ((0.0, (0x14, 0xB8, 0x8E)), (0.55, (0x00, 0xA6, 0x7E)), (1.0, (0x00, 0x98, 0x73)))
CORNER = 230
CENTER, RADIUS = (520, 478), 258        # both arcs lie on this circle
THIN_WIDTH, THIN_OPACITY = 30, 0.62     # the upper half, (262, 478) -> (778, 478)
THICK_WIDTH = 134                       # (737.2, 617.2) -> (262, 478), clockwise through the bottom
THICK_START = math.degrees(math.atan2(617.2 - 478, 737.2 - 520))  # about 32.7 degrees
DOT_CENTER, DOT_RADIUS = (778, 478), 46
GLYPH_BOX = (195, 205, 824, 803)        # the glyph's bounds on the grid, to place it

ICON_SVG = (
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024">'
    '<defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="1">'
    '<stop offset="0" stop-color="#14B88E"/><stop offset="0.55" stop-color="#00A67E"/>'
    '<stop offset="1" stop-color="#009873"/></linearGradient></defs>'
    '<rect width="1024" height="1024" rx="230" fill="url(#g)"/>'
    '<path d="M 262 478 A 258 258 0 0 1 778 478" fill="none" stroke="#FFFFFF" '
    'stroke-opacity="0.62" stroke-width="30" stroke-linecap="round"/>'
    '<path d="M 737.2 617.2 A 258 258 0 0 1 262 478" fill="none" stroke="#FFFFFF" '
    'stroke-width="134" stroke-linecap="round"/>'
    '<circle cx="778" cy="478" r="46" fill="#FFFFFF"/>'
    "</svg>\n"
)

OG_SIZE = (1200, 630)
FRAME = (0x0B, 0x0B, 0x0C)              # the near-black phone frame of the brief


def gradient(size: tuple[int, int]) -> Image.Image:
    """The brand's vertical jade gradient, top to bottom."""
    width, height = size
    column = Image.new("RGB", (1, height))
    column.putdata([_mix((y + 0.5) / height) for y in range(height)])
    return column.resize((width, height), Image.Resampling.NEAREST)


def _mix(t: float) -> tuple[int, int, int]:
    for (t0, c0), (t1, c1) in zip(STOPS, STOPS[1:]):
        if t <= t1:
            f = (t - t0) / (t1 - t0)
            return tuple(round(a + (b - a) * f) for a, b in zip(c0, c1))  # type: ignore[return-value]
    return STOPS[-1][1]


def _circle(cx: float, cy: float, r: float) -> tuple[float, float, float, float]:
    return (cx - r, cy - r, cx + r, cy + r)


def _stroke(draw: ImageDraw.ImageDraw, k: float, start: float, end: float, width: float) -> None:
    """An arc of the glyph's circle with round caps, from start to end degrees (clockwise from
    3 o'clock, as in Pillow and in the SVG's sweep flag 1)."""
    cx, cy, r, w = CENTER[0] * k, CENTER[1] * k, RADIUS * k, width * k
    draw.arc(_circle(cx, cy, r + w / 2), start, end, fill=255, width=max(1, round(w)))
    for angle in (math.radians(start), math.radians(end)):
        draw.ellipse(_circle(cx + r * math.cos(angle), cy + r * math.sin(angle), w / 2), fill=255)


def glyph(px: int, supersample: int = 4) -> Image.Image:
    """The white glyph on a transparent px x px square (the 1024 grid scaled to px)."""
    big = px * supersample
    k = big / 1024
    thin, solid = Image.new("L", (big, big), 0), Image.new("L", (big, big), 0)
    _stroke(ImageDraw.Draw(thin), k, 180, 360, THIN_WIDTH)
    draw = ImageDraw.Draw(solid)
    _stroke(draw, k, THICK_START, 180, THICK_WIDTH)
    draw.ellipse(_circle(DOT_CENTER[0] * k, DOT_CENTER[1] * k, DOT_RADIUS * k), fill=255)
    layer = Image.new("RGBA", (big, big), (255, 255, 255, 0))
    layer.putalpha(thin.point(lambda v: round(v * THIN_OPACITY)))
    top = Image.new("RGBA", (big, big), (255, 255, 255, 0))
    top.putalpha(solid)
    layer.alpha_composite(top)  # the SVG paints the thin arc first, then the rest over it
    return layer if supersample == 1 else layer.resize((px, px), Image.Resampling.LANCZOS)


def icon(px: int, rounded: bool = True) -> Image.Image:
    """The app icon at px x px: the gradient square (rounded as in the SVG, or not) and the glyph,
    drawn large and scaled down once, so the small sizes stay smooth."""
    big = px * max(4, 1024 // px)
    out = gradient((big, big)).convert("RGBA")
    out.alpha_composite(glyph(big, supersample=1))
    if rounded:
        mask = Image.new("L", (big, big), 0)
        ImageDraw.Draw(mask).rounded_rectangle((0, 0, big - 1, big - 1),
                                               radius=CORNER * big / 1024, fill=255)
        out.putalpha(mask)
    return out.resize((px, px), Image.Resampling.LANCZOS)


def rounded_mask(size: tuple[int, int], radius: float, supersample: int = 4) -> Image.Image:
    """An anti-aliased rounded-rectangle mask."""
    w, h = size
    big = Image.new("L", (w * supersample, h * supersample), 0)
    ImageDraw.Draw(big).rounded_rectangle((0, 0, w * supersample - 1, h * supersample - 1),
                                          radius=radius * supersample, fill=255)
    return big.resize(size, Image.Resampling.LANCZOS)


def apple_touch_icon() -> tuple[Image.Image, str]:
    """180 x 180 and opaque: the brand render when it is square and opaque, else drawn."""
    try:
        with Image.open(TOUCH_RENDER) as im:
            rgba = im.convert("RGBA")
    except OSError:
        rgba = None
    if rgba and rgba.width == rgba.height >= 180 and rgba.getchannel("A").getextrema() == (255, 255):
        out = rgba.convert("RGB")
        if out.size != (180, 180):
            out = out.resize((180, 180), Image.Resampling.LANCZOS)
        return out, f"copied from {TOUCH_RENDER.relative_to(SITE.parent)}"
    return icon(180, rounded=False).convert("RGB"), "drawn"


def phone(screen: Path, width: int) -> tuple[Image.Image, Image.Image]:
    """The screenshot in a near-black rounded phone frame: (RGBA image, frame mask)."""
    with Image.open(screen) as shot:
        shot = shot.convert("RGB")
    pad = round(width * 0.03)
    inner_w = width - 2 * pad
    inner_h = round(shot.height * inner_w / shot.width)
    radius = width * 0.17
    mask = rounded_mask((width, inner_h + 2 * pad), radius)
    out = Image.new("RGBA", mask.size, FRAME + (0,))
    out.putalpha(mask)
    inner = shot.resize((inner_w, inner_h), Image.Resampling.LANCZOS).convert("RGBA")
    inner.putalpha(rounded_mask(inner.size, radius - pad))
    out.alpha_composite(inner, (pad, pad))
    # The Dynamic Island, where the device has it (the status bar leaves room for it).
    island_w, island_h = round(inner_w * 0.31), round(inner_w * 0.092)
    island = Image.new("RGBA", (island_w, island_h), FRAME + (0,))
    island.putalpha(rounded_mask((island_w, island_h), island_h / 2))
    out.alpha_composite(island, ((width - island_w) // 2, pad + round(inner_w * 0.027)))
    return out, mask


def og_image(screen: Path) -> Image.Image:
    """1200 x 630 without text: gradient, the glyph on the left, the phone cropped at the bottom."""
    width, height = OG_SIZE
    canvas = gradient(OG_SIZE).convert("RGBA")

    glyph_height = 296
    grid = round(glyph_height * 1024 / (GLYPH_BOX[3] - GLYPH_BOX[1]))
    k = grid / 1024
    gx = round(width * 0.27 - (GLYPH_BOX[0] + GLYPH_BOX[2]) / 2 * k)
    gy = round(height / 2 - (GLYPH_BOX[1] + GLYPH_BOX[3]) / 2 * k)
    canvas.alpha_composite(glyph(grid), (gx, gy))

    device, mask = phone(screen, width=336)
    # py puts the bottom edge of the canvas in the cream gap under the forecast card, so the
    # bills list below it («Próximas contas») stays out of the picture: the site does not
    # advertise bills. Check it again whenever the home screenshot changes.
    px, py = round(width * 0.72 - device.width / 2), 214
    shadow = Image.new("L", OG_SIZE, 0)
    shadow.paste(mask.point(lambda v: round(v * 0.42)), (px, py + 22))
    shade = Image.new("RGBA", OG_SIZE, (0, 46, 34, 0))
    shade.putalpha(shadow.filter(ImageFilter.GaussianBlur(30)))
    canvas.alpha_composite(shade)
    layer = Image.new("RGBA", OG_SIZE, (0, 0, 0, 0))
    layer.paste(device, (px, py))  # the canvas crops the phone at the bottom edge
    canvas.alpha_composite(layer)
    return canvas.convert("RGB")


def main(argv: list[str] | None = None) -> int:
    og_only = "--og-only" in (sys.argv[1:] if argv is None else argv)
    PUBLIC.mkdir(exist_ok=True)
    written: list[str] = []

    if not og_only:
        (PUBLIC / "favicon.svg").write_text(ICON_SVG, encoding="utf-8")
        written.append("favicon.svg")

        icon(32).save(PUBLIC / "favicon.ico", format="ICO", sizes=[(16, 16), (32, 32)],
                      append_images=[icon(16)])
        written.append("favicon.ico (16, 32 px)")

        touch, how = apple_touch_icon()
        touch.save(PUBLIC / "apple-touch-icon.png", optimize=True)
        written.append(f"apple-touch-icon.png ({how})")

    for name, lang in (("og.png", "pt"), ("og-en.png", "en")):
        screen = SCREENS / lang / "home.webp"
        if not screen.is_file():
            print(f"missing {screen.relative_to(SITE)}: run tools/export_screens.py first",
                  file=sys.stderr)
            return 1
        og_image(screen).save(PUBLIC / name, optimize=True)
        written.append(f"{name} (from img/screens/{lang}/home.webp)")

    for entry in written:
        path = PUBLIC / entry.split(" ")[0]
        print(f"  {entry:<62} {path.stat().st_size / 1024:6.1f} KB")
    print(f"Wrote {len(written)} files to {PUBLIC.relative_to(SITE)}/.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
