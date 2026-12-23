"""Plastic Dojo voices and interface. Run with NumPy and SciPy, no audio inputs.

Time arguments are milliseconds. The only external process is the Vorbis
encoder for longer mono cues and stereo loops. See research/audio-study-voice-ui.md for
listening notes. Never use a gameplay mix as an oscillator or noise source.
"""
import argparse
import json
from pathlib import Path
import subprocess
import zlib

import numpy as np
from scipy import signal
from scipy.interpolate import PchipInterpolator
from scipy.io import wavfile

OUT = Path(__file__).resolve().parents[1] / 'assets/audio'
FS = 44100
TAU = 2 * np.pi


def clock(ms):
    return np.arange(round(FS * ms / 1000)) * (1000 / FS)


def curve(t, levels):
    return np.interp(t, np.linspace(0, t[-1], len(levels)), levels)


def smooth(t, points, values):
    """Monotone cubic articulation without overshoot or straight-line corners."""
    return PchipInterpolator(points, values)(np.clip(t, points[0], points[-1]))


def rise(age, length):
    return np.sin(np.clip(age / length, 0, 1) * np.pi/2)**2


def release(age, duration):
    # Progressively damp the residual field, without a corner at the join.
    u = np.maximum(0, age) / duration
    return np.exp(-8 * u*u)


def finish(x, key, group, rng):
    """Convolve with a synthetic small room, leaving headroom for the return."""
    ui_sound = group == 'ui'
    length = len(x) * 1000 / FS
    t = clock(length)
    call = key.startswith('call.')
    end = 69 if call else min(length * .32, 65 if ui_sound else 145)
    if key in CRIES:
        # The last lip closure is already in the gesture. Avoid fading
        # twice and cutting away the lower register of the descending cries.
        end = 21
    attack = 4.7 if ui_sound else 12 if group in ('character', 'crowd') else 7
    x = unit(x * rise(t, attack) * release(t - length + end, end))

    # The first taps arrive from the floor and rear wall. A dense, darker
    # field takes over as reflections accumulate. RT60 is an amplitude ratio.
    rt60 = {'ui': 232, 'crowd': 276, 'sting': 251}.get(group, 255)
    duration = rt60
    if call:
        duration = 65  # keep each spoken phrase inside its scheduled slot
    elif length <= (434 if ui_sound else 389):
        duration = min(duration, 509-length)  # keep short cue PCM imports
    age = clock(duration)
    impulse = np.zeros_like(age)
    for at, gain in [(7, .57), (12, -.45), (17, .33), (26, .24), (38, -.19), (47, .14)]:
        impulse[round((at+rng.uniform(-1., 1.))*FS/1000)] = gain
    diffuse = rng.normal(size=len(age)) * rise(age-11, 21) * 10**(-3*age/rt60)
    impulse += 1.36 * diffuse / np.linalg.norm(diffuse)
    impulse = signal.sosfilt(signal.butter(2, 4500, fs=FS, output='sos'), impulse)
    impulse *= release(age-age[-1]*.74, age[-1]*.28)
    wet = signal.fftconvolve(x, impulse)
    wet *= (10**(rng.uniform(-21, -18.5)/20) * np.linalg.norm(x)
            / max(1e-9, np.linalg.norm(wet)))
    wet[:len(x)] += x
    t = clock(len(wet)*1000/FS)
    # Quiet, colored air in the room, progressively masked by the source.
    # Recede with the return even when a source has a long quiet lead-out.
    air = band(rng, t, 150, 1050) + .32*band(rng, t, 850, 3550)
    floor = .0011 * rise(t, 13) * release(t - length + end, duration + end)
    return (wet + air * floor) * release(t - t[-1] + 20, 20)


def gate(t, start, duration, attack=6, release=30):
    return np.minimum(np.clip((t - start) / attack, 0, 1), np.clip((start + duration - t) / release, 0,
                                                                   1))


def tail(t, decay, start=0, attack=1.5):
    age = np.maximum(0, t - start)
    return np.minimum(1, age / attack) * np.exp(-age / decay)


def osc(hz):
    return np.sin(TAU / FS * np.cumsum(hz))


def unit(x):
    return x / max(np.abs(x).max(), 1e-9)


def band(rng, t, lo, hi):
    filt = signal.butter(2, (lo, hi), fs=FS, btype='bandpass', output='sos')
    x = signal.sosfilt(filt, rng.normal(size=t.size))
    return x / np.std(x)


def add(dst, x, ms, gain=1):
    i = round(ms * FS / 1000)
    end = min(len(dst), i + len(x))
    if end > i:
        dst[i:end] += x[:end - i] * gain


def resonator(x, hz, width):
    # Translate the moving resonance to DC, one-pole low pass and translate
    # back. Continuous phase even when the formants move in opposite directions.
    pole = np.exp(-np.pi * width / FS)
    rot = np.exp(1j * TAU / FS * np.cumsum(hz))
    return 2 * (rot * signal.lfilter([1 - pole], [1, -pole], x * rot.conj())).real


def room(x, taps=((19, .11), (37, .064), (61, .037))):
    dark = signal.lfilter([.4], [1, -.6], x)
    for ms, gain in taps:
        add(x, dark, ms, gain)
    return x


# Formant presets, with separate closures and r-colouring for the spoken set.
TRACT = dict(a=(760, 1220, 2580),
             o=(490, 880, 2470),
             u=(330, 760, 2260),
             i=(315, 2250, 3120),
             e=(610, 1650, 2540),
             A=(810, 1580, 2670),
             E=(440, 1990, 2680),
             O=(570, 980, 2370),
             U=(460, 1150, 2470),
             x=(500, 1500, 2490),
             m=(260, 760, 2100),
             n=(295, 1550, 2430),
             r=(425, 1270, 1580),
             l=(400, 1080, 2650),
             y=(320, 2480, 3200),
             w=(275, 690, 2170),
             h=(700, 1260, 2480),
             g=(660, 1040, 2030))


def glottis(t, pitch, rng, pressure, growl=0, vibrato=6, air=.075):
    """Rosenberg flow with a moving open quotient, sampled at twice FS.

    Draw the length, excursion and closure of each cycle together. Interpolate
    back from cumulative period boundaries to keep phase continuous even
    across the register break in a rapid pitch dive.
    """
    effort = np.clip(pressure, 0., 1.)
    drift = curve(t, rng.normal(0, .014, max(2, int(t[-1]/32))))
    f = pitch * (1 + drift + .012*np.sin(t*TAU*vibrato/1000))
    position = np.cumsum(np.repeat(f, 2))/(2*FS)
    count = int(position[-1]*1.2)+10
    periods = rng.normal(1., rng.uniform(.010, .015), count)
    phase = np.interp(position, np.r_[0., np.cumsum(periods)], np.arange(count+1))
    index = phase.astype(int)
    q = phase - index
    strength = np.repeat(effort, 2)
    oq = np.clip(.74-.19*strength + rng.normal(0, .028, count)[index], .47, .84)
    peak = oq * (.64+.15*strength)
    # Half-cosine opening, quarter-cosine return, then closed. Vary the
    # alternating weak pulse in growls to avoid a fixed octave double.
    flow = np.where(q < peak, .5-.5*np.cos(np.pi*q/peak),
                    np.cos(.5*np.pi*np.clip((q-peak)/(oq-peak), 0, 1)))
    excursion = rng.normal(1, .073, count)
    excursion[1::2] *= 1 - growl*rng.uniform(.35, 1.35, count//2)
    flow *= excursion[index]
    derivative = np.diff(flow, prepend=0) * (2*FS)/np.repeat(f, 2) * .14
    source = signal.resample_poly(derivative, 1, 2)
    # Increasing pressure raises the corner and steepens closure. Blend
    # fixed filters to avoid steps as the glottis changes shape.
    soft, pressed = [signal.sosfilt(signal.butter(2, hz, fs=FS, output='sos'), source)
                     for hz in (1580, 3090)]
    source = soft + effort * (pressed-soft)
    # Airflow turbulence is strongest when the folds are open. Both the
    # turbulent and periodic components will traverse the moving tract.
    opening = np.sqrt(np.maximum(0., flow[::2]))
    jet = band(rng, t, 1150, 5300)
    rasp = band(rng, t, 315, 1750)
    return source + (air+.067*tail(t, 28)) * opening * (jet+.66*rasp)


def tract(src, centers, levels, nasal, scale=1.):
    """Parallel oral resonances coupled to a damped nasal side branch."""
    f1, f2, f3 = centers
    y = .026*src
    for hz, width, gain in zip(centers, (208, 315, 438), levels):
        y += gain * resonator(src, hz*scale, width)
    # A side cavity adds a low pole and a zero above it. The notch tracks
    # tongue and lip position, deepening in the approach to /m/ and /n/.
    notch = 510 + .28*f2
    y -= nasal * .86 * resonator(y, notch*scale, 265)
    y += nasal * .62 * resonator(src, (234+.12*f1)*scale, 130)
    return y


def vowel(t, pitch, phones, rng, *, scale=1., growl=0, air=.075, vibrato=6,
          trill=0, levels=(1., .74, .43), times=None, pressure=None):
    if times is None:
        times = np.linspace(0, t[-1], len(phones))
    if pressure is None:
        pressure = .36 + .55 * rise(t, 63) * release(t-t[-1]*.63, t[-1]*.65)
    src = glottis(t, pitch, rng, pressure, growl, vibrato, air)
    # Overlap lip and tongue gestures. Rounding anticipates a vowel by
    # ~15 ms while the jaw follows a few milliseconds behind the tongue.
    centers = []
    for i, lead in enumerate((-6, 5, 15)):
        hz = smooth(t+lead, times, [TRACT[p][i] for p in phones])
        hz *= 1+curve(t, rng.normal(0, .017, max(2, round(t[-1]/54))))
        centers.append(hz)
    nasal = smooth(t+9, times, [.93 if p in 'mn' else .11 for p in phones])
    y = tract(src, centers, levels, nasal, scale)
    if trill:
        y *= 1 - .87 * np.clip(1.5 * np.sin(TAU * t * trill / 1000), 0, 1)
    return np.tanh(1.86 * y)


# Each entry specifies length, vowel targets and F0 knots. Optional gates
# describe separate attacks, e.g. two dry ha pulses or the stutters of a laugh.
BARKS = {
    'intro.burble': (1460, 'mlomlo' * 3, [145, 211, 173, 215, 153], 12),
    'intro.trill': (1650, 'uou', [527, 585, 570, 580, 565], 16),
    'intro.chatter': (1230, 'iEi', [520, 545, 497,
                                    390], 0, [(i * 90, 65) for i in range(7)] + [(790, 285)]),
    'intro.rising_vowel': (1590, 'uua', [220, 255, 315, 465, 485]),
    'intro.hip': (1150, 'uow', [185, 233, 245, 124], 9),
    'intro.bao': (1360, 'mumo', [175, 188, 175, 230, 155]),
    'intro.mask_growl': (930, 'gag', [165, 300, 145]),
    'intro.falsetto': (1760, 'ouou', [410, 560, 600, 575, 470, 620], 0, [(0, 95), (163, 95), (330, 1120),
                                                                         (1610, 83)]),
    'intro.nasal': (1180, 'nein', [390, 500, 540, 425, 190]),
    'voice.ready_roar': (580, 'uaag', [160, 330, 302, 217, 145]),
    'voice.ready_giggle': (820, 'iEi', [581, 650, 680, 637, 520], 0, [(0, 180), (230, 170), (450, 284)]),
    'voice.ready_laugh': (850, 'eaa', [247, 236, 206, 143], 0, [(0, 137), (170, 125), (383, 125),
                                                                (636, 128)]),
    'voice.ha_pair': (403, 'aaa', [639, 536, 365, 489, 640, 566, 426, 390], 0, [(0, 99), (178, 175)]),
    'voice.squeal': (615, 'ieEi', [470, 690, 566, 390, 285]),
    'voice.whee': (620, 'wiiy', [515, 637, 710, 680, 615, 420]),
    'bao.pot_short': (215, 'me', [210, 184, 150], 0, [(0, 181)]),
    'bao.oh': (279, 'gaO', [160, 157, 220, 208], 0, [(0, 145), (105, 147)]),
    'bao.yow': (427, 'yaao', [290, 215, 320, 295]),
    'bao.grunt': (287, 'mag', [166, 150, 130]),
    'bao.throw_fall': (570, 'eAa', [290, 400, 366, 225]),
    'bao.strain': (620, 'gaen', [170, 166, 310, 290, 218], 0, [(0, 163), (155, 364)]),
    'bao.slam': (880, 'ago', [245, 221, 165, 115]),
    'effort.ninja_launch': (847, 'iiu', [310, 565, 577, 550, 510]),
    'effort.ninja_short': (563, 'nyOo', [305, 620, 581, 511, 577]),
    'win.tang_rise': (2130, 'ieAem', [340, 430, 394, 361, 235]),
    'win.tang_reply': (2440, 'oaggnen', [140, 199, 182, 240, 215, 163], 0, [(0, 1090), (1290, 1080)]),
    'win.mask_babble': (2320, 'gOomgOa', [145, 210, 195, 169, 145], 14, [(0, 1420), (1580, 95),
                                                                         (1840, 95), (2100, 95)]),
    'win.mask_roar': (3850, 'gaoo', [125, 215, 250, 198, 152, 121], 0, [(0, 1680), (2240, 290),
                                                                        (3020, 290)]),
    'win.mask_high': (980, 'eii', [460, 593, 610, 540], 13),
    'promo.laugh': (1890, 'aaa', [320, 270, 259, 205, 175], 0, [(0, 170), (575, 150), (805, 160),
                                                                (1095, 174), (1455, 175)]),
    'promo.charge': (2030, 'haAe', [250, 490, 520, 497, 364]),
}


# Time, F0, F1, F2, F3, pressure. Targets use the stable regions across
# repeated performances. The late drum in Yeah is excluded.
CRIES = {
    'voice.ouch': (470, [
        (0, 350, 910, 1550, 2430, 0), (27, 375, 858, 1470, 2390, .65),
        (83, 419, 814, 1290, 2320, .92), (121, 382, 755, 1150, 2250, 1),
        (169, 373, 760, 1115, 2260, .87), (218, 338, 692, 1025, 2100, .74),
        (256, 262, 549, 857, 1920, .8), (316, 247, 506, 787, 1820, .59),
        (372, 222, 432, 740, 1760, 0)]),
    'voice.yeah': (490, [
        (0, 401, 450, 2270, 3090, 0), (29, 454, 581, 2200, 3010, .52),
        (60, 510, 893, 2070, 2880, .65), (93, 540, 1110, 1920, 2730, 1),
        (134, 533, 1160, 1910, 2770, .83), (196, 506, 1030, 1930, 2780, .52),
        (286, 466, 954, 1830, 2710, .217), (366, 421, 861, 1790, 2680, .10),
        (423, 298, 736, 1850, 2530, 0)]),
    'voice.fall': (535, [
        (0, 636, 745, 1420, 2850, 0), (38, 684, 721, 1320, 2700, 1),
        (87, 649, 657, 1285, 2420, .79), (158, 572, 721, 1480, 2510, .64),
        (241, 449, 851, 1410, 2380, .81), (286, 355, 760, 1300, 2300, .9),
        (365, 259, 604, 1125, 2250, .55), (445, 222, 443, 1095, 2150, .35),
        (491, 194, 365, 798, 1905, 0)]),
    'voice.ow_high': (510, [
        (0, 546, 573, 1170, 2520, 0), (39, 511, 648, 1215, 2630, .72),
        (88, 469, 713, 1280, 2540, .61), (150, 542, 681, 1160, 2400, .78),
        (212, 607, 684, 1212, 2270, .97), (315, 614, 604, 1140, 2150, 1),
        (364, 627, 579, 1060, 2100, .93), (419, 595, 488, 941, 2080, .71),
        (472, 536, 436, 829, 1970, .32), (499, 461, 365, 736, 1840, 0)]),
    'voice.oof': (315, [
        (0, 403, 510, 1170, 2650, 0), (19, 464, 653, 1280, 3170, .61),
        (81, 475, 587, 1130, 3290, .62), (119, 520, 568, 1060, 3370, .83),
        (187, 531, 511, 1000, 3310, 1), (223, 527, 498, 872, 3160, .87),
        (270, 535, 407, 787, 2980, .67), (311, 428, 333, 724, 1880, 0)])
}


def cry(key, take, rng):
    """Three performances of each gesture. Pitch and tract move independently."""
    ms, gesture = CRIES[key]
    t = clock(ms)
    knots = np.array(gesture, dtype=float).T
    knots[0, 1:-1] += rng.uniform(-4.5, 4.5, knots.shape[1]-2)
    knots[1] *= [1, .936, 1.059][take] * rng.uniform(.988, 1.012, len(knots[1]))
    knots[2:5] *= [1., .967, 1.051][take] * rng.uniform(.98, 1.02, (3, 1))
    knots[5] *= rng.uniform(.94, 1.06, len(knots[5]))
    pitch, f1, f2, f3, pressure = [smooth(t, knots[0], a) for a in knots[1:]]
    pain = key == 'voice.ouch'
    yeah = key == 'voice.yeah'
    fall = key == 'voice.fall'
    air, growl, gains = {
        'voice.ouch': (.174, .31, (.86, .57, .88)),
        'voice.yeah': (.094, .07, (1.11, .51, .95)),
        'voice.fall': (.131, .18, (1.16, .48, .56)),
        'voice.ow_high': (.128, .08, (1.1, .44, .65)),
        'voice.oof': (.15, .115, (.95, .56, .34)),
    }[key]
    src = glottis(t, pitch, rng, pressure, growl, rng.uniform(5., 7.), air)
    # A small anticipatory lip movement precedes the chin and changes
    # the upper bands before the open vowel has disappeared.
    f3 = np.interp(t+14, t, f3)
    f2 = np.interp(t+7, t, f2)
    nasal = .12 + .26*(1-pressure) + (.13 if pain else 0.)
    y = tract(src, (f1, f2, f3), gains, nasal)
    # Turbulent radiation and the broad neck resonance carry through the
    # glottal closures, becoming more prominent as the shout breaks up.
    chest = band(rng, t, 185, 465)
    breath = band(rng, t, 1160, 4660)
    y += (.084 if pain else .027)*chest + (.055 if pain else .029)*breath
    if pain:
        y += .27 * resonator(src, pitch*.96, 205)
        y += .118 * band(rng, t, 415, 1360)
        # Round and then close the lips, without a separate noise release.
        # As the lips close, attenuate the upper bands before F0 drops.
        muffled = signal.sosfilt(signal.butter(3, 1110, fs=FS, output='sos'), y)
        y += rise(t-257, 65)*(muffled-y)
        pressure *= 1 - .27 * rise(t-304, 65)
    if yeah:
        y += .15 * resonator(src, pitch, 180)
        y += .061 * band(rng, t, 1240, 2350)
    if fall:
        y += .96 * resonator(src, 1220+125*np.sin(.024*t), 233) * rise(t-174, 95)
        y += .057 * band(rng, t, 975, 1500) * rise(t-154, 66)
        pressure *= .85 + .15*np.cos(.008 * TAU * (t-38))
        pressure *= 1 - .38*rise(t-48, 51)*(1-rise(t-179, 67))
    if key == 'voice.ow_high':
        # Open the back of the tract on the long rising part of the exclamation.
        y += .038 * band(rng, t, 2040, 3870) * (1-rise(t-183, 172))
    if key == 'voice.oof':
        y += .061 * band(rng, t, 1270, 3490) * (1-rise(t-75, 140))
        # Upper teeth meet the lip as voicing recedes.
        y += .066 * band(rng, t, 995, 3300) * rise(t-169, 79)
    # A brief, damped lip separation in front of the first pitched cycle.
    y = np.tanh(1.92*y)*pressure
    if pain:
        y = signal.sosfilt(signal.butter(2, 3950, fs=FS, output='sos'), y)
    y += .026 * band(rng, t, 570, 2170) * tail(t, 17, 0, 5)
    cutoff = 3410 if pain else 3630 if yeah else 4020
    return signal.sosfilt(signal.butter(3, cutoff, fs=FS, output='sos'), y)


def bark(key, take, rng):
    ms, phones, contour, *extras = BARKS[key]
    t = clock(ms)
    trill = extras[0] if extras else 0
    pulses = extras[1] if len(extras) > 1 else []
    if not pulses:
        pulses = [(0, ms - min(55, ms * .12))]
    times = np.linspace(0, ms, len(contour))
    if key.startswith('effort.ninja'):
        times[1] = 90 if key.endswith('launch') else 65
    if key == 'effort.ninja_short':
        times = [0, 65, 171, 351, 477]
    if key == 'intro.trill':
        times = [0, 210, 550, 1100, 1510]
        contour = [483, 646, 528, 603, 545]
    pitch = smooth(t, times, contour) * [1, .91, 1.075][take]
    tract = [1, .95, 1.12][take]
    bright = key.endswith(('whee', 'chatter', 'squeal', 'giggle', 'rise'))
    rough = key.endswith(('growl', 'roar', 'grunt', 'strain', 'slam', 'charge'))
    options = {
        'effort.ninja_short': [0, 44, 116, 392],
        'voice.whee': [0, 91, 197, 402],
        'bao.yow': [0, 15, 134, 324],
        'voice.ready_roar': [0, 110, 311, 526]
    }
    if key == 'effort.ninja_short':
        tract *= 1.22
    if key == 'voice.whee':
        tract = [1.055, 1.024, 1.081][take]
    env = np.zeros_like(t)
    for i, (start, duration) in enumerate(pulses):
        decay = .77**i if key.endswith(('laugh', 'roar', 'babble')) else 1
        env += decay * gate(t, start, duration, rng.uniform(14, 23), min(duration * .4, 138))
    y = vowel(t,
              pitch,
              phones,
              rng,
              scale=tract,
              pressure=env,
              trill=trill,
              times=options.get(key),
              vibrato=8 if key == 'voice.whee' else (7 if bright else 5.6),
              growl=.49 if rough else .04,
              air=.19 if key.endswith(('pot_short', 'ha_pair')) else .067,
              levels=(.87, .91, 1.15) if bright else (1, .76, .39))
    # Short, bright turbulent edge on constricted throats.
    if key.startswith('bao.') or key.endswith(
        ('laugh', 'burble', 'rising_vowel', 'bao', 'tang_rise', 'mask_high', 'charge')):
        y = np.tanh(1.5 * (y + .72 * signal.lfilter([1, -1], [1, -.81], y)))
        edge = .102 if key.endswith('pot_short') else .039
        if key.endswith(('laugh', 'grunt', 'rising_vowel', 'oh')):
            edge = .063
        y += edge * band(rng, t, 2150, 4850) * (.36 + .64 * tail(t, 210))
    # Add an independent turbulent jet at the constriction. The fast
    # breath modulation stops a high cry from turning into a steady reed.
    if key.startswith(('voice.', 'effort.', 'intro.')):
        rush = band(rng, t, 1450, 4420)
        y += .025 * rush * (.6 + .4 * np.sin(TAU * t * .027))
        y += .042 * band(rng, t, 630, 1870) * tail(t, 135)
    y *= env
    if key in ('voice.ha_pair', 'bao.grunt'):
        for at, duration in pulses:
            y += .041 * band(rng, t, 1320, 3690) * tail(t, 34, at, 10)
    last = sum(pulses[-1])
    y += .016 * band(rng, t, 835, 3800) * tail(t, 44, max(0, last - 67), 21)
    if key.endswith(('grunt', 'oh', 'pot_short', 'ha_pair', 'ready_roar')):
        y = np.tanh(1.79 * y)
    if key == 'voice.whee':
        y = signal.sosfilt(signal.butter(5, 3650, fs=FS, output='sos'), y)
    elif bright or key.startswith('effort.'):
        y = signal.sosfilt(signal.butter(3, 4175, fs=FS, output='sos'), y)
    return signal.sosfilt(signal.butter(2, 4660, fs=FS, output='sos'), y)


def hum(rng):
    # Exactly periodic after the 180 ms lead-in, 153 cycles per loop.
    t = clock(180 + 153000 / 91.8)
    phase = TAU * 153 * (np.arange(len(t)) - 7938) / (len(t) - 7938)
    cycle = phase / 153
    phase += .92 * np.sin(cycle) + .16 * np.sin(4 * cycle) + .052 * np.sin(9 * cycle)
    # Beating at 1.2 and 3 Hz and a nasal breath. Window the air at the
    # loop seam, keeping all tonal components periodic across the splice.
    y = .5 * np.sin(phase) + (1 + .16 * np.cos(2 * cycle)) * np.sin(2 * phase)
    y += (.83 + .16 * np.cos(5 * cycle)) * np.sin(3 * phase) + .19 * np.sin(4 * phase)
    y += .18 * np.sin(2 * phase + 3 * cycle) + .14 * np.sin(3 * phase - 2 * cycle)
    air = .047 * band(rng, t, 380, 850) + .017 * band(rng, t, 1210, 2640)
    y += air * np.minimum(1, 18 * np.sin(cycle / 2)**2)
    return np.minimum(1, t / 180) * y * (.88 + .11 * np.cos(2 * cycle))


# Hand-scored English phones. Capitals include consonant gestures,
# a dot is silence. Digits specify the duration of the preceding segment.
LINES = {
    'promo.credit':
    (3310, [165, 225, 190, 221, 196, 125],
     'S100 o145 u55 n80 i150 .80 K60 x90 m66 P55 y50 u165 T45 r115 .90 e91 n64 T55 r81 T55 e130 E80 n80 m65 x72 n71 T40 .100 P72 r70 e130 Z68 x70 n65 T45 S130'
     ),
    'promo.claim':
    (2690, [175, 247, 194, 236, 177, 132],
     'D50 x80 .30 K60 r90 e180 E91 Z75 i90 x82 S84 T48 .70 K62 a127 n70 F119 u170 .70 P60 a133 r97 T65 i105 .70 G55 e155 E91 m130'
     ),
    'promo.echo': (1090, [220, 136, 115], 'e160 V79 r123 .705'),
    'promo.challenge':
    (3640, [185, 260, 202, 180, 240, 208, 190, 245, 420],
     'y90 u231 .400 H95 E130 n79 K70 y55 u105 .53 r88 A130 G57 D60 O180 l84 Z76 .82 K57 A82 n73 D55 i75 F87 i211 T56 .40 m83 i505'
     ),
    'promo.elastic': (1510, [220, 392, 267, 310, 171],
                      'a125 E60 .60 S106 n66 A157 P66 .60 y43 O62 r59 E54 l58 A169 S103 T64 E92 K67'),
    'promo.duel': (1120, [175, 194, 183, 290,
                          222], 'y62 u158 w78 a96 n52 T52 x58 .40 F120 a191 E107 T76'),
    'promo.chi':
    (3990, [176, 190, 165, 220, 325, 317, 239, 119],
     'E130 T55 S107 .90 O193 l82 .82 x120 B71 a173 u90 T67 .170 T57 J160 i500 .240 P85 a333 u171 r311 .260'
     ),
    'promo.motion': (2620, [310, 227, 351, 268, 200],
                     'J160 e180 E130 K80 .350 y75 A210 n120 K80 .100 A103 n112 D58 .230 a560 .160'),
    'promo.customize':
    (3090, [187, 243, 186, 230, 320, 218, 183, 134],
     'K70 a142 S103 T64 x79 m69 a147 E91 Z94 .65 y67 O110 r54 o200 u93 n88 .145 r75 A116 G59 D61 O121 l99 K55 A86 r73 x64 K57 T56 r151'
     ),
    'promo.aside': (1050, [390, 449, 405], 'y60 u109 w56 a90 n48 T45 S82 x90 m62 x55 V50 .52 n130'),
    'promo.players': (2040, [193, 203, 268, 300, 225, 166],
                      'w60 E67 H44 a95 P69 T65 u98 F88 O264 r75 .50 P65 l56 e155 E75 r112 Z92 .408'),
    'promo.title':
    (4150, [256, 193, 310, 187, 194, 318, 220, 278],
     'r106 A204 G73 D67 O236 l101 K63 a150 n109 F144 u310 .450 F127 E119 S92 T45 S88 x73 V56 P91 l85 A215 S153 T85 E184 K112'
     ),
    'call.round': (680, [132, 179, 145, 103], 'r106 a175 u125 n94 D76 .80'),
    'call.fight': (690, [145, 191, 219, 203, 127], 'F118 a242 E144 .44 T84 .52'),
    'call.ko': (970, [141, 203, 182, 127, 214, 176, 103], 'K84 e128 i111 .086 O137 o122 u164 .78'),
    'call.finish': (790, [171, 195, 148, 107], 'F125 E146 n104 E138 J206 .68'),
    'call.winner': (840, [122, 187, 207, 155, 145, 99], 'w83 E223 n127 x93 r181 .89'),
    'call.bronze': (760, [132, 174, 105], 'B74 r98 O226 n105 Z145 .98'),
    'call.silver': (810, [136, 196, 106], 'S136 E187 l80 V90 r229 .75'),
    'call.gold': (730, [131, 193, 123], 'G81 o181 u132 l122 D86 .107'),
    'call.plastic': (850, [145, 203, 185, 125], 'P88 l68 A176 S136 T84 E139 K97 .55'),
}
CONSONANTS = {
    'S': (4100, 9100),
    'J': (1900, 5800),
    'H': (1350, 7200),
    'F': (1650, 8700),
    'V': (800, 5200),
    'Z': (3400, 8100),
    'K': (1390, 4300),
    'G': (1280, 3300),
    'P': (405, 2800),
    'B': (210, 1670),
    'T': (3100, 8500),
    'D': (2140, 6100)
}


def speak(key, rng):
    ms, pitch, score = LINES[key]
    # End the dry phrase before the next scheduled call. The diffuse
    # return in finish() takes the last 65 ms of the original time slot.
    if key.startswith('call.'):
        ms -= 65
    t = clock(ms)
    phones = [p[0] for p in score.split()]
    lengths = np.array([float(p[1:]) for p in score.split()])
    starts = ms * np.r_[0, np.cumsum(lengths)] / sum(lengths)
    env, noise = np.zeros_like(t), np.zeros_like(t)
    targets, times = [], []
    for p, start, end in zip(phones, starts, starts[1:]):
        duration = end - start
        if p in TRACT:
            # Anticipate each vowel and carry the previous one through a
            # voiced transition. m/n are dark and quieter than the nucleus.
            transition = min(44, duration * .43)
            targets.extend([p, p])
            times.extend([start + transition, end - transition])
            gain = .53 if p in 'mn' else (.71 if p in 'wlrxy' else 1)
            env += gain * gate(t, start - 10, duration + 20, 20, 20)
        elif p in CONSONANTS:
            stop = p in 'KGPBTD'
            attack = duration * .35 if stop else 0
            burst = band(rng, clock(duration), *CONSONANTS[p])
            local = clock(duration)
            amp = .057 if p in 'SJZ' else .075
            if stop:
                burst *= tail(local, 22, attack, 4) * 1.88
                # The cavity vents as the stop opens, anticipating the vowel.
                cavity = band(rng, local, 685, 2160)
                burst += .41*cavity*tail(local, 31, attack+6, 8)
            if p in 'VZGBD':
                env += .27 * gate(t, start, duration, 7, 18)
            add(noise, burst * gate(local, 0, duration, 9, 13), start, amp)
    y = vowel(t,
              smooth(t, np.linspace(0, ms, len(pitch)), pitch),
              targets,
              rng,
              times=times,
              pressure=env,
              scale=.95 if key.startswith('call.') else 1.06,
              growl=.18 if key.startswith('call.') else 0,
              air=.048)
    # Lip radiation and consonant noise give fricatives room over the score.
    y += .68 * signal.lfilter([1, -1], [1, -.72], y)
    # Preserve an audible nasal bar through n and m and give stop
    # consonants a lower cavity resonance alongside the burst.
    for p, start, end in zip(phones, starts, starts[1:]):
        if p in 'mn':
            y += .16 * resonator(y, np.full_like(t, 272.), 143) * gate(t, start, end - start, 11, 21)
        if p in 'GKDPB':
            at = start + (end - start) * .35
            noise += .18 * tail(t, 21, at, 4) * osc(449 + 80*np.exp(-np.maximum(t-at, 0)/19))
    if key.startswith('call.'):
        y += .061*band(rng, t, 790, 3050)*rise(t, 25)*release(t-ms*.74, ms*.29)
    y = np.tanh((env * y + 1.45 * noise) * 1.39)
    if key == 'promo.echo':
        y += .085 * band(rng, t, 1600, 3900) * gate(t, 0, 362, 25, 104)
    if key in ('promo.echo', 'promo.players'):
        copy = y.copy()
        if key.endswith('players'):
            copy[t < 1170] = 0
        add(y, signal.lfilter([.29], [1, -.71], copy), 450 if key.endswith('echo') else 320, .55)
    y = signal.sosfilt(signal.butter(3, 6500, fs=FS, output='sos'), y)
    return y


def metal(t, modes, start=0, attack=4, bend=.023):
    """Strike modes relax at different rates as the surface loses tension."""
    age = np.maximum(0, t-start)
    y = np.zeros_like(t)
    for i, (hz, level, decay) in enumerate(modes):
        f = hz * (1 + bend * np.exp(-age / (24 + 5*i)))
        f *= 1 - .009*(1 - np.exp(-age / (.85*decay)))
        # A second, slightly off-axis vibration beats against the main
        # one. Keep the authored bend on the short UI and medal contacts.
        phase = TAU/FS * np.cumsum(f)
        detune = 1.7 + (i % 4)*.69
        vibration = .83*np.sin(phase) + .26*np.sin(phase + detune*TAU*age/1000 + .5*i)
        y += level * tail(t, decay / (1+hz/11000), start, attack) * vibration
    return y


def modal_bank(t, rng, modes, start=0, attack=5, cents=30):
    """Split flexural modes. Each row gives frequency, drive and T60 in ms.

    Local shell asymmetry splits a resonance into two partners. The mallet
    compresses the shell on contact. Rapid tension relaxation and a much
    smaller random drift alter the beat rate independently for each mode.
    """
    y = np.zeros_like(t)
    age = np.maximum(0, t-start)
    for hz, drive, rt60 in modes:
        shift = rng.uniform(1.5, 4)
        sag = (2**(cents/1200)-1)*np.exp(-age/rng.uniform(15, 25))
        wander = curve(t, rng.normal(0., .0019, max(2, int(t[-1]/33))))
        phase = TAU/FS * np.cumsum(hz*(1+sag+wander))
        split = TAU * shift * age/1000
        strike = rise(age, attack*rng.uniform(.78, 1.24))
        angle = rng.uniform(-np.pi, np.pi)
        pair = np.sin(phase-split+angle)
        pair += rng.uniform(.37, .78) * np.sin(phase+split+angle+rng.uniform(-1.6, 1.6))
        y += drive * strike * pair * 10**(-3*age/rt60)
    return y


def diffuse(x, delays=(173, 281, 461, 683)):
    """Cascade of unity-magnitude Schroeder allpasses. Delays in samples."""
    for lag, gain in zip(delays, (.68, -.63, .57, -.51)):
        a = np.zeros(lag+1)
        a[0], a[-1] = 1, gain
        x = signal.lfilter(a[::-1], a, x)
    return x


def gong(rng):
    t = clock(1390)
    # Retain the long, descending flexural ridge shared by the captures.
    # Couple it to a much less pitched veneer of ringing metal.
    center = smooth(t, [0, 135, 310, 436, 575, 805], [297, 290, 285, 278, 278, 268])
    modes = [(181, .21, 720), (center, .49, 831), (465, .15, 677),
             (591, .21, 655), (752, .19, 635), (992, .28, 590),
             (1064, .14, 523), (1102, .33, 530), (1128, .23, 485),
             (1166, .33, 501), (1289, .20, 441), (1664, .31, 449),
             (1688, .16, 430), (1879, .32, 415), (1953, .13, 387),
             (2040, .16, 355), (2899, .18, 257), (2932, .14, 233)]
    y = modal_bank(t, rng, modes, attack=18)
    mallet = osc(73 + 109*np.exp(-t/25)) + .48*band(rng, t, 52, 242)
    y += 1.16 * mallet * tail(t, 43, 0, 12)
    y += .15 * band(rng, t, 645, 3970) * tail(t, 41, 0, 8)
    # Energy transfer into the rim broadens the attack and outlasts the
    # direct strike. The few returning partials are driven by colored air.
    halo = np.zeros_like(t)
    for lo, hi, gain, decay in [(103, 288, .174, 343), (538, 831, .163, 287),
                                (948, 1300, .21, 224), (1520, 2130, .159, 209),
                                (2450, 7590, .115, 291)]:
        halo += gain * band(rng, t, lo, hi) * tail(t, decay, 8, 83)
    # Delayed return from the rim sustains a second, less coherent
    # cluster. The higher modes damp out before the bending bass.
    coupling = rise(t-37, 94) * release(t-367, 541)
    body = .201*osc(center+.65) + .073*osc(center-1.65)
    body += .13*resonator(band(rng, t, 198, 372), center, 27)
    y += body * coupling
    for hz, gain in [(1105, .27), (1166, .16), (1677, .194), (1873, .166), (2929, .126)]:
        motion = hz*(1+.006*np.sin(.027*t)) + curve(t, rng.normal(0, 4, 42))
        shimmer = resonator(band(rng, t, hz-120, hz+120), motion, 52)
        y += gain*shimmer*rise(t-25, 69)*release(t-263, 304)
    halo += .35*resonator(band(rng, t, 198, 372), center, 25)*tail(t, 355, 41, 133)
    y += diffuse(halo) * release(t-832, 673)
    return np.tanh(.68*y)


def double_hit(rng, ko=False):
    t = clock(1820 if ko else 1590)
    # Shared bass figure. The separated hammer contacts and final roll
    # have independent pitch glides, but excite the same shell.
    y = .21 * tail(t, 7, 0, 5) * band(rng, t, 1900, 6600)
    for start, f, end, decay, gain, rise_ms in [(0, 125, 65, 155, 1, 62),
                                                (456, 103, 70, 138, .46, 82),
                                                (704, 46, 25, 193, .77, 96)]:
        age = np.maximum(t - start, 0)
        hz = end + (f-end)*np.exp(-age/(24 if not start else 69))
        hz -= (5 if start == 704 else 13) * (1-np.exp(-np.maximum(age-131, 0)/110))
        hz += 1.27 * curve(t, rng.normal(size=round(t[-1]/27)))
        y += gain * tail(t, decay, start, rise_ms) * np.tanh(1.51*osc(hz))
    y += .46 * tail(t, 57, 0, 11) * osc(62 + 90*np.exp(-t/14))
    y += .084 * osc(95 + 45*np.exp(-t/350)) * tail(t, 480, 0, 17)
    y *= release(t-944, 499)
    y += modal_bank(t, rng, [(219, .26, 372), (719, .14, 230), (1200, .09, 161)],
                    attack=8, cents=177)
    crunch = .26 * band(rng, t, 2360, 4460) * tail(t, 64, 2, 11)
    crunch += .15 * band(rng, t, 280, 2080) * tail(t, 126, 24, 32)
    crunch += .079 * band(rng, t, 411, 1350) * tail(t, 137, 252, 87)
    y += (1.17 if ko else .65) * crunch
    # Slow, irregular coupling from the impacts into a broad body. Both
    # the wood and the higher brass are sustained by the same impacts.
    body = .108 * band(rng, t, 138, 565) + .091 * band(rng, t, 390, 940)
    body *= curve(t, rng.uniform(.37, 1., round(t[-1]/25)))
    y += body * rise(t-50, 146) * (.79+.21*rise(t-450, 210)) * release(t-786, 722)
    for at in (27, 247, 365, 427, 518, 631, 772, 918):
        y += .078 * tail(t, 47, at, 8) * band(rng, t, 160, 773)
    shell = [(206, .065, 1940), (379, .044, 1830), (525, .055, 1690),
             (683, .041, 1560), (845, .024, 1410), (989, .021, 1320)]
    for onset, strength in [(0, .81), (457, .55), (719, .93)]:
        y += strength * modal_bank(t, rng, shell, onset, 45, 65)
    fan = np.zeros_like(t)
    for lo, hi, gain in [(770, 1730, .023), (1240, 2750, .022), (2160, 4250, .019)]:
        fan += gain*band(rng, t, lo, hi)
    if ko:
        fan += .029 * band(rng, t, 2960, 6990)
    # Changing the impulse time and T60 of each cluster keeps the upper
    # wash attached to the tam-tam throughout the secondary roll.
    for onset in (166, 435, 646, 832):
        modes = [(hz, rng.uniform(.004, .011), 1430-.21*hz)
                 for hz in rng.uniform(1110, 3300, 9)]
        fan += modal_bank(t, rng, modes, onset, 85, 44)
    swell = rise(t-198, 413) * np.exp(-np.maximum(0, t-682)/359)
    y += diffuse(fan) * swell * (1 if ko else .64)
    return np.tanh(1.58*y) * release(t-1230, 562)


# Short mechanical transients share a wooden shell and a dry spring click.
UI_MS = {
    'menu.cursor': 105,
    'menu.accept': 330,
    'menu.arena': 295,
    'menu.mode_focus': 225,
    'menu.fighter_cycle': 155,
    'menu.ready': 245,
    'menu.launch': 680,
    'menu.back': 130,
    'menu.mode_cycle': 220,
    'menu.online_prompt': 100,
    'editor.move': 98,
    'editor.apply': 165,
    'editor.slot': 103,
    'lesson.page': 104,
    'lesson.show': 110,
    'challenge.page': 145,
    'challenge.release': 500,
    'pause.open': 110,
    'score.bar': 526,
    'score.target': 260,
    'score.return': 435,
    'results.rattle': 810,
    'round.reveal': 260,
    'timer.last_ten': 45,
    'hazard.sails': 300,
    'hazard.pendulum': 85,
    'hazard.wheel': 480,
}
ACCEPTS = ['editor.save', 'pause.resume', 'pause.end', 'post.stats', 'post.retry_menu', 'post.save']


def commit_sound(rng, t):
    """One spring click into a wooden catch. The scrape overlaps the snap."""
    a = rng.uniform(.984, 1.018)
    modes = [(73, .43, 179), (185*a, .18, 145), (665*a, .103, 122),
             (864*a, .084, 109), (1540*a, .112, 95), (2110*a, .058, 74)]
    y = modal_bank(t, rng, modes, attack=5, cents=285)
    click = band(rng, t, 810, 5460)
    y += click * (.366*tail(t, 8, 0, 4) + .027*tail(t, 40, 0, 5))
    start = rng.uniform(15, 20)
    # The second pressure maximum under the scrape is also present in the
    # menu and save examples. The low piston relaxes into the 73 Hz band.
    y += .24 * tail(t, 42, 12, 32)*osc(73+27*np.exp(-t/37))
    y += 1.24 * tail(t, 73, 97, 60) * osc(65 + 23*np.exp(-np.maximum(t-122, 0)/51))
    shell = modal_bank(t, rng, [(178, .21, 380), (627*a, .102, 334),
                                (813*a, .137, 283), (995*a, .076, 272)],
                       start=start, attack=48, cents=101)
    rub = .066*band(rng, t, 550, 1150) + .081*band(rng, t, 1280, 1840)
    rub += .059*band(rng, t, 1100, 3320) + .065*band(rng, t, 3100, 7540)
    rub += .052*osc(1424*a + 338*np.exp(-np.maximum(t-start, 0)/76))
    y += shell + rub*rise(t-start, 96)**1.32*release(t-127, 108)
    y += .038 * band(rng, t, 145, 364) * rise(t-start, 49)*release(t-128, 206)
    y += .049 * band(rng, t, 578, 1210) * tail(t, 78, 150, 30)
    return signal.sosfilt(signal.butter(2, 6780, fs=FS, output='sos'), y)


def bar_chime(rng, t):
    """A damped metal bar coupled to a wooden support."""
    # The central mode stays at F#5 after the brief compression. The two
    # 668/744 ridges recur even in the tutorial, with a quieter 1192 mode.
    y = modal_bank(t, rng, [(591, .40, 212), (668, .27, 237), (901, .096, 177),
                            (1192, .092, 140), (1468, .22, 136), (2362, .083, 125),
                            (3329, .064, 98)], attack=6, cents=14)
    carrier = osc(744 + 5*np.exp(-t/9))
    y += carrier * rise(t, 7) * 10**(-3*t/242)
    # Sympathetic vibration continues under the grip. Transfer some energy
    # back to the bar over the 40–300 ms plateau seen in repeated takes.
    coupling = rise(t-6, 42) * release(t-233, 143)
    y += coupling * (.405*carrier + .141*osc(668+5.5*np.sin(t*.043)))
    y += coupling * (.077*osc(745.9+.68*np.sin(t*.039)) + .072*osc(1192+7*np.sin(.041*t)))
    y += coupling * (.067*osc(902+7*np.sin(.035*t)) + .047*osc(1468+5*np.sin(.055*t)))
    y += coupling * .047*osc(2388+17*np.sin(.045*t)) * np.exp(-t/289)
    wood = band(rng, t, 176, 407) + .8*osc(196+163*np.exp(-t/15))
    y += .36 * wood * tail(t, 25, 0, 5)
    y += .137 * band(rng, t, 510, 5940) * tail(t, 23, 0, 5)
    y += .115 * band(rng, t, 535, 1030) * tail(t, 142, 0, 12)
    y += .039 * band(rng, t, 124, 470) * coupling
    y += .079 * band(rng, t, 1120, 3920) * coupling * np.exp(-t/220)
    y += .058 * band(rng, t, 1780, 4860) * tail(t, 140, 3, 19)
    return signal.sosfilt(signal.butter(3, 5150, fs=FS, output='sos'), np.tanh(1.28*y))


def ui(key, rng):
    t = clock(UI_MS[key])
    if key == 'menu.accept':
        return np.tanh(1.15 * commit_sound(rng, t))
    if key == 'score.bar':
        return bar_chime(rng, t)
    y = np.zeros_like(t)

    def chip(lo, hi, decay, start=0):
        return tail(t, decay, start, 3.9) * band(rng, t, lo, hi)

    def sweep(start, end, width, decay):
        return tail(t, decay, 0, 7) * resonator(rng.normal(size=len(t)), curve(t, [start, end]), width)

    if key == 'menu.cursor':
        # Short spring and softer contact against the wooden shell.
        a = rng.uniform(.985, 1.016)
        y += modal_bank(t, rng, [(186, .35, 175), (329, .18, 145), (520*a, .34, 132),
                                 (881*a, .22, 115), (1090*a, .39, 103),
                                 (1700*a, .37, 78)], attack=5, cents=67)
        y += .32*chip(2040, 5730, 13, 6) + .17*chip(441, 1208, 36, 7)
        y += .105*chip(975, 3860, 38, 9)
    elif key == 'lesson.page':
        y += metal(t, [(455, 1, 28), (1520, .54, 18)]) + .26 * chip(1960, 4280, 9, 6)
        y += .14 * chip(460, 1320, 46, 13)
    elif key == 'menu.arena':
        for i in (0, 29, 73, 107, 185):
            y += metal(t, [(280, .7, 41), (890, .38, 29),
                           (2110, .23, 16)], i) + .22 * chip(600, 3700, 7, i)
        y += .67 * sweep(1600, 480, 320, 152)
    elif key == 'menu.fighter_cycle':
        y += metal(t, [(135, .78, 54), (295, .42, 48)]) + .29 * chip(425, 3480, 19)
        y += .51 * osc(curve(t, [364, 538, 689, 288, 263])) * gate(t, 8, 125, 39, 42)
        y += .24 * chip(456, 890, 45, 38)
    elif key == 'menu.ready':
        y += (sweep(245, 1970, 520, 161) * .52 + metal(t, [(170, .44, 105)])) * gate(
            t, 0, 149, 12, 13) + metal(t, [(94, 1.34, 54)], 134)
    elif key == 'menu.launch':
        y += metal(t, [(47, 1, 186)],
                   bend=.98) + .26 * chip(155, 1790, 46) + 1.65 * sweep(1900, 220, 410, 225)
        y = room(y, ((70, .16), ))
    elif key == 'menu.mode_focus':
        y += metal(t, [(155, .7, 54), (627, .21, 53)], bend=2) + .26 * chip(1050, 1580, 39)
    elif key == 'editor.apply':
        y += metal(t, [(181, .76, 21), (369, .73, 14)], bend=.32) + .45 * chip(2450, 5690, 7, 2)
        y += .079 * chip(1160, 4500, 34, 16) + .19 * chip(220, 650, 18, 21)
        y += metal(t, [(481, .47, 9), (716, .48, 8)], 2, 1, .58)
    elif key in ('menu.back', 'pause.open', 'lesson.show', 'hazard.sails'):
        y += sweep(735, 275, 175, 91) * gate(t, 0, t[-1], 12, 44)
    elif key in ('score.target', 'challenge.release'):
        hz = {
            'score.target': [940, 1070, 2160, 3280],
            'challenge.release': [1400, 2800]
        }[key]
        y += metal(t, list(zip(hz, [1, .71, .55, .48, .28],
                               [150, 125, 70, 60, 28]))) + .36 * chip(1500, 7800, 12)
        if key == 'score.target':
            for i in (35, 68, 91, 144):
                y += .21 * chip(1700, 5300, 6, i)
        elif key == 'challenge.release':
            y += sweep(1300, 370, 430, 172)
    elif key == 'score.return':
        y += osc(curve(t, [1040, 420]) + 190 * osc(curve(t, [16, 8]))) * gate(t, 0, 365, 7, 131)
        for i in (0, 78, 176, 294):
            y += metal(t, [(170, .61, 27)], i, bend=.46)
    elif key == 'results.rattle':
        y += metal(t, [(328, 1, 80), (984, .65, 140), (1969, .62, 200)])
        for i in (135, 280, 460):
            y += metal(t, [(331, .58, 48)], i) + .18 * chip(1220, 5530, 11, i)
    elif key == 'round.reveal':
        y += osc(curve(t, [160, 310])) * gate(t, 0, 85) + .43 * chip(350, 4320, 17, 85)
        y += metal(t, [(1300, .29, 85), (2470, .21, 52)], 58) + .122 * chip(1620, 4700, 64, 115)
    elif key == 'hazard.pendulum':
        y += metal(t, [(410, 1, 28), (820, .27, 26)], bend=.5)
    elif key == 'hazard.wheel':
        y += metal(t, [(310, .83, 41), (185, .56, 121)], bend=.31) + .22 * chip(700, 1350, 56, 190)
    else:
        bright = key == 'editor.move'
        y += metal(t, [(520, .49 if bright else 1, 19), (1700, 1 if bright else .69, 9)])
        y += (.83 if bright else .38) * chip(3000, 5000, 10, 7)
        y += metal(t, [(3170 if bright else 1050, .25, 34)], 11)
        y += .078 * chip(510, 4450, 36, 18)
        if key in ('challenge.page', 'menu.mode_cycle'):
            y += .67 * sweep(2100, 1200, 490, 70)
            y += metal(t, [(290, .76 if key == 'challenge.page' else .21, 43)], 6)
    return np.tanh(1.52 * y)


def award(rng):
    t = clock(610)
    y = metal(t, [(1617, .92, 137), (2380, .29, 74), (2192, .21, 97)])
    for i in range(3):
        pitch = curve(t, [645, 680, 691, 703, 705, 690, 661]) * [1, .51, .492][i]
        y += vowel(t, pitch, 'eAa', rng, air=.091) * gate(t, 11 * i, 555, 8, 222)
    y += .10 * band(rng, t, 470, 2860) * tail(t, 141, 6, 6)
    return room(y)


CROWDS = {
    'round.finish_cheer': 1490,
    'results.silver': 1510,
    'crowd.big_hit': 1040,
    'crowd.target': 950,
    'score.fish': 1260
}


def crowd(key, take, rng):
    t = clock(CROWDS[key])
    fish = key == 'score.fish'
    start = 280 if fish else 0
    ms = t[-1] - start
    y = np.zeros_like(t)
    count = {'crowd.target': 7, 'round.finish_cheer': 20}.get(key, 14)
    # Diffuse speech babble. Independent syllable modulation and tract
    # bands prevent the background from moving as a single vowel.
    for _ in range(count):
        center = rng.uniform(450, 1200)
        voice = band(rng, t, center * .76, center * 1.24)
        modulation = curve(t, rng.uniform(.1, 1, round(ms * .007)))
        y += .155 * voice * modulation
        f = rng.uniform(140, 330)
        pitch = f * np.array([.93, 1.22, 1.24, 1.08, .87]) * rng.uniform(.71, 1.36, 5)
        pitch *= 1 if rng.random() < .8 else 1.78
        age = t - start - rng.uniform(0, 210)
        length = ms * rng.uniform(.61, .94)
        shout = rise(age, rng.uniform(28, 101)) * release(age-.48*length, .66*length)
        voice = vowel(t,
                      smooth(age, np.linspace(0, length, len(pitch)), pitch),
                      rng.choice(['eAa', 'oao', 'uOA', 'iaa', 'aAO', 'Eeo']),
                      rng,
                      scale=rng.uniform(.88, 1.16),
                      pressure=shout,
                      vibrato=rng.uniform(4., 8.2),
                      air=rng.uniform(.10, .18))
        y += rng.uniform(.91, 1.54) * voice * shout
    for at in [start + 147, start + ms * .56, start + ms * .69]:
        pitch = smooth(t, np.linspace(0, ms, 8), rng.uniform(445, 1020, 8))
        y += .84 * vowel(t, pitch, 'uea', rng, scale=1.21, air=.097) * gate(t, at, ms * .32, 74, 123)
    for center in (550, 950, 2400):
        y += (.13 if center > 1200 else .33) * band(rng, t, center * .7, center * 1.28)
    if key in ('crowd.big_hit', 'score.fish', 'crowd.target'):
        y += (1.35 if key == 'crowd.target' else 1.37) * band(rng, t, 180, 520)
    if key in ('round.finish_cheer', 'results.silver', 'crowd.big_hit'):
        # The loudest spectators carry individual, offset shouts over the wash.
        for i, at in enumerate((15, 198, 470, 753)):
            pitch = curve(t, [322, 378, 440, 356, 293] if i % 2 else [275, 383, 362, 274, 253])
            shout = vowel(t, pitch * rng.uniform(.92, 1.09), rng.choice(['aAO', 'wAo', 'ieA']),
                          rng, air=.096, vibrato=rng.uniform(5, 8), scale=rng.uniform(.97, 1.23))
            y += 1.67 * shout * gate(t, at + rng.uniform(-13, 27), ms * .55, 64, 288)
    y *= rise(t-start, 47 if key == 'crowd.big_hit' else 155)
    y *= release(t-start-ms*.42, ms*.91)
    for at in rng.uniform(start + 140, start + ms - 90, int(ms * .024)):
        for delay, gain in [(0, .62), (rng.uniform(5, 12), .39)]:
            slap = clock(41)
            clap = band(rng, slap, rng.uniform(560, 1120), rng.uniform(3500, 5760))
            clap += metal(slap, [(985, .95, 12), (1890, .61, 8)], bend=.082)
            add(y, clap * tail(slap, 6, 0, 2.4), at + delay, gain*rng.uniform(.68, 1.39))
    y += .14 * band(rng, t, 530, 2460) * gate(t, start + 265, ms - 265, 105, 236)
    for i in range(3 if key == 'round.finish_cheer' else 1):
        pitch = curve(t, [730+i*125, 960+i*130, 1370+i*171, 1160+i*145])
        pitch += 26*np.sin(t*.043) + curve(t, rng.normal(0, 9, 36))
        whistle = .38*osc(pitch) + .28*resonator(band(rng, t, 660, 1950), pitch, 140)
        y += whistle * gate(t, start+185+i*116, ms*.48, 78, 165)
    if fish:
        y += metal(t, [(60, 5, 136)], bend=.87) + 1.25 * band(rng, t, 615, 3700) * tail(t, 70)
    return room(4 * np.tanh(y * .249), ((23, .16), (42, -.12), (57, .11), (91, .08), (160, .06)))


# Noise shoulders and sparse bird motifs. Keep the shared musical trill and
# all unconfirmed machinery out of the loops. 12.5s plus wraparound overlap.
STAGES = {
    'glade': (310, 1080, [(1950, 2550), (7300, 3700), (9790, 2590)]),
    'staring_forest': (360, 1220, [(4170, 2750), (10050, 3190)]),
    'whale_restaurant': (250, 1290, [(1850, 2490), (7750, 2700)]),
    'city_park': (180, 770, [(6190, 3100)]),
    'windmill': (140, 900, []),
    'ninja_hideout': (280, 1150, []),
    'village': (280, 970, [(8420, 2320)]),
    'lion_temple': (260, 960, []),
}


def birds(rng, freq, count=3):
    t = clock(1020)
    y = np.zeros_like(t)
    for i, (at, length) in enumerate([(0, 65), (100, 120), (541, 150)][:count]):
        note = clock(length)
        a = freq * rng.uniform(.98, 1.07)
        b = a + 440 if i < 2 and a < 3500 else a - 635
        phase = TAU / FS * np.cumsum(curve(note, [a, b + .04 * a, b]))
        add(y, (np.sin(phase) + .14 * np.sin(2 * phase)) * gate(note, 0, length, 4, 25), at)
    return room(y, ((19, .12), (94, .067), (153, .04), (262, .022), (331, .017)))


def bed(stage, rng):
    low, high, calls = STAGES[stage]
    t = clock(13000)
    wind = band(rng, t, low, high) + .15 * band(rng, t, 850, 4300)
    x = np.column_stack([.7 * wind + .3 * band(rng, t, low, high) for _ in range(2)])
    x *= 1 + .17 * np.sin(t[:, None] * TAU / rng.uniform(4000, 9000))
    for at, freq in calls:
        chirp = birds(rng, freq, 3 if stage == 'staring_forest' else 2)
        add(x, chirp[:, None] * rng.permutation([.48, 1.]), at, 2.85 if stage != 'city_park' else 1.7)
    n = len(clock(500))
    fade = np.linspace(0, np.pi / 2, n)[:, None]
    x[:n] = np.sin(fade) * x[:n] + np.cos(fade) * x[-n:]
    return x[:-n]


def render(key, take):
    rng = np.random.default_rng(zlib.crc32(key.encode()) + take)
    if key in CRIES:
        return cry(key, take, rng)
    if key in BARKS:
        return bark(key, take, rng)
    if key in LINES:
        return speak(key, rng)
    if key in UI_MS:
        return ui(key, rng)
    if key in ACCEPTS:
        return ui('menu.accept', rng)
    if key in CROWDS:
        return crowd(key, take, rng)
    if key == 'effort.hum':
        return hum(rng)
    if key == 'round.go':
        return gong(rng)
    if key in ('round.ko', 'round.winner_hit'):
        return double_hit(rng, key == 'round.ko')
    if key == 'round.winner_roll':
        return double_hit(rng)[round(.46 * FS):]
    if key == 'reward.bronze':
        return award(rng)
    if key == 'bed.chirps':
        phrase = birds(rng, 2500 + 320 * take)
        return phrase + .085 * band(rng, clock(1020), 360, 830)
    if key == 'bed.shared_trill':
        t = clock(1900)
        return osc(608 + 16 * np.sin(.03456 * t)) * gate(t, 0, 1730, 160, 250) + .55 * birds_tail(t, rng)
    return bed(key.split('.')[1], rng)


def birds_tail(t, rng):
    y = np.zeros_like(t)
    add(y, birds(rng, 2750), 1180)
    return y


# BS.1770 K weighting at 44.1 kHz, mono or stereo. 400 ms integration
# blocks, 75% overlap, absolute gate then relative gate.
def loudness(x):
    x = x.reshape(len(x), -1)
    b = [1.530841230050348, -2.650979995154729, 1.169079079921587]
    a = [1, -1.66365511325602, .712595428073225]
    z = signal.lfilter(b, a, x, axis=0)
    z = signal.lfilter([1, -2, 1], [1, -1.989169673629796, .989199035787039], z, axis=0)
    power = np.sum(z * z, axis=1)
    n = FS // 10
    power = np.pad(power, (0, max(4 * n - len(z), 0)))
    blocks = np.lib.stride_tricks.sliding_window_view(power, 4 * n)[::n].mean(axis=1)
    valid = blocks[blocks > 10**(-6.9309)]
    if not valid.size:
        return -120
    return round(float(-.691 + 10 * np.log10(valid[valid > .1 * valid.mean()].mean())), 1)


# Tiers share a single award gesture and result crowd.
ALIASES = {'reward.' + k: 'reward.bronze' for k in ('silver', 'gold', 'plastic', 'all_challenges')}
ALIASES.update({'results.' + k: 'results.silver' for k in ('bronze', 'gold', 'plastic', 'no_medal')})
ALIASES['intro.quiet'] = 'intro.bao'
OFFSETS = {
    'voice.yeah': 99,
    'voice.ouch': 33,
    'voice.ow_high': 12,
    'voice.oof': 29,
    'voice.fall': 76,
    'voice.squeal': 16,
    'voice.ha_pair': 14,
    'bao.pot_short': 88,
    'bao.oh': 142,
    'bao.yow': 111,
    'bao.grunt': 221,
    'bao.throw_fall': 71,
    'bao.slam': 232,
    'bao.strain': 70,
    'effort.ninja_launch': 43,
    'effort.ninja_short': 10,
    'round.go': 2,
    'crowd.big_hit': 270,
    'score.fish': 170,
    'score.bar': 39,
    'menu.ready': 42,
    'menu.fighter_cycle': 35,
    'round.reveal': 161,
    'menu.accept': 20,
    'menu.arena': 25,
    'menu.launch': 32,
    'pause.resume': 36,
    'voice.ready_laugh': 345,
    'voice.ready_giggle': 315,
    'voice.ready_roar': 237,
    'intro.burble': 620,
    'intro.bao': 410,
    'intro.rising_vowel': 162,
    'intro.hip': 530,
    'intro.trill': 315,
    'intro.chatter': 595,
    'intro.mask_growl': 270,
    'intro.nasal': 630,
    'results.silver': 95,
    'results.bronze': 115,
    'challenge.page': 28,
    'challenge.release': 72,
    'menu.mode_cycle': 29,
    'post.stats': 45,
    'post.retry_menu': 45,
    'post.save': 36,
    'results.rattle': 68,
    'editor.move': 15,
    'menu.cursor': 20
}
PEAK_DB = {
    'post.save': -11,
    'post.retry_menu': -11,
    'post.stats': -9,
    'pause.resume': -8,
    'pause.end': -8,
    'editor.save': -6,
    'menu.cursor': -16,
    'menu.accept': -4.9,
    'menu.back': -26,
    'menu.launch': -6,
    'editor.move': -16,
    'editor.slot': -14,
    'editor.apply': -11,
    'lesson.page': -11,
    'round.go': -12,
    'round.ko': -2.1,
    'round.winner_hit': -1.3,
    'round.finish_cheer': -9,
    'voice.ouch': -4.1,
    'voice.yeah': -5.1,
    'voice.ow_high': -2.7,
    'voice.fall': -5.8,
    'score.bar': -6.3,
    'score.fish': -4,
    'score.target': -11,
    'score.return': -15,
    'effort.hum': -7,
    'results.rattle': -17,
    'challenge.page': -19,
    'challenge.release': -20,
    'menu.mode_cycle': -22,
    'results.silver': -14,
    'menu.arena': -14,
    'promo.credit': -13,
    'promo.claim': -15,
    'promo.challenge': -12,
    'menu.ready': -4.5,
    'menu.fighter_cycle': -15,
    'round.reveal': -19,
    'crowd.big_hit': -5.5,
    'crowd.target': -6,
    'bao.grunt': -1.5,
    'bao.oh': -7,
    'bao.throw_fall': -8,
    'bao.pot_short': -8,
    'voice.squeal': -7.5,
    'voice.whee': -8,
    'voice.ready_roar': -3.8,
    'voice.ready_giggle': -4.4,
    'intro.falsetto': -8,
    'intro.hip': -7.7,
    'intro.bao': -13,
    'win.mask_high': -12,
    'win.mask_roar': -7,
    'effort.ninja_short': -8,
    'effort.ninja_launch': -4.2,
    'voice.ready_laugh': -5,
    'voice.oof': -2.3,
    'voice.ha_pair': -6.7,
    'win.tang_rise': -13,
    'win.tang_reply': -12,
    'intro.rising_vowel': -15,
    'intro.burble': -14,
    'promo.echo': -20,
    'bed.chirps': -29,
    'pause.open': -27,
    'reward.bronze': -6
}


def properties(key):
    prefix = key.split('.')[0]
    if key in CROWDS:
        return 'crowd', 700, -9
    if key in LINES or prefix == 'promo':
        return 'announcer', 280, -6
    if prefix == 'bed':
        return 'ambience', 450, -32
    if key in BARKS or key in CRIES or key == 'effort.hum':
        return 'character', 190, -6 if prefix in ('voice', 'bao', 'effort') else -10
    if prefix in ('round', 'reward'):
        return 'sting', 320, -8
    return 'ui', 35, -12


def encode_vorbis(path, pcm):
    # Bit-exact muxing fixes the otherwise randomized Ogg stream serial.
    subprocess.run([
        'ffmpeg', '-v', 'error', '-y', '-f', 's16le', '-ar',
        str(FS), '-ac', str(pcm.ndim), '-i', 'pipe:0', '-map_metadata', '-1', '-fflags', '+bitexact', '-flags:a',
        '+bitexact', '-c:a', 'libvorbis', '-threads', '1', '-q:a', '4' if pcm.ndim == 2 else '6',
        str(path)
    ],
                   input=pcm.tobytes(),
                   check=True)


def generate(root):
    for path in ('voice', 'ui', 'amb'):
        (root / path).mkdir(exist_ok=True, parents=True)
    keys = [
        *BARKS, *CRIES, *LINES, *UI_MS, *ACCEPTS, *CROWDS, 'round.go', 'round.ko', 'round.winner_hit',
        'round.winner_roll', 'reward.bronze', 'effort.hum', 'bed.chirps', 'bed.shared_trill',
        *['bed.' + k for k in STAGES]
    ]
    manifest = {}
    size = 0
    for key in keys:
        group, retrigger, default_db = properties(key)
        loop = key.removeprefix('bed.') in STAGES or key == 'effort.hum'
        folder = {
            'character': 'voice',
            'announcer': 'voice',
            'ambience': 'amb',
            'crowd': 'amb'
        }.get(group, 'ui')
        takes = 1
        if key.startswith('voice.') and 'ready' not in key:
            takes = 3
        elif key.startswith(('bao.', 'effort.ninja')) or key in (
                'score.fish', 'crowd.big_hit', 'bed.chirps', 'round.finish_cheer',
                'menu.cursor', 'menu.accept', 'score.bar', 'menu.fighter_cycle',
                'round.go', 'round.ko', 'round.winner_hit'):
            takes = 2
        files, lufs, frames = [], [], []
        for take in range(takes):
            x = render(key, take)
            if not loop:
                rng = np.random.default_rng(zlib.crc32(key.encode()) + take + 0x524f4f4d)
                x = finish(x, key, group, rng)
            x = unit(x) * 10**(PEAK_DB.get(key, default_db) / 20)
            pcm = np.rint(32767 * x).astype('<i2')
            lufs.append(loudness(pcm / 32768.))
            stem = key if folder == 'ui' and not take else f'{key}_{take+1}'
            # Keep frequently interrupted short effects and the sample-exact
            # hum in PCM. Longer one-shots stream through Godot's Vorbis player.
            packed = key != 'effort.hum' and len(x) > .51*FS
            path = root / folder / (stem + ('.ogg' if packed else '.wav'))
            if packed:
                encode_vorbis(path, pcm)
            else:
                wavfile.write(path, FS, pcm)
            files.append(str(path.relative_to(root)))
            frames.append(len(x))
            size += path.stat().st_size
            assert path.stat().st_size < 300000
        manifest[key] = dict(id=key,
                             group=group,
                             takes=takes,
                             files=files,
                             parts=[[] for _ in files],
                             frames=frames,
                             lufs=lufs,
                             retrigger_ms=retrigger,
                             onset_offset_ms=OFFSETS.get(key, 0),
                             variants=[1., .89, 1.11, .96] if group == 'character' and not loop else [1.],
                             loop=loop)
    for key, source in ALIASES.items():
        manifest[key] = dict(manifest[source], id=key, onset_offset_ms=OFFSETS.get(key, 0))
    path = root / 'voice/voice_manifest.json'
    path.write_text(json.dumps(manifest, indent=2, sort_keys=True) + '\n')
    print(f'{len(manifest)} events, {len(keys)} patches, {size:,} audio bytes')
    assert size + path.stat().st_size < 6400000


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out', type=Path, default=OUT)
    generate(parser.parse_args().out)
