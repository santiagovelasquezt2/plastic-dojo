#!/usr/bin/env python3
"""Procedural SFX synthesizer for Plastic Dojo.

Generates 19 crisp 16-bit 44.1 kHz mono WAV files into game/assets/audio/
using only the Python standard library (wave, math, random, struct).
"""

import math
import os
import random
import struct
import wave

SAMPLE_RATE = 44100
TWO_PI = 2.0 * math.pi


def clamp(v: float, lo: float = -1.0, hi: float = 1.0) -> float:
    return lo if v < lo else (hi if v > hi else v)


def write_wav(path: str, samples: list[float]) -> None:
    peak = max((abs(s) for s in samples), default=1.0)
    scale = 0.92 / peak if peak > 1e-6 else 1.0
    frames = bytearray()
    for s in samples:
        val = int(clamp(s * scale, -1.0, 1.0) * 32767.0)
        frames.extend(struct.pack("<h", val))
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        wf.writeframes(bytes(frames))


def lowpass(samples: list[float], cutoff_hz: float) -> list[float]:
    rc = 1.0 / (TWO_PI * max(cutoff_hz, 20.0))
    dt = 1.0 / SAMPLE_RATE
    alpha = dt / (rc + dt)
    out = [0.0] * len(samples)
    prev = 0.0
    for i, x in enumerate(samples):
        prev = prev + alpha * (x - prev)
        out[i] = prev
    return out


def highpass(samples: list[float], cutoff_hz: float) -> list[float]:
    rc = 1.0 / (TWO_PI * max(cutoff_hz, 20.0))
    dt = 1.0 / SAMPLE_RATE
    alpha = rc / (rc + dt)
    out = [0.0] * len(samples)
    prev_y = 0.0
    prev_x = 0.0
    for i, x in enumerate(samples):
        y = alpha * (prev_y + x - prev_x)
        out[i] = y
        prev_y = y
        prev_x = x
    return out


def make_noise(n: int, seed: int) -> list[float]:
    rng = random.Random(seed)
    return [rng.uniform(-1.0, 1.0) for _ in range(n)]


def synth_foot_tap() -> list[float]:
    # A hollow sole with a short, softer lip hitting the deck first.
    result = []
    for i in range(int(0.075 * SAMPLE_RATE)):
        t = i / SAMPLE_RATE
        lip = math.sin(TWO_PI * 1190 * t) * math.exp(-195 * t)
        sole = math.sin(TWO_PI * 315 * t) * math.exp(-78 * t)
        result.append(0.42 * lip + sole)
    return result


def synth_punch() -> list[float]:
    dur = 0.16
    n = int(SAMPLE_RATE * dur)
    noise = lowpass(highpass(make_noise(n, 101), 400.0), 3600.0)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        freq = 55.0 + 160.0 * math.exp(-t * 36.0)
        phase += TWO_PI * freq / SAMPLE_RATE
        body = math.sin(phase) * math.exp(-t * 22.0)
        slap = noise[i] * math.exp(-t * 42.0) * 0.9
        clack = math.sin(TWO_PI * 1650.0 * t) * math.exp(-t * 85.0) * 0.35
        out[i] = math.tanh((body * 1.15 + slap + clack) * 1.35)
    return out


def synth_kick() -> list[float]:
    dur = 0.22
    n = int(SAMPLE_RATE * dur)
    noise = lowpass(highpass(make_noise(n, 102), 240.0), 2600.0)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        freq = 40.0 + 130.0 * math.exp(-t * 26.0)
        phase += TWO_PI * freq / SAMPLE_RATE
        thump = math.sin(phase) * math.exp(-t * 15.0)
        crunch = noise[i] * math.exp(-t * 26.0) * 0.85
        snap = math.sin(TWO_PI * 920.0 * t) * math.exp(-t * 55.0) * 0.3
        out[i] = math.tanh((thump * 1.3 + crunch + snap) * 1.3)
    return out


def synth_block() -> list[float]:
    dur = 0.14
    n = int(SAMPLE_RATE * dur)
    noise = highpass(lowpass(make_noise(n, 103), 3200.0), 650.0)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        m1 = math.sin(TWO_PI * 440.0 * t) * math.exp(-t * 45.0)
        m2 = math.sin(TWO_PI * 1020.0 * t) * math.exp(-t * 62.0) * 0.65
        m3 = math.sin(TWO_PI * 2180.0 * t) * math.exp(-t * 95.0) * 0.35
        hit = noise[i] * math.exp(-t * 75.0) * 0.55
        out[i] = math.tanh((m1 + m2 + m3 + hit) * 1.2)
    return out


def synth_whoosh() -> list[float]:
    dur = 0.19
    n = int(SAMPLE_RATE * dur)
    raw = make_noise(n, 104)
    lo = lowpass(raw, 1400.0)
    bp = highpass(lo, 220.0)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        u = t / dur
        env = math.sin(math.pi * u) ** 1.6
        tone = math.sin(TWO_PI * (240.0 + 620.0 * math.sin(math.pi * u)) * t) * 0.12
        out[i] = (bp[i] * 1.15 + tone) * env
    return out


def synth_plastic_clack() -> list[float]:
    dur = 0.14
    n = int(SAMPLE_RATE * dur)
    noise = highpass(make_noise(n, 105), 1400.0)
    out = [0.0] * n
    hits = [(0.0, 1.0, 1.0), (0.038, 0.55, 1.12)]
    for i in range(n):
        t = i / SAMPLE_RATE
        acc = 0.0
        for onset, amp, pitch in hits:
            dt = t - onset
            if dt >= 0.0:
                p1 = math.sin(TWO_PI * 1380.0 * pitch * dt) * math.exp(-dt * 90.0)
                p2 = math.sin(TWO_PI * 2520.0 * pitch * dt) * math.exp(-dt * 120.0) * 0.65
                p3 = math.sin(TWO_PI * 4120.0 * pitch * dt) * math.exp(-dt * 160.0) * 0.4
                clk = noise[i] * math.exp(-dt * 150.0) * 0.5
                acc += amp * (p1 + p2 + p3 + clk)
        out[i] = math.tanh(acc * 1.1)
    return out


def synth_pot_shatter() -> list[float]:
    dur = 0.45
    n = int(SAMPLE_RATE * dur)
    rng = random.Random(106)
    noise = highpass(make_noise(n, 107), 900.0)
    shards = [
        (rng.uniform(0.0, 0.16), rng.uniform(1900.0, 6200.0), rng.uniform(28.0, 75.0), rng.uniform(0.25, 0.65))
        for _ in range(18)
    ]
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        thud = math.sin(TWO_PI * (220.0 - 90.0 * min(t * 8.0, 1.0)) * t) * math.exp(-t * 32.0) * 0.9
        burst = noise[i] * math.exp(-t * 14.0) * 0.55
        clink = 0.0
        for onset, freq, decay, amp in shards:
            dt = t - onset
            if dt >= 0.0:
                clink += amp * math.sin(TWO_PI * freq * dt) * math.exp(-dt * decay)
        out[i] = math.tanh((thud + burst + clink * 0.45) * 1.15)
    return out


def synth_crate_break() -> list[float]:
    dur = 0.38
    n = int(SAMPLE_RATE * dur)
    rng = random.Random(108)
    noise = lowpass(highpass(make_noise(n, 109), 250.0), 4200.0)
    cracks = [
        (0.0, 290.0, 1.0),
        (0.025, 510.0, 0.75),
        (0.058, 380.0, 0.65),
        (0.095, 670.0, 0.5),
        (0.14, 420.0, 0.35),
    ]
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        acc = noise[i] * math.exp(-t * 13.0) * 0.65
        for onset, freq, amp in cracks:
            dt = t - onset
            if dt >= 0.0:
                wood = (
                    math.sin(TWO_PI * freq * dt)
                    + 0.5 * math.sin(TWO_PI * freq * 2.18 * dt)
                    + 0.25 * rng.uniform(-1.0, 1.0)
                )
                acc += amp * wood * math.exp(-dt * 42.0)
        out[i] = math.tanh(acc * 0.85)
    return out


def synth_chi_charge() -> list[float]:
    dur = 0.42
    n = int(SAMPLE_RATE * dur)
    noise = highpass(make_noise(n, 110), 2200.0)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        u = t / dur
        freq = 210.0 + 340.0 * (u ** 1.4)
        phase += TWO_PI * freq / SAMPLE_RATE
        env = min(1.0, u * 5.0) * (1.0 - 0.15 * u) * math.exp(-max(0.0, u - 0.82) * 14.0)
        hum = math.sin(phase) + 0.45 * math.sin(phase * 1.5) + 0.25 * math.sin(phase * 2.0)
        crackle = noise[i] * (0.18 + 0.22 * math.sin(TWO_PI * 38.0 * t))
        out[i] = math.tanh((hum * 0.55 + crackle) * env * 1.2)
    return out


def synth_lightning_throw() -> list[float]:
    dur = 0.28
    n = int(SAMPLE_RATE * dur)
    noise = highpass(make_noise(n, 111), 1600.0)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        freq = 260.0 + 2200.0 * math.exp(-t * 22.0)
        phase += TWO_PI * freq / SAMPLE_RATE
        zap = math.sin(phase) * math.exp(-t * 11.0)
        sizzle = noise[i] * math.exp(-t * 16.0) * (0.55 + 0.45 * math.sin(TWO_PI * 64.0 * t))
        out[i] = math.tanh((zap * 0.85 + sizzle * 0.7) * 1.3)
    return out


def synth_lightning_boom() -> list[float]:
    dur = 0.58
    n = int(SAMPLE_RATE * dur)
    raw = make_noise(n, 112)
    rumble = lowpass(raw, 420.0)
    sizzle = highpass(raw, 2400.0)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        freq = 28.0 + 95.0 * math.exp(-t * 14.0)
        phase += TWO_PI * freq / SAMPLE_RATE
        sub = math.sin(phase) * math.exp(-t * 6.5)
        boom = rumble[i] * math.exp(-t * 7.5) * 1.35
        elec = sizzle[i] * math.exp(-t * 12.0) * (0.4 + 0.35 * math.sin(TWO_PI * 52.0 * t))
        out[i] = math.tanh((sub * 1.15 + boom + elec) * 1.35)
    return out


def synth_firefly_dash() -> list[float]:
    dur = 0.36
    n = int(SAMPLE_RATE * dur)
    noise = highpass(lowpass(make_noise(n, 113), 3800.0), 480.0)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        u = t / dur
        freq = 480.0 + 1020.0 * math.sin(math.pi * min(1.0, u * 1.15))
        phase += TWO_PI * freq / SAMPLE_RATE
        env = math.sin(math.pi * u) ** 0.75 * math.exp(-t * 2.2)
        chime = (math.sin(phase) + 0.35 * math.sin(phase * 2.0)) * 0.5
        jet = noise[i] * 0.85
        out[i] = math.tanh((chime + jet) * env * 1.25)
    return out


def synth_slam_boom() -> list[float]:
    dur = 0.52
    n = int(SAMPLE_RATE * dur)
    raw = make_noise(n, 114)
    low_n = lowpass(raw, 340.0)
    mid_n = highpass(lowpass(raw, 2200.0), 380.0)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        freq = 24.0 + 82.0 * math.exp(-t * 18.0)
        phase += TWO_PI * freq / SAMPLE_RATE
        sub = math.sin(phase) * math.exp(-t * 7.0)
        quake = low_n[i] * math.exp(-t * 6.0) * 1.5
        debris = mid_n[i] * math.exp(-t * 16.0) * 0.65
        out[i] = math.tanh((sub * 1.3 + quake + debris) * 1.35)
    return out


def synth_meditate_chime() -> list[float]:
    dur = 0.85
    n = int(SAMPLE_RATE * dur)
    freqs = [523.25, 659.25, 783.99, 1046.5]
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        attack = min(1.0, t / 0.025)
        shimmer = 0.85 + 0.15 * math.sin(TWO_PI * 5.5 * t)
        val = 0.0
        for idx, f in enumerate(freqs):
            decay = 2.6 + idx * 0.65
            val += math.sin(TWO_PI * f * t) * math.exp(-t * decay) * (0.45 / (idx + 1) + 0.15)
        out[i] = val * attack * shimmer
    return out


def synth_gong(base_freq: float, dur: float, seed: int) -> list[float]:
    n = int(SAMPLE_RATE * dur)
    noise = lowpass(highpass(make_noise(n, seed), 180.0), 3200.0)
    partials = [
        (1.0, 1.0, 1.4),
        (1.41, 0.72, 1.9),
        (1.98, 0.55, 2.3),
        (2.76, 0.42, 3.1),
        (3.62, 0.30, 3.8),
        (4.91, 0.22, 4.9),
    ]
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        strike = noise[i] * math.exp(-t * 18.0) * 0.55
        swell = 1.0 - 0.35 * math.exp(-t * 5.5)
        wobble = 1.0 + 0.08 * math.sin(TWO_PI * 3.8 * t)
        ring = 0.0
        for ratio, amp, decay in partials:
            ring += amp * math.sin(TWO_PI * base_freq * ratio * t) * math.exp(-t * decay)
        out[i] = math.tanh((strike + ring * 0.42 * swell * wobble) * 1.15)
    return out


def synth_grab() -> list[float]:
    dur = 0.11
    n = int(SAMPLE_RATE * dur)
    noise = lowpass(highpass(make_noise(n, 117), 500.0), 3400.0)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        thud = math.sin(TWO_PI * 220.0 * t) * math.exp(-t * 55.0) * 0.7
        grip = noise[i] * math.exp(-t * 50.0) * 0.85
        click = math.sin(TWO_PI * 1950.0 * t) * math.exp(-t * 120.0) * 0.35
        out[i] = math.tanh((thud + grip + click) * 1.15)
    return out


def synth_noodle_eat() -> list[float]:
    dur = 0.36
    n = int(SAMPLE_RATE * dur)
    noise = highpass(lowpass(make_noise(n, 118), 3200.0), 900.0)
    notes = [(0.0, 523.25), (0.09, 659.25), (0.18, 783.99)]
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        crunch = noise[i] * math.exp(-t * 32.0) * 0.35
        chime = 0.0
        for onset, freq in notes:
            dt = t - onset
            if dt >= 0.0:
                chime += math.sin(TWO_PI * freq * dt) * math.exp(-dt * 16.0) * 0.55
        out[i] = crunch + chime
    return out


def synth_menu_click() -> list[float]:
    dur = 0.055
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        c1 = math.sin(TWO_PI * 920.0 * t) * math.exp(-t * 95.0)
        c2 = math.sin(TWO_PI * 1880.0 * t) * math.exp(-t * 140.0) * 0.5
        out[i] = c1 + c2
    return out


def main() -> None:
    repo_game = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    audio_dir = os.path.join(repo_game, "assets", "audio")
    os.makedirs(audio_dir, exist_ok=True)

    bank = {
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
        "gong_start": synth_gong(110.0, 1.35, 115),
        "gong_ko": synth_gong(82.0, 1.55, 116),
        "grab": synth_grab(),
        "noodle_eat": synth_noodle_eat(),
        "menu_click": synth_menu_click(),
    }

    for name, samples in bank.items():
        out_path = os.path.join(audio_dir, f"{name}.wav")
        write_wav(out_path, samples)
        print(f"Generated {name}.wav ({len(samples)} samples, {len(samples) / SAMPLE_RATE:.2f}s)")

    print(f"Total SFX generated: {len(bank)}")


if __name__ == "__main__":
    main()
