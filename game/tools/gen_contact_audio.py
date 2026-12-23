#!/usr/bin/env python3
"""Procedural contact sounds. See research/audio/v5_sfx_spec/contacts.md."""
import argparse
from pathlib import Path

import numpy as np
from scipy import signal

from gen_sfx_v4 import Contact, RATE, db, loudness, passband, samples, unit, write_bank

# Duration in ms, 400 ms K-weighted level, tuning spread in cents.
RECIPES = {
    "punch_light": (244, -30.2, 45),
    "kick_body": (418, -24.0, 42),
    "wall_slam": (371, -21.5, 27),
    "nunchaku_swing": (250, -28.5, 44),
    "ball_deflect": (268, -35.8, 39),
    "staff_body": (312, -25.6, 38),
    "ceramic_break": (849, -21.2, 21),
    "lightning_zap": (1144, -21.5, 10),
    "land_hard": (359, -25.4, 45),
    "fighter_grab": (243, -32.0, 36),
    "throw_release": (370, -26.0, 43),
    "star_hit": (490, -22.7, 0),
    "target_debris": (660, -27.3, 46),
}
INSTALLED = tuple(RECIPES)

# Width of the initial bipolar pulse in milliseconds. Only the five dry
# impact families need a peak in the first 4 ms, before their body swells.
PULSE_MS = {"punch_light": .078, "kick_body": .145, "wall_slam": .143,
            "lightning_zap": .075, "ceramic_break": .075}


class Impact(Contact):
    recipes = RECIPES

    def scrape(self, modes, time, levels, descent=.07, turbulent=1.4):
        """A common stick-slip force excites a changing set of cavity modes.

        Resampling the response on a nonlinear clock moves the resonances
        with the load, without changing the timing of the force envelope.
        """
        t = self.t
        force = self.rng.standard_normal(len(t))
        force *= self.rng.random(len(t)) < .22
        friction = np.interp(t, t[::225], self.rng.normal(0, turbulent, len(t[::225])))
        for (hz, q), curve in zip(modes, levels, strict=True):
            center = hz*self.tuning*self.rng.uniform(.97, 1.03)
            b, a = signal.iirpeak(center, q, fs=RATE)
            velocity = 1 - descent * np.minimum(t/215, 1)
            velocity += .018*np.sin(t*self.rng.uniform(.03, .11))
            displacement = np.cumsum(velocity) - 1
            mode = np.interp(displacement, np.arange(len(t)), signal.lfilter(b, a, force), left=0)
            self.y += unit(mode)*self.curve(time, curve)*db(friction)

    def snap(self, level, decay, top=15000, start=.3):
        t = self.t - start
        x = unit(passband(self.rng.normal(size=len(t)), 4100, top, 5))
        attack = np.clip(t/1.45, 0, 1)**2
        self.y += db(level + self.hardness)*x*attack*np.exp(-np.maximum(0, t-3)/decay)

    def punch_light(self):
        self.knock([(214, -24, 19), (369, -20, 19), (566, -24, 14),
                    (850, -17, 8), (1014, -18, 7), (1102, -18, 6), (1907, -24, 3)],
                   [(1, .8), (5.7, 1), (11, -.47), (21, .24)])
        self.spray((170, 680), [0, 3, 9, 27, 58, 88, 138, 217],
                   [-95, -30, -27, -28, -31, -35, -52, -87])
        t = [0, 1.8, 6, 12, 25, 43, 70, 109, 160, 210]
        self.spray((740, 1350), t, [-90, -29, -16, -21, -25, -28, -31, -39, -56, -83],
                   (870, 976, 1189), 3)
        self.spray((1340, 2390), t, [-94, -22, -20, -20, -23, -28, -32, -39, -56, -85])
        self.spray((2350, 4530), t, [-92, -24, -20, -18, -25, -31, -36, -43, -61, -92],
                   (3020, 3340, 3910), 2, .24)
        self.spray((4540, 8510), t, [-92, -32, -26, -25, -36, -43, -54, -64, -88, -98])
        self.snap(-29, 10)
        self.snap(-34, 8, 15500, 9)
        self.room(158, -20)
        self.y = passband(self.y, 115, 15600)

    def kick_body(self):
        self.pressure([0, 3, 12, 25, 38, 72, 115, 158],
                      [255, 221, 157, 120, 96, 74, 61, 58],
                      [-90, -24, -21, -22, -26, -36, -58, -88])
        self.spray((116, 495), [0, 4, 16, 44, 95, 146, 226, 328],
                   [-96, -25, -23, -29, -34, -39, -53, -80])
        self.knock([(276, -18, 16), (412, -19, 17), (616, -22, 10), (927, -17, 7),
                    (1160, -17, 6), (1835, -17, 4), (3608, -15, 4)],
                   [(.5, .95), (4, -.75), (10.3, .55), (22.8, .32)])
        t = [0, 3, 12, 28, 47, 80, 115, 155, 186, 220, 251, 287, 325, 391]
        self.spray((340, 835), t, [-92, -21, -24, -24, -26, -29, -32, -36, -35, -38, -41, -47, -58, -80])
        self.spray((750, 4500), t, [-95, -21, -24, -26, -25, -28, -28, -27, -28, -30, -32, -38, -52, -87])
        self.scrape([(1180, 4.9), (2010, 5.6), (3390, 4.7), (4520, 6.1)], t,
                    [[-93, -19, -20, -24, -21, -25, -23, -29, -27, -30, -29, -32, -47, -83],
                     [-94, -21, -27, -25, -24, -26, -25, -23, -21, -23, -28, -34, -44, -82],
                     [-90, -18, -22, -21, -25, -22, -27, -25, -24, -22, -26, -35, -47, -82],
                     [-90, -24, -27, -22, -22, -24, -26, -24, -26, -30, -34, -43, -55, -87]], .062)
        self.room(221, -19)
        self.y = passband(self.y, 55, 4830, 6)
        self.snap(-30, 11, 14700)

    def wall_slam(self):
        self.pressure([10, 18, 29, 46, 69, 91, 127, 169, 204, 226, 249, 293],
                      [155, 128, 110, 88, 76, 66, 64, 82, 87, 75, 59, 45],
                      [-90, -34, -18, -18, -21, -22, -25, -27, -23, -20, -33, -80])
        self.knock([(182, -21, 17), (312, -24, 16), (502, -25, 11),
                    (1790, -22, 5), (2230, -19, 5), (2690, -21, 3.7)],
                   [(1, .65), (7, -1), (15, .55)])
        t = [0, 3, 11, 20, 34, 61, 96, 131, 166, 192, 220, 242, 258, 286, 343]
        self.spray((56, 243), t, [-90, -52, -32, -26, -24, -25, -26, -28, -26, -24, -22, -26, -35, -57, -87])
        self.spray((240, 670), t, [-96, -27, -24, -25, -28, -26, -27, -27, -26, -26, -27, -34, -39, -55, -83])
        self.spray((665, 1390), t, [-93, -30, -27, -29, -26, -28, -28, -26, -24, -26, -28, -33, -42, -53, -83])
        self.spray((1360, 2860), t, [-92, -23, -18, -19, -22, -19, -18, -17, -17, -17, -20, -23, -30, -45, -80],
                   (1550, 1950, 2410, 2630), 1.9, .22)
        self.spray((2520, 3570), t, [-91, -25, -18, -21, -21, -20, -19, -20, -20, -18, -22, -24, -31, -46, -81])
        self.spray((3330, 4810), t, [-94, -24, -19, -23, -23, -24, -23, -23, -24, -24, -26, -31, -38, -54, -83])
        self.spray((4740, 6690), t, [-96, -31, -26, -30, -31, -31, -31, -32, -30, -32, -35, -44, -52, -65, -93])
        self.room(139, -21)
        self.y = passband(self.y, 36, 6750, 5)
        self.snap(-33, 14, 14100)

    def nunchaku_swing(self):
        t = [0, 4, 12, 24, 43, 59, 80, 106, 139, 165, 199, 236]
        self.spray((2850, 6400), t, [-98, -32, -20, -23, -27, -29, -35, -42, -51, -59, -70, -89])
        self.spray((6600, 14700), t, [-96, -49, -39, -35, -36, -39, -41, -43, -48, -57, -70, -90])
        self.spray((970, 3100), t, [-98, -36, -25, -24, -21, -24, -30, -34, -46, -58, -76, -94])
        self.spray((392, 1030), t, [-97, -52, -36, -31, -25, -21, -22, -24, -29, -40, -65, -93])
        self.pressure([5, 25, 50, 66, 86, 118, 154, 197],
                      [525, 680, 794, 733, 625, 578, 420, 361],
                      [-96, -39, -19, -21, -21, -23, -32, -86])
        self.room(154, -17)
        self.y = passband(self.y, 283, 15600, 2)

    def ball_deflect(self):
        self.knock([(202, -21, 18), (381, -25, 14), (526, -22, 9),
                    (748, -24, 13), (2250, -30, 5)], [(2, 1), (9.6, -.55), (31, .31)])
        t = [0, 3, 8, 18, 40, 61, 85, 115, 148, 201, 254]
        self.spray((87, 431), t, [-96, -31, -23, -27, -31, -34, -38, -41, -44, -58, -83])
        self.spray((480, 1150), t, [-94, -33, -26, -27, -25, -28, -30, -31, -38, -50, -81])
        self.spray((1530, 4160), t, [-90, -32, -26, -34, -38, -40, -44, -41, -37, -54, -88])
        self.spray((6570, 15100), t, [-98, -34, -31, -32, -34, -40, -56, -46, -39, -54, -92])
        self.room(207, -16)
        self.y = passband(self.y, 68, 15500)

    def staff_body(self):
        self.knock([(273, -22, 17), (488, -22, 15), (648, -21, 9),
                    (1963, -18, 8), (2355, -16, 6), (2660, -18, 8), (3532, -22, 5)],
                   [(.7, 1), (4.3, -.49), (12.1, .65), (37, -.34), (61, .27)])
        t = [0, 3, 9, 25, 46, 65, 92, 122, 158, 193, 238, 292]
        self.spray((109, 463), t, [-90, -29, -24, -28, -31, -32, -35, -42, -51, -61, -75, -94])
        self.spray((480, 1220), t, [-94, -30, -26, -28, -26, -27, -28, -33, -39, -48, -64, -83])
        self.spray((1540, 3630), t, [-98, -23, -18, -23, -20, -19, -21, -26, -32, -41, -61, -85],
                   (1970, 2300, 2450, 2680, 3060), 3.5, .39)
        self.spray((3400, 6500), t, [-95, -29, -22, -27, -24, -25, -29, -32, -37, -46, -59, -88])
        self.spray((6680, 13200), t, [-98, -42, -39, -47, -34, -41, -51, -59, -63, -73, -90, -98])
        self.room(202, -18)
        self.y = passband(self.y, 78, 13400, 2)

    def ceramic_break(self):
        # Flex of the whole vessel before the fragments scatter. The bank
        # locates the broader fracture 60 ms after the very first click.
        self.knock([(177, -19, 15), (322, -19, 17), (483, -19, 21),
                    (683, -16, 21), (971, -22, 12), (1567, -19, 9), (3113, -21, 6)],
                   [(1, 1), (11, -.52), (46, .5), (71, .74), (104, -.4)])
        self.knock([(625, -23, 45), (958, -26, 28)], [(142, 1), (174, .59)])
        self.knock([(7675, -13, 42), (3308, -21, 22)], [(3, 1), (21, .37)])
        self.knock([(8642, -12, 36), (3822, -22, 24)], [(69, 1), (86, -.54)])
        t = [0, 4, 16, 39, 65, 83, 120, 164, 192, 240, 298, 345, 410, 542, 668, 845, 930]
        self.spray((175, 605), t, [-98, -27, -26, -24, -27, -23, -27, -26, -29, -34, -41, -46, -51, -63, -76, -85, -95])
        self.spray((579, 1620), t, [-93, -21, -24, -24, -25, -21, -23, -21, -24, -26, -31, -33, -38, -45, -56, -75, -93])
        self.spray((1510, 4170), t, [-98, -22, -24, -25, -22, -17, -19, -21, -22, -25, -29, -32, -36, -42, -52, -74, -95],
                   (1570, 1860, 2420, 3010, 3310, 3620), 3, .3)
        self.spray((3920, 8750), t, [-96, -27, -31, -34, -27, -23, -24, -25, -27, -30, -36, -41, -44, -52, -65, -87, -95])
        self.snap(-31, 17)
        # Pieces fall from different heights and rebound at different speeds.
        for _ in range(28):
            start = self.rng.uniform(21, 540)
            flight = self.rng.uniform(33, 176)
            gain = self.rng.uniform(.24, .89)*np.exp(-start/440)
            strikes = []
            while start < 801 and gain > .05:
                strikes.append((start, gain))
                start += flight
                flight *= self.rng.uniform(.46, .76)
                gain *= self.rng.uniform(.38, .71)
            if strikes:
                f = self.rng.uniform(1580, 5520)
                self.knock([(f, -15, 6), (f*1.48, -18, 4), (f*2.41, -20, 2.3)], strikes)
                for at, g in strikes:
                    self.snap(-25+20*np.log10(g), 5, 15300, at)
        self.room(252, -18)
        self.y = passband(self.y, 112, 15700)

    def lightning_zap(self):
        # A short pitched ignition, then the arc spreads. The companion
        # lightning_bass supplies the thunder transient in the live mix.
        self.knock([(7556/self.tuning, -16, 49), (2780, -23, 45),
                    (3313, -23, 45)], [(1, 1), (36, .36)])
        t = [0, 4, 16, 37, 60, 90, 144, 205, 275, 335, 450, 575, 710, 793,
             907, 989, 1030, 1070, 1125, 1210]
        self.spray((38, 151), t, [-96, -29, -19, -15, -14, -14, -12, -11, -13, -11, -14, -15,
                                 -16, -17, -17, -20, -25, -33, -51, -88], grain=1.3)
        self.spray((129, 429), t, [-95, -29, -23, -22, -20, -21, -23, -22, -21, -23, -23, -24,
                                  -24, -25, -27, -28, -32, -39, -56, -89])
        self.spray((461, 1520), t, [-94, -26, -27, -28, -29, -26, -28, -26, -24, -26, -27, -25,
                                    -27, -27, -29, -31, -34, -43, -58, -89])
        self.spray((1240, 4040), t, [-95, -23, -26, -26, -27, -28, -26, -25, -23, -25, -28, -27,
                                     -29, -28, -31, -34, -35, -47, -65, -92])
        self.spray((3600, 8100), t, [-93, -27, -33, -32, -31, -30, -25, -22, -23, -24, -26, -24,
                                     -27, -26, -29, -32, -35, -48, -67, -90])
        self.spray((7900, 14900), t, [-98, -37, -41, -36, -35, -34, -30, -30, -29, -31, -32, -31,
                                      -33, -30, -35, -37, -40, -57, -77, -95], grain=2.5)
        # Many short paths and a few hot leaders. No periodic gate.
        for at in [2, 55, 114, 217, 492, 768, *self.rng.uniform(20, 991, 26)]:
            self.snap(self.rng.uniform(-36, -29)-at*.005, self.rng.uniform(3, 15), 15800, at)
        self.room(180, -20)
        self.y = passband(self.y, 32, 15900, 3)

    def land_hard(self):
        # The second foot seats as the first stops sliding.
        self.knock([(188, -19, 18), (315, -19, 21), (417, -16, 17),
                    (583, -18, 14), (938, -23, 8), (1436, -25, 6)],
                   [(2, .73), (11, -.96), (33, .39), (59, .28)])
        t = [0, 3, 11, 29, 48, 75, 110, 145, 176, 217, 265, 340]
        self.spray((122, 317), t, [-98, -31, -19, -21, -20, -26, -28, -32, -34, -39, -53, -87])
        self.spray((277, 634), t, [-97, -26, -16, -18, -16, -19, -20, -21, -23, -28, -44, -78],
                   (337, 417, 523, 562), 4, .33)
        self.spray((654, 1370), t, [-94, -27, -21, -26, -22, -24, -28, -29, -31, -39, -49, -87])
        self.spray((1650, 4700), t, [-98, -34, -28, -32, -34, -37, -40, -48, -48, -48, -69, -94])
        self.spray((4750, 7600), t, [-98, -48, -43, -43, -45, -45, -45, -38, -38, -51, -75, -95])
        self.room(173, -15)
        self.y = passband(self.y, 84, 7170, 4)

    def fighter_grab(self):
        self.knock([(210, -23, 24), (348, -17, 29), (491, -22, 18),
                    (735, -28, 10), (2970, -19, 6), (3580, -23, 4)],
                   [(.8, 1), (5.4, -.47), (23, .32)])
        t = [0, 2, 6, 14, 23, 38, 56, 78, 97, 118, 156, 181, 229]
        self.spray((139, 511), t, [-92, -29, -22, -22, -25, -23, -23, -24, -24, -25, -29, -41, -83])
        self.spray((421, 923), t, [-95, -33, -28, -30, -35, -29, -28, -25, -31, -34, -42, -55, -92])
        self.spray((2110, 3970), t, [-96, -18, -24, -28, -28, -34, -37, -43, -47, -57, -75, -77, -98])
        self.spray((3660, 5230), t, [-96, -21, -29, -35, -39, -44, -48, -33, -29, -40, -57, -67, -98],
                   (4610, 4709), 5, .52)
        self.pressure([4, 17, 35, 55, 76, 102, 164, 212],
                      [251, 283, 348, 417, 401, 353, 305, 279],
                      [-92, -30, -28, -24, -27, -30, -40, -89])
        self.snap(-27, 4, 14900)
        self.room(136, -21)
        self.y = passband(self.y, 116, 14900, 4)

    def throw_release(self):
        # The pressure pulse at hand separation is distinct from the much
        # louder impact when the other fighter reaches the wall.
        self.pressure([0, 7, 24, 46, 78, 102, 150, 204, 293],
                      [386, 449, 493, 507, 478, 461, 405, 362, 312],
                      [-92, -22, -19, -18, -20, -23, -25, -35, -88])
        t = [0, 6, 17, 38, 55, 78, 103, 139, 177, 218, 263, 309, 362]
        self.spray((287, 644), t, [-98, -25, -20, -20, -23, -21, -20, -20, -21, -23, -28, -44, -85])
        self.spray((615, 1130), t, [-98, -33, -28, -24, -27, -29, -27, -24, -25, -28, -34, -44, -88])
        self.spray((1180, 3630), t, [-94, -47, -38, -41, -37, -29, -26, -24, -25, -26, -31, -46, -86],
                   (1720, 2050, 2530), 3, .2)
        self.spray((3210, 5160), t, [-98, -44, -39, -34, -40, -30, -27, -28, -30, -32, -36, -52, -94])
        self.snap(-46, 12, 11400, 6)
        self.room(164, -21)
        self.y = passband(self.y, 172, 5830, 4)

    def star_hit(self):
        # The cutting edge and the delayed metal ring stay in tune across
        # variants. The lower modes, grain and rebound are unconstrained.
        for hz, at, amp, decay in [(9504, 1, -17, 29), (7559, 55, -9, 46),
                                   (2784, 77, -24, 63), (3308, 68, -25, 43)]:
            t = np.maximum(self.t - at, 0)
            env = np.clip(t/8, 0, 1)**2 * np.exp(-np.maximum(t-22, 0)/decay)
            self.y += db(amp)*env*np.sin(t*(2*np.pi*hz/1000))
        self.pressure([1, 14, 37, 69, 94, 115, 153, 225, 282, 412],
                      [154, 109, 97, 94, 92, 89, 84, 77, 61, 49],
                      [-95, -21, -18, -11, -9, -12, -19, -20, -28, -81])
        t = [0, 5, 16, 33, 54, 77, 102, 130, 157, 214, 268, 330, 410, 477]
        self.spray((57, 287), t, [-91, -33, -30, -27, -24, -22, -21, -22, -23, -26, -29, -42, -63, -94])
        self.spray((358, 1330), t, [-91, -26, -34, -38, -38, -36, -34, -29, -27, -27, -34, -44, -63, -85])
        self.spray((2290, 5730), t, [-94, -36, -26, -24, -27, -28, -30, -33, -35, -36, -39, -48, -61, -94])
        self.spray((5200, 14260), t, [-94, -24, -23, -22, -22, -25, -33, -39, -46, -51, -59, -66, -79, -94])
        self.room(282, -17)
        self.y = passband(self.y, 38, 15000, 3)

    def target_debris(self):
        self.knock([(182, -21, 19), (423, -18, 28), (557, -15, 26),
                    (843, -23, 18), (1441, -23, 12)],
                   [(1, .6), (13, 1), (32, -.43), (78, .55), (102, -.52)])
        t = [0, 4, 12, 31, 49, 68, 101, 124, 162, 213, 261, 335, 417, 628]
        self.spray((67, 227), t, [-96, -40, -32, -27, -23, -25, -24, -27, -29, -31, -41, -65, -76, -87])
        self.spray((288, 671), t, [-92, -23, -16, -21, -28, -24, -20, -18, -22, -23, -30, -46, -65, -84])
        self.spray((670, 1490), t, [-96, -31, -25, -25, -30, -28, -29, -25, -24, -31, -38, -52, -66, -86])
        self.spray((1450, 3630), t, [-96, -31, -25, -26, -27, -27, -26, -26, -29, -35, -39, -45, -59, -83])
        self.spray((3370, 9140), t, [-94, -32, -25, -24, -24, -23, -22, -24, -28, -33, -36, -43, -54, -74])
        self.spray((9100, 15100), t, [-96, -39, -32, -31, -34, -32, -32, -33, -37, -43, -52, -62, -78, -97])
        # Keep one last rebound in the tail, even on the sparsest takes.
        for i in range(19):
            at = self.rng.uniform(22, 534) if i < 18 else self.rng.uniform(538, 550)
            hz = self.rng.uniform(1490, 4120)
            gain = self.rng.uniform(.44, .97)*np.exp(-at/388)
            flight = self.rng.uniform(28, 96) if i < 18 else 69
            strikes = [(at, gain), (at + flight, gain*.42)]
            self.knock([(hz, -17, 7), (hz*1.63, -18, 5), (hz*2.42, -21, 3)], strikes)
            self.snap(-26+20*np.log10(gain), 6, 12800, at)
        self.room(225, -20)
        self.y = passband(self.y, 61, 15800, 4)

    def render(self):
        getattr(self, self.key)()
        self.y *= np.clip(self.t/.5, 0, 1)**2
        if self.key in PULSE_MS:
            t = (self.t - self.rng.uniform(1.9, 2.9)) / PULSE_MS[self.key]
            phase = np.copysign(1, self.y[np.argmin(abs(t))])
            self.y += phase * (1-t*t)*np.exp(-.5*t*t)*np.max(abs(self.y))*1.13
        self.y[-samples(32):] *= np.cos(np.linspace(0, np.pi/2, samples(32)))**2
        self.y *= min(.82/np.max(abs(self.y)), db(self.level+self.rng.uniform(-.32, .32)-loudness(self.y)))
        return np.rint(self.y*32767).astype("<i2")


def generate(folder, keys):
    return write_bank(folder, keys, Impact, INSTALLED)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("keys", nargs="+", choices=["installed", *RECIPES])
    args = parser.parse_args()
    selection = set(args.keys)
    if "installed" in selection:
        selection.remove("installed")
        selection.update(INSTALLED)
    try:
        print(generate(args.output, sorted(selection)))
    except ValueError as exc:
        parser.error(str(exc))
