#!/usr/bin/env python3
"""Generate Liftoff TV Roku runtime and Channel Store graphics from the approved artwork."""

from __future__ import annotations

import os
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


def main() -> None:
    IMAGES.mkdir(parents=True, exist_ok=True)
    STORE.mkdir(parents=True, exist_ok=True)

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

    print("Wrote Roku graphics:")
    for path in sorted(IMAGES.iterdir()):
        print(f"  {path.relative_to(ROOT)} {path.stat().st_size} bytes")
    poster = STORE / "channel-poster-540x405.png"
    print(f"  {poster.relative_to(ROOT)} {poster.stat().st_size} bytes")


if __name__ == "__main__":
    main()
