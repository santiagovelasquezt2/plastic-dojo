#!/usr/bin/env python3
"""Generate the punch and knockout families. No recordings or spectral frames.

See research/audio/v3_sfx_spec/ko_punch.md. OUTPUT is a staging directory
or an existing SFX bank. Run after gen_sfx.py with the 'installed' selection
to reproduce the shipped rows, or select individual IDs or entire families
(punch, ko, floor) to audition related sounds in a separate directory.
"""
import argparse
import json
from pathlib import Path
from zlib import crc32

import numpy as np
from scipy import signal
from scipy.io import wavfile

from gen_sfx import OUT, RATE, db, loudness, samples

# Duration in ms, 400 ms K-weighted level, pitch spread in cents.
PUNCH = {"punch_light": (184, -31.8, 48), "combo_follow": (372, -27, 65),
         "punch_rise": (536, -23.5, 44)}
KO = {"ko_hit": (1520, -22, 20), "ko_rays": (590, -34, 33)}
# All remain audition-only. The source cannot resolve these above the mix.
FLOOR = {"floor_head": (247, -34, 57), "floor_back": (301, -36, 53),
         "flop_feet": (258, -33, 78), "limb_clack": (186, -35, 90)}
INSTALLED = ("ko_hit",)
FAMILIES = {"punch": PUNCH, "ko": KO, "floor": FLOOR}
SELECTIONS = {**FAMILIES, "installed": INSTALLED}
RECIPES = PUNCH | KO | FLOOR
LEAD = 54  # pre-impact compression before the catalog's KO crack


def band(x, low, high):
    sos = signal.butter(3, [low, high], btype="bandpass", fs=RATE, output="sos")
    y = signal.sosfilt(sos, x)
    return y / np.std(y)


class Impact:
    def __init__(self, name, index, duration, spread):
        self.name = name
        self.rng = np.random.default_rng([0xD0A03, crc32(name.encode()), index])
        self.t = np.arange(samples(duration)) * 1000 / RATE
        self.x = np.zeros_like(self.t)
        self.cents = self.rng.uniform(-spread, spread)
        self.size = 2 ** (self.cents / 1200)
        self.stiffness = self.rng.uniform(.92, 1.08)
        self.loss = self.rng.uniform(.90, 1.10)

    def contour(self, ms, levels):
        return db(np.interp(self.t, ms, levels, left=-120, right=-120))

    def noise(self, low, high, ms, levels):
        # Force fluctuates under load. Use a new surface for each layer.
        grain = self.rng.normal(0, 1.7, 2 + int(self.t[-1]/6))
        variation = np.interp(self.t, np.arange(grain.size)*6, grain)
        dust = band(self.rng.standard_normal(self.t.size), low, high)
        self.x += dust * self.contour(ms, levels) * db(variation)

    def shell(self, hits, modes):
        """Impulse response of a hollow shell excited at several contact times.

        Each tuple describes an inharmonic mode (Hz, peak dB, amplitude tau ms).
        Softer subsequent contacts drive the same modes with less treble.
        """
        for hz, level, decay in modes:
            f = hz * self.size * self.rng.uniform(.981, 1.019)
            tau = decay * self.loss * self.rng.uniform(.9, 1.1)
            gain = db(level + self.rng.uniform(-1.5, 1.5))
            for at, force in hits:
                a = samples(at)
                b = min(len(self.x), a + samples(9*tau))
                u = self.t[:b-a]
                # A small initial change in tension relaxes as the shell flexes.
                phase = f * (u - .24 * np.expm1(-u/6))
                pressure = gain * force**(1 + min(.6, f/6100))
                self.x[a:b] += pressure * np.sin(phase * (2*np.pi/1000)) * np.exp(-u/tau)

    def pressure(self, ms, frequencies, levels):
        # Integrate instantaneous frequency for a continuous phase, even across
        # the second low swelling sound when the yellow rays turn violet.
        hz = self.size * np.interp(self.t, ms, frequencies)
        phase = np.cumsum(hz) * (2*np.pi/RATE)
        self.x += np.sin(phase) * self.contour(ms, levels)

    def snap(self):
        # A short compressive wave with a negative release lobe. Preserve the
        # direct peak under 4 ms even when later resonances carry more energy.
        dt = self.t[:samples(4)] - self.rng.uniform(1.25, 2.65)
        u = dt * self.stiffness / .107
        wave = (1 - u*u) * np.exp(-.5*u*u)
        wave += .033 * self.rng.standard_normal(u.size) * np.exp(-.5*(dt/.54)**2)
        crest = np.max(abs(self.x)) * (1.58 if self.name == "punch_light" else 1.07)
        direct = self.x[:len(dt)]
        direct += wave * crest / np.max(abs(wave))
        direct *= max(1, crest / np.max(abs(direct)))

    def slap(self):
        # A hard fingertip rebounds twice before the hollow shell stops
        # flexing. Keep the small cavity resonances below the slap.
        hits = [(0, 1), (self.rng.uniform(3.6, 5.6), .54), (self.rng.uniform(11, 15), .37)]
        self.shell(hits, [(377, -35, 13), (757, -32, 16), (846, -27, 21),
                          (989, -21, 23), (1100, -24, 22), (1266, -27, 14),
                          (1858, -32, 10), (2578, -31, 9), (3210, -22, 13),
                          (3380, -25, 10), (4460, -33, 6)])
        # The measured peaks near 1 and 3.2 kHz carry the impact. A short
        # friction burst loads those same two bands as the fist slips off.
        times = [0, 1, 5, 14, 30, 47, 68, 88, 115]
        self.noise(310, 788, times, [-90, -38, -32, -34, -39, -45, -52, -65, -100])
        self.noise(872, 1210, times, [-90, -21, -18, -20, -22, -26, -31, -47, -90])
        self.noise(1240, 2930, times, [-90, -26, -25, -27, -30, -34, -41, -55, -100])
        self.noise(2130, 5050, times, [-90, -25, -23, -26, -29, -33, -40, -52, -98])
        self.noise(3030, 3680, times, [-90, -19, -16, -19, -23, -30, -38, -53, -100])
        self.noise(5300, 9820, times, [-90, -33, -30, -32, -36, -42, -51, -67, -110])
        self.noise(10300, 15900, times, [-90, -40, -39, -42, -47, -55, -68, -88, -110])

    def punch(self):
        lift = self.name == "punch_rise"
        chain = self.name == "combo_follow"
        hits = [(0, 1), (self.rng.uniform(3.6, 6.4), .54),
                (self.rng.uniform(9, 15), .36), (self.rng.uniform(19, 25), .24)]
        self.shell(hits, [(229, -31, 19), (377, -27, 25), (502, -31, 21), (757, -27, 25),
                          (846, -23, 36), (1012, -25, 27), (1100, -26, 30),
                          (1280, -30, 18), (1858, -28, 13), (2578, -28, 9),
                          (3170, -27, 7), (4460, -31, 5)])
        # Cavity, papery slap and air separate after the first 12 ms.
        times = [0, 1, 6, 14, 32, 54, 88, 125, 170, 255]
        self.noise(146, 532, times, [-90, -32, -25, -28, -30, -35, -41, -50, -64, -105])
        self.noise(590, 1420, times, [-90, -26, -22, -24, -26, -28, -31, -39, -52, -100])
        self.noise(1350, 2890, times, [-90, -23, -22, -24, -25, -27, -30, -38, -53, -100])
        self.noise(2840, 4850, times, [-90, -22, -20, -24, -26, -29, -33, -43, -60, -105])
        self.noise(5270, 9700, times, [-90, -33, -31, -35, -37, -41, -46, -57, -79, -110])
        self.noise(10400, 15900, times, [-90, -41, -39, -43, -45, -50, -65, -74, -95, -110])
        if chain or lift:
            # A glancing second strike has less mass than the rising finisher.
            self.shell([(0, .85), (self.rng.uniform(32, 54), .42)],
                       [(287, -23, 30), (510, -22, 36), (592, -23, 33),
                        (1025, -26, 24), (1781, -24, 19), (2396, -24, 14)])
            self.noise(315, 1250, [0, 3, 16, 45, 75, 130, 240],
                       [-90, -23, -21, -28, -24, -35, -100])
        if lift:
            self.pressure([4, 18, 47, 82, 135, 224], [167, 140, 102, 88, 76, 65],
                          [-90, -28, -21, -23, -33, -90])
            self.shell([(self.rng.uniform(84, 99), .66)],
                       [(250, -23, 39), (469, -18, 43), (647, -24, 33), (763, -25, 26)])
            self.noise(1030, 4510, [0, 55, 98, 157, 204, 339],
                       [-80, -28, -20, -24, -32, -95])

    def knockout(self):
        # One continuous rush from the wind-up to the pressure crest. At the
        # catalog edge (54 ms into the file) the bright fracture broadens.
        times = [0, 3, 20, 43, 57, 90, 146, 192, 255, 353, 485, 620, 760, 916, 1080, 1430]
        self.noise(165, 410, times, [-95, -33, -30, -30, -31, -32, -31, -33, -35, -32, -28, -30, -34, -36, -42, -98])
        self.noise(380, 1040, times, [-95, -32, -30, -27, -26, -28, -26, -28, -29, -30, -29, -27, -27, -30, -38, -99])
        self.noise(1250, 2770, times, [-95, -28, -25, -23, -22, -24, -22, -27, -31, -37, -39, -36, -39, -41, -51, -105])
        self.noise(2670, 5180, times, [-95, -27, -25, -23, -21, -23, -21, -27, -30, -38, -40, -34, -36, -40, -55, -110])
        self.noise(5170, 10300, times, [-95, -37, -36, -33, -33, -37, -37, -40, -40, -43, -42, -39, -36, -41, -58, -115])
        self.noise(10400, 15800, times, [-95, -45, -42, -41, -43, -46, -48, -52, -51, -50, -49, -48, -46, -53, -68, -115])
        self.shell([(2, .57), (29, .45), (52, 1), (72, .52), (122, .38)],
                   [(243, -25, 50), (288, -26, 45), (468, -22, 57), (550, -26, 81),
                    (700, -29, 73), (844, -29, 69), (1115, -27, 41),
                    (1330, -28, 35), (3169, -23, 22)])
        # Direct shell compression and a weaker, broader cavity resonance.
        self.pressure([0, 13, 40, 66, 95, 149, 220, 283, 355, 489],
                      [142, 108, 93, 81, 74, 65, 60, 54, 49, 40],
                      [-95, -27, -21, -14, -10, -10, -17, -24, -35, -85])
        self.pressure([0, 12, 48, 113, 168, 220, 310],
                      [159, 141, 123, 113, 106, 92, 85],
                      [-90, -25, -22, -22, -20, -32, -95])
        self.noise(94, 172, [0, 9, 39, 85, 149, 230, 336, 500, 700, 910, 1200],
                   [-90, -34, -29, -28, -28, -31, -33, -31, -31, -35, -94])
        # A second dispersive wave arrives late. The sub falls independently
        # of the ringing modes. Avoid a constant 120 Hz carrier or tremolo.
        self.pressure([290, 366, 431, 505, 581, 656, 729, 799, 874, 951, 1030, 1180],
                      [159, 132, 116, 98, 79, 68, 52, 38, 32, 27, 24, 20],
                      [-98, -31, -25, -22, -20, -20, -18, -16, -14, -18, -23, -78])
        self.noise(39, 248, [85, 134, 210, 310, 458, 633, 833, 946, 1205, 1450],
                   [-90, -31, -29, -29, -27, -26, -24, -28, -41, -99])
        # Flexure lasts past the first crash. Soft, irregular re-excitation
        # keeps the partials audible as the low wave comes back into focus.
        taps = [(60, 1), (171, .61), (339, .44), (458, .67), (687, .35)]
        self.shell(taps, [(189, -28, 137), (317, -29, 131), (518, -27, 180),
                          (579, -23, 174), (701, -25, 157), (1030, -29, 135)])
        # Reflected pressure shakes the shell again. The irregularly spaced
        # rattles die away above the softer, longer roll of the low modes.
        taps = [(t+self.rng.uniform(-11, 11), a) for t, a in
                [(260, .46), (334, .71), (411, .56), (552, .38), (630, .61),
                 (713, .52), (772, .24), (910, .16)]]
        self.shell(taps, [(121, -24, 72), (187, -26, 79), (576, -27, 122),
                          (844, -28, 96), (1314, -35, 41), (3140, -36, 37)])

    def rays(self):
        # Secondary accent, scheduled separately by CombatSound at +210 ms.
        # The long returning sub already belongs to ko_hit.
        self.pressure([0, 24, 74, 130, 183, 275, 500], [1090, 1002, 807, 672, 562, 416, 328],
                      [-95, -23, -24, -30, -33, -46, -100])
        self.noise(620, 3900, [0, 25, 67, 109, 195, 344, 540],
                   [-90, -24, -20, -26, -31, -52, -110])
        self.noise(4140, 11800, [0, 19, 54, 110, 170, 348], [-95, -37, -29, -34, -49, -99])
        self.shell([(12, 1), (84, .48)], [(480, -27, 65), (791, -24, 48), (1137, -25, 71)])

    def floor(self):
        # The crown rocks once, shoulders spread the load, feet land separately.
        modes, tau, bounce = {
            "floor_head": ((293, 434, 539, 668, 1084), 21, 23),
            "floor_back": ((88, 229, 363, 434, 809), 27, 15),
            "flop_feet": ((252, 340, 439, 557, 3082), 15, 51),
            "limb_clack": ((316, 492, 938, 1389, 4025), 11, 9),
        }[self.name]
        taps = [(0, 1), (bounce*self.loss, .68 if self.name == "flop_feet" else .32)]
        self.shell(taps, [(hz, -20 - j*2, tau * (1 - j*.14)) for j, hz in enumerate(modes)])
        self.noise(150, 1050, [0, 2, 10, 25, 110], [-90, -22, -25, -31, -91])
        self.noise(1700, 5900, [0, 1, 9, 23, 120], [-90, -28, -33, -43, -99])

    def room(self, rt60, wet):
        # Seeded diffuse mono return. Panning and the two early stereo
        # reflections are applied by AudioBank after choosing a take.
        h = band(self.rng.standard_normal(len(self.t)), 160, 5600)
        h *= np.clip((self.t-7)/21, 0, 1)**2 * np.exp(-6.91*self.t/rt60)
        h *= db(wet)/np.linalg.norm(h)
        self.x += signal.fftconvolve(self.x, h)[:len(self.t)]

    def render(self, target):
        if self.name == "ko_hit":
            self.knockout()
            self.room(805, -19)
        elif self.name == "ko_rays":
            self.rays()
            self.room(425, -17)
        elif self.name == "punch_light":
            self.slap()
            self.room(85, -24)
        elif self.name in FLOOR:
            self.floor()
            self.room(172, -18)
        else:
            self.punch()
            self.room(235, -16)
        if self.name in ("punch_light", "ko_hit"):
            self.snap()
        self.x *= np.sin(np.minimum(1, self.t/.36)*np.pi/2)**2
        if self.name == "punch_light":
            # Remove air displaced by the snap without rounding off its crest.
            hp = signal.butter(4, 210, btype="highpass", fs=RATE, output="sos")
            self.x = signal.sosfilt(hp, self.x)
        level = target + self.rng.uniform(-.5, .5)
        self.x *= min(db(level-loudness(self.x)), .75 / np.max(abs(self.x)))
        # Stop after the acoustic return rather than storing silent padding.
        block = samples(4)
        power = np.mean(self.x[:len(self.x)//block*block].reshape(-1, block)**2, axis=1)
        last = np.flatnonzero(power > db(-70)**2)[-1]
        release = samples(42)
        end = min(len(self.x), (last+1)*block + release)
        take = self.x[:end]
        take[-release:] *= np.cos(np.linspace(0, np.pi/2, release))**2
        return np.rint(32767*take).astype("<i2")


def build(row, dest, config):
    name = row["id"]
    duration, target, spread = config
    row["target_lufs"] = target
    if name == "ko_hit":
        row["lead_ms"] = LEAD
    variants = []
    for i, filename in enumerate(row["files"]):
        impact = Impact(name, i, duration, spread)
        pcm = impact.render(target)
        assert len(pcm)*2 + 44 < 300000
        wavfile.write(dest / filename, RATE, pcm)
        x = pcm.astype(float) / 32768
        f, p = signal.welch(x, RATE, nperseg=1024)
        variants.append(dict(lufs=round(loudness(x), 2), cents=round(impact.cents, 2),
                             brightness=round(float(f @ p / p.sum()))))
    row["variants"] = variants


def stage(output, selections):
    output.mkdir(exist_ok=True, parents=True)
    manifest = output / "sfx_manifest.json"
    rows = json.loads((manifest if manifest.exists() else OUT / manifest.name).read_text())
    names = {name for key in selections for name in SELECTIONS.get(key, [key])}
    for name in sorted(names):
        build(rows[name], output, RECIPES[name])
    manifest.write_text(json.dumps(rows, indent=2, ensure_ascii=False) + "\n")
    return {k: rows[k]["takes"] for k in sorted(names)}


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("output", type=Path)
    ap.add_argument("selections", nargs="+", choices=[*SELECTIONS, *RECIPES])
    args = ap.parse_args()
    for name, count in stage(args.output, args.selections).items():
        print(name, count, "takes")


if __name__ == "__main__":
    main()
