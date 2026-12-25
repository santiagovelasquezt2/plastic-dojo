"""Reference-left, ours-right sheet for render_grab_throw.gd.
Usage: grab_throw_sbs.py REFERENCE_DIR OURS_DIR OUT.jpg
Reference: frames g_<n>.jpg of rACwTMDssIE and h_<n>.jpg of qDTqTf1FLE8 (native frame numbers)."""
import re, sys
from PIL import Image, ImageDraw, ImageFont
ret, ours, out = sys.argv[1:4]
F = ImageFont.load_default(17)
# ours, reference frame, reference ground point under the belt (by eye), px/m, phase, half width and shift in metres
P = [("grab_latch", "g_5387", (600, 532), 141.18, "latch", 1.5, 0),
     ("grab_drop", "g_5395", (500, 524), 141.18, "latch +8 ticks", 1.5, 0),
     ("grab_lift", "g_5404", (576, 524), 141.18, "latch +17", 1.5, 0),
     ("grab_hold", "g_5422", (578, 552), 141.18, "latch +35", 1.5, 0),
     ("throw_step", "h_10288", (650, 560), 157.65, "release -19", 1.5, 0),
     ("throw_low", "h_10300", (650, 556), 157.65, "release -7", 1.5, 0),
     ("throw_overlap", "h_10306", (610, 544), 157.65, "release -1", 1.5, 0),
     ("throw_flight", "h_10314", (500, 556), 157.65, "release +7", 2.2, 1.2)]
foot = {m[1]: (float(m[2]), float(m[3])) for m in re.finditer(r"\[SAG\] (\w+) foot=([\d.]+),([\d.]+)", open(ours + "/log.txt").read())}
S, L = 330, 30
sheet = Image.new("RGB", ((2 * S + 14) * 2, (S + L) * 4), "black")
d = ImageDraw.Draw(sheet)
for k, (name, frame, spot, ppm, phase, half, shift) in enumerate(P):
    x, y = (k // 4) * (2 * S + 14), (k % 4) * (S + L)
    half *= ppm
    for j, (path, (cx, cy)) in enumerate(((f"{ret}/{frame}.jpg", spot), (f"{ours}/{name}.jpg", foot[name]))):
        cx += shift * ppm
        box = [int(v) for v in (cx - half, cy - 1.7 * half, cx + half, cy + .3 * half)]
        sheet.paste(Image.open(path).convert("RGB").crop(box).resize((S, S), Image.LANCZOS), (x + j * S, y + L))
    d.text((x + 6, y + 5), f"REFERENCE {frame}  |  OURS {name}  ({phase})", fill="yellow", font=F)
sheet.save(out, quality=90)
