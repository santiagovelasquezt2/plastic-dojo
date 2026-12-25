"""Reference-left, ours-right pairs from a clip and a render_pad_script run.

pad_pair_sbs.py video ours_dir ours.log out.jpg retail_px_per_m half_m t:tick:hipx,hipy:label ...
hipx,hipy is the reference belt in source pixels. Both halves cover the same metres.
"""
import subprocess, sys
from io import BytesIO
from PIL import Image, ImageDraw, ImageFont

video, folder, log, out, ppm, half = sys.argv[1:7]
ppm, half = float(ppm), float(half)
S, H = 300, 30
font = ImageFont.load_default(17)
spot = {}
for line in open(log):
    if line.startswith("[PAD]"):
        spot[int(line.split()[1])] = [float(v) for v in line.split("px=")[1].split(",")]
pairs = sys.argv[7:]
cols = 4
rows = -(-len(pairs) // cols)
sheet = Image.new("RGB", (cols * (2 * S + 10), rows * (S + H)), "black")
draw = ImageDraw.Draw(sheet)


def cut(im, x, y, r):
    return im.crop((round(x - r), round(y - r), round(x + r), round(y + r))).resize((S, S), 3)


for k, spec in enumerate(pairs):
    t, tick, hip, label = spec.split(":", 3)
    png = subprocess.run(["ffmpeg", "-v", "error", "-threads", "2", "-ss", t, "-i", video, "-frames:v", "1",
                          "-f", "image2pipe", "-c:v", "mjpeg", "-q:v", "2", "-"], capture_output=True).stdout
    hx, hy = map(float, hip.split(","))
    left = cut(Image.open(BytesIO(png)).convert("RGB"), hx, hy, half * ppm)
    shot = Image.open(f"{folder}/ours_{int(tick):03d}.jpg")
    q = shot.size[0] / 1920
    x, y, p = (v * q for v in spot[int(tick)])
    right = cut(shot, x, y, half * p)
    X, Y = k % cols * (2 * S + 10), k // cols * (S + H)
    sheet.paste(left, (X, Y + H))
    sheet.paste(right, (X + S, Y + H))
    draw.text((X + 4, Y + 5), f"REFERENCE {float(t):.2f}s | OURS t{tick}  {label}", fill="yellow", font=font)
sheet.save(out, quality=88)
print(out, sheet.size)
