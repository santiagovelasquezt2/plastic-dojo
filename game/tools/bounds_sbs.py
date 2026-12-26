#!/usr/bin/env python3
"""Reference LEFT, ours RIGHT, with our live colliders drawn on both plates.

Usage: bounds_sbs.py DIR   (DIR/src holds overlay.json and <stage>.png from
bounds_overlay_dump.gd). Red walls, green floor, yellow one-way decks, blue water.
"""
import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2] / "research/spec/frames"
PLATES = {
    "glade": "glade/02-basin-survey.jpg", "staring_forest": "stages/staring_forest_1.jpg",
    "village": "stages/village_1.jpg", "windmill": "stages/windmill_1.jpg",
    "whale_restaurant": "stages/whale_restaurant_1.jpg", "lion_temple": "stages/lion_temple_1.jpg",
    "ninja_hideout": "stages/ninja_hideout_1.jpg", "city_park": "stages/city_park_1.jpg",
}
COLOURS = {"wall": (255, 60, 60), "floor": (60, 255, 90), "deck": (255, 225, 40), "water": (70, 150, 255)}
SIZE = (960, 540)
# V1 was filmed with a black border. Fractions of the plate that hold the picture.
PICTURE = {"village": (0.049, 0.06, 0.951, 0.94)}


def overlay(image, shapes):
    layer = Image.new("RGBA", SIZE)
    draw = ImageDraw.Draw(layer)
    for shape in shapes:
        colour = COLOURS.get(shape["kind"])
        if not colour or shape["disabled"] or len(shape["px"]) < 2:
            continue
        points = [(p[0] * 1.5, p[1] * 1.5) for p in shape["px"]]
        if shape["kind"] in ("deck", "water"):
            draw.line(points + points[:1], fill=colour + (255,), width=3)
        else:
            draw.polygon(points, fill=colour + (50,), outline=colour + (255,))
    return Image.alpha_composite(image.convert("RGBA"), layer).convert("RGB")


def main():
    out = Path(sys.argv[1])
    data = json.loads((out / "src/overlay.json").read_text())
    for stage, plate in PLATES.items():
        sheet = Image.new("RGB", (SIZE[0] * 2, SIZE[1] + 30), (15, 15, 15))
        pair = [ROOT / plate, out / "src" / f"{stage}.png"]
        for column, source in enumerate(pair):
            image = Image.open(source).convert("RGB")
            if column == 0 and stage in PICTURE:
                box = PICTURE[stage]
                image = image.crop((int(box[0] * image.width), int(box[1] * image.height),
                                    int(box[2] * image.width), int(box[3] * image.height)))
            image = image.resize(SIZE)
            sheet.paste(overlay(image, data[stage]["shapes"]), (column * SIZE[0], 30))
        text = ImageDraw.Draw(sheet)
        text.text((12, 9), f"REFERENCE console - {stage} - our colliders drawn on top", fill="white")
        text.text((SIZE[0] + 12, 9), "OURS - red walls, green floor, yellow one-way decks, blue water", fill="white")
        sheet.save(out / f"{stage}_bounds.jpg", quality=85)


main()
