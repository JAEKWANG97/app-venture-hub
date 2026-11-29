#!/usr/bin/env python3
"""Build a labeled contact-sheet grid from a folder of 1320×2868 (or any) PNGs.

    python3 scripts/make_contact_sheet.py <in_dir> <out.png> [title]
"""
from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


def font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    for path in (
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        "/System/Library/Fonts/Supplemental/Arial.ttf",
        "/Library/Fonts/Arial.ttf",
    ):
        if Path(path).exists():
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def label_for(path: Path) -> str:
    name = path.stem
    # 01-documents -> 01 documents
    return name.replace("-", " ")


def main() -> int:
    if len(sys.argv) < 3:
        print("usage: make_contact_sheet.py <in_dir> <out.png> [title]", file=sys.stderr)
        return 2
    folder = Path(sys.argv[1])
    out = Path(sys.argv[2])
    title = sys.argv[3] if len(sys.argv) > 3 else folder.name
    files = sorted(p for p in folder.glob("*.png") if p.name != out.name and "contact" not in p.stem and "appstore-set" not in p.stem)
    if not files:
        print(f"no pngs in {folder}", file=sys.stderr)
        return 1

    # Phone screenshots are tall. Tile at a readable thumb width.
    thumb_w = 330
    # preserve aspect
    with Image.open(files[0]) as im:
        aspect = im.size[1] / im.size[0]
    thumb_h = int(thumb_w * aspect)
    label_h = 36
    pad = 18
    header = 72
    cols = 5 if len(files) > 8 else (4 if len(files) > 4 else max(1, len(files)))
    rows = (len(files) + cols - 1) // cols
    width = pad + cols * (thumb_w + pad)
    height = header + pad + rows * (thumb_h + label_h + pad)
    sheet = Image.new("RGB", (width, height), (248, 247, 245))
    draw = ImageDraw.Draw(sheet)
    title_font = font(28)
    label_font = font(15)
    draw.text((pad, 22), title, fill=(30, 32, 36), font=title_font)

    for i, path in enumerate(files):
        r, c = divmod(i, cols)
        x = pad + c * (thumb_w + pad)
        y = header + r * (thumb_h + label_h + pad)
        with Image.open(path) as im:
            im = im.convert("RGB")
            im.thumbnail((thumb_w, thumb_h), Image.Resampling.LANCZOS)
            # letterbox onto a white phone card
            card = Image.new("RGB", (thumb_w, thumb_h), (255, 255, 255))
            ox = (thumb_w - im.size[0]) // 2
            oy = (thumb_h - im.size[1]) // 2
            card.paste(im, (ox, oy))
        sheet.paste(card, (x, y))
        # thin frame
        draw.rectangle([x, y, x + thumb_w - 1, y + thumb_h - 1], outline=(210, 208, 204))
        text = label_for(path)
        tw = draw.textlength(text, font=label_font)
        draw.text((x + max(0, (thumb_w - tw) / 2), y + thumb_h + 8), text, fill=(40, 42, 48), font=label_font)

    out.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out, "PNG", optimize=True)
    print(f"wrote {out} ({sheet.size[0]}x{sheet.size[1]}) from {len(files)} frames")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
