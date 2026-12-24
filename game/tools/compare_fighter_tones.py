#!/usr/bin/env python3
"""Shadow/mid/lit/highlight of matched boxes, reference panel vs our selector render.

compare_fighter_tones.py <render dir>   writes tones.md. Boxes are panel pixels.
"""
import importlib.util
import sys
from pathlib import Path

import numpy as np

spec = importlib.util.spec_from_file_location('models', Path(__file__).with_name('compare_fighter_models.py'))
models = importlib.util.module_from_spec(spec)
argv, sys.argv = sys.argv, ['', '']
source = Path(spec.origin).read_text().replace('\nmain()\n', '\n')
exec(compile(source, spec.origin, 'exec'), models.__dict__)
sys.argv = argv

BOXES = {
    'p1': {'jacket': (126, 178, 138, 236), 'shirt': (150, 176, 170, 212), 'trousers': (130, 285, 152, 350),
           'sleeve': (92, 224, 114, 246), 'fist': (88, 262, 116, 300), 'face': (142, 118, 180, 148), 'shoe': (108, 396, 140, 416)},
    'p2': {'vest': (132, 180, 190, 220), 'thigh': (130, 256, 154, 300), 'knee': (120, 312, 146, 330), 'mask': (142, 136, 176, 154),
           'straw': (110, 84, 206, 106), 'arm': (107, 184, 118, 214), 'glove': (88, 268, 116, 300), 'foot': (110, 388, 136, 416)},
    'p3': {'top': (134, 174, 186, 194), 'sleeve': (100, 212, 114, 244), 'obi': (138, 204, 182, 226), 'skirt': (134, 246, 186, 284),
           'legging': (133, 300, 150, 350), 'face': (140, 104, 180, 148), 'hand': (90, 262, 112, 300), 'hair': (125, 76, 195, 96)},
    'p4': {'tunic': (134, 188, 186, 214), 'sash': (138, 220, 184, 230), 'flap': (136, 246, 186, 256), 'trousers': (128, 290, 152, 350),
           'sleeve': (95, 226, 112, 248), 'glove': (90, 262, 106, 284), 'face': (140, 108, 184, 150), 'hair': (128, 86, 190, 104), 'shoe': (112, 392, 138, 412)},
    'bao': {'jacket': (138, 184, 182, 214), 'sleeve': (106, 184, 118, 224), 'trousers': (130, 262, 150, 306), 'shin': (133, 330, 140, 366),
             'fist': (90, 262, 112, 298), 'face': (136, 100, 184, 140), 'foot': (112, 394, 134, 410)},
}


def tones(image, box):
    px = np.asarray(image.crop(box)).reshape(-1, 3).astype(float)
    px = px[~((px[:, 0] > 205) & (px[:, 1] > 165) & (px[:, 2] < 75))]
    luma = px @ [.299, .587, .114]
    return [px[(luma >= np.percentile(luma, a)) & (luma <= np.percentile(luma, b))].mean(0)
            for a, b in ((5, 15), (40, 60), (80, 90), (97, 100))]


folder = Path(argv[1])
out = ['Luma of the 10 / 50 / 85 / 98.5 percentile and mid colour. The highlight-minus-mid gap is the gloss.', '',
       '| part | reference luma | ours luma | reference mid | ours mid | mid diff | gloss reference/ours |', '|---|---|---|---|---|---:|---|']
for who in argv[2:] or BOXES:
    a, b = models.reference(who), models.ours(folder, who)
    for part, box in BOXES[who].items():
        ta, tb = tones(a, box), tones(b, box)
        la, lb = ([int(t @ [.299, .587, .114]) for t in ts] for ts in (ta, tb))
        text = lambda t: '#%02x%02x%02x' % tuple(int(v) for v in t)
        out.append(f'| {who} {part} | {"/".join(map(str, la))} | {"/".join(map(str, lb))} | {text(ta[1])} | {text(tb[1])} '
                   f'| {np.abs(ta[1]-tb[1]).mean():.0f} | {la[3]-la[1]}/{lb[3]-lb[1]} |')
(folder/'tones.md').write_text('\n'.join(out)+'\n')
print('\n'.join(out))
