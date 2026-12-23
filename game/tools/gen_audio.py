#!/usr/bin/env python3
"""Build the mono PCM bank. Run with Python 3, NumPy and SciPy from any directory.

No sample inputs. Cue timing and layers follow the audio cue sheet in
research/spec/physics_vfx_audio.md and research/reference/audio.md.
"""
import wave
from pathlib import Path

import numpy as np
from scipy.signal import butter, sosfilt

RATE = 48000
OUT = Path(__file__).resolve().parents[1] / "assets" / "audio"
TAU = 2 * np.pi


class Sound:
    def __init__(self, name, seconds):
        self.name = name
        self.t = np.arange(round(seconds * RATE)) / RATE
        self.mix = np.zeros_like(self.t)
        self.rng = np.random.default_rng(list(name.encode("ascii")))

    def env(self, start, attack, decay):
        t = self.t - start
        # Raised cosine attack followed by exponential pressure decay.
        rise = np.sin(0.25 * TAU * np.clip(t / attack, 0, 1)) ** 2
        return rise * np.exp(-np.maximum(t - attack, 0) / decay)

    def tone(self, hz, amp, decay, start=0, attack=.0008, bend=0, glide=.025):
        """Integrate an exponential pitch slide from hz + bend down/up to hz."""
        t = np.maximum(0, self.t - start)
        phase = hz * t + bend * glide * (1 - np.exp(-t / glide))
        self.mix += amp * self.env(start, attack, decay) * np.sin(TAU * phase)

    def noise(self, low, high, amp, decay, start=0, attack=.0005):
        filt = butter(2, [low, high], btype="bandpass", fs=RATE, output="sos")
        band = sosfilt(filt, self.rng.standard_normal(len(self.t)))
        self.mix += amp * self.env(start, attack, decay) * band / band.std()

    def shell(self, pitch=1, gain=1, start=0):
        # A hollow joint has several inharmonic modes and a very short hard tick.
        for hz, amp, decay in [(518, .46, .014), (1134, .52, .011),
                               (1960, .37, .008), (3317, .2, .004)]:
            self.tone(hz * pitch, gain * amp, decay / pitch, start, .0003, 48, .003)
        self.noise(2700, 12100, .39 * gain, .003, start, .0002)

    def slap(self, start=0, gain=1):
        self.noise(750, 8600, .58 * gain, .009, start)
        self.noise(250, 1950, .42 * gain, .021, start + .005)
        self.shell(.71, .52 * gain, start + .002)
        self.noise(3700, 13000, .2 * gain, .007, start + .014)

    def bass(self, hz, gain, start, attack, decay):
        self.tone(hz, gain, decay, start, attack, 128, .028)
        self.tone(hz * 1.62, gain * .4, decay * .64, start, attack, 195, .015)
        self.noise(hz, hz * 4, gain * .29, decay * .77, start, attack)

    def air(self, start, swell, pitch=1):
        # Staggered filter bands move the pressure peak down through the pass.
        for i, (lo, hi) in enumerate([(1700, 5800), (650, 2100), (180, 780), (85, 370)]):
            self.noise(lo * pitch, hi * pitch, .13 + .06 * i, .032 + .006 * i,
                       start + swell * .15 * i, swell)

    def write(self, peak_db, room=0):
        x = self.mix
        if room:
            # Sparse early reflections with a diffuse, darkening tail.
            impulse = np.zeros(round(RATE * room))
            for i in range(17):
                delay = self.rng.uniform(.016, room)
                impulse[int(delay * RATE)] += self.rng.choice([-1, 1]) * .13 * np.exp(-3 * delay / room)
            from scipy.signal import fftconvolve
            x = x + fftconvolve(x, impulse)[:len(x)]
        x = sosfilt(butter(2, 28, btype="highpass", fs=RATE, output="sos"), np.tanh(x))
        fade = min(.05, self.t[-1] * .22)
        x *= np.sin(.25 * TAU * np.clip((self.t[-1] - self.t) / fade, 0, 1)) ** 2
        x *= 10 ** (peak_db / 20) / np.max(np.abs(x))
        pcm = np.rint(x * 32767).astype("<i2")
        with wave.open(str(OUT / (self.name + ".wav")), "wb") as wav:
            wav.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
            wav.writeframes(pcm.tobytes())
        print(f"{self.name:16} {len(x)/RATE:.3f}s   {peak_db:3} dBFS")


def contacts():
    # M 44–48s menu adjustments, T 60–61s landing, T 89–90.6s lift.
    s = Sound("menu_click", .065)
    s.shell(1.45, .76)
    s.tone(755, .34, .008, .003, bend=221, glide=.003)
    s.write(-11)

    s = Sound("plastic_clack", .135)
    s.shell()
    s.shell(1.22, .34, .019)
    s.tone(284, .36, .023, .004, bend=57)
    s.write(-9)

    s = Sound("grab", .245)
    s.shell(.87)
    s.tone(461, .55, .035, .028, .005, -298, .022)
    s.tone(807, .26, .024, .028, .004, -501, .023)
    s.noise(154, 550, .21, .031, .012)
    s.write(-7)

    # T 109–111s, D 12–17s. Empty swings and contacts play independently.
    s = Sound("whoosh", .31)
    s.air(0, .064)
    s.tone(151, .12, .032, .02, .06, 618, .035)
    s.write(-9)

    s = Sound("punch", .21)
    s.slap()
    s.bass(112, .85, .003, .006, .034)
    s.write(-5, .077)

    s = Sound("kick", .37)
    s.slap()
    s.noise(470, 2800, .4, .024, .018)
    s.bass(66, 1.13, .013, .032, .067)
    s.write(-4, .14)

    # No isolated guard sample in the survey. Dampen the contact and double the tap.
    s = Sound("block", .18)
    s.shell(.82)
    s.shell(1.16, .61, .012)
    s.noise(110, 510, .38, .031)
    s.tone(359, .62, .018, bend=-45)
    s.write(-7)


def powers():
    # T 147–153s. Uneven electrical buzz with an airy attack.
    s = Sound("chi_charge", 1.18)
    s.noise(1750, 8100, .28, .087, attack=.065)
    for k in [1, 2, 3, 5, 8, 11]:
        s.tone(94 * k, .41 / k**.57, 1.65, 0, .102, -38 * k, .155)
    s.noise(44, 197, .26, 1.25, attack=.049)
    s.mix *= (.81 + .13 * np.sin(TAU * 16 * s.t) + .06 * np.sin(TAU * 27.2 * s.t))
    s.mix *= np.clip((1.18 - s.t) / .21, 0, 1)
    for t in s.rng.uniform(.09, .95, 23):
        s.noise(850, 5800, .13, .006, t)
    s.write(-8)

    s = Sound("lightning_zap", .79)
    for t, level in [(0, 1), (.026, .64), (.091, .4), (.298, .32)]:
        s.noise(1900, 14200, .52 * level, .019, t)
        s.tone(240, .52 * level, .032, t, .0003, 3840, .009)
        s.noise(330, 1560, .39 * level, .042, t + .005)
    s.bass(61, .9, .017, .036, .088)
    s.bass(48, .44, .26, .038, .081)
    for t in s.rng.uniform(.13, .59, 34):
        s.noise(870, 7600, .21 * (.64 - t), .009, t)
    s.write(-4, .21)

    # T 173.5–174.7s, surge then slice. The initial rush spans the dash.
    s = Sound("firefly_dash", .82)
    s.air(0, .217, 1.52)
    s.tone(831, .26, .032, 0, .307, -744, .28)
    s.noise(2900, 13000, .44, .023, .35)
    s.bass(89, .82, .37, .05, .054)
    s.noise(1200, 8100, .24, .028, .57)
    s.write(-5, .137)

    # T 193.31–193.41s. Whip precedes the low maximum by about 100 ms.
    s = Sound("slam_boom", 1.13)
    s.slap(gain=.77)
    s.bass(49, 1.12, .009, .091, .174)
    s.noise(65, 480, .43, .209, .042, .055)
    s.noise(440, 3200, .21, .126, .031, .024)
    s.write(-3, .38)


def stingers():
    # D 11.5–12s. Slightly separated pairs of modes produce slow beating.
    s = Sound("gong_start", 2.95)
    s.noise(640, 8400, .24, .062)
    s.bass(84, .58, 0, .007, .078)
    for hz, gain, decay in [(139, .42, .8), (211, .34, .74), (357, .25, .62),
                            (428, .21, .52), (579, .21, .57), (851, .15, .49),
                            (1108, .11, .34), (1522, .08, .32), (2215, .06, .22)]:
        s.tone(hz, gain, decay, 0, .012, .047 * hz, .093)
        s.tone(hz * 1.006 + .94, gain * .65, decay, 0, .067, -.021 * hz, .104)
    s.noise(2300, 10600, .082, .31, .013, .157)
    s.write(-6, .46)

    # D 36.16–36.49s. In-round KO with a falling metallic tail and second accent.
    s = Sound("gong_ko", 1.22)
    s.slap()
    s.bass(59, .98, .002, .027, .12)
    for ratio in [1, 1.51, 2.39, 3.31, 5.17]:
        s.tone(131 * ratio, .41 / ratio, .28, .018, .033, 397 * ratio, .155)
        s.tone(269 * ratio, .24 / ratio, .152, .319, .003, 33 * ratio, .048)
    s.noise(2400, 10500, .28, .065, .32)
    s.write(-4, .26)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    contacts()
    powers()
    stingers()
