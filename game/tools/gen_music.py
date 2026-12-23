#!/usr/bin/env python3
"""Render the Plastic Dojo music loops with oscillators and seeded noise.

Run with --ship for the game, --verify to audit, or e.g. menu reeds --out /tmp/music --ogg.
Requires numpy, scipy, soundfile and pyloudnorm. Ogg also needs ffmpeg.
All timing is absolute in beats. MIDI export is for listening in a DAW.
"""
import argparse
import json
from pathlib import Path
import subprocess

import numpy as np
import pyloudnorm as pyln
from scipy import signal
import soundfile as sf

RATE = 44100
TAU = 2 * np.pi
SCORES = Path(__file__).resolve().parents[2] / "research/audio/music"
ONE_SHOTS = {"kick", "snare", "tom", "taiko", "wood", "hat", "crash", "bell"}


def timeline(seconds):
    return np.arange(max(1, round(RATE * seconds))) / RATE


def band(x, lo, hi):
    return signal.sosfilt(signal.butter(2, [lo, hi], btype="bandpass",
                                        fs=RATE, output="sos"), x)


def unit(x):
    return x / max(1.e-8, np.max(np.abs(x)))


def noise(rng, t, lo, hi):
    y = band(rng.normal(size=len(t)), lo, hi)
    return y / (np.std(y) + 1e-9)


def envelope(t, attack, decay, sustain, hold, release):
    peak = np.sin(np.clip(t/attack, 0, 1)*np.pi/2)**2
    body = sustain + (1-sustain)*np.exp(-np.maximum(t-attack, 0)/decay)
    return peak * body * np.exp(-np.maximum(t-hold, 0)/release)


def delay_string(x, hz, loss):
    # Karplus-Strong feedback, with a fractional sample delay to keep the
    # pitch in tune. The additional symmetric two-sample spread damps highs.
    d = RATE/hz
    n = int(d)
    a = d-n
    taps = np.convolve([1-a, a], [.18, .64, .18])
    den = np.zeros(n+3)
    den[0] = 1
    den[n-1:] = -loss*taps
    return signal.lfilter([1.], den, x)


def pluck(kind, hz, hold, rng, name):
    guitar = kind == "guitar"
    t = timeline(hold+.32)
    period = int(RATE/hz)
    # Excite at a point along the string. Cancel partials near the bridge.
    pull = max(2, round(period * rng.uniform(.13, .26)))
    burst = np.zeros_like(t)
    burst[:period] = rng.normal(size=period)
    burst -= np.roll(burst, pull)
    body = delay_string(burst, hz, np.exp(-1/(hz*(.36 if guitar else .62))))
    body = unit(band(body, 130, 5300))
    # Reinforce the first string modes even for a weak random excitation.
    phase = TAU*hz*(t-.00024*np.exp(-t/.018))
    body += (.71*np.sin(phase) + .61*np.sin(phase*2.002)
             + .25*np.sin(phase*3.005))*np.exp(-t/(.78 if guitar else .42))
    body += .12*noise(rng, t, 1600, 7600)*np.exp(-t/.012)
    if guitar:
        # Slightly driven, moving resonant pickup and muted tail.
        wah = .5+.5*np.cos(13*t)
        # Pickup resonance moves across the played spectrum. Bass strings
        # are attenuated here to leave space for the electric bass voice.
        body = np.tanh(2.1*(body + wah*band(body, 750, 1800)))
        body = .27*body + .92*band(body, 590, 4300)
        body += (.19+.30*wah)*band(body, 1500, 4100)
        # Pick scrape and a short filter sweep on each muted upstroke.
        scrape = noise(rng, t, 900, 3700)
        body += .22*scrape*np.exp(-t/.029)
        if name in ("menu", "twang") and hold > .3:
            # The ringing chords retain a rough pick edge between attacks.
            body += .47*band(body, 3900, 6300)
            body += .10*band(scrape, 3900, 6200)*np.exp(-t/.42)
        body += .12*np.sin(TAU*(480*t-.94*np.exp(-t/.04)))*np.exp(-t/.059)
    elif name == "plucks":
        body += .15*np.sin(phase*2.005)*np.exp(-t/.16)
        body += .098*np.sin(phase*4.009)*np.exp(-t/.24)
    return body * envelope(t, .002, .32, .66 if guitar else .28, hold, .047)


def reed(kind, hz, hold, rng, name):
    flute = kind == "flute"
    t = timeline(hold+.38)
    vib = rng.uniform(5.3, 6.3)
    depth = .006 if flute else rng.uniform(.009, .02)
    scoop = rng.uniform(.018, .065) if flute else rng.uniform(.043, .103)
    # A quick finger fall on release, plus slow bow pressure drift.
    end_bend = .038 if not flute and hold < .42 else .009
    pitch = (1 - scoop*np.exp(-t/.029)
             - end_bend*np.clip((t-hold+.055)/.065, 0, 1)
             + depth*np.sin(TAU*vib*t)*(1-np.exp(-t/.13)))
    phase = TAU*hz/RATE*np.cumsum(pitch)
    if flute:
        # Noise jet excites a short recirculating bore. The oscillators
        # approximate a lip-locked fundamental, octave and overblown third.
        jet = noise(rng, t, 470, 6400)
        breath = unit(delay_string(jet, hz, .916))
        voice = (np.sin(phase) + (.19+.29*np.exp(-t/.12))*np.sin(2*phase)
                 + .15*np.sin(3*phase) + .11*breath
                 + (.02+.12*np.exp(-t/.05))*jet)
        if name in ("tutorial", "plucks"):
            # Sustained notes have a little more even-harmonic energy.
            voice += (.11*np.sin(2*phase) + .066*np.sin(4*phase))
            if name == "tutorial":
                voice -= .046*np.sin(3*phase)
        return voice*envelope(t, .042, .13, .82, hold, .066)
    bow = noise(rng, t, 1100, 5800)
    phase += .009*bow
    voice = np.zeros_like(t)
    for h in range(1, min(16, int(14800/hz))+1):
        # Narrow, nasal body resonance. Strong second partial on E5 and B4.
        resonance = 1.9*np.exp(-((h*hz-1250)/490)**2)
        weight = (1+resonance)/h**.95
        if name == "reeds":
            weight *= {3: 1.84, 4: 2.62, 5: 1.45}.get(h, 1.)
        voice += weight*np.sin(h*phase)
    voice = .49*voice + 1.12*band(voice, 940, 4400)
    voice += (.062+.12*np.exp(-t/.023))*bow
    vibrato = 1+.10*np.sin(TAU*vib*t-.8)
    return voice*vibrato*envelope(t, .028, .17, .84, hold, .062)


def pitched(kind, hz, hold, rng, name):
    if kind in ("flute", "erhu"):
        return reed(kind, hz, hold, rng, name)
    if kind in ("koto", "guitar"):
        return pluck(kind, hz, hold, rng, name)
    if kind == "wah":
        # A fifth partial sweeping between 1.36 and 1.43 kHz over a
        # moving second partial. The fundamental is an octave below the guide.
        t = timeline(hold+.38)
        drift = (.026*np.sin(TAU*.47*t+.46)+.009*np.sin(TAU*5.1*t)
                 - .068*np.exp(-t/.024) - .058*np.clip((t-hold+.06)/.08, 0, 1))
        phase = TAU*hz*.5/RATE*np.cumsum(1+drift)
        y = .13*np.sin(phase)+np.sin(2*phase)+.21*np.sin(3*phase+.26)
        y += .63*np.sin(4*phase+.4)
        y += (.8+.58*np.sin(8*t))*np.sin(5*phase)+.19*np.sin(8*phase)
        y += .2*noise(rng, t, 900, 6100)*(.55+np.exp(-t/.044))
        return np.tanh(y)*envelope(t, .013, .16, .76, hold, .055)
    if kind == "bass":
        t = timeline(hold+.18)
        p = TAU*hz*(t-.00058*np.exp(-t/.009))
        attack = np.exp(-t/.068)
        y = np.sin(p) + (.30+.22*attack)*np.sin(2*p)
        y += .13*attack*(np.sin(3*p)+.81*np.sin(4*p))
        if name in ("menu", "twang"):
            y += .23*np.sin(2*p) + .072*np.sin(4*p+.48) + .056*np.sin(5*p)
        y += .079*noise(rng, t, 430, 2500)*np.exp(-t/.013)
        return np.tanh(.94*y)*envelope(t, .004, .15, .59, hold, .029)
    if kind == "pad":
        t = timeline(hold+.82)
        p = TAU*hz*t
        y = sum(np.sin(h*p*detune+rng.uniform(0, TAU))/h**1.5
                for detune in [.996, 1, 1.004] for h in range(1, 7))
        return y*envelope(t, .18, .35, .71, hold, .139)
    if kind == "bell":
        t = timeline(1.94)
        return sum(g*np.sin(TAU*hz*m*t)*np.exp(-t/d) for m, g, d in
                   [(1, 1, .41), (2.02, .51, .25), (2.68, .24, .18),
                    (4.19, .13, .20), (5.44, .07, .085)])
    raise ValueError(kind)


def drum(kind, pitch, rng, name):
    if kind in ("hat", "crash"):
        decay = .31 if kind == "crash" else .092 if pitch == 46 else .024
        t = timeline(decay*7)
        metal = sum(np.sin(TAU*k*t) for k in [5831, 6294, 7729, 8731, 12124])
        return np.tanh(.09*metal+noise(rng, t, 4600, 9650))*np.exp(-t/decay)
    if kind == "snare":
        t = timeline(.44)
        freq = {"forest": 181, "menu": 205, "tutorial": 204, "reeds": 197,
                "groove": 151, "editor": 150}.get(name, 177)
        head = np.sin(TAU*(freq*t-.51*np.exp(-t/.011)))*np.exp(-t/.061)
        head += .41*np.sin(TAU*freq*1.81*t)*np.exp(-t/.042)
        snap = .78*noise(rng, t, 780, 6150)*np.exp(-t/.062)
        if name == "forest":
            head = head*2.17 + .24*np.sin(2*TAU*freq*t)*np.exp(-t/.05)
            snap *= .71
        if name in ("tutorial", "editor", "groove"):
            # Two looser claps against the drumhead.
            clap = noise(rng, t, 830, 3100)
            for offset in (.009, .023):
                snap += .48*clap*(t>offset)*np.exp(-(t-offset)/.028)
        return np.tanh(1.6*(1.08*head + snap
                            + .25*noise(rng, t, 250, 1180)*np.exp(-t/.079)))
    if kind == "wood":
        t = timeline(.144)
        p = TAU*t*(785 if pitch == 76 else 538)
        return (np.sin(p)+.45*np.sin(2.73*p)+.4*noise(rng, t, 810, 4100)
                * np.exp(-t/.008))*np.exp(-t/.019)
    hz, decay, bend, sweep = {
        "kick": (85, .070, 64, .012), "taiko": (54, .24, 44, .036),
        "tom": (115*2**((pitch-45)/12), .12, 59, .021)
    }[kind]
    if kind == "kick":
        hz, decay, bend, sweep = {
            "groove": (88, .107, 99, .007),
            "forest": (56, .079, 101, .019),
            "editor": (59, .106, 66, .010),
            "twang": (83, .083, 75, .014),
        }.get(name, (hz, decay, bend, sweep))
    t = timeline(decay*7)
    p = TAU*(hz*t-bend*sweep*np.exp(-t/sweep))
    modes = .08 if kind == "kick" else .48
    y = (np.sin(p) + modes*(np.sin(1.59*p)+.48*np.sin(2.18*p))
         * np.exp(-t/(decay*.72)))
    if kind == "kick" and name == "forest":
        y += .57*np.sin(2*p)*np.exp(-t/.09)
    if kind == "kick" and name == "groove":
        y += .31*np.sin(2*p)*np.exp(-t/.23) - .079*np.sin(3*p)
    stick = .29*noise(rng, t, 520, 4900)*np.exp(-t/.008)
    return np.tanh(1.34*y)*np.exp(-t/decay) + stick


def wrap_add(track, start, x):
    """Carry releases and room tails across beat zero."""
    start %= len(track)
    while len(x):
        n = min(len(track)-start, len(x))
        track[start:start+n] += x[:n]
        x = x[n:]
        start = 0


def room(mix, send, rng):
    # Decorrelated early reflections and a filtered diffuse tail, RT60 ~0.85s.
    t = timeline(.90)
    for channel in range(2):
        impulse = band(rng.normal(size=len(t)), 260, 4700)
        impulse *= np.exp(-8.3*t)*(t>.039)
        impulse *= .31 / np.linalg.norm(impulse)
        for ms, gain in [(16, .08), (29, -.061), (47, .044), (65, .033)]:
            impulse[round(RATE*(ms+rng.uniform(-3, 3))*.001)] += gain
        wet = signal.oaconvolve(send, impulse.astype(np.float32))
        wrap_add(mix[:, channel], 0, wet)


# Attack consonant, open vowel and optional closing vowel. These are
# gestural cues, not text-to-speech. The 31 chorus notes repeat four times.
HOOK = ("ra do ka ne fu ui ha ya  fi te ki ne sa ai yu ha "
        "ra do ka ne fu ui ho ya  he mi ni sa ai ya hu").split()
VERSE = "ni ya ho we ai he ne ya ki yo ai ne wa hi yo".split()
RHYTHM = "ka te fu ma yo ti se ho ki ha yu ke ra da".split()
FORMANTS = {
    "a": (835, 1350, 2780, 3630), "o": (580, 1030, 2610, 3400),
    "u": (420, 950, 2380, 3410), "e": (635, 1690, 2680, 3650),
    "i": (415, 2120, 3080, 3890), "n": (275, 1170, 2200, 2860),
}


def throat(source, vowel, scale):
    out = .14*source
    for f, width, gain in zip(FORMANTS[vowel], (125, 154, 208, 260), (1.64, 1.85, .60, .29)):
        center = f*scale
        b, a = signal.iirpeak(center, center/width, fs=RATE)
        out = out + gain*signal.lfilter(b, a, source)
    return out


def sing(kind, hz, hold, gesture, rng, double=False):
    # Glottal pulse train, fractional event times, additive
    # aspiration, moving parallel oral/nasal resonances and unvoiced attacks.
    opera = kind == "nasal"
    shout = kind == "cry"
    consonant, vowel = gesture
    t = timeline(hold+.12)
    u = t/hold
    attack = min(.078 if consonant in "sfh" else .035, hold*.24)
    vib = rng.uniform(5, 6.45)
    knots = np.arange(0, t[-1]+.05, .032)
    jitter = np.interp(t, knots, rng.normal(0, .0038, len(knots)))
    slide = (.25 if opera or shout else .072)*np.exp(-t/(.054 if opera else .033))
    vibrato = .031 if opera else .011
    pitch = (1-slide + jitter + vibrato*np.sin(TAU*vib*t)*(1-np.exp(-t/.17))
             - (.22 if shout else .043)*np.clip((u-.84)*6, 0, 1))
    if shout:
        pitch *= 1 + ((.62*u-.37) if hold > 1 else .095*np.sin(u*np.pi))
    phase = np.cumsum(hz*pitch/RATE) + rng.random()
    cycles = np.flatnonzero(np.diff(phase % 1) < 0)
    frac = (1-phase[cycles] % 1)/np.diff(phase)[cycles]
    impulses = np.zeros_like(t)
    impulses[cycles] = 1-frac
    impulses[cycles+1] = frac
    # A broad voiced source with a gentle rolloff above the singer's formant.
    buzz = band(impulses, 100, 3900)
    # Source tilt. A train of raw impulses exaggerates upper harmonics.
    buzz = signal.lfilter([.47], [1., -.53], buzz)
    buzz /= np.std(buzz)+1e-8
    air = noise(rng, t, 650, 7300)
    source = buzz + air*(.14 if shout else .063)
    scale = rng.uniform(.98, 1.02)*(.86 if shout else 1.08 if opera else 1.)
    if double:
        scale *= 1.045
    voice = throat(source, vowel, scale)
    if kind == "lead":
        # Keep the hook open and clear above the octave doubles.
        voice -= .24*band(voice, hz*2.68, hz*3.29)
        voice -= .28*band(voice, hz*4.54, hz*5.33)
    if consonant in "nmr" or opera:
        nasality = .78*np.exp(-t/.07) + (.26 if opera else .03)
        voice += nasality*(throat(source, "n", scale)-voice)
    if consonant in "au" or hold > .46:
        closing = "i" if vowel in "aeu" else "u"
        morph = np.clip((u-.63)*3, 0, 1)
        voice += morph*(throat(source, closing, scale)-voice)*(.86 if consonant in "au" else .37)
    voice *= envelope(t, attack+.019, .17, .84, hold*.94, .027)
    voice *= 1+.085*np.sin(TAU*vib*t+.33)+.06*np.cos(TAU*2.3*t)
    if consonant in "kfthsdy":
        burst = noise(rng, t, 3700 if consonant in "st" else 900, 8300)
        voice += (.23 if consonant in "sfh" else .17)*burst*envelope(
            t, .008, .013, .62, attack*.76, .013)
    return np.tanh(.68*voice)


def scratch(hold, rng):
    # Moving groove under a virtual stylus, excited solely by filtered noise.
    t = timeline(hold+.05)
    path = np.sin(np.pi*(t/hold-.15))
    table = noise(rng, t, 340, 3900)
    y = np.interp(path, np.linspace(-1, 1, len(table)), table)
    return band(y, 330, 5300)*envelope(t, .016, .1, .76, hold, .012)


def vocals(mix, send, part, beat, rng):
    kind = part["voice"]
    level = 10**(part["gain_db"]/20)
    for i, (pitch, onset, duration, velocity) in enumerate(part["notes"]):
        fast = kind == "lead" and 136 <= onset < 200
        if kind == "lead" and not fast:
            first = max(b for b in (32, 104, 200, 232) if b <= onset)
            idx = sum(first <= n[1] < onset for n in part["notes"])
            gesture = HOOK[idx]
            # First E has energy at ~659, 988 and 1318. Use E4 as the source.
            pitch -= 12
        elif fast:
            gesture = RHYTHM[i % len(RHYTHM)]
            pitch -= 12
        elif kind == "nasal":
            gesture = VERSE[i % len(VERSE)]
        else:
            gesture = "ha"
        beats = 1 if not fast else max(1, round(duration/.49))
        for j in range(beats):
            if fast:
                gesture = RHYTHM[(i+j) % len(RHYTHM)]
            hold = duration*beat/beats
            start = round(((onset+j*duration/beats)*beat + rng.uniform(-.012, .012))*RATE)
            hz = 440*2**((pitch-69)/12)
            x = sing(kind, hz, hold, gesture, rng)
            gain = level*velocity/100
            if fast and j:
                gain *= rng.uniform(.61, .93)
            pan = part["pan"]
            wrap_add(mix[:, 0], start, x*(gain*np.sqrt(1-pan)))
            wrap_add(mix[:, 1], start, x*(gain*np.sqrt(1+pan)))
            wrap_add(send, start, x*gain)
            if kind == "lead" and not fast:
                # Loose double plus a quieter sung response on longer holds.
                for channel, detune in enumerate((.994, 1.008)):
                    high = channel == 1 and idx in (4, 5, 12, 14, 20, 21, 24, 27)
                    ratio = 1.5 if high else 1.
                    y = sing(kind, hz*detune*ratio, hold*.98, gesture, rng, True)
                    wrap_add(mix[:, channel], start+612+channel*539, y*gain*(.36 if high else .45))


# Audition targets leave headroom for combat. Offsets below are trims on
# the study faders. Extra parts and articulation changes live here so that
# the published transcriptions and their paired MIDI stay reproducible.
TARGETS = {"menu": -22.55, "editor": -22.2, "tutorial": -21.55, "reeds": -22.65,
           "forest": -22.55, "twang": -22, "plucks": -21.8, "groove": -21.65}
TRIM = {
    "menu": {"crash": -4, "hat": 1, "snare": -.5},
    "editor": {"bass": 1, "hat": 4, "kick": -1, "snare": 2},
    "tutorial": {"kick": -4, "bass": -3, "koto": 6, "flute": 1, "hat": 7, "crash": -7},
    "reeds": {"snare": 1, "hat": 2, "bass": -1, "pad": -2, "guitar": 1},
    "forest": {"hat": 1, "kick": -2, "bass": -1, "koto": 2, "snare": 3},
    "twang": {"kick": -4, "bass": -2, "hat": 6, "guitar": 2, "erhu": 3, "koto": 2},
    "plucks": {"kick": -2, "bass": -2, "hat": 5, "koto": 4, "flute": 2, "erhu": 3},
    "groove": {"kick": 2, "bass": -4, "hat": 6, "snare": 3, "koto": 2},
}


def arrange(score):
    name = score["id"]
    parts = {part["voice"]: dict(part, notes=list(part["notes"])) for part in score["parts"]}
    for kind, gain in TRIM.get(name, {}).items():
        parts[kind]["gain_db"] += gain

    def add(kind, gain, pan, notes):
        parts.setdefault(kind, dict(voice=kind, gain_db=gain, pan=pan, notes=[]))
        parts[kind]["notes"].extend(notes)

    def drop(kind, first, end):
        parts[kind]["notes"] = [n for n in parts[kind]["notes"] if not first <= n[1] < end]

    def chord(beat, keys, duration, vel, kind="guitar"):
        add(kind, -22 if kind == "guitar" else -27, -.38 if kind == "guitar" else .26,
            [(p, beat+.004*i, duration, vel) for i, p in enumerate(keys)])

    if name in ("menu", "twang"):
        # Shared opening. There are holes after each long bass note,
        # a second short attack, then a roll with a descending slide.
        drop("bass", 0, 12)
        for i, key in enumerate((49, 42, 47, 40, 45, 39)):
            add("bass", 0, 0, [(key, i*2, 1.14, 46), (key, i*2+1.47, .46, 41)])
        add("snare", 0, 0, [(38, 12+i, .18, 60) for i in (0, .75, 1.25, 1.75, 2.25, 2.75, 3.25)])
        if name == "twang":
            # Village 12–18 s. High answer down to the long, bent C#.
            drop("erhu", 86, 96)
            add("wah", -14.5, .21, [(p, b, d, 89) for p, b, d in [
                (80, 86, .7), (78, 86.75, .48), (76, 87.25, .72),
                (75, 88, .76), (73, 88.87, 5.06), (76, 94, .5), (75, 94.5, .5), (73, 95, .97)]])
            add("scratch", -24, .42, [(60, b, .55, 80) for b in (31, 47, 63, 79, 111)])
            for b in range(16, 112, 4):
                chord(b, (56, 61, 64), 1.82, 70, "pad")
                chord(b+2, (54, 61, 66), 1.82, 72, "pad")
                chord(b+.73, (56, 61), .13, 53)
                chord(b+3.21, (54, 58), .17, 61)
    elif name == "tutorial":
        # The sustained A# and G# follow the soft pipe fundamental.
        # The pickup has a second, overlapping high line over a quiet drone.
        for b in (16, 88):
            drop("erhu", b, b+16)
            for start in (b, b+8):
                add("flute", 0, 0, [(70, start, 3.62, 104), (68, start+3.64, 4.32, 106)])
        for b in (0, 72, 144):
            for i in (0, 8):
                chord(b+i, (58, 66, 73), 7.9, 64, "pad")
                add("bell", -28, .42, [(p, b+i+j, 1.5, 76)
                                       for j, p in enumerate((82, 85, 87, 85, 87, 85, 82))])
        for b in range(16, 192, 4):
            chord(b, (58, 63) if b % 8 == 0 else (58, 63, 66), 3.8, 59, "pad")
            add("wood", -26, .34, [(77, b+.5, .18, 66), (76, b+2.5, .18, 56)])
            add("bass", 0, 0, [(42 if b%8 == 0 else 37, b+2.49, .23, 77)])
        # Let the low instrument sing between the clipped sixteenths.
        parts["bass"]["notes"] = [(p, b, .89 if b%4 in (0, 2.75) else d, v)
                                  for p, b, d, v in parts["bass"]["notes"] if b%4 != 3.5]
    elif name == "reeds":
        for b in range(16, 224, 4):
            if 112 <= b < 128:
                continue
            chord(b+1, (59, 63) if b%16 in (4, 8) else (55, 64), .17, 45)
        for b in range(128, 160, 4):
            chord(b, (54, 61) if b%16 == 0 else (55, 59, 64), 3.76, 61, "pad")
            add("koto", 0, 0, [(66, b+.48, .35, 49), (71, b+2.5, .33, 44)])
        add("bell", 0, 0, [(83, 0, 1, 51), (78, .5, 1, 56)])
    elif name == "forest":
        # cOZ at 306.445. Short F pickup and a three-hit kick bar with
        # a much stronger drumhead mode than the other cues.
        drop("kick", 0, 176)
        for b in range(0, 176, 4):
            add("kick", 0, 0, [(36, b+t, .2, v) for t, v in ((0, 99), (1.5, 112), (3.5, 107))])
            chord(b+.39, (53, 60), .46 if b < 8 else .16, 55)
            chord(b+2.43, (53, 58), .15, 42)
            if b >= 8:
                chord(b+.04, (53, 60, 65), 3.8, 42, "pad")
        for start in (56, 120):
            drop("bass", start, start+16)
            for i, root in enumerate((34, 41, 34, 41)):
                b = start+4*i
                add("bass", 0, 0, [(root, b, 1.25, 85), (root, b+1.5, .78, 76),
                                   (36, b+2.5, .78, 83), (36, b+3.5, .38, 77)])
    elif name == "plucks":
        # A_m at 91.13. The first 16 seconds have an exposed high line
        # with ringing fifths and very little kit. Drums enter in stages.
        for kind in ("kick", "hat", "snare", "bass"):
            drop(kind, 0, 26)
        drop("erhu", 0, 18)
        add("flute", 0, 0, [(71, 0, 1.45, 90), (69, 1.5, .42, 69), (78, 2, 6, 98),
                             (78, 8, 3.8, 88), (71, 9.5, 5.7, 84), (71, 15.5, 2.45, 86)])
        add("bass", 0, 0, [(44, 0, 3.93, 34), (40, 4, .32, 30), (40, 12, .27, 36),
                           (40, 13.52, .31, 33), (40, 14, .32, 32), (40, 15, .32, 29)])
        add("koto", 0, 0, [(56, 0, 2.1, 54), (59, 2.5, 1.2, 47)])
        add("bass", 0, 0, [(56, 0, .92, 21), (59, 1.5, .26, 19)])
        for b in (0, 8, 16, 24):
            chord(b, (71, 78), 7.78, 66, "pad")
            add("hat", 0, 0, [(42, b+j*.5, .15, 21 if j%2 else 32) for j in range(16)])
            add("wood", -26, .28, [(77, b+j, .22, 65) for j in (1, 3, 5, 7)])
            add("koto", 0, 0, [(p, b+i, d, v) for p, i, d, v in [
                (71, 0, 1.93, 101), (78, 2, 2.9, 104), (76, 5, .95, 69),
                (62, 6, 1.45, 51), (59, 7.5, .49, 80)]])
            add("taiko", -22, -.14, [(41, b+4, .4, 76)])
        for b in range(34, 392, 4):
            roots = (54, 52, 47, 47) if b < 98 or b >= 298 else (52, 54, 52, 54)
            base = roots[((b-34)//4) % 4]
            chord(b, (base, base+7, base+12), min(3.9, 391.9-b), 75, "pad")
            for t in (.5, 1.5, 3.5):
                if b+t < 392:
                    chord(b+t, (base+7, base+12), .16, 62)
    elif name == "groove":
        # LNP at 0.1 s. Bright syncopated upstrokes ahead of the backbeat.
        # The large thud at the top is a kick, separate from the 58 Hz bass.
        for b in range(0, 400, 4):
            section_a = b < 112 or 176 <= b < 272
            if section_a:
                drop("bass", b, b+4)
                add("bass", 0, 0, [(p, b+t, d, v) for p, t, d, v in [
                    (35, 0, .45, 90), (47, .75, .55, 66), (35, 1.55, .82, 85),
                    (35, 2.5, .23, 89), (42, 3.5, .37, 72)]])
            else:
                # The B response holds a quieter lower octave under the lead.
                root = (43, 35, 43, 35, 38, 38, 42, 42)[((b-112)//4) % 8]
                chord(b, (root+12, root+19, root+24), 3.82, 73, "pad")
            keys = (54, 59, 62, 66) if section_a else (
                (55, 59, 62), (54, 59, 62), (55, 59, 62), (54, 59, 62),
                (54, 57, 62), (54, 57, 62), (54, 57, 61), (54, 58, 61))[((b-112)//4) % 8]
            for t, v in ((.76, 82), (1.56, 47), (2.76, 73), (3.42, 51)):
                chord(b+t, keys, .24 if v > 60 else .12, v)
            if section_a:
                add("hat", 0, 0, [(42, b+t, .1, 54) for t in (.75, 1.75, 2.75, 3.75)])
            if 64 <= b < 112 or 192 <= b < 256:
                chord(b, (71, 78, 83), 3.9, 85, "pad")
                add("flute", -22, .32, [(83, b+.17, 2.85, 74), (78, b+3, .82, 65)])
    elif name == "editor":
        # Replace guide patches with the two sung lines. Guitar continues
        # through the build and is sparser beneath the voices.
        parts["flute"].update(voice="lead", pan=.015, gain_db=-13.5)
        parts["erhu"].update(voice="nasal", pan=-.05, gain_db=-14.5)
        for b in range(16, 264, 4):
            if 64 <= b < 72:
                continue
            build = b < 32
            verse = 72 <= b < 104 or 136 <= b < 200
            row = (b//4 - (2 if b >= 72 else 0))%4
            root = (52, 52 if verse else 57, 52, 47)[row]
            if build:
                for t in (0, 1.5):
                    chord(b+t, (52, 59, 64), .83, 78)
                    chord(b+t+1, (64, 67), .24, 69)
            for t in (.51, 1.78, 2.52, 3.52):
                chord(b+t, (root+3, root+7, root+12), .2, 55 if not build else 39)
            chord(b, (root, root+7, root+12), 3.8, 76 if not verse else 57, "pad")
        for b in range(32, 264, 4):
            if not 64 <= b < 72:
                chord(b+.17, (59, 64) if b%8 == 0 else (60, 64), 1.7, 53, "pad")
        add("bell", -21, .45, [(p, b, .68, 78) for b, p in
                               [(3, 74), (8, 76), (12, 79), (19.5, 88), (23.5, 79), (28, 83)]])
        for b in (63.5, 66, 69.5, 102.5, 135, 198.75, 231):
            add("scratch", -18, -.26, [(60, b, .4, 100), (57, b+.42, .55, 94)])
        add("cry", -15, .33, [(p, b, d, 94) for p, b, d in [
            (68, 3, .68), (78, 7, .51), (72, 8, .46), (54, 10, .33), (56, 11, .33),
            (81, 12, .93), (55, 14, .4), (55, 15, .49), (77, 23, .55), (79, 29, 2.85)]])
        for b in (32, 104, 200, 232):
            add("cry", -15, .33, [(54, b+t, .33, 69) for t in (7, 7.5, 15, 23.5)])
    return list(parts.values())


def articulation(name, kind, onset):
    """Sectional gain in dB and scale of pan and room sends."""
    if name in ("menu", "twang") and onset < 16:
        return (1.7 if kind != "crash" else -6), .49
    if name == "menu":
        return (-2.7 if 32 <= onset < 48 else -1 if onset < 32 else 0), (1.22 if onset < 32 else .75)
    if name == "reeds":
        if onset < 16:
            if kind == "flute":
                return -6, .55
            return (-4 if kind == "pad" else -2), .52
        return (-2.4 if 128 <= onset < 160 else 0), .91
    if name == "forest":
        if onset < 8:
            return (-2 if kind in ("kick", "snare") else -5), 1.68
        if 56 <= onset < 72 or 120 <= onset < 136:
            return (0 if kind in ("hat", "guitar", "snare") else -2), 1.74
        return 0, 1.76
    if name == "tutorial":
        high = 16 <= onset < 32 or 88 <= onset < 104
        if high:
            return (2.6 if kind in ("flute", "snare") else 1), .61
        return (1 if 48 <= onset < 72 or 120 <= onset < 144 else 0), 1.4
    if name == "twang" and 86 <= onset < 96:
        return (-4.6 if kind == "wah" else -1), .88
    if name == "editor" and 16 <= onset < 32:
        return (-7 if kind in ("bass", "kick") else -2), 1.71
    if name == "plucks":
        if onset < 26:
            level = -1 if kind in ("flute", "pad", "bass", "taiko") else .8
            return level, (1.62 if onset < 5 else .64)
        return (1 if kind == "guitar" else 0), 1.47
    if name == "groove":
        sparse = 112 <= onset < 176 or 272 <= onset
        if sparse:
            if kind == "pad":
                return 0, 1.9
            return (-4 if kind in ("guitar", "hat", "snare", "erhu") else 0), 1.67
        return (-1 if kind == "guitar" else 0), 1.35 if onset < 80 else 1.53
    return 0, (1.04 if name == "editor" else 1.28)


def render(score):
    beat = 60/score["bpm"]
    frames = round(score["bars"]*score["beats_per_bar"]*beat*RATE)
    rng = np.random.default_rng(score["seed"])
    mix = np.zeros((frames, 2), np.float32)
    send = np.zeros(frames, np.float32)
    cache = {}
    name = score["id"]
    for part in arrange(score):
        kind = part["voice"]
        if kind in ("lead", "nasal", "cry"):
            vocals(mix, send, part, beat, rng)
            continue
        pan = part["pan"]
        gain = 10**(part["gain_db"]/20)
        wet = {"kick": .09, "bass": .08, "snare": .74, "hat": .31,
               "guitar": 1.16, "pad": 1.35}.get(kind, 1.)
        for pitch, onset, duration, velocity in part["notes"]:
            slot = (kind, pitch, duration, int(rng.integers(0, 3)))
            if slot not in cache:
                if kind == "scratch":
                    y = scratch(duration*beat, rng)
                elif kind in ONE_SHOTS and kind != "bell":
                    y = drum(kind, pitch, rng, name)
                else:
                    hz = 440 * 2**((pitch-69)/12)
                    y = pitched(kind, hz, duration*beat, rng, name)
                y[:32] *= np.linspace(0, 1, 32)
                y[-96:] *= np.linspace(1, 0, 96)
                cache[slot] = unit(y).astype(np.float32)
            delay = 0 if kind in {"bass", "kick"} else rng.normal(0, .0031)
            start = round((onset*beat + delay)*RATE)
            level, stereo = articulation(name, kind, onset)
            x = cache[slot]*(gain*velocity/100*10**(level/20))
            position = np.clip(pan*stereo, -.86, .86)
            wrap_add(send, start, x*(wet*stereo))
            wrap_add(mix[:, 0], start, x*np.sqrt(1-position))
            wrap_add(mix[:, 1], start, x*np.sqrt(1+position))
    # Two short modulated reflection paths in the sides. Circular indices
    # give the same starting room on the first and subsequent repetitions.
    for channel, cycles in enumerate([47, 53]):
        for start in range(0, frames, RATE):
            ix = np.arange(start, min(start+RATE, frames))
            delayed = ix - 811 + 46*np.sin(TAU*cycles*ix/frames)
            whole = np.floor(delayed).astype(int)
            mix[ix, channel] += .208*((whole+1-delayed)*send[whole % frames]
                                      + (delayed-whole)*send[(whole+1) % frames])
    room(mix, send, rng)
    # Static saturation, with the same transfer function across the seam.
    np.tanh((1.85 if name in ("editor", "menu", "twang") else 1.26)*mix, out=mix)
    # Roll off cymbal and wire fizz. Prime the filter from the previous bar.
    cutoff = {"tutorial": 11700, "editor": 11300, "plucks": 11900, "twang": 11400,
              "reeds": 9450, "menu": 9700, "groove": 10800}.get(name, 9900)
    cabinet = signal.butter(2, cutoff, fs=RATE, output="sos")
    for channel in range(2):
        primed = np.r_[mix[-512:, channel], mix[:, channel]]
        mix[:, channel] = signal.sosfilt(cabinet, primed)[512:]
    measured = pyln.Meter(RATE).integrated_loudness(mix)
    scale = min(10**((TARGETS.get(name, score["draft_lufs"])-measured)/20), .92/np.abs(mix).max())
    return np.rint(mix*(scale*32767)).astype("<i2")


MUSIC = Path(__file__).resolve().parents[1]/"assets/audio/music"


def encode(pcm, path):
    # Fixed stream serial and no date, title or build-path tags.
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "s16le", "-ar", str(RATE),
                    "-ac", "2", "-i", "-", "-map_metadata", "-1", "-fflags", "+bitexact",
                    "-flags:a", "+bitexact", "-c:a", "libvorbis", "-q:a", "5",
                    "-threads", "1", str(path)], input=pcm.tobytes(), check=True)


def measure(path, score):
    audio, rate = sf.read(path, dtype="float32")
    bpm = score["bpm"]
    frames = round(score["bars"]*score["beats_per_bar"]*60/bpm*RATE)
    if rate != RATE or audio.shape != (frames, 2) or sf.info(path).subtype != "VORBIS":
        raise ValueError(f"{path} expected {frames} stereo frames of 44.1 kHz Vorbis")
    peak = float(np.max(abs(audio)))
    lufs = float(pyln.Meter(rate).integrated_loudness(audio))
    seam = float(np.max(abs(audio[0]-audio[-1])))
    if not (.05 < peak < .99 and -23 <= lufs <= -12 and path.stat().st_size < 6_000_000):
        raise ValueError(f"{path} peak={peak} LUFS={lufs} bytes={path.stat().st_size}")
    if seam > np.percentile(abs(np.diff(audio, axis=0)), 99.99):
        raise ValueError(f"{path} anomalous boundary jump {seam}")
    return dict(cue=score["id"], file=path.name, bpm=bpm, bars=score["bars"],
                loop_seconds=frames/rate, frames=frames, lufs=round(lufs, 3),
                peak=round(peak, 6), seam_delta=round(seam, 6), source_study_id=score["id"])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tracks", nargs="*", metavar="CUE")
    parser.add_argument("--out", type=Path, help="scratch WAV directory (or alternate --ship destination)")
    parser.add_argument("--ogg", action="store_true", help="also encode Vorbis audition copies")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--ship", action="store_true", help="write just the eight OGGs and manifest")
    mode.add_argument("--verify", action="store_true", help="re-measure OGGs and check the manifest")
    args = parser.parse_args()
    release = args.ship or args.verify
    if release and args.tracks:
        parser.error("release mode covers the complete soundtrack")
    if not release and (not args.tracks or not args.out):
        parser.error("audition mode requires cue names and --out")
    folder = args.out or MUSIC
    if not release and folder.resolve().is_relative_to(MUSIC.resolve()):
        parser.error("use --ship for the music asset directory")
    folder.mkdir(parents=True, exist_ok=True)
    manifest = []
    for name in args.tracks or TARGETS:
        if name not in TARGETS and name != "trailer":
            parser.error(f"unknown score {name}")
        score = json.loads((SCORES / (name+".json")).read_text())
        ogg = folder / (name+".ogg")
        if not args.verify:
            pcm = render(score)
            if not args.ship:
                sf.write(ogg.with_suffix(".wav"), pcm, RATE, subtype="PCM_16")
            if args.ogg or args.ship:
                encode(pcm, ogg)
            print(name, len(pcm), "frames", flush=True)
            del pcm
        if release:
            row = measure(ogg, score)
            manifest.append(row)
            print(name, row["lufs"], "LUFS, peak", row["peak"], "seam", row["seam_delta"], flush=True)
    if release:
        size = sum(p.stat().st_size for p in folder.glob("*.ogg"))
        if size >= 25_000_000:
            raise ValueError(f"music budget exceeded ({size} bytes)")
        path = folder/"music_manifest.json"
        content = json.dumps(dict(sample_rate=RATE, cues=manifest), indent=2)+"\n"
        if args.verify:
            if content != path.read_text():
                raise ValueError(f"{path} differs from decoded audio")
        else:
            path.write_text(content)
        print("[MUSIC] decoded", len(manifest), "Vorbis loops,", size, "bytes PASS")


if __name__ == "__main__":
    main()
