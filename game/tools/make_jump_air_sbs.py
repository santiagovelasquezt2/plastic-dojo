#!/usr/bin/env python3
"""Pair our standing jump with console qDTqTf1FLE8 2685-2767, reference LEFT, ours RIGHT.

Our lens replays the reference lens, so one crop size has the same metres on both
sides. Writes sbs.mp4 (half speed), sheet.jpg and belt_height.txt. Wrap in
with_render_slot.sh.
"""
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
REF_DIR = Path(os.environ.get("PLASTIC_DOJO_REF_DIR", str(ROOT.parent / "plastic-dojo-ref")))
SRC = str(REF_DIR / "videos_motion_v2" / "qDTqTf1FLE8.mp4")
FIRST, WARMUP, COUNT = 2685, 24, 83
MOMENTS = [(6, "last loaded frame"), (10, "rising"), (18, "rising"), (23, "legs split"), (35, "apex"),
           (46, "falling"), (59, "falling"), (68, "last airborne"), (69, "touchdown"), (74, "lowest crouch"),
           (77, "spring up"), (82, "ready to jump again")]
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
CROP = (300, 330)

out = Path(sys.argv[1])
out.mkdir(parents=True, exist_ok=True)
keys = {k["frame_60hz"]: k for k in json.loads((ROOT / "research/motion/jump_arc/keyposes.json").read_text())["keyframes"]}


def retail_pixel(tick):
    """Belt pixel through the study's lens, between keys if needed."""
    lo, hi = max(t for t in keys if t <= tick), min(t for t in keys if t >= tick)
    w = (tick - lo) / (hi - lo) if hi > lo else 0
    mix = lambda f: f(keys[lo]) * (1 - w) + f(keys[hi]) * w
    scale = 360 / (0.3153 * mix(lambda k: k["camera"]["pos_m"][2]))
    x = 640 + scale * mix(lambda k: k["root_pos_m"][0] - k["camera"]["pos_m"][0])
    y = 360 - scale * mix(lambda k: k["root_pos_m"][1] - k["camera"]["pos_m"][1])
    return x, y, mix(lambda k: k["root_pos_m"][1])


def crop(image, x, y):
    x, y = round(x), round(y)
    return image.crop((x - CROP[0] // 2, y - CROP[1] // 2 - 15, x + CROP[0] // 2, y + CROP[1] // 2 - 15))


with tempfile.TemporaryDirectory(prefix="jump-air-") as tmp:
    tmp = Path(tmp)
    movie = tmp / "ours.avi"
    log = subprocess.run(
        ["xvfb-run", "-a", "-s", "-screen 0 1280x720x24", "./play.sh", "--rendering-driver", "opengl3", "--rendering-method",
         "gl_compatibility", "--audio-driver", "Dummy", "--resolution", "1280x720", "--fixed-fps", "60",
         "--write-movie", str(movie), "--quit-after", str(WARMUP + COUNT + 4), "--script",
         "res://tools/record_jump_air.gd", "--", "jump"], cwd=ROOT, capture_output=True, text=True, timeout=300)
    text = log.stdout + log.stderr
    (out / "ours.log").write_text("\n".join(l for l in text.splitlines() if "[JUMP]" in l or "ERROR" in l) + "\n")
    if "SCRIPT ERROR" in text or not movie.exists():
        sys.exit(text[-3000:])
    ours = {}
    for m in re.finditer(r"\[JUMP\] (-?\d+) y=(\S+) x=(\S+) grounded=(\w+) px=(\S+) py=(\S+)", text):
        ours[int(m[1])] = (float(m[2]), m[4] == "true", float(m[5]), float(m[6]))
    for name, src, start in (("reference", SRC, FIRST), ("ours", movie, WARMUP)):
        subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-ss", f"{(start - .5) / 60:.5f}", "-i", str(src),
                        "-frames:v", str(COUNT), "-vf", "scale=1280:720", "-q:v", "2", str(tmp / f"{name}%03d.jpg")], check=True, timeout=90)
    font = ImageFont.truetype(FONT, 15)
    w, h = CROP
    sheet = Image.new("RGB", (3 * (2 * w + 12), 4 * (h + 48)), (18, 18, 18))
    draw = ImageDraw.Draw(sheet)
    for i, (tick, name) in enumerate(MOMENTS):
        rx, ry, height = retail_pixel(tick)
        y, grounded, ox, oy = ours[tick]
        x0, y0 = i % 3 * (2 * w + 12), i // 3 * (h + 48)
        sheet.paste(crop(Image.open(tmp / f"reference{tick + 1:03d}.jpg"), rx, ry), (x0, y0 + 44))
        sheet.paste(crop(Image.open(tmp / f"ours{tick + 1:03d}.jpg"), ox, oy), (x0 + w, y0 + 44))
        draw.text((x0 + 6, y0 + 4), f"tick {tick}: {name}", fill=(255, 220, 90), font=font)
        draw.text((x0 + 6, y0 + 24), f"REFERENCE belt {height:.2f} m", fill="white", font=font)
        draw.text((x0 + w + 6, y0 + 24), f"OURS belt {y:.2f} m {'ground' if grounded else 'air'}", fill="white", font=font)
    sheet.save(out / "sheet.jpg", quality=86)
    label = f"fontfile={FONT}:fontcolor=white:box=1:boxcolor=black@0.7:fontsize=18:y=50"
    graph = (f"[0:v]scale=640:360,drawtext={label}:text='REFERENCE console':x=12[l];[1:v]scale=640:360,drawtext={label}:text='OURS':x=12[r];"
             "[l][r]hstack,setpts=2*PTS[v]")
    subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-framerate", "60", "-i", str(tmp / "reference%03d.jpg"),
                    "-framerate", "60", "-i", str(tmp / "ours%03d.jpg"), "-filter_complex", graph, "-map", "[v]", "-c:v", "libx264",
                    "-crf", "23", "-r", "30", "-pix_fmt", "yuv420p", "-movflags", "+faststart", str(out / "sbs.mp4")], check=True, timeout=90)
rows = ["tick retail_y ours_y delta ours_grounded"]
rows += [f"{t} {k['root_pos_m'][1]:.2f} {ours[t][0]:.2f} {ours[t][0] - k['root_pos_m'][1]:+.2f} {ours[t][1]}" for t, k in keys.items()]
(out / "belt_height.txt").write_text("\n".join(rows) + "\n")
print("\n".join(rows))
print(*(f"{p.name} {p.stat().st_size}" for p in sorted(out.iterdir())))
