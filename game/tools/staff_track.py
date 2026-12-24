"""Measure the red staff in a reference clip, one 60 fps frame at a time.

staff_track.py video start seconds x,y,w,h out.json
Writes per frame: shaft bearing (unwrapped, radians), centre and length (px).
"""
import json, math, subprocess, sys
import numpy as np
from scipy import ndimage

video, start, span, crop, out = sys.argv[1:6]
x0, y0, w, h = map(int, crop.split(","))
cmd = ["ffmpeg", "-v", "error", "-threads", "2", "-ss", start, "-t", span, "-i", video,
       "-vf", f"crop={w}:{h}:{x0}:{y0}", "-f", "rawvideo", "-pix_fmt", "rgb24", "-"]
pipe = subprocess.Popen(cmd, stdout=subprocess.PIPE)
rows, last = [], None
while True:
    raw = pipe.stdout.read(w * h * 3)
    if len(raw) < w * h * 3:
        break
    rgb = np.frombuffer(raw, np.uint8).reshape(h, w, 3).astype(np.int16)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    mask = (r > 85) & (r > 2.1 * g) & (r > 1.9 * b)
    labels, n = ndimage.label(ndimage.binary_dilation(mask, iterations=4))
    best = None
    for i in range(1, n + 1):
        ys, xs = np.nonzero((labels == i) & mask)
        if len(xs) < 60:
            continue
        pts = np.stack([xs, -ys], 1).astype(float)
        mid = pts.mean(0)
        val, vec = np.linalg.eigh(np.cov((pts - mid).T))
        along = (pts - mid) @ vec[:, 1]
        lo, hi = np.percentile(along, [1, 99])
        if val[1] > 25 * max(val[0], 1e-3) and (best is None or hi - lo > best[0]):
            best = (hi - lo, vec[:, 1], mid + vec[:, 1] * (lo + hi) / 2)
    if best is None:
        rows.append(None)
        continue
    angle = math.atan2(best[1][1], best[1][0])
    if last is not None:
        angle = last + (angle - last + math.pi / 2) % math.pi - math.pi / 2
    last = angle
    rows.append([round(angle, 4), round(best[2][0] + x0, 1), round(-best[2][1] + y0, 1), round(best[0], 1)])
json.dump(rows, open(out, "w"))
for i, row in enumerate(rows):
    print(i, "-" if row is None else f"{math.degrees(row[0]):7.1f} deg  centre {row[1]:.0f},{row[2]:.0f}  length {row[3]:.0f}")
