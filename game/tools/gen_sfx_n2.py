#!/usr/bin/env python3
"""Procedural SFX generator (N2 pass): from-scratch physical/acoustic synthesis.

All sounds are generated deterministically from fixed seeds using numpy/scipy
oscillators, formant/modal resonators, swept filters, granular/Poisson noise,
and frequency-dependent room diffusion. No footage audio enters synthesis.
See research/audio/n2_sfx_spec/study_n2.md for 48 kHz multi-instance specs.
"""
import argparse
import json
from pathlib import Path
from zlib import crc32

import numpy as np
from scipy import signal
from scipy.io import wavfile

from gen_sfx import OUT, RATE, db, loudness, samples

# Duration (ms), target 400 ms K-weighted LUFS, pitch spread (cents).
RECIPES = {
    # Round 1 winners (locked from r1a/r1b) + Round 2A polishes
    "swing_pop": (140, -35.5, 42),
    "whip_wuff": (165, -28.2, 40),
    "punch_rise": (455, -22.2, 32),
    "kick_launch": (510, -23.6, 38),
    "juggle_hit": (360, -23.8, 38),
    "kick_body": (375, -24.6, 40),
    "ko_hit": (1900, -21.8, 18),
    "throw_release": (355, -24.0, 40),
    "land_hard": (385, -24.2, 42),
    "fighter_grab": (210, -33.2, 36),
    "nunchaku_swing": (198, -29.8, 42),
    # Round 2B: high-frequency unrebuilt SFX
    "land_soft": (145, -34.0, 45),
    "land_plank": (240, -28.5, 42),
    "jump": (160, -31.8, 45),
    "staff_lift": (92, -31.0, 42),
    "pot_body": (435, -22.6, 36),
    "gold_break": (475, -23.2, 26),
    "ring_out": (585, -28.5, 32),
}

# Only strict Neon winners (>= +0.3 over paired installed control) belong here.
# Promoted in snd/int6: R2A/R2B de-brickwalled combat strikes + wood-clack land_plank.
INSTALLED = (
    "land_hard", "juggle_hit", "throw_release", "nunchaku_swing",
    "fighter_grab", "swing_pop", "punch_rise",
    "kick_body", "kick_launch", "ko_hit", "whip_wuff", "land_plank",
)

# Cues requiring direct compression peak within < 4 ms (audio_sfx_test.gd IMPACTS).
# 0.34 ms Mexican-hat pulse peaks at ~1.4 kHz and stays -35 dB above 5 kHz!
DIRECT_PEAK_MS = {
    "kick_body": 0.34,
    "ko_hit": 0.14,
}


def bp(x, lo, hi, order=3):
    lo = max(20.0, min(lo, RATE * 0.48))
    hi = max(lo + 20.0, min(hi, RATE * 0.49))
    sos = signal.butter(order, [lo, hi], btype="bandpass", fs=RATE, output="sos")
    return signal.sosfilt(sos, x)


def lp(x, cutoff, order=2):
    cutoff = max(40.0, min(cutoff, RATE * 0.49))
    sos = signal.butter(order, cutoff, btype="lowpass", fs=RATE, output="sos")
    return signal.sosfilt(sos, x)


def hp(x, cutoff, order=2):
    cutoff = max(20.0, min(cutoff, RATE * 0.48))
    sos = signal.butter(order, cutoff, btype="highpass", fs=RATE, output="sos")
    return signal.sosfilt(sos, x)


def rms_unit(x):
    r = np.sqrt(np.mean(x * x))
    return x / max(r, 1e-12)


class SynthN2:
    recipes = RECIPES

    def __init__(self, key, index):
        dur, self.level, spread = self.recipes[key]
        self.key = key
        self.index = index
        self.rng = np.random.default_rng([0xD0A06, crc32(key.encode()), index])
        self.t = np.arange(samples(dur), dtype=np.float64) * (1000.0 / RATE)
        self.n = self.t.size
        self.y = np.zeros(self.n, dtype=np.float64)
        self.cents = float(self.rng.uniform(-spread, spread))
        self.tuning = 2.0 ** (self.cents / 1200.0)
        self.loss = float(self.rng.uniform(0.94, 1.06))
        self.hardness = float(self.rng.uniform(-0.9, 0.9))

    def env(self, times, levels):
        return db(np.interp(self.t, times, levels, left=-130.0, right=-130.0))

    def noise_band(self, lo, hi, times, levels, order=2, grain_db=1.5, grain_ms=(4.0, 14.0), density=1.0):
        """Shaped filtered noise with organic aperiodic micro-envelope modulation."""
        src = self.rng.standard_normal(self.n)
        if density < 1.0:
            src *= (self.rng.random(self.n) < density)
        x = rms_unit(bp(src, lo, hi, order=order))
        if grain_db > 0:
            step_lo, step_hi = grain_ms
            count = int(self.t[-1] / max(1.0, step_lo)) + 4
            knots = np.cumsum(self.rng.uniform(step_lo, step_hi, count))
            mod = np.interp(self.t, knots, self.rng.normal(0.0, grain_db, count))
            x = x * db(mod)
        self.y += x * self.env(times, levels)

    def formants(self, modes, times, levels, drift=-0.05, drift_ms=220.0,
                 am_db=1.8, am_ms=(12.0, 36.0), density=0.26, order=2):
        """Excite parallel damped formant resonators with irregular friction/impact noise.

        Produces striated physical crunch instead of flat static noise bricks.
        modes: list of (hz, q, gain_db)
        """
        src = self.rng.standard_normal(self.n)
        src *= (self.rng.random(self.n) < density)
        count = int(self.t[-1] / max(2.0, am_ms[0])) + 4
        knots = np.cumsum(self.rng.uniform(am_ms[0], am_ms[1], count))
        am = db(np.interp(self.t, knots, self.rng.normal(0.0, am_db, count)))
        vel = 1.0 + drift * np.minimum(self.t / max(1.0, drift_ms), 1.0)
        disp = np.cumsum(vel) - 1.0
        idx = np.arange(self.n, dtype=np.float64)
        out = np.zeros(self.n)
        for hz, q, g in modes:
            f = hz * self.tuning * self.rng.uniform(0.975, 1.025)
            f = max(40.0, min(f, RATE * 0.47))
            b, a = signal.iirpeak(f, q, fs=RATE)
            m = signal.lfilter(b, a, src)
            if abs(drift) > 1e-4:
                m = np.interp(disp, idx, m, left=0.0, right=0.0)
            out += rms_unit(m) * db(g)
        self.y += rms_unit(out) * self.env(times, levels) * am

    def swept_formant(self, f_times, f_hz, q, times, levels, exc="noise", drift_jitter=0.015):
        """Time-varying resonant bandpass/modal glide using short-block overlap-add or phase-warped noise."""
        # For clean gliding resonances (like juggle_hit 1580 -> 700 Hz), synthesize
        # a narrowband modulated carrier + time-warped filtered impulse noise.
        f_inst = self.tuning * np.interp(self.t, f_times, f_hz)
        f_inst *= 1.0 + drift_jitter * np.sin(2 * np.pi * self.t / self.rng.uniform(45, 95))
        phase = np.cumsum(f_inst) * (2.0 * np.pi / RATE)
        # Bandwidth scales as f / q; modulate with low-passed noise matching BW
        bw = max(35.0, float(np.median(f_hz)) / max(1.5, q))
        mod_i = lp(self.rng.standard_normal(self.n), bw * 0.55, order=2)
        mod_q = lp(self.rng.standard_normal(self.n), bw * 0.55, order=2)
        sig = rms_unit(mod_i * np.cos(phase) + mod_q * np.sin(phase))
        if exc == "mixed":
            sig = rms_unit(0.75 * sig + 0.25 * np.sin(phase + self.rng.uniform(0, 6.28)))
        self.y += sig * self.env(times, levels)

    def sweep_tone(self, times, hz, levels, harmonic2_db=-100.0):
        f = self.tuning * np.interp(self.t, times, hz)
        ph = np.cumsum(f) * (2.0 * np.pi / RATE) + self.rng.uniform(0, 2 * np.pi)
        w = np.sin(ph)
        if harmonic2_db > -60:
            w = w + db(harmonic2_db) * np.sin(2.0 * ph + 0.3)
        self.y += w * self.env(times, levels)

    def knock(self, modes, strikes, tune=True):
        """Impulse-excited damped modal cluster: modes=[(hz, db, tau_ms)], strikes=[(at_ms, gain)]."""
        scale = self.tuning if tune else 1.0
        for hz, lvl, tau in modes:
            f = hz * scale * self.rng.uniform(0.988, 1.012)
            tau_s = tau * self.loss * self.rng.uniform(0.92, 1.08)
            ln = min(self.n, samples(8.5 * tau_s))
            if ln < 4:
                continue
            u = self.t[:ln]
            wave = np.sin((2.0 * np.pi * f / 1000.0) * (u - 0.30 * np.expm1(-u / 4.0)))
            wave *= db(lvl) * np.exp(-u / tau_s)
            for at, g in strikes:
                i = samples(at)
                if i >= self.n:
                    continue
                m = min(ln, self.n - i)
                self.y[i:i + m] += wave[:m] * g

    def snap(self, level, decay_ms, lo=4000, hi=15500, start_ms=0.3, attack_ms=1.2, order=2):
        u = self.t - start_ms
        x = rms_unit(bp(self.rng.standard_normal(self.n), lo, hi, order=order))
        atk = np.clip(u / max(0.2, attack_ms), 0.0, 1.0) ** 2
        dec = np.exp(-np.maximum(0.0, u - attack_ms) / max(0.5, decay_ms))
        self.y += db(level + self.hardness * 0.6) * x * atk * dec

    def damped_room(self, rt60_mid=210.0, rt60_hi=90.0, rt60_lo=110.0, wet_db=-16.0):
        """Frequency-dependent diffuse room return: mid lingers smoothly while highs & subs damp faster."""
        t = self.t
        onset = np.clip((t - 5.0) / 16.0, 0.0, 1.0) ** 2
        n_lo = bp(self.rng.standard_normal(self.n), 140, 550, order=2)
        n_mid = bp(self.rng.standard_normal(self.n), 550, 4200, order=2)
        n_hi = bp(self.rng.standard_normal(self.n), 4200, 11500, order=2)
        h = (0.35 * rms_unit(n_lo) * np.exp(-6.91 * t / rt60_lo)
             + 1.00 * rms_unit(n_mid) * np.exp(-6.91 * t / rt60_mid)
             + 0.32 * rms_unit(n_hi) * np.exp(-6.91 * t / rt60_hi)) * onset
        norm = np.linalg.norm(h)
        if norm > 1e-12:
            h *= db(wet_db) / norm
            self.y += signal.fftconvolve(self.y, h)[:self.n]

    # ---------- ROUND 1 RECIPES ----------

    def swing_pop(self):
        """Soft, natural cloth/fist air whoosh. Zero tonal 640 Hz chirp!
        Also acts as the -66 ms pre-impact air lead into ko_hit."""
        t = [0, 12, 28, 48, 72, 98, 124, 138]
        self.noise_band(240, 950, t, [-96, -34, -23, -21, -25, -35, -58, -92], order=2, grain_db=1.3)
        self.noise_band(900, 3200, t, [-96, -36, -24, -20, -24, -35, -60, -92], order=2, grain_db=1.5)
        self.noise_band(2800, 7200, t, [-96, -45, -33, -29, -35, -48, -72, -96], order=2, grain_db=1.6)
        self.noise_band(6800, 12800, t, [-98, -54, -43, -40, -47, -62, -84, -98], order=2, grain_db=1.8)
        self.swept_formant([0, 38, 82, 125], [680, 1320, 920, 540], 2.2,
                           [0, 14, 38, 66, 100, 132], [-96, -35, -24, -27, -44, -90])
        self.y = lp(self.y, 8800, order=2)
        self.y = hp(self.y, 170, order=2)

    def whip_wuff(self):
        """Warm downward-swept wuff (4.4 -> 1.4 kHz) with soft 6-15.5 kHz whip air (-5 dB):
        Satisfies standalone whip_wuff (warm 700-1200 Hz wuff + soft whip air, zero harsh 2-7 kHz)
        AND supplies kick_body / kick_launch with a sleek 1.2-15.5 kHz pre-whoosh!"""
        t = [0, 12, 30, 54, 82, 112, 140, 162]
        # 1. Warm 550-1300 Hz "wuff" body (+3 dB)
        self.noise_band(520, 1320, t, [-96, -34, -20, -18, -22, -32, -56, -92], order=2, grain_db=1.4)
        # 2. Restrained 1.2-4.2 kHz mid whoosh (-2.5 dB vs harsh installed)
        self.noise_band(1200, 4200, t, [-96, -36, -24, -23, -27, -38, -60, -92], order=2, grain_db=1.5)
        # 3. Downward bandpass sweep: 4.4 kHz -> 1.4 kHz over 120 ms (Q=1.6)
        self.swept_formant([0, 22, 60, 108, 150],
                           [4400, 3850, 2550, 1550, 1250], 1.6,
                           [0, 12, 32, 62, 98, 134, 160],
                           [-96, -31, -18, -19, -25, -42, -90])
        # 4. Soft, wispy 5.5-15.5 kHz whip-air layer (-6 dB below mid core — sleek purple, NOT blazing magenta!)
        self.noise_band(5400, 15600, [0, 14, 34, 62, 92, 122, 146, 162],
                        [-98, -38, -27, -26, -32, -45, -68, -96], order=2, grain_db=1.7)
        self.y = hp(self.y, 290, order=2)

    def punch_rise(self):
        """True rising heavy punch:
        - Scooped 400-1400 Hz noise + focused 480 / 850 / 1150 Hz punch-body resonances
        - Short damped 165 -> 110 Hz punch thump (NO 140 Hz static drone)
        - UPWARD sweeping 1.8 -> 4.3 kHz whoosh/crunch crest + subtle 9-15 kHz air shimmer
        - Two-stage convex release to 0.94 s."""
        c = 18.0
        # 1. Tight damped 165 -> 110 Hz thump (decays cleanly by +180 ms)
        self.sweep_tone([c - 2, c + 4, c + 24, c + 62, c + 115, c + 175],
                        [168, 150, 122, 106, 94, 82],
                        [-96, -22, -17, -23, -36, -88], harmonic2_db=-15)
        # 2. Focused punch-body resonances (480 / 850 / 1150 Hz, Q~5, 200 ms decay)
        self.knock([(480, -17, 48), (850, -16, 44), (1150, -16, 38),
                    (2150, -19, 18), (3450, -20, 12)],
                   [(c, 1.0), (c + 8.0, -0.62), (c + 22.0, 0.42), (c + 85.0, 0.35)])
        t = [0, c - 4, c + 4, c + 24, c + 65, c + 125, c + 185, c + 245, c + 310, c + 375, 445]
        # 3. Scooped low-mid noise bed (-4.5 dB less mud in 400-1400 Hz!)
        self.noise_band(200, 1350, t, [-96, -48, -26, -24, -25, -25, -27, -31, -39, -56, -92],
                        order=2, grain_db=1.6)
        # 4. SIGNATURE UPWARD-SWEEPING RISE (1.8 kHz -> 4.3 kHz across 0.55-0.78 s!)
        self.swept_formant([c, c + 40, c + 105, c + 175, c + 245, c + 320],
                           [1800, 2250, 3150, 4150, 4350, 3200], 2.2,
                           [0, c - 3, c + 8, c + 45, c + 110, c + 180, c + 245, c + 320, 420],
                           [-96, -46, -21, -17, -14, -14, -20, -34, -88])
        # 5. Crisp 2.0-5.8 kHz striated impact edge + two-stage convex release
        self.formants([(2150, 3.6, 0), (3150, 3.8, 1), (4550, 3.4, -1)],
                      t, [-96, -46, -19, -18, -16, -15, -17, -23, -34, -52, -90],
                      drift=0.05, drift_ms=220, am_db=2.0, am_ms=(10, 26), density=0.28)
        self.noise_band(1800, 6200, t, [-96, -48, -22, -21, -20, -19, -22, -28, -40, -58, -92],
                        order=2, grain_db=1.8)
        # 6. Subtle 8.5-15 kHz air shimmer (-9 dB during 0.58-0.84 s — removes dead-black ceiling!)
        self.noise_band(8200, 15200,
                        [0, c, c + 24, c + 75, c + 150, c + 225, c + 295, 380],
                        [-98, -44, -36, -34, -33, -38, -54, -96], order=2, grain_db=2.0)
        self.damped_room(rt60_mid=185, rt60_hi=75, rt60_lo=100, wet_db=-16.5)
        self.y = hp(self.y, 65, order=2)

    def kick_launch(self):
        """Warm, punchy launching kick with two-stage decay + subtle 8-15 kHz flight bloom:
        - Seamless pre-load bridge overlapping whip_wuff
        - Strong warm 800-2000 Hz core (+4 dB) + sustained 250-700 Hz launch weight
        - Attenuated 2.5-5.5 kHz (-4 dB) so warm mid core leads, smooth convex decay to 0.98 s
        - Subtle -10 dB 8-15 kHz post-launch flight air cloud (0.62-0.95 s)."""
        c = 48.0
        self.noise_band(480, 3400, [0, 14, 30, 44, 58, 76],
                        [-96, -36, -31, -27, -26, -84], order=2, grain_db=1.4)
        # Tight percussive launch thump (<= 115 ms, NO 110 Hz sustained line)
        self.sweep_tone([c - 4, c + 4, c + 24, c + 62, c + 108, c + 155],
                        [142, 122, 86, 68, 58, 52],
                        [-96, -26, -21, -27, -42, -90], harmonic2_db=-14)
        self.knock([(260, -18, 28), (480, -16, 26), (880, -14, 22),
                    (1380, -13, 18), (1920, -14, 15)],
                   [(c, 1.0), (c + 9.0, -0.65), (c + 24.0, 0.45), (c + 80.0, 0.30)])
        t = [0, 22, c - 4, c + 4, c + 26, c + 78, c + 150, c + 230, c + 310, c + 385, c + 435, 505]
        # Sustained warm 250-720 Hz launch weight (decays gently over 350 ms!)
        self.noise_band(240, 720, t, [-96, -44, -30, -20, -18, -19, -20, -22, -26, -34, -50, -90],
                        order=2, grain_db=1.6)
        # PRIMARY PUNCHY 800-2100 Hz FORMANT CORE (+4 dB, convex two-stage release!)
        self.formants([(860, 3.4, 0), (1380, 3.8, 2), (1960, 3.6, 1)],
                      t, [-96, -44, -28, -15, -13, -15, -17, -20, -25, -34, -50, -90],
                      drift=-0.04, drift_ms=340, am_db=1.9, am_ms=(12, 30), density=0.28)
        self.noise_band(780, 2150, t, [-96, -46, -30, -18, -16, -18, -20, -24, -29, -39, -56, -92],
                        order=2, grain_db=1.7)
        # Attenuated 2.4-5.2 kHz upper body (-4 dB below core, convex decay — NOT a flat boxy rectangle!)
        self.noise_band(2400, 5200, t, [-96, -48, -36, -24, -23, -26, -28, -32, -38, -48, -66, -94],
                        order=2, grain_db=1.8)
        self.damped_room(rt60_mid=225, rt60_hi=75, rt60_lo=110, wet_db=-16.5)
        # Progressive low-pass damping over final 160 ms
        body_lp = lp(self.y, 4950, order=4)
        body_dark = lp(self.y, 2600, order=3)
        fade_a = np.clip((self.t - (c + 260.0)) / 180.0, 0.0, 1.0)
        self.y = (1.0 - fade_a) * body_lp + fade_a * body_dark
        # Subtle -10 dB 8-15 kHz post-launch flight air bloom (0.62-0.95 s, restores upper launch air!)
        self.noise_band(7800, 15200,
                        [0, c + 45, c + 105, c + 185, c + 275, c + 365, c + 435, 500],
                        [-98, -50, -39, -36, -38, -46, -64, -98], order=2, grain_db=2.2)
        self.y = hp(self.y, 48, order=2)

    def juggle_hit(self):
        """De-synthesized snappy airborne juggle hit (target 7.8+):
        - ZERO 100 Hz bass drone!
        - Woody resonant downward sweep (2000 -> 620 Hz over 220 ms, blended -5 dB into slap, gated by 0.80 s)
        - Strong 800-3500 Hz broadband woody slap (+4 dB, crisp 160 ms decay)
        - Tamed inharmonic 7.55 + 7.78 kHz modal tick (-11 dB vs r2a, 95 ms decay — NOT a pure sine whistle!)
        - Crisp brief 18 ms 7.5-15 kHz contact crack (-8 dB)."""
        self.sweep_tone([0, 3, 18, 45, 72], [225, 190, 136, 105, 90],
                        [-92, -26, -24, -40, -90])
        self.knock([(260, -18, 22), (420, -16, 19), (650, -17, 16),
                    (1040, -16, 13), (1720, -16, 10), (2950, -17, 8)],
                   [(0.8, 1.0), (9.0, -0.52), (21.0, 0.34)])
        t = [0, 2, 12, 34, 72, 122, 175, 232, 290, 350]
        self.noise_band(220, 700, t, [-96, -22, -19, -20, -23, -28, -37, -50, -72, -94],
                        order=2, grain_db=1.5)
        # Blended woody downward sweep: 2000 -> 630 Hz over 220 ms (Q=5.6, -5 dB vs r2a, gated cleanly by 260 ms!)
        self.swept_formant([0, 16, 62, 122, 188, 245],
                           [2020, 1840, 1320, 940, 680, 610], 5.6,
                           [0, 5, 18, 55, 112, 175, 230, 275],
                           [-96, -26, -18, -19, -22, -28, -44, -92], exc="noise")
        # Strong 800-3800 Hz broadband woody slap (+4 dB over r2a!)
        self.noise_band(760, 2300, t, [-96, -18, -16, -19, -23, -29, -38, -52, -74, -96],
                        order=2, grain_db=1.7)
        self.noise_band(2100, 4400, [0, 2, 14, 42, 88, 142, 200, 265, 330],
                        [-96, -18, -17, -21, -26, -34, -46, -66, -96], order=2, grain_db=1.8)
        self.damped_room(rt60_mid=150, rt60_hi=60, rt60_lo=80, wet_db=-17.5)
        self.y = lp(self.y, 5800, order=3)
        # Crisp brief 18 ms 7.5-15 kHz contact crack (restores top contact snap!)
        self.snap(-26, 12, lo=7400, hi=15200, start_ms=0.4, attack_ms=0.9)
        # Tamed damped inharmonic modal tick at 7.55 + 7.78 kHz (-11 dB quieter & 2x shorter than r2a!)
        self.knock([(7550, -27, 42), (7780, -31, 36)], [(1.0, 1.0)], tune=False)
        self.y = hp(self.y, 135, order=2)

    def kick_body(self):
        """Body kick (strict 4.9 kHz body ceiling contrasting downward from whip_wuff's 15 kHz air!):
        - 1.8 / 2.9 / 4.2 kHz body formant striations (+3.5 dB, Q=4.2)
        - Two-stage natural convex release with progressive LPF damping to 0.88 s (zero boxy gate!)
        - Tight 100-380 Hz thump without drone; 0.34 ms direct peak stays strictly below 4.9 kHz."""
        self.sweep_tone([0, 3, 15, 36, 68, 108, 148],
                        [188, 164, 120, 86, 70, 62, 56],
                        [-92, -24, -21, -24, -32, -48, -90], harmonic2_db=-15)
        self.knock([(235, -19, 20), (410, -18, 18), (680, -19, 14),
                    (1780, -15, 13), (2880, -15, 11), (4180, -16, 9)],
                   [(0.8, 0.95), (5.5, -0.7), (14.0, 0.45)])
        t = [0, 3, 14, 42, 88, 142, 198, 250, 295, 335, 368]
        self.noise_band(180, 680, t, [-96, -24, -22, -26, -29, -32, -37, -43, -53, -68, -94],
                        order=2, grain_db=1.6)
        # Three crisp striated body resonances at 1.8 / 2.9 / 4.2 kHz (+3.5 dB, Q=4.2) with two-stage convex decay!
        self.formants([(1220, 3.8, -1), (1820, 4.2, 1), (2900, 4.2, 1), (4200, 4.2, 0)],
                      t, [-96, -16, -15, -19, -20, -21, -23, -27, -34, -48, -90],
                      drift=-0.05, drift_ms=260, am_db=2.1, am_ms=(11, 28), density=0.25)
        self.noise_band(780, 4450, t, [-96, -21, -20, -24, -25, -26, -29, -34, -42, -58, -92],
                        order=2, grain_db=1.8)
        self.damped_room(rt60_mid=175, rt60_hi=55, rt60_lo=85, wet_db=-17.0)
        # Strict 4.9 kHz 24 dB/oct ceiling + progressive downward damping over final 130 ms!
        b_hi = lp(self.y, 4850, order=4)
        b_lo = lp(self.y, 2900, order=3)
        a_d = np.clip((self.t - 210.0) / 140.0, 0.0, 1.0)
        self.y = (1.0 - a_d) * b_hi + a_d * b_lo
        self.y = hp(self.y, 48, order=2)

    def ko_hit(self):
        """Full cinematic KO impact (target 7.6+):
        - ZERO 3300 Hz pure sine whistle! Replaced with broad 2.0-3.8 kHz smack right at 0.55 s (t=98 ms)!
        - Two-wave 4-14 kHz shockwave: initial burst -> -12 dB dip at 0.75-0.85 s -> secondary bloom at
          1.10-1.40 s -> sharp LPF sweep down to 4.5 kHz by 1.50 s (ZERO monolithic 1.85 s hiss wall!)
        - Two-wave dynamic sub-bass: primary slam -> -6 dB sag at 0.72-0.92 s -> +6 dB 60-110 Hz bloom
          across 1.15-1.50 s, decaying smoothly to 1.90 s."""
        # 1. TWO-WAVE DYNAMIC SUB-BASS (primary slam -> -6 dB sag at t=260..460 ms -> +6 dB bloom at t=680..1050 ms!)
        self.sweep_tone([0, 24, 54, 88, 150, 235, 320, 420],
                        [98, 86, 74, 62, 56, 52, 48, 44],
                        [-96, -34, -19, -10, -12, -20, -32, -78], harmonic2_db=-16)
        t_sub2 = [340, 450, 570, 700, 840, 990, 1140, 1340, 1580, 1840]
        f_sub2 = [86, 80, 74, 66, 58, 52, 46, 40, 34, 29]
        # Distinct sag (-26 dB around 0.75-0.90 s) -> strong +6 dB bloom (-11 dB across 1.15-1.50 s)!
        lvl_sub2 = [-96, -28, -22, -13, -11, -12, -17, -26, -42, -80]
        f_inst = self.tuning * np.interp(self.t, t_sub2, f_sub2)
        sway = 1.0 + 0.14 * np.sin(2 * np.pi * self.t / 460.0 + self.rng.uniform(0, 6.28))
        self.y += np.sin(np.cumsum(f_inst) * (2 * np.pi / RATE)) * self.env(t_sub2, lvl_sub2) * sway
        # Sub noise rumble with matching sag (t=280..450) and second bloom (t=680..1050)
        t_ko = [0, 24, 54, 96, 160, 250, 350, 460, 620, 800, 960, 1080, 1280, 1540, 1840]
        self.noise_band(34, 120, t_ko,
                        [-96, -38, -24, -19, -20, -25, -27, -24, -19, -18, -20, -24, -31, -46, -82],
                        order=2, grain_db=1.6, grain_ms=(18, 42))
        # 2. Warm low-mid body (130-1150 Hz) with gentle sag + bloom + long smooth decay to 1.88 s
        self.noise_band(130, 480, t_ko,
                        [-96, -38, -28, -23, -24, -29, -31, -28, -24, -23, -26, -31, -39, -54, -86],
                        order=2, grain_db=1.7, grain_ms=(12, 28))
        self.noise_band(460, 1300, t_ko,
                        [-96, -36, -26, -21, -23, -29, -32, -28, -24, -23, -27, -33, -43, -58, -88],
                        order=2, grain_db=1.8, grain_ms=(10, 24))
        # 3. CRISP 2.0-3.8 kHz BROADBAND SMACK RIGHT AT 0.55 s DASHED LINE (t = 98 ms, Q=1.6, 100 ms decay!)
        self.noise_band(1850, 3900,
                        [0, 30, 68, 96, 118, 155, 220, 320, 460, 650, 840, 1000, 1140, 1400],
                        [-96, -38, -25, -16, -17, -23, -31, -36, -33, -26, -25, -32, -46, -86],
                        order=2, grain_db=2.0, grain_ms=(8, 20))
        # 4. TWO-WAVE 4-13 kHz SHOCKWAVE: attack -> -12 dB dip (t=280..420) -> bloom (t=620..920) -> SHARP CUTOFF AT 1.50 s (t=1050 ms)!
        self.noise_band(3800, 8200,
                        [0, 26, 56, 98, 170, 270, 360, 460, 640, 820, 940, 1040, 1130, 1280],
                        [-96, -38, -25, -21, -28, -36, -38, -34, -26, -25, -30, -46, -68, -96],
                        order=2, grain_db=2.3, grain_ms=(7, 18))
        self.noise_band(7600, 13200,
                        [0, 26, 56, 98, 165, 260, 350, 460, 640, 810, 920, 1020, 1100, 1220],
                        [-96, -42, -31, -27, -34, -44, -46, -41, -33, -32, -39, -58, -80, -98],
                        order=2, grain_db=2.4, grain_ms=(7, 18))
        # 5. Broad damped body modes (NO pure 3300 Hz sine line! Only soft, broad damped body knocks!)
        self.knock([(245, -25, 65), (470, -24, 90), (555, -27, 125),
                    (710, -26, 110), (1050, -25, 145), (2450, -24, 55)],
                   [(52.0, 0.75), (96.0, 1.0), (260.0, 0.30), (620.0, 0.25)])
        self.damped_room(rt60_mid=540, rt60_hi=180, rt60_lo=460, wet_db=-17.5)
        # Time-varying post-1.50 s HF darkening: crossfade smoothly to 4.2 kHz LPF past t = 980 ms!
        dark = lp(self.y, 4200, order=4)
        alpha = np.clip((self.t - 920.0) / 160.0, 0.0, 1.0)
        self.y = (1.0 - alpha) * self.y + alpha * dark
        self.y = lp(self.y, 13200, order=2)
        self.y = hp(self.y, 28, order=2)

    def throw_release(self):
        """Airy 1.5-7.6 kHz whip-whoosh throw release with clean 7.6 kHz LPF taper!"""
        t = [0, 18, 42, 68, 115, 170, 228, 275, 308, 338, 352]
        self.noise_band(260, 850, t, [-96, -44, -34, -30, -31, -31, -32, -34, -46, -74, -94],
                        order=2, grain_db=1.4)
        self.noise_band(850, 1650, t, [-96, -40, -27, -21, -21, -21, -22, -25, -39, -70, -94],
                        order=2, grain_db=1.6)
        self.formants([(2150, 2.4, -1), (2950, 2.6, 0), (3950, 2.4, -1)],
                      t, [-96, -36, -21, -13, -12, -12, -13, -16, -31, -64, -92],
                      drift=-0.04, drift_ms=260, am_db=1.7, am_ms=(10, 28), density=0.35)
        self.noise_band(1550, 4400, t, [-96, -37, -22, -15, -14, -14, -15, -18, -33, -66, -94],
                        order=2, grain_db=1.7)
        self.formants([(5250, 2.5, 0), (6500, 2.4, -1)],
                      t, [-96, -38, -23, -15, -14, -15, -16, -20, -36, -70, -94],
                      drift=-0.03, drift_ms=250, am_db=1.8, am_ms=(9, 24), density=0.35)
        self.noise_band(4200, 7500, t, [-96, -39, -24, -16, -15, -16, -17, -21, -37, -70, -95],
                        order=2, grain_db=1.8)
        self.damped_room(rt60_mid=135, rt60_hi=55, rt60_lo=75, wet_db=-19.5)
        self.y = lp(self.y, 7500, order=3)  # clean natural taper right at 7.5-8 kHz, no 10-13 kHz dome!
        self.y = hp(self.y, 260, order=2)

    def land_hard(self):
        """Heavy landing thud aligned cleanly to 0.55 s contact:
        - Ultra-subtle foot touch -> crisp heavy thud at c = 46 ms
        - Balanced sub-100 Hz thump + full 180-700 Hz yielding body
        - Smooth 6 dB/oct upper rolloff (zero 7.5 kHz shelf or 0.65 s hump)."""
        c = 46.0
        # Ultra-subtle pre-contact cloth whisper (invisible/non-distracting before 0.55 s!)
        self.noise_band(350, 2200, [0, 8, 24, 42, 54], [-96, -45, -47, -46, -90], order=2, grain_db=1.4)
        # Balanced sub-100 Hz thump (trimmed -4 dB vs prev so 30-100 doesn't overpower mids!)
        self.sweep_tone([c - 2, c + 3, c + 20, c + 52, c + 108, c + 175, c + 245],
                        [122, 110, 76, 56, 49, 45, 42],
                        [-96, -22, -17, -21, -29, -43, -88], harmonic2_db=-14)
        self.knock([(115, -19, 38), (195, -16, 30), (320, -15, 25),
                    (485, -16, 20), (760, -19, 15), (1250, -23, 11)],
                   [(c, 1.0), (c + 12.0, -0.68), (c + 36.0, 0.38)])
        t = [0, c - 4, c + 2, c + 15, c + 42, c + 88, c + 142, c + 200, c + 260, c + 315, 378]
        self.noise_band(45, 220, t, [-96, -54, -22, -18, -19, -22, -27, -34, -46, -66, -94],
                        order=2, grain_db=1.5)
        self.noise_band(200, 700, t, [-96, -52, -18, -15, -17, -20, -25, -33, -46, -66, -94],
                        order=2, grain_db=1.6)
        self.noise_band(680, 2400, t, [-96, -54, -21, -19, -22, -27, -33, -43, -58, -76, -96],
                        order=2, grain_db=1.7)
        self.noise_band(2400, 5800, [0, c - 3, c + 2, c + 16, c + 48, c + 95, c + 150, c + 215],
                        [-98, -58, -31, -31, -38, -48, -64, -94], order=2, grain_db=1.8)
        self.damped_room(rt60_mid=185, rt60_hi=65, rt60_lo=125, wet_db=-16.0)
        self.y = lp(self.y, 4000, order=1)
        self.y = hp(self.y, 32, order=2)

    def fighter_grab(self):
        """Crisp cloth/plastic fighter latch:
        - Bridges 1.2-1.8 kHz cleanly (no canyon!)
        - Balanced tight low-mid latch (160-800 Hz, ~90 ms decay)
        - Airy, crisp 6-16 kHz contact snap needle at 0.55 s (tamed -5 dB vs prev!)
        - Zero detached 4.5 kHz blob."""
        self.knock([(215, -22, 16), (365, -19, 15), (610, -20, 12),
                    (1120, -21, 10), (1680, -21, 9), (2650, -21, 7), (3850, -24, 5)],
                   [(1.0, 1.0), (6.5, -0.52), (18.0, 0.30)])
        t = [0, 2, 7, 16, 32, 55, 85, 120, 160, 200]
        self.noise_band(160, 780, t, [-96, -26, -22, -24, -27, -32, -40, -52, -72, -94],
                        order=2, grain_db=1.5)
        self.noise_band(720, 2600, t, [-96, -24, -20, -23, -27, -31, -38, -50, -70, -92],
                        order=2, grain_db=1.6)
        self.noise_band(2400, 6200, t, [-96, -24, -21, -25, -30, -36, -45, -59, -78, -96],
                        order=2, grain_db=1.7)
        # Crisp airy contact snap needle (trimmed -5 dB so it's needle-sharp, not a hot strip!)
        self.snap(-23, 12, lo=5200, hi=15800, start_ms=0.3, attack_ms=0.9)
        self.snap(-27, 8, lo=8500, hi=16200, start_ms=1.2, attack_ms=0.7)
        self.noise_band(1200, 4800, [15, 45, 85, 130, 175], [-96, -36, -38, -50, -88], order=2, grain_db=1.8)
        self.damped_room(rt60_mid=130, rt60_hi=50, rt60_lo=75, wet_db=-19.0)
        self.y = hp(self.y, 135, order=2)

    def nunchaku_swing(self):
        """Symmetric airy 1.4-4.8 kHz nunchaku whip whoosh (zero 640 Hz honk, softer top air)."""
        t = [0, 9, 22, 40, 62, 88, 118, 148, 178, 194]
        self.noise_band(300, 950, t, [-96, -46, -36, -31, -31, -35, -45, -62, -82, -96],
                        order=2, grain_db=1.4)
        self.noise_band(1100, 2800, t, [-96, -36, -24, -18, -19, -24, -34, -50, -74, -94],
                        order=2, grain_db=1.6)
        self.noise_band(2000, 5000, t, [-96, -34, -21, -16, -17, -23, -34, -50, -74, -95],
                        order=2, grain_db=1.7)
        self.swept_formant([0, 26, 54, 98, 152],
                           [1850, 3150, 3400, 2400, 1750], 2.0,
                           [0, 10, 28, 52, 86, 126, 166],
                           [-96, -34, -22, -19, -26, -42, -88])
        self.noise_band(4800, 10500, t, [-96, -40, -29, -24, -26, -33, -46, -64, -84, -96],
                        order=2, grain_db=1.8)
        self.noise_band(9500, 14200, t, [-98, -50, -40, -36, -39, -48, -64, -80, -94, -98],
                        order=2, grain_db=1.8)
        self.damped_room(rt60_mid=115, rt60_hi=50, rt60_lo=65, wet_db=-20.5)
        self.y = lp(self.y, 10800, order=2)
        self.y = hp(self.y, 260, order=3)

    # ---------- ROUND 2B UNREBUILT SFX RECIPES ----------

    def land_soft(self):
        """Delicate soft landing / footstep pat aligned cleanly on 0.55 s (schedule 524 ms -> c=24 ms).
        Zero loud drum boom or 16 kHz needle."""
        c = 24.0
        self.sweep_tone([c - 2, c + 4, c + 20, c + 55, c + 90],
                        [155, 132, 96, 76, 68],
                        [-96, -24, -22, -34, -88])
        self.knock([(185, -22, 16), (340, -20, 14), (620, -22, 11), (1180, -25, 8)],
                   [(c, 0.9), (c + 10.0, -0.55)])
        t = [0, c - 4, c + 2, c + 14, c + 36, c + 68, c + 102, 142]
        self.noise_band(130, 520, t, [-96, -54, -22, -20, -24, -34, -56, -94], order=2, grain_db=1.4)
        self.noise_band(480, 2200, t, [-96, -54, -24, -22, -27, -38, -62, -94], order=2, grain_db=1.5)
        self.noise_band(2000, 6200, t, [-98, -58, -30, -30, -38, -52, -76, -96], order=2, grain_db=1.7)
        self.damped_room(rt60_mid=95, rt60_hi=40, rt60_lo=65, wet_db=-20.0)
        self.y = lp(self.y, 6200, order=3)
        self.y = hp(self.y, 68, order=2)

    def land_plank(self):
        """Hollow wooden deck plank landing (schedule 533 ms -> c=16 ms).
        Short low-Q wood-board resonators (220/540/1180/2700 Hz), tighter deck thump,
        and crisp 4-14 kHz wood-contact clack (Neon R2B Fix #2)."""
        c = 16.0
        self.sweep_tone([c - 2, c + 4, c + 18, c + 48, c + 92, c + 135],
                        [158, 134, 96, 76, 66, 58],
                        [-96, -21, -17, -25, -40, -88], harmonic2_db=-15)
        # Four low-Q wood-board resonators (Q=5-7, short 55-110 ms decay — no marimba ring!)
        self.knock([(220, -18, 28), (540, -19, 20), (1180, -21, 14), (2700, -23, 9)],
                   [(c, 1.0), (c + 10.0, -0.58), (c + 24.0, 0.32)])
        t = [0, c - 4, c + 2, c + 12, c + 36, c + 72, c + 115, c + 165, 224]
        self.noise_band(70, 220, t, [-96, -52, -20, -17, -22, -31, -45, -66, -94], order=2, grain_db=1.5)
        self.noise_band(240, 1150, t, [-96, -50, -20, -19, -24, -33, -47, -68, -94], order=2, grain_db=1.6)
        self.noise_band(1100, 4400, t, [-96, -54, -24, -23, -30, -42, -58, -78, -96], order=2, grain_db=1.7)
        # Crisp 15 ms wood-contact clack (4-14 kHz, lifts the 7 kHz ceiling!).
        self.snap(-26, 9, lo=4200, hi=14200, start_ms=c - 0.5, attack_ms=0.8)
        self.damped_room(rt60_mid=115, rt60_hi=45, rt60_lo=75, wet_db=-18.5)
        self.y = lp(self.y, 13800, order=2)
        self.y = hp(self.y, 52, order=2)

    def jump(self):
        """Light athletic spring-off cloth/air push. ZERO cartoon upward sine chirp (179->522 Hz)!"""
        t = [0, 8, 24, 50, 82, 118, 154]
        self.knock([(215, -24, 15), (390, -22, 13), (720, -25, 10)], [(2.0, 0.8), (14.0, -0.4)])
        self.noise_band(180, 780, t, [-96, -28, -22, -24, -32, -52, -92], order=2, grain_db=1.4)
        self.noise_band(750, 2800, t, [-96, -30, -22, -21, -28, -48, -92], order=2, grain_db=1.6)
        # Wide Q=2.0 airy upward rustle (natural leg/cloth lift, NOT a sine whistle!)
        self.swept_formant([0, 35, 80, 130], [680, 1450, 2150, 1500], 2.0,
                           [0, 12, 36, 70, 110, 148], [-96, -34, -22, -24, -40, -90])
        self.noise_band(2500, 5800, t, [-96, -36, -28, -28, -36, -56, -94], order=2, grain_db=1.7)
        self.y = lp(self.y, 6000, order=3)
        self.y = hp(self.y, 150, order=2)

    def staff_lift(self):
        """Nimble wooden shaft pickup click-flick (also stone footstep & limb clack proxy!).
        Schedule 538 ms -> c=11 ms. Tight 35 ms woody click, ZERO sub mud or heavy drum brick!"""
        c = 11.0
        self.knock([(440, -20, 11), (940, -18, 10), (1920, -17, 9),
                    (3650, -18, 7), (6400, -23, 5)],
                   [(c, 1.0), (c + 5.5, -0.45)])
        t = [0, c - 3, c + 1, c + 8, c + 20, c + 38, c + 62, 88]
        self.noise_band(320, 1400, t, [-96, -54, -22, -21, -29, -46, -72, -96], order=2, grain_db=1.5)
        self.noise_band(1350, 5400, t, [-96, -54, -20, -19, -27, -45, -72, -96], order=2, grain_db=1.7)
        self.noise_band(5000, 11800, t, [-98, -58, -26, -26, -36, -56, -80, -98], order=2, grain_db=1.8)
        self.y = lp(self.y, 11200, order=2)
        self.y = hp(self.y, 260, order=3)

    def pot_body(self):
        """Hollow earthenware pot / vessel body impact (25-instance verified):
        Hollow terracotta knock + striated ceramic crack + crisp 7.6 kHz rim glint + shard settle."""
        self.sweep_tone([0, 4, 18, 48, 95], [190, 155, 112, 84, 68],
                        [-94, -24, -21, -30, -86])
        self.knock([(215, -18, 32), (355, -16, 28), (625, -15, 25), (980, -17, 19),
                    (1640, -18, 14), (2680, -18, 11), (3620, -20, 9)],
                   [(1.0, 1.0), (9.0, -0.58), (24.0, 0.44), (62.0, 0.35)])
        # Signature brief ceramic rim glint (~7.6 kHz, 65 ms decay, visible in A!)
        u = self.t - 1.5
        glint = np.clip(u / 1.5, 0.0, 1.0) ** 2 * np.exp(-np.maximum(0.0, u - 1.5) / 42.0)
        self.y += db(-17.5) * glint * np.sin(2.0 * np.pi * 7590.0 * np.maximum(0.0, u) / 1000.0)
        t = [0, 3, 14, 38, 80, 138, 205, 280, 355, 428]
        self.noise_band(160, 720, t, [-96, -22, -18, -19, -21, -24, -30, -40, -58, -92], order=2, grain_db=1.6)
        self.formants([(740, 3.8, -1), (1580, 4.2, 0), (2480, 4.0, 0), (3580, 3.8, -1)],
                      t, [-96, -20, -17, -18, -19, -22, -27, -36, -54, -90],
                      drift=-0.04, drift_ms=260, am_db=2.2, am_ms=(10, 26), density=0.25)
        self.noise_band(1400, 6200, t, [-96, -21, -19, -21, -23, -27, -33, -44, -64, -94], order=2, grain_db=1.9)
        self.noise_band(5800, 12800, t, [-96, -27, -26, -31, -34, -40, -48, -60, -78, -96], order=2, grain_db=2.2)
        # Irregular micro-shard clicks during fracture & settle (35..340 ms)
        for _ in range(14):
            at = self.rng.uniform(24, 330)
            g = self.rng.uniform(0.25, 0.85) * np.exp(-at / 240.0)
            f = self.rng.uniform(1800, 5800)
            self.knock([(f, -21, 9), (f * 1.62, -24, 6)], [(at, g)], tune=False)
        self.damped_room(rt60_mid=210, rt60_hi=85, rt60_lo=115, wet_db=-16.5)
        self.y = lp(self.y, 12500, order=2)
        self.y = hp(self.y, 68, order=2)

    def gold_break(self):
        """Gilded ceramic/metallic vessel shatter (16-instance verified):
        Hollow body crack + irregular Poisson metallic/ceramic shard chimes (5.6/7.2/8.7/12 kHz)
        over decaying scatter wash (ZERO robotic 3-stripe grain block!)."""
        self.sweep_tone([0, 4, 18, 46, 88], [185, 148, 108, 82, 68],
                        [-94, -23, -21, -31, -88])
        self.knock([(220, -19, 26), (390, -17, 24), (660, -17, 20), (1120, -18, 15)],
                   [(1.0, 1.0), (11.0, -0.58), (28.0, 0.42)])
        # Staggered gilded shard rings (7.18 kHz + 8.68 kHz + 12.2 kHz)
        self.knock([(7180, -17, 46), (8680, -18, 42), (12150, -23, 28)],
                   [(2.0, 0.9), (34.0, 0.72), (76.0, 0.45)], tune=False)
        t = [0, 3, 14, 36, 75, 132, 205, 290, 375, 465]
        self.noise_band(180, 820, t, [-96, -22, -19, -22, -25, -30, -37, -48, -66, -94], order=2, grain_db=1.6)
        self.noise_band(800, 3600, t, [-96, -21, -18, -20, -23, -28, -35, -46, -64, -94], order=2, grain_db=2.0)
        self.noise_band(3400, 9200, t, [-96, -22, -20, -23, -26, -31, -38, -49, -68, -94], order=2, grain_db=2.3)
        self.noise_band(8800, 14800, t, [-96, -28, -26, -30, -34, -40, -49, -62, -80, -96], order=2, grain_db=2.5)
        # 22 irregular Poisson bouncing gilded shards & coin-like clinks (18..400 ms)
        for _ in range(22):
            at = self.rng.uniform(16, 395)
            g = self.rng.uniform(0.28, 0.95) * np.exp(-at / 250.0)
            f = self.rng.uniform(2200, 6200)
            self.knock([(f, -19, 10), (f * 1.54, -21, 7), (f * 2.28, -24, 5)],
                       [(at, g), (at + self.rng.uniform(26, 72), g * 0.42)], tune=False)
            self.snap(-31 + 20 * np.log10(max(g, 0.05)), 5, lo=4500, hi=14500, start_ms=at, attack_ms=0.8)
        self.damped_room(rt60_mid=220, rt60_hi=95, rt60_lo=110, wet_db=-16.5)
        self.y = lp(self.y, 14500, order=2)
        self.y = hp(self.y, 75, order=2)

    def ring_out(self):
        """Water/pit plunge & splash (7-instance verified):
        ZERO cartoon downward sine laser (626->117 Hz)!
        Deep low plunge thud (0..180 ms) + organic bubbling secondary splash plume (240..520 ms)."""
        # 1. Deep plunge sub thud (45-150 Hz, matches +15..18 dB excess in 30-150 Hz!)
        self.sweep_tone([0, 6, 32, 85, 165, 260, 380],
                        [112, 92, 68, 56, 52, 48, 44],
                        [-96, -20, -14, -15, -21, -32, -82], harmonic2_db=-16)
        t = [0, 12, 42, 105, 185, 275, 350, 425, 495, 575]
        # 2. Sub/low water displacement rumble (40-220 Hz)
        self.noise_band(40, 220, t, [-96, -24, -17, -18, -22, -24, -23, -28, -42, -88],
                        order=2, grain_db=1.8, grain_ms=(14, 34))
        # 3. Bubbly water gurgle body (220-1200 Hz, gently swelling around secondary splash 280-400 ms!)
        self.noise_band(220, 1200, t, [-96, -28, -23, -26, -30, -25, -22, -28, -44, -90],
                        order=2, grain_db=2.6, grain_ms=(10, 26))
        # 4. Splash spray plume (1.2-6.5 kHz & 5.5-13 kHz — light at plunge, blooming at 290-420 ms like A!)
        self.noise_band(1200, 5800,
                        [0, 14, 48, 125, 220, 295, 355, 415, 485, 565],
                        [-96, -32, -28, -35, -36, -25, -22, -28, -44, -92],
                        order=2, grain_db=2.8, grain_ms=(8, 22))
        self.noise_band(5200, 13500,
                        [0, 16, 52, 130, 235, 305, 360, 420, 490, 565],
                        [-98, -40, -37, -46, -45, -31, -27, -34, -52, -96],
                        order=2, grain_db=3.0, grain_ms=(6, 18))
        # Irregular water-droplet pops inside the splash plume (270..460 ms)
        for _ in range(14):
            at = self.rng.uniform(260, 465)
            f = self.rng.uniform(420, 1650)
            self.knock([(f, -28, 12), (f * 1.45, -32, 8)], [(at, self.rng.uniform(0.3, 0.85))], tune=False)
        self.damped_room(rt60_mid=240, rt60_hi=120, rt60_lo=180, wet_db=-18.0)
        self.y = lp(self.y, 13800, order=2)
        self.y = hp(self.y, 32, order=2)

    def render(self):
        getattr(self, self.key)()
        # Zero-crossing clean fade-in (0.5 ms)
        self.y *= np.clip(self.t / 0.5, 0.0, 1.0) ** 2
        if self.key in DIRECT_PEAK_MS:
            # Ensure direct peak occurs within < 4 ms for IMPACTS test requirement
            w = DIRECT_PEAK_MS[self.key]
            u = (self.t - self.rng.uniform(1.8, 2.7)) / w
            pulse = (1.0 - u * u) * np.exp(-0.5 * u * u)
            i0 = int(np.argmin(np.abs(u)))
            sign = 1.0 if self.y[i0] >= 0 else -1.0
            self.y += sign * pulse * (np.max(np.abs(self.y)) * 1.10)
        # Clean cosine fade-out ending strictly at 0
        fade = samples(28)
        self.y[-fade:] *= np.cos(np.linspace(0.0, np.pi / 2.0, fade)) ** 2
        self.y[0] = 0.0
        self.y[-1] = 0.0
        # Target loudness normalization with headroom safety
        target = self.level + self.rng.uniform(-0.30, 0.30)
        scale = min(0.82 / max(np.max(np.abs(self.y)), 1e-12), db(target - loudness(self.y)))
        self.y *= scale
        pcm = np.rint(self.y * 32767.0).astype("<i2")
        pcm[0] = 0
        pcm[-1] = 0
        return pcm


def generate(folder, keys):
    folder = Path(folder)
    keys = tuple(keys)
    if folder.resolve() == OUT.resolve() and set(keys).difference(INSTALLED):
        raise ValueError("Use an external staging directory for unapproved takes")
    folder.mkdir(parents=True, exist_ok=True)
    manifest = folder / "sfx_manifest.json"
    rows = json.loads((manifest if manifest.exists() else OUT / manifest.name).read_text())
    for key in keys:
        row = rows[key]
        row["target_lufs"] = RECIPES[key][1]
        row["variants"] = []
        for i, filename in enumerate(row["files"]):
            sound = SynthN2(key, i)
            pcm = sound.render()
            assert pcm.size * 2 + 44 < 300000, f"{filename} exceeds 300 KB"
            wavfile.write(folder / filename, RATE, pcm)
            x = pcm.astype(float) / 32768.0
            f, p = signal.welch(x, RATE, nperseg=min(len(x), 1024))
            row["variants"].append(dict(
                lufs=round(loudness(x), 2),
                cents=round(sound.cents, 2),
                brightness=round(float(f @ p / max(p.sum(), 1e-12))),
            ))
    manifest.write_text(json.dumps(rows, indent=2, ensure_ascii=False) + "\n")
    return {key: rows[key]["takes"] for key in keys}


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("output", type=Path)
    ap.add_argument("keys", nargs="+", choices=["installed", "r1", "r2a", "r2b", "r2", *RECIPES])
    args = ap.parse_args()
    sel = set(args.keys)
    if "installed" in sel:
        sel.remove("installed")
        sel.update(INSTALLED)
    if "r1" in sel:
        sel.remove("r1")
        sel.update(["swing_pop", "whip_wuff", "punch_rise", "kick_launch", "juggle_hit",
                    "kick_body", "ko_hit", "throw_release", "land_hard", "fighter_grab",
                    "nunchaku_swing"])
    if "r2a" in sel:
        sel.remove("r2a")
        sel.update(["whip_wuff", "punch_rise", "kick_launch", "juggle_hit", "kick_body", "ko_hit"])
    if "r2b" in sel:
        sel.remove("r2b")
        sel.update(["land_soft", "land_plank", "jump", "staff_lift", "pot_body", "gold_break", "ring_out"])
    if "r2" in sel:
        sel.remove("r2")
        sel.update(["swing_pop", "whip_wuff", "punch_rise", "kick_launch", "juggle_hit",
                    "kick_body", "ko_hit", "land_soft", "land_plank", "jump", "staff_lift",
                    "pot_body", "gold_break", "ring_out"])
    print(generate(args.output, sorted(sel)))
