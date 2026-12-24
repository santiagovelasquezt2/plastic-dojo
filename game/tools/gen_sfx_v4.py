#!/usr/bin/env python3
"""Generate selected combat impacts from seeded oscillators and collision noise.

No recording inputs. The existing manifest supplies filenames and routing.
See research/audio/v4_sfx_spec/strikes.md for the observations and audition.
"""
import argparse
import json
from pathlib import Path
from zlib import crc32

import numpy as np
from scipy import signal
from scipy.io import wavfile

from gen_sfx import OUT, RATE, db, loudness, samples

# Tail limit in milliseconds, 400 ms K-weighted level, tuning spread in cents.
RECIPES = {
    "punch_light": (316, -28.8, 45),
    "combo_follow": (358, -24.8, 54),
    "punch_rise": (496, -21.8, 32),
    "kick_body": (477, -23.8, 42),
    "kick_launch": (478, -23.9, 40),
    "torso_contact": (358, -23.9, 48),
    "juggle_hit": (496, -22.4, 43),
    "wall_slam": (566, -21.3, 27),
}
INSTALLED = ("punch_rise", "combo_follow", "kick_launch", "juggle_hit", "torso_contact")


def passband(x, low, high, order=3):
    sos = signal.butter(order, [low, high], btype="bandpass", fs=RATE, output="sos")
    return signal.sosfilt(sos, x)


def unit(x):
    return x / np.sqrt(np.mean(x*x))


class Contact:
    recipes = RECIPES

    def __init__(self, key, index):
        duration, self.level, spread = self.recipes[key]
        self.key = key
        self.rng = np.random.default_rng([0xD0A04, crc32(key.encode()), index])
        self.t = np.arange(samples(duration)) * 1000 / RATE
        self.y = np.zeros_like(self.t)
        self.cents = self.rng.uniform(-spread, spread)
        self.tuning = 2**(self.cents/1200)
        self.loss = self.rng.uniform(.95, 1.05)
        self.hardness = self.rng.uniform(-1.1, 1.1)

    def curve(self, times, levels):
        return db(np.interp(self.t, times, levels, left=-130, right=-130))

    def spray(self, band, times, levels, modes=(), decay=5, ring=.45, grain=1.7):
        """Crushing and slipping of many small contact points.

        Excite nearby modes with the same irregular force as the friction.
        Their phase and damping vary with loading. Each layer has its own
        burst density so the release does not pulse at a fixed rate.
        """
        n = self.t.size
        force = self.rng.standard_normal(n)
        force *= self.rng.random(n) < self.rng.uniform(.12, .35)
        dry = unit(passband(force, *band))
        if modes:
            wet = np.zeros(n)
            for hz in modes:
                f = hz * self.tuning * self.rng.uniform(.985, 1.015)
                tau = decay * self.loss * self.rng.uniform(.68, 1.32)
                t = self.t[:samples(7*tau)]
                response = np.sin(2*np.pi*f*t/1000) * np.exp(-t/tau)
                wet += signal.fftconvolve(force, response)[:n] / np.linalg.norm(response)
            dry = unit(dry * (1-ring) + unit(wet) * ring)
        knots = np.cumsum(self.rng.uniform(2, 10, int(self.t[-1]/2)+2))
        flex = np.interp(self.t, knots, self.rng.normal(0, grain, len(knots)))
        self.y += dry * self.curve(times, levels) * db(flex + self.hardness*min(1, band[0]/3700))

    def knock(self, modes, strikes):
        """A set of impulse-excited modes, each specified as Hz, peak dB, tau (ms)."""
        for hz, level, tau in modes:
            f = hz*self.tuning*self.rng.uniform(.99, 1.01)
            t = self.t[:samples(9*tau)]
            wave = np.sin((2*np.pi*f/1000)*(t - .36*np.expm1(-t/4)))
            wave *= db(level) * np.exp(-t/(tau*self.loss))
            for at, gain in strikes:
                i = samples(at)
                length = min(len(wave), len(self.y)-i)
                self.y[i:i+length] += wave[:length] * gain

    def pressure(self, times, hz, levels):
        f = self.tuning * np.interp(self.t, times, hz)
        self.y += np.sin(np.cumsum(f)*(2*np.pi/RATE)) * self.curve(times, levels)

    def room(self, rt60, level):
        # Mono diffusion precedes the existing post-pan stereo taps.
        t = self.t
        scatter = passband(self.rng.standard_normal(len(t)), 260, 6700)
        scatter *= np.clip((t-6)/20, 0, 1)**2 * np.exp(-6.91*t/rt60)
        response = scatter * db(level) / np.linalg.norm(scatter)
        self.y += signal.fftconvolve(self.y, response)[:len(t)]

    def slap(self, follow):
        # The second contact opens later under load. The first has a small,
        # short cavity below its much brighter shell and direct air crack.
        start = 9 if follow else 2
        attack = 21 if follow else 8
        t = [0, start, attack, attack+10, 38, 66, 93, 118, 160, 207, 262, 302]
        self.knock([(235, -31, 15), (376, -26, 10), (585, -28, 8),
                    (844, -19, 7), (1100, -18, 6), (1275, -19, 5), (1985, -24, 4)],
                   [(start, .78), (attack-2, 1), (attack+3.3, -.52), (32, .33)])
        if follow:
            shell = [-94, -40, -20, -20, -22, -23, -23, -25, -31, -40, -57, -77]
            face = [-94, -42, -19, -20, -22, -24, -24, -27, -33, -39, -59, -79]
            edge = [-94, -39, -18, -18, -21, -25, -27, -30, -35, -41, -64, -83]
            self.spray((335, 715), t, [-92, -37, -26, -25, -27, -26, -25, -30, -41, -62, -82, -95],
                       (368, 517, 645), decay=7)
        else:
            shell = [-94, -37, -19, -23, -25, -28, -28, -33, -40, -48, -68, -84]
            face = [-94, -36, -23, -24, -25, -28, -30, -34, -39, -47, -68, -84]
            edge = [-94, -33, -21, -22, -27, -29, -32, -36, -42, -51, -74, -90]
            self.spray((195, 690), t, [-94, -40, -32, -37, -35, -33, -36, -43, -55, -78, -94, -98])
        self.spray((730, 1450), t, shell, (854, 971, 1104, 1165, 1265), decay=5.1)
        self.spray((1260, 2460), t, face, (1400, 1640, 1754, 1995, 2184), ring=.38)
        self.spray((2310, 3950), t, edge, (3070, 3260, 3335, 3490, 3730), decay=2.9)
        self.spray((3810, 7450), t, np.add(edge, [0, 6, -8, -6, -9, -9, -6, -7, -7, -8, -10, -10]),
                   (4200, 5100, 6020), decay=1.6, ring=.25)
        self.spray((7140, 11300), t, np.add(edge, [0, -11, -17, -18, -17, -17, -13, -13, -14, -15, -15, -15]))
        self.room(345 if follow else 304, -16)
        self.y = passband(self.y, 114, 11300)

    def crush(self):
        # Two linked swells of pressure under the continuing midrange tear.
        self.pressure([0, 9, 24, 38, 72, 116, 152, 190, 226, 249, 284, 400],
                      [210, 183, 117, 88, 76, 70, 73, 79, 74, 66, 53, 45],
                      [-95, -37, -22, -15, -18, -24, -22, -18, -19, -24, -36, -78])
        self.knock([(195, -17, 18), (455, -22, 7), (687, -26, 9), (1946, -24, 6),
                    (2818, -26, 6), (4092, -23, 3)],
                   [(1, 1), (7, -.8), (20, .51), (63, .21)])
        t = [0, 3, 11, 31, 55, 82, 114, 149, 186, 223, 246, 270, 300, 350, 450]
        self.spray((220, 820), t, [-96, -28, -25, -30, -33, -32, -36, -38, -37, -38,
                                 -41, -44, -49, -57, -80], (310, 496, 670), 7)
        self.spray((735, 1330), t, [-96, -35, -29, -31, -29, -31, -32, -31, -29, -33,
                                   -36, -40, -46, -59, -80], (812, 984, 1160), 10)
        self.spray((1390, 2360), t, [-96, -31, -18, -24, -21, -22, -19, -20, -18, -21,
                                    -24, -31, -39, -51, -82],
                   (1490, 1610, 1714, 1855, 1946, 2066, 2210), 6, .46, 2.1)
        self.spray((2230, 3910), t, [-96, -29, -20, -19, -22, -18, -17, -18, -18, -19,
                                    -24, -29, -39, -52, -79],
                   (2327, 2480, 2588, 2670, 2810, 3060, 3730), 4, .49, 1.7)
        self.spray((3810, 4890), t, [-94, -28, -21, -26, -25, -25, -23, -25, -23, -25,
                                    -30, -37, -49, -58, -83], (4110, 4235, 4420), 4)
        self.spray((5110, 7770), t, [-96, -33, -29, -34, -36, -37, -36, -34, -37, -40,
                                    -45, -56, -67, -78, -92])
        self.room(386, -18)
        self.y = passband(self.y, 31, 10200, 2)

    def kick(self, launch):
        # The bank schedules the foot air separately. On contact the leather
        # scrape narrows rapidly. The launching kick flexes for much longer.
        t = [0, 4, 13, 24, 43, 70, 103, 141, 184, 222, 255, 287, 321, 359, 425]
        if launch:
            self.knock([(183, -24, 18), (352, -19, 11), (490, -21, 14),
                        (738, -22, 10), (827, -15, 8), (1220, -22, 6)],
                       [(1, .55), (10, 1), (18, -.7), (35, .3)])
            self.spray((200, 740), t, [-98, -32, -20, -25, -31, -28, -33, -35, -38, -40,
                                      -42, -48, -56, -62, -78], (356, 550, 734), 8)
            self.spray((730, 1420), t, [-98, -41, -19, -21, -23, -17, -15, -17, -19,
                                       -25, -31, -38, -43, -55, -76],
                       (890, 998, 1110, 1186, 1288, 1357), 8, .61)
            self.spray((1300, 2300), t, [-94, -42, -28, -19, -22, -17, -16, -16, -14,
                                        -16, -19, -25, -39, -51, -74],
                       (1503, 1660, 1830, 1860, 1962, 2100, 2214), 9, .55)
            self.spray((2250, 4150), t, [-94, -46, -32, -26, -31, -25, -24, -27, -26,
                                        -26, -28, -34, -46, -59, -80],
                       (2380, 2790, 3300), 4, .36)
            self.spray((3800, 6900), t, [-90, -49, -35, -36, -37, -36, -33, -34, -40,
                                        -43, -45, -52, -62, -73, -95])
            self.room(334, -17)
            self.y = passband(self.y, 74, 5780)
        else:
            self.pressure([0, 3, 12, 24, 52, 90, 139, 192, 257],
                          [206, 157, 132, 96, 75, 60, 56, 51, 50],
                          [-84, -25, -22, -20, -27, -31, -36, -50, -87])
            self.knock([(146, -24, 12), (348, -29, 10), (880, -18, 8),
                        (1132, -17, 10), (1835, -22, 7), (3608, -21, 5)],
                       [(1, 1), (6.7, -.61), (12.4, .35)])
            self.spray((260, 725), t, [-96, -25, -30, -30, -33, -38, -42, -43, -45, -49,
                                      -51, -55, -58, -65, -80])
            self.spray((790, 1280), t, [-94, -20, -22, -23, -24, -26, -27, -25, -28, -31,
                                       -35, -39, -44, -52, -72], (928, 1015, 1124), 6)
            self.spray((1330, 2260), t, [-96, -22, -25, -24, -22, -23, -24, -22, -22, -23,
                                        -24, -27, -38, -49, -70], (1530, 1850, 1990, 2200), 9, .53)
            self.spray((2330, 3850), t, [-96, -18, -23, -23, -19, -22, -22, -22, -23, -22,
                                        -23, -25, -38, -49, -72],
                       (2640, 2790, 2960, 3306, 3470, 3620), 6, .46, 2.1)
            self.spray((3820, 4790), t, [-98, -28, -30, -28, -26, -27, -25, -28, -29, -30,
                                        -32, -37, -48, -56, -83], (4210, 4500, 4650), 5)
            self.room(345, -17)
            self.y = passband(self.y, 36, 4720, 6)

    def airborne(self):
        # The high, stepped award tones are deliberately absent here.
        self.knock([(156, -21, 21), (355, -19, 14), (725, -22, 9),
                    (1125, -20, 7), (1310, -24, 5)], [(2, 1), (13, -.59), (56, .51)])
        self.pressure([0, 9, 42, 79, 142, 222, 312, 427],
                      [172, 153, 105, 78, 68, 60, 55, 49],
                      [-90, -27, -26, -23, -21, -24, -38, -77])
        t = [0, 3, 12, 25, 54, 87, 136, 172, 218, 260, 319, 396, 482]
        self.spray((240, 765), t, [-95, -32, -24, -23, -21, -21, -23, -25, -27, -31,
                                  -39, -55, -79], (364, 558, 728), 10)
        self.spray((730, 2140), t, [-94, -24, -19, -18, -20, -22, -23, -25, -28, -30,
                                   -36, -52, -84], (831, 1090, 1210, 1490, 1820), 6)
        self.spray((1940, 4850), t, [-94, -25, -22, -21, -23, -24, -25, -26, -29, -31,
                                    -36, -50, -74], (2230, 2670, 3210, 4210), 4)
        self.spray((4620, 8110), t, [-94, -32, -27, -28, -32, -34, -37, -39, -40, -44,
                                    -49, -61, -86])
        self.room(410, -16)
        self.y = passband(self.y, 39, 8300)

    def torso(self):
        self.slap(True)
        self.knock([(174, -21, 20), (348, -18, 13), (505, -16, 17),
                    (678, -17, 11), (1042, -20, 12)], [(1, 1), (14, -.64), (34, .38)])
        self.spray((292, 734), [0, 4, 20, 68, 87, 132, 207, 315],
                   [-93, -24, -22, -26, -24, -29, -43, -78], (338, 560, 640), 10)
        self.y = passband(self.y, 93, 8290)

    def wall(self):
        self.crush()
        self.pressure([0, 16, 34, 70, 105, 153, 187, 225, 252, 330],
                      [188, 141, 106, 81, 72, 75, 80, 76, 67, 42],
                      [-98, -37, -21, -23, -29, -27, -25, -24, -31, -71])
        self.knock([(197, -16, 13), (318, -19, 14), (472, -21, 15),
                    (630, -23, 12), (805, -23, 9)], [(1, 1), (8, -.66), (22, .38)])
        self.spray((246, 750), [0, 6, 29, 65, 117, 186, 239, 300, 417, 544],
                   [-94, -21, -27, -29, -30, -30, -33, -40, -51, -77],
                   (323, 482, 591), 7)
        self.room(490, -14)
        self.y = passband(self.y, 34, 7300, 2)

    def render(self):
        if self.key == "punch_rise":
            self.crush()
        elif self.key in ("kick_body", "kick_launch"):
            self.kick(self.key == "kick_launch")
        elif self.key == "wall_slam":
            self.wall()
        elif self.key == "torso_contact":
            self.torso()
        elif self.key == "juggle_hit":
            self.airborne()
        else:
            self.slap(self.key == "combo_follow")
        self.y *= np.clip(self.t/.55, 0, 1)**2
        if self.key in ("punch_light", "kick_body", "wall_slam"):
            # A very short compression and rarefaction keep the direct peak
            # distinct from the slower build of energy in the shell.
            width = {"punch_light": .079, "kick_body": .145, "wall_slam": .185}
            t = (self.t - self.rng.uniform(2.1, 3.2)) / width[self.key]
            snap = (1-t*t)*np.exp(-.5*t*t)
            phase = 1
            if self.key != "punch_light":
                # Reinforce the pressure already present at first contact.
                phase = np.copysign(1, self.y[np.argmax(snap)])
            self.y += phase * snap * np.max(abs(self.y))*1.13
        limit = samples(36)
        self.y[-limit:] *= np.cos(np.linspace(0, np.pi/2, limit))**2
        self.y *= min(.82/np.max(abs(self.y)), db(self.level+self.rng.uniform(-.4, .4)-loudness(self.y)))
        return np.rint(self.y*32767).astype("<i2")


def write_bank(folder, keys, engine, approved):
    """Render selected recipes and preserve all other manifest entries."""
    folder = Path(folder)
    keys = tuple(keys)
    if folder.resolve() == OUT.resolve() and set(keys).difference(approved):
        raise ValueError("Use an external audition directory for unapproved takes")
    folder.mkdir(parents=True, exist_ok=True)
    manifest = folder / "sfx_manifest.json"
    rows = json.loads((manifest if manifest.exists() else OUT / manifest.name).read_text())
    for key in keys:
        row = rows[key]
        row["target_lufs"] = engine.recipes[key][1]
        row["variants"] = []
        for i, filename in enumerate(row["files"]):
            sound = engine(key, i)
            pcm = sound.render()
            wavfile.write(folder / filename, RATE, pcm)
            x = pcm.astype(float) / 32768
            f, p = signal.welch(x, RATE, nperseg=1024)
            row["variants"].append(dict(lufs=round(loudness(x), 2), cents=round(sound.cents, 2),
                                        brightness=round(float(f @ p / p.sum()))))
    manifest.write_text(json.dumps(rows, indent=2, ensure_ascii=False) + "\n")
    return {key: rows[key]["takes"] for key in keys}


def generate(folder, keys):
    return write_bank(folder, keys, Contact, INSTALLED)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("keys", nargs="+", choices=["installed", *RECIPES])
    args = parser.parse_args()
    selection = set(args.keys)
    if "installed" in selection:
        selection.remove("installed")
        selection.update(INSTALLED)
    if selection:
        try:
            print(generate(args.output, sorted(selection)))
        except ValueError as exc:
            parser.error(str(exc))
