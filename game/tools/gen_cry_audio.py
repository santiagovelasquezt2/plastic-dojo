"""Independent procedural performances for the fighter voice bank.

Inputs are the handwritten gestures below, a deterministic seed, and the existing
manifest for filenames and take counts. No source audio or study data are read.
Use --out with a staging audio root. Opt in to individual IDs with --keys.
"""
import argparse
import json
import subprocess
import tempfile
from pathlib import Path

import numpy as np
import pyloudnorm as pyln
from scipy import signal
from scipy.interpolate import PchipInterpolator
import soundfile as sf

FS = 44100
ASSETS = Path(__file__).resolve().parents[1]/'assets/audio'
MANIFEST = Path('voice/voice_manifest.json')
METER = pyln.Meter(FS)
TAU = 2*np.pi


def gain(db):
    return 10**(db/20)


def band(x, lo, hi):
    filt = signal.butter(3, [lo, hi], btype='bandpass', fs=FS, output='sos')
    return signal.sosfilt(filt, x)


class Performance:
    """Additive partials with independent pressure, phase scatter and breath.

    Each pitched gesture has its own clock. Nonperiodic pitch drift is shared
    within a gesture. Individual overtones lose coherence towards the top.
    """
    def __init__(self, frames, seed, take):
        self.rng = np.random.default_rng(seed + 233*take)
        self.real = np.arange(frames)*1000/FS
        self.t = self.real * (1, 1.027, .982)[take]
        self.t += self.drift(41) * (0., 1.5, 1.)[take]
        self.speed = (1., .973, 1.022)[take]
        self.out = np.zeros(frames)

    def drift(self, ms):
        # Smooth random control points with no shared repeating period.
        times = np.arange(-ms, self.real[-1]+2*ms, ms)
        return np.interp(self.real, times, self.rng.normal(size=len(times)))

    def curve(self, times, values):
        return PchipInterpolator(times, values)(np.clip(self.t, times[0], times[-1]))

    def breath(self, lo, hi, times, db, flutter=1.8):
        noise = band(self.rng.normal(size=len(self.t)), lo, hi)
        envelope = gain(self.curve(times, db) + flutter*self.drift(5))
        self.out += envelope * (noise/np.std(noise))

    def pitch(self, times, hz, rough):
        wander = rough*(.48*self.drift(22) + .63*self.drift(6.3) + self.drift(1.7))
        f = self.curve(times, hz)*self.speed*2**(wander/1200)
        return np.cumsum(f)*TAU/FS, f

    def line(self, phase, envelope, scatter=.1):
        spread = scatter*(self.drift(1.9) + .55*self.drift(6))
        onset = self.rng.uniform(-np.pi, np.pi)
        tremor = gain(1.05*self.drift(3.4) + .75*self.drift(14.7))
        self.out += envelope * tremor * np.sin(phase + spread + onset)

    def chord(self, source, times, levels, scatter=.055):
        # dB peak amplitude per overtone. Sparse numbering permits deep
        # spectral valleys without imposing a common source spectral slope.
        phase, _ = source
        for h, shape in levels.items():
            self.line(h*phase, gain(self.curve(times, shape)), scatter*(1+.22*h))

    def press(self, phase, times, pressure):
        # Correlated cycle roughness and asynchronous air leakage broaden
        # the resonances as the voice is forced. The pressure follows the
        # singer, including the very short closures.
        amount = self.curve(times, pressure)
        air = band(self.rng.normal(size=len(self.t)), 55, 1490)
        air /= np.std(air)
        pressure_ripple = .35*np.sin(phase*.5) + .31*self.drift(1.1) + .45*air
        self.out += amount * pressure_ripple * band(self.out, 140, 1430)
        self.out += amount * .008 * (.85 + .38*np.cos(phase)) * band(
            self.rng.normal(size=len(self.t)), 1280, 5600)

    def finish(self, target):
        x = self.out
        # A short, irregular scattering field. VoiceBank adds the stereo taps.
        ir_t = np.arange(round(FS*.22))/FS
        ir = self.rng.normal(size=len(ir_t))*np.exp(-ir_t/.042)
        ir[ir_t < .014] = 0
        ir = band(ir, 300, 3300)
        x = x + signal.fftconvolve(x, ir/np.linalg.norm(ir))[:len(x)]*.063
        x = band(x, 98, 11900)
        x *= np.sin(np.clip(self.real/8, 0, 1)*np.pi/2)**2
        x *= np.sin(np.clip((self.real[-1]-self.real)/33, 0, 1)*np.pi/2)**2
        x *= gain(target-METER.integrated_loudness(x))
        # Soft knee only on outlying peaks. Leave Vorbis decode headroom.
        high = abs(x) > .61
        x[high] = np.sign(x[high])*(.61 + .215*np.tanh((abs(x[high])-.61)/.215))
        return x


def yeah(v):
    """Light /j/ into a narrow, strongly accented /æ/, then a low open tail."""
    a = v.pitch([0, 16, 42, 65, 98, 113, 138, 179, 212, 252, 298, 345, 413, 477, 585, 710],
                [365, 414, 468, 525, 544, 537, 484, 432, 394, 390, 377, 364, 283, 256, 223, 193], 14)
    # Transfer the vowel accent from H2 to H3, then H4 and H5. The little
    # 2.65 kHz onset moves between harmonics before the open vowel peaks.
    v.chord(a, [0, 21, 43, 69, 95, 119, 150, 189, 228, 275, 328, 387, 455, 498, 575, 681, 745], {
        1: [-49,-32,-31,-36,-37,-38,-39,-41,-41,-40,-44,-47,-50,-55,-63,-69,-83],
        2: [-73,-54,-44,-28,-15,-26,-36,-34,-41,-42,-46,-39,-43,-50,-53,-57,-78],
        3: [-74,-52,-46,-43,-43,-39,-32,-25,-30,-41,-44,-45,-44,-48,-52,-56,-78],
        4: [-79,-54,-48,-48,-42,-43,-47,-44,-37,-31,-39,-34,-39,-46,-51,-49,-78],
        5: [-74,-50,-36,-28,-25,-29,-33,-43,-47,-47,-41,-37,-31,-28,-39,-42,-79],
        6: [-55,-30,-29,-41,-42,-45,-35,-39,-44,-49,-51,-46,-42,-46,-36,-43,-78],
        7: [-45,-34,-48,-39,-39,-44,-41,-37,-39,-44,-42,-41,-52,-48,-48,-49,-79],
        8: [-66,-51,-39,-45,-49,-52,-43,-46,-50,-39,-47,-53,-49,-58,-57,-53,-79],
        9: [-64,-39,-48,-53,-48,-50,-52,-46,-48,-52,-46,-53,-55,-56,-55,-58,-80],
        10:[-68,-47,-52,-55,-56,-59,-54,-50,-46,-48,-56,-55,-53,-54,-60,-64,-82],
        13:[-81,-62,-57,-55,-57,-56,-61,-56,-58,-58,-54,-50,-52,-56,-62,-63,-85],
    })
    v.press(a[0], [0,22,74,117,191,266,375,510,640,745],
            [.04,.21,.42,.51,.45,.34,.23,.21,.14,0])
    v.out *= gain(v.curve([0,57,95,169,255,336,426,486,604,723,790],
                          [3,1,0,0,-1,-1,-6,-9,-8,-23,-65]))
    v.breath(2340, 2950, [0,26,62,105,168,254,348,530], [-77,-42,-41,-43,-43,-48,-57,-82])
    v.breath(3380, 4700, [0,31,76,110,167,245,335,475,620,740], [-79,-49,-46,-44,-46,-48,-55,-61,-68,-88])
    v.breath(5100, 8900, [0,32,94,155,245,352,520], [-79,-53,-49,-50,-54,-60,-75])
    v.breath(825, 1400, [0,64,102,139,188,288,380,525,711], [-78,-47,-36,-33,-38,-42,-49,-49,-69])
    v.breath(1550, 7600, [0,197,255,371,496,606,713], [-85,-57,-62,-55,-53,-58,-80])
    v.breath(340, 750, [0,30,82,122,180,332,640], [-79,-43,-41,-46,-44,-52,-76])


def ouch(v):
    """Two irregular registers cross during the rounded vowel and close into /tʃ/."""
    a = v.pitch([0,40,70,100,124,158,189,216,247,276,316,367],
                [171,201,239,247,245,258,255,263,258,253,238,192], 12)
    v.chord(a, [0,37,68,98,128,148,181,207,233,257,285,326,380], {
        1: [-76,-50,-37,-43,-41,-42,-42,-45,-42,-38,-36,-43,-85],
        2: [-72,-44,-37,-39,-38,-37,-37,-35,-26,-20,-25,-39,-81],
        3: [-70,-43,-31,-20,-23,-22,-24,-29,-20,-20,-26,-38,-76],
        4: [-74,-52,-34,-28,-30,-32,-23,-32,-35,-42,-48,-59,-89],
        5: [-78,-50,-33,-27,-32,-27,-36,-42,-40,-44,-51,-64,-87],
        6: [-83,-53,-37,-41,-37,-38,-41,-49,-44,-51,-60,-79,-90],
        7: [-83,-54,-41,-36,-42,-43,-43,-45,-50,-59,-68,-86,-90],
        8: [-80,-56,-48,-39,-36,-32,-35,-37,-44,-47,-55,-73,-90],
        9: [-83,-55,-37,-33,-28,-25,-29,-30,-30,-31,-35,-51,-83],
        10:[-83,-47,-35,-31,-35,-40,-43,-45,-47,-48,-53,-67,-87],
        13:[-84,-52,-40,-38,-41,-41,-44,-42,-45,-51,-60,-79,-89],
        15:[-85,-56,-46,-41,-42,-43,-42,-45,-51,-58,-66,-84,-91],
    }, .057)
    # Slower irregular component, dominant after the mouth closes down.
    b = v.pitch([0,48,105,151,196,229,261,303,342,369,401],
                [117,112,122,111,100,87,104,98,92,91,82], 54)
    # Before the break, the slow folds double every other cycle.
    coupling = v.curve([0, 195, 254, 285, 400], [.5, .5, .42, .06, 0.])
    b = np.cumsum(a[1]*coupling + b[1]*(1-2*coupling))*TAU/FS, b[1]
    v.chord(b, [0,50,91,144,178,213,248,283,304,337,365,398,436], {
        2: [-85,-52,-46,-42,-45,-51,-42,-41,-39,-38,-35,-48,-86],
        3: [-83,-56,-45,-48,-49,-48,-39,-31,-27,-24,-31,-44,-78],
        4: [-81,-49,-46,-39,-38,-36,-29,-24,-23,-27,-35,-39,-83],
        5: [-83,-53,-47,-48,-46,-40,-32,-31,-34,-36,-40,-52,-81],
        6: [-79,-43,-42,-34,-36,-35,-33,-36,-35,-39,-46,-57,-89],
        7: [-79,-48,-46,-42,-40,-38,-34,-34,-38,-41,-43,-59,-94],
        8: [-80,-46,-34,-31,-32,-36,-33,-38,-38,-41,-34,-50,-92],
        10:[-80,-56,-42,-32,-34,-40,-41,-46,-54,-61,-77,-90,-92],
    }, .12)
    v.out *= gain(v.curve([0,20,47,74,88,109,155,217,259,331,378,435],
                          [8,9,6,5.5,4,0,-2,-4,-6,-6,-2,0]))
    v.press(a[0], [0,30,69,87,138,232,281,313,337], [.01,.15,.36,.51,.45,.31,.24,.03,0])
    v.breath(560, 1110, [0,41,79,130,195,242,330,408], [-69,-33,-29,-35,-39,-42,-48,-82])
    v.breath(1940, 2460, [0,55,98,153,202,256,339], [-81,-54,-48,-43,-45,-49,-74])
    v.breath(3010, 5690, [0,49,80,95,148,218,257,310,340], [-85,-52,-43,-46,-49,-47,-50,-68,-92])
    v.breath(5750, 8450, [0,13,26,45,65,80,110,178,234,308,337],
             [-76,-44,-68,-69,-48,-43,-55,-52,-56,-78,-94])
    # Continue the rounded breath under the short stop. A release burst
    # precedes the diffuse, faster-decaying sibilant by about 15 ms.
    v.breath(279, 1340, [210,327,371,419,478,566], [-84,-44,-38,-43,-50,-84])
    v.breath(1350, 8200, [388,401,405,414,428,467], [-92,-68,-41,-39,-53,-85])
    v.breath(1350, 7550, [392,418,441,469,507,533,570,616], [-91,-54,-42,-41,-44,-49,-59,-95])
    v.breath(2640, 4880, [404,425,451,486,522,555,624], [-87,-49,-43,-42,-47,-59,-94])


def ow_high(v):
    """Sharp /æ/ opening rounds to an almost pure /u/ and drops a register."""
    a = v.pitch([0,51,83,115,152,188,227,274,347,381,437,511,555,618,700,766],
                [367,430,470,483,544,591,606,598,619,615,571,495,470,482,389,340], 24)
    v.chord(a, [0,45,77,106,144,168,202,293,365,405,482,552,612,699,762], {
        1: [-81,-52,-34,-26,-23,-20,-16,-15,-14,-17,-20,-23,-25,-27,-67],
        2: [-75,-51,-39,-33,-25,-19,-26,-41,-42,-37,-37,-40,-43,-48,-75],
        3: [-85,-57,-42,-44,-42,-35,-44,-51,-51,-49,-53,-50,-47,-54,-80],
        4: [-85,-53,-39,-35,-35,-31,-32,-40,-44,-37,-36,-43,-47,-50,-84],
        5: [-85,-52,-24,-23,-25,-31,-43,-46,-42,-40,-48,-45,-50,-54,-87],
        6: [-81,-50,-25,-21,-28,-31,-32,-32,-39,-46,-43,-51,-55,-59,-83],
        7: [-80,-56,-29,-24,-32,-36,-41,-37,-42,-48,-46,-49,-55,-58,-86],
        8: [-80,-61,-37,-34,-33,-32,-36,-34,-45,-50,-54,-55,-57,-62,-90],
        9: [-80,-54,-39,-37,-39,-41,-43,-43,-50,-54,-57,-55,-61,-66,-90],
        11:[-81,-61,-29,-26,-32,-41,-49,-53,-57,-59,-64,-66,-70,-74,-90],
        12:[-86,-57,-31,-32,-39,-45,-49,-55,-62,-68,-72,-77,-81,-83,-94],
    }, .145)
    b = v.pitch([0,533,591,635,689,760], [260,280,251,230,205,171], 32)
    v.chord(b, [0,519,558,597,625,696,757], {
        1: [-90,-67,-37,-31,-29,-25,-67],
        3: [-90,-62,-30,-34,-40,-33,-70],
        5: [-90,-70,-44,-49,-43,-49,-85],
    })
    v.breath(1700, 3700, [0,45,91,135,187,289,396,548], [-95,-58,-34,-35,-39,-45,-51,-87])
    v.breath(4060, 8430, [0,50,86,122,190,296,401,508], [-92,-69,-34,-33,-40,-44,-51,-88])
    v.breath(375, 1160, [0,45,91,176,261,366,504,602,750], [-88,-57,-36,-34,-36,-37,-42,-40,-75])


def oof(v):
    """Two round bands, a brief squeezed middle, then air through the lip."""
    a = v.pitch([0,36,64,99,156,198,223,248,265,282,328,373],
                [336,365,440,508,522,528,534,559,593,492,364,326], 20)
    v.chord(a, [0,26,52,86,109,145,175,208,239,271,304,347], {
        1: [-68,-44,-37,-31,-26,-20,-16,-17,-24,-28,-37,-75],
        2: [-66,-27,-31,-22,-21,-20,-21,-23,-31,-42,-55,-83],
        3: [-70,-38,-30,-36,-43,-42,-40,-38,-43,-54,-59,-84],
        4: [-75,-48,-46,-37,-41,-43,-42,-37,-34,-45,-65,-88],
        5: [-71,-46,-39,-33,-34,-34,-35,-32,-38,-43,-62,-89],
        6: [-79,-47,-37,-32,-31,-37,-44,-40,-44,-50,-66,-89],
        7: [-82,-52,-42,-33,-36,-41,-44,-41,-43,-49,-69,-92],
        9: [-83,-51,-46,-40,-41,-44,-47,-44,-48,-51,-69,-91],
        11:[-81,-49,-47,-42,-44,-47,-51,-52,-53,-59,-76,-97],
    }, .135)
    b = v.pitch([0,205,245,297,330], [300,374,327,282,238], 32)
    v.chord(b, [0,156,206,243,266,307,344], {
        1: [-95,-68,-52,-42,-33,-40,-76],
        2: [-91,-59,-39,-25,-24,-37,-74],
        3: [-91,-59,-42,-39,-43,-42,-77],
    })
    v.breath(535, 1200, [0,21,50,111,191,251,305,362], [-82,-32,-33,-38,-34,-28,-39,-79])
    v.breath(2100, 3320, [0,32,92,173,241,299,333,392,443,490],
             [-77,-46,-45,-46,-45,-51,-43,-40,-42,-82])
    v.breath(3300, 8840, [0,28,92,189,249,322,398,442,487], [-82,-53,-47,-51,-48,-50,-41,-44,-83])


def ha_pair(v):
    """A light huff and an emphatic second bark with a different pitch center."""
    a = v.pitch([0,43,92,144,189,211,253,286,327,376,429],
                [415,552,514,397,478,510,555,682,575,522,462], 22)
    v.chord(a, [0,37,66,128,167,214,249,289,332,368,411,462], {
        1: [-68,-30,-27,-37,-62,-38,-32,-30,-32,-36,-44,-84],
        2: [-70,-25,-27,-38,-64,-35,-20,-16,-12,-25,-40,-83],
        3: [-73,-39,-36,-44,-70,-47,-43,-38,-33,-45,-52,-85],
        4: [-82,-38,-36,-47,-66,-46,-41,-35,-40,-43,-54,-89],
        5: [-82,-40,-34,-45,-66,-41,-38,-30,-37,-39,-50,-89],
        6: [-78,-35,-36,-42,-71,-47,-32,-35,-30,-38,-53,-89],
        7: [-84,-48,-42,-46,-73,-50,-39,-43,-36,-42,-55,-87],
        9: [-81,-48,-48,-56,-74,-52,-46,-46,-47,-53,-67,-92],
    }, .14)
    v.breath(600, 1650, [0,26,79,129,159,193,239,301,349,398,487],
             [-72,-34,-33,-46,-67,-43,-31,-29,-27,-38,-77])
    v.breath(2450, 5280, [0,32,72,146,178,221,270,330,390,475],
             [-72,-37,-40,-65,-55,-39,-32,-33,-42,-85])
    v.breath(4700, 8310, [0,35,150,224,316,404,500], [-78,-49,-71,-46,-43,-52,-92])


def fall(v):
    """A high yell hands off to a low ragged voice as the fighter drops."""
    a = v.pitch([0,94,164,208,249,285,311,345,394,459],
                [390,508,619,698,717,663,588,477,408,360], 12)
    v.chord(a, [0,78,127,171,211,255,288,312,352,386,437], {
        1: [-87,-55,-45,-34,-37,-34,-31,-32,-36,-42,-71],
        2: [-83,-51,-47,-40,-36,-34,-12,-19,-30,-37,-73],
        3: [-88,-55,-51,-40,-44,-40,-37,-43,-48,-55,-80],
        4: [-79,-47,-47,-44,-35,-36,-34,-33,-41,-51,-85],
        5: [-86,-50,-46,-39,-37,-34,-26,-33,-37,-45,-85],
        6: [-85,-57,-49,-46,-43,-39,-36,-34,-31,-43,-82],
        7: [-88,-65,-54,-48,-49,-45,-43,-40,-36,-44,-88],
        9: [-91,-66,-59,-51,-50,-43,-42,-49,-47,-55,-88],
    })
    b = v.pitch([0,259,307,382,446,491,581,710,838], [268,254,227,207,181,170,155,145,132], 14)
    v.chord(b, [0,245,333,415,488,572,615,689,766,845], {
        2: [-90,-73,-54,-50,-46,-50,-47,-43,-39,-72],
        4: [-90,-74,-53,-37,-38,-44,-45,-38,-41,-78],
        5: [-90,-77,-43,-40,-36,-39,-45,-43,-48,-77],
        6: [-90,-76,-44,-28,-29,-23,-22,-28,-24,-75],
        7: [-90,-78,-38,-34,-26,-31,-36,-31,-34,-74],
        8: [-90,-72,-51,-42,-37,-41,-39,-36,-40,-74],
        15:[-95,-79,-57,-41,-48,-52,-56,-55,-59,-77],
        18:[-95,-81,-61,-48,-43,-49,-52,-54,-57,-84],
    })
    v.breath(645, 1500, [0,148,200,280,345,402,579,734,850],
             [-77,-54,-47,-36,-37,-39,-41,-42,-83])
    v.breath(2520, 3810, [0,122,212,257,306,355,479,680,821],
             [-85,-61,-46,-41,-41,-47,-52,-63,-86])
    v.breath(4010, 8580, [0,135,209,258,316,383,445,735], [-88,-64,-49,-46,-49,-57,-63,-94])


def arcs(v, times, hz, pressure, resonances, rough=24, max_h=15):
    """Place independent sinusoidal voices under moving spectral peaks.

    Each resonance specifies center trajectory, width in Hz and relative dB.
    Broad shoulders allow a formant to be carried by successive harmonics.
    Compute levels at control rate, without pulse synthesis or tract filtering.
    """
    phase, fundamental = v.pitch(times, hz, rough)
    amp = gain(v.curve(times, pressure))
    grid = slice(None, None, 32)
    centers = [(v.curve(times, center)[grid], width, gain(level))
               for center, width, level in resonances]
    for n in range(1, max_h+1):
        freq = n*fundamental[grid]
        strength = sum(weight / (1 + ((freq-center)/width)**2) for center, width, weight in centers)
        shape = (.012 + strength) * (1+.15*n)**(-.87)
        if np.max(shape) < .008:
            continue
        level = np.interp(v.real, v.real[grid], shape) * amp
        v.line(n*phase, level, .003*rough*(1+.32*n))


def whee(v):
    a = v.pitch([0,77,193,283,377,467,562,662,790], [713,697,666,646,591,567,552,543,512], 17)
    v.chord(a, [0,24,92,158,206,250,328,414,511,630,716,807], {
        1: [-42,-16,-17,-14,-21,-27,-36,-39,-42,-44,-40,-73],
        2: [-55,-39,-35,-36,-39,-41,-43,-38,-41,-47,-45,-81],
        3: [-62,-43,-41,-42,-45,-48,-51,-49,-52,-53,-50,-86],
        4: [-60,-46,-45,-47,-45,-41,-44,-43,-47,-53,-52,-84],
        5: [-51,-30,-35,-33,-30,-26,-24,-30,-34,-39,-46,-82],
        6: [-62,-44,-51,-44,-41,-40,-43,-31,-29,-32,-26,-80],
        7: [-61,-49,-50,-53,-56,-47,-42,-41,-39,-42,-44,-81],
        8: [-63,-56,-51,-49,-48,-44,-41,-43,-43,-41,-47,-86],
    }, .09)
    v.press(a[0], [0,73,225,345,487,632,755], [.15,.32,.34,.27,.21,.17,0])
    v.breath(3050, 3580, [0,55,147,276,365,525,704,793], [-59,-43,-41,-34,-35,-38,-39,-79])
    v.breath(3870, 7800, [0,67,193,338,565,720,820], [-77,-51,-50,-49,-45,-53,-86])
    v.breath(510, 1020, [0,60,146,216,316,730], [-58,-36,-33,-41,-49,-86])


def squeal(v):
    times = [0,80,145,210,279,327,387,430,478,519,590,690,756,834]
    a = v.pitch(times, [434,458,523,511,462,482,593,810,958,876,731,743,694,571], 24)
    v.chord(a, times, {
        1: [-80,-43,-38,-52,-36,-39,-47,-29,-22,-26,-30,-34,-48,-81],
        2: [-83,-42,-31,-52,-39,-34,-51,-28,-14,-19,-28,-31,-37,-86],
        3: [-87,-52,-43,-55,-42,-36,-56,-37,-33,-32,-26,-32,-36,-83],
        4: [-86,-52,-41,-60,-39,-38,-54,-43,-32,-26,-24,-34,-40,-84],
        5: [-84,-44,-38,-59,-42,-40,-53,-36,-33,-39,-32,-36,-48,-85],
        6: [-86,-42,-32,-56,-46,-37,-51,-37,-40,-38,-39,-47,-54,-89],
    }, .13)
    b = v.pitch([0,259,326,413,465], [192,220,239,201,187], 40)
    v.chord(b, [0,210,275,323,389,440], {
        2: [-88,-57,-39,-35,-44,-80],
        3: [-92,-55,-34,-19,-30,-79],
        6: [-88,-63,-42,-29,-35,-77],
    })
    v.breath(1160, 2810, [0,70,188,289,372,419,480,650,810], [-83,-49,-53,-41,-46,-39,-32,-37,-85])
    v.breath(3200, 8050, [0,113,202,324,390,525,710,830], [-80,-49,-63,-43,-53,-36,-45,-88])


def giggle(v):
    a = v.pitch([0,39,92,135,178,213,250,302,354,407,479,566,644,713,817,930],
                [538,620,657,558,472,526,691,680,667,701,679,640,607,567,455,346], 29)
    v.chord(a, [0,54,93,177,205,265,332,407,479,562,642,713,811,943], {
        1: [-49,-26,-25,-30,-35,-16,-14,-25,-29,-29,-32,-34,-47,-87],
        2: [-72,-42,-35,-47,-39,-30,-25,-36,-37,-45,-46,-52,-55,-88],
        3: [-66,-52,-49,-43,-46,-37,-27,-37,-45,-51,-54,-52,-53,-87],
        4: [-52,-33,-29,-38,-38,-25,-32,-29,-24,-33,-37,-46,-58,-90],
        5: [-54,-31,-36,-43,-42,-38,-41,-35,-27,-22,-23,-27,-43,-86],
        6: [-61,-42,-41,-31,-39,-36,-36,-41,-45,-39,-36,-38,-47,-87],
        7: [-69,-49,-44,-38,-42,-39,-44,-45,-47,-48,-48,-39,-42,-90],
    }, .13)
    v.press(a[0], [0,63,145,294,386,495,720,851], [.09,.3,.12,.41,.47,.27,.21,0])
    v.breath(2320, 3740, [0,67,165,216,303,395,535,720,918], [-65,-35,-42,-32,-37,-33,-35,-37,-77])
    v.breath(4050, 7910, [0,102,161,244,320,502,707,940], [-69,-44,-52,-41,-43,-39,-48,-85])


def roar(v):
    times = [0,29,88,168,229,298,367,452,540,646,742]
    hz = [348,356,328,301,283,242,198,166,147,126,119]
    pressure = [-58,-21,-18,-15,-14,-17,-24,-30,-37,-47,-82]
    arcs(v, times, hz, pressure, [
        ([712,703,652,599,556,509,422,395,364,337,322], 131, 0),
        ([1310,1220,1310,1190,920,863,782,672,641,644,635], 134, -6),
        ([2580,2330,2240,2220,2160,2240,2380,2200,2160,1990,1870], 221, -11),
        ([3730]*11, 273, -14),
    ], 34, 22)
    v.breath(405, 922, times, np.array(pressure)-15)
    v.breath(1760, 5700, times, np.array(pressure)-17)


def laugh(v):
    times = [0,48,95,161,212,279,341,406,453,537,591,655,701,809,940]
    pressure = [-55,-31,-26,-15,-23,-48,-39,-19,-25,-54,-42,-20,-29,-49,-79]
    arcs(v, times, [267,238,192,214,199,141,190,236,217,161,187,173,152,144,110], pressure, [
        ([545,607,584,654,691,622,681,736,675,597,660,689,624,609,520], 122, 0),
        ([1065,1170,1180,1090,1160,1020,1010,1180,1200,1140,1160,1060,1210,965,752], 175, -1),
        ([2290]*15, 205, -7),
        ([3420]*15, 312, -10),
    ], 55, 25)
    v.breath(490, 1720, times, np.array(pressure)-10)
    v.breath(2120, 6370, times, np.array(pressure)-16)


def grunt(v):
    times = [0,43,93,123,176,219,259,304,371,435]
    pressure = [-72,-46,-34,-26,-18,-16,-15,-24,-45,-77]
    arcs(v, times, [191,171,142,168,118,165,159,144,127,115], pressure, [
        ([410,414,430,400,369,328,342,351,345,302], 95, -4),
        ([821,743,727,698,692,680,645,603,531,511], 101, 0),
        ([1440,1325,1250,1130,1050,1190,1030,1210,1090,916], 168, -7),
        ([2560]*10, 190, -10), ([3680]*10, 275, -13)
    ], 49, 29)
    v.breath(520, 1080, times, np.array(pressure)-11)
    v.breath(1450, 5210, times, np.array(pressure)-17)


def oh(v):
    times = [0,25,54,94,131,169,228,277,333]
    a = v.pitch(times, [308,325,334,341,337,321,266,242,219], 21)
    v.chord(a, times, {
        1: [-61,-41,-33,-34,-41,-39,-44,-51,-81],
        2: [-56,-18,-15,-17,-20,-27,-38,-45,-79],
        3: [-71,-34,-36,-39,-34,-41,-46,-57,-85],
        4: [-75,-39,-38,-40,-44,-40,-49,-54,-89],
        7: [-77,-41,-37,-39,-41,-45,-51,-59,-90],
        10:[-77,-45,-44,-47,-51,-56,-59,-65,-90],
    }, .10)
    v.breath(420, 990, times, [-73,-35,-32,-38,-34,-41,-43,-48,-76])
    v.breath(1620, 5460, times, [-76,-42,-39,-46,-49,-51,-52,-63,-87])


def yow(v):
    times = [0,36,77,105,149,187,246,296,352,396,463]
    pressure = [-68,-36,-22,-19,-16,-20,-14,-20,-28,-42,-80]
    arcs(v, times, [263,285,309,349,431,461,450,421,323,293,270], pressure, [
        ([451,502,633,712,857,911,902,827,682,562,481], 147, 0),
        ([969,1011,1270,1650,1530,1380,1270,1124,879,711,640], 217, -5),
        ([2340,2320,2510,2670,2750,2860,2470,2410,2070,1910,1860], 171, -6),
        ([3590]*11, 341, -12),
    ], 27)
    v.breath(604, 1590, times, np.array(pressure)-13)
    v.breath(2310, 7140, times, np.array(pressure)-14)


def throw_fall(v):
    times = [0,25,68,101,143,191,241,281,335,409,494,616]
    a = v.pitch(times, [357,384,391,414,389,365,349,337,301,251,198,171], 29)
    v.chord(a, times, {
        1: [-59,-28,-22,-24,-18,-17,-18,-24,-41,-47,-53,-77],
        2: [-61,-15,-23,-37,-29,-24,-14,-21,-37,-40,-48,-76],
        3: [-67,-28,-36,-43,-39,-38,-30,-37,-45,-50,-57,-79],
        4: [-65,-39,-41,-46,-45,-40,-36,-39,-45,-53,-61,-86],
        6: [-69,-36,-31,-37,-39,-33,-31,-38,-48,-52,-62,-85],
        8: [-75,-37,-38,-46,-39,-38,-34,-43,-47,-56,-69,-87],
    }, .12)
    v.breath(360, 891, times, [-69,-31,-36,-43,-37,-38,-33,-32,-37,-47,-53,-80])
    v.breath(1840, 5350, times, [-71,-38,-41,-45,-41,-42,-38,-44,-46,-52,-61,-83])


def pot(v):
    # The ringing and ceramic transient are owned by the impact bank.
    times = [0,26,62,97,134,179,227,301]
    pressure = [-69,-25,-18,-16,-22,-32,-47,-86]
    arcs(v, times, [189,239,307,318,262,218,184,154], pressure, [
        ([552,601,656,619,570,651,550,480], 109, 0),
        ([1440,1390,1220,1140,1080,1270,980,810], 180, -4),
        ([2570]*8, 183, -9), ([3720]*8, 220, -16)
    ], 43)
    v.breath(610, 1860, times, np.array(pressure)-12)
    v.breath(2310, 5810, times, np.array(pressure)-18)


def strain(v):
    times = [0,79,166,209,278,331,404,472,510,578,638,703,778]
    pressure = [-76,-26,-22,-30,-50,-32,-21,-13,-19,-22,-24,-44,-85]
    arcs(v, times, [193,244,262,216,141,202,216,220,197,175,166,126,117], pressure, [
        ([630,751,690,640,511,668,756,874,781,708,637,543,414], 171, -2),
        ([1420,1320,1220,1150,1260,1380,1220,1080,1110,1230,1370,1250,1030], 114, 0),
        ([1720,1830,1660,1910,2060,2140,1720,1690,1570,1760,1810,1830,1790], 215, -3),
        ([2940]*13, 294, -8),
    ], 61, 23)
    v.breath(715, 1790, times, np.array(pressure)-9)
    v.breath(1780, 5570, times, np.array(pressure)-15)


def slam(v):
    times = [0,65,133,195,261,355,439,528,681,799,918,1036]
    pressure = [-67,-33,-27,-21,-19,-23,-15,-18,-22,-30,-44,-78]
    arcs(v, times, [241,252,245,207,198,217,225,194,182,149,130,111], pressure, [
        ([538,609,729,836,794,706,675,698,640,596,515,470], 164, 0),
        ([1090,1220,1280,1300,1140,1030,980,916,821,782,705,642], 221, -4),
        ([2570]*12, 269, -8), ([3640]*12, 313, -11)
    ], 46, 24)
    v.breath(531, 1460, times, np.array(pressure)-10)
    v.breath(2120, 5190, times, np.array(pressure)-14)


def hum(v):
    """Overlapping nasal registers, each with slow independent drift."""
    times = [0,52,109,192,309,469,672,841,1080,1261,1437,1671,1875]
    for base, db in [(91.7, 0), (93.1, -7), (89.8, -10)]:
        hz = base * (1 + .009*v.rng.normal(size=len(times)))
        source = v.pitch(times, hz, 6)
        v.chord(source, times, {
            1: np.array([-52,-41,-38,-31,-27,-30,-25,-26,-34,-29,-31,-33,-26])+db,
            2: np.array([-49,-35,-32,-26,-19,-22,-16,-14,-20,-18,-21,-17,-15])+db,
            3: np.array([-45,-29,-23,-22,-27,-21,-26,-28,-29,-33,-26,-29,-33])+db,
            4: np.array([-66,-38,-35,-36,-39,-32,-39,-40,-41,-39,-42,-44,-39])+db,
            5: np.array([-64,-44,-43,-47,-42,-48,-49,-49,-48,-45,-44,-49,-45])+db,
            9: np.array([-74,-54,-48,-45,-49,-51,-48,-47,-51,-49,-55,-48,-53])+db,
        })
    v.breath(316, 692, [0,90,450,780,1350,1870], [-72,-46,-42,-39,-45,-37])
    v.breath(875, 2410, [0,87,410,1020,1380,1870], [-75,-52,-51,-48,-55,-51])


def launch(v):
    times = [0,34,76,131,199,265,339,437,545,659,734,835,898,953,1015]
    a = v.pitch(times, [399,462,517,508,515,533,553,562,558,539,521,537,520,463,401], 19)
    v.chord(a, times, {
        1: [-61,-34,-21,-23,-20,-16,-15,-14,-16,-17,-20,-18,-23,-39,-78],
        2: [-64,-45,-38,-42,-40,-42,-46,-44,-47,-43,-44,-41,-37,-54,-83],
        3: [-57,-41,-38,-44,-46,-48,-50,-48,-51,-50,-49,-52,-48,-57,-86],
        4: [-57,-36,-32,-39,-44,-45,-42,-39,-42,-41,-39,-37,-41,-51,-87],
        5: [-51,-27,-31,-37,-42,-39,-38,-36,-34,-40,-42,-41,-46,-55,-84],
        6: [-48,-26,-23,-28,-41,-38,-34,-36,-38,-42,-44,-45,-52,-59,-86],
        7: [-60,-33,-31,-38,-47,-42,-46,-45,-48,-51,-55,-53,-56,-66,-91],
        9: [-67,-36,-33,-39,-43,-48,-49,-49,-51,-52,-50,-54,-58,-66,-91],
    }, .09)
    v.press(a[0], [0,55,125,224,408,557,687,816,960], [.19,.35,.31,.47,.41,.33,.29,.21,0])
    v.breath(2350, 3720, [0,37,115,210,301,472,752,886,984], [-59,-33,-34,-41,-42,-44,-46,-44,-80])
    v.breath(3900, 8130, [0,69,152,265,446,731,889,1010], [-76,-43,-45,-50,-51,-49,-52,-87])
    v.breath(445, 815, [0,48,169,317,512,746,885,990], [-61,-36,-37,-38,-38,-41,-39,-82])


def short(v):
    times = [0,47,84,127,174,213,265,302,349,402,469,556,650]
    a = v.pitch(times, [529,692,807,769,705,669,623,579,505,461,428,343,310], 19)
    v.chord(a, times, {
        1: [-63,-31,-16,-15,-21,-20,-16,-23,-32,-39,-45,-50,-88],
        2: [-74,-43,-33,-34,-36,-42,-38,-41,-48,-47,-55,-62,-91],
        3: [-62,-34,-26,-23,-29,-36,-40,-45,-47,-52,-54,-68,-90],
        4: [-54,-29,-22,-26,-32,-35,-31,-39,-42,-51,-59,-66,-92],
        5: [-57,-35,-33,-34,-37,-40,-39,-43,-46,-59,-65,-70,-92],
        7: [-73,-46,-39,-41,-46,-48,-51,-54,-51,-62,-70,-75,-95],
    }, .12)
    v.breath(450, 940, times, [-63,-34,-30,-33,-31,-39,-36,-42,-45,-49,-51,-66,-85])
    v.breath(2490, 5520, times, [-57,-32,-34,-33,-37,-43,-41,-40,-42,-45,-53,-68,-92])


# Seed, performance function and loudness before the bank's game trim.
PATCHES = {
    'effort.hum': (45119, hum, -17.9),
    'effort.ninja_launch': (47021, launch, -19.8),
    'effort.ninja_short': (48137, short, -21.8),
    'voice.squeal': (25011, squeal, -16.8),
    'voice.whee': (25639, whee, -23.7),
    'voice.ready_giggle': (28817, giggle, -22.8),
    'voice.ready_laugh': (29137, laugh, -23.9),
    'voice.ready_roar': (30489, roar, -23.4),
    'bao.grunt': (36613, grunt, -17.7),
    'bao.yow': (37071, yow, -18.7),
    'bao.oh': (37203, oh, -22.1),
    'bao.pot_short': (41317, pot, -21.9),
    'bao.strain': (41798, strain, -18.4),
    'bao.slam': (42951, slam, -16.2),
    'bao.throw_fall': (43031, throw_fall, -18.4),
    'voice.oof': (20177, oof, -14.6),
    'voice.ow_high': (20391, ow_high, -13.9),
    'voice.ha_pair': (22479, ha_pair, -16.7),
    'voice.fall': (22183, fall, -18.1),
    'voice.ouch': (13001, ouch, -19.4),
    'voice.yeah': (16141, yeah, -22.4),
}
# Keep this early grunt scratch-only. The reviewed grunt lives in gen_call_audio_v4.
APPROVED = tuple(key for key in PATCHES if key != 'bao.grunt')


def render(key, frames, take, patch=None):
    if patch is None and key in APPROVED:
        # This bank shares some cues with later reviews. Keep those performances
        # even when rebuilding with the original CLI.
        from gen_call_audio_v4 import APPROVED_VOICES
        patch = APPROVED_VOICES.get(key)
    seed, perform, level = PATCHES[key] if patch is None else patch
    v = Performance(frames, seed, take)
    perform(v)
    x = v.finish(level + (0., -.5, .25)[take])
    if key == 'effort.hum':
        # Crossfade into the run-up to VoiceBank.HUM_BEGIN. The next
        # sample is exactly the continuation of this trajectory.
        first, width = 7938, 4410
        mix = np.sin(np.linspace(0, np.pi/2, width))**2
        x[-width:] = (1-mix)*x[-width:] + mix*x[first-width:first]
    return x


def encode(path, wave):
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.suffix == '.wav':
        sf.write(path, wave, FS, subtype='PCM_16')
    else:
        subprocess.run(['ffmpeg', '-v', 'error', '-nostdin', '-y', '-f', 'f32le', '-ar', str(FS),
                        '-ac', '1', '-i', '-', '-map_metadata', '-1', '-fflags', '+bitexact',
                        '-flags:a', '+bitexact', '-c:a', 'libvorbis', '-q:a', '7', '-threads', '1',
                        str(path)], input=wave.astype('<f4').tobytes(), check=True)
    decoded, rate = sf.read(path)
    if rate != FS or decoded.shape != wave.shape:
        raise ValueError(f'Unexpected sample rate or shape for {path}')
    if not .01 < abs(decoded).max() < .98 or path.stat().st_size >= 300000:
        raise ValueError(f'Check peak or size for {path}')
    return round(float(METER.integrated_loudness(decoded)), 1)


def build(root, keys, audition=False):
    # Keep the current takes and manifest together if an encoder fails or
    # the render is interrupted. Replace only files for the selected IDs.
    keys = tuple(keys)
    if root.resolve().is_relative_to(ASSETS) and (
            root.resolve() != ASSETS or audition or set(keys).difference(APPROVED)):
        raise ValueError('Use a scratch audio root for unapproved performances or auditions')
    root.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=root) as tmp:
        stage = Path(tmp)
        _stage(root, stage, keys, audition)
        files = [p.relative_to(stage) for p in stage.rglob('*') if p.is_file()]
        for name in sorted(files, key=lambda name: name == MANIFEST):
            (root/name).parent.mkdir(parents=True, exist_ok=True)
            (stage/name).replace(root/name)


def _stage(root, stage, keys, audition):
    dest = root / MANIFEST
    manifest = json.loads((dest if dest.exists() else ASSETS / MANIFEST).read_text())
    (stage / MANIFEST).parent.mkdir(parents=True, exist_ok=True)
    for key in keys:
        row = manifest[key]
        if key == 'voice.ow_high':
            row['frames'] = [38808]*row['takes']
        if key == 'voice.fall':
            row['frames'] = [39690]*row['takes']
        for i, name in enumerate(row['files']):
            wave = render(key, row['frames'][i], i)
            row['lufs'][i] = encode(stage/name, wave)
        if audition:
            # Existing singletons and two-take rows keep their runtime counts.
            # Additional auditions live outside the bank and its manifest.
            for i in range(len(row['files']), 3):
                wave = render(key, row['frames'][0], i)
                encode(stage/'auditions'/f'{key}_{i+1}.wav', wave)
        print(key, row['lufs'], flush=True)
    (stage / MANIFEST).write_text(json.dumps(manifest, indent=2, sort_keys=True) + '\n')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out', type=Path, required=True)
    parser.add_argument('--keys', choices=PATCHES, nargs='+')
    parser.add_argument('--audition', action='store_true', help='Render extra scratch takes up to three per cue')
    args = parser.parse_args()
    default = APPROVED if args.out.resolve() == ASSETS else PATCHES
    build(args.out, args.keys or default, args.audition)
