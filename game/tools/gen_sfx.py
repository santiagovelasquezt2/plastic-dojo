#!/usr/bin/env python3
"""Render the SFX study's event table. Only input is JSON, never recorded sound."""
import json
from pathlib import Path
from zlib import crc32

import numpy as np
from scipy import signal
from scipy.io import wavfile

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "game/assets/audio/sfx"
STUDY = ROOT / "research/audio/events_sfx.json"
RATE = 44100
# The SFX study also identified these layers. One owner for each sound.
VOICE = {
    "go_gong": "round.go", "winner_boom": "round.winner_hit",
    "power_cheer": "crowd.big_hit", "goal_cheer": "round.finish_cheer",
    "effort_ha": "effort.ninja_short", "hurt_ah": "voice.ouch",
    "hurt_oh": "bao.oh", "hurt_ow": "voice.ow_high", "hurt_ng": "voice.oof",
    "strike_rasp": "effort.ninja_launch", "strike_bark": "voice.ha_pair",
    "throw_call": "voice.whee",
}
# Mixed stereo measurements include simultaneous layers. Start 11 LU below
# the scene. Reserve more room for narrow lines, split components and Foley.
TRIM = {
    "combo_ping": -8, "star_zip": -10, "star_hit": -2, "ko_rays": -5,
    "pot_body": -3, "ceramic_break": -3, "ceramic_scatter": -5,
    "lightning_bass": -4, "lightning_zap": -2, "slam_boom": -3, "slam_crack": -2,
    "lightning_hold": -7, "meditate_pulse": -6, "land_plank": -14, "land_hard": -11,
    "pot_throw": -6, "staff_sweep": -6, "staff_throw": -5, "target_debris": -4,
}
LOOPS = {"lightning_hold": 1240, "meditate_start": 1660, "slam_charge": 780}
PROTECTED = {"slam_crack", "slam_boom", "lightning_zap", "combo_ping",
             "firefly_contact", "wall_slam", "ko_hit", "fish_goal", "ring_out"}
SOFT = {"target_debris", "ceramic_scatter", "ko_rays", "staff_sweep", "whip_wuff"}


# Second-stage shaping. A short direct contact remains at t=0 even when the
# strongest energy arrives later. No sustained vowels in the impact layers.
SHAPES = {
    "jump": ("N195-1220/27/34 + S179>522/36/38 + N1280-3680/37/32 + R145,366/44/27", [-3, -2, -7, -6]),
    "firefly_launch": ("N186-1190/28/115 + S123>862/98/128 + N1320-5710/85/123 + R74,124/99/120", [-4, -6, -4, 0]),
    "pot_lift": ("R426,885,2605/1/19 + S272>504/16/39 + N680-4460/2/37 + R841,1685/12/53", [-3, -4, 0, -5]),
    "fish_land": ("N215-1470/4/28 + S348>136/15/21 + N1380-5390/4/19@18 + R82,152/14/22", [-2, -7, -1, -4]),
    "slam_down": ("N340-4200/24/38 + S883>185/24/40 + N510-6100/77/55 + R79,303/75/50 + Q810/72/51", [-6, -9, -1, -4, 0]),
    "lightning_summon": ("S187>69/24/57 + N65-550/24/39 + G21:1100-5940/1/8@5-370 + Q532/30/36 + R79/39/31 + N421-3410/37/26", [-5, -1, -10, -2, -4, -6]),
    "nunchaku_fold": ("N1540-8280/1/29 + R1500,3150,5280/1/24 + R1910,3970/1/14@21 + N590-3020/12/52 + R843/18/48", [-3, -4, -6, 0, -5]),
    "target_debris": ("N270-2780/3/38 + G16:970-7930/1/12@87-344 + R421,935/1/20@43 + N1410-8650/27/21 + R100,241/20/47", [-2, -8, -5, 0, -4]),
    "fish_pickup": ("S247>515/13/42 + N420-3700/3/26 + R638,1294/2/17 + N310-2600/43/76 + R770,1710/41/76", [-5, -3, -7, 0, -5]),
    "lightning_throw": ("S721>157/18/41 + N210-1420/15/43 + N1630-5110/23/24 + R73,128/42/50 + Q561/38/52", [-6, -2, -6, -4, 0]),
    "aerial_strike": ("N210-1500/20/38 + S746>163/28/42 + R392/3/24 + N1700-9770/8/38 + R98,72/24/45", [0, -7, -6, -3, -2]),
    "acrobatics_pad": ("R668,744,2954,3529/2/42 + S451>940/21/34 + N550-4960/29/40 + R112/19/54", [0, -5, -7, -8]),
    "swing_pass": ("N243-1400/86/24 + S626>202/108/22 + N1300-5810/117/23 + Q460/109/21", [-4, -6, -6, 0]),
    "land_hard": ("N240-1780/6/62 + R502,1056,2460/1/33 + S218>86/19/71 + Q422/39/99 + N610-6050/32/73", [-3, -5, -8, 0, -12]),
    "staff_target": ("R1210,2640,3810/2/87 + N400-6250/4/79 + G6:1400-6720/1/16@34-207 + R202,421,935/58/116 + R73,141/45/139 + N3800-9050/62/108", [-6, -4, -4, -1, -3, -3]),
    "firefly_chain": ("N210-4520/10/69 + S207>102/21/51 + N1620-8530/2/22 + N620-7100/70/147 + R78,170/58/178", [-1, -5, -4, 0, -3]),
    "staff_sweep": ("N260-1540/37/53 + N1850-4950/38/46 + S932>211/39/43 + N450-6260/68/74 + S134>74/43/70", [-5, -6, -7, 0, -4]),
    "ledge_catch": ("R604,1288/1/29 + S238>594/12/34 + N1200-4760/1/18 + N310-4870/13/71 + R890,1420/18/57", [-3, -6, -7, -5, 0]),
    "ring_out": ("N480-3720/2/29 + S173>62/17/52 + S626>117/92/134@66 + R62,58/59/121 + N150-5000/40/62", [-4, -7, -12, 0, -9]),
    "lightning_hold": ("R124,248,372,620/14/1140 + N57-398/37/900 + G35:800-5320/1/9@5-920 + R65,125/50/96", [-7, -7, -10, -1]),
    "torso_contact": ("N230-1900/4/45 + S270>121/13/41 + R521/1/25 + N470-3970/77/32 + R775,1810/75/31", [-5, -10, -8, 0, -3]),
    "low_contact": ("N330-2900/5/60 + R336,745/1/22 + S188>82/29/67 + N390-3200/72/80 + R577,1041/65/67", [-1, -7, -12, 0, -4]),
    "gold_break": ("N510-7400/2/59 + R909,2026,3615/1/36 + G9:1700-8500/1/13@43-320 + N230-2190/28/108 + R172,368/13/55", [-3, -4, -5, 0, -6]),
    "star_throw": ("N730-5560/9/25 + S2990>911/15/27 + N3560-9660/6/16 + N820-9340/85/31 + S423>127/72/36 + R890,1760/83/33", [-6, -11, -10, 0, -5, -3]),
    "respawn": ("S269>844/38/69 + N1100-5400/45/81 + R524,1066/1/33 + N160-2140/91/127 + R139,415/95/122", [-8, -5, -6, 0, -3]),
    "ball_ko": ("S211>62/28/48 + N241-3700/3/52 + R466,1450/1/24 + Q300/30/35", [-3, -1, -4, 0]),
    "staff_lift": ("R432,949,2143/1/9 + S280>534/5/10 + N510-6010/1/9 + R227,483/4/11", [-2, -5, 0, -3]),
    "meditate_pulse": ("N1330-6530/24/39 + S1491>612/23/37 + R419,1348/23/75 + R184,92/34/108", [-6, -14, -4, 0]),
    "statue_pickup": ("S456>934/18/36 + R667,743,3529/17/44@10 + N650-4180/33/58 + R72/30/46 + R743,667/41/64@124", [-6, 0, -18, -4, -8]),
    "star_zip": ("R9504,4752/1/19 + N5050-9750/3/11 + S1540>685/10/22 + N280-2970/3/23", [0, -5, -5, -4]),
    "target_spawn": ("R90,523,1066,3191/1/66 + S506>128/13/39 + N690-5300/3/22 + R90,186/13/74", [-7, -9, -15, 0]),
    "staff_throw": ("N240-2800/9/72 + S842>220/24/41 + R675,1930/1/14 + N1270-7390/12/117 + R224,448/12/92", [-2, -7, -7, -1, -5]),
    "star_hit": ("R1134,2540,4220/1/82 + N1450-10100/1/47 + N245-1480/16/74 + R89,168/51/108 + R9504/4/41@64", [-5, -3, -3, 0, -9]),
    "noodles": ("S891>221/23/82 + N160-1790/17/183 + R91,485,2332/4/73@105 + N730-3740/67/144 + S71>118/11/134", [-6, 0, -3, -4, -4]),
    "ko_rays": ("S930>193/28/41 + R243,381,570/9/59 + N1740-9010/26/39 + N230-1810/17/46", [-4, -3, -6, 0]),
    "lightning_zap": ("N1580-8640/4/73 + S4140>237/14/39 + G34:1750-9160/1/26@19-497 + N94-580/24/254 + N830-4090/16/365 + R77/29/323 + N740-4360/27/131@262", [-1, -5, -7, -2, 0, -3, -6]),
    "target_bare": ("R1120,2310,3750/2/84 + N525-7470/3/60 + S404>157/16/33 + R70,132/21/85", [-1, 0, -5, 0]),
    "whip_wuff": ("N460-980/10/38 + R719,807,860/5/30 + S987>495/18/45 + N1730-5450/19/29", [0, -4, -8, -8]),
    "swing_pop": ("R632,558,981/2/16 + S702>434/8/24 + N450-3450/1/12 + N1050-4350/11/22", [0, -3, -4, -5]),
    "nunchaku_swing": ("S745>158/20/33 + N221-1740/12/42 + N2100-6770/6/23 + N690-4130/43/43", [-6, -3, -4, 0]),
    "land_soft": ("S242>129/12/42 + R492,1103/1/23 + N430-3430/1/32 + Q444/7/48", [-4, -2, -2, 0]),
    "slam_charge": ("N1200-6750/16/47 + S271>800/56/69 + R153,306/35/469 + R77,41/30/173", [0, -6, -7, -5]),
    "slam_crack": ("N1170-7560/7/95 + N265-2340/12/124 + R438,923/1/31 + N460-3630/15/118", [-1, 0, -5, 0]),
    "ko_hit": ("N450-5900/3/64 + S233>64/35/122 + S494>121/147/246 + N390-2640/67/256 + R68/82/300", [-2, -5, -6, 0, -3]),
    "slam_boom": ("S159>53/17/34 + R52,61/38/34 + N38-320/30/92 + N470-5260/25/74 + R53/60/188@99", [-5, 0, -8, -8, -11]),
    "lightning_bass": ("S127>57/12/39 + N44-247/14/295 + R59,118/15/408 + G22:800-7000/2/49@0-360", [-6, -4, 0, -14]),
    "head_contact": ("N1600-7850/1/19 + R780,1660,3290/1/28 + N310-2770/78/83 + S575>221/90/55", [-9, -6, 0, -7]),
    "pot_body": ("S209>101/16/84 + N210-1420/4/108 + R334,750,1650/3/62 + N820-6570/14/135", [-10, -1, -7, 0]),
    "ceramic_scatter": ("G12:1700-8300/1/18@55-370 + R3015,4683/2/42@102 + N350-5830/9/5 + R752,1550,3310/2/13 + R288,564/8/12", [-9, -12, 0, -5, -6]),
    "gold_pickup": ("S310>611/12/66 + R561,1314,3110/1/26 + N760-7060/6/61 + S156>75/5/47", [-4, -3, 0, -6]),
    "firefly_contact": ("N1850-10130/5/58 + S241>87/15/30 + N920-7450/9/74@223 + R88,174/36/198 + N260-2650/35/215", [-4, -4, -6, 0, 1]),
    "land_plank": ("R254,575,1040/2/31 + S244>126/8/40 + N600-3610/1/15 + R772,481/38/87 + N520-4760/31/65", [-4, -11, -6, 0, -7]),
    "ball_deflect": ("R827,1810,3700/1/27 + N1300-7900/2/14 + S492>912/13/20 + R73,140/51/20 + N240-1430/29/30", [-8, -13, -9, 0, -4]),
    "fish_goal": ("S163>49/29/144 + N75-1050/8/92 + S678>1510/115/162@77 + R54,110/66/452 + N540-4210/77/407 + R218,432/113/338@207", [-3, -2, -6, -3, -3, -8]),
    "punch_light": ("N650-4620/4/42 + R570,1170/1/21 + S216>114/14/47 + N326-2090/19/68", [-1, -4, -10, 0]),
    "punch_rise": ("N320-2150/5/88 + R410,905/1/33 + S195>84/68/93@25 + N540-3410/107/118 + R532,1275/99/78", [-6, -7, -11, 0, -7]),
    "kick_body": ("N260-3150/5/51 + S285>112/20/60 + R431,944/1/29 + N398-2640/13/46", [0, -8, -4, -1]),
    "kick_launch": ("N200-2230/7/75 + N1410-4230/67/84@37 + S211>90/67/90 + N307-1460/94/117 + R408,871/104/90", [-2, -2, -10, 0, -6]),
    "wall_slam": ("N440-5400/2/53 + R396,837,2080/1/42 + S222>84/26/87 + N320-2700/42/156", [-2, -4, -7, 0]),
    "combo_follow": ("N590-4480/3/45 + R680,1470/1/19 + S194>102/16/37 + N290-2840/71/69", [-2, -5, -8, 0]),
    "juggle_hit": ("N312-3420/3/49 + S219>88/17/61 + R473,1210/2/20 + N370-3910/58/114 + R78/52/119", [-4, -7, -6, 0, -3]),
    "impact_bark": ("S252>131/15/72 + R689,1370,2460/12/53 + N370-2500/8/49 + N320-3140/21/185", [-11, -6, -3, 0]),
    "pot_throw": ("N140-1100/33/59 + S732>173/51/68 + N1180-4040/57/67 + N290-5250/92/78 + Q707/94/77", [-6, -9, -7, -1, -2]),
    "throw_release": ("N195-1430/19/58 + S620>145/20/36 + N1800-4700/4/14@38 + N390-2040/84/83 + Q530/86/80", [-5, -9, -5, 0, -4]),
    "fighter_grab": ("R506,1042,2730/1/30 + S215>542/24/56 + N920-4810/3/41 + Q612/24/73", [0, -3, -2, -4]),
    "staff_body": ("N530-5500/2/49 + R602,1470,3290/1/57 + S234>120/14/47 + N450-4280/24/91", [-1, -4, -7, 0]),
    "ceramic_break": ("N1200-9300/2/72 + R914,2360,3510,4900/1/74 + N320-1430/5/99 + N770-6040/13/144", [-1, -7, -3, 0]),
}


def samples(ms):
    return round(ms * RATE / 1000)


def db(level):
    return 10 ** (level / 20)


def unit(x):
    return x / max(1e-12, abs(x).max())


def loudness(x):
    """400 ms K-weighted stereo LUFS (mono duplicated at unity)."""
    block = x[:samples(400)]
    for f, q, gain in ((1500, 1 / np.sqrt(2), 4), (38, .5, 0)):
        a = 10 ** (gain / 40)
        w = 2 * np.pi * f / RATE
        c = np.cos(w)
        s = np.sin(w) / (2 * q)
        if gain:
            v = 2 * np.sqrt(a) * s
            b = a * np.array([a+1+(a-1)*c+v, -2*(a-1+(a+1)*c), a+1+(a-1)*c-v])
            d = [a+1-(a-1)*c+v, 2*(a-1-(a+1)*c), a+1-(a-1)*c-v]
        else:
            b = [(1+c)/2, -1-c, (1+c)/2]
            d = [1+s, -2*c, 1-s]
        block = signal.lfilter(b, d, block)
    return float(-.691 + 10 * np.log10(2 * (block @ block) / samples(400)))


class Take:
    def __init__(self, event, index):
        self.name = event["id"]
        self.rng = np.random.Generator(np.random.PCG64(0xD0A0 + 256 * crc32(self.name.encode()) + index))
        p = event["proposal"]
        # Split the cents allowance between the recording and playback.
        self.cents = self.rng.uniform(-.75, .75) * p["jitter_cents"]
        self.pitch = 2 ** (self.cents / 1200)
        self.output = np.zeros(samples(2200))
        self.length = 0
        self.loop = LOOPS.get(self.name, 0)
        recipe = p["recipe"]
        self.recipe(*SHAPES.get(self.name, (recipe, [0, -4, -8][:recipe.count("+")+1])))
        if "steps" in p:
            self.bell(p["steps"][index])

    def add(self, x, gain, delay):
        i = samples(delay)
        j = min(len(self.output), i + len(x))
        self.output[i:j] += db(gain) * unit(x)[:j-i]
        self.length = max(self.length, j)

    def burst(self, spec, attack, decay, gain, delay=0):
        kind, arg = spec[0], spec[1:]
        n = samples(min(2200, attack + 4.1 * decay))
        t = np.arange(n) * (1000 / RATE)
        env = np.sin(np.minimum(t / attack, 1) * np.pi / 2)**2
        env *= np.exp(-np.maximum(t - attack, 0) / decay)
        if kind == "S":
            first, last = map(float, arg.split(">"))
            freq = first * (last / first)**np.minimum(1, t / (attack + decay))
            x = np.sin(2 * np.pi * self.pitch * np.cumsum(freq) / RATE)
        elif kind == "R":
            x = np.zeros(n)
            for k, f in enumerate(map(float, arg.split(","))):
                x += .60**k * np.sin(2*np.pi*f*self.pitch*t/1000) * np.exp(-.15*k*t/decay)
        elif kind == "N":
            band = np.array(arg.split("-"), float) * self.pitch
            filt = signal.butter(2, band, "bandpass", fs=RATE, output="sos")
            x = signal.sosfilt(filt, self.rng.standard_normal(n))
        else:
            assert kind == "Q"
            x = signal.lfilter(*signal.iirpeak(float(arg)*self.pitch, self.rng.uniform(3, 9),
                                              fs=RATE), self.rng.standard_normal(n))
        self.add(x * env, gain, delay)

    def recipe(self, recipe, levels):
        for entry, gain in zip(recipe.split(" + "), levels, strict=True):
            body, _, delay = entry.partition("@")
            spec, a, d = body.split("/")
            if spec.startswith("G"):
                count, band = spec[1:].split(":")
                lo, hi = map(float, band.split("-"))
                start, end = map(float, delay.split("-"))
                for _ in range(int(count)):
                    f = np.exp(self.rng.uniform(np.log(lo), np.log(hi)))
                    u = self.rng.random()
                    self.burst(f"Q{f}", float(a), float(d), gain-9*u, start+(end-start)*u)
            else:
                self.burst(spec, float(a), float(d), gain, float(delay or 0))

    def bell(self, step):
        self.output.fill(0)
        for f, level in zip(step["modes_hz"], (-11, -13, 0)):
            self.burst(f"R{f}", 2, 36, level)
        self.burst("N2700-8000", 1, 6, -11)
        self.burst("N380-2100", 2, 24, -5)
        self.burst("R690,1380", 5, 27, -6)
        self.burst("R280,560", 8, 26, -9)
        for delay, hz in step["echoes"]:
            self.burst(f"R{hz}", 2, 49, -4, delay)

    def finish(self, target):
        n = samples(self.loop) if self.loop else self.length + samples(32)
        dry = self.output[:n]
        # Small comb and two damped early reflections.
        mix = dry.copy()
        for ms, amount in ((1.9, .105), (12, -.082), (29, .058)):
            i = samples(ms)
            mix[i:] += signal.lfilter([amount*.55], [1, -.45], dry[:-i])
        if self.name == "lightning_hold":
            # The compact ball pulses after the initial electrical surge.
            t = np.arange(n)/RATE
            mix *= 1 - .66*np.exp(-((t-.224)/.062)**2) + .12*np.sin(2*np.pi*9*t)
        mix = np.tanh(unit(mix) * 1.26)
        fade = samples(85 if self.loop else 15)
        if self.loop:
            # Equal-power splice into a cycle with the attack outside the loop.
            start = n // 2
            w = np.linspace(0, np.pi/2, fade)
            mix[-fade:] = mix[-fade:]*np.cos(w) + mix[start-fade:start]*np.sin(w)
        else:
            mix[-fade:] *= np.linspace(1, 0, fade)
        mix *= min(db(target + self.rng.uniform(-.75, .75) - loudness(mix)), .77 / abs(mix).max())
        return np.rint(mix * 32767).astype("<i2")


def render(event):
    name, p, m = event["id"], event["proposal"], event["median"]
    muted = event["confidence"] == "C"
    priority = 4 if name in PROTECTED or name in LOOPS else 3
    if event["group"] == "Movement" or name in SOFT or muted:
        priority = 1 if muted or name in SOFT else 2
    target = round(m["lufs_400"] - 11 + TRIM.get(name, 0) - 7*muted, 2)
    row = {key: event[key] for key in ("id", "group", "layers", "confidence")}
    row.update(takes=0, files=[], lufs=m["lufs_400"], target_lufs=target,
               onset_offset_ms=m["offset_ms"], retrigger_ms=p["retrigger_ms"],
               jitter_cents=p["jitter_cents"] / 4, priority=priority, muted=muted)
    if name in VOICE:
        row["voice_id"] = VOICE[name]
        return row
    details = []
    for i in range(p["takes"]):
        take = Take(event, i)
        data = take.finish(target)
        assert data.nbytes + 44 < 300000
        file = f"{name}_{i+1}.wav"
        wavfile.write(OUT / file, RATE, data)
        row["files"].append(file)
        if take.loop:
            row["loop_begin"] = len(data)//2
        x = data.astype(float)/32768
        freq, power = signal.welch(x, RATE, nperseg=1024)
        details.append(dict(lufs=round(loudness(x), 2), cents=round(take.cents, 2),
                            brightness=round(float(freq @ power / power.sum()))))
    row.update(takes=len(details), variants=details)
    return row


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    rows = {e["id"]: render(e) for e in json.loads(STUDY.read_text())}
    (OUT / "sfx_manifest.json").write_text(json.dumps(rows, indent=2, ensure_ascii=False) + "\n")
    size = sum(path.stat().st_size for path in OUT.glob("*.wav"))
    print(len(rows), "events,", sum(r["takes"] for r in rows.values()), "takes,", size, "bytes")
    assert size < 15_000_000
