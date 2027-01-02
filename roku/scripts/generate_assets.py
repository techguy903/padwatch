#!/usr/bin/env python3
"""Generate Liftoff TV Roku runtime and Channel Store graphics from the approved artwork."""

from __future__ import annotations

import os
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
REPO = ROOT.parent
UPLOADS = Path("/Users/lume/.cursor/projects/Users-lume-agent-repos-padwatch/uploads")
IMAGES = ROOT / "images"
STORE = ROOT / "store-assets"

ICON = UPLOADS / "LiftoffTV-Icon-3840x2304_5ab2.png"
FRONT = UPLOADS / "AppStore-Front_94d2.png"
MIDDLE = UPLOADS / "AppStore-Middle_8d3d.png"
BACKDROP = UPLOADS / "liftoff-standby-pad2-midnight_7006.jpg"

BLACK = (0, 0, 0, 255)
INK = (240, 240, 250, 255)


def crop_opaque(im: Image.Image, pad: int = 8) -> Image.Image:
    rgba = im.convert("RGBA")
    bbox = rgba.getbbox()
    if bbox is None:
        return rgba
    left = max(0, bbox[0] - pad)
    top = max(0, bbox[1] - pad)
    right = min(rgba.width, bbox[2] + pad)
    bottom = min(rgba.height, bbox[3] + pad)
    return rgba.crop((left, top, right, bottom))


def crop_nonblack(im: Image.Image, threshold: int = 12, pad: int = 24) -> Image.Image:
    rgb = im.convert("RGB")
    mask = rgb.point(lambda p: 255 if p > threshold else 0).convert("L")
    bbox = mask.getbbox()
    if bbox is None:
        return im.convert("RGBA")
    left = max(0, bbox[0] - pad)
    top = max(0, bbox[1] - pad)
    right = min(rgb.width, bbox[2] + pad)
    bottom = min(rgb.height, bbox[3] + pad)
    cropped = rgb.crop((left, top, right, bottom)).convert("RGBA")
    return cropped


def fit_on_canvas(emblem: Image.Image, size: tuple[int, int], fill_ratio: float = 0.78) -> Image.Image:
    canvas = Image.new("RGBA", size, BLACK)
    target_w = int(size[0] * fill_ratio)
    target_h = int(size[1] * fill_ratio)
    fitted = emblem.copy()
    fitted.thumbnail((target_w, target_h), Image.Resampling.LANCZOS)
    x = (size[0] - fitted.width) // 2
    y = (size[1] - fitted.height) // 2
    canvas.alpha_composite(fitted, (x, y))
    return canvas.convert("RGB")


def load_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    candidates = [
        "/System/Library/Fonts/Supplemental/Arial Bold.ttf",
        "/System/Library/Fonts/Helvetica.ttc",
        "/System/Library/Fonts/SFNS.ttf",
    ]
    for path in candidates:
        if os.path.exists(path):
            try:
                return ImageFont.truetype(path, size=size)
            except OSError:
                continue
    return ImageFont.load_default()


def make_splash(emblem: Image.Image, size: tuple[int, int]) -> Image.Image:
    canvas = Image.new("RGBA", size, BLACK)
    mark = emblem.copy()
    mark_h = int(size[1] * 0.42)
    mark.thumbnail((mark_h, mark_h), Image.Resampling.LANCZOS)
    font = load_font(int(size[1] * 0.072))
    draw = ImageDraw.Draw(canvas)
    text = "LIFTOFF TV"
    bbox = draw.textbbox((0, 0), text, font=font)
    text_w = bbox[2] - bbox[0]
    text_h = bbox[3] - bbox[1]
    gap = int(size[1] * 0.045)
    block_h = mark.height + gap + text_h
    top = (size[1] - block_h) // 2
    canvas.alpha_composite(mark, ((size[0] - mark.width) // 2, top))
    draw.text(
        ((size[0] - text_w) // 2, top + mark.height + gap - bbox[1]),
        text,
        font=font,
        fill=INK,
    )
    return canvas.convert("RGB")


def make_brand_mark() -> Image.Image:
    front = Image.open(FRONT).convert("RGBA")
    middle = Image.open(MIDDLE).convert("RGBA")
    if front.size != middle.size:
        middle = middle.resize(front.size, Image.Resampling.LANCZOS)
    composed = Image.new("RGBA", front.size, (0, 0, 0, 0))
    composed.alpha_composite(middle)
    composed.alpha_composite(front)
    cropped = crop_opaque(composed, pad=12)
    # Keep a square canvas so the Home top bar can scale it cleanly.
    side = max(cropped.width, cropped.height)
    square = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    square.alpha_composite(cropped, ((side - cropped.width) // 2, (side - cropped.height) // 2))
    square.thumbnail((256, 256), Image.Resampling.LANCZOS)
    return square


def _rounded_panel(
    size: tuple[int, int],
    radius: int,
    fill: tuple[int, int, int, int],
    border: tuple[int, int, int, int],
    border_width: int = 2,
) -> Image.Image:
    scale = 4
    canvas = Image.new("RGBA", (size[0] * scale, size[1] * scale), (0, 0, 0, 0))
    draw = ImageDraw.Draw(canvas)
    draw.rounded_rectangle(
        [0, 0, size[0] * scale - 1, size[1] * scale - 1],
        radius=radius * scale,
        fill=fill,
        outline=border,
        width=border_width * scale,
    )
    return canvas.resize(size, Image.Resampling.LANCZOS)


def make_nine_patch(inner: Image.Image, stretch_inset: int, content_inset: int) -> Image.Image:
    width, height = inner.size
    canvas = Image.new("RGBA", (width + 2, height + 2), (0, 0, 0, 0))
    canvas.paste(inner, (1, 1))
    pixels = canvas.load()
    black = (0, 0, 0, 255)
    for x in range(1 + stretch_inset, width + 1 - stretch_inset):
        pixels[x, 0] = black
    for y in range(1 + stretch_inset, height + 1 - stretch_inset):
        pixels[0, y] = black
    for x in range(1 + content_inset, width + 1 - content_inset):
        pixels[x, height + 1] = black
    for y in range(1 + content_inset, height + 1 - content_inset):
        pixels[width + 1, y] = black
    return canvas


def write_ui_chrome() -> None:
    IMAGES.mkdir(parents=True, exist_ok=True)
    panels = {
        "card-panel.9.png": _rounded_panel((64, 64), 16, (11, 18, 32, 214), (255, 255, 255, 46)),
        "card-focus.9.png": _rounded_panel((64, 64), 16, (20, 50, 74, 235), (56, 189, 248, 255)),
        "pill-panel.9.png": _rounded_panel((72, 48), 24, (10, 15, 26, 214), (255, 255, 255, 46)),
        "pill-focus.9.png": _rounded_panel((72, 48), 24, (20, 50, 74, 235), (56, 189, 248, 255)),
        "modal-panel.9.png": _rounded_panel((80, 80), 20, (11, 18, 32, 255), (56, 189, 248, 255)),
    }
    insets = {
        "card-panel.9.png": (18, 16),
        "card-focus.9.png": (18, 16),
        "pill-panel.9.png": (24, 12),
        "pill-focus.9.png": (24, 12),
        "modal-panel.9.png": (22, 20),
    }
    for name, inner in panels.items():
        stretch, content = insets[name]
        make_nine_patch(inner, stretch, content).save(IMAGES / name, optimize=True)

    master = IMAGES / "brand-mark.png"
    if master.exists():
        mark = Image.open(master).convert("RGBA")
        mark.resize((60, 60), Image.Resampling.LANCZOS).save(IMAGES / "brand-mark-60.png", optimize=True)


def main() -> None:
    IMAGES.mkdir(parents=True, exist_ok=True)
    STORE.mkdir(parents=True, exist_ok=True)
    if "--chrome-only" in sys.argv:
        write_ui_chrome()
        print("Wrote Roku UI chrome:")
        for path in sorted(IMAGES.glob("*.9.png")):
            print(f"  {path.relative_to(ROOT)} {path.stat().st_size} bytes")
        mark = IMAGES / "brand-mark-60.png"
        if mark.exists():
            print(f"  {mark.relative_to(ROOT)} {mark.stat().st_size} bytes")
        return

    icon = crop_nonblack(Image.open(ICON), pad=40)
    brand = make_brand_mark()
    brand.save(IMAGES / "brand-mark.png", optimize=True)

    fit_on_canvas(icon, (290, 218), 0.82).save(IMAGES / "mm_icon_focus_hd.png", optimize=True)
    fit_on_canvas(icon, (540, 405), 0.82).save(IMAGES / "mm_icon_focus_fhd.png", optimize=True)
    fit_on_canvas(icon, (540, 405), 0.82).save(STORE / "channel-poster-540x405.png", optimize=True)

    make_splash(icon, (1280, 720)).save(IMAGES / "splash_screen_hd.png", optimize=True)
    make_splash(icon, (1920, 1080)).save(IMAGES / "splash_screen_fhd.png", optimize=True)

    backdrop = Image.open(BACKDROP).convert("RGB")
    backdrop = backdrop.resize((1920, 1080), Image.Resampling.LANCZOS)
    backdrop.save(IMAGES / "pad2-midnight-fhd.jpg", quality=86, optimize=True, progressive=True)
    write_ui_chrome()

    print("Wrote Roku graphics:")
    for path in sorted(IMAGES.iterdir()):
        print(f"  {path.relative_to(ROOT)} {path.stat().st_size} bytes")
    poster = STORE / "channel-poster-540x405.png"
    print(f"  {poster.relative_to(ROOT)} {poster.stat().st_size} bytes")


if __name__ == "__main__":
    main()
