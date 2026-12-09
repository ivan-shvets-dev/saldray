#!/usr/bin/env python3
"""Export the app's screenshots as web images for the site.

Two sources:
  --source store (the default since 2 Dec 2026): the App Store captures of build 1.0 (8), with
      the sample person «Anna», in ../../docs/app-store/capturas/<device>/<pt-PT|en>/NN-name.jpg
      (STORE_FILES below maps each site screen to its capture). --device picks the set:
      iPhone-18-Pro (6.3", 1206 x 2622, the default) or iPhone-18-Pro-Max (6.9", 1320 x 2868).
      The default is the 6.3" set because the site's screens were always iPhone 18 Pro captures:
      the crops in public/assets/site.css (the hero cut above «Próximas contas», the tiles'
      --crop) were measured on that geometry. The 6.9" set lays the same screen out smaller, so
      those crops would show more of it; measure them again before switching.
  --source simulator: the older simulator screenshots, ../../app/screenshots/<name>.png (pt-PT)
      and en-<name>.png (English, falling back to the pt-PT one when missing).
Writes  ../public/img/screens/pt/<name>.webp   and   ../public/img/screens/en/<name>.webp

Run it again whenever the screenshots are refreshed, then tools/make_icons.py (the social
images use img/screens/*/home.webp), then check the crops and the alt texts:
    python3 site/tools/export_screens.py [--source store|simulator] [--device iPhone-18-Pro]
                                         [--only home,voice]
--only exports just the named screens (for example only home, after a new 01-home capture).

It needs Pillow with WebP support (the Mac's python3 has it). Without Pillow it falls back to
macOS `sips` and writes JPEG files with the same names but a .jpg extension, which the pages do
not reference: in that case install Pillow or convert by hand.
"""
from __future__ import annotations

import argparse
import shutil
import subprocess
import sys
from pathlib import Path

SITE = Path(__file__).resolve().parent.parent
SHOTS = SITE.parent / "app" / "screenshots"
STORE = SITE.parent / "docs" / "app-store" / "capturas"
DEVICES = ("iPhone-18-Pro", "iPhone-18-Pro-Max")
OUT = SITE / "public" / "img" / "screens"

# The screens the pages use. Keep this list in sync with the HTML (check_site.py verifies it).
# Until 2 Dec 2026 it also had apple-pay-guide, onboarding, onboarding-2 and settings, which no
# page used (they showed «Inês», the name Safeday and the old introduction).
SCREENS = [
    "home",
    "voice",
    "scan",
    "analysis",
    "goals",
    "transactions",
]
# --source store: the capture for each screen, as a path under capturas/ with {device} and
# {lang} (pt-PT or en). The English scan is the Ireland-region alternative («€0.80», «VAT by
# rate»), as the site's English scan always was; the store's own 03 uses the Portugal region.
# «goals» is the store's 06, the Poupanças screen scrolled to the savings plan.
STORE_FILES = {
    "home": "{device}/{lang}/01-home.jpg",
    "voice": "{device}/{lang}/02-voice.jpg",
    "scan": "{device}/{lang}/03-scan.jpg",
    "transactions": "{device}/{lang}/04-transactions.jpg",
    "analysis": "{device}/{lang}/05-analysis.jpg",
    "goals": "{device}/{lang}/06-goals.jpg",
}
STORE_OVERRIDES = {
    ("scan", "en"): "alternativas/{device}/en/03-scan-en_IE.jpg",
}
WIDTH = 720       # 2x a phone frame of about 340 CSS px
QUALITY = 85


def export_pillow(src: Path, dst: Path) -> None:
    from PIL import Image  # noqa: PLC0415

    with Image.open(src) as im:
        im = im.convert("RGB")
        height = round(im.height * WIDTH / im.width)
        im = im.resize((WIDTH, height), Image.Resampling.LANCZOS)
        dst.parent.mkdir(parents=True, exist_ok=True)
        im.save(dst, "WEBP", quality=QUALITY, method=6)


def export_sips(src: Path, dst: Path) -> None:
    dst = dst.with_suffix(".jpg")
    dst.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(
        ["sips", "-s", "format", "jpeg", "-s", "formatOptions", "82", "--resampleWidth", str(WIDTH),
         str(src), "--out", str(dst)],
        check=True, capture_output=True,
    )


def store_sources(device: str) -> dict[tuple[str, str], Path] | str:
    """(screen, site language folder) -> capture, or an error message."""
    sources: dict[tuple[str, str], Path] = {}
    for name in SCREENS:
        if name not in STORE_FILES:
            return f"no store capture mapped for {name!r} (STORE_FILES in export_screens.py)"
        for lang, folder in (("pt", "pt-PT"), ("en", "en")):
            pattern = STORE_OVERRIDES.get((name, lang), STORE_FILES[name])
            path = STORE / pattern.format(device=device, lang=folder)
            if not path.is_file():
                return f"missing store capture: {path.relative_to(SITE.parent)}"
            sources[(name, lang)] = path
    return sources


def simulator_sources() -> tuple[dict[tuple[str, str], Path], list[str]] | str:
    """(screen, site language folder) -> screenshot, plus the screens without an English one."""
    if not SHOTS.is_dir():
        return f"Screenshots folder not found: {SHOTS}"
    sources: dict[tuple[str, str], Path] = {}
    missing_en: list[str] = []
    for name in SCREENS:
        pt_src, en_src = SHOTS / f"{name}.png", SHOTS / f"en-{name}.png"
        if not pt_src.exists():
            return f"missing screenshot: {pt_src.name}"
        sources[(name, "pt")] = pt_src
        sources[(name, "en")] = en_src if en_src.exists() else pt_src
        if not en_src.exists():
            missing_en.append(name)
    return sources, missing_en


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Export the app's screenshots for the site.")
    parser.add_argument("--source", choices=("store", "simulator"), default="store",
                        help="App Store captures (default) or app/screenshots")
    parser.add_argument("--device", choices=DEVICES, default=DEVICES[0],
                        help="the App Store capture set (default: %(default)s)")
    parser.add_argument("--only", default="",
                        help="comma-separated screens to export (default: every one in SCREENS)")
    args = parser.parse_args(argv)
    only = {n.strip() for n in args.only.split(",") if n.strip()}
    if unknown := sorted(only - set(SCREENS)):
        print(f"--only: not in SCREENS: {', '.join(unknown)}", file=sys.stderr)
        return 1

    try:
        import PIL.features  # noqa: PLC0415

        use_pillow = bool(PIL.features.check("webp"))
    except ImportError:
        use_pillow = False
    if not use_pillow and not shutil.which("sips"):
        print("Neither Pillow (with WebP) nor sips is available.", file=sys.stderr)
        return 1
    export = export_pillow if use_pillow else export_sips

    missing_en: list[str] = []
    if args.source == "store":
        found = store_sources(args.device)
    else:
        found = simulator_sources()
        if not isinstance(found, str):
            found, missing_en = found
    if isinstance(found, str):
        print(found, file=sys.stderr)
        return 1

    if only:
        found = {key: src for key, src in found.items() if key[0] in only}
    for (name, lang), src in found.items():
        export(src, OUT / lang / f"{name}.webp")
    total = sum((OUT / lang / f"{name}.webp").stat().st_size
                for name in SCREENS for lang in ("pt", "en")
                if (OUT / lang / f"{name}.webp").is_file())
    origin = f"store captures, {args.device}" if args.source == "store" else "app/screenshots"
    print(f"Exported {len(only) or len(SCREENS)} screens per language to {OUT.relative_to(SITE)} from {origin} "
          f"({total / 1024:.0f} KB in all, {'WebP' if use_pillow else 'JPEG'}).")
    for (name, lang), src in found.items():
        print(f"  {lang}/{name}.webp  <-  {src.relative_to(SITE.parent)}")
    if missing_en:
        print("No English capture yet, so the English pages show the pt-PT one for: "
              + ", ".join(missing_en))
    return 0


if __name__ == "__main__":
    sys.exit(main())
