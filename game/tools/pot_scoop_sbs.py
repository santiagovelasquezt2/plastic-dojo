"""Reference-left pot pickup and throw strip (rAC 01:06.0 = f0, 60 fps).

Example:
  python3 game/tools/pot_scoop_sbs.py --log pot_side.log --ref-dir ref/lean \\
      --ours-dir ref/pot_side --out compare/fp1224/controls/v3/pot_scoop_throw_matched.jpg
"""
import argparse
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
PAIRS = [('reach, 3 before catch', 6, 7), ('catch', 9, 10), ('+3', 12, 13), ('+6', 15, 16), ('+12', 21, 22),
         ('+21 standing', 30, 31), ('9 before release', 43, 34), ('4 before release', 48, 39),
         ('2 after release', 54, 45), ('5 after release', 57, 48)]


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--log", type=Path, required=True, help="Pad capture log with [PAD] lines")
    ap.add_argument("--ref-dir", type=Path, required=True, help="Directory with pot_NNN.jpg reference frames")
    ap.add_argument("--ours-dir", type=Path, required=True, help="Directory with ours_NNN.jpg frames")
    ap.add_argument("--out", type=Path, default=ROOT / "compare/fp1224/controls/v3/pot_scoop_throw_matched.jpg")
    args = ap.parse_args()

    font = ImageFont.load_default(20)
    pos = {}
    with args.log.open() as fh:
        for line in fh:
            if line.startswith('[PAD]'):
                idx = int(line.split()[1])
                pos[idx] = [float(v) for v in line.split('px=')[1].split(',')]
    size = 300
    out = Image.new('RGB', (5 * (2 * size + 12), 2 * (size + 34)), 'black')
    draw = ImageDraw.Draw(out)
    for k, (name, r, o) in enumerate(PAIRS):
        im = Image.open(args.ref_dir / f'pot_{r + 1:03d}.jpg').convert('RGB')
        a = np.asarray(im).astype(int)
        # The fighter is the pink hat plus the saturated blue trousers.
        m = ((a[..., 0] > 150) & (a[..., 1] < 90) & (a[..., 2] > 90)) | (
            (a[..., 2] > 150) & (a[..., 0] < 90) & (a[..., 1] < 140))
        m[:, 330 if r < 40 else 390:] = 0
        ys, xs = np.where(m)
        cx = (np.percentile(xs, 2) + np.percentile(xs, 98)) / 2
        cy = (np.percentile(ys, 1) + np.percentile(ys, 99)) / 2
        w = 105 if r < 45 else 118
        left = im.crop((int(cx - w), int(cy - w), int(cx + w), int(cy + w))).resize((size, size), 3)
        g = Image.open(args.ours_dir / f'ours_{o:03d}.jpg')
        x, y, p = pos[o]
        q = g.size[0] / 1920
        x *= q
        y *= q
        p *= q
        w = 1.3 * p
        y -= 0.15 * p
        right = g.crop((int(x - w), int(y - w), int(x + w), int(y + w))).resize((size, size), 3)
        ox = (k % 5) * (2 * size + 12)
        oy = (k // 5) * (size + 34)
        out.paste(left, (ox, oy + 34))
        out.paste(right, (ox + size, oy + 34))
        draw.text((ox + 4, oy + 6), f'{name}  REFERENCE f{r} | OURS t{o}', fill='yellow', font=font)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    out.save(args.out, quality=88)
    print(out.size)


if __name__ == '__main__':
    main()
