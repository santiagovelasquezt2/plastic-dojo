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


class Performance:
    """One shared bar clock, independent strikes and correlated chord timing."""

    def __init__(self, score):
        self.name = score["id"]
        self.beat = 60/score["bpm"]
        self.data = json.loads((SCORES.parent/"music_performance.json").read_text()).get(self.name, {})
        self.seed = score["seed"]
        clock = np.random.default_rng([self.seed, 109])
        bars = score["bars"]
        sigma = min(6., self.data.get("bar_lag_ms", (0., 0.))[1]*.55)
        self.drift = clock.normal(0, sigma, bars+1)
        self.drift[0] = self.drift[-1] = 0.
        self.dynamics = clock.normal(0, .46, bars)
        self.chords = {}

    def note(self, kind, number, onset, duration):
        # Mixing a separate generator for each note keeps the next note
        # stable even if this excitation gets longer or changes patch.
        voice = int.from_bytes(kind.encode("ascii"), "little")
        rng = np.random.default_rng([self.seed, voice, number])
        row = self.data.get("layers", {}).get(kind, {})
        if row.get("n", 0) < 8:
            row = {}
        bar = int(onset//4)
        drift = np.interp(onset/4, [bar, bar+1], self.drift[bar:bar+2])
        # Flux peaks in the original renderer precede the nominal grid by
        # ~21 ms. Slow reed/pad envelopes need less compensation.
        offset = 19. if kind not in ("flute", "erhu", "pad", "lead", "nasal") else 8.
        if self.name in ("twang", "menu") and onset < 16:
            offset -= 13.
        if self.name == "tutorial":
            offset += 9.
        if self.name == "plucks":
            offset -= 7.
        lag, spread = row.get("lag_ms", (0., 19.))
        # A low-band attack includes part of the drum's pitch fall.
        if kind == "kick":
            lag -= 15
        # Shared attacks, effect tails and the 50 ms search radius inflate
        # spread. Shrink percussion most and let the soloists move freely.
        amount = .44 if kind in ONE_SHOTS else .61
        if kind in ("kick", "snare"):
            amount = .36
        if kind == "hat" and self.name in ("menu", "editor", "plucks"):
            amount = .74
        delta = offset + drift + .63*lag + rng.normal(0, amount*spread)
        if kind in ("guitar", "pad"):
            group = (kind, round(onset*16))
            delta = self.chords.setdefault(group, delta)+rng.normal(0, 1.7)
        if abs(onset%1-.5) < .04:
            swing = row.get("swing") or self.data.get("swing") or 1.
            delta += np.clip((swing/(1+swing)-.5)*self.beat*550, -13., 13.)
        start = round((onset*self.beat + delta*.001)*RATE)
        accent = row.get("accent_db", [0]*4)[int(onset%4)] or 0.
        dynamics = min(1.65, row.get("level_db", (0., 4.))[1]*.22)
        level = self.dynamics[bar] + np.clip(accent*.38, -1.8, 1.8) + rng.normal(0, dynamics)
        gate, variation = row.get("length_ratio") or (.8, .28)
        length = np.clip(rng.normal(.91+.10*gate, .24*variation), .74, 1.13)
        if duration > 1:
            length = .60+.4*length
        return Strike(start, duration*self.beat*length, 10**(level/20), row, rng)


class Strike:
    def __init__(self, start, hold, gain, stats, rng):
        self.start, self.hold, self.gain, self.rng = start, hold, gain, rng
        # Entry measurements begin after the transient, so they describe
        # residual bend rather than the full excursion at excitation.
        entry, spread = stats.get("entry_cents") or (0., 30.)
        self.bend = np.clip(rng.normal(1.-entry*.009, .006*spread), .4, 1.65)
        self.rate = rng.normal(stats.get("vibrato_hz") or 5.5, .32)
        self.depth = np.clip(rng.normal(stats.get("depth_cents") or 12., 3.), 4, 26)
        self.edge = 10**(rng.normal(0, min(2.9, stats.get("noise_db", (0., 6.))[1]*.3))/20)
        self.cents = rng.normal(0, 3.4)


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


def pluck(kind, hz, note, name):
    rng, hold = note.rng, note.hold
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
    phase = TAU*hz*(t-.00032*note.bend*np.exp(-t/.018))
    phase += .000017*hz*note.depth*np.sin(TAU*note.rate*t)*np.minimum(t/.28, 1)
    body += (.71*np.sin(phase) + .61*np.sin(phase*2.002)
             + .25*np.sin(phase*3.005))*np.exp(-t/(.78 if guitar else .42))
    body += .12*note.edge*noise(rng, t, 1600, 7600)*np.exp(-t/.012)
    if guitar:
        # Slightly driven, moving resonant pickup and muted tail.
        wah = .5+.5*np.cos(rng.uniform(11., 15.)*t)
        # Pickup resonance moves across the played spectrum. Bass strings
        # are attenuated here to leave space for the electric bass voice.
        body = np.tanh(2.1*(body + wah*band(body, 750, 1800)))
        body = .27*body + .92*band(body, 590, 4300)
        body += (.19+.30*wah)*band(body, 1500, 4100)
        # Pick scrape and a short filter sweep on each muted upstroke.
        scrape = note.edge*noise(rng, t, rng.uniform(710, 1200), rng.uniform(3450, 4600))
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


def reed(kind, hz, note, name):
    rng, hold = note.rng, note.hold
    flute = kind == "flute"
    t = timeline(hold+.38)
    vib = note.rate
    depth = note.depth*np.log(2)/1200
    scoop = note.bend*(.033 if flute else .069)
    pulse = TAU*vib*t + rng.uniform(0, TAU) + .29*np.sin(TAU*1.3*t)
    knots = np.arange(0, t[-1]+.08, .08)
    pressure = np.interp(t, knots, rng.normal(0, .042, len(knots)))
    # A quick finger fall on release, plus slow bow pressure drift.
    end_bend = .038 if not flute and hold < .42 else .009
    pitch = (1 - scoop*np.exp(-t/.029)
             - end_bend*np.clip((t-hold+.055)/.065, 0, 1)
             + depth*np.sin(pulse)*np.clip((t-rng.uniform(.035, .14))/.19, 0, 1) + .02*pressure)
    phase = TAU*hz/RATE*np.cumsum(pitch)
    if flute:
        # Noise jet excites a short recirculating bore. The oscillators
        # approximate a lip-locked fundamental, octave and overblown third.
        jet = note.edge*noise(rng, t, 470, rng.uniform(4900, 7400))
        breath = unit(delay_string(jet, hz, .916))
        voice = (np.sin(phase) + (.19+.29*np.exp(-t/.12))*np.sin(2*phase)
                 + .15*np.sin(3*phase) + .11*breath
                 + (.02+.12*np.exp(-t/.05))*jet)
        if name in ("tutorial", "plucks"):
            # Sustained notes have a little more even-harmonic energy.
            voice += (.11*np.sin(2*phase) + .066*np.sin(4*phase))
            if name == "tutorial":
                voice -= .046*np.sin(3*phase)
        return voice*(1+pressure)*envelope(t, .042, .13, .82, hold, .066)
    bow = note.edge*noise(rng, t, 1100, rng.uniform(4900, 6400))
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
    vibrato = 1+pressure+.09*np.sin(pulse-.8)
    return voice*vibrato*envelope(t, .028, .17, .84, hold, .062)


def pitched(kind, hz, note, name):
    rng, hold = note.rng, note.hold
    if kind in ("flute", "erhu"):
        return reed(kind, hz, note, name)
    if kind in ("koto", "guitar"):
        return pluck(kind, hz, note, name)
    if kind == "wah":
        # A fifth partial sweeping between 1.36 and 1.43 kHz over a
        # moving second partial. The fundamental is an octave below the guide.
        t = timeline(hold+.38)
        drift = (.026*np.sin(TAU*.47*t+.46)+.009*np.sin(TAU*5.1*t)
                 - .068*np.exp(-t/.024) - .058*np.clip((t-hold+.06)/.08, 0, 1))
        phase = TAU*hz*.5/RATE*np.cumsum(1+drift)
        y = .08*np.sin(phase)+np.sin(2*phase)+.12*np.sin(3*phase+.26)
        y += .81*np.sin(4*phase+.4)
        y += (.8+.58*np.sin(8*t))*np.sin(5*phase)+.19*np.sin(8*phase)
        y += .2*noise(rng, t, 900, 6100)*(.55+np.exp(-t/.044))
        return np.tanh(y)*envelope(t, .013, .16, .76, hold, .055)
    if kind == "bass":
        t = timeline(hold+.18)
        p = TAU*hz*(t-.00058*note.bend*np.exp(-t/.009))
        attack = np.exp(-t/.068)
        y = np.sin(p) + (.30+.22*attack)*np.sin(2*p)
        y += .13*attack*(np.sin(3*p)+.81*np.sin(4*p))
        if name in ("menu", "twang"):
            y += .23*np.sin(2*p) + .072*np.sin(4*p+.48) + .056*np.sin(5*p)
        y += .079*note.edge*noise(rng, t, 430, 2500)*np.exp(-t/.013)
        return np.tanh(.94*y)*envelope(t, .004, .15, .59, hold, .029)
    if kind == "pad":
        t = timeline(hold+.82)
        p = TAU*hz*t
        y = sum(np.sin(h*p*detune+rng.uniform(0, TAU))/h**1.5
                for detune in [rng.uniform(.994, .998), 1, rng.uniform(1.002, 1.006)] for h in range(1, 7))
        return y*envelope(t, .18, .35, .71, hold, .139)
    if kind == "bell":
        t = timeline(1.94)
        return sum(g*np.sin(TAU*hz*m*t)*np.exp(-t/d) for m, g, d in
                   [(1, 1, .41), (2.02, .51, .25), (2.68, .24, .18),
                    (4.19, .13, .20), (5.44, .07, .085)])
    raise ValueError(kind)


def drum(kind, pitch, note, name):
    rng = note.rng
    if kind in ("hat", "crash"):
        decay = .31 if kind == "crash" else .092 if pitch == 46 else .024
        decay *= rng.uniform(.78, 1.23)
        t = timeline(decay*7)
        metal = sum(np.sin(TAU*k*t) for k in [5831, 6294, 7729, 8731, 12124])
        return np.tanh(.09*metal+note.edge*noise(rng, t, 4600, rng.uniform(8700, 10800)))*np.exp(-t/decay)
    if kind == "snare":
        t = timeline(.44)
        freq = {"forest": 181, "menu": 205, "tutorial": 204, "reeds": 197,
                "groove": 151, "editor": 150}.get(name, 177)
        freq *= rng.uniform(.984, 1.016)
        head = np.sin(TAU*(freq*t-.51*note.bend*np.exp(-t/.011)))*np.exp(-t/.061)
        head += .41*np.sin(TAU*freq*1.81*t)*np.exp(-t/.042)
        snap = .78*note.edge*noise(rng, t, 780, 6150)*np.exp(-t/.062)
        if name == "forest":
            head = head*2.17 + .24*np.sin(2*TAU*freq*t)*np.exp(-t/.05)
            snap *= .71
        if name in ("tutorial", "editor", "groove"):
            # Two looser claps against the drumhead.
            clap = noise(rng, t, 830, 3100)
            for offset in (.009, .023):
                offset += rng.uniform(-.003, .003)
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
    p = TAU*(hz*t-bend*note.bend*sweep*np.exp(-t/sweep))
    modes = .08 if kind == "kick" else .48
    y = (np.sin(p) + modes*(np.sin(1.59*p)+.48*np.sin(2.18*p))
         * np.exp(-t/(decay*.72)))
    if kind == "kick" and name == "forest":
        y += .57*np.sin(2*p)*np.exp(-t/.09)
    if kind == "kick" and name == "groove":
        y += .31*np.sin(2*p)*np.exp(-t/.23) - .079*np.sin(3*p)
    stick = .29*note.edge*noise(rng, t, 520, 4900)*np.exp(-t/.008)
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


# Entry, nucleus, sustained centre, exit (cents). UX at 20.046 s:
# H4 rises from 1310 to 1317, the following D settles from 591 to 586 Hz.
# Reuse the contour shapes across phrases while varying each delivery.
HOOK_PATHS = (
    (-45, -11, -2, -19), (33, 7, -4, -36), (-61, 23, 9, 58), (-76, 22, 5, -24),
    (-53, -16, 6, 29), (-31, -6, 1, -34), (-47, 18, -21, -54), (46, 4, -15, -78),
)
VERSE_PATHS = (
    (83, 18, -14, -98), (-76, -27, 14, 81), (-41, -9, 23, 76), (64, -18, -11, -35),
    (56, 12, -38, 32), (-68, -27, 7, 55), (-31, 4, 23, -86), (51, 11, -9, -51),
)


def sing(kind, hz, hold, gesture, note, path, double=False):
    # Glottal pulse train, fractional event times, additive
    # aspiration, moving parallel oral/nasal resonances and unvoiced attacks.
    opera = kind == "nasal"
    shout = kind == "cry"
    consonant, vowel = gesture
    t = timeline(hold+.12)
    u = t/hold
    rng = note.rng
    attack = min(rng.uniform(.052, .095) if consonant in "sfh" else rng.uniform(.018, .05), hold*.26)
    knots = np.arange(0, t[-1]+.05, .032)
    jitter = np.interp(t, knots, rng.normal(0, .0027, len(knots)))
    # Start with a straight tone. Vibrato grows after the vowel opens.
    vibrato = note.depth*np.log(2)/1200 * (1.7 if opera else 1.)
    phase_v = TAU*note.rate*t + rng.uniform(-.65, .65) + .35*np.sin(TAU*1.7*t)
    onset = rng.uniform(.09, .21) if opera else rng.uniform(.17, .32)
    bloom = np.clip((t-onset)/.18, 0, 1)
    contour = np.interp(u, [0., .17, .73, 1.03], path)
    scoop = note.bend*(.14 if shout else .081 if opera else .031)
    pitch = (2**(contour/1200) - scoop*np.exp(-t/.038) + jitter
             + vibrato*bloom*np.sin(phase_v))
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
    # Extra air on the consonant and the open glottis at release.
    air *= note.edge
    source = buzz + air*((.14 if shout else .046)+.14*np.exp(-t/.044)
                         + .11*np.clip((u-.81)*5, 0, 1))
    scale = rng.uniform(.98, 1.02)*(.86 if shout else 1.08 if opera else 1.)
    if double:
        scale *= 1.045
    # Smooth mouth opening and vowel travel. Interpolate resonator
    # outputs so there is no discontinuity in filter state.
    opening = "i" if consonant in "yts" else "u" if consonant in "wfr" else "e"
    mouth = np.clip((t-attack*.45)/min(.13, hold*.38), 0, 1)
    mouth *= mouth*(3-2*mouth)
    voice = ((1-mouth)*throat(source, opening, scale*.96)
             + mouth*throat(source, vowel, scale))
    if kind == "lead":
        # Keep the hook open and clear above the octave doubles.
        voice -= .34*band(voice, hz*2.68, hz*3.29)
        voice -= .37*band(voice, hz*4.54, hz*5.33)
    if consonant in "nmr" or opera:
        nasality = .78*np.exp(-t/.07) + (.26 if opera else .03)
        voice += nasality*(throat(source, "n", scale)-voice)
    if consonant in "au" or hold > .46:
        closing = "i" if vowel in "aeu" else "u"
        morph = np.clip((u-rng.uniform(.51, .7))*3, 0, 1)
        morph *= morph*(3-2*morph)
        voice += morph*(throat(source, closing, scale)-voice)*(.86 if consonant in "au" else .37)
    voice *= envelope(t, attack+.019, .17, .84, hold*.94, .027)
    voice *= 1+.085*bloom*np.sin(phase_v+.33)+.06*np.cos(TAU*2.3*t)
    if consonant in "ktd":
        # Closure and release burst before the nucleus.
        voice *= np.clip((t-attack*.58)/.021, 0, 1)
        burst = noise(rng, t, {"k": 1560, "t": 3750, "d": 740}[consonant], 8700)
        voice += .34*note.edge*burst*envelope(t, .004, .008, .23, .017, .009)
    elif consonant in "sfh":
        burst = noise(rng, t, {"s": 4150, "f": 2200, "h": 610}[consonant], 9700)
        voice += .22*note.edge*burst*envelope(t, .012, .025, .64, attack*.83, .026)
    return np.tanh(.68*voice)


def scratch(hold, rng):
    # Moving groove under a virtual stylus, excited solely by filtered noise.
    t = timeline(hold+.05)
    path = np.sin(np.pi*(t/hold-.15))
    table = noise(rng, t, 340, 3900)
    y = np.interp(path, np.linspace(-1, 1, len(table)), table)
    return band(y, 330, 5300)*envelope(t, .016, .1, .76, hold, .012)


def vocals(mix, send, part, playing):
    kind = part["voice"]
    level = 10**(part["gain_db"]/20)
    for i, (pitch, onset, duration, velocity) in enumerate(part["notes"]):
        fast = kind == "lead" and 136 <= onset < 200
        if kind == "lead" and not fast:
            first = max(b for b in (32, 104, 200, 232) if b <= onset)
            idx = sum(first <= n[1] < onset for n in part["notes"])
            gesture = HOOK[idx]
            path = HOOK_PATHS[idx%8]
            # First E has energy at ~659, 988 and 1318. Use E4 as the source.
            pitch -= 12
        elif fast:
            path = VERSE_PATHS[i%8]
            pitch -= 12
        elif kind == "nasal":
            gesture = VERSE[i % len(VERSE)]
            path = VERSE_PATHS[i%8]
        else:
            gesture = "ha"
            path = (-110, 23, 56, -240)
        beats = 1 if not fast else max(1, round(duration/.49))
        for j in range(beats):
            if fast:
                gesture = RHYTHM[(i+j) % len(RHYTHM)]
            at = onset+j*duration/beats
            note = playing.note(kind, 32*i+j, at, duration/beats)
            hold, start, rng = note.hold, note.start, note.rng
            hz = 440*2**((pitch-69+note.cents/100)/12)
            if fast:
                path = VERSE_PATHS[(i+j)%8]
            x = sing(kind, hz, hold, gesture, note, path)
            gain = level*velocity/100*note.gain
            if kind == "lead" and not fast:
                gain *= (1.04, .94, .82, .89, 1.02, 1., .84, .73)[idx%8]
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
                    y = sing(kind, hz*detune*ratio, hold*.98, gesture, note, path, True)
                    wrap_add(mix[:, channel], start+int(rng.integers(383, 813))+channel*531, y*gain*(.36 if high else .45))


# Audition targets leave headroom for combat. Offsets below are trims on
# the study faders. Extra parts and articulation changes live here so that
# the published transcriptions and their paired MIDI stay reproducible.
TARGETS = {"menu": -22.55, "editor": -22.87, "tutorial": -21.95, "reeds": -22.78,
           "forest": -22.55, "twang": -22.52, "plucks": -20.65, "groove": -21.93}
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


def arrange(score, study=False):
    """Keep the study note anchors stable as the arrangement evolves."""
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
        if not study:
            add("koto", 0, 0, [(p, b, d, v) for p, b, d, v in [
                (71, .38, .3, 76), (76, .76, .6, 78), (71, 2.97, .54, 56),
                (69, 3.49, .6, 46), (71, 4.3, .3, 47), (76, 5.48, .42, 52),
                (74, 6.2, .28, 39), (71, 6.48, .73, 44)]])
            add("wood", 0, 0, [(76, t, .14, 65) for t in (.38, .79, 4.32, 6.28)])
            for b in (128, 132, 136):
                add("hat", 0, 0, [(42, b+.5, .14, 67), (42, b+3.77, .14, 55)])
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
        if not study:
            add("hat", 0, 0, [(42, b+.75, .12, 49) for b in range(0, 8, 2)])
            add("hat", 0, 0, [(42, b+2.75, .12, 42) for b in range(56, 72, 4)])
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
        if not study:
            add("koto", 0, 0, [(59, .26, 2.6, 70), (64, 2.25, 2.52, 68), (59, 3.75, 1.33, 56)])
            add("hat", 0, 0, [(42, b, .12, 22) for b in (.25, 2.25, 4.25, 5.25, 12.25)])
            # Under the bright string there is also a strong, long
            # low-mid resonance around F3 / F#3.
            add("bass", 0, 0, [(54, .065, 2.74, 49), (52, 3., 1.83, 43)])
            add("koto", 0, 0, [(54, .18, 2.44, 77), (52, 3.04, 1.91, 76)])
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
                # B keeps the fine subdivisions. Ease off the on-beat
                # strings and move the answering bass down a register.
                root = (43, 35, 43, 35, 38, 38, 42, 42)[((b-112)//4) % 8]
                chord(b, (root+12, root+19, root+24), 3.82, 73, "pad")
                if not study:
                    add("hat", 0, 0, [(42, b+t, .1, v) for t, v in
                                      ((.25, 37), (.75, 51), (1.25, 45), (1.75, 56),
                                       (2.25, 41), (2.75, 51), (3.25, 43), (3.75, 39))])
                    if root == 42:
                        # Shared 184, 277, 559, 838 then 496 Hz lines in sD5
                        # and LNP. Neither capture supports a stationary F#2.
                        drop("bass", b, b+4)
                        drop("erhu", b, b+4)
                        if (b-112)%32 == 24:
                            low = [(35, 0, .7), (30, 1, .46), (35, 1.5, 1.18), (35, 3, .62)]
                            lead = [(76, 0, 2.59), (73, 2.82, .7)]
                            add("koto", 0, 0, [(61, b+.67, 2.19, 98), (54, b+1.47, 1.9, 87)])
                        else:
                            low = [(30, 0, .74), (40, 1, .55), (38, 1.75, .88), (40, 3, .67)]
                            lead = [(73, 1.01, 2.11), (71, 3.12, 1.38)]
                        add("bass", 0, 0, [(p, b+t, d, 93) for p, t, d in low])
                        add("flute", -22, .32, [(p, b+t, d, 123) for p, t, d in lead])
                        add("erhu", 0, 0, [(p-12, b+t, d, 64) for p, t, d in lead])
            keys = (54, 59, 62, 66) if section_a else (
                (55, 59, 62), (54, 59, 62), (55, 59, 62), (54, 59, 62),
                (54, 57, 62), (54, 57, 62), (54, 57, 61), (54, 58, 61))[((b-112)//4) % 8]
            for t, v in ((.76, 82), (1.56, 47), (2.76, 73), (3.42, 51)):
                chord(b+t, keys, .24 if v > 60 else .12, v)
            if section_a:
                add("hat", 0, 0, [(42, b+t, .1, 54) for t in (.75, 1.75, 2.75, 3.75)])
                if not study:
                    add("hat", 0, 0, [(42, b+t, .1, 40) for t in (.25, 1.25, 2.25, 3.25) if b%8 == 0])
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
            if not study:
                # The editor's high layer has a second, quiet offbeat
                # between the straight eighths, particularly in the verse.
                for t in ((.75, 1.75, 2.75, 3.75) if build or verse else (.75, 1.75, 3.75)):
                    add("hat", 0, 0, [(42, b+t+.035, .12, 41 if verse else 36)])
                if verse:
                    chord(b, (52, 55, 59, 62), 3.86, 82, "pad")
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
    if not study and name == "plucks":
        # Leave space around the ringing pickup before the kit settles.
        parts["hat"]["notes"] = [(p, b, d, 6 if b in (7, 8.5, 11.5, 13, 14.5, 15.5) else v)
                                 for p, b, d, v in parts["hat"]["notes"]]
    if not study and name in ("menu", "twang"):
        # Choked early upstrokes, then the unanswered last beat.
        parts["hat"]["notes"] = [(p, b, d, v*.27 if b in (3.5, 5.5, 7.5, 9.5, 11.5) else v)
                                 for p, b, d, v in parts["hat"]["notes"]]
    if not study and name == "groove":
        # Stereo string answer doubles the longer flute calls.
        for b in (64, 80, 96, 192, 208, 224, 240):
            for i, p in enumerate((78, 76, 74, 71)):
                chord(b+i*4, (p-12, p), 3.42, 81, "pad")
        # B turnaround. The subdivisions lean into the gaps left by the
        # snare. Keep the last call above the nominal C# (~559 Hz).
        def answer(b):
            return (112 <= b < 176 or b >= 272) and (b-112)%32 >= 24
        for kind in ("hat", "snare"):
            notes = []
            for p, b, d, v in parts[kind]["notes"]:
                if answer(b):
                    step = round(b*4)%32
                    if step in (5, 7, 9, 17, 21, 25, 29):
                        v = 93
                    elif step in (3, 4, 12, 13, 14, 18, 22, 30):
                        v *= .29
                notes.append((p, b, d, v))
            parts[kind]["notes"] = notes
        parts["flute"]["notes"] = [(p+.16 if answer(b) else p, b, d, v)
                                   for p, b, d, v in parts["flute"]["notes"]]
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
            if kind == "bass":
                return 3, 1.0
            if kind == "flute":
                return 4, 1.78
            if kind == "pad":
                return 0, 1.9
            return (-4 if kind in ("guitar", "hat", "snare", "erhu") else 0), 1.67
        return (-1 if kind == "guitar" else 0), 1.35 if onset < 80 else 1.53
    return 0, (1.04 if name == "editor" else 1.28)


def perform(score):
    beat = 60/score["bpm"]
    frames = round(score["bars"]*score["beats_per_bar"]*beat*RATE)
    rng = np.random.default_rng(score["seed"])
    mix = np.zeros((frames, 2), np.float32)
    send = np.zeros(frames, np.float32)
    playing = Performance(score)
    name = score["id"]
    for part in arrange(score):
        kind = part["voice"]
        if kind in ("lead", "nasal", "cry"):
            vocals(mix, send, part, playing)
            continue
        pan = part["pan"]
        gain = 10**(part["gain_db"]/20)
        wet = {"kick": .09, "bass": .08, "snare": .74, "hat": .31,
               "guitar": 1.16, "pad": 1.35}.get(kind, 1.)
        for i, (pitch, onset, duration, velocity) in enumerate(part["notes"]):
            note = playing.note(kind, i, onset, duration)
            if kind == "scratch":
                y = scratch(note.hold, note.rng)
            elif kind in ONE_SHOTS and kind != "bell":
                y = drum(kind, pitch, note, name)
            else:
                hz = 440 * 2**((pitch-69+note.cents/100)/12)
                y = pitched(kind, hz, note, name)
            y[:32] *= np.linspace(0, 1, 32)
            y[-96:] *= np.linspace(1, 0, 96)
            start = note.start
            level, stereo = articulation(name, kind, onset)
            x = unit(y).astype(np.float32)*(gain*velocity/100*note.gain*10**(level/20))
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
    return mix


# Mix snapshots for recurring sections. Trim and side level in dB, crest
# expansion, sustain lift, then octave EQ gains from 44 Hz through 11 kHz.
# The same snapshot applies each time an arrangement section returns.
MIX = {
    "menu": {
        "open": (0.4, -1.7, -0.23, 0.09, [1.5, -0.5, -1, 1, 1, -2, 2, 3.5, -12]),
        "bass": (-0.3, 4, 0.33, 0.15, [5, 0, 1, -0.5, 0, 0.5, -1, -3.5, 5]),
        "reply": (-1, -3, 0.19, 0.44, [-2, 0, 1, 0, -1, 0.5, -1, -1.5, 5]),
    },
    "editor": {
        "open": (-1.4, -0.3, 0.18, -0.09, [0.5, -5.5, -3, 6.5, 1, -2.5, -1, -1.5, -1]),
        "hook": (-2.2, -1.3, -0.16, 0.18, [0, 0.5, 0, 2.5, 0, -1.5, -5.5, -0.5, 5]),
        "verse": (-1.8, -4.8, -0.22, -0.04, [6, -6, 0.5, 5, 4.5, -4.5, -2, -1, 5.5]),
        "rhythm": (-1.85, -4, -0.31, -0.34, [4, -4.5, -0.5, 5, 4, -7, -3, 1.5, 4]),
    },
    "tutorial": {
        "pipe": (-1.05, -2, 0.18, 0.25, [10, -6, 7, 1, 0, 6, 0.5, 2, 0]),
        "pluck": (-0.9, 0.2, 0.54, 0.19, [9, -2, 0, -1, 5, -5, 3, 7, 5]),
        "reply": (-0.9, -0.75, -0.3, 0.34, [11, -3.5, 3, -0.5, 6, -4.5, -1, 4, 5]),
    },
    "reeds": {
        "open": (-2, -5.3, 0.16, 0.16, [-1.5, -2, -9, 6, 1, -1, 1.5, 0, -10]),
        "bass": (-0.65, 1.6, 0.44, -0.41, [-0.5, 0, 1, 1, 2, -2, -3, -3, 3.5]),
        "bow": (-1.9, -3, -0.11, -0.13, [2.5, -1, 2.5, 2.5, 7.5, -3, -6.5, 0.5, 4.5]),
    },
    "forest": {
        "open": (-0.35, 1.6, 0.52, 0.23, [-1, 5, -3.5, 1, 3, 2, -3, -4, 6]),
        "bass": (-2.68, -0.5, -0.29, -0.31, [-3.5, 2, -1.5, 2, -1, 3, -0.5, -4.5, 5]),
    },
    "twang": {
        "open": (-0.15, -2.7, 0.44, 0, [8, -4, 2, 3, 0.5, -2, 2.5, 4, 4]),
        "wah": (0, -2.6, -0.15, 0.15, [2, -1.5, 0.5, 1, 1.5, -1, 1.5, 0.5, 4]),
        "reply": (-1.75, 0.2, -0.08, 0.01, [1, 0, 1, -1, 5, -6, 2, 0, 2]),
    },
    "plucks": {
        "open": (-2.35, 7.5, 0.61, 0.17, [0, 2, 9, -2.5, -7, -2, 0.5, 1, -4]),
        "pickup": (3, -1.2, 0.4, 0.26, [-11, 3, 4, -8, 2, 2.5, 4.5, -1, -3.5]),
        "pluck": (2.15, 0.65, 0.5, -0.05, [5, -3, -1, 0, 3, -2, 3.5, 3.5, 2]),
    },
    "groove": {
        "kick": (1.25, 3.9, 0.55, 0.43, [-4, 3, -2.5, -1, -2, -2.5, -2.5, -0.5, 3.5]),
        "riff": (0.95, 4.5, 0.44, -0.08, [-5, 2.5, -1.5, 3, -0.5, 0, -7, -2, 2.5]),
        "reply": (-1.85, 9, 0.15, -0.08, [6.5, 0.5, 3, -5, -6.5, -0.5, 3.5, -6, -1.5]),
    },
}
# Zero-based bar numbers. A blank preset is the unaccented verse bed.
SECTIONS = {
    "menu": [(0, "open"), (4, "bass"), (8, "reply"), (12, ""), (28, "reply"), (32, "")],
    "editor": [(0, ""), (4, "open"), (8, "hook"), (16, ""), (18, "verse"),
               (26, "hook"), (34, "rhythm"), (50, "hook")],
    "tutorial": [(0, ""), (4, "pipe"), (8, "reply"), (12, "pluck"), (18, ""),
                 (22, "pipe"), (26, "reply"), (30, "pluck"), (32, "reply"), (36, ""), (40, "reply")],
    "reeds": [(0, "open"), (4, ""), (12, "bow"), (20, ""), (32, "bass"),
              (36, "bow"), (40, ""), (48, "bow")],
    "forest": [(0, "open"), (2, ""), (14, "bass"), (18, ""), (30, "bass"), (34, "")],
    "twang": [(0, "open"), (4, ""), (12, "reply"), (20, "wah"), (24, "")],
    "plucks": [(0, "open"), (2, "pickup"), (7, ""), (8, "pluck"), (24, ""),
               (41, "pluck"), (57, ""), (74, "pluck"), (90, "")],
    "groove": [(0, ""), (16, "kick"), (20, "riff"), (28, "reply"), (44, ""),
               (48, "kick"), (52, "riff"), (64, ""), (68, "reply")],
}


def finish_section(x, preset):
    from scipy.ndimage import uniform_filter1d
    if preset is None:
        return x
    trim, side_db, punch, sustain, gains = preset
    # Linked stereo envelopes. Lift quiet inter-note tails independently
    # of the very shortest crests. Static so no limiter state at beat zero.
    power = np.maximum(np.mean(x*x, axis=1), 1e-10)
    mean = uniform_filter1d(power, 6615)
    fast = uniform_filter1d(power, 441)
    # Use a sub-millisecond envelope rather than distorting each cycle.
    crest = uniform_filter1d(power, 17)
    shape = np.clip(crest/(fast+1e-7), .12, 24)**(.5*punch)
    shape *= np.clip(mean/(fast+1e-7), .1, 12)**(.5*sustain)
    y = x*shape[:, None]
    mid = y.mean(axis=1, keepdims=True)
    y = mid + (y-mid)*10**(side_db/20)
    # A symmetric FIR leaves the score clock unchanged. Match broad tone
    # without imprinting narrow lines from individual notes or game effects.
    centers = np.sqrt(2)*31.25*2**np.arange(9)
    taps = signal.firwin2(3073, np.r_[0, centers, RATE/2],
                          10**(np.r_[gains[0], gains, gains[-1]]/20), fs=RATE)
    y = signal.oaconvolve(y, taps[:, None].astype(np.float32), mode="same", axes=0)
    # Bring out accents without turning every drum cycle into a new
    # harmonic. Link channels, hold peaks for 4 ms and soften both edges.
    from scipy.ndimage import maximum_filter1d
    peak = maximum_filter1d(np.maximum(abs(y[:, 0]), abs(y[:, 1])), 177)
    threshold = 2.8*np.sqrt(np.mean(y*y))
    change = np.clip(peak/(threshold+1e-7), 1, 2.6)**(.74*punch)
    y *= uniform_filter1d(change, 127)[:, None]
    y *= 10**(trim/20)*np.sqrt(np.mean(power)/(np.mean(y*y)+1e-12))
    return y


def master(mix, score):
    name = score["id"]
    if name not in SECTIONS:
        return mix
    # A second, longer high-frequency room carries cymbal wash and bow
    # noise between strikes. Filter the send to keep the kick centred.
    rng = np.random.default_rng([score["seed"], 385])
    t = timeline(1.16)
    dry = mix.mean(axis=1)
    bright = band(np.r_[dry[-512:], dry], 1040, 11500)[512:].astype(np.float32)
    for channel in range(2):
        ir = rng.normal(size=len(t))*np.exp(-6.1*t)*(t > .026)
        ir *= .51/np.linalg.norm(ir)
        wrap_add(mix[:, channel], 0, signal.oaconvolve(bright, ir.astype(np.float32)))
    # Overlap adjacent settings across a 120 ms transition. Pad from
    # neighbouring bars, including across the seam, for filter history.
    edge, pad = 2646, 4410
    fade = np.sin(np.linspace(0, np.pi/2, 2*edge))[:, None]**2
    out = np.zeros_like(mix)
    padded = np.pad(mix, ((pad+edge, pad+edge), (0, 0)), mode="wrap")
    events = SECTIONS[name]+[(score["bars"], "")]
    for (first, key), (end, _) in zip(events, events[1:]):
        a, b = [round(bar*240*RATE/score["bpm"]) for bar in (first, end)]
        x = padded[a:b+2*(edge+pad)]
        y = finish_section(x, MIX[name].get(key))[pad:-pad].copy()
        y[:2*edge] *= fade
        y[-2*edge:] *= fade[::-1]
        wrap_add(out, a-edge, y)
    # Long exposed pipe and pluck notes can stack for a whole bar.
    # Ride those swells slowly without flattening the individual strokes.
    if name in ("tutorial", "plucks"):
        bars = np.rint(np.linspace(0, len(out), score["bars"]+1)).astype(int)
        levels = np.array([10*np.log10(np.mean(out[a:b]**2)+1e-10)
                           for a, b in zip(bars, bars[1:])])
        correction = np.clip(.45*(np.median(levels)-levels), -1.25, 1.25)
        if name == "plucks":
            correction[8:] = 0
        for i, (a, b) in enumerate(zip(bars, bars[1:])):
            ride = np.interp(np.arange(b-a), [0, edge*3, b-a-edge*3, b-a],
                             [(correction[i-1]+correction[i])*.5, correction[i],
                              correction[i], (correction[i]+correction[(i+1)%len(levels)])*.5])
            out[a:b] *= 10**(ride[:, None]/20)
    return out


def render(score):
    name = score["id"]
    mix = master(perform(score), score)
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
