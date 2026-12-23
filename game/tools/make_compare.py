#!/usr/bin/env python3
"""Pair a console reference and a Godot capture without cropping either image."""

import argparse
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont, ImageOps


def font(size, bold=False):
    name = "DejaVuSans-Bold.ttf" if bold else "DejaVuSans.ttf"
    try:
        return ImageFont.truetype(name, size)
    except OSError:
        return ImageFont.load_default(size=size)


def compare(ref, ours, title, width):
    height = width * 9 // 16
    header = width // 10
    canvas = Image.new("RGB", (2 * width, header + height), "#14171c")
    draw = ImageDraw.Draw(canvas)
    label_font = font(width // 40, bold=True)
    title_font = font(width // 32, bold=True)
    while draw.textlength(title, font=title_font) > 2 * width - 48:
        title = title[:-2] + "…"
    draw.text((width, header * 0.32), title, font=title_font, fill="white", anchor="mm")

    for x, path, label in [(0, ref, "Original console"), (width, ours, "Our Rebuild")]:
        draw.text((x + width // 2, header * 0.75), label, font=label_font,
                  fill="#c4cbd6", anchor="mm")
        with Image.open(path) as source:
            panel = ImageOps.pad(ImageOps.exif_transpose(source).convert("RGB"),
                                 (width, height), Image.Resampling.LANCZOS, color="black")
        canvas.paste(panel, (x, header))
    return canvas


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ref", required=True, type=Path)
    parser.add_argument("--ours", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--title", required=True)
    parser.add_argument("--panel-width", type=int, choices=(640, 960), default=960)
    args = parser.parse_args()
    try:
        result = compare(args.ref, args.ours, args.title, args.panel_width)
        args.out.parent.mkdir(parents=True, exist_ok=True)
        result.save(args.out, format="PNG")
    except OSError as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
