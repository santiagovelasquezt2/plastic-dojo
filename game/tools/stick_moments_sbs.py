"""Reference-left, ours-right sheet for render_stick_moments.gd.
Usage: stick_moments_sbs.py REFERENCE_DIR OURS_DIR OUT.jpg
Reference: 4FBm7_KmQbI frames f_<seconds>.jpg (ffmpeg -ss T -i V -frames:v 1)."""
import re, sys
from PIL import Image, ImageDraw, ImageFont
ret, ours, out = sys.argv[1:4]
F = ImageFont.load_default(18)
# ours, reference second, reference ground point under the belt, pixels per metre
P = [("hold_over", "224.8", (725, 573), 150), ("hold_left_low", "225.2", (667, 533), 150),
     ("hold_under", "225.4", (590, 475), 150), ("hold_right", "226.6", (605, 560), 150),
     ("pose_up", "372.117", (640, 547), 196), ("pose_side_up", "372.200", (627, 547), 196),
     ("pose_down", "372.367", (627, 539), 196), ("pose_spread", "373.783", (640, 547), 196)]
foot = {m[1]: (float(m[2]), float(m[3])) for m in re.finditer(r"\[SAG\] (\w+) foot=([\d.]+),([\d.]+)", open(ours + "/log.txt").read())}
S, L = 330, 30
sheet = Image.new("RGB", ((2 * S + 14) * 2, (S + L) * 4), "black")
d = ImageDraw.Draw(sheet)
for k, (name, sec, spot, ppm) in enumerate(P):
    x, y = (k // 4) * (2 * S + 14), (k % 4) * (S + L)
    half = 1.3 * ppm
    for j, (path, (cx, cy)) in enumerate(((f"{ret}/f_{sec}.jpg", spot), (f"{ours}/{name}.jpg", foot[name]))):
        im = Image.open(path).convert("RGB")
        box = [int(v) for v in (cx - half, cy - 1.75 * half, cx + half, cy + .25 * half)]
        sheet.paste(im.crop(box).resize((S, S), Image.LANCZOS), (x + j * S, y + L))
    d.text((x + 6, y + 5), f"REFERENCE 4FBm7 {sec}s   |   OURS {name}", fill="yellow", font=F)
sheet.save(out, quality=90)
