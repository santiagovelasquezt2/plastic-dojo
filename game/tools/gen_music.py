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
        # A four-bar breath with a different emphasis on the answering four.
        arc = np.resize([-.9, -.3, .35, .75, -.48, .22, .76, -.32], bars)
        self.dynamics = arc + clock.normal(0, .51, bars)
        self.pocket = clock.uniform(7, 14, bars)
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
        if kind == "snare" or (kind == "hat" and onset % .5 > .19):
            # Share the late backbeat with the light strokes. Leave the
            # measured eighth-note swing intact (~51% in the two funk cues).
            delta += self.pocket[bar] - 6.
        elif kind == "kick" and onset % 1:
            delta += rng.uniform(-9., 9.)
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
        if kind in ("hat", "kick", "snare", "guitar"):
            level += rng.uniform(-2., 2.)
            level = np.clip(level, -5., 4.)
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


def ramp(x):
    u = np.clip(x, 0, 1)
    return u*u*(3-2*u)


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
    ringing = guitar and name in ("menu", "twang") and hold > .29
    release = .111 if ringing else .064
    t = timeline(hold+7*release)
    period = int(RATE/hz)
    # Excite at a point along the string. Cancel partials near the bridge.
    pull = max(2, round(period * rng.uniform(.13, .26)))
    burst = np.zeros_like(t)
    burst[:period] = rng.normal(size=period)
    burst -= np.roll(burst, pull)
    body = delay_string(burst, hz, np.exp(-1/(hz*(.36 if guitar else .62))))
    body = unit(band(body, 130, 5300))
    # Pull sharp then settle as the tension drops. Slightly inharmonic
    # second/third modes lose energy first as the palm comes down.
    phase = TAU*hz*(t-.00053*note.bend*np.exp(-t/.021))
    body += (.71*np.sin(phase)*np.exp(-t/.64)
             + .61*np.sin(phase*2.002)*np.exp(-t/.36)
             + .36*np.sin(phase*3.005)*np.exp(-t/.19))
    body += .10*note.edge*noise(rng, t, 1070, 3150)*np.exp(-t/.012)
    if guitar:
        wah = .5+.5*np.cos(rng.uniform(11., 15.)*t)
        body = np.tanh(1.75*(body + wah*band(body, 710, 1730)))
        body = .43*body + .79*band(body, 360, 3950)
        body += (.16+.33*wah)*band(body, 1330, 3510)
        scrape = note.edge*noise(rng, t, rng.uniform(620, 1050), rng.uniform(2900, 3500))
        body += .15*scrape*np.exp(-t/.031)
        if ringing:
            body += .11*scrape*np.exp(-t/.31)
        body += .14*np.sin(TAU*(480*t-.94*np.exp(-t/.04)))*np.exp(-t/.059)
    elif name == "plucks":
        body += .15*np.sin(phase*2.005)*np.exp(-t/.16)
        body += .098*np.sin(phase*4.009)*np.exp(-t/.24)
    # The pitch of the delay line follows the fretting hand too. Interpolate
    # the whole bridge output, including pick and damped string resonances.
    cents = rng.uniform(12, 23)*np.sin(TAU*rng.uniform(4.8, 5.8)*t)*ramp((t-.08)/.15)
    cents += rng.uniform(-10, 10)*ramp(t/.28)
    body = np.interp(np.cumsum(2**(cents/1200))/RATE, t, body)
    dull = signal.lfilter(*signal.butter(2, 1050, fs=RATE), body)
    body = dull + (body-dull)*(.23+.77*np.exp(-t/.23))
    attack = rng.uniform(.006, .011) if guitar else rng.uniform(.004, .008)
    return body * envelope(t, attack, .32, .71 if guitar else .33, hold, release)


def reed(kind, hz, note, name):
    rng, hold = note.rng, note.hold
    flute = kind == "flute"
    t = timeline(hold+.48)
    vib = note.rate
    depth = np.clip(note.depth, 12, 24)*np.log(2)/1200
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
        t = timeline(hold+.48)
        drift = (.026*np.sin(TAU*.47*t+.46)+.009*np.sin(TAU*5.1*t)
                 - .068*np.exp(-t/.024) - .058*np.clip((t-hold+.06)/.08, 0, 1))
        phase = TAU*hz*.5/RATE*np.cumsum(1+drift)
        y = .08*np.sin(phase)+np.sin(2*phase)+.12*np.sin(3*phase+.26)
        y += .81*np.sin(4*phase+.4)
        y += (.8+.58*np.sin(8*t))*np.sin(5*phase)+.19*np.sin(8*phase)
        y += .2*noise(rng, t, 900, 6100)*(.55+np.exp(-t/.044))
        return np.tanh(y)*envelope(t, .013, .16, .76, hold, .055)
    if kind == "bass":
        # Finger, fret and body. A short pitch drop gives way to slight
        # left-hand movement, with sympathetic modes blooming after contact.
        release = rng.uniform(.068, .091)
        t = timeline(hold+7*release)
        finger = .052*note.bend*np.exp(-t/.026)
        drift = .0045*np.sin(TAU*note.rate*t)*ramp(t/.19)
        p = TAU*hz/RATE*np.cumsum(1+finger+drift-.008*ramp((t-hold+.04)/.11))
        bloom = ramp(t/.025)*np.exp(-t/.16)
        fundamental = np.interp(hz, [50, 90, 126], [.60, .79, .95])
        second = .31 if name in ("menu", "twang") else .25
        y = fundamental*np.sin(p) + (second+.24*bloom)*np.sin(2.001*p+.46)
        y += (.086+.21*bloom)*np.sin(3.002*p+.17)
        y += (.066+.1*bloom)*np.sin(4.005*p+.48) + .046*np.sin(5.009*p)*np.exp(-t/.24)
        y += .13*note.edge*noise(rng, t, 225, 1870)*np.exp(-t/.024)
        # Asymmetric pickup drive produces a softer second harmonic.
        y = np.tanh(.98*y+.17)-np.tanh(.17)
        return y*envelope(t, rng.uniform(.008, .015), rng.uniform(.15, .24), .43, hold, release)
    if kind == "pad":
        t = timeline(hold+1.02)
        # Loose bowed divisi. Independent slow motion across each desk,
        # with a faster decay for the high modes and audible bow air.
        y = np.zeros_like(t)
        for detune in (-.004, 0., .004):
            vibrato = np.sin(TAU*rng.uniform(4.7, 5.8)*t+rng.uniform(0, TAU))
            drift = .006*np.sin(TAU*rng.uniform(.6, 1.4)*t+rng.uniform(0, TAU))
            p = TAU*hz/RATE*np.cumsum(1+detune+drift+.008*vibrato*ramp(t/.18))
            for h in range(1, 6):
                y += np.sin(h*p+rng.uniform(0, TAU))*np.exp(-t*(h-1)*.61)/h**1.35
        y += .17*note.edge*noise(rng, t, 370, 2450)
        return y*envelope(t, .115, .35, .49, hold, .139)
    if kind == "slide":
        # Short bent reply approaching E5 from B5 in the second bar.
        t = timeline(hold+.44)
        contour = np.interp(t/hold, [0, .28, .46, .82, 1.05], [0, 9, -470, -502, -709])
        p = TAU*hz/RATE*np.cumsum(2**((contour+15*np.sin(32*t))/1200))
        y = np.sin(p)+.5*np.sin(2*p)*np.exp(-t/.26)+.15*noise(rng, t, 440, 2800)
        return y*envelope(t, .018, .13, .72, hold, .057)
    if kind == "bell":
        t = timeline(3.)
        p = TAU*hz*(t-.00009*np.exp(-t/.013))
        return ramp(t/.003)*sum(g*np.sin(m*p)*np.exp(-t/d) for m, g, d in
                   [(1, 1, .41), (2.02, .51, .25), (2.68, .24, .18),
                    (4.19, .13, .20), (5.44, .07, .085)])
    raise ValueError(kind)


def drum(kind, pitch, note, name, velocity, onset):
    rng = note.rng
    force = np.clip(velocity*note.gain/91, .34, 1.42)
    brightness = 1400*(force-.92)+rng.uniform(-460, 460)
    if kind in ("hat", "crash"):
        decay = .32 if kind == "crash" else .085 if pitch == 46 else .031
        decay *= rng.uniform(.81, 1.18)*(.76+.24*force)
        t = timeline(decay*7.5)
        # Thin brass has a spread of inharmonic modes and a noisy stick
        # contact. The highest modes die first as the plates close.
        metal = np.zeros_like(t)
        for k in (3383, 4172, 5391, 5894, 6730, 7565):
            p = TAU*k*rng.uniform(.992, 1.008)*(t-.00024*np.exp(-t/.017))
            metal += np.sin(p)*np.exp(-t*k/(decay*6700))
        wash = noise(rng, t, 2890, 7580+brightness)
        contact = noise(rng, t, 1210, 3530)*np.exp(-t/.017)
        edge = .14*metal + .62*note.edge*wash + .48*contact
        return np.tanh(edge)*ramp(t/rng.uniform(.003, .007))*np.exp(-t/decay)
    if kind == "snare":
        t = timeline(.56)
        freq = {"forest": 181, "menu": 205, "tutorial": 204, "reeds": 197,
                "groove": 151, "editor": 150}.get(name, 177)
        freq *= rng.uniform(.98, 1.02)
        # cOZ 306.445 has a prominent drumhead. The same resonance
        # recedes under the F and Bb bass line at 499.3.
        exposed = name == "forest" and onset < 8
        body, decay = {"editor": (.55, .034), "forest": (1.65, .055) if exposed else (.72, .033),
                       "groove": (.91, .039)}.get(name, (1., .046))
        head = np.zeros_like(t)
        for ratio, amplitude, duration in [(1, body, decay), (1.81, .36, .032),
                                            (2.16, .32, .027), (2.68, .18, .019)]:
            p = TAU*freq*ratio*(t-.003*note.bend*np.exp(-t/.015))
            strength = 1.58 if name == "groove" and ratio > 1 else 1.
            head += strength*amplitude*np.sin(p)*np.exp(-t/duration)
        # Wire T40 depends on the strike. The editor has a longer
        # brush contact followed by a soft, short wash.
        brush = name == "editor"
        contact = rng.uniform(.019, .031) if brush else rng.uniform(.004, .008)
        length = (.136 if name == "forest" else .159)+.057*(force-1)+rng.uniform(-.019, .019)
        cutoff = 4760 if name == "forest" else 5160 if brush else 5550
        wire = noise(rng, t, 1390 if brush else 790, cutoff+.66*brightness)
        snap = wire*note.edge*ramp(t/contact)*np.exp(-np.maximum(t-contact, 0)*4.6/length)
        snap *= .43 if exposed else .49 if brush else .65
        shell = noise(rng, t, 245, 1060+brightness*.21)
        if name in ("tutorial", "groove", "editor"):
            for offset in (.009, .023):
                dt = t-offset-rng.uniform(-.003, .003)
                snap += .23*noise(rng, t, 730, 3100)*ramp(dt/.004)*np.exp(-dt/.022)
        y = ramp(t/.004)*(head+.31*shell*np.exp(-t/.049)) + snap
        return np.tanh(1.15*y)
    if kind == "wood":
        t = timeline(.16)
        p = TAU*(t-.00044*np.exp(-t/.011))*(785 if pitch == 76 else 538)
        return ramp(t/.002)*(np.sin(p)+.45*np.sin(2.73*p)+.4*noise(rng, t, 810, 4100)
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
    decay *= rng.uniform(.85, 1.13)*(.81+.19*force)
    hz *= rng.uniform(.984, 1.016)
    t = timeline(decay*7.5)
    p = TAU*(hz*t-bend*note.bend*sweep*np.exp(-t/sweep))
    modes = .08 if kind == "kick" else .48
    y = (np.sin(p) + modes*(np.sin(1.59*p)+.48*np.sin(2.18*p))
         * np.exp(-t/(decay*.72)))
    if kind == "kick" and name == "forest":
        y += .57*np.sin(2*p)*np.exp(-t/.09)
    if kind == "kick" and name == "groove":
        y += .31*np.sin(2*p)*np.exp(-t/.23) - .079*np.sin(3*p)
    stick = .23*note.edge*noise(rng, t, 420, 3650+brightness)*np.exp(-t/.011)
    if kind == "kick":
        y += .23*np.sin(2.12*p)*np.exp(-t/.061)
    return ramp(t/rng.uniform(.0025, .005))*(np.tanh(1.2*y)*np.exp(-t/decay) + stick)


def wrap_add(track, start, x):
    """Carry releases and room tails across beat zero."""
    start %= len(track)
    while len(x):
        n = min(len(track)-start, len(x))
        track[start:start+n] += x[:n]
        x = x[n:]
        start = 0


def room(mix, send, rng):
    # Stereo room. Each source has its own pair of paths to the ears.
    # Low-mid reflections survive longer than the wire and pick noise.
    t = timeline(1.1)
    for source in range(2):
        for channel in range(2):
            same = source == channel
            impulse = band(rng.normal(size=len(t)), 195, 3850 if same else 3160)
            impulse *= np.exp(-7.5*t)*ramp((t-.029)/.032)
            impulse *= (.204 if same else .137)/np.linalg.norm(impulse)
            for ms, gain in [(20, .105), (31, -.083), (48, .065), (74, .043)]:
                delay = ms+rng.uniform(-2, 2)+(0 if same else 5)
                impulse[round(RATE*delay*.001)] += gain*(1 if same else .62)
            wet = signal.oaconvolve(send[:, source], impulse.astype(np.float32))
            wrap_add(mix[:, channel], 0, wet)


def brush_bed(mix, rng, name, beat):
    # Quiet room air and moving brushes. Derive intensity from a slow
    # envelope of the performed music. Keep filter history at beat zero.
    from scipy.ndimage import uniform_filter1d
    count = len(mix)
    level = np.sqrt(uniform_filter1d(np.mean(mix*mix, axis=1), RATE//3, mode="wrap"))
    level = .56*level+.44*level.mean()
    gain = {"forest": .077, "editor": .063, "groove": .054, "menu": .041}.get(name, .048)
    for channel in range(2):
        air = rng.standard_normal(count, dtype=np.float32)
        y = band(np.r_[air[-1024:], air], 530, 4150)[1024:].astype(np.float32)
        y *= gain/np.std(y)
        for start in range(0, count, RATE):
            ix = np.arange(start, min(start+RATE, count))
            pulse = 1+.19*np.sin(TAU*2*ix/(RATE*beat)+.6*channel)
            mix[ix, channel] += y[ix]*pulse*level[ix]


# Attack consonant, open vowel and optional closing vowel. These are
# gestural cues, not text-to-speech. The 31 chorus notes repeat four times.
HOOK = ("ra do ka ne fu ui ha ya  fi te ki ne sa ai yu ha "
        "ra do ka ne fu ui ho ya  he mi ni sa ai ya hu").split()
VERSE = "ni ya ho we ai he ne ya ki yo ai ne wa hi yo".split()
RHYTHM = "ka te fu ma yo ti se ho ki ha yu ke ra da".split()
FORMANTS = {
    "a": (735, 1310, 2780, 3630), "o": (580, 1440, 2610, 3400),
    "u": (445, 970, 2440, 3410), "e": (635, 1690, 2680, 3650),
    "i": (415, 2120, 3080, 3890), "n": (275, 1170, 2200, 2860),
}


def throat(source, path):
    # Four moving parallel resonators. Translate to complex baseband,
    # integrate with a one-pole lowpass and rotate back. A continuous
    # phase accumulator moves the poles without resetting filter state.
    voice = .066*source
    for center, width, gain in zip(path, (91, 164, 266, 330), (1.54, 2.02, .84, .41)):
        carrier = np.exp(1j*TAU/RATE*np.cumsum(center))
        radius = np.exp(-np.pi*width/RATE)
        state = signal.lfilter([1-radius], [1., -radius], source*carrier.conj())
        voice += 2*gain*(carrier*state).real
    return voice


def glottis(phase, opening, closure):
    # Rosenberg flow pulse with the differentiated lip radiation term.
    # A narrow closing phase drives the upper resonances. The folds stay
    # closed for the rest of each cycle.
    u = phase % 1
    rise = .5-.5*np.cos(np.pi*np.minimum(u/opening, 1))
    fall = np.cos(np.pi*.5*np.clip((u-opening)/closure, 0, 1))
    flow = rise*fall
    source = np.diff(flow, prepend=flow[0])
    return source/(np.std(source)+1e-8)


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


def sing(kind, hz, hold, gesture, note, path, glide, index, double=False):
    opera, shout = kind == "nasal", kind == "cry"
    consonant, vowel = gesture
    rng = note.rng
    t = timeline(hold+.29)
    u = t/hold
    breath = consonant in "sfh"
    attack = min(rng.uniform(.046, .069) if breath else rng.uniform(.02, .043), hold*.29)
    knots = np.arange(0, t[-1]+.05, .029)
    jitter = np.interp(t, knots, rng.normal(0, 3.2, len(knots)))
    # Carry the previous pitch through the new consonant. UX at 20 s
    # has an almost straight E4, then D4. Leave those long nuclei steady
    # until their release and let the answering voice vibrate earlier.
    rate = rng.uniform(5.2, 5.8)
    pulse = TAU*rate*t+rng.uniform(-.8, .8)+.28*np.sin(TAU*1.73*t)
    steady = index in (0, 1, 4, 5) and not double
    depth = rng.uniform(9, 15) if steady else rng.uniform(26, 43)
    bloom = ramp((t-(hold*.53 if steady else .084))/.18)
    contour = np.interp(u, [0., .16, .73, 1.03], path)
    portamento = ramp(t/rng.uniform(.054, .091))
    cents = glide*(1-portamento)+portamento*contour+jitter+depth*bloom*np.sin(pulse)
    if index == 8:
        # D4 preparation, then the observed return to ~1316 Hz at 5.6 s.
        cents -= 175*(1-ramp((t-.19)/.13))
    if index == 3:
        cents -= 160*(1-ramp((t-.025)/.135))
    pitch = 2**(cents/1200)
    if shout:
        pitch *= 1 + ((.62*u-.37) if hold > 1 else .095*np.sin(u*np.pi))
    phase = np.cumsum(hz*pitch/RATE)+rng.random()
    opening = rng.uniform(.39, .47)+.036*np.sin(pulse-.34)
    closure = rng.uniform(.084, .117)+.049*ramp((u-.69)/.36)
    buzz = glottis(phase, opening, closure)
    air = note.edge*noise(rng, t, 670, 6900)
    source = buzz+air*((.15 if shout else .065)+.22*np.exp(-t/.053)+.21*ramp((u-.8)/.2))
    scale = rng.uniform(.986, 1.014)*(.88 if shout else 1.06 if opera else 1.)
    if double:
        scale *= 1.036
    # Move the resonances through the consonant, nucleus and closing
    # vowel. Tongue and lip motion continue partway through long holds.
    initial = ("n" if consonant in "nmr" else "i" if consonant in "yts"
               else "u" if consonant in "wfr" else "e")
    closing = "i" if vowel in "aeu" else "u"
    mouth = ramp((t-attack*.49)/min(.127, hold*.42))
    close = ramp((u-rng.uniform(.57, .78))/.23)*(.86 if consonant in "au" else .56)
    target = np.array(FORMANTS[vowel], dtype=float)
    if index in (4, 5):
        target[:2] = (443, 935) if index == 4 else (498, 990)
    if index == 1:
        target[:2] = (586, 1464)
    if index == 0:
        target[:2] = (778, 1316)
    if opera:
        target = .75*target+.25*np.array(FORMANTS["n"])
    trajectory = []
    for start, mid, end in zip(FORMANTS[initial], target, FORMANTS[closing]):
        moving = start+(mid-start)*mouth
        moving += (end-moving)*close
        trajectory.append(scale*moving*(1+.021*np.sin(TAU*rng.uniform(1.4, 2.8)*t)))
    voice = throat(source, trajectory)
    if index in (0, 1, 4, 5):
        # The opening E carries a strong third and a dominant fourth
        # partial. In the A–B response the second partial leads instead.
        # Keep a little noisy nasal radiation around the third on E and D.
        if index in (0, 1):
            center = 3*hz
            voice += .72*signal.lfilter(*signal.iirpeak(center, 8., fs=RATE), source)
        if index == 0:
            voice -= .52*signal.lfilter(*signal.iirpeak(2*hz, 6., fs=RATE), voice)
        voice -= .56*signal.lfilter(*signal.iirpeak(5*hz, 8., fs=RATE), voice)
        voice += .13*air

    voice *= envelope(t, attack+.022, .17, .82, hold*.94, .037)
    voice *= 1+.092*bloom*np.sin(pulse+.33)+.077*np.cos(TAU*2.3*t)
    if consonant in "ktd":
        voice *= ramp((t-attack*.57)/.025)
        burst = noise(rng, t, {"k": 1690, "t": 3480, "d": 870}[consonant], 6590)
        voice += .27*note.edge*burst*envelope(t, .005, .013, .23, .023, .011)
    elif breath:
        burst = noise(rng, t, {"s": 3510, "f": 2520, "h": 830}[consonant], 6580)
        voice += .21*note.edge*burst*envelope(t, .012, .03, .68, attack*.83, .018)
    else:
        voice += .084*air*envelope(t, .008, .022, .52, .038, .014)
    voice[-441:] *= ramp(np.linspace(1, 0, 441))
    return np.tanh(.67*voice)


def scratch(hold, rng):
    # Moving groove under a virtual stylus, excited solely by filtered noise.
    t = timeline(hold+.10)
    path = np.sin(np.pi*(t/hold-.15))
    table = noise(rng, t, 340, 3900)
    y = np.interp(path, np.linspace(-1, 1, len(table)), table)
    return band(y, 330, 5300)*envelope(t, .016, .1, .76, hold, .012)


def vocals(mix, send, part, playing):
    kind = part["voice"]
    level = 10**(part["gain_db"]/20)
    previous, end = None, -1
    for i, (pitch, onset, duration, velocity) in enumerate(part["notes"]):
        idx = -1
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
            glide = -89*note.bend
            if previous is not None and at-end < .15 and kind != "cry":
                glide = np.clip(1200*np.log2(previous/hz), -260, 240)
            previous, end = hz, at+duration/beats
            if idx == 5:
                hold *= .68  # UX 3.5–4.1 s then a breath before the cries.
            x = sing(kind, hz, hold, gesture, note, path, glide, idx)
            gain = level*velocity/100*note.gain
            if kind == "lead" and not fast:
                gain *= (1.07, .84, .82, .89, .83, .76, .84, .73)[idx%8]
            if fast and j:
                gain *= rng.uniform(.61, .93)
            pan = part["pan"]
            wrap_add(mix[:, 0], start, x*(gain*np.sqrt(1-pan)))
            wrap_add(mix[:, 1], start, x*(gain*np.sqrt(1+pan)))
            for channel in range(2):
                wrap_add(send[:, channel], start, x*gain)
            if kind == "lead" and not fast:
                # Loose double plus a quieter sung response on longer holds.
                for channel, detune in enumerate((.994, 1.008)):
                    high = channel == 1 and idx in (12, 14, 20, 21, 24, 27)
                    ratio = 1.5 if high else 1.
                    y = sing(kind, hz*detune*ratio, hold*.98, gesture, note, path, glide, idx, True)
                    wrap_add(mix[:, channel], start+int(rng.integers(383, 813))+channel*531, y*gain*(.26 if high else .31))


# Audition targets leave headroom for combat. Offsets below are trims on
# the study faders. Extra parts and articulation changes live here so that
# the published transcriptions and their paired MIDI stay reproducible.
TARGETS = {"menu": -22.55, "editor": -22.87, "tutorial": -21.51, "reeds": -22.78,
           "forest": -22.55, "twang": -22.40, "plucks": -20.18, "groove": -21.93}
TRIM = {
    "menu": {"crash": -4, "hat": 1, "snare": -.5},
    "editor": {"bass": -1, "hat": 1, "kick": -5, "snare": -1},
    "tutorial": {"kick": -4, "bass": -3, "koto": 6, "flute": 1, "hat": 7, "crash": -7},
    "reeds": {"snare": 1, "hat": 2, "bass": -1, "pad": -2, "guitar": 1},
    "forest": {"hat": 0, "kick": -4, "bass": -2, "koto": 4, "snare": 0},
    "twang": {"kick": -4, "bass": -2, "hat": 6, "guitar": 2, "erhu": 3, "koto": 2},
    "plucks": {"kick": -2, "bass": -2, "hat": 5, "koto": 4, "flute": 2, "erhu": 3},
    "groove": {"kick": 1, "bass": -4, "hat": 4, "snare": 3, "koto": 1},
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
            if study:
                add("bass", 0, 0, [(key, i*2, 1.14, 46), (key, i*2+1.47, .46, 41)])
            else:
                # sD5 16.355 gives 138, 92, 123, 82, 109, 78 Hz. Keep
                # the lower roots, easing their sub level at the pickup.
                add("bass", 0, 0, [(key, i*2, 1.17, 50 if i%2 else 47),
                                   (key, i*2+1.47, .43, 36+i)])
                chord(i*2+.018, (key+12, key+19), 1.39 if i%2 else 1.64, 47+i*3)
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
            if study:
                chord(b+.39, (53, 60), .46 if b < 8 else .16, 55)
                chord(b+2.43, (53, 58), .15, 42)
            else:
                chord(b+.39, (53, 60), .46 if b < 8 else .24, 55)
                chord(b+2.43, (53, 58) if b%16 < 8 else (58, 65), .22, 44)
                if b%16 in (4, 12):
                    add("hat", 0, 0, [(42, b+1.75, .12, 39), (42, b+3.25, .1, 32)])
                if b%16 == 12:
                    add("snare", 0, 0, [(38, b+2.75, .1, 35)])
            if b >= 8:
                chord(b+.04, (53, 60, 65), 3.8, 42, "pad")
        for start in (56, 120):
            drop("bass", start, start+16)
            for i, root in enumerate((34, 41, 34, 41)):
                b = start+4*i
                if study:
                    add("bass", 0, 0, [(root, b, 1.25, 85), (root, b+1.5, .78, 76),
                                       (36, b+2.5, .78, 83), (36, b+3.5, .38, 77)])
                else:
                    add("bass", 0, 0, [(root, b, 1.03, 85), (root, b+1.5, .67, 76),
                                       (36, b+2.21, 1.02, 75), (36, b+3.5, .38, 69)])
                    # The upper octave near 116 Hz leads the low Bb.
                    if root == 34:
                        add("bass", 0, 0, [(46, b+.008, .36, 65)])
                    add("bass", 0, 0, [(root, b+1, .32, 45+i*5), (36, b+3.25, .17, 38)])
                    add("flute", -20, -.14, [(p, b+t, d, 42+i*3) for p, t, d in
                                             [(72, .19, 1.85), (70 if i%2 else 68, 2.18, .89)]])
        if not study:
            parts["snare"]["notes"] = [
                (p, b, d, v*(.54 if b%64 in (61, 63) else .81 if b%64 in (59, 1, 3) else 1))
                for p, b, d, v in parts["snare"]["notes"]]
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
            if study:
                for t, v in ((.76, 82), (1.56, 47), (2.76, 73), (3.42, 51)):
                    chord(b+t, keys, .24 if v > 60 else .12, v)
            else:
                for j, (t, v) in enumerate(((.76, 86), (1.56, 47), (2.76, 77), (3.42, 51))):
                    # Alternate inversions and clip the answering upstrokes.
                    voicing = keys[1:]+(keys[0]+12,) if (b//4+j)%3 == 1 else keys
                    chord(b+t, voicing, .27 if v > 60 else .16, v)
                if section_a and b%16 == 12:
                    add("snare", 0, 0, [(38, b+2.75, .15, 34), (38, b+3.5, .13, 29)])
            if section_a:
                add("hat", 0, 0, [(42, b+t, .1, 54) for t in (.75, 1.75, 2.75, 3.75)])
                if not study:
                    add("hat", 0, 0, [(42, b+t, .1, 40) for t in (.25, 1.25, 2.25, 3.25) if b%8 == 0])
            if 64 <= b < 112 or 192 <= b < 256:
                if study:
                    chord(b, (71, 78, 83), 3.9, 85, "pad")
                    add("flute", -22, .32, [(83, b+.17, 2.85, 74), (78, b+3, .82, 65)])
                else:
                    # LNP 3.2–4.2 s has distinct 982, 738 and 657 Hz
                    # plateaux. Bend the answer between the stepped calls.
                    call = (83, 81, 78, 76)[(b//4)%4]
                    chord(b+.16, (71, call), 1.38, 54, "pad")
                    add("flute", -22, .32, [(call, b+.17, 1.14, 61), (78, b+3, .72, 65)])
                    if b%16 == 4:
                        add("slide", -24, -.22, [(83, b+2.37, 1.49, 74)])
    elif name == "editor":
        # Replace guide patches with the two sung lines. Guitar continues
        # through the build and is sparser beneath the voices.
        parts["flute"].update(voice="lead", pan=.015, gain_db=-13.5)
        if not study:
            # The bass is still moving between the kicks. UX 20.046 has
            # 82 Hz, a B1 pickup, then 55/110 resolving to 62/124 Hz.
            parts["bass"]["notes"] = [(p, b, min(.82, d*1.62), v)
                                      for p, b, d, v in parts["bass"]["notes"]]
            for first in (32, 104, 200, 232):
                drop("bass", first, first+32)
                for j in range(4):
                    b = first+j*8
                    root = 40 if j%2 == 0 else 35
                    add("bass", 0, 0, [(p, b+t, d, v) for p, t, d, v in [
                        (40, 0, 1.18, 78), (35, 1.3, .83, 60), (40, 2.17, .61, 61),
                        (35, 2.79, 1.11, 76), (33, 4, 1.24, 86), (35, 5.21, .93, 62),
                        (35, 6.24, .91, 79), (root, 7.44, .42, 56)]])
                    add("hat", 0, 0, [(42, b+3.25, .12, 37), (46, b+6.75, .15, 30+j*3)])
                    add("snare", 0, 0, [(38, b+5.72, .18, 28+j*3)])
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
        # Release the high pedal between calls. The string pair answers
        # on the offbeat instead of doubling every sustained note.
        parts["koto"]["notes"] = [(p, b, min(d, .79), v*.74)
                                  if 64 <= b < 112 or 192 <= b < 256 else (p, b, d, v)
                                  for p, b, d, v in parts["koto"]["notes"]]
        for b in (64, 80, 96, 192, 208, 224, 240):
            for i, p in enumerate((78, 76, 74, 71)):
                chord(b+i*4+1.43, (p-12, p), .97, 58, "pad")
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
            return (1 if kind in ("kick", "snare") else -4), 1.68
        if 56 <= onset < 72 or 120 <= onset < 136:
            return (-3 if kind == "snare" else 0 if kind in ("hat", "guitar", "bass") else -2), 1.74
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
    send = np.zeros_like(mix)
    playing = Performance(score)
    name = score["id"]
    for part in arrange(score):
        kind = part["voice"]
        if kind in ("lead", "nasal", "cry"):
            vocals(mix, send, part, playing)
            continue
        pan = part["pan"]
        gain = 10**(part["gain_db"]/20)
        wet = {"kick": .16, "bass": .25, "snare": .94, "hat": .55,
               "guitar": 1.16, "pad": 1.35}.get(kind, 1.)
        for i, (pitch, onset, duration, velocity) in enumerate(part["notes"]):
            note = playing.note(kind, i, onset, duration)
            if kind == "scratch":
                y = scratch(note.hold, note.rng)
            elif kind in ONE_SHOTS and kind != "bell":
                y = drum(kind, pitch, note, name, velocity, onset)
            else:
                hz = 440 * 2**((pitch-69+note.cents/100)/12)
                y = pitched(kind, hz, note, name)
            # Only the last fraction of the exponential release remains.
            y[-441:] *= ramp(np.linspace(1, 0, 441))
            start = note.start
            level, stereo = articulation(name, kind, onset)
            x = unit(y).astype(np.float32)*(gain*velocity/100*note.gain*10**(level/20))
            position = np.clip(pan*stereo+note.rng.normal(0, .045 if pan else .01), -.78, .78)
            for channel, power in enumerate((1-position, 1+position)):
                dry = x*np.sqrt(power)
                wrap_add(mix[:, channel], start, dry)
                wrap_add(send[:, channel], start, dry*(wet*stereo))
    # Modulated early side reflections bridge the strum and the room.
    for channel, cycles in enumerate([47, 53]):
        for start in range(0, frames, RATE):
            ix = np.arange(start, min(start+RATE, frames))
            delayed = ix - 911 + 46*np.sin(TAU*cycles*ix/frames)
            whole = np.floor(delayed).astype(int)
            mix[ix, channel] += .153*((whole+1-delayed)*send[whole % frames, 1-channel]
                                      + (delayed-whole)*send[(whole+1) % frames, 1-channel])
    room(mix, send, rng)
    del send
    brush_bed(mix, rng, name, beat)
    # Static saturation, with the same transfer function across the seam.
    np.tanh((1.85 if name in ("editor", "menu", "twang") else 1.26)*mix, out=mix)
    # Roll off cymbal and wire fizz. Prime the filter from the previous bar.
    cutoff = 7600 if name in ("editor", "forest", "menu", "groove") else 8600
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
        "open": (.54, -1.4, -.4, .18, [.5, -.5, -.5, -2.5, 1, 0, 4.5, 5.5, -13]),
        "bass": (-.47, 2.8, .32, .20, [6, 0, 1, -3, -1, 1, 0, -1, 5]),
        "reply": (-1.31, -3.9, .24, .42, [-1, 0, 1, -1, -2.5, 0, 0, .5, 5]),
    },
    "editor": {
        "open": (-2.28, 0, .22, -.09, [3, -2.5, 0, 3, 2, -2, 2, 2, 1]),
        "hook": (-4.18, -.2, -.27, .16, [2, 3, 4, -1.5, -2, .5, 0, 4.5, 7]),
        "verse": (-3.77, -3.5, -.32, -.04, [10, -2, 2, 1, 2.5, -3, 0, 3, 7]),
        "rhythm": (-2.83, -3.1, -.42, -.21, [7, -2, .5, 2, 1, -7, 1, 6, 6]),
    },
    "tutorial": {
        "pipe": (-.65, 0, .28, .25, [11, -5, 7, 1, 0, 7, 2.5, 3, 0]),
        "pluck": (-.32, 0, .78, .14, [10, -1, -2, -3, 4, -4, 3, 8, 5]),
        "reply": (-.3, -.9, -.4, .34, [12, -3, 0, -2, 5, -2, .5, 6, 6]),
    },
    "reeds": {
        "open": (-1.9, -4, .23, .16, [-3, -3, -7, 7, 1, -1, 1, 0, -10]),
        "bass": (.35, 1, .36, -.31, [.5, 0, 0, -1, 2, -2.5, -3, -2, 3]),
        "bow": (-2.2, -3, -.2, -.12, [4, -1, 2.5, 1, 7, -3, -5.5, 2.5, 4]),
    },
    "forest": {
        "open": (-1.55, .18, .52, .25, [-3, 2, -1, 4, 5, 3, 0, -1, 7]),
        "bass": (-2.21, .3, -.47, -.10, [-3, .5, 4.5, -.5, -8, 4, 2, -.75, 7]),
    },
    "twang": {
        "open": (-.2, -3, .61, 0, [10, -3, 2, -.5, .5, -.5, 4.5, 6, 4]),
        "wah": (-.4, -2.8, -.25, .15, [4, -.5, 2, -.5, 0, -1.5, 2.5, 1, 4]),
        "reply": (-1.3, -.5, -.18, .1, [3, .5, 0, -2, 4, -7, 3, .5, 2]),
    },
    "plucks": {
        "open": (-2.02, 6.3, .91, .17, [0, 5, 9, -4, -7, 0, .5, 1, -4]),
        "pickup": (2.38, 1.8, .60, .26, [-11, 5, 2, -10, 2, 4, 4.5, -1, -3]),
        "pluck": (3.3, .15, .38, 0, [5, -4, -2, -1, 3, 0, 4, 4, 2]),
    },
    "groove": {
        "kick": (2.32, 2.55, .32, .41, [-1.5, 1.6, -2, .5, -.5, 1, -1, 1, 5]),
        "riff": (1.82, 4.15, .44, .18, [-2, 1, -2, 1, 1, 1, -5, -.5, 3]),
        "reply": (-3.46, 9.5, .02, -.06, [9, 1, 1, -7.5, -9, 0, 3.5, -6, 0]),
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
    # Follow transients without reshaping individual waveform cycles.
    crest = uniform_filter1d(power, 133)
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


def room_return(out, name, rng):
    # A low, diffuse room mode under the changing bass. Keep some air
    # above the drum low-pass, favouring late shimmer over the attack.
    # Both envelopes follow the performance, including the wrapped join.
    from scipy.ndimage import uniform_filter1d
    n = len(out)
    power = np.mean(out*out, axis=1)
    level = np.sqrt(uniform_filter1d(power, RATE//2, mode="wrap"))
    low = {"menu": .047, "reeds": .098, "forest": .075, "groove": .061,
           "plucks": .047, "editor": .056, "tutorial": .093}.get(name, .052)
    # Studio rumble below the pluck, steered to centre. Warm reflections
    # outlast the bass strings even when the fretting hand mutes them.
    dry = out.mean(axis=1)
    rumble = rng.standard_normal(n, dtype=np.float32)
    room_tone = band(np.r_[rumble[-4096:], rumble], 44, 172)[4096:].astype(np.float32)
    room_tone *= low*level/np.std(room_tone)
    out += room_tone[:, None]
    del rumble, room_tone, power
    t = timeline(.76)
    pressure = band(np.r_[dry[-4096:], dry], 70, 235)[4096:].astype(np.float32)
    ir = rng.normal(size=len(t))*ramp((t-.028)/.025)*np.exp(-9*t)
    ir *= .19/np.linalg.norm(ir)
    return_signal = signal.oaconvolve(pressure, ir.astype(np.float32))
    for ch in range(2):
        wrap_add(out[:, ch], 0, return_signal)
    del pressure, return_signal
    # Scatter a little of the warm body to either side of the partials.
    # Multiplication by slow, filtered noise broadens just the reflection
    # around a note, with the original articulation and decay intact.
    spread = {"menu": .32, "editor": .39, "groove": .24, "plucks": .34}.get(name, .29)
    for channel in range(2):
        early = np.roll(dry, round(RATE*(.027 if channel else .041)))
        body = band(np.r_[early[-1024:], early], 235, 2120)[1024:].astype(np.float32)
        wobble = rng.standard_normal(n, dtype=np.float32)
        motion = band(np.r_[wobble[-4096:], wobble], 18, 138)[4096:].astype(np.float32)
        out[:, channel] += spread*body*np.tanh(motion/np.std(motion))
        del early, body, wobble, motion
    del dry
    # The high plate is fed by the kit. Use a broad, level-dependent
    # return with less gain on bright hits, rolling off above 9 kHz.
    air = {"editor": .035, "forest": .030, "menu": .008, "groove": .032}.get(name, .018)
    taps = signal.firwin2(257, [0, 3100, 5100, 8500, 10700, 14500, RATE/2],
                         [0, 0, .11, .81, 1.4, .35, 0], fs=RATE).astype(np.float32)
    for channel in range(2):
        x = np.pad(out[:, channel], (128, 128), mode="wrap")
        high = signal.oaconvolve(x, taps, mode="valid")
        energy = np.sqrt(uniform_filter1d(high*high, 1765, mode="wrap"))
        haze = rng.standard_normal(n, dtype=np.float32)
        shimmer = band(np.r_[haze[-512:], haze], 5100, 10100)[512:].astype(np.float32)
        shimmer *= air*level/np.std(shimmer)
        gain = np.clip((.078*level/(energy+1e-7))**.32, .39, 1.65)
        if name == "menu":
            gain[:8*RATE] *= .68+.32*ramp((np.arange(8*RATE)/RATE-7.7)/.3)
            gain[:4410] *= 1+.47*ramp(np.linspace(1, 0, 4410))
        out[:, channel] += shimmer + gain*high
        del x, high, energy, haze, shimmer, gain


def master(mix, score):
    name = score["id"]
    if name not in SECTIONS:
        return mix
    # A second, softer plate return carries cymbal wash and bow
    # noise between strikes. Filter the send to keep the kick centred.
    rng = np.random.default_rng([score["seed"], 385])
    t = timeline(1.16)
    dry = mix.mean(axis=1)
    bright = band(np.r_[dry[-512:], dry], 690, 5680)[512:].astype(np.float32)
    for channel in range(2):
        ir = rng.normal(size=len(t))*np.exp(-6.1*t)*(t > .026)
        ir *= .36/np.linalg.norm(ir)
        wrap_add(mix[:, channel], 0, signal.oaconvolve(bright, ir.astype(np.float32)))
    del dry, bright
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
    del x, y, padded, mix
    # Long exposed pipe and pluck notes can stack for a whole bar.
    # Ride those swells slowly without flattening the individual strokes.
    if name in ("tutorial", "plucks", "editor"):
        bars = np.rint(np.linspace(0, len(out), score["bars"]+1)).astype(int)
        levels = np.array([10*np.log10(np.mean(out[a:b]**2)+1e-10)
                           for a, b in zip(bars, bars[1:])])
        correction = np.clip(.45*(np.median(levels)-levels), -1.25, 1.25)
        if name == "plucks":
            correction[8:] = 0
        if name == "editor":
            # Let the repeated choruses build. Ease the opening of the
            # rapid verse before the second half answers it.
            correction[:] = 0
            correction[8:16] = -.94
            correction[34:42] = -1.04
            correction[42:50] = .46
            correction[50:] = .34
        for i, (a, b) in enumerate(zip(bars, bars[1:])):
            ride = np.interp(np.arange(b-a), [0, edge*3, b-a-edge*3, b-a],
                             [(correction[i-1]+correction[i])*.5, correction[i],
                              correction[i], (correction[i]+correction[(i+1)%len(levels)])*.5])
            out[a:b] *= 10**(ride[:, None]/20)
    room_return(out, name, rng)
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
                    "-flags:a", "+bitexact", "-c:a", "libvorbis", "-q:a", "2",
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
