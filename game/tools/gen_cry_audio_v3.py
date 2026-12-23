"""Updated performance gestures, using only the seeded v2 oscillator model."""
import numpy as np
from gen_cry_audio import arcs, gain


def short_grunt(v):
    t = [0, 9, 29, 57, 88, 113, 142, 187, 235, 279, 331]
    db = np.array([-42, -18, -14, -15, -16, -19, -24, -28, -37, -50, -86])
    pitch = [292, 327, 344, 359, 354, 342, 323, 297, 283, 272, 256]
    a = v.pitch(t, pitch, 46)
    v.chord(a, t, {1: db-4, 2: db, 4: db-7, 5: db-9, 8: db-6, 10: db-7, 11: db-11}, .13)
    v.line(a[0]*.5, gain(v.curve(t, db-7)), .31)
    v.press(a[0], [0, 10, 70, 115, 180, 276], [.17, .83, .71, .43, .11, 0])
    burst = [0, 6, 33, 72, 108, 125, 172, 302]
    v.breath(530, 1810, burst, [-49, -21, -20, -21, -24, -35, -41, -82])
    v.breath(1220, 4800, burst, [-51, -24, -23, -25, -28, -38, -52, -92])
    v.breath(3180, 3850, [0, 16, 74, 117, 185, 252, 310], [-61, -31, -30, -33, -38, -52, -86])


PATCHES = {'bao.grunt': (39613, short_grunt, -14.2)}


def heave(v):
    """Attack with a strained, high bark, close, then a low answer."""
    t = [0, 12, 57, 121, 209, 276, 337, 365, 413, 485, 574, 654, 733, 812]
    p = np.array([-37,-16,-14,-15,-16,-17,-27,-25,-19,-16,-20,-29,-45,-85])
    hz = [184,192,204,224,196,182,152,159,187,215,202,183,149,140]
    f1 = [682,760,801,750,680,657,543,571,649,714,696,598,529,524]
    arcs(v, t, hz, p, [
        (f1, 136, -1),
        ([f*2.22 for f in f1], 173, -1),
        ([2910,2980,2930,2840,3050,3150,2900,2430,2270,2480,2370,2290,2120,2010], 258, 1),
    ], 36, 24)
    phase, _ = v.pitch(t, hz, 49)
    v.line(phase, gain(v.curve(t, p-8)), .18)
    bright = v.curve(t, [0,1,1,.94,1,.87,.43,.17,.21,.26,.15,.12,.08,0])
    v.line(phase*18, gain(v.curve(t, p-10))*bright, .54)
    v.line(phase*22, gain(v.curve(t, p-12))*bright, .61)
    v.press(phase, [0, 14, 110, 268, 369, 520, 720], [.17,.68,.71,.47,.12,.35,0])
    v.breath(515, 1630, t, p-12)
    v.breath(1340, 4100, [0,10,84,247,332,407,503,645,740],
             [-54,-30,-28,-32,-46,-43,-39,-49,-82])


PATCHES['bao.strain'] = (45784, heave, -15.7)


if __name__ == '__main__':
    import argparse
    from pathlib import Path
    import gen_cry_audio as renderer

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out', required=True, type=Path)
    parser.add_argument('keys', nargs='+', choices=PATCHES)
    args = parser.parse_args()
    if args.out.resolve().is_relative_to(renderer.ASSETS.parents[2]):
        parser.error('Choose a scratch folder outside the repository')
    renderer.PATCHES.update(PATCHES)
    renderer.build(args.out, args.keys)
