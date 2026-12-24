#!/usr/bin/env python3
"""Render round and interface candidates from forces and damped resonators.

Only input is the routing manifest. Render into a scratch bank for review.
Use --approved for the in-game selection. Shared paths are updated together.
No recordings or study arrays feed the DSP.
"""
import argparse
import json
from pathlib import Path
import subprocess

import numpy as np
import pyloudnorm as pyln
from scipy import signal
import soundfile as sf

BASE = Path(__file__).resolve().parents[1] / 'assets/audio'
ROUTING = Path('voice/voice_manifest.json')
FS = 44100
METER = pyln.Meter(FS)


def gain(db):
    return 10. ** (db / 20.)


def band(x, lo, hi, order=2):
    return signal.sosfilt(signal.butter(order, [lo, hi], fs=FS, btype='bandpass', output='sos'), x)


def curve(t, knots):
    return np.interp(t, knots[::2], knots[1::2])


def attack(t, ms):
    return .5-.5*np.cos(np.pi*np.clip(t/ms, 0, 1))


class Object:
    """A mono velocity pickup, with time in milliseconds and pressure in dB."""

    def __init__(self, name, take, frames, variant=0):
        seed = [2391, *name.encode('ascii'), take]
        self.rng = np.random.default_rng(seed+[variant] if variant else seed)
        self.t = np.arange(frames)*1000/FS
        self.y = np.zeros(frames)
        self.take = take
        self.scale = 1 + self.rng.uniform(-.0012, .0012)
        self.loss = self.rng.uniform(.965, 1.035)

    def force(self, at, width, rebounds=(), rough=.12):
        """Positive half-sine contact force with finite, softer rebounds."""
        x = np.zeros(len(self.t))
        for delay, weight in [(0, 1), *rebounds]:
            i = round((at+delay)*FS/1000)
            n = min(len(x)-i, round(width*FS/1000))
            if n < 2:
                continue
            pulse = np.sin(np.linspace(0, np.pi, n))**1.5
            x[i:i+n] += weight*pulse*(1+rough*self.rng.normal(size=n))
        return x

    def mode(self, force, hz, db, tau, rise, at=0, bend=None, spread=.00045, length=None):
        """Solve a driven mode in the rotating frame. The pole modulus
        represents boundary loss. Contact phase, detuning and damping all
        affect the response to the next strike before the motion dies out.
        """
        stop = min(len(self.y), round((at+(length or (rise+tau*8)))*FS/1000))
        start = round(at*FS/1000)
        sl = slice(start, stop)
        u = self.t[sl]-at
        if len(u) < 2:
            return
        r = self.rng
        grid = np.arange(0, u[-1]+67, 66)
        drift = np.interp(u, grid, r.normal(size=len(grid)))
        freq = (curve(u, bend) if bend else hz)*self.scale*(1+spread*drift)
        rotor = np.exp((2j*np.pi/FS)*np.cumsum(freq))
        pole = np.exp(-1000/(FS*tau*self.loss))
        state = signal.lfilter([1], [1, -pole], force[sl]*rotor.conj())
        peak = np.max(abs(state))
        if peak:
            out = (state*rotor).imag * attack(u, rise)
            self.y[sl] += gain(db+r.uniform(-.55, .55)) * out / peak

    def ring(self, driver, modes, at=0, split=0.):
        for hz, db, tau, rise in modes:
            self.mode(driver, hz, db, tau, rise, at)
            if split:
                twin = hz + self.rng.uniform(.65, 1.55)*split
                self.mode(driver, twin, db-5, tau*.93, rise*1.4, at)

    def grains(self, lo, hi, db, shape, density=2800, order=3):
        """A Poisson stream of short contacts through a dissipative band."""
        start, end = round(shape[0]*FS/1000), min(len(self.y), round(shape[-2]*FS/1000))
        if start >= end:
            return
        t = self.t[start:end]
        hits = self.rng.random(len(t)) < density/FS
        impulses = hits*self.rng.normal(size=len(t))
        z = band(impulses, lo, hi, order)
        self.y[start:end] += gain(db)*curve(t, shape)*z / max(1e-8, np.std(z))

    def room(self, rt60, wet, cutoff):
        # Random reflection paths at increasing density, damped above
        # cutoff. The stereo wall taps remain the responsibility of Godot.
        t = self.t[self.t < rt60]
        shots = (self.rng.random(len(t)) < np.minimum(.24, t*.0018))
        ir = shots*self.rng.normal(size=len(t))*np.exp(-6.908*t/rt60)*attack(t-6, 11)
        ir = band(ir, 185, cutoff)
        self.y += gain(wet)*signal.oaconvolve(self.y, ir/np.linalg.norm(ir))[:len(self.y)]

    def damp(self, cutoff, shape):
        # Contact with the stop absorbs the high modes earlier than the
        # compliant low modes. Offline zero-phase crossover, no group delay.
        low = signal.sosfiltfilt(signal.butter(5, cutoff, fs=FS, output='sos'), self.y)
        self.y = low + (self.y-low)*gain(curve(self.t, shape))

    def absorb(self, lo, hi, shape):
        """Time-dependent loss at a coupling point, with zero-phase band edges."""
        filt = signal.butter(3, (lo, hi), btype='band', fs=FS, output='sos')
        self.y += signal.sosfiltfilt(filt, self.y) * (gain(curve(self.t, shape))-1)

    def finish(self, level):
        x = band(self.y, 22, 14600)
        x *= attack(self.t, 3.5)*attack(self.t[-1]-self.t, min(144, self.t[-1]*.32))
        x *= gain(level-lufs(x))
        # Soft limited, continuous slope at the knee. Leave codec headroom.
        excess = np.maximum(abs(x)-.60, 0)
        return np.sign(x)*(np.minimum(abs(x), .60)+.23*np.tanh(excess/.23))


def gong(s):
    # The depressed plate loses tension. The outer flexural mode lags
    # behind the small high-Q rings. Split modes exchange energy as they beat.
    strike = s.force(0, .74, [(5.8, .30), (13.2, .16), (28.4, .09)])
    s.mode(strike, 298, -25, 720, 23, bend=[0,304, 44,297, 98,292, 180,287, 290,284,
                                           475,280, 645,277, 900,273, 1320,271])
    s.mode(strike, 299, -35, 569, 83, bend=[0,302, 120,295, 330,286, 740,278, 1200,274])
    s.ring(strike, [(184,-39,130,9), (644,-43,264,30), (848,-46,279,25),
                    (1003,-33,300,44), (1069,-30,241,22), (1104,-37,285,82),
                    (1128,-36,300,95), (1167,-28,275,123), (1289,-38,227,59),
                    (1324,-41,286,51), (1871,-32,204,66), (1984,-41,217,21),
                    (2279,-41,181,36), (2418,-41,198,31), (2586,-42,148,102),
                    (2660,-40,175,90), (2933,-35,184,125),
                    (3011,-46,176,100), (3312,-49,185,88), (3955,-51,146,43)], split=3.1)
    for f, db, tau in [(1684,-32,326), (1719,-46,259), (2058,-31,348), (2082,-49,195)]:
        s.mode(strike, f, db, tau, 76, bend=[0,f*1.012, 110,f, 305,f*.997, 420,f*.989,
                                             513,f*(.971 if f>2000 else .963), 780,f*.958])
    # The upper flange spreads the late strike energy across fine modes.
    s.grains(440, 1460, -44, [0,0, 27,.8, 125,1, 365,.5, 557,.85, 695,.36, 1090,0])
    s.grains(1370, 3170, -43, [0,0, 24,.7, 114,1, 215,.72, 450,.31, 565,.44, 790,.11, 1010,0])
    s.grains(3290, 8920, -55, [0,0, 19,.8, 52,.96, 137,.84, 276,.46, 485,.23, 720,.09, 930,0])
    # A late sympathetic mode swells below the main flange.
    s.mode(strike, 647, -32, 393, 486, bend=[0,675, 295,658, 440,635, 553,573, 697,526])
    s.ring(strike, [(4015,-51,159,67), (4207,-51,119,89), (5144,-52,111,49),
                    (5871,-53,147,84), (6405,-53,90,53)])
    # Energy coupled back from the rim during the downward pitch bend.
    s.mode(s.force(390, .41), 2000, -40, 119, 93, 390,
           [0,2047, 74,2012, 118,1998, 190,1997, 410,1988])
    s.room(636, -12, 5190)
    s.damp(775, [590,0, 670,-1, 795,-10, 1020,-15])


def impact(s, winner=False, roll=False):
    # A compliant membrane on a rattling shell. The second impulse excites
    # a much lower, longer mode in the support.
    second = 0 if roll else 465 + 3*s.take
    if not roll:
        blow = s.force(0, 1.73, [(9.3,.42), (20.7,.25), (28.4,.18)])
        s.mode(blow, 67, -7 if winner else -10, 115, 34,
               bend=[0,118, 12,88, 50,73, 88,65, 140,60, 230,58, 354,46])
        s.mode(blow, 117, -22, 152, 16, bend=[0,205, 20,144, 74,118, 166,103, 348,88])
        s.ring(blow, [(276,-21,35,6), (473,-27,71,6), (579,-26,90,11),
                      (665,-24,104,14), (734,-29,92,9), (906,-31,86,7),
                      (1074,-30,133,17), (1320,-29,66,6), (1786,-32,64,8),
                      (1920,-31,69,21), (2352,-35,55,23), (3200,-37,48,13)])
        s.grains(510, 1620, -29, [0,0, 9,.98, 51,.81, 80,.45, 153,.72, 250,.33, 409,0])
        s.grains(1600, 4110, -25, [0,0, 13,.88, 34,1, 74,.39, 103,.55, 154,.69,
                                   214,.23, 265,.12, 362,.13, 465,.2, 595,0], 5200)
        s.grains(3800, 9270, -36, [0,0, 19,1, 41,.54, 116,.53, 176,.41, 223,.13,
                                   330,.1, 520,.14, 650,0])
        s.grains(155, 665, -27, [27,0, 113,.35, 210,.74, 292,.49, 387,.75, 474,1, 583,.5, 730,0], 725)
        s.grains(510, 1490, -29, [71,0, 130,.64, 237,.89, 301,.58, 353,.92, 463,.62, 638,0], 1320)
    r = s.rng
    after = s.force(second, 2.38, [(14,.72), (33,.58), (57,.41), (67,.34), (83,.19)])
    s.mode(after, 71, -9 if winner else -12, 134, 61, second,
           [0,118, 22,96, 85,73, 146,65, 208,67, 350,56, 510,47])
    s.mode(after, 32, -8 if winner else -11, 291, 333, second,
           [0,86, 82,66, 165,53, 238,43, 295,37, 388,32, 497,28, 724,24])
    s.mode(after, 122, -23, 223, 36, second, [0,145, 65,121, 167,118, 309,94, 576,65])
    s.ring(after, [(171,-27,146,52), (267,-27,122,48), (457,-31,107,58),
                   (548,-29,132,47), (706,-29,103,35), (792,-29,126,69),
                   (1025,-34,107,32), (1580,-37,103,25)], second, 8.1)
    def debris(a,b,db,shape,n=2000):
        shape[::2] = [v+second for v in shape[::2]]
        s.grains(a,b,db,shape,n)
    debris(184, 810, -26, [0,0, 49,.77, 111,1, 239,.74, 385,.39, 556,.15, 734,0], 590)
    debris(510, 1730, -26, [0,0, 29,.94, 74,.71, 110,1, 182,.72, 233,.83, 304,.36,
                             409,.26, 515,.13, 610,0], 1350)
    debris(1580, 3740, -31, [0,0, 32,.82, 76,1, 124,.56, 180,.45, 241,.81, 342,.31,
                              421,.23, 548,.1, 677,0], 2350)
    debris(3490, 8100, -39, [0,0, 34,1, 106,.47, 199,.69, 290,.53, 391,.26, 568,0])
    for at in (38, 151, 253, 315, 522):
        u = second+at+r.uniform(-9,9)
        chip = s.force(u, .47, [(1.2,.47), (5.8,.18)])
        s.ring(chip, [(568,-33,26,7), (1051,-38,25,6), (1810,-41,19,4), (3310,-42,16,3)], u)
    # Fine impacts at the upper rim above a receding, rough pressure wave.
    if not roll:
        s.grains(3270, 7240, -46, [15,0, 55,.83, 183,.65, 220,.26, 335,.39, 440,.29, 545,.43, 812,0])
        s.grains(2960, 3430, -34, [0,0, 58,.72, 83,.44, 129,1, 165,.54, 220,0], 900)
        s.grains(2860, 3590, -36, [451,0, 480,.85, 532,.42, 605,.95, 680,.37, 761,0], 800)
        s.grains(1790, 3880, -37, [922,0, 983,.64, 1042,1, 1061,.42, 1180,0])
    s.room(521, -14, 4070)
    if not roll:
        s.damp(975, [174,0, 228,-6, 363,-6, 449,-1, 490,0, 765,0, 995,-4])
    s.damp(111, [second+383,0, second+560,-3, second+634,-15, second+812,-21])


def bar(s):
    # Flexural pair around 744 Hz. A soft runner strikes the bar, then
    # briefly touches it again. The upper pins and body couple much less.
    hammer = s.force(0, .61, [(4.4,.34), (11,.26), (31,.41), (44,.2)])
    s.mode(hammer, 744.1, -20, 214, 29, spread=.00028)
    s.mode(hammer, 749.2, -31, 179, 56)
    s.ring(hammer, [(317,-29,29,9), (413,-39,53,12), (590,-28,156,47),
                    (668,-27,214,55), (914,-38,167,37), (1179,-36,179,37),
                    (1483,-37,167,23), (1762,-40,92,23), (1990,-42,124,31),
                    (2227,-42,124,39), (2954,-43,118,36), (3509,-44,113,55),
                    (4081,-47,99,58)])
    s.ring(s.force(24, .23), [(2408,-29,41,17), (2470,-33,34,22), (2581,-35,36,22),
                                (2692,-36,27,18)], 24)
    s.ring(s.force(158, .68), [(594,-37,97,26), (1194,-37,115,39), (1783,-44,93,32)], 158)
    s.grains(1100, 3500, -42, [0,0, 28,.51, 42,1, 57,.67, 93,.34, 207,.18, 355,0])
    s.grains(4300, 10300, -45, [0,0, 19,.75, 46,.6, 96,1, 115,.57, 150,.4, 253,0])
    s.ring(s.force(70, .14), [(9316,-45,44,18), (9583,-44,37,26), (9894,-48,42,36)], 70)
    s.ring(s.force(42, .44), [(586,-33,101,24), (672,-35,164,45),
                               (904,-42,110,49), (1475,-42,87,26), (2216,-46,108,53)], 42)
    s.grains(415, 1240, -38, [3,0, 29,.64, 62,.82, 112,.57, 214,.75, 306,.32, 427,0], 690)
    s.room(356, -12, 5100)
    s.damp(390, [0,0, 280,0, 355,-4, 504,-22])


def accept(s):
    # The body is braced against a wooden stop. The bright release is
    # caused by a cluster of sliding contacts between 53 and 168 ms.
    first = s.force(0, .34, [(4,.64), (10,.33), (17,.16)])
    s.ring(first, [(181,-26,48,8), (324,-30,23,6), (570,-35,36,8), (856,-34,30,8),
                   (1033,-29,16,6), (1316,-25,15,6), (1432,-27,18,6), (1617,-27,15,7),
                   (1725,-28,14,6), (2031,-31,16,4), (2711,-32,15,7), (3723,-34,12,4)])
    s.mode(first, 87, -23, 62, 13, bend=[0,119, 22,92, 63,82, 151,73])
    s.grains(820, 3960, -26, [0,0, 4,1, 11,.72, 18,.43, 27,.28, 41,.11, 55,.09, 69,0])
    s.grains(4180, 8430, -35, [0,0, 4,1, 12,.65, 25,.38, 45,.21, 68,.12, 94,0])
    slip = s.force(50, .52, [(5,.8), (10,.86), (18,.77), (27,.73), (48,.62)])
    s.ring(slip, [(564,-33,30,10), (840,-34,41,23), (1080,-37,48,22),
                  (1280,-33,32,14), (1395,-32,36,26), (1503,-35,35,23), (2250,-36,34,17)], 50)
    s.grains(1040, 1940, -29, [44,0, 66,.65, 90,.92, 119,1, 145,.87, 161,.75, 188,.09, 247,0], 3300)
    s.grains(1900, 3710, -32, [38,0, 62,.61, 96,.64, 109,1, 136,.86, 157,.84, 181,.27, 239,0])
    s.grains(4120, 8990, -38, [47,0, 72,.52, 110,.9, 139,1, 167,.68, 197,.22, 255,0], 4050)
    s.ring(s.force(148, 1.6), [(156,-30,43,18), (184,-33,53,17), (609,-32,34,25),
                               (862,-32,32,54)], 148)
    s.mode(s.force(192, .94), 844, -27, 23, 21, 192, [0,980, 28,842, 68,647])
    s.room(203, -16, 4010)
    s.damp(675, [18,0, 31,-4, 51,-4, 64,0])


def hard_gong(s):
    gong(s)
    s.absorb(209, 474, [0,-10, 552,-9, 990,-14])
    s.absorb(1040, 1110, [0,-4, 440,-2])
    mallet = s.force(0, .32, [(1.8,.22), (7,.14)])
    s.ring(mallet, [(95,-28,78,4), (159,-32,106,5), (625,-24,264,6),
                    (668,-28,224,14), (982,-34,254,4), (1315,-36,211,5),
                    (1675,-38,176,5), (2470,-38,164,4), (2931,-37,151,3)], split=2.4)
    s.mode(mallet, 290, -36, 631, 8,
           bend=[0,301, 120,291, 330,282, 740,274, 1200,269], spread=.002)
    s.grains(1400, 8400, -32, [0,0, 3,1, 8,.74, 16,.38, 41,0], 7000)
    s.ring(mallet, [(2310,-34,171,16), (2572,-36,148,29), (3214,-34,168,9),
                    (3666,-39,125,11), (4186,-40,151,18), (5206,-43,168,37),
                    (5909,-43,167,31), (6342,-43,133,8), (7422,-45,116,7)], split=6.8)
    s.grains(3620, 7870, -49, [0,0, 16,.75, 91,1, 253,.67, 484,.37, 668,.22,
                                 891,.16, 1070,.08, 1280,0], 5600)
    s.grains(392, 1020, -46, [175,0, 434,.63, 625,1, 909,.34, 1230,0])
    s.room(845, -15, 6830)
    s.damp(980, [660,0, 847,-4, 985,-5])


def hard_impact(s):
    impact(s)
    s.absorb(611, 1490, [0,-5, 110,-5, 239,0, 424,0, 513,-3, 870,-2])
    s.absorb(3300, 6400, [0,-6, 39,-6, 153,0])
    s.absorb(1480, 3450, [401,0, 495,-6, 834,-6, 962,0])
    s.absorb(22, 239, [412,0, 477,-5, 840,-5, 1100,-7, 1390,-19])
    s.absorb(402, 506, [402,0, 480,-6])
    mallet = s.force(0, .46, [(2,.27), (6.3,.16)])
    s.ring(mallet, [(113,-14,37,3), (248,-19,33,3), (444,-19,31,3),
                    (560,-23,42,3), (1698,-28,27,2), (2063,-31,21,3)], split=4)
    s.mode(mallet, 83, -14, 119, 3, bend=[0,147, 13,99, 64,73, 136,54])
    s.grains(936, 3240, -25, [0,0, 3,1, 9,.6, 19,.31, 45,0], 6800)
    # Continued pressure in the shell during the rebound.
    s.mode(s.force(112, 2), 84, -19, 283, 140, 112,
           [0,106, 91,91, 213,76, 348,73, 453,69], .012)
    s.grains(47, 195, -24, [61,0, 181,.72, 258,1, 387,.87, 492,.35, 618,0], 900)
    s.grains(4940, 8460, -37, [93,0, 235,.77, 336,.68, 443,.88, 517,1,
                                 648,.63, 766,.55, 914,.33, 1116,.14, 1324,0], 6900)
    second = 465 + 3*s.take
    recoil = s.force(second, 1.12, [(43,.28), (74,.53), (112,.32)])
    s.ring(recoil, [(119,-18,163,44), (519,-29,103,14), (580,-27,151,62),
                    (703,-29,126,83)], second, 5.9)
    s.grains(228, 1050, -45, [727,0, 916,.97, 1060,.65, 1220,.41, 1390,0], 1150)
    s.room(831, -16, 6250)
    s.absorb(1530, 4130, [151,0, 247,-1.2, 396,-1.2, 454,0])
    s.damp(133, [898,0, 1090,-11, 1262,-12])


def hard_bar(s):
    bar(s)
    s.absorb(2360, 2500, [0,-1, 83,-3])
    s.absorb(715, 813, [0,-2, 67,-1, 111,-4, 188,-3, 317,-5])
    tap = s.force(0, .18, [(2,.33), (11,.41)])
    s.ring(tap, [(303,-29,19,3), (589,-23,119,4), (667,-24,128,4), (744,-23,63,3),
                 (1484,-24,142,4), (1766,-34,110,5), (1989,-36,97,4),
                 (2224,-32,79,6), (2636,-30,49,5), (4326,-36,22,3),
                 (7561,-31,11,3), (7723,-27,16,3), (7812,-32,13,4)])
    s.grains(3750, 7650, -35, [0,0, 3,1, 11,.71, 24,.32, 46,0], 5800)
    s.damp(218, [0,0, 89,0, 144,-3, 228,-3, 306,-7, 385,-17, 467,-38])
    s.room(304, -17, 5580)
    s.ring(s.force(17, .25), [(2294,-33,38,13), (2584,-32,42,12)], 17)


def soft_accept(s):
    # One continuous slider motion. A short cluster of high, dry modes
    # precedes the longer, quieter response of the hollow shell.
    snap = s.force(0, .27, [(2,.38), (4,.17), (11,.11)])
    s.ring(snap, [(183,-32,49,5), (317,-41,27,3), (564,-43,29,6),
                  (856,-35,55,5), (1316,-27,19,3), (1432,-25,17,4),
                  (1617,-26,17,3), (1725,-27,17,4), (2031,-30,17,3),
                  (2711,-33,18,3), (3723,-37,14,3)])
    s.mode(snap, 87, -21, 88, 8, bend=[0,112, 20,92, 63,82, 151,73])
    s.grains(1130, 3100, -29, [0,0, 3,1, 11,.74, 26,.35, 51,.26, 84,.31,
                                 113,.26, 148,.21, 185,.12, 233,.06, 379,0], 4500)
    s.grains(3740, 7430, -38, [0,0, 4,1, 12,.62, 29,.35, 56,.19, 126,.17,
                                 158,.12, 237,.05, 317,0], 3100)
    s.ring(snap, [(841,-37,106,29), (1280,-35,79,48),
                  (1510,-37,91,52), (2250,-40,72,45)], split=16)
    s.mode(s.force(131, .91), 851, -36, 59, 42, 131, [0,932, 42,861, 117,734])
    s.room(408, -13, 3950)
    s.damp(730, [19,0, 31,-3, 46,-3, 62,0])


def button(s):
    # The bass in the mix precedes the slide. Restrict the contact to the
    # wood and small latch, with a short, continuous return from the stop.
    snap = s.force(0, .32, [(1.7,.29), (4.4,.21), (8,.14)])
    s.ring(snap, [(286,-26,8,2), (362,-28,7,2), (541,-30,9,3),
                  (1315,-27,16,2), (1435,-26,17,3), (1615,-27,16,3),
                  (1720,-29,14,2), (2032,-33,15,3), (2970,-33,15,2)])
    s.grains(2470, 5530, -28, [0,0, 2,1, 8,.77, 16,.45, 30,.2, 49,.08, 80,0], 8700)
    s.grains(5310, 9120, -36, [0,0, 3,1, 10,.81, 22,.33, 37,.14, 62,0], 4200)
    s.grains(1050, 2560, -35, [8,0, 21,.45, 35,.6, 59,.88, 81,1, 111,.78,
                                  142,.54, 172,.25, 196,.11, 243,0], 4410)
    s.grains(355, 727, -33, [0,0, 4,1, 18,.63, 42,.48, 86,.4, 154,.13, 241,0], 1100)
    s.room(254, -13, 3820)
    s.y = signal.sosfilt(signal.butter(4, 230, btype='highpass', fs=FS, output='sos'), s.y)
    s.damp(730, [16,0, 25,-6, 58,-6, 92,-3, 170,-3])


def block(s, kind, at=0, scale=1):
    """A short knock on the menu block, with different striking points."""
    tones = {
        'cursor': (517, 1107, 1667, 3070),
        'fighter': (211, 364, 818, 1107),
        'apply': (204, 446, 990, 3782),
        'slot': (173, 491, 1418, 2951),
        'lesson': (578, 937, 1251, 2964),
        'challenge': (521, 1066, 1538, 3173),
        'back': (441, 845, 1004, 1773),
        'mode': (402, 746, 1046, 2208),
    }
    freqs = tones[kind]
    stop = s.force(at, .52, [(2.4,.34), (6.9,.18)])
    for i, f in enumerate(freqs):
        pitch = f*scale
        attack_ms = [4, 3, 3, 4][i]
        loss = [27, 17, 12, 8][i]
        s.mode(stop, pitch, [-28,-30,-32,-35][i], loss, attack_ms, at,
               [0,pitch*1.057, 9,pitch, 49,pitch*.973])
    s.grains(870, 4720, -32, [at,0, at+4,1, at+14,.49, at+29,.13, at+71,0])
    if kind in {'fighter', 'apply'}:
        s.mode(stop, 189, -24, 40, 9, at, [0,321, 14,212, 50,175, 95,148])
    if kind in {'back', 'challenge', 'mode'}:
        s.grains(441, 1715, -39, [at,0, at+19,.5, at+45,1, at+114,.22, at+182,0])
    s.room(142, -16, 4260)


def arena(s):
    # Rack teeth pass the pawl at progressively greater intervals.
    for j, at in enumerate([0, 21, 48, 84, 129, 193, 264]):
        tap = s.force(at, .51, [(1.9,.52)])
        s.ring(tap, [(190,-22-2*j,32,6), (413,-25-j,24,3),
                     (980,-29-j,21,3), (1740,-28-j,14,4), (2920,-32-j,9,3)], at)
    s.grains(256, 2100, -30, [0,0, 21,1, 70,.7, 140,.57, 261,.26, 346,0], 840)
    s.grains(2180, 6100, -40, [0,0, 15,.86, 53,1, 156,.62, 205,.19, 300,0])
    s.room(204, -18, 4920)


def change(s, small=False):
    # The inward brush precedes the stop on Ready and Launch.
    at = 37 if small else 87
    s.grains(535, 3660, -29, [0,0, at*.5,.36, at,1, at+47,.31, at+118,0])
    thud = s.force(at, 1.14, [(7,.4), (15,.23)])
    s.mode(thud, 89, -19, 85, 13, at, [0,134, 38,90, 111,73, 220,67])
    s.ring(thud, [(190,-22,57,14), (285,-26,63,11), (601,-31,35,9),
                  (1106,-29,27,7), (1600,-28,18,5), (2380,-33,14,4)], at)
    s.grains(1610, 6810, -31, [at,0, at+5,1, at+33,.48, at+82,.21, at+161,0])
    if not small:
        s.grains(138, 664, -28, [at,0, 170,1, 293,.49, 480,.17, 722,0])
    s.room(248 if small else 512, -15, 3930)


def medal(s):
    # A two-stage bell with a rising reaction. The two strongest ridges
    # follow a 2:1 relationship. The short crossbar rings independently.
    first = s.force(0, .46, [(5.1,.64), (9.6,.35)])
    s.ring(first, [(510,-31,64,12), (862,-34,61,18), (1250,-35,63,24),
                   (1696,-26,86,35), (2238,-32,91,23), (2537,-31,58,13)], split=9)
    s.ring(s.force(31, .25), [(1599,-24,151,17), (1618,-29,163,25), (1719,-32,167,42),
                               (2299,-36,185,115), (2859,-39,182,89)], 31)
    for j in range(7):
        at = s.rng.uniform(0, 31)
        edge = s.force(at, 1.1, [(12,.54), (34,.23), (86,.28)])
        ratio = 1 if not j else s.rng.uniform(.972, 1.018)
        for h in (1, 2, 3):
            bend = [0,592, 40,625, 73,658, 121,675, 227,689, 351,698, 505,704, 622,701, 791,681]
            bend[1::2] = [v*h*ratio for v in bend[1::2]]
            s.mode(edge, 685*h, -20-(9 if j else 0)-9*(h-1), 388/h**.6, 41, at, bend, .0028)
    s.grains(492, 1930, -34, [0,0, 42,1, 112,.65, 181,.48, 390,.26, 676,0], 1420)
    s.grains(2430, 7810, -36, [0,0, 27,1, 57,.74, 153,.37, 405,.18, 690,0])
    s.room(396,-14,5260)
    s.damp(382, [504,0, 586,-4, 684,-17, 825,-36])


def babble(s, style):
    """Independent groups of breath-driven pipes. Each grain has its own
    aspiration, pitch, duration and direction. No common vibrato clock.
    """
    r = s.rng
    delay, climb, peak, fall, end = {
        'big': (0, 225, 529, 886, 1295), 'target': (0, 134, 343, 630, 1187),
        'fish': (237, 366, 562, 914, 1509), 'finish': (0, 178, 515, 1071, 1725),
        'results': (0, 164, 376, 880, 1718)
    }[style]
    t = s.t
    env = curve(t, [delay,0, climb,.86, peak,1, fall,.64, end,0])
    air = np.zeros(len(t))
    for j in range(121):
        start = r.uniform(delay, fall + 140)
        duration = min(r.uniform(135, 675), end-start)
        sl = slice(int(start*FS/1000), int((start+duration)*FS/1000))
        u = t[sl]-start
        # The ensemble has a shared swell, individual phrases do not.
        v = np.maximum(0, np.sin(np.pi*u/duration))**r.uniform(.56, 1.7)
        center = r.normal(722 if style != 'target' else 818, 104)
        if j % 7 == 2:
            center *= .54
        slide = curve(u/duration, [0,r.uniform(.73,.94), .42,1, .66,r.uniform(.94,1.1),
                                    1,r.uniform(.77,1.16)])
        points = np.arange(0, duration+38, 36)
        breath = np.interp(u, points, r.normal(size=len(points)))
        freq = (center * slide * (1 + .019*breath)).clip(187, 1210)
        phase = np.cumsum(freq)*(2*np.pi/FS)
        noise = r.normal(size=len(u))
        # Air column with loss and weak quadratic overblowing.
        pole = np.exp(-2*np.pi*r.uniform(9, 30)/FS)
        rotor = np.exp(1j*phase)
        pipe = (signal.lfilter([1], [1,-pole], noise*rotor.conj())*rotor).real
        pipe = np.tanh(.83*pipe/(np.std(pipe)+1e-8))
        reed = pipe + .76*(pipe*pipe - np.mean(pipe*pipe)) + .25*pipe**3
        air[sl] += v * reed * r.uniform(.57, 1.53)
    s.y += env * air * (.071/np.std(air))
    s.grains(390, 2060, -26, [delay,0, climb,.73, peak,1, fall,.71, end,0], 6200)
    s.grains(1300, 3630, -30, [delay,0, climb,.82, peak,1, fall,.62, end,0], 5900)
    s.grains(3480, 8010, -36, [delay,0, climb,.93, peak,.74, fall,.46, end,0], 7100)
    # Claps with separate palm and finger impacts.
    for u in r.uniform(delay+20, end-143, 21 if style == 'big' else 35):
        level = r.uniform(-33, -25)
        for dt in (0, r.uniform(4, 15)):
            at = u+dt
            s.grains(1080, 5860, level, [at,0, at+1.1,1, at+5,.41, at+21,0], 5400)
    if style != 'big':
        for u in r.uniform(climb, fall-121, 3):
            pitch = r.uniform(1090, 1480)
            s.mode(s.force(u, .67), pitch, -32, 179, 104, u,
                   [0,pitch, 158,1.46*pitch, 266,1.41*pitch, 503,1.16*pitch], .006)
    if style == 'fish':
        palm = s.force(0, 2.23, [(16,.61), (34,.4)])
        s.mode(palm, 62, -18, 133, 28, bend=[0,126, 55,65, 138,61, 410,35])
        s.grains(130, 870, -26, [0,0, 33,1, 117,.84, 263,.47, 510,0], 1040)
        s.grains(640, 6110, -29, [0,0, 15,.72, 77,1, 161,.63, 294,.21, 473,0])
    s.room(428, -13, 4210)


def rattle(s):
    r = s.rng
    for i, u in enumerate([0, 24, 47, 74, *sorted(r.uniform(110, 734, 19))]):
        force = s.force(u, .67)
        strike = r.uniform(-3, 1) - min(i, 4)*2.1 - u/88
        s.ring(force, [(318,-28+strike,32,6), (957,-24+strike,34,5),
                       (1115,-31+strike,19,4), (1969,-28+strike,18,4)], u)
        s.grains(1350, 5250, -33+strike, [u,0, u+3,1, u+17,.3, u+33,0])
    s.room(305, -17, 4000)


def liquid(s, count):
    for i in range(count):
        at = (0, 86, 155, 184, 281)[i]
        f = (1076, 981, 814, 541, 363)[i]
        strike = s.force(at, .75)
        s.mode(strike, f, -27-i, 42, 7, at,
               [0,f*1.31, 39,f, 66,f*.93, 129,f*1.18])
        s.mode(strike, f*.5, -30-i, 52, 13, at,
               [0,f*.61, 34,f*.5, 73,f*.43, 128,f*.55])
    s.grains(251, 1310, -37, [0,0, 29,1, 83,.58, 88*count,.25, 108*count,0], 925)
    s.room(282, -17, 3900)


def target(s):
    r = s.rng
    head = s.force(0, .33, [(5,.57), (8,.44)])
    s.ring(head, [(183,-24,57,9), (429,-28,32,8), (1071,-29,57,7),
                  (1917,-32,48,7), (2803,-30,39,6), (4050,-34,32,4)], split=12)
    for at in r.uniform(12, 183, 8):
        f = r.uniform(1650, 4150)
        s.mode(s.force(at, .24), f, -37, 21, 4, at)
    s.grains(1460, 8490, -31, [0,0, 6,1, 34,.65, 96,.37, 201,.11, 254,0], 3200)
    s.room(262, -16, 5460)


def slide(s):
    s.grains(280, 860, -32, [0,0, 34,1, 88,.42, 197,0], 1560)
    s.grains(980, 3810, -38, [0,0, 22,.44, 57,1, 113,.41, 237,0], 3200)
    s.room(180, -16, 3760)


def lufs(x):
    return METER.integrated_loudness(np.pad(x, (0, max(0, round(FS*.4)-len(x)))))


def write(path, x):
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.suffix == '.wav':
        sf.write(path, x, FS, subtype='PCM_16')
    else:
        subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'f32le', '-ar', str(FS), '-ac', '1',
                        '-i', 'pipe:0', '-threads', '1', '-fflags', '+bitexact', '-flags:a', '+bitexact',
                        '-c:a', 'libvorbis', '-q:a', '6', str(path)], input=x.astype('<f4').tobytes(), check=True)
    y, rate = sf.read(path)
    assert rate == FS and y.shape == x.shape and .001 < np.max(abs(y)) < .97, path
    return round(float(lufs(y)), 1)


PATCHES = {
    'round.go': (gong, -23.7),
    'round.ko': (impact, -16.7),
    'round.winner_hit': (lambda s: impact(s, winner=True), -14.8),
    'round.winner_roll': (lambda s: impact(s, roll=True), -21.2),
    'score.bar': (bar, -22.2),
    'menu.accept': (accept, -21.9),
    'menu.cursor': (lambda s: block(s, 'cursor'), -33.1),
    'menu.arena': (arena, -25.3),
    'menu.back': (lambda s: block(s, 'back', scale=.91), -43.6),
    'menu.fighter_cycle': (lambda s: block(s, 'fighter'), -27.4),
    'menu.mode_cycle': (lambda s: block(s, 'mode'), -37.6),
    'menu.mode_focus': (lambda s: change(s, True), -27.2),
    'menu.ready': (lambda s: change(s, True), -19.6),
    'menu.launch': (change, -20.8),
    'menu.online_prompt': (slide, -34.8),
    'round.reveal': (lambda s: liquid(s, 1), -31.5),
    'round.finish_cheer': (lambda s: babble(s, 'finish'), -20.5),
    'reward.bronze': (medal, -20.2),
    'reward.silver': (medal, -20.2),
    'reward.gold': (medal, -20.2),
    'reward.all_challenges': (medal, -20.2),
    'reward.plastic': (medal, -20.2),
    'crowd.big_hit': (lambda s: babble(s, 'big'), -17.6),
    'crowd.target': (lambda s: babble(s, 'target'), -18.2),
    'results.rattle': (rattle, -28.7),
    'results.silver': (lambda s: babble(s, 'results'), -24.2),
    'score.target': (target, -21.0),
    'score.return': (lambda s: liquid(s, 5), -23.1),
    'score.fish': (lambda s: babble(s, 'fish'), -16.4),
    'challenge.page': (lambda s: block(s, 'challenge'), -33.0),
    'challenge.release': (lambda s: liquid(s, 2), -31.8),
    'lesson.page': (lambda s: block(s, 'lesson'), -27.9),
    'lesson.show': (slide, -36.0),
    'editor.apply': (lambda s: block(s, 'apply'), -29.4),
    'editor.move': (lambda s: block(s, 'cursor', scale=1.05), -32.2),
    'editor.slot': (lambda s: block(s, 'slot'), -30.8),
    'editor.save': (accept, -22.1),
    'pause.open': (slide, -44.7),
    'pause.resume': (accept, -27.0),
    'pause.end': (accept, -25.4),
    'post.stats': (accept, -24.7),
    'post.retry_menu': (accept, -28.9),
    'post.save': (accept, -28.1),
    'timer.last_ten': (lambda s: block(s, 'cursor', scale=.79), -39.6),
}


def spoken(word):
    def synthesize(s):
        from gen_call_audio_speech import speak
        speak(s, word, FS)
    return synthesize


# Accessibility only. There is no spoken match voice in the study windows.
for word, level in zip(('round', 'fight', 'ko', 'finish', 'winner', 'bronze', 'silver', 'gold', 'plastic'),
                       (-15.8, -15.1, -15.0, -15.4, -15.9, -16.5, -16.2, -16.1, -16.7)):
    PATCHES['call.'+word] = (spoken(word), level)


REVISION_TWO = {
    'round.go': (hard_gong, -27.5),
    'round.ko': (hard_impact, -17.8),
    'score.bar': (hard_bar, -23.4),
    'menu.accept': (soft_accept, -29.3),
}
REVISION_THREE = {'menu.accept': (button, -31.2)}

# Use the best reviewed take set for each event. Omitted events retain the
# current game sounds. These IDs are also the inputs to the regression check.
APPROVED = {
    'round.ko': 1, 'round.go': 2, 'score.bar': 1,
    'menu.cursor': 4, 'menu.back': 4, 'crowd.big_hit': 4,
    'round.finish_cheer': 7, 'round.winner_roll': 7, 'crowd.target': 7,
    'reward.bronze': 6, 'reward.silver': 6, 'reward.gold': 6,
    'reward.all_challenges': 6, 'reward.plastic': 5,
}


def render(out, cues, variant=0, revision=None):
    bank = json.loads((BASE/ROUTING).read_text())
    # A second command can add a patch to a scratch bank. Keep earlier
    # loudness readings for unchanged routes rendered to this destination.
    if out.resolve() != BASE and (out/ROUTING).exists():
        previous = json.loads((out/ROUTING).read_text())
        for key, entry in bank.items():
            if (previous.get(key, {}).get('files') == entry['files']
                    and all((out/name).is_file() for name in entry['files'])):
                entry['lufs'] = previous[key]['lufs']
    routes = {bank[key]['files'][0]: key for key in PATCHES}
    unique = {}
    for key in cues:
        patch_name = routes[bank[key]['files'][0]]
        version = revision or APPROVED.get(patch_name, 1)
        patches = {2: REVISION_TWO, 3: REVISION_THREE}.get(version, {})
        if version == 4:
            from gen_ui_audio import PATCHES as patches
        if version == 5:
            from gen_reward_audio import PATCHES as patches
        if version == 6:
            from gen_reward_audio import SOFT as patches
        if version == 7:
            from gen_call_audio_v4 import GROUP as patches
        unique[patch_name] = version, patches.get(patch_name, PATCHES[patch_name])
    for key, (version, (patch, level)) in unique.items():
        entry = bank[key]
        for take, name in enumerate(entry['files']):
            # Before revision 5 all medals shared the same performance seed.
            medal_cue = key.startswith('reward.')
            seed_key = 'reward.bronze' if medal_cue and version < 5 else key
            voice = Object(seed_key, take, entry['frames'][take], variant)
            patch(voice)
            trim = 0 if medal_cue and version >= 5 else voice.rng.uniform(-.4, .4)
            y = voice.finish(level+trim)
            value = write(out/name, y)
            for other in bank.values():
                if name in other['files']:
                    other['lufs'][other['files'].index(name)] = value
            print(name, len(y), value, flush=True)
    (out/ROUTING).parent.mkdir(exist_ok=True, parents=True)
    (out/ROUTING).write_text(json.dumps(bank, indent=2, sort_keys=True)+'\n')


if __name__ == '__main__':
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('--out', type=Path, required=True)
    cli.add_argument('--revision', type=int, choices=range(1, 8), help='Audition a specific revision')
    cli.add_argument('--approved', action='store_true', help='Regenerate the reviewed game selection')
    cli.add_argument('--variant', type=int, default=0, help='Independent performance seed for audition')
    cli.add_argument('ids', nargs='*')
    args = cli.parse_args()
    if args.approved and (args.ids or args.revision or args.variant):
        cli.error('--approved selects its own events, revisions and seed')
    if args.out.resolve() == BASE and not args.approved:
        cli.error('Use --approved to regenerate the game bank or choose a scratch --out')
    render(args.out, APPROVED if args.approved else args.ids or PATCHES, args.variant, args.revision)
