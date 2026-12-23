#!/usr/bin/env python3
"""Render a Plastic Dojo research score with oscillators and seeded noise.

Usage: python game/tools/gen_music.py menu reeds --out /tmp/music [--ogg]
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


def pluck(kind, hz, hold, rng):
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
        body += .12*np.sin(TAU*(480*t-.94*np.exp(-t/.04)))*np.exp(-t/.059)
    return body * envelope(t, .002, .32, .66 if guitar else .28, hold, .047)


def reed(kind, hz, hold, rng):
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
        return voice*envelope(t, .042, .13, .82, hold, .066)
    bow = noise(rng, t, 1100, 5800)
    phase += .009*bow
    voice = np.zeros_like(t)
    for h in range(1, min(16, int(14800/hz))+1):
        # Narrow, nasal body resonance. Strong second partial on E5 and B4.
        resonance = 1.9*np.exp(-((h*hz-1250)/490)**2)
        voice += (1+resonance)/h**.95*np.sin(h*phase)
    voice = .49*voice + 1.12*band(voice, 940, 4400)
    voice += (.062+.12*np.exp(-t/.023))*bow
    vibrato = 1+.10*np.sin(TAU*vib*t-.8)
    return voice*vibrato*envelope(t, .028, .17, .84, hold, .062)


def pitched(kind, hz, hold, rng):
    if kind in ("flute", "erhu"):
        return reed(kind, hz, hold, rng)
    if kind in ("koto", "guitar"):
        return pluck(kind, hz, hold, rng)
    if kind == "bass":
        t = timeline(hold+.18)
        p = TAU*hz*(t-.00058*np.exp(-t/.009))
        attack = np.exp(-t/.068)
        y = np.sin(p) + (.30+.22*attack)*np.sin(2*p)
        y += .13*attack*(np.sin(3*p)+.81*np.sin(4*p))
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


def drum(kind, pitch, rng):
    if kind in ("hat", "crash"):
        decay = .31 if kind == "crash" else .092 if pitch == 46 else .024
        t = timeline(decay*7)
        metal = sum(np.sin(TAU*k*t) for k in [5831, 6294, 7729, 8731, 12124])
        return np.tanh(.09*metal+noise(rng, t, 4600, 9650))*np.exp(-t/decay)
    if kind == "snare":
        t = timeline(.44)
        head = np.sin(TAU*(181*t-.51*np.exp(-t/.011)))*np.exp(-t/.061)
        snap = .78*noise(rng, t, 780, 6150)*np.exp(-t/.062)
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
    t = timeline(decay*7)
    p = TAU*(hz*t-bend*sweep*np.exp(-t/sweep))
    modes = .08 if kind == "kick" else .48
    y = (np.sin(p) + modes*(np.sin(1.59*p)+.48*np.sin(2.18*p))
         * np.exp(-t/(decay*.72)))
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


def render(score):
    beat = 60/score["bpm"]
    frames = round(score["bars"]*score["beats_per_bar"]*beat*RATE)
    rng = np.random.default_rng(score["seed"])
    mix = np.zeros((frames, 2), np.float32)
    send = np.zeros(frames, np.float32)
    cache = {}
    for part in score["parts"]:
        kind = part["voice"]
        pan = part["pan"]
        gain = 10**(part["gain_db"]/20)
        wet = {"kick": .09, "bass": .08, "snare": .74, "hat": .31,
               "guitar": 1.16, "pad": 1.35}.get(kind, 1.)
        for pitch, onset, duration, velocity in part["notes"]:
            slot = (kind, pitch, duration, int(rng.integers(0, 3)))
            if slot not in cache:
                if kind in ONE_SHOTS and kind != "bell":
                    y = drum(kind, pitch, rng)
                else:
                    hz = 440 * 2**((pitch-69)/12)
                    y = pitched(kind, hz, duration*beat, rng)
                y[:32] *= np.linspace(0, 1, 32)
                y[-96:] *= np.linspace(1, 0, 96)
                cache[slot] = unit(y).astype(np.float32)
            delay = 0 if kind in {"bass", "kick"} else rng.normal(0, .0031)
            start = round((onset*beat + delay)*RATE)
            x = cache[slot]*(gain*velocity/100)
            wrap_add(send, start, x*wet)
            wrap_add(mix[:, 0], start, x*np.sqrt(1-pan))
            wrap_add(mix[:, 1], start, x*np.sqrt(1+pan))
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
    np.tanh(1.24*mix, out=mix)
    # Roll off cymbal and wire fizz. Prime the filter from the previous bar.
    cabinet = signal.butter(2, 7400, fs=RATE, output="sos")
    for channel in range(2):
        primed = np.r_[mix[-512:, channel], mix[:, channel]]
        mix[:, channel] = signal.sosfilt(cabinet, primed)[512:]
    measured = pyln.Meter(RATE).integrated_loudness(mix)
    scale = min(10**((score["draft_lufs"]-measured)/20), .92/np.abs(mix).max())
    return np.rint(mix*(scale*32767)).astype("<i2")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tracks", nargs="+", choices=sorted(p.stem for p in SCORES.glob("*.json")))
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--ogg", action="store_true", help="also encode a Vorbis audition copy")
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    for name in args.tracks:
        score = json.loads((SCORES / (name+".json")).read_text())
        pcm = render(score)
        path = args.out / (name+".wav")
        sf.write(path, pcm, RATE, subtype="PCM_16")
        print(path, len(pcm), "frames", flush=True)
        if args.ogg:
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(path),
                            "-map_metadata", "-1", "-fflags", "+bitexact",
                            "-flags:a", "+bitexact", "-c:a", "libvorbis", "-q:a", "5",
                            str(path.with_suffix(".ogg"))], check=True)


if __name__ == "__main__":
    main()
