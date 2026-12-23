"""Selected voice performances and auditions of audience, percussion and voices.

Use the shared renderer clocks, mono room and deterministic encoders.
"""
import argparse
import json
from pathlib import Path

import numpy as np

from gen_call_audio import BASE, FS, ROUTING, Object, attack, gain, write
from gen_call_audio_v5 import VOICES as SELECTED_V5
from gen_cry_audio import arcs, encode, render
from gen_cry_audio_v3 import PATCHES as PREVIOUS
from gen_ui_audio import _resonance


def spectator(s, index, length, short):
    """One asynchronous call, transitioning from open ah to rounded oh."""
    t, rng = s.t, s.rng
    base = rng.uniform(115, 217) if index % 3 == 0 else rng.uniform(195, 405)
    start = rng.uniform(0, 37) if index < 7 else rng.uniform(35, .33*length)
    u = (t-start) / (length-start)
    peak = rng.uniform(.07, .19)
    contour = np.interp(u, [0, peak, .49, .74, 1], [.91, 1.21, 1.06, .94, .83])
    anchors = np.arange(0, t[-1]+46, 45)
    drift = np.interp(t, anchors, rng.normal(size=len(anchors)))
    f0 = base*contour*(1+.043*drift)
    phase = (rng.random() + np.cumsum(f0)/FS) % 1
    # Asymmetric closure with aspiration scaled by glottal opening.
    opening = rng.uniform(.34, .48)
    flow = np.where(phase < opening, .5-.5*np.cos(np.pi*phase/opening),
                    np.cos(1.57*np.clip((phase-opening)/.13, 0, 1)))
    dry = np.diff(flow, prepend=flow[0])*FS/(2*f0)
    dry += (.065+.19*flow)*rng.standard_normal(len(t))
    rounding = np.clip((u-.09)*rng.uniform(1.1, 2.3), 0, 1)
    size = .91+.00046*base
    voice = .56*np.sin(2*np.pi*phase) + .13*dry
    for first, second, width, weight in [(797, 622, 229, .8), (1562, 1357, 388, .46),
                                          (2831, 2528, 651, .29), (4120, 3670, 983, .13)]:
        shift = size*rng.uniform(.92, 1.06)
        voice += weight*((1-rounding)*_resonance(dry, first*shift, width, FS)
                         + rounding*_resonance(dry, second*shift, width, FS))
    life = np.interp(u, [0, peak, .38, .61, .81, 1],
                     [0, 1, rng.uniform(.32, .91), .59, rng.uniform(.39, .76), 0])
    if short:
        life *= np.interp(t, [0, 97, 211, 394, 660, 950], [1, 1.3, .62, 1.05, .58, 0])
    return voice*life*attack(t-start, rng.uniform(28, 69))*np.clip(.94+.12*drift, .4, 1.4)


def audience(s, short=False):
    """Group response with separate head voices and diffuse hand noise."""
    count, length = (13, 941) if short else (24, 1445)
    for i in range(count):
        s.y += spectator(s, i, length, short)
    # Stagger the whoops. The third harmonic carries the late crest.
    calls = ([(5, 320, 655), (295, 351, 567), (620, 302, 629)] if short else
             [(561, 486, 493), (704, 512, 555), (780, 509, 570), (887, 448, 515)])
    for start, duration, hz in calls:
        u = (s.t-start)/duration
        f = hz*np.interp(u, [0, .17, .44, .61, .76, 1], [.81, .95, 1, .97, 1.03, .84])
        offsets = np.arange(0, s.t[-1]+38, 37)
        f *= 1+.022*np.interp(s.t, offsets, s.rng.normal(size=len(offsets)))
        phase = 2*np.pi*np.cumsum(f)/FS
        env = np.interp(u, [0, .16, .52, .75, 1], [0, .53, 1, .72, 0])
        lead = np.sin(phase)+.53*np.sin(phase*2)
        s.y += env*(lead*(1.95 if short else .85) + 1.64*np.sin(phase*3))
    # Filter each transient independently. The mixer adds stereo reflections.
    for _ in range(round(.105*length)):
        at = s.rng.uniform(16, length-88)
        tau = s.rng.uniform(9, 21)
        center = s.rng.uniform(1750, 4950)
        s.grains(center*.68, center*1.27, s.rng.uniform(-21, -14),
                 [at, 0, at+3, 1, at+tau, .42, at+tau*4, 0], 12700, 2)
    s.grains(106, 238, 0, [0, 0, 89, .59, 230, 1, length*.71, .58, length, 0], 2480)
    s.room(366, -10, 4800)
    s.y *= attack(s.t, 48)*attack(length+30-s.t, 170)


def roll(s):
    """Alternating strokes. The previous hit already has a long low tail."""
    at, index = 0., 0
    while at < 661:
        hand = (-1)**index
        db = s.rng.uniform(-2.7, 2.7) + np.interp(at, [0, 320, 463, 601, 661], [0, -3, 3, -3, -6])
        drive = s.force(at, .48, [(3.1, .29), (7.7, .12)])
        for hz, level, tau in [(113, -5, 70), (231, 0, 61), (371, -6, 44), (543, -8, 42),
                               (713, -7, 51), (1036, -11, 35), (1342, -9, 26), (1924, -17, 17)]:
            pitch = hz*s.rng.uniform(.974, 1.023)*(1+.009*hand)
            s.mode(drive, pitch, db+level, tau, 6, at, bend=[0, pitch*1.09, 23, pitch, 117, pitch*.91])
        s.grains(413, 1870, db-8, [at, 0, at+6, 1, at+25, .45, at+78, 0], 7500)
        s.grains(1780, 5800, db-24+hand*1.5, [at, 0, at+4, 1, at+19, .34, at+51, 0], 8400)
        at += np.interp(at, [0, 283, 459, 661], [38, 52, 36, 47])+s.rng.uniform(-8, 8)
        index += 1
    s.room(302, -13, 3200)
    s.y *= attack(s.t, 17)*attack(895-s.t, 213)


def grunt(v):
    t = [0, 9, 24, 51, 81, 106, 121, 141, 161, 195, 256]
    db = np.array([-48, -18, -13, -14, -15, -17, -19, -31, -43, -57, -86])
    pitch = [212, 206, 189, 178, 175, 172, 166, 154, 149, 142, 135]
    a = v.pitch(t, pitch, 68)
    v.chord(a, t, {1: db, 2: db-5, 4: db-2, 7: db-16, 9: db-6,
                   11: db-8, 15: db-8, 20: db-7, 25: db-13}, .063)
    v.press(a[0], [0, 10, 70, 115, 160, 209], [.17, .79, .63, .41, .1, 0])
    v.breath(520, 995, t, db-8)
    v.breath(1480, 3940, t, db-7)
    v.breath(4180, 5700, t, db-10)
    v.breath(3180, 3780, [0, 16, 74, 117, 185, 237, 289], [-61, -34, -32, -33, -38, -54, -86])


def slam(v):
    t = [0, 12, 49, 97, 183, 254, 345, 391, 510, 626, 696, 786, 866, 955]
    p = np.array([-48, -20, -17, -16, -15, -14, -18, -17, -18, -21, -19, -24, -36, -82])
    hz = [237, 253, 244, 231, 226, 219, 188, 198, 202, 187, 178, 167, 153, 142]
    first = np.array([764, 823, 913, 888, 941, 907, 728, 770, 813, 839, 805, 739, 661, 573])
    arcs(v, t, hz, p, [(first, 153, 0), (first*2.03, 228, 1),
                        (first*.82+2016, 301, -2), (first+2660, 403, -7)], 31, 23)
    phase, _ = v.pitch(t, hz, 47)
    v.line(phase, gain(v.curve(t, p-7)), .14)
    v.press(phase, [0, 12, 99, 198, 444, 713, 921], [.21, .67, .52, .71, .42, .63, 0])
    v.breath(510, 1810, t, p-15)
    v.breath(2180, 4860, t, p-16)


def falling(v):
    t = [0, 11, 42, 89, 117, 149, 178, 216, 245, 286, 327, 379, 451, 500]
    hz = [350, 373, 387, 395, 401, 388, 374, 342, 337, 322, 325, 320, 310, 303]
    p = np.array([-45, -21, -14, -15, -18, -17, -22, -17, -15, -20, -27, -34, -56, -87])
    a = v.pitch(t, hz, 28)
    close = np.array([0]*5 + [-4, -10, -14, -13, -16, -26, -33, -42, -51])
    v.chord(a, t, {1: p-4, 2: p, 3: p-10+close, 5: p-17+close, 7: p-22+close,
                   10: p-16+close, 11: p-20+close}, .046)
    v.line(a[0]*.5, gain(v.curve(t, p-13)), .15)
    v.press(a[0], [0, 14, 88, 149, 231, 380], [.23, .52, .37, .11, .18, 0])
    v.breath(416, 1330, t, p-18)
    v.breath(2580, 4360, t, p-21+close)


def trill(v):
    # A broken air stream, with short irregular closures as the tongue flutters.
    t = [0, 33, 97, 156, 207, 276, 345, 419, 543, 690, 762, 833, 895,
         960, 1091, 1240, 1350, 1488, 1550, 1630, 1690, 1770, 1830]
    hz = [552, 573, 587, 596, 558, 537, 553, 588, 582, 564, 589, 541, 553,
          579, 563, 576, 584, 561, 546, 578, 569, 541, 492]
    p = np.array([-50, -24, -18, -15, -17, -18, -17, -20, -17, -19, -19, -24, -20,
                  -16, -20, -17, -17, -16, -15, -16, -27, -55, -91])
    a = v.pitch(t, hz, 12)
    rate = 22 + 2.8*v.drift(74)
    pulse = .5+.5*np.cos(np.cumsum(rate)*2*np.pi/FS)
    v.chord(a, t, {1: p, 2: p-16, 3: p-20, 4: p-18, 5: p-20,
                   6: p-13, 7: p-20, 8: p-24, 9: p-30}, .025)
    v.out *= 1 - np.clip(.58+.2*v.drift(89), .1, .86)*pulse**3
    v.press(a[0], [0, 109, 289, 478, 831, 1060, 1355, 1633, 1810],
            [.09, .23, .27, .16, .13, .19, .24, .12, 0])
    v.breath(2100, 4580, t, p-26)


def chatter(v):
    t = [0, 19, 83, 123, 184, 242, 283, 339, 404, 464, 525, 587, 644, 688, 727,
         776, 822, 864, 917, 979, 1047, 1103, 1153, 1225, 1280, 1350]
    hz = [568, 555, 537, 530, 535, 523, 531, 539, 507, 488, 526, 513, 501, 477, 491,
          533, 517, 483, 440, 419, 426, 413, 369, 355, 338, 304]
    p = np.array([-48, -19, -16, -20, -16, -18, -15, -22, -26, -36, -27, -21, -27,
                  -35, -28, -17, -19, -21, -32, -23, -15, -16, -20, -23, -43, -80])
    early = np.interp(t, [0, 293, 499, 709, 816, 943, 1130, 1330], [1, 1, .8, .91, 1, .15, .04, 0])
    a = v.pitch(t, hz, 18)
    v.chord(a, t, {1: p-4, 2: p-12*early, 3: p-16+6*(1-early), 4: p-13, 5: p-17,
                   6: p-21+22*early, 7: p-26+17*early, 8: p-19+13*early, 9: p-24}, .039)
    v.press(a[0], [0, 13, 305, 452, 557, 727, 834, 933, 1078, 1300],
            [.08, .24, .19, .04, .23, .08, .26, .06, .28, 0])
    v.breath(2780, 4710, t, p-22)
    v.breath(900, 1900, t, p-27)


def murmur(v):
    t = [0, 59, 112, 181, 254, 330, 412, 555, 648, 732, 823, 881, 982, 1128, 1235, 1300, 1410]
    hz = [168, 174, 187, 195, 193, 189, 174, 163, 148, 163, 185, 203, 184, 178, 197, 187, 163]
    p = np.array([-56, -25, -18, -17, -19, -20, -19, -26, -33, -28, -25, -21, -20, -22, -19, -26, -76])
    open_mouth = np.interp(t, [0, 230, 444, 720, 850, 1133, 1248, 1322], [0, .12, .4, .2, .95, .62, 1, .15])
    a = v.pitch(t, hz, 24)
    v.chord(a, t, {1: p-9+5*open_mouth, 2: p, 3: p-23, 4: p-18+17*open_mouth,
                   6: p-23+14*open_mouth, 8: p-19+6*open_mouth, 11: p-24+8*open_mouth,
                   14: p-26, 17: p-29}, .037)
    v.press(a[0], [0, 93, 425, 681, 854, 1011, 1250, 1410], [.07, .24, .28, .09, .43, .28, .18, 0])
    v.breath(550, 1530, t, p-22)
    v.breath(2200, 3820, t, p-30)


def rise(v):
    t = [0, 25, 62, 148, 214, 276, 347, 417, 527, 608, 736, 945, 1052, 1144, 1203, 1294,
         1382, 1464, 1528, 1637, 1761, 1860, 1991, 2074, 2187, 2364, 2491, 2607, 2690]
    hz = [313, 322, 328, 343, 345, 356, 369, 345, 319, 303, 325, 341, 333, 321, 344, 353,
          348, 371, 356, 309, 276, 331, 367, 379, 355, 342, 365, 352, 321]
    p = np.array([-47, -18, -17, -15, -18, -14, -17, -21, -24, -27, -34, -35, -29, -25, -18,
                  -14, -16, -17, -21, -37, -42, -32, -28, -24, -16, -18, -17, -26, -77])
    bright = np.interp(t, [0, 420, 760, 1100, 1220, 1510, 1728, 2090], [1, .83, 0, .34, .76, .64, 0, .06])
    a = v.pitch(t, hz, 25)
    v.chord(a, t, {1: p-4, 2: p-5*bright, 3: p-3, 4: p-16, 5: p-12, 6: p-17, 7: p-24,
                   9: p-22+19*bright, 10: p-22+21*bright, 12: p-26+16*bright}, .053)
    v.press(a[0], [0, 34, 243, 438, 690, 1054, 1341, 1667, 1836, 2270, 2660],
            [.17, .55, .38, .51, .14, .18, .46, .15, .31, .24, 0])
    v.breath(2440, 4530, t, p-24+6*bright)
    v.breath(631, 1860, t, p-19)


def high_call(v):
    # Only the high register. The lower speech on this capture is ambiguous.
    t = [0, 24, 53, 88, 146, 227, 318, 361, 416, 483, 554, 627, 679,
         732, 782, 835, 869, 930, 987, 1050, 1120]
    hz = [412, 436, 453, 448, 436, 441, 402, 372, 353, 369, 378, 393, 417,
          423, 429, 452, 445, 466, 449, 416, 395]
    p = np.array([-48, -17, -23, -30, -37, -41, -38, -26, -20, -16, -19, -20, -19,
                  -21, -18, -21, -18, -15, -21, -34, -80])
    open_mouth = np.interp(t, [0, 85, 357, 494, 630, 816], [.83, .03, .52, 1, .23, .06])
    a = v.pitch(t, hz, 27)
    v.chord(a, t, {1: p-6, 2: p-4, 3: p-19+14*open_mouth, 4: p-21+21*open_mouth,
                   5: p-24+20*open_mouth, 7: p-20, 9: p-7-9*open_mouth,
                   10: p-15, 11: p-21}, .062)
    v.breath(1210, 2710, t, p-22+13*open_mouth)
    v.breath(3150, 4650, t, p-19)


def babble(v):
    """Separate breaths shape a low, wavering, wordless sequence."""
    t = [0, 47, 141, 230, 307, 420, 521, 596, 687, 781, 845, 943, 1039, 1130, 1237, 1312,
         1409, 1505, 1632, 1757, 1842, 1940, 2036, 2161, 2248, 2315, 2415, 2523]
    hz = [144, 169, 178, 135, 124, 211, 225, 192, 179, 172, 158, 168, 165, 197, 183, 167,
          161, 143, 130, 158, 221, 206, 189, 133, 155, 148, 134, 110]
    p = np.array([-58, -27, -16, -25, -35, -22, -19, -15, -16, -18, -38, -20, -26, -14,
                  -16, -18, -16, -30, -23, -33, -20, -18, -21, -18, -26, -19, -21, -56])
    a = v.pitch(t, hz, 44)
    jaw = np.interp(t, [0, 141, 381, 658, 941, 1214, 1395, 1781, 2028, 2205, 2454],
                    [.3, 1, 0, .91, .21, .83, .98, .17, .3, 1, .57])
    v.chord(a, t, {1: p-4, 2: p, 3: p-13+11*jaw, 4: p-16+9*jaw, 5: p-17+11*jaw,
                   6: p-16, 9: p-18, 11: p-15, 14: p-22, 18: p-25}, .042)
    v.line(a[0]*.5, gain(v.curve(t, p-11)), .17)
    v.press(a[0], [*t, 2560], [*(.12+.41*jaw), 0])
    v.breath(373, 1210, t, p-18)
    v.breath(1400, 3550, t, p-23)
    v.breath(272, 1210, [2420, 2570, 2690, 2820, 3000, 3190, 3390, 3530],
             [-72, -42, -36, -46, -40, -43, -59, -89])


def hum(v):
    t = [0, 35, 113, 216, 363, 568, 753, 945, 1151, 1350, 1511, 1709,
         1935, 2168, 2328, 2553, 2793, 2970, 3149]
    p = np.array([-47, -26, -20, -20, -18, -17, -15, -14, -16, -23, -20, -17,
                  -16, -17, -16, -15, -18, -19, -21])
    mix = np.interp(t, [0, 180, 460, 712, 1172, 1616, 2268, 2648, 3072],
                    [.46, 1, .51, .14, .81, .49, .21, .83, .73])
    for base, db in [(91.6, 0), (92.9, -10)]:
        a = v.pitch(t, base*(1+.008*v.rng.normal(size=len(t))), 5)
        v.chord(a, t, {1: p+db-9, 2: p+db-7*mix, 3: p+db-10+11*mix, 4: p+db-15,
                       5: p+db-19, 6: p+db-21, 9: p+db-22, 11: p+db-25,
                       12: p+db-28, 14: p+db-32}, .019)
    v.breath(265, 1050, t, p-22)
    v.breath(980, 2340, t, p-29)


GROUP = {
    'round.finish_cheer': (audience, -21.3),
    'crowd.target': (lambda s: audience(s, True), -20.7),
    'round.winner_roll': (roll, -18.3),
}
VOICES = {
    'intro.trill': (60385, trill, -22.3),
    'intro.chatter': (63721, chatter, -24.9),
    'intro.bao': (64199, murmur, -25.1),
    'win.tang_rise': (66418, rise, -23.1),
    'win.mask_high': (68061, high_call, -25.4),
    'win.mask_babble': (69543, babble, -24.1),
    'effort.hum': (70917, hum, -18.3),
    'bao.grunt': (45981, grunt, -16.9),
    'bao.strain': PREVIOUS['bao.strain'],
    'bao.slam': (46093, slam, -16.8),
    'bao.throw_fall': (46902, falling, -19.5),
}
SECONDS = {'effort.hum': 3.15, 'win.mask_babble': 3.6, 'win.tang_rise': 2.76}
APPROVED_VOICES = {key: VOICES[key] for key in (
    'intro.trill', 'intro.chatter', 'intro.bao',
    'win.tang_rise', 'win.mask_high', 'win.mask_babble', 'effort.hum',
    'bao.grunt', 'bao.strain', 'bao.slam', 'bao.throw_fall',
)}
# Keep the original audition patches available, and rebuild the current
# bank from the latest individually reviewed performance for each event.
APPROVED_VOICES.update(SELECTED_V5)


def build(out, keys, voices=VOICES):
    if out.resolve().is_relative_to(BASE.parents[2]):
        raise ValueError('Choose a scratch folder outside the repository')
    bank = json.loads((BASE/ROUTING).read_text())
    for key in keys:
        row = bank[key]
        if key in SECONDS:
            row['frames'] = [round(FS*SECONDS[key])]
        if key == 'intro.bao':
            # Keep the original shared file for the quiet pose.
            row['files'] = ['voice/intro.tang_v4.ogg']
        for take, name in enumerate(row['files']):
            frames = row['frames'][take]
            if key in voices:
                value = encode(out/name, render(key, frames, take, voices[key]))
            else:
                patch, level = GROUP[key]
                s = Object(key, take, frames)
                patch(s)
                value = write(out/name, s.finish(level+s.rng.uniform(-.4, .4)))
            row['lufs'][take] = value
            print(name, frames, value, flush=True)
    (out/ROUTING).parent.mkdir(exist_ok=True, parents=True)
    (out/ROUTING).write_text(json.dumps(bank, indent=2, sort_keys=True)+'\n')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out', required=True, type=Path)
    parser.add_argument('--approved', action='store_true', help='Rebuild the selected voices in scratch')
    parser.add_argument('keys', nargs='*')
    args = parser.parse_args()
    if args.approved and not args.keys:
        build(args.out, APPROVED_VOICES, APPROVED_VOICES)
    elif args.keys and not args.approved and set(args.keys) <= GROUP.keys() | VOICES.keys() | SELECTED_V5.keys():
        build(args.out, args.keys, VOICES | SELECTED_V5)
    else:
        parser.error('Use --approved or supply audition IDs from GROUP and VOICES')
