"""Second and third performances of the instrument scores. See research/audio/music-v3.md."""
import argparse
import json
from pathlib import Path

import numpy as np
from scipy import ndimage, signal

import gen_music_audio_v2 as band
from gen_music_audio_v2 import RATE, TAU, add, gain

QUALITY = 5.5
DRUMS = (6.008, 6.758, 7.008, 7.508, 8.008)
REED_BAR = 152 * 60 / 100


def articulate(env, strokes, name):
    """Separate the stick, wires and room decay at the 5 ms stroke clock."""
    env *= gain(np.array([-8, -5, -3.2, -3.7, -4, -4, -4, -4, -4, -4, 1.8]))
    if name == 'menu':
        env[:, 8:] *= (.88, .65, .68)
    if name == 'plucks':
        env[:, 3:6] *= .72
    time = np.arange(96, dtype='f') * .005
    for i, d, kind, attack, crest, ring, end in strokes:
        if kind == 'air':
            continue
        # Keep the measured stroke timing and accents. A gently rising
        # brush has less tip noise than a sudden rim or cymbal strike.
        c, r, z = np.array([crest, ring, end], dtype='f')
        bite = np.clip((c[6:10] - .5 * (r[6:10] + z[6:10])).mean() / 10, 0, 1)
        at = min(attack, max(1, d // 3))
        start = i + max(0, at - 2)
        n = min(i + d - start, len(time))
        t = time[:n]
        rush = (kind == 'crash' or (c[9] > -45 and r[9] > -49))
        decay = .073 if rush else .022
        tip = np.minimum(1, t / .004) * np.exp(-t / decay)
        level = gain(c[5:])
        if name == 'menu':
            level[3:] *= (.75, .43, .47)
        else:
            level[-1] *= 2.8
        edge = (.72 + 1.06 * bite) * tip[:, None] * level
        env[start:start + n, 5:] = np.hypot(env[start:start + n, 5:], edge)
    env[-1] = env[0]


def shell(mix, strokes, step, name, rng):
    """Short asymmetric head impulse. The upper mode belongs to the rim."""
    if name == 'menu':
        return
    t = np.arange(round(.29 * RATE), dtype='f') / RATE
    for i, _, kind, _, crest, *_ in strokes:
        if not (kind == 'snare' or (name == 'twang' and crest[1] >= -36)):
            continue
        if crest[1] < -46:
            continue
        f = rng.uniform(176, 193) if name != 'twang' else rng.uniform(195, 215)
        phi = TAU * f * (t - .0032 * np.exp(-t / .012))
        head = np.sin(phi) + .68 * np.sin(1.78 * phi) * np.exp(-19 * t)
        body = gain(crest[1]) * (1.52 if name in ('groove', 'twang') else 1.08)
        hit = body * head * np.minimum(1000 * t, 1) * np.exp(-t / .056)
        add(mix, round(i * step), hit[:, None])


def oscillator(
        mix,
        start,
        duration,
        pitch,
        db,
        partials,
        *,
        vibrato=0,
        rate=5.5,
        attack=.008,
        release=.032,
        decay=0,
        pan=0):
    """Add a monophonic gesture with piecewise-linear pitch in Hz."""
    t = np.arange(round(duration * RATE), dtype='f') / RATE
    hz = np.interp(t, *zip(*pitch))
    hz *= 1 + vibrato * np.sin(TAU * rate * t) * np.minimum(1, t / .12)
    phase = np.cumsum(hz) * (TAU / RATE)
    y = np.zeros(len(t), 'f')
    for h, level in enumerate(partials, 1):
        y += level * np.sin(h * phase + .37 * h) * np.exp(-decay * (h - 1) * t)
    y *= np.minimum(t / attack, 1) * np.minimum((duration - t) / release, 1)
    y *= gain(db) * np.sqrt(2.)
    add(mix, round(start * RATE), y[:, None] * np.array([1 + pan, 1 - pan]))


def muted_strings(mix, name):
    """Rest the low string under the ringing upper voices."""
    if name == 'menu':
        for i, hz in enumerate((138.3, 92.2, 123.2, 82.2, 109.6, 77.9)):
            level = (-32, -28.8, -32.1, -28.6, -32.3, -30.6)[i]
            octave = (.20, .24, .52, .31, .43, .61)[i]
            for offset, duration in ((.007, .54 if i % 2 == 0 else .595), (.757, .256)):
                oscillator(
                    mix,
                    i + offset,
                    duration, [(0, hz * .91), (.025, hz * .985), (.078, hz), (.55, hz * .996)],
                    level, (1, octave, .19, .11, .085, .04, .055),
                    decay=.72,
                    attack=.003,
                    release=.018)
    if name == 'forest':
        start = 59 * 60 / 128
        for dt, dur, hz, db in ((-.06, .27, 65, -32), (.254, .208, 64, -32), (.49, .548, 87, -31.7),
                                (1.196, .218, 87, -31.2), (1.44, .56, 65.5, -32),
                                (2.145, .212, 59, -30.8), (2.397, .665, 58, -34.5),
                                (3.407, .52, 65, -32), (4.012, .2, 64, -32.5),
                                (4.235, .58, 87, -31.1), (4.948, .255, 87, -31.8),
                                (5.196, .44, 65, -32.7), (5.722, .184, 87, -32.5)):
            octave = .78 if hz == 58 else .32
            oscillator(
                mix,
                start + dt,
                dur, [(0, hz * 1.075), (.019, hz), (.5, hz * .992)],
                db, (1, octave, .35, .22, .105, .09),
                attack=.003,
                release=.017,
                decay=1.4)


def singer(event):
    """Aspirated vowel with two moving resonances following a single throat."""
    i, d, kind, key, width, bend, modes = event
    hz = 440 * 2**((key - 69) / 12)
    # The opening E4 emphasises H4. The answer narrows towards H2.
    f1, f2 = (657, 1313) if key >= 64 else (590, 1440) if key >= 62 else (2 * hz, 1070)
    t = np.linspace(0, .005 * d, max(len(bend), int(d / 3)))
    pitch = np.interp(t, np.linspace(0, t[-1], len(bend)), bend)
    pitch += 12 * np.sin(TAU * (5.19 * t + .24 * t * t)) * np.clip((t - .07) / .16, 0, 1)
    pitch -= 26 * np.exp(-t * 22)
    open_jaw = np.minimum(t / .115, 1) * np.minimum((t[-1] - t) / .12, 1)
    first = 367 + (f1 - 367) * open_jaw
    second = 930 + (f2 - 930) * open_jaw + 36 * np.sin(13 * t)
    voiced = []
    for h, *curve in modes:
        f = h * hz * 2**(pitch / 1200)
        cavity = np.exp(-.5 * ((f - first) / 101)**2) + np.exp(-.5 * ((f - second) / 162)**2)
        level = np.interp(t, np.linspace(0, t[-1], len(curve)), curve)
        emphasis = 4.3 * cavity + (1.6 if 970 < h * hz < 2100 else 0)
        voiced.append([h, *(level + emphasis - 1.75)])
    return i, d, kind, key, width, pitch, voiced


def wah(modes, hz, duration):
    """Sample the swept filter at the actual partials of each string."""
    t = np.linspace(0, duration, max(8, round(duration / .008)))
    center = 800 + 2050 * np.minimum(1, t / .011) * np.exp(-np.maximum(0, t - .011) / .12)
    result = []
    for h, *curve in modes:
        ratio = h * hz / center
        response = 1 / np.sqrt(1 + 2.8**2 * (ratio - 1 / ratio)**2)
        base = np.interp(t, np.linspace(0, duration, len(curve)), curve)
        result.append([h, *(base + 7 * response - 1.35)])
    return result


def phrasing(event, name, step):
    i, d, kind, key, width, bend, modes = event
    hz = 440 * 2**((key - 69) / 12)
    time = i * step / RATE
    duration = d * step / RATE
    delta = 0
    if hz < 150:
        if name == 'menu' and time < 6.02:
            return None
        if name == 'forest':
            if time < 33.57 and time + duration > 27.65 and kind == 'bass':
                return None
            delta = -3.2 if hz < 92 else -.8
        if name == 'editor':
            delta = -3.1 if hz < 83 else -.6
    if name == 'editor' and kind in ('lead', 'nasal') and len(modes) >= 5 and duration > .12:
        return singer(event)
    if name == 'tutorial' and kind == 'flute' and duration > .22:
        t = np.linspace(0, duration, len(bend))
        bend = bend + 9 * np.sin(TAU * (.82 * t + .21 * time)) + 5 * np.sin(TAU * 5.37 * t)
    if name == 'twang' and kind in ('wah', 'guitar', 'koto') and hz < 1600 and duration > .07:
        modes = wah(modes, hz, duration)
    if name == 'reeds':
        if REED_BAR <= time < REED_BAR + 2.4:
            # Carry the bowed voices over the take change, and replace
            # the intermittent combat resonances with the rhythm part.
            if kind not in ('erhu', 'flute'):
                return None
            delta = 2
        if 195 < hz < 225 and duration > .1:
            delta = -5
        if kind == 'erhu' and duration > .16:
            t = np.linspace(0, duration, len(bend))
            bend = bend + 21 * np.sin(TAU * (5.23 * t + .23 * time)) * np.minimum(t / .1, 1)
            modes = [[h, *(np.asarray(curve) - max(0, h - 3) * .77)] for h, *curve in modes]
    if name == 'plucks':
        if hz < 150 and any(-.045 < time - hit < .2 for hit in DRUMS):
            return None
        if 4.94 < time < 9 and 460 < hz < 530 and duration > .8:
            return None
        if 500 < hz < 2400:
            delta = -1.9
        if kind in ('flute', 'erhu', 'koto') and duration > .42 and 400 < hz < 850:
            t = np.linspace(0, duration, len(bend))
            bend = bend + 26 * np.sin(TAU * 5.44 * t) * np.minimum(t / .12, 1)
    if name == 'menu' and hz > 180 and duration > .18:
        t = np.linspace(0, duration, len(bend))
        bend = bend + 6 * np.sin(TAU * (5.1 * t + time * 3.1))
        delta = 1.2 if 780 < hz < 1800 else .25
    if name == 'forest' and 1380 < hz < 1530 and duration > .38:
        delta = -5
    if kind in ('bass', 'kick') and duration > .065:
        # Cut cross-bleed in the lowest scored resonators and damp the
        # final half cycle before the separate release in the player.
        clean = []
        for h, *curve in modes:
            energy = np.asarray(curve, dtype='f')
            energy -= .45 * np.maximum(0, np.max(energy) - energy - 5)
            energy[-1] -= 5
            clean.append([h, *energy])
        modes = clean
    if delta:
        modes = [[h, *(np.asarray(curve) + delta)] for h, *curve in modes]
    return i, d, kind, key, width, bend, modes


def stick(mix, rng, onset, db, bandpass, decay):
    t = np.arange(round(5 * decay * RATE), dtype='f') / RATE
    filt = signal.butter(2, bandpass, btype='bandpass', fs=RATE, output='sos')
    y = signal.sosfilt(filt, rng.standard_normal(len(t)))
    y *= np.minimum(1, t / .0015) * np.exp(-t / decay) * gain(db) / y.std()
    add(mix, round(onset * RATE), y[:, None])


def plucks(mix, rng, refined=False):
    # Integrate the falling head frequency analytically. A sharp attack
    # drops through the slower membrane resonance within ~20 ms.
    length, decay, db, click = (.42, .097, -39, .014) if refined else (.48, .125, -41, .009)
    t = np.arange(round(length * RATE), dtype='f') / RATE
    for start, floor, level in zip(DRUMS, (65, 62, 65, 65, 62), (-27, -29, -27, -26, -29)):
        phase = TAU * (floor * t - 118 * .009 * np.exp(-t / .009) - 43 * .062 * np.exp(-t / .062))
        y = np.sin(phase) + .23 * np.sin(1.74 * phase) * np.exp(-t / .05)
        y *= np.minimum(t / .003, 1) * np.exp(-t / decay) * np.sqrt(2.) * gain(level)
        y[-600:] *= np.linspace(1, 0, 600)
        add(mix, round(start * RATE), y[:, None])
        stick(mix, rng, start, db, (1950, 14100), click)
    # Grace-note alternation into the B4 hold, then a curved answer.
    if refined:
        steps = []
        for j, hz in enumerate((493, 544, 495, 540, 497, 541, 542, 542, 494)):
            steps.extend(((j * .05, hz), (j * .05 + .039, hz)))
        oscillator(mix, 5.04, .446, steps, -31.2, (1, .35, .26, .11), pan=.08)
    else:
        ornament = [(j * .05, 493 if j % 2 == 0 else 549) for j in range(9)]
        oscillator(mix, 5.059, .44, ornament, -31.2, (1, .35, .39, .11), pan=.08)
    oscillator(
        mix,
        5.46,
        2.61, [(0, 494), (1.4, 492), (2.6, 494)],
        -32.6, (1, .23, .31, .12, .07),
        vibrato=.021,
        rate=5.35,
        attack=.024)
    oscillator(
        mix,
        8.04,
        1.273 if refined else .97, [(0, 490), (.06, 498), (.15, 561), (.22, 550), (.285, 650),
                                    (.337, 641), (.39, 588), (.43, 580), (.51, 493),
                                    (1.26 if refined else .95, 493)],
        -34.8 if refined else -33, (1, 1.12 if refined else 1.25, .25, .09),
        vibrato=.012,
        pan=-.05,
        release=.112 if refined else .032)
    if refined:
        # Supporting strings under the trill and its falling answer.
        oscillator(mix, 3.77, .337, [(0, 246), (.3, 248)], -39, (1, .42, .38), release=.134)
        oscillator(
            mix,
            6.517,
            1.535, [(0, 331), (.47, 329), (.52, 294), (.98, 294), (1.02, 248)],
            -39.7, (1, .36, .18),
            release=.108,
            pan=.08)
        oscillator(
            mix,
            7.512,
            1.92, [(0, 739), (1.92, 730)],
            -42, (1, .25, .15),
            vibrato=.003,
            release=.44)
    for hit, level in ((4.01, -33), (7.51, -35), (8.01, -34)):
        stick(mix, rng, hit, level, (4100, 16100), .078)


def reed_backbeat(strokes, step):
    """Reprise one bar of the brush pattern across the change of takes."""
    a = round(REED_BAR * RATE / step)
    bar = round(2.4 * RATE / step)
    # Span exactly one bar from the previous brush downbeat, clipping
    # the leading and trailing strokes so the timeline stays continuous.
    result = []
    end = strokes[-1][0] + strokes[-1][1]
    for start, stop, shift in ((0, a, 0), (a, a + bar, bar), (a + bar, end, 0)):
        for i, d, *voice in strokes:
            left = max(start, i + shift)
            right = min(stop, i + d + shift)
            if right > left:
                result.append([left, right - left, *voice])
    return result


def reed_pickup(mix):
    oscillator(mix, REED_BAR - 2.52, .16, [(0, 122), (.063, 233), (.14, 210)], -36, (1, .3))
    oscillator(
        mix,
        REED_BAR + .05,
        1.86, [(0, 734), (.58, 746), (1.84, 740)],
        -39, (1, .68, .44, .12),
        vibrato=.023,
        rate=5.67,
        release=.19)


def accents(mix, name, rng):
    muted_strings(mix, name)
    if name == 'editor':
        for beat in (32, 104, 200):
            for pickup in (.65, 1.65):
                oscillator(
                    mix,
                    beat * 60 / 92 + pickup,
                    .147, [(0, 117), (.06, 206), (.14, 190)],
                    -38, (1, .25, .12),
                    attack=.006,
                    release=.076)
    if name == 'plucks':
        plucks(mix, rng)
    if name == 'reeds':
        reed_pickup(mix)
        for dt, hz, duration in ((.042, 60, .254), (.34, 61, .248), (.91, 46, .241),
                                 (1.225, 61, .26), (1.807, 62, .296), (2.126, 61, .246)):
            oscillator(
                mix,
                REED_BAR + dt,
                duration, [(0, 1.29 * hz), (.025, hz), (.24, hz)],
                -29.4, (1, .76, .20, .15),
                attack=.006,
                release=.024)
    if name == 'groove':
        for beat in (64, 192):
            oscillator(
                mix,
                beat * 60 / 115 + 3.665,
                .499, [(0, 370), (.048, 334), (.14, 314), (.27, 268), (.49, 230)],
                -36.4, (1, .26, .12),
                attack=.014,
                release=.27,
                pan=.12)
    if name == 'tutorial':
        for beat in (16, 88):
            start = beat * 60 / 96
            for dt in (1.90, 2.05, 2.22, 2.42, 2.61, 2.78, 2.97):
                stick(mix, rng, start + dt, rng.uniform(-46, -41), (3870, 6110), .021)
            for dt in (1.90, 3.154, 3.79, 4.403, 5.36):
                stick(mix, rng, start + dt, -36, (6100, 16200), .025)


# Restore the bass resonances and the air between strikes separately.
BASS_LIFT_DB = {'reeds': 2.2, 'twang': 3.2, 'tutorial': 3.0, 'plucks': 3.7, 'groove': 2.0}


def revised_percussion(env, strokes, name):
    """Extend lower drum resonances and vary the tip-to-brush balance."""
    articulate(env, strokes, name)
    if name in ('menu', 'editor', 'forest'):
        env[:, :3] *= gain(np.array([7.5, 4.7, 3.2]))
        if name == 'menu':
            env[:, 6:8] *= gain(1.5)
            env[:, 2] *= gain(1.0)
        elif name == 'editor':
            env[:, 6:] *= gain(1.65)
        else:
            hi = env[:-1, 6:10]
            hi[:] = np.sqrt(
                .47 * hi**2 + .53 * ndimage.gaussian_filter1d(hi**2, 4.5, axis=0, mode='wrap'))
            env[:, 6] *= gain(-1.5)
        env[-1] = env[0]
        return
    env[:, 0] *= gain(BASS_LIFT_DB[name] + 4)
    env[:, 1] *= gain(3)
    env[:, 4:6] *= gain(-2.2 if name == 'reeds' else -1.3)
    if name == 'plucks':
        env[:, 0] *= gain(4.)
    if name in ('twang', 'groove'):
        # Conserve cymbal energy while taking the edge off the tip.
        hi = env[:-1, 6:]
        hi[:] = np.sqrt(
            .46 * hi**2 + .54 * ndimage.gaussian_filter1d(hi**2, 4.2, axis=0, mode='wrap'))
    if name == 'tutorial':
        env[:, 10] *= gain(2.7)
        for start in (16, 88):
            i = round(start * .625 * 200)
            env[i:i + 280, 6:9] *= .77
    # Resonances between the low strikes, with a ~560 ms decay to -60.
    low = env[:-1, :2]
    a = np.exp(-6.91 * .005 / .56)
    tail = signal.lfilter([1 - a], [1, -a], np.vstack((low[-240:], low)), axis=0)[240:]
    low[:] = np.hypot(low, .7 * tail)
    env[-1] = env[0]


def revised_note(note, name, step):
    """Preserve the first take's low strings where a replay lost their phrasing."""
    preserve = name in ('menu', 'editor', 'forest') and note[3] < 55
    event = note if preserve else phrasing(note, name, step)
    if event is None:
        return

    i, d, kind, key, width, bend, modes = event
    hz = 440 * 2**((key - 69) / 12)
    time = i * step / RATE
    if name in ('menu', 'editor', 'forest'):
        new = []
        for h, *curve in modes:
            part = hz * h
            delta = 0.
            if name == 'editor':
                if 480 < part < 650:
                    delta = -2.7
                if 1240 < part < 1470:
                    delta = -4.7
                if 2010 < part < 4400:
                    delta = 1.9
            if name == 'menu' and part < 155:
                delta = -.7
            if name == 'forest' and 1560 < part < 1690:
                delta = -4.2
            new.append([h, *(np.array(curve) + delta)])
        return i, d, kind, key, width, bend, new
    if name == 'tutorial' and kind == 'bass' and hz < 100:
        if any(abs(time - bar * .625 - dt) < .055 for bar in (16, 88) for dt in (1.01, 3.60)):
            return None
    if name == 'plucks' and 5.04 < time < 5.46 and 520 < hz < 595:
        return None
    if name == 'groove' and hz > 190:
        if d * step / RATE > .17:
            bend = bend + 6 * np.sin(TAU * 5.13 * np.linspace(0, d * step / RATE, len(bend)))
        modes = [[h, *(np.array(curve) + (2.4 if 2860 < h * hz < 4550 else 0))]
                 for h, *curve in modes]
    if hz < 160:
        shift = BASS_LIFT_DB[name]
        if name == 'reeds' and time >= REED_BAR and time < REED_BAR + 2.4:
            shift = 0
        modes = [[h, *(np.array(curve) + shift)] for h, *curve in modes]
    elif ((kind == 'flute' and name == 'tutorial') or (kind == 'erhu' and name == 'reeds')
          or (name == 'twang' and kind in ('wah', 'guitar', 'koto'))):
        new = []
        for h, *curve in modes:
            lift = min(3.5, .95 * h) if h > 1 and 880 < hz * h < 5300 else 0
            new.append([h, *(np.array(curve) + lift)])
        modes = new
    return i, d, kind, key, width, bend, modes


def knock(mix, t, hz, level, decay=.027):
    u = np.arange(round(RATE * decay * 6)) / RATE
    phi = TAU * hz * (u + .008 * np.exp(-u / .016))
    wave = np.sin(phi) + .28 * np.sin(1.84 * phi)
    wave *= gain(level) * np.minimum(u / .003, 1) * np.exp(-u / decay)
    add(mix, round(t * RATE), wave[:, None])


def revised_accents(mix, name, rng, strokes, step):
    """Play the pickups, grace notes and ghost strokes in the third take."""
    if name == 'menu':
        oscillator(
            mix,
            5.50,
            .26, [(0, 158), (.031, 154), (.243, 153)],
            -31, (1, .47, .29, .21),
            attack=.004,
            release=.061,
            decay=4.)
    if name == 'editor':
        accents(mix, name, rng)
    if name == 'forest':
        mix[:] = np.roll(mix, round(.012 * RATE), axis=0)
    if name == 'reeds':
        reed_pickup(mix)
        for dt, hz, dur in ((.04, 60, .278), (.36, 61, .22), (.927, 46, .237), (1.22, 61, .28),
                            (1.82, 62, .31), (2.145, 61, .253)):
            oscillator(
                mix,
                REED_BAR + dt,
                dur, [(0, hz * 1.56), (.028, hz * 1.09), (.094, hz), (.24, hz * .964)],
                -33.2, (1, .56, .15, .065),
                attack=.004,
                release=.122,
                decay=3.)
        for j, dt in enumerate((.91, 1.85, 2.35, 3.55, 4.75, 5.15, 5.7)):
            knock(mix, 144 * 60 / 100 + dt, 283 + 18 * (j % 3), -28.7, .021)
    elif name == 'tutorial':
        for bar in (16, 88):
            start = bar * 60 / 96
            for pos, hz in ((1.113, 86), (1.278, 88), (3.61, 66), (3.797, 70)):
                oscillator(
                    mix,
                    start + pos,
                    .191, [(0, hz * 1.18), (.019, hz), (.164, hz * .963)],
                    -31, (1, .32, .14),
                    attack=.004,
                    release=.086,
                    decay=6)
                knock(mix, start + pos, 198, -36)
            for j, dt in enumerate((1.906, 2.05, 2.221, 2.417, 2.611, 2.795, 2.991)):
                oscillator(
                    mix,
                    start + dt,
                    .065, [(0, 5810), (.039, 4850), (.065, 4210)],
                    -49 - (j % 3), (1, .17),
                    attack=.006,
                    release=.04,
                    pan=.11 * (-1)**j)
            for dt in (1.90, 3.154, 3.79, 4.403, 5.36):
                stick(mix, rng, start + dt, -35, (7600, 16700), .028)
    elif name == 'plucks':
        plucks(mix, rng, refined=True)
        knock(mix, 6.281, 328, -31.2, .065)
        stick(mix, rng, 5.51, -39, (1800, 12500), .019)
    elif name in ('twang', 'groove'):
        accents(mix, name, rng)
        # The unaccented subdivisions carry quietly past the fills.
        tick = 15 / (115 if name == 'groove' else 120)
        for start in np.arange(0, len(mix) / RATE, tick):
            stick(
                mix, rng, start + rng.uniform(-.006, .006), rng.uniform(-53, -48), (4700, 14100),
                .02)
        for i, _, kind, _, crest, *_ in strokes:
            if kind in ('kick', 'snare') and max(crest[:2]) > -41:
                knock(mix, i * step / RATE, rng.uniform(207, 257), -30.8, .037)


def synthesize(score, target, *, refined=False):
    name = score['id']
    parts = json.loads((band.SPEC / 'parts' / (name + '.json')).read_text())
    rng = np.random.default_rng(score['seed'] + 29013)
    quarter = RATE * 60 / score['bpm']
    step = quarter / parts['ticks_per_beat']
    mix = np.zeros((round(score['bars'] * 4 * quarter), 2), 'f')
    phrase = revised_note if refined else phrasing
    for note in parts['notes']:
        event = phrase(note, name, step)
        if event is not None:
            band.play_note(mix, rng, event, step)
    strokes = parts['strokes']
    if name == 'reeds':
        strokes = reed_backbeat(strokes, step)
    shape = revised_percussion if refined else articulate
    band.percussion(mix, rng, strokes, step, name, shape=shape)
    shell(mix, strokes, step, name, rng)
    if refined:
        revised_accents(mix, name, rng, strokes, step)
    else:
        accents(mix, name, rng)
    band.room(mix, name, rng, tight=True)
    return band.finish(mix, score, target)


if __name__ == '__main__':
    import gen_music
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('cues', nargs='+', choices=list(gen_music.TARGETS))
    parser.add_argument('--out', type=Path, required=True)
    parser.add_argument('--refine', action='store_true', help='render the third take')
    args = parser.parse_args()
    if args.out.resolve().is_relative_to(gen_music.MUSIC.resolve()):
        parser.error('audition directory must be outside game audio')
    args.out.mkdir(parents=True, exist_ok=True)
    for cue in args.cues:
        score = json.loads((gen_music.SCORES / (cue + '.json')).read_text())
        path = args.out / (cue + '.ogg')
        gen_music.encode(
            synthesize(score, gen_music.TARGETS[cue], refined=args.refine), path, QUALITY)
        print(gen_music.measure(path, score), flush=True)
