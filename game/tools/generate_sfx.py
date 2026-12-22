#!/usr/bin/env python3
"""Procedural foley & SFX synthesizer for Plastic Dojo.

Synthesizes 23 crisp 16-bit 44.1 kHz mono WAV files into game/assets/audio/
using numpy, scipy.signal, and Python's wave module.

Sonic aesthetic: hollow glossy ABS plastic action figures clacking in a lively
wooden martial-arts dojo, inspired by Plastic Dojo: Plastic Dojo.
NEVER touches music tracks (dojo_match.wav, dojo_menu.wav) or voice_*.wav.
"""

from __future__ import annotations

import math
import os
import wave

import numpy as np
from scipy import signal

SAMPLE_RATE = 44100
TWO_PI = 2.0 * math.pi
NYQUIST = SAMPLE_RATE * 0.5


def _sos_filter(x: np.ndarray, btype: str, cutoff: float | tuple[float, float], order: int = 2) -> np.ndarray:
    if isinstance(cutoff, tuple):
        lo = max(20.0, min(cutoff[0], NYQUIST - 200.0))
        hi = max(lo + 40.0, min(cutoff[1], NYQUIST - 100.0))
        wn = (lo / NYQUIST, hi / NYQUIST)
    else:
        wn = max(20.0, min(cutoff, NYQUIST - 100.0)) / NYQUIST
    sos = signal.butter(order, wn, btype=btype, output="sos")
    return signal.sosfilt(sos, x)


def lowpass(x: np.ndarray, cutoff_hz: float, order: int = 2) -> np.ndarray:
    return _sos_filter(x, "lowpass", cutoff_hz, order=order)


def highpass(x: np.ndarray, cutoff_hz: float, order: int = 2) -> np.ndarray:
    return _sos_filter(x, "highpass", cutoff_hz, order=order)


def bandpass(x: np.ndarray, lo_hz: float, hi_hz: float, order: int = 2) -> np.ndarray:
    return _sos_filter(x, "bandpass", (lo_hz, hi_hz), order=order)


def resonant_peak(x: np.ndarray, center_hz: float, q: float = 8.0) -> np.ndarray:
    w0 = max(30.0, min(center_hz, NYQUIST - 150.0)) / NYQUIST
    b, a = signal.iirpeak(w0, Q=max(q, 0.7))
    return signal.lfilter(b, a, x)


def make_noise(n: int, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    return rng.uniform(-1.0, 1.0, size=n)


def swept_phase(freqs: np.ndarray) -> np.ndarray:
    return np.cumsum(TWO_PI * freqs / SAMPLE_RATE)


def dojo_room(x: np.ndarray, wet: float = 0.14, tail_sec: float = 0.06) -> np.ndarray:
    """Short wooden-dojo early reflections for lively physical presence."""
    if wet <= 0.0:
        return x.copy()
    pad = int(SAMPLE_RATE * tail_sec)
    padded = np.pad(x, (0, pad))
    reflections = np.zeros_like(padded)
    # Prime-spaced hardwood floor / shoji wall early reflection taps (ms, gain).
    taps = [
        (6.7, 0.44),
        (11.3, -0.34),
        (17.9, 0.27),
        (26.3, -0.21),
        (37.1, 0.15),
        (49.7, -0.10),
    ]
    for delay_ms, gain in taps:
        d = int(delay_ms * 0.001 * SAMPLE_RATE)
        if 0 < d < len(padded):
            reflections[d:] += padded[:-d] * gain
    reflections = lowpass(reflections, 3600.0, order=2)
    return padded + wet * reflections


def abs_shell_hit(
    t: np.ndarray,
    onset: float,
    amp: float,
    pitch: float,
    noise: np.ndarray,
    hollow: float = 1.0,
    bright: float = 1.0,
) -> np.ndarray:
    """Model a glossy hollow ABS action-figure shell knock."""
    dt = t - onset
    active = dt >= 0.0
    if not np.any(active):
        return np.zeros_like(t)
    d = np.where(active, dt, 0.0)
    mask = active.astype(np.float64)

    # Slight impact pitch compression droop characteristic of stiff hollow ABS.
    droop = 1.0 + 0.048 * np.exp(-d * 185.0)
    f_cavity = 690.0 * pitch * droop
    f_shell1 = 1520.0 * pitch * droop
    f_shell2 = 2780.0 * pitch
    f_edge = 4420.0 * pitch

    # Phase-integrated pitch droop starting at phase 0 right at onset.
    p_cavity = np.cumsum(TWO_PI * f_cavity * mask / SAMPLE_RATE)
    p_shell1 = np.cumsum(TWO_PI * f_shell1 * mask / SAMPLE_RATE)

    cavity = np.sin(p_cavity) * np.exp(-d * 56.0) * (0.78 * hollow)
    shell1 = np.sin(p_shell1) * np.exp(-d * 94.0) * 1.0
    shell2 = np.sin(TWO_PI * f_shell2 * d) * np.exp(-d * 138.0) * (0.58 * bright)
    edge = np.sin(TWO_PI * f_edge * d) * np.exp(-d * 205.0) * (0.32 * bright)
    click = noise * np.exp(-d * 195.0) * (0.55 * bright)
    # 1.2 ms crisp plastic contact impulse.
    impulse = np.exp(-d * 950.0) * np.sin(TWO_PI * 1950.0 * pitch * d) * 0.45

    return amp * mask * (cavity + shell1 + shell2 + edge + click + impulse)


def finalize(
    x: np.ndarray,
    target_peak: float = 0.88,
    fade_in_ms: float = 0.5,
    fade_out_ms: float = 8.0,
) -> np.ndarray:
    """Remove DC offset, apply smooth click-free edge fades, and normalize cleanly."""
    y = np.asarray(x, dtype=np.float64)
    y = highpass(y, 22.0, order=1)

    n = len(y)
    fi = min(int(SAMPLE_RATE * fade_in_ms * 0.001), n // 6)
    fo = min(int(SAMPLE_RATE * fade_out_ms * 0.001), n // 3)
    if fi > 1:
        y[:fi] *= 0.5 * (1.0 - np.cos(np.linspace(0.0, math.pi, fi)))
    if fo > 1:
        y[-fo:] *= 0.5 * (1.0 + np.cos(np.linspace(0.0, math.pi, fo)))

    peak = float(np.max(np.abs(y))) if n > 0 else 0.0
    if peak > 1e-6:
        y = y * (target_peak / peak)

    # Hard safety check: no NaN/Inf, strictly below clipping.
    if not np.all(np.isfinite(y)):
        raise ValueError("Synthesized waveform contains non-finite samples")
    y = np.clip(y, -0.94, 0.94)
    return y


def write_wav(path: str, samples: np.ndarray) -> tuple[float, float]:
    pcm = np.round(samples * 32767.0).astype("<i2")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        wf.writeframes(pcm.tobytes())
    norm = pcm.astype(np.float64) / 32768.0
    peak = float(np.max(np.abs(norm))) if len(norm) > 0 else 0.0
    rms = float(np.sqrt(np.mean(norm * norm))) if len(norm) > 0 else 0.0
    return peak, rms


# ---------------------------------------------------------------------------
# Individual SFX Synthesizers (23 cues)
# ---------------------------------------------------------------------------


def synth_foot_tap() -> np.ndarray:
    dur = 0.082
    n = int(SAMPLE_RATE * dur)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    click_n = bandpass(make_noise(n, 201), 1100.0, 5600.0)

    # Soft heel/toe lip pre-contact + hollow ABS sole tap on hardwood floor.
    lip = abs_shell_hit(t, 0.000, 0.42, 1.18, click_n, hollow=0.75, bright=0.85)
    sole = abs_shell_hit(t, 0.009, 0.92, 0.84, click_n, hollow=1.15, bright=0.75)

    dt_s = np.maximum(0.0, t - 0.009)
    mask_s = (t >= 0.009).astype(np.float64)
    wood_deck = mask_s * np.sin(TWO_PI * 215.0 * dt_s) * np.exp(-dt_s * 68.0) * 0.72

    mix = np.tanh((lip + sole + wood_deck) * 1.05)
    return finalize(dojo_room(mix, wet=0.09, tail_sec=0.025), target_peak=0.84, fade_in_ms=0.3, fade_out_ms=6.0)


def synth_punch() -> np.ndarray:
    dur = 0.165
    n = int(SAMPLE_RATE * dur)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    raw = make_noise(n, 202)
    slap_n = bandpass(raw, 480.0, 4200.0)
    clack_n = bandpass(make_noise(n, 203), 1600.0, 6800.0)

    # Punchy martial-arts body weight sweep.
    freq = 60.0 + 175.0 * np.exp(-t * 38.0)
    body = np.sin(swept_phase(freq)) * np.exp(-t * 21.0) * 1.15

    # Glossy hollow ABS fist-on-torso clack.
    shell = abs_shell_hit(t, 0.002, 0.85, 0.96, clack_n, hollow=1.1, bright=1.05)
    slap = slap_n * np.exp(-t * 44.0) * 0.85

    mix = np.tanh((body + shell + slap) * 1.15)
    return finalize(dojo_room(mix, wet=0.13, tail_sec=0.045), target_peak=0.89, fade_in_ms=0.3)


def synth_kick() -> np.ndarray:
    dur = 0.225
    n = int(SAMPLE_RATE * dur)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    raw = make_noise(n, 204)
    whip_n = bandpass(raw, 650.0, 3200.0)
    crunch_n = bandpass(make_noise(n, 205), 260.0, 3400.0)
    clack_n = bandpass(make_noise(n, 206), 1300.0, 5800.0)

    # Brief 14 ms cloth whip lead-in before impact.
    whip_env = np.exp(-((t - 0.008) / 0.007) ** 2) * 0.35
    whip = whip_n * whip_env

    # Impact at t = 0.012 s: deep torso thump + hollow ABS shell crunch.
    onset = 0.012
    d = np.maximum(0.0, t - onset)
    m = (t >= onset).astype(np.float64)
    freq = 44.0 + 148.0 * np.exp(-d * 27.0)
    thump = m * np.sin(swept_phase(freq * m)) * np.exp(-d * 14.5) * 1.35
    shell = abs_shell_hit(t, onset, 0.90, 0.74, clack_n, hollow=1.25, bright=0.95)
    crunch = m * crunch_n * np.exp(-d * 28.0) * 0.85

    mix = np.tanh((whip + thump + shell + crunch) * 1.18)
    return finalize(dojo_room(mix, wet=0.15, tail_sec=0.055), target_peak=0.90, fade_in_ms=0.5)


def synth_block() -> np.ndarray:
    dur = 0.145
    n = int(SAMPLE_RATE * dur)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    clack_n = bandpass(make_noise(n, 207), 1100.0, 6200.0)

    # Tight glossy ABS forearm-to-forearm parry + micro-rebound knock.
    h1 = abs_shell_hit(t, 0.000, 1.00, 0.86, clack_n, hollow=1.1, bright=1.05)
    h2 = abs_shell_hit(t, 0.015, 0.48, 1.04, clack_n, hollow=0.9, bright=1.15)
    wood_ring = (
        np.sin(TWO_PI * 520.0 * t) * np.exp(-t * 48.0) * 0.55
        + np.sin(TWO_PI * 1190.0 * t) * np.exp(-t * 68.0) * 0.42
    )

    mix = np.tanh((h1 + h2 + wood_ring) * 1.1)
    return finalize(dojo_room(mix, wet=0.12, tail_sec=0.04), target_peak=0.88, fade_in_ms=0.3)


def synth_whoosh() -> np.ndarray:
    dur = 0.21
    n = int(SAMPLE_RATE * dur)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    u = t / dur
    raw = make_noise(n, 208)

    # Multi-band Doppler crossfade simulating crisp martial-arts gi cloth cutting air.
    band_lo = bandpass(raw, 240.0, 920.0, order=2)
    band_mid = bandpass(raw, 720.0, 2250.0, order=2)
    band_hi = bandpass(raw, 1750.0, 5200.0, order=2)

    w_lo = np.sin(math.pi * u) ** 1.4
    w_mid = np.exp(-((u - 0.42) / 0.24) ** 2)
    w_hi = np.exp(-((u - 0.36) / 0.16) ** 2) * (0.75 + 0.25 * np.sin(TWO_PI * 44.0 * t))

    air = band_lo * w_lo * 0.85 + band_mid * w_mid * 1.15 + band_hi * w_hi * 0.65
    # Subtle whistling air core.
    air_freq = 250.0 + 640.0 * np.sin(math.pi * np.clip(u * 1.08, 0.0, 1.0))
    whistle = np.sin(swept_phase(air_freq)) * (np.sin(math.pi * u) ** 1.8) * 0.14

    env = np.sin(math.pi * u) ** 1.15
    mix = (air + whistle) * env
    return finalize(dojo_room(mix, wet=0.08, tail_sec=0.03), target_peak=0.85, fade_in_ms=2.0, fade_out_ms=14.0)


def synth_plastic_clack() -> np.ndarray:
    dur = 0.175
    n = int(SAMPLE_RATE * dur)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    clack_n = bandpass(make_noise(n, 209), 1500.0, 7400.0)

    # Signature Plastic Dojo glossy hollow ABS action-figure multi-clack bounce.
    b1 = abs_shell_hit(t, 0.000, 1.00, 1.02, clack_n, hollow=1.22, bright=1.18)
    b2 = abs_shell_hit(t, 0.033, 0.56, 1.15, clack_n, hollow=1.10, bright=1.22)
    b3 = abs_shell_hit(t, 0.068, 0.26, 1.28, clack_n, hollow=0.95, bright=1.15)

    # Extra hollow toy cavity formant filter pass for unmistakable ABS gloss.
    raw_mix = b1 + b2 + b3
    cavity_glow = resonant_peak(raw_mix, 1640.0, q=5.5) * 0.22
    mix = np.tanh((raw_mix + cavity_glow) * 1.08)
    return finalize(dojo_room(mix, wet=0.13, tail_sec=0.045), target_peak=0.88, fade_in_ms=0.25)


def synth_pot_shatter() -> np.ndarray:
    dur = 0.50
    n = int(SAMPLE_RATE * dur)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    rng = np.random.default_rng(210)
    burst_n = bandpass(make_noise(n, 211), 1200.0, 8200.0)

    # Hollow glazed ceramic vessel pop + fracture crack.
    thud_f = 330.0 - 165.0 * np.minimum(t * 9.0, 1.0)
    vessel = (
        np.sin(swept_phase(thud_f)) * np.exp(-t * 34.0) * 0.95
        + np.sin(TWO_PI * 940.0 * t) * np.exp(-t * 78.0) * 0.50
    )
    fracture = burst_n * np.exp(-t * 17.5) * 0.72

    # 26 porcelain shards scattering & bouncing across the dojo floor.
    shards = np.zeros(n, dtype=np.float64)
    for idx in range(26):
        onset = float(rng.uniform(0.0, 0.24) ** 1.25)
        f1 = float(rng.uniform(2100.0, 6800.0))
        f2 = f1 * float(rng.uniform(1.36, 1.74))
        decay = float(rng.uniform(34.0, 88.0))
        amp = float(rng.uniform(0.18, 0.52)) * math.exp(-onset * 2.5)
        dt = t - onset
        m = (dt >= 0.0).astype(np.float64)
        d = np.where(dt >= 0.0, dt, 0.0)
        shards += m * amp * (
            np.sin(TWO_PI * f1 * d) * np.exp(-d * decay)
            + 0.55 * np.sin(TWO_PI * f2 * d) * np.exp(-d * decay * 1.28)
        )
        # Secondary floor clink bounce for lighter shards.
        if idx < 11:
            b_onset = onset + float(rng.uniform(0.045, 0.115))
            if b_onset < dur - 0.04:
                db = t - b_onset
                mb = (db >= 0.0).astype(np.float64)
                dd = np.where(db >= 0.0, db, 0.0)
                shards += mb * (amp * 0.42) * np.sin(TWO_PI * f1 * 1.06 * dd) * np.exp(-dd * decay * 1.35)

    mix = np.tanh((vessel + fracture + shards * 0.50) * 1.08)
    return finalize(dojo_room(mix, wet=0.16, tail_sec=0.06), target_peak=0.89, fade_in_ms=0.3)


def synth_crate_break() -> np.ndarray:
    dur = 0.42
    n = int(SAMPLE_RATE * dur)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    rng = np.random.default_rng(212)
    splinter_n = bandpass(make_noise(n, 213), 550.0, 5200.0)
    clatter_n = bandpass(make_noise(n, 214), 1100.0, 6200.0)

    # Hollow wooden box body thump.
    box = (
        np.sin(TWO_PI * 158.0 * t) * np.exp(-t * 22.0) * 0.90
        + np.sin(TWO_PI * 288.0 * t) * np.exp(-t * 32.0) * 0.62
        + splinter_n * np.exp(-t * 14.0) * 0.68
    )

    # Staggered bamboo & wooden plank snaps.
    snaps = [
        (0.000, 310.0, 1.00),
        (0.018, 540.0, 0.82),
        (0.041, 415.0, 0.72),
        (0.069, 760.0, 0.64),
        (0.102, 490.0, 0.52),
        (0.138, 890.0, 0.42),
        (0.178, 610.0, 0.30),
    ]
    wood = np.zeros(n, dtype=np.float64)
    for onset, freq, amp in snaps:
        dt = t - onset
        m = (dt >= 0.0).astype(np.float64)
        d = np.where(dt >= 0.0, dt, 0.0)
        # Bamboo/wood plank inharmonic modes (1.0, 2.24, 3.68).
        tone = (
            np.sin(TWO_PI * freq * d) * np.exp(-d * 42.0)
            + 0.55 * np.sin(TWO_PI * freq * 2.24 * d) * np.exp(-d * 64.0)
            + 0.28 * np.sin(TWO_PI * freq * 3.68 * d) * np.exp(-d * 95.0)
            + 0.32 * splinter_n * np.exp(-d * 78.0)
        )
        wood += m * amp * tone

    # Settling wooden clatter ticks in tail.
    for _ in range(5):
        onset = float(rng.uniform(0.19, 0.32))
        pitch = float(rng.uniform(0.65, 1.05))
        wood += abs_shell_hit(t, onset, 0.24, pitch, clatter_n, hollow=0.85, bright=0.65)

    mix = np.tanh((box * 0.72 + wood * 0.70) * 1.05)
    return finalize(dojo_room(mix, wet=0.15, tail_sec=0.055), target_peak=0.89, fade_in_ms=0.3)


def synth_chi_charge() -> np.ndarray:
    dur = 0.45
    n = int(SAMPLE_RATE * dur)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    u = t / dur
    spark_n = bandpass(make_noise(n, 215), 2200.0, 7600.0)

    freq = 196.0 + 364.0 * (u ** 1.35)
    ph = swept_phase(freq)
    ph_det = swept_phase(freq * 1.006)
    hum = (
        0.55 * np.sin(ph)
        + 0.30 * np.sin(ph_det)
        + 0.42 * np.sin(ph * 1.5)
        + 0.28 * np.sin(ph * 2.0)
        + 0.14 * np.sin(ph * 3.0)
    )
    crackle = spark_n * (0.18 + 0.22 * np.sin(TWO_PI * 36.0 * t) * np.sin(TWO_PI * 11.0 * t))
    env = np.minimum(1.0, u * 5.2) * (1.0 - 0.12 * u) * np.exp(-np.maximum(0.0, u - 0.80) * 14.0)

    mix = np.tanh((hum * 0.62 + crackle) * env * 1.15)
    return finalize(dojo_room(mix, wet=0.16, tail_sec=0.055), target_peak=0.86, fade_in_ms=2.0)


def synth_lightning_throw() -> np.ndarray:
    dur = 0.30
    n = int(SAMPLE_RATE * dur)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    sizzle_n = bandpass(make_noise(n, 216), 1700.0, 8600.0)
    snap_n = bandpass(make_noise(n, 217), 900.0, 5200.0)

    # High-voltage snap + FM descending arc bolt.
    base_f = 240.0 + 2500.0 * np.exp(-t * 23.0)
    fm = 190.0 * np.sin(TWO_PI * 165.0 * t) * np.exp(-t * 14.0)
    zap = np.sin(swept_phase(base_f + fm)) * np.exp(-t * 11.5)
    snap = snap_n * np.exp(-t * 85.0) * 0.95
    corona = sizzle_n * np.exp(-t * 15.5) * (0.55 + 0.45 * np.sin(TWO_PI * 68.0 * t))

    mix = np.tanh((zap * 0.82 + snap + corona * 0.72) * 1.2)
    return finalize(dojo_room(mix, wet=0.14, tail_sec=0.045), target_peak=0.89, fade_in_ms=0.25)


def synth_lightning_boom() -> np.ndarray:
    dur = 0.60
    n = int(SAMPLE_RATE * dur)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    raw = make_noise(n, 218)
    rumble = lowpass(raw, 390.0, order=2)
    crack = bandpass(raw, 900.0, 5200.0, order=2)
    sizzle = highpass(raw, 2300.0, order=2)

    sub_f = 28.0 + 96.0 * np.exp(-t * 15.0)
    sub = np.sin(swept_phase(sub_f)) * np.exp(-t * 6.2) * 1.18
    boom = rumble * np.exp(-t * 7.2) * 1.45
    bolt = crack * np.exp(-t * 34.0) * 0.95
    elec = sizzle * np.exp(-t * 11.5) * (0.42 + 0.36 * np.sin(TWO_PI * 54.0 * t))

    mix = np.tanh((sub + boom + bolt + elec) * 1.2)
    return finalize(dojo_room(mix, wet=0.20, tail_sec=0.075), target_peak=0.90, fade_in_ms=0.3)


def synth_firefly_dash() -> np.ndarray:
    dur = 0.38
    n = int(SAMPLE_RATE * dur)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    u = t / dur
    jet_n = bandpass(make_noise(n, 219), 480.0, 4400.0)

    arc = np.sin(math.pi * np.minimum(1.0, u * 1.12))
    f1 = 520.0 + 960.0 * arc
    ph = swept_phase(f1)
    chime = (
        0.50 * np.sin(ph)
        + 0.30 * np.sin(ph * 1.5)
        + 0.22 * np.sin(ph * 2.0)
    )
    env = (np.sin(math.pi * u) ** 0.78) * np.exp(-t * 2.1)
    mix = np.tanh((chime * 0.72 + jet_n * 0.85) * env * 1.18)
    return finalize(dojo_room(mix, wet=0.16, tail_sec=0.05), target_peak=0.88, fade_in_ms=1.5)


def synth_slam_boom() -> np.ndarray:
    dur = 0.54
    n = int(SAMPLE_RATE * dur)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    raw = make_noise(n, 220)
    low_n = lowpass(raw, 350.0, order=2)
    mid_n = bandpass(raw, 420.0, 3200.0, order=2)
    clack_n = bandpass(make_noise(n, 221), 1400.0, 6400.0)

    sub_f = 25.0 + 88.0 * np.exp(-t * 17.5)
    sub = np.sin(swept_phase(sub_f)) * np.exp(-t * 6.8) * 1.32
    quake = low_n * np.exp(-t * 5.8) * 1.55
    crack = mid_n * np.exp(-t * 18.0) * 0.78

    # Scattering dojo floor & plastic rattle micro-impacts.
    rattle = np.zeros(n, dtype=np.float64)
    for onset, amp, pitch in [
        (0.026, 0.34, 0.78),
        (0.058, 0.26, 1.06),
        (0.095, 0.20, 0.92),
        (0.142, 0.14, 1.18),
    ]:
        rattle += abs_shell_hit(t, onset, amp, pitch, clack_n, hollow=1.0, bright=0.85)

    mix = np.tanh((sub + quake + crack + rattle) * 1.18)
    return finalize(dojo_room(mix, wet=0.18, tail_sec=0.065), target_peak=0.90, fade_in_ms=0.3)


def synth_meditate_chime() -> np.ndarray:
    dur = 0.88
    n = int(SAMPLE_RATE * dur)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE

    # Singing-bowl / dojo bell pentatonic chord with beating pairs.
    partials = [
        (523.25, 0.52, 2.3, 1.2),
        (659.25, 0.36, 2.8, 1.6),
        (783.99, 0.32, 3.2, 1.9),
        (1046.50, 0.26, 3.8, 2.3),
        (1567.98, 0.15, 4.9, 2.9),
    ]
    attack = 1.0 - np.exp(-t / 0.018)
    val = np.zeros(n, dtype=np.float64)
    for freq, amp, decay, detune in partials:
        pair = 0.58 * np.sin(TWO_PI * freq * t) + 0.42 * np.sin(TWO_PI * (freq + detune) * t)
        val += amp * pair * np.exp(-t * decay)

    mix = val * attack
    return finalize(dojo_room(mix, wet=0.18, tail_sec=0.07), target_peak=0.85, fade_in_ms=2.0, fade_out_ms=24.0)


def synth_gong(base_freq: float, dur: float, seed: int, wet: float = 0.22) -> np.ndarray:
    """Physically inspired resonant bronze dojo gong with nonlinear shimmer bloom."""
    n = int(SAMPLE_RATE * dur)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    raw = make_noise(n, seed)
    mallet_n = bandpass(raw, 70.0, 320.0, order=2)
    splash_n = bandpass(raw, 420.0, 5400.0, order=2)

    # Padded felt mallet strike + initial bronze splash.
    mallet = mallet_n * np.exp(-t * 28.0) * 0.90
    splash = splash_n * np.exp(-t * 14.0) * 0.48

    # Characteristic impact pitch-glide as bronze plate settles.
    glide = 1.0 + 0.024 * np.exp(-t * 14.0)

    # Core bronze plate partials (ratio, amp, decay, bloom_rate).
    core_partials = [
        (1.00, 1.00, 1.15, 0.0),
        (1.42, 0.72, 1.55, 0.0),
        (1.97, 0.58, 1.85, 0.0),
        (2.41, 0.44, 2.25, 4.2),
        (2.83, 0.40, 2.55, 3.6),
        (3.57, 0.32, 2.95, 3.2),
        (4.19, 0.26, 3.35, 2.9),
        (5.06, 0.22, 3.85, 2.7),
        (6.14, 0.17, 4.40, 2.4),
        (7.42, 0.13, 5.10, 2.2),
    ]
    ring = np.zeros(n, dtype=np.float64)
    for ratio, amp, decay, bloom in core_partials:
        f = base_freq * ratio * glide
        ph = swept_phase(f)
        # Paired micro-detuned mode produces authentic tam-tam beating.
        beat_hz = 1.6 + ratio * 0.42
        mode = 0.65 * np.sin(ph) + 0.35 * np.sin(ph + TWO_PI * beat_hz * t)
        env = np.exp(-t * decay)
        if bloom > 0.0:
            # Energy blooms from fundamental into upper bronze shimmer ~120-260 ms after strike.
            env = env * (0.28 + 0.72 * (1.0 - np.exp(-t * bloom)))
        ring += amp * mode * env

    # High metallic shimmer wash blooming in the dojo air.
    shimmer_band = bandpass(make_noise(n, seed + 50), 1600.0, 6200.0, order=2)
    shimmer_env = (1.0 - np.exp(-t * 5.0)) * np.exp(-t * 2.2)
    shimmer = shimmer_band * shimmer_env * 0.16

    swell = 1.0 - 0.32 * np.exp(-t * 5.2)
    wobble = 1.0 + 0.08 * np.sin(TWO_PI * (3.4 if base_freq > 100.0 else 2.6) * t)
    mix = np.tanh((mallet + splash + ring * 0.34 * swell * wobble + shimmer) * 1.12)
    return finalize(dojo_room(mix, wet=wet, tail_sec=0.09), target_peak=0.90, fade_in_ms=0.8, fade_out_ms=35.0)


def synth_grab() -> np.ndarray:
    dur = 0.115
    n = int(SAMPLE_RATE * dur)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    grip_n = bandpass(make_noise(n, 224), 520.0, 3600.0)
    clack_n = bandpass(make_noise(n, 225), 1600.0, 6800.0)

    thud = np.sin(TWO_PI * 220.0 * t) * np.exp(-t * 58.0) * 0.72
    grip = grip_n * np.exp(-t * 52.0) * 0.78
    latch = abs_shell_hit(t, 0.004, 0.65, 1.24, clack_n, hollow=0.90, bright=1.10)

    mix = np.tanh((thud + grip + latch) * 1.08)
    return finalize(dojo_room(mix, wet=0.08, tail_sec=0.025), target_peak=0.86, fade_in_ms=0.3)


def synth_noodle_eat() -> np.ndarray:
    dur = 0.38
    n = int(SAMPLE_RATE * dur)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    slurp_n = bandpass(make_noise(n, 226), 900.0, 3600.0)

    # Tiny porcelain noodle bowl tap + quick playful crunch/slurp.
    bowl = (
        np.sin(TWO_PI * 2460.0 * t) * np.exp(-t * 72.0) * 0.32
        + np.sin(TWO_PI * 4120.0 * t) * np.exp(-t * 105.0) * 0.20
        + slurp_n * np.exp(-t * 30.0) * 0.36
    )

    # Cheerful rising pentatonic pickup chime (C5 -> D5 -> G5 -> C6).
    notes = [(0.012, 523.25), (0.084, 587.33), (0.156, 783.99), (0.228, 1046.50)]
    chime = np.zeros(n, dtype=np.float64)
    for onset, freq in notes:
        dt = t - onset
        m = (dt >= 0.0).astype(np.float64)
        d = np.where(dt >= 0.0, dt, 0.0)
        tone = (
            np.sin(TWO_PI * freq * d) * np.exp(-d * 14.0)
            + 0.32 * np.sin(TWO_PI * freq * 2.0 * d) * np.exp(-d * 24.0)
        )
        chime += m * tone * 0.52

    mix = np.tanh((bowl + chime) * 1.05)
    return finalize(dojo_room(mix, wet=0.12, tail_sec=0.04), target_peak=0.86, fade_in_ms=0.4)


def synth_menu_click() -> np.ndarray:
    dur = 0.062
    n = int(SAMPLE_RATE * dur)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    click_n = bandpass(make_noise(n, 227), 1800.0, 7200.0)

    # Crisp glossy bamboo/ABS dojo UI tap — immediate, tactile, zero mud.
    c1 = np.sin(TWO_PI * 910.0 * t) * np.exp(-t * 92.0) * 0.95
    c2 = np.sin(TWO_PI * 1840.0 * t) * np.exp(-t * 135.0) * 0.56
    c3 = np.sin(TWO_PI * 3260.0 * t) * np.exp(-t * 190.0) * 0.28
    snap = click_n * np.exp(-t * 240.0) * 0.35

    mix = np.tanh((c1 + c2 + c3 + snap) * 1.05)
    return finalize(dojo_room(mix, wet=0.04, tail_sec=0.015), target_peak=0.86, fade_in_ms=0.25, fade_out_ms=5.0)


def synth_fish_flop() -> np.ndarray:
    """Rubbery wet-slappy fish flop for Capture the Fish."""
    dur = 0.255
    n = int(SAMPLE_RATE * dur)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    wet_n1 = bandpass(make_noise(n, 228), 420.0, 2900.0)
    wet_n2 = bandpass(make_noise(n, 229), 700.0, 3800.0)

    # Flop 1 (0.000 s): wet elastic body smack + rubbery pitch wobble.
    f1 = 158.0 + 115.0 * np.sin(TWO_PI * 9.5 * t) * np.exp(-t * 16.0) - 42.0 * np.exp(-t * 32.0)
    f1 = np.maximum(75.0, f1)
    ph1 = swept_phase(f1)
    body1 = (
        (np.sin(ph1) + 0.42 * np.sin(ph1 * 1.96) + 0.18 * np.sin(ph1 * 2.95))
        * np.exp(-t * 17.5)
        * 0.92
    )
    slap1 = wet_n1 * np.exp(-t * 42.0) * 0.95
    # Glossy wet plastic-scale click on initial smack.
    scale1 = np.sin(TWO_PI * 1240.0 * t) * np.exp(-t * 95.0) * 0.34

    # Flop 2 (0.092 s): quick slippery tail-slap rebound.
    onset2 = 0.092
    dt2 = t - onset2
    m2 = (dt2 >= 0.0).astype(np.float64)
    d2 = np.where(dt2 >= 0.0, dt2, 0.0)
    f2 = 215.0 + 125.0 * np.sin(TWO_PI * 13.0 * d2) * np.exp(-d2 * 22.0)
    ph2 = swept_phase(f2 * m2)
    tail2 = m2 * (np.sin(ph2) + 0.35 * np.sin(ph2 * 2.02)) * np.exp(-d2 * 24.0) * 0.62
    slap2 = m2 * wet_n2 * np.exp(-d2 * 52.0) * 0.68

    mix = np.tanh((body1 + slap1 + scale1 + tail2 + slap2) * 1.12)
    return finalize(dojo_room(mix, wet=0.14, tail_sec=0.045), target_peak=0.88, fade_in_ms=0.4)


def synth_basket_score() -> np.ndarray:
    """Woven bamboo basket plop + joyful pentatonic dojo score chime."""
    dur = 0.60
    n = int(SAMPLE_RATE * dur)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    wicker_n = bandpass(make_noise(n, 230), 800.0, 4200.0)

    # Woven bamboo basket drop-in plop at t = 0.
    plop_f = 290.0 - 95.0 * np.exp(-t * 45.0)
    basket = (
        np.sin(swept_phase(plop_f)) * np.exp(-t * 32.0) * 0.68
        + np.sin(TWO_PI * 545.0 * t) * np.exp(-t * 54.0) * 0.36
        + wicker_n * np.exp(-t * 46.0) * 0.42
    )

    # Celebratory D-major pentatonic chime cascade (D5 -> E5 -> A5 -> D6).
    notes = [
        (0.042, 587.33, 0.56, 7.5),
        (0.112, 659.25, 0.58, 7.2),
        (0.182, 880.00, 0.66, 6.2),
        (0.252, 1174.66, 0.85, 4.4),
    ]
    chime = np.zeros(n, dtype=np.float64)
    for onset, freq, amp, decay in notes:
        dt = t - onset
        m = (dt >= 0.0).astype(np.float64)
        d = np.where(dt >= 0.0, dt, 0.0)
        att = 1.0 - np.exp(-d / 0.004)
        bell = (
            np.sin(TWO_PI * freq * d) * np.exp(-d * decay)
            + 0.36 * np.sin(TWO_PI * (freq + 1.8) * d) * np.exp(-d * (decay + 0.6))
            + 0.28 * np.sin(TWO_PI * freq * 2.0 * d) * np.exp(-d * (decay * 1.65))
            + 0.14 * np.sin(TWO_PI * freq * 2.98 * d) * np.exp(-d * (decay * 2.3))
        )
        chime += m * amp * att * bell

    mix = np.tanh((basket * 0.72 + chime * 0.68) * 1.06)
    return finalize(dojo_room(mix, wet=0.18, tail_sec=0.065), target_peak=0.88, fade_in_ms=0.4, fade_out_ms=20.0)


def synth_ball_boing() -> np.ndarray:
    """Classic hollow rubber playground dodgeball boing."""
    dur = 0.33
    n = int(SAMPLE_RATE * dur)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    slap_n = bandpass(make_noise(n, 231), 320.0, 2600.0)

    # Crisp rubber skin slap at contact.
    skin = slap_n * np.exp(-t * 72.0) * 0.78

    # Hollow inflated rubber ball upward spring-bend + elastic pitch bounce.
    f_core = (
        242.0
        - 122.0 * np.exp(-t * 36.0)
        + 46.0 * np.sin(TWO_PI * 15.5 * t) * np.exp(-t * 6.8)
    )
    f_core = np.maximum(90.0, f_core)
    ph = swept_phase(f_core)
    boing = (
        1.00 * np.sin(ph) * np.exp(-t * 7.8)
        + 0.44 * np.sin(ph * 1.96) * np.exp(-t * 11.5)
        + 0.22 * np.sin(ph * 2.91) * np.exp(-t * 16.0)
        + 0.10 * np.sin(ph * 3.88) * np.exp(-t * 22.0)
    )
    # Subtle hollow ping attack accent.
    ping = np.sin(TWO_PI * 610.0 * t) * np.exp(-t * 58.0) * 0.32

    mix = np.tanh((skin + boing * 0.92 + ping) * 1.08)
    return finalize(dojo_room(mix, wet=0.14, tail_sec=0.045), target_peak=0.88, fade_in_ms=0.35, fade_out_ms=14.0)


def synth_unlock_chime() -> np.ndarray:
    """Rewarding dojo unlock-toast fanfare (koto pluck + shimmering temple bells)."""
    dur = 0.80
    n = int(SAMPLE_RATE * dur)
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    pluck_n = bandpass(make_noise(n, 232), 1400.0, 6400.0)

    # Ascending G-pentatonic dojo unlock fanfare (G5 -> A5 -> B5 -> D6 + G5/D6/G6 bloom).
    events = [
        (0.000, 783.99, 0.55, 6.2, True),
        (0.085, 880.00, 0.58, 6.0, True),
        (0.170, 987.77, 0.62, 5.6, True),
        (0.265, 1174.66, 0.78, 3.2, True),
        (0.265, 783.99, 0.48, 3.0, False),
        (0.265, 1567.98, 0.42, 3.8, False),
    ]
    out = np.zeros(n, dtype=np.float64)
    for onset, freq, amp, decay, with_pluck in events:
        dt = t - onset
        m = (dt >= 0.0).astype(np.float64)
        d = np.where(dt >= 0.0, dt, 0.0)
        att = 1.0 - np.exp(-d / 0.0035)
        # Beating bell pair + warm octave harmonic.
        tone = (
            0.66 * np.sin(TWO_PI * freq * d) * np.exp(-d * decay)
            + 0.34 * np.sin(TWO_PI * (freq + 1.9) * d) * np.exp(-d * (decay + 0.5))
            + 0.24 * np.sin(TWO_PI * freq * 2.0 * d) * np.exp(-d * (decay * 1.7))
        )
        if with_pluck:
            tone += pluck_n * np.exp(-d * 115.0) * 0.22
        out += m * amp * att * tone

    mix = np.tanh(out * 0.78)
    return finalize(dojo_room(mix, wet=0.18, tail_sec=0.075), target_peak=0.88, fade_in_ms=0.5, fade_out_ms=26.0)


def main() -> None:
    repo_game = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    audio_dir = os.path.join(repo_game, "assets", "audio")
    os.makedirs(audio_dir, exist_ok=True)

    bank: dict[str, np.ndarray] = {
        "foot_tap": synth_foot_tap(),
        "punch": synth_punch(),
        "kick": synth_kick(),
        "block": synth_block(),
        "whoosh": synth_whoosh(),
        "plastic_clack": synth_plastic_clack(),
        "pot_shatter": synth_pot_shatter(),
        "crate_break": synth_crate_break(),
        "chi_charge": synth_chi_charge(),
        "lightning_throw": synth_lightning_throw(),
        "lightning_boom": synth_lightning_boom(),
        "firefly_dash": synth_firefly_dash(),
        "slam_boom": synth_slam_boom(),
        "meditate_chime": synth_meditate_chime(),
        "gong_start": synth_gong(118.0, 1.45, 222, wet=0.22),
        "gong_ko": synth_gong(82.0, 1.66, 223, wet=0.24),
        "grab": synth_grab(),
        "noodle_eat": synth_noodle_eat(),
        "menu_click": synth_menu_click(),
        "fish_flop": synth_fish_flop(),
        "basket_score": synth_basket_score(),
        "ball_boing": synth_ball_boing(),
        "unlock_chime": synth_unlock_chime(),
    }

    for name, samples in bank.items():
        out_path = os.path.join(audio_dir, f"{name}.wav")
        peak, rms = write_wav(out_path, samples)
        assert peak <= 0.95, f"{name}.wav clipped: peak={peak:.4f}"
        assert rms >= 0.02, f"{name}.wav too quiet: rms={rms:.4f}"
        print(
            f"Generated {name}.wav "
            f"({len(samples)} samples, {len(samples) / SAMPLE_RATE:.2f}s, peak={peak:.3f}, rms={rms:.3f})"
        )

    print(f"Total SFX generated: {len(bank)}")


if __name__ == "__main__":
    main()
