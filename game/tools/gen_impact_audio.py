#!/usr/bin/env python3
"""Regenerate the combat bank from oscillators and deterministic filtered noise.

Run with Python, NumPy and SciPy. No input files. See research/review/vfx_audio.md
for the mixed-recording measurements behind the mode and envelope choices.
"""
from pathlib import Path

import numpy as np
from scipy.io.wavfile import write
from scipy.signal import butter, sosfilt

RATE = 48000
OUT = Path(__file__).resolve().parents[1] / "assets/audio"


class Cue:
    def __init__(self, name, ms):
        self.name = name
        self.t = np.arange(ms * 48) / 1000 / 48
        self.pcm = np.zeros_like(self.t)
        self.rng = np.random.default_rng(list(name.encode()))

    def envelope(self, delay, attack, decay):
        t = np.maximum(self.t * 1000 - delay, 0)
        return np.minimum(1, t / attack) * np.exp(-np.maximum(t - attack, 0) / decay)

    def ring(self, hz, level, decay, delay=0, attack=1, bend=0, glide=15):
        # Integral of an exponential frequency glide. Time arguments in ms.
        t = np.maximum(self.t - delay / 1000, 0)
        phase = hz * t - bend * glide / 1000 * np.expm1(-t * 1000 / glide)
        self.pcm += level * self.envelope(delay, attack, decay) * np.sin(2 * np.pi * phase)

    def band(self, lo, hi, level, decay, delay=0, attack=1):
        sos = butter(3, [lo, hi], fs=RATE, btype="bandpass", output="sos")
        air = sosfilt(sos, self.rng.standard_normal(len(self.t)))
        self.pcm += level * self.envelope(delay, attack, decay) * air / air.std()

    def tap(self, gain, scale=1, delay=0):
        # T 62.466. Unequal spacing and progressively shorter upper modes.
        for hz, amplitude, decay in [(557, .64, 24), (1128, .49, 17),
                                     (2877, .26, 10), (4368, .12, 6)]:
            self.ring(hz * scale, gain * amplitude, decay, delay, .6, 26, 3)
        self.band(2000, 8900, .27 * gain, 7, delay, .4)

    def thump(self, hz, gain, peak, decay):
        self.ring(hz, gain, decay, 0, peak, 123, 23)
        self.ring(hz * 1.49, gain * .3, decay * .62, 0, peak * .8, 185, 18)
        self.band(hz, hz * 4.6, gain * .29, decay, 0, peak)

    def save(self, peak):
        # Leave room for overlapping combat voices. Fade only the end.
        self.pcm *= np.minimum(1, (len(self.t) / RATE - self.t) / min(.08, self.t[-1] / 5))
        self.pcm *= peak / np.max(np.abs(self.pcm))
        write(OUT / (self.name + ".wav"), RATE, np.rint(self.pcm * 32767).astype("<i2"))


def contacts():
    s = Cue("plastic_clack", 157)
    s.tap(.9)
    s.tap(.23, 1.12, 16)
    s.ring(223, .55, 32, 3, 6, 106)
    s.band(830, 3870, .10, 47, 4)
    s.save(.37)

    s = Cue("grab", 234)
    s.tap(.88, .91)
    s.band(1350, 4880, .19, 56)
    s.ring(507, .58, 51, 9, 23, -286, 29)
    s.ring(234, .54, 38, 3, 17, 121)
    s.save(.42)

    s = Cue("block", 220)
    s.tap(.52, .87)
    s.tap(.31, 1.16, 15)
    s.ring(211, .52, 50, 0, 6, -53)
    s.ring(1128, .32, 57, 1, 9, 27)
    s.band(1100, 4830, .142, 74, 0, 46)
    s.save(.47)

    s = Cue("whoosh", 242)
    s.band(220, 1550, .41, 39, 0, 23)
    s.band(1040, 4580, .14, 54, 0, 26)
    s.ring(170, .33, 52, 1, 26, 676, 32)
    s.save(.34)

    s = Cue("punch", 252)
    s.tap(.48, .9, 2)
    s.band(650, 5160, .39, 69, 0, 7)
    s.band(230, 1180, .51, 60, 0, 13)
    s.thump(111, .72, 19, 39)
    s.save(.59)

    s = Cue("kick", 417)
    s.tap(.15, .65)
    s.band(220, 2190, .51, 54, 0, 7)
    s.band(1520, 5120, .154, 39, 40, 27)
    s.ring(319, .4, 53, 0, 6, 112)
    s.thump(94, .87, 67, 77)
    s.save(.67)


def powers():
    s = Cue("chi_charge", 1350)
    s.band(1220, 6280, .15, 116, 0, 31)
    for k in (1, 2, 3, 5, 9):
        s.ring(151 * k, .28 / k**.63, 1530, 0, 17, -31 * k, 58)
    s.band(37, 201, .28, 928, 0, 16)
    s.pcm *= .86 + .1 * np.sin(107 * s.t) + .04 * np.sin(188 * s.t)
    for t in s.rng.uniform(74, 1090, 37):
        s.band(1100, 6600, .13, 6, t)
    s.thump(53, .43, 69, 161)
    s.ring(52, .78, 166, 539, 117, 30, 59)
    s.save(.42)

    s = Cue("lightning_zap", 791)
    for delay, gain in [(0, 1), (47, .69), (145, .33), (270, .36)]:
        s.band(1800, 7590, .49 * gain, 20, delay, 31 if not delay else 5)
        s.band(360, 2040, .31 * gain, 53, delay, 9)
        s.ring(193, .43 * gain, 39, delay, 2, 4150, 13)
    s.thump(59, .84, 81, 83)
    s.ring(59, .88, 113, 265, 71, 51)
    for t in s.rng.uniform(94, 583, 32):
        s.band(1800, 8400, .13, 8, t)
    s.save(.66)

    s = Cue("slam_boom", 1140)
    s.band(1200, 7050, .48, 50, 0, 32)
    s.band(290, 2300, .36, 123, 0, 11)
    s.thump(53, 1.36, 99, 211)
    s.band(46, 340, .42, 197, 25, 73)
    s.save(.73)

    # The tracking cue begins at launch. Target contact is 22 frames later.
    s = Cue("firefly_dash", 850)
    s.band(180, 1210, .25, 167, 0, 27)
    s.band(1260, 5060, .085, 180, 0, 39)
    s.band(320, 4370, .26, 61, 42, 287)
    s.ring(864, .33, 57, 0, 328, -751, 216)
    s.band(2000, 11500, .51, 32, 366, 16)
    s.ring(88, 1.04, 75, 364, 83, 135, 30)
    s.band(880, 7410, .31, 31, 610, 15)
    s.save(.62)


def signals():
    s = Cue("gong_start", 2850)
    s.band(800, 5900, .25, 94, 0, 47)
    s.thump(94, .72, 39, 122)
    for hz, decay in [(185, 780), (299, 704), (463, 586), (752, 477),
                      (1061, 394), (1166, 320), (1688, 267), (1986, 218)]:
        gain = .43 * (185 / hz)**.55
        s.ring(hz, gain, decay, 0, 12, hz * .043, 87)
        s.ring(hz * 1.007, gain * .74, decay, 0, 65, -hz * .026, 92)
    s.save(.54)

    s = Cue("gong_ko", 1330)
    s.tap(.41, .98)
    s.thump(60, .99, 56, 137)
    s.band(410, 5030, .36, 64, 0, 6)
    s.band(1630, 4700, .32, 28, 51, 16)
    for ratio in (1, 1.52, 2.24, 3.18, 4.86):
        s.ring(111 * ratio, .54 / ratio, 289, 0, 21, 352 * ratio, 178)
        s.ring(243 * ratio, .35 / ratio, 191, 321, 6, 65 * ratio, 38)
    s.band(1760, 9710, .29, 72, 322, 7)
    s.save(.67)

    s = Cue("menu_click", 111)
    s.tap(.67, 1.02)
    s.ring(820, .39, 19, 0, 2, 284, 7)
    s.band(1120, 4910, .16, 63, 2, 5)
    s.save(.33)


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    contacts()
    powers()
    signals()
