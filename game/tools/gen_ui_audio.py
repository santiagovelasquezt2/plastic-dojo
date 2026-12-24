"""Procedural interface and audience instruments for gen_call_audio.

All times are in milliseconds. Each patch receives a seeded Object from
the bank renderer. No recording, fitted waveform or analysis file is read.
"""
import numpy as np
from scipy import signal


def latch(s):
    """The spring catch releases, then the wooden slide rubs its guide."""
    snap = s.force(0, .28, [(1.2, .18), (3.1, .13), (6.8, .08)])
    s.ring(snap, [(351, -34, 9, 2), (575, -35, 9, 2), (1030, -29, 13, 2),
                  (1315, -22, 17, 2), (1430, -20, 17, 2), (1615, -22, 17, 2),
                  (1720, -22, 17, 2), (2030, -28, 12, 2), (2990, -31, 10, 2)])
    s.grains(2400, 4100, -28, [0,0, 3,1, 9,.71, 24,.25, 44,0], 9700)
    s.grains(4950, 8800, -29, [0,0, 3,1, 10,.76, 16,.38, 28,.11, 44,0], 12200)

    # The late sound is a cluster of short friction contacts rather
    # than a second latch strike. Keep a little pressure through the dip.
    slide = [8,0, 25,.31, 42,.23, 65,.69, 86,.76, 109,.91, 132,1, 148,.76,
             160,.4, 170,.14, 190,0]
    s.grains(745, 980, -39, slide, 1030)
    s.grains(1180, 1770, -30, slide, 2650)
    s.grains(1900, 3440, -35, slide, 3200)
    s.grains(3630, 7600, -39, slide, 4330)
    s.room(102, -20, 3990)
    s.y *= np.interp(s.t, [0, 165, 200], [1, 1, 0])**2


def bell(s):
    """Fixed-pitch modes of a struck, asymmetric metal cup."""
    # Close, weak companions make the upper partials beat independently.
    # A split mode has its own phase and decay, with no frequency glide.
    for hz, db, decay in [(524, -4, 440), (686, 0, 480), (1066, -2, 455),
                          (1605, -5, 260), (1720, -7, 230), (2104, -9, 225),
                          (3264, -3, 157), (3553, -13, 112), (4234, -17, 74)]:
        phase = 2*np.pi*hz*s.t/1000
        s.y += 10**(db/20)*np.sin(phase)*np.exp(-s.t/decay)
        if hz >= 1066:
            split = 2*np.pi*s.rng.uniform(3.1, 7.7)*s.t/1000
            s.y += 10**((db-13)/20)*np.sin(phase+split)*np.exp(-s.t/(decay*.75))
    s.grains(3000, 8100, -3, [0,0, 1,1, 3,.94, 5,.25, 12,.07, 28,0], 16800)
    s.grains(2020, 4500, -17, [0,0, 3,1, 19,.84, 64,.41, 176,.11, 302,0], 7200)
    s.room(234, -19, 6200)
    # Let the mounting absorb the last cycles before the end of the asset.
    s.y *= np.exp(-np.maximum(s.t-540, 0)**2/42000)


def tick(s):
    """A very small block. The thumb arrests the vibration after release."""
    drive = s.force(0, .4, [(2.5, .22), (6.7, .13)])
    s.ring(drive, [(310, -30, 14, 3), (510, -24, 19, 3), (1110, -28, 18, 3),
                   (1665, -30, 15, 3), (3065, -32, 12, 3)])
    s.grains(720, 3360, -36, [0,0, 3,1, 14,.59, 26,.27, 49,0], 8600)
    s.grains(3100, 7580, -36, [0,0, 4,.67, 12,1, 19,.74, 25,.37, 42,0], 11500)
    s.y = .088*np.tanh(s.y/.088)
    s.room(95, -21, 4500)
    s.y *= np.interp(s.t, [0, 34, 70, 99], [1, 1, .23, 0])


def cancel(s):
    """Broad contact at the stop, followed by a sliding release."""
    stop = s.force(0, .51, [(3.1, .25), (7.2, .14)])
    s.ring(stop, [(162, -30, 51, 4), (315, -33, 49, 3), (411, -31, 76, 3),
                  (745, -24, 73, 3), (895, -26, 59, 3), (985, -24, 86, 3),
                  (1110, -32, 42, 3), (1660, -34, 54, 2), (2975, -38, 26, 2)])
    slide = [0,0, 6,.63, 34,.56, 71,.86, 114,1, 148,.74, 193,.39, 238,.16, 294,0]
    s.grains(97, 230, -32, slide, 1310)
    s.grains(633, 1150, -32, slide, 1860)
    s.grains(1470, 4080, -40, slide, 3300)
    s.room(172, -14, 3200)


def _resonance(x, center, width, rate):
    b, a = signal.iirpeak(center, center/width, fs=rate)
    y = signal.lfilter(b, a, x)
    return y / max(np.std(y), 1.e-8)


def _shout(t, rng, index, rate):
    """One spectator. Differentiate a glottal flow pulse with an asymmetric
    opening and closure, then radiate it through parallel vocal resonances.
    """
    def drift(step):
        anchors = np.arange(0, t[-1]+step, step)
        return np.interp(t, anchors, rng.standard_normal(len(anchors)))

    register = rng.uniform(165, 365)
    crest = register*rng.uniform(1.09, 1.27)
    f0 = np.interp(t, [0, rng.uniform(68, 240), 420, 840, 1250],
                   [register*.91, crest, register*1.06, register*.93, register*.86])
    vibrato = np.sin(2*np.pi*rng.uniform(4.4, 7.2)*t*.001 + rng.uniform(0, 6.28))
    f0 *= 1 + .013*vibrato + .035*drift(51) + .019*drift(4)
    phase = (np.cumsum(f0)/rate+rng.random()) % 1.
    opening = rng.uniform(.33, .47)
    closing = rng.uniform(.08, .16)
    flow = np.where(phase < opening, .5-.5*np.cos(np.pi*phase/opening),
                    np.cos(np.pi*.5*np.clip((phase-opening)/closing, 0, 1)))
    excitation = np.diff(flow, prepend=flow[0])*rate/(2*f0)
    excitation += (.025+.22*flow)*rng.standard_normal(len(t))

    small = (register-165)/200
    f1 = 751+126*small+rng.uniform(-35, 35)
    f2 = rng.uniform(1420, 1770)
    f3 = rng.uniform(2570, 3110)
    rounded = np.clip(t/rng.uniform(415, 910), 0, 1)
    vowel = (_resonance(excitation, f1, 145, rate)*(1-.49*rounded)
             + _resonance(excitation, f1*.84, 130, rate)*(.43*rounded)
             + _resonance(excitation, f2, 235, rate)*(.61-.18*rounded)
             + _resonance(excitation, f3, 350, rate)*(.38-.16*rounded)
             + _resonance(excitation, rng.uniform(3850, 4500), 680, rate)*.17
             + _resonance(excitation, 6180, 1810, rate)*(.16-.095*rounded))
    # Early voices are already calling while the next few build up.
    delay = 0 if index < 4 else rng.uniform(9, 186)
    rise = rng.uniform(11, 36) if not delay else rng.uniform(25, 115)
    level = np.interp(t, [delay, delay+rise, 380, 660, 940, 1160],
                      [0, 1, rng.uniform(.58, 1), .71, rng.uniform(.12, .52), .01])
    return vowel*level*np.clip(.91+.14*drift(35), .42, 1.38)


def reaction(s):
    rate = round(1000/s.t[1])
    for i in range(18):
        s.y += _shout(s.t, s.rng, i, rate)
    s.y *= np.interp(s.t, [0, 165, 350, 590, 790, 985, 1100, 1220],
                     [.83, 1.15, .99, .92, .85, .62, .29, 0])
    s.room(329, -11, 3620)
    s.y *= np.interp(s.t, [0, 1070, 1250], [1, 1, 0])


def finish(s):
    """A cheering group with several distinct late head-voice calls."""
    rate = round(1000/s.t[1])
    for i in range(18):
        s.y += _shout(s.t*.88, s.rng, i, rate)
    s.y *= np.interp(s.t, [0, 185, 345, 620, 800, 990, 1160, 1310],
                     [.76, 1.14, .94, .81, .94, .88, .59, 0])
    # Staggered cheers. The dominant arch is the third harmonic of the
    # high whoop, with less pressure in the second as the mouth rounds.
    for start, duration, peak, weight in [(787, 423, 1698, .78), (846, 452, 1720, .95),
                                          (942, 378, 1615, .54)]:
        u = (s.t-start)/duration
        f3 = np.interp(u, [0, .26, .48, .73, 1], [1435, peak-45, peak, peak-83, 1477])
        f3 *= 1 + .012*np.sin(2*np.pi*2.28*u+s.rng.uniform(0, 6.28))
        phase = 2*np.pi*np.cumsum(f3)/(rate*3)
        shape = np.interp(u, [0, .21, .49, .73, 1], [0, .67, 1, .57, 0])
        s.y += weight*shape*(np.sin(phase*3)+.37*np.sin(phase)+.22*np.sin(phase*2)
                             +.16*np.sin(phase*5))
    # Many small double contacts merge into distant applause.
    taps = np.zeros_like(s.y)
    for t in s.rng.uniform(81, 1230, 162):
        for dt, strength in ((0, 1), (s.rng.uniform(6, 16), .43)):
            taps[round((t+dt)*rate/1000)] += strength*s.rng.uniform(.32, 1)
    hand = s.rng.normal(size=round(rate*.026))*np.exp(-np.arange(round(rate*.026))/(rate*.005))
    hand = signal.sosfilt(signal.butter(2, [920, 3800], 'bandpass', fs=rate, output='sos'), hand)
    s.y += .64*signal.oaconvolve(taps, hand)[:len(s.y)]
    s.damp(3150, [0,-5, 600,-7, 1100,-6])
    s.room(351, -10, 3580)
    s.y *= np.interp(s.t, [0, 1170, 1385], [1, 1, 0])


def roll(s):
    """Falling bass after the first victory impact."""
    drive = s.force(0, 1.52, [(9, .46), (16, .57), (37, .33), (71, .22)])
    s.mode(drive, 70, -9, 146, 15, bend=[0,111, 20,96, 73,76, 151,66, 248,60, 407,45])
    s.mode(drive, 36, -7, 294, 296,
           bend=[0,84, 93,62, 157,53, 245,43, 307,36, 411,31, 547,26, 723,23])
    s.mode(drive, 127, -18, 210, 19, bend=[0,156, 61,124, 160,115, 337,90, 602,68])
    s.ring(drive, [(235, -22, 172, 9), (468, -28, 112, 13), (711, -26, 130, 66),
                   (1020, -32, 98, 23), (1345, -31, 126, 13), (2910, -38, 49, 6)], split=6)
    s.grains(140, 960, -23, [0,0, 10,1, 47,.81, 112,.96, 192,.76, 340,.46,
                             478,.24, 650,.09, 805,0], 930)
    s.grains(910, 3430, -28, [0,0, 12,1, 69,.58, 130,.78, 182,.72, 244,.24, 415,.16,
                               571,.09, 669,0], 3350)
    s.grains(3100, 7650, -38, [0,0, 19,1, 75,.56, 165,.42, 209,.18, 388,.08, 501,0], 4700)
    s.room(384, -15, 3950)
    s.damp(121, [224,0, 410,-8, 600,-18, 830,-23])
    s.y *= np.interp(s.t, [0, 409, 724, 920], [1, 1, .19, 0])


def target(s):
    """Short group answer to a scoring contact."""
    rate = round(1000/s.t[1])
    for i in range(11):
        s.y += _shout(s.t*1.13, s.rng, i, rate)
    for start, f0 in ((0, 611), (205, 662), (417, 563)):
        u = s.t-start
        f = f0*np.interp(u, [0, 44, 94, 133, 205, 320], [.98, 1.04, 1.01, 1.07, .96, .86])
        phase = 2*np.pi*np.cumsum(f)/rate
        tone = np.sin(phase)+.41*np.sin(phase*2)+.23*np.sin(phase*5)
        s.y += tone*np.interp(u, [0, 19, 92, 248, 359], [0, 1, .76, .43, 0])
    s.y *= np.interp(s.t, [0, 71, 188, 320, 522, 682, 909], [1, 1.2, .85, .62, .79, .48, 0])
    s.damp(3350, [0,-4, 330,-8, 690,-4])
    s.room(264, -13, 4160)


PATCHES = {
    'menu.accept': (latch, -24.7),
    'menu.back': (cancel, -30.0),
    'menu.cursor': (tick, -33.1),
    'reward.bronze': (bell, -27.6),
    'reward.silver': (bell, -27.6),
    'crowd.big_hit': (reaction, -14.6),
    'crowd.target': (target, -19.3),
    'round.finish_cheer': (finish, -16.6),
    'round.winner_roll': (roll, -16.5),
}
