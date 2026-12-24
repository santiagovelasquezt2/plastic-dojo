#!/usr/bin/env python3
"""Procedural kung-fu film foley for combo hit dynamics (PLAYBOOK AU-1 / AU-2).

Everything here is synthesised from noise and damped modes. Nothing is
sampled, ripped or derived from game or prototype files.

Three banks, written to game/assets/audio/sfx/foley/ with foley_manifest.json:

* tap_punch  - light string punch: leather slap + towel-whip crack + small
               hollow wood/plastic knock. Short tail (< ~100 ms to -30 dB).
* tap_kick   - light string kick: lower towel thwap + wood knock + a little
               chest body. Short tail (< ~140 ms to -30 dB).
* wood_thump - finisher layer: hollow wood-block thock whose low body holds
               through ~180 ms. Played under punch_rise / kick_launch only.

Level targets come from research/audio/au_combo_dynamics/analysis.md:
reference string hits share one level (opener ~= middle ~= finisher in the
first 80 ms), so the taps match the installed opener (punch_light /
kick_body) rms80 and the finisher only gains low-band sustain.

Deterministic: same seed -> byte-identical files. Run from the repo root:
    python3 game/tools/gen_kungfu_foley.py [--check]
"""
import json
import struct
import sys
from pathlib import Path

import numpy as np
from scipy.signal import butter, sosfilt

SR = 44100
ROOT = Path(__file__).resolve().parents[2]
SFX = ROOT / "game/assets/audio/sfx"
OUT = SFX / "foley"
SEED = 0xF01E


def band(x, lo, hi, order=2):
    return sosfilt(butter(order, [lo, hi], "band", fs=SR, output="sos"), x)


def hp(x, f, order=2):
    return sosfilt(butter(order, f, "high", fs=SR, output="sos"), x)


def lp(x, f, order=2):
    return sosfilt(butter(order, f, "low", fs=SR, output="sos"), x)


def env(n, attack_ms, tau_ms, delay_ms=0.0):
    t = np.arange(n) / SR * 1000.0 - delay_ms
    e = np.where(t < 0, 0.0, np.where(t < attack_ms, t / max(attack_ms, 1e-3),
                 np.exp(-(t - attack_ms) / tau_ms)))
    return e


def modes(n, rng, freqs, taus, levels_db, delay_ms=0.0, sweep=0.0):
    """Damped sinusoids. 'sweep' bends pitch down slightly (struck shell)."""
    t = np.arange(n) / SR
    out = np.zeros(n)
    for f, tau, lv in zip(freqs, taus, levels_db):
        bend = 1.0 + sweep * np.exp(-t * 1000.0 / 12.0)
        phase = 2 * np.pi * np.cumsum(f * bend) / SR + rng.uniform(0, 2 * np.pi)
        out += 10 ** (lv / 20) * np.sin(phase) * env(n, 0.4, tau, delay_ms)
    return out


def noise(n, rng):
    return rng.standard_normal(n)


def finish(x, peak_db):
    # Peak inside the first 4 ms, start and end exactly at zero, no clipping.
    x = x - np.linspace(x[0], 0, len(x)) if abs(x[0]) > 0 else x
    fade = int(0.004 * SR)
    x[-fade:] *= np.linspace(1, 0, fade) ** 2
    x[0] = 0.0
    x[-1] = 0.0
    x = x / (np.abs(x).max() + 1e-12) * 10 ** (peak_db / 20)
    return x


def tap_punch(rng, k):
    n = int(0.16 * SR)
    j = lambda a, b: rng.uniform(a, b)
    # Leather glove slap: broadband 0.9-4 kHz, very fast decay, double clap.
    slap = band(noise(n, rng), j(850, 1100), j(3600, 4400)) * env(n, 0.3, j(6, 9))
    slap += 0.35 * band(noise(n, rng), 1200, 3800) * env(n, 0.3, 5, delay_ms=j(3, 6))
    # Towel / cloth whip crack right at contact, plus brief 7-15 kHz air snap.
    crack = hp(noise(n, rng), j(2600, 3400)) * env(n, 0.15, j(2.5, 4))
    air = band(noise(n, rng), 7000, 15200) * env(n, 0.2, j(4.5, 7.5)) * 0.42
    # Small hollow wood / plastic knock (the toy body), slight pitch bend.
    base = j(430, 560)
    knock = modes(n, rng, [base, base * j(2.15, 2.4), base * j(3.9, 4.5)],
                  [j(16, 24), j(10, 15), j(6, 9)], [-4, -11, -17], sweep=0.04)
    # A touch of chest so it is not all click; no sub layer (reference straight).
    chest = lp(noise(n, rng), 320) * env(n, 1.5, j(14, 20)) * 0.5
    x = 1.0 * slap + 0.55 * crack + air + 0.7 * knock + chest
    return finish(x, -10.5 - 0.3 * k)


def tap_kick(rng, k):
    n = int(0.22 * SR)
    j = lambda a, b: rng.uniform(a, b)
    # Lower, wider towel thwap (shin into ribs) plus brief cloth-whip air.
    thwap = band(noise(n, rng), j(480, 620), j(2300, 2900)) * env(n, 0.5, j(11, 16))
    crack = hp(noise(n, rng), j(2000, 2600)) * env(n, 0.2, j(3, 5))
    air = band(noise(n, rng), 6500, 14500) * env(n, 0.3, j(6.5, 10.0)) * 0.52
    base = j(300, 380)
    knock = modes(n, rng, [base, base * j(2.3, 2.7), base * j(4.6, 5.2)],
                  [j(26, 36), j(14, 20), j(8, 11)], [-3, -10, -16], sweep=0.05)
    body = modes(n, rng, [j(120, 150)], [j(30, 42)], [-8], delay_ms=1.0)
    x = 0.9 * thwap + 0.45 * crack + air + 0.75 * knock + 0.6 * body
    return finish(x, -9.5 - 0.3 * k)


def wood_thump(rng, k):
    n = int(0.32 * SR)
    j = lambda a, b: rng.uniform(a, b)
    # Hollow wood block / door thock with balanced body modes (reads on laptop speakers too!).
    low = j(108, 142)
    thock = modes(n, rng, [low, low * j(2.1, 2.4), low * j(4.2, 4.9), low * j(7.8, 9.0)],
                  [j(58, 76), j(44, 58), j(24, 32), j(11, 15)], [0, 2, -3, -11], sweep=0.06)
    # Leather smack + brief whip air on top so the layer locks to the hit transient.
    smack = band(noise(n, rng), 1300, 4200) * env(n, 0.3, j(5, 8)) * 0.9
    air = band(noise(n, rng), 6000, 13800) * env(n, 0.3, j(6, 9)) * 0.40
    thud = lp(noise(n, rng), 240) * env(n, 2.0, j(34, 48)) * 0.55
    x = 0.85 * thock + smack + air + thud
    return finish(x, -11.0 - 0.3 * k)


BANKS = {
    "tap_punch": dict(fn=tap_punch, takes=6, retrigger_ms=45, jitter_cents=85, vol_jitter_db=1.5, priority=3,
                      onset_offset_ms=0.0, peak_cap_db=-8.4,
                      layers="Light string punch: leather slap, towel-whip crack, small hollow wood/plastic knock. Short tail."),
    "tap_kick": dict(fn=tap_kick, takes=5, retrigger_ms=55, jitter_cents=85, vol_jitter_db=1.5, priority=3,
                     onset_offset_ms=0.0, peak_cap_db=-8.3,
                     layers="Light string kick: towel thwap, wood knock, small chest body. Short tail."),
    "wood_thump": dict(fn=wood_thump, takes=4, retrigger_ms=90, jitter_cents=60, vol_jitter_db=1.0, priority=3,
                       onset_offset_ms=0.0, peak_cap_db=-10.0, target_rms80=-26.0,
                       layers="Finisher layer: hollow wood-block thock with held low body (~180 ms). Only under launchers/finishers."),
}
# Openers whose first-80 ms level each tap matches (reference: string hits share one level).
MATCH = {"tap_punch": "punch_light", "tap_kick": "kick_body"}


def read_wav(path):
    data = path.read_bytes()
    pcm = np.frombuffer(data[44:], dtype="<i2").astype(float) / 32768.0
    return pcm


def rms80(x):
    a = np.abs(x)
    i = int(np.argmax(a > a.max() * 0.1))
    seg = x[i:i + int(0.08 * SR)]
    return 20 * np.log10(np.sqrt(np.mean(seg ** 2)) + 1e-12)


def tail_ms(x, drop_db=30):
    n = int(0.005 * SR)
    e = np.convolve(np.abs(x), np.ones(n) / n, "same")
    above = np.where(e > e.max() * 10 ** (-drop_db / 20))[0]
    return (above[-1] - above[0]) / SR * 1000.0


def brightness(x):
    spec = np.abs(np.fft.rfft(x * np.hanning(len(x))))
    f = np.fft.rfftfreq(len(x), 1 / SR)
    return float((spec * f).sum() / (spec.sum() + 1e-12))


def to_pcm(x):
    q = np.round(np.clip(x, -1, 1) * 32767).astype("<i2")
    q[0] = 0
    q[-1] = 0
    return q


def wav_bytes(q):
    data = q.tobytes()
    return (b"RIFF" + struct.pack("<I", 36 + len(data)) + b"WAVEfmt " +
            struct.pack("<IHHIIHH", 16, 1, 1, SR, SR * 2, 2, 16) +
            b"data" + struct.pack("<I", len(data)) + data)


def build():
    rng = np.random.default_rng(SEED)
    targets = {}
    for key, opener in MATCH.items():
        files = sorted(SFX.glob(f"{opener}_[0-9].wav"))
        targets[key] = float(np.mean([rms80(read_wav(f)) for f in files]))
    files, manifest = {}, {}
    for key, spec in BANKS.items():
        takes = []
        for k in range(spec["takes"]):
            x = spec["fn"](rng, k)
            tgt = targets.get(key, spec.get("target_rms80"))
            if tgt is not None:
                # Match first-80 ms target, then softly limit spikes strictly below peak_cap_db.
                x = x * 10 ** ((tgt - rms80(x)) / 20)
            cap = 10 ** (spec["peak_cap_db"] / 20)
            if float(np.abs(x).max()) > cap:
                x = np.tanh(x / cap) * cap
                if tgt is not None:
                    # One gentle trim pass toward target without exceeding cap.
                    gain = 10 ** ((tgt - rms80(x)) / 20)
                    gain = min(gain, cap / max(float(np.abs(x).max()), 1e-12))
                    x = x * gain
            q = to_pcm(x)
            name = f"{key}_{k + 1}.wav"
            files[name] = wav_bytes(q)
            y = q.astype(float) / 32768.0
            takes.append(dict(file=f"foley/{name}", rms80=round(rms80(y), 2),
                              tail_ms=round(tail_ms(y), 1), brightness=round(brightness(y)),
                              peak_db=round(20 * np.log10(np.abs(y).max()), 2)))
        manifest[key] = {
            "id": key, "group": "Foley", "layers": spec["layers"], "confidence": "B",
            "takes": spec["takes"], "files": [t["file"] for t in takes],
            "onset_offset_ms": spec["onset_offset_ms"], "retrigger_ms": spec["retrigger_ms"],
            "jitter_cents": spec["jitter_cents"], "vol_jitter_db": spec["vol_jitter_db"],
            "priority": spec["priority"], "muted": False,
            "match_rms80": round(targets.get(key, spec.get("target_rms80", 0.0)), 2),
            "variants": [{"rms80": t["rms80"], "tail_ms": t["tail_ms"],
                          "brightness": t["brightness"], "peak_db": t["peak_db"]} for t in takes],
        }
    return files, manifest


def main():
    files, manifest = build()
    text = json.dumps(manifest, indent=1, sort_keys=True) + "\n"
    if "--check" in sys.argv:
        bad = [n for n, b in files.items() if (OUT / n).read_bytes() != b]
        if (OUT / "foley_manifest.json").read_text() != text:
            bad.append("foley_manifest.json")
        print("stale:" if bad else "foley bank up to date", *bad)
        sys.exit(1 if bad else 0)
    OUT.mkdir(parents=True, exist_ok=True)
    for name, data in files.items():
        (OUT / name).write_bytes(data)
    (OUT / "foley_manifest.json").write_text(text)
    for key, row in manifest.items():
        v = row["variants"]
        print(f"{key:11s} takes={row['takes']} rms80={np.mean([t['rms80'] for t in v]):6.1f} "
              f"(match {row['match_rms80']}) tail30={np.mean([t['tail_ms'] for t in v]):5.0f}ms "
              f"peak={max(t['peak_db'] for t in v):5.1f}dB bright={np.mean([t['brightness'] for t in v]):.0f}")


if __name__ == "__main__":
    main()
