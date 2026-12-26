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
STUDY = ROOT / "game/tests/fixtures/audio/events_sfx.json"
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
    "whip_wuff": 7, "punch_light": -13, "wall_slam": -4,
    "combo_ping": -8, "star_zip": -10, "star_hit": -2, "ko_rays": -5,
    "pot_body": -3, "ceramic_break": -3, "ceramic_scatter": -5,
    "lightning_bass": -4, "lightning_zap": -2, "slam_boom": -3, "slam_crack": -2,
    "lightning_hold": -7, "meditate_pulse": -6, "land_plank": -14, "land_hard": -11,
    "pot_throw": -6, "staff_sweep": -6, "staff_throw": -5, "target_debris": -4,
}
# Narrow leading transients precede the broadband study edge. Keep the
# measured offset intact so the same lead applies to per-recording cues.
LEAD_MS = {"ceramic_break": 60, "lightning_zap": 46}
LOOPS = {"lightning_hold": 796, "meditate_start": 864, "slam_charge": 500}
PROTECTED = {"slam_crack", "slam_boom", "lightning_zap", "combo_ping",
             "firefly_contact", "wall_slam", "ko_hit", "fish_goal", "ring_out"}
SOFT = {"target_debris", "ceramic_scatter", "ko_rays", "staff_sweep", "whip_wuff"}


# Second-stage shaping. A short direct contact remains at t=0 even when the
# strongest energy arrives later. No sustained vowels in the impact layers.
SHAPES = {
    "jump": ("N195-1220/27/34 + S179>522/36/38 + N1280-3680/37/32 + R145,366/44/27", [-3, -2, -7, -6]),
    "firefly_launch": ("N186-1190/28/115 + S123>862/98/128 + N1320-5710/98/153 + R74,124/99/120 + N65-232/52/139@38 + Q625/37/100@115 + N1770-7870/32/145@105", [-5, -6, -4, -1, -1, -5, -5]),
    "pot_lift": ("R426,885,2605/1/19 + S272>504/16/39 + N680-4460/2/37 + R841,1685/12/53", [-3, -4, 0, -5]),
    "fish_land": ("N215-1470/4/28 + S348>136/15/21 + N1380-5390/4/19@18 + R82,152/14/22", [-2, -7, -1, -4]),
    "slam_down": ("N340-4200/24/38 + S883>185/24/40 + N510-6100/77/55 + R79,303/75/50 + Q810/72/51", [-6, -9, -1, -4, 0]),
    "lightning_summon": ("S187>69/24/57 + N65-550/24/39 + G21:1100-5940/1/8@5-370 + Q532/30/36 + R79/39/31 + N421-3410/37/26", [-5, -1, -10, -2, -4, -6]),
    "nunchaku_fold": ("N1540-8280/1/29 + R1500,3150,5280/1/24 + R1910,3970/1/14@21 + N590-3020/12/52 + R843/18/48", [-3, -4, -6, 0, -5]),
    "target_debris": ("N270-2780/3/38 + G16:970-7930/1/12@87-344 + R421,935/1/20@43 + N1410-8650/27/21 + R100,241/20/47", [-2, -8, -5, 0, -4]),
    "fish_pickup": ("S247>515/13/42 + N420-3700/3/26 + R638,1294/2/17 + N310-2600/43/76 + R770,1710/41/76", [-5, -3, -7, 0, -5]),
    "lightning_throw": ("S721>157/18/41 + N210-1420/15/43 + N1630-5110/23/24 + R73,128/42/50 + Q561/38/52", [-6, -2, -6, -4, 0]),
    "aerial_strike": ("N210-1500/20/38 + S746>163/28/42 + R392/3/24 + N1700-9770/8/38 + R98,72/24/45 + R7760,9100/3/33@17 + Q1610/12/45@39", [0, -7, -7, -4, -2, -13, -4]),
    "acrobatics_pad": ("R668,744,2954,3529/2/42 + S451>940/21/34 + N550-4960/29/40 + R112/19/54", [0, -5, -7, -8]),
    "swing_pass": ("N243-1400/86/24 + S626>202/108/22 + N1300-5810/117/23 + Q460/109/21", [-4, -6, -6, 0]),
    "land_hard": ("N240-1780/6/72 + R502,1056,2460/1/33 + S218>86/19/71 + Q422/39/99 + N610-5230/32/73", [-3, -5, -8, 0, -12]),
    "staff_target": ("R1210,2640,3810/2/87 + N400-6250/4/79 + G6:1400-6720/1/16@34-207 + R202,421,935/58/116 + R73,141/45/139 + N7050-9720/62/103 + R8430/4/41@16", [-6, -5, -5, -2, -3, -6, -14]),
    "firefly_chain": ("N210-4520/10/69 + S207>102/21/51 + N1620-8530/2/22 + N620-4980/74/145 + R78,170/58/178 + N1720-9250/36/138@87 + R1870,3680/46/88@22 + R8680,9540/3/29@10", [-4, -5, -5, -1, -3, -6, -7, -12]),
    "staff_sweep": ("N260-1540/37/53 + N1850-4950/38/46 + S932>211/39/43 + N450-5060/76/99 + S134>74/43/70 + N1130-5300/49/76@87", [-5, -6, -7, -2, -6, 0]),
    "ledge_catch": ("R604,1288/1/29 + S238>594/12/34 + N1200-4760/1/18 + N310-4870/13/71 + R890,1420/18/57", [-3, -6, -7, -5, 0]),
    "ring_out": ("N480-3720/2/29 + S173>62/17/52 + S626>117/92/134@66 + R62,58/59/121 + N150-5000/40/62", [-4, -7, -12, 0, -9]),
    "lightning_hold": ("R124,248,372,620/14/1140 + N57-398/37/900 + G35:800-5320/1/9@5-920 + R65,125/50/96", [-7, -7, -10, -1]),
    "torso_contact": ("N430-2160/4/43 + S333>214/15/34 + R521/1/25 + N1050-4240/96/23 + R1010,2390/98/22", [-5, -13, -9, 0, -5]),
    "low_contact": ("N330-2900/5/60 + R336,745/1/22 + S188>82/29/67 + N390-3200/72/80 + R577,1041/65/67", [-1, -7, -12, 0, -4]),
    "gold_break": ("N510-7400/2/59 + R909,2026,3615/1/36 + G9:1700-8500/1/13@43-320 + N230-2190/28/108 + R172,368/13/55", [-3, -4, -5, 0, -6]),
    "star_throw": ("N730-5560/9/25 + S2990>911/15/27 + N3560-9660/6/16 + N820-9340/85/31 + S423>127/72/36 + R890,1760/83/33", [-6, -11, -10, 0, -5, -3]),
    "respawn": ("S269>844/38/69 + N1100-5400/45/81 + R524,1066/1/33 + N160-2140/91/127 + R139,415/95/122 + N80-330/29/129@72 + N740-8010/41/103@99", [-8, -8, -6, -2, -3, -1, -7]),
    "ball_ko": ("S211>62/28/48 + N241-3700/3/52 + R466,1450/1/24 + Q300/30/35", [-3, -1, -4, 0]),
    "staff_lift": ("R432,949,2143/1/9 + S280>534/5/10 + N510-6010/1/9 + R227,483/4/11", [-2, -5, 0, -3]),
    "meditate_pulse": ("N1330-6530/24/39 + S1491>612/23/37 + R419,1348/23/75 + R184,92/34/108", [-6, -14, -4, 0]),
    "statue_pickup": ("S456>934/18/36 + R743/25/36@10 + N650-4180/33/58 + R72/30/46 + R743,667/41/64@124 + R3529/14/38@10 + R667/22/39@9 + R4581/7/19@17", [-16, 0, -20, -1, -10, -12, -7, -12]),
    "star_zip": ("R9504,4752/1/19 + N5050-9750/3/11 + S1540>685/10/22 + N280-2970/3/23", [0, -5, -5, -4]),
    "target_spawn": ("R90,523,1066,3191/1/66 + S506>128/13/39 + N690-5300/3/22 + R90,186/13/74", [-7, -9, -15, 0]),
    "staff_throw": ("N240-2800/9/72 + S842>220/24/41 + R675,1930/1/14 + N1270-5430/12/117 + R224,448/12/92 + N105-340/14/133 + Q2770/27/105@53 + N1250-9350/7/51", [-3, -7, -8, -4, -8, 0, -3, -9]),
    "star_hit": ("R1134,2540,4220/1/82 + N1450-10100/1/47 + N245-1480/16/74 + R89,168/51/108 + R9504/4/41@64", [-5, -3, -3, 0, -9]),
    "noodles": ("S891>221/23/82 + N160-1790/17/183 + R91,485,2332/4/73@105 + N730-3740/67/144 + S71>118/11/134 + Q140/23/161@71 + R755,1760/34/116@127", [-6, 0, -3, -6, -5, -1, -5]),
    "ko_rays": ("S930>193/28/41 + R243,381,570/9/59 + N1740-9010/26/39 + N230-1810/17/46", [-4, -3, -6, 0]),
    "target_bare": ("R1120,2310,3750/2/84 + N525-3990/3/65 + S404>157/16/33 + R70,132/21/85 + R8790,5520/3/42@12 + R132,282/12/67@10 + N6570-9950/9/77@7", [-4, -4, -6, 0, -8, -6, -4]),
    "whip_snap": ("N1560-3100/3/32 + R2110,2255,2480/2/18 + N3460-7850/1/11 + N960-2920/3/33@41 + R2255,2480/4/25@44", [-3, -5, -7, 0, -4]),
    "swing_pop": ("R632,558,981/2/16 + S702>434/8/24 + N450-3450/1/12 + N1050-4350/11/22", [0, -3, -4, -5]),
    "nunchaku_swing": ("S745>158/20/33 + N221-1740/12/42 + N2100-6770/6/23 + N690-4130/43/43", [-6, -3, -4, 0]),
    "land_soft": ("S242>129/12/42 + R492,1103/1/23 + N430-3430/1/32 + Q444/7/48 + R940,1520/8/36@60", [-4, -3, -2, -2, -7]),
    "slam_charge": ("N1200-6750/16/51 + S271>800/56/69 + R153,306/35/469 + R77,41/30/173 + N1730-6880/47/124@146", [0, -6, -7, -5, -12]),
    "slam_crack": ("N1770-8460/7/65 + N432-2340/12/98 + R438,923/1/31 + N1610-3690/15/90", [1, -3, -6, -1]),
    "slam_boom": ("S159>53/17/34 + R52,61/38/34 + N38-320/30/92 + N470-5260/25/74 + R53/60/188@99", [-5, 0, -8, -8, -11]),
    "head_contact": ("N1600-7850/1/19 + R780,1660,3290/1/28 + N310-2770/78/83"
                     " + R224,365,582/75/42 + N120-425/85/65", [-9, -6, 0, -9, -7]),
    "pot_body": ("S209>101/16/84 + N210-1420/4/108 + R334,750,1650/3/62 + N820-6570/14/135", [-10, -1, -7, 0]),
    "gold_pickup": ("S310>611/12/66 + R561,1314,3110/1/26 + N760-7060/6/61 + S156>75/5/47", [-4, -3, 0, -6]),
    "firefly_contact": ("N1850-10130/5/58@4 + S241>87/15/30 + N920-7450/9/74@223 + R88,174/36/198 + N260-2650/35/215 + N1850-4970/1/22", [-3, -4, -6, 1, 0, -6]),
    "land_plank": ("R254,575,1040/2/31 + S244>126/8/40 + N600-3610/1/15 + R772,481/38/87 + N520-4760/31/65", [-4, -11, -6, 0, -7]),
    "ball_deflect": ("R827,1810,3700/1/27 + N1300-7900/2/14 + S492>912/13/20 + R73,140/51/20 + N240-1430/29/30", [-8, -13, -9, 0, -4]),
    "fish_goal": ("S163>49/29/144 + N75-1050/8/92 + S678>1510/115/162@77 + R54,110/66/452 + N540-4210/77/407 + R218,432/113/338@207 + N49-202/53/373@105", [-5, -3, -6, -4, -3, -8, 1]),
    "punch_rise": ("N320-2150/5/88 + R410,905/1/33 + N205-497/54/89@25 + N540-3410/107/118 + R532,1275/99/78", [-6, -7, -11, 0, -7]),
    "kick_launch": ("N210-2250/5/82 + N1400-4420/79/128@33 + N86-231/63/127 + N307-1460/107/155 + R408,871/112/110", [-2, 1, -4, 0, -7]),
    "combo_follow": ("N590-4480/3/45 + R680,1470/1/19 + N257-590/16/37 + N290-2840/71/69", [-2, -5, -8, 0]),
    "juggle_hit": ("N312-3420/3/49 + N130-273/17/61 + R473,1210/2/20 + N370-3910/58/114 + R78/52/139", [-4, -7, -6, 0, -5]),
    "impact_bark": ("S252>131/15/72 + R689,1370,2460/12/53 + N370-2500/8/49 + N320-3140/21/185", [-11, -6, -3, 0]),
    "pot_throw": ("N140-1100/33/59 + S732>173/51/68 + N1180-4040/57/67 + N290-5250/109/115 + Q707/105/83 + Q483/41/87 + N1320-5340/38/91@108", [-5, -9, -8, -3, -4, -1, -2]),
    "throw_release": ("N195-1430/19/58 + S620>145/20/36 + N1800-4700/4/14@38 + N390-2040/84/83 + Q530/86/80", [-5, -9, -5, 0, -4]),
    "fighter_grab": ("R506,1042,2730/1/30 + S215>542/24/56 + N920-4810/3/41 + Q612/24/73", [0, -3, -2, -4]),
    "staff_body": ("N530-5500/2/49 + R602,1470,3290/1/57 + N141-381/14/47 + N450-4280/24/91", [-1, -4, -7, 0]),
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


# Duration includes the acoustic release. Retain time for re-strikes and
# late pieces beyond the first packet measured by the study.
CONTACT = {"punch_light", "kick_body", "wall_slam", "ko_hit", "ceramic_break", "lightning_zap"}
TAIL_END_MS = {
    "punch_light": 299, "kick_body": 504, "wall_slam": 798, "ko_hit": 896,
    "ceramic_break": 1030, "lightning_zap": 1360, "lightning_bass": 760,
    "kick_launch": 417, "slam_crack": 426,
    "slam_boom": 390, "ceramic_scatter": 263, "statue_pickup": 275,
    "target_debris": 295, "firefly_contact": 539, "firefly_chain": 412,
    "fish_goal": 943, "ring_out": 414, "lightning_summon": 234,
    "meditate_pulse": 209, "swing_pop": 119, "impact_bark": 305,
    "staff_lift": 82, "whip_wuff": 208, "star_zip": 114,
}

# Quiet, secondary impacts. (delay range, lower mode, gain, decay).
# Different materials have different contact sequences and dispersion.
RATTLES = {
    "punch_rise": (30, 65, 438, -8, 30),
    "combo_follow": (50, 90, 692, -9, 16),
    "torso_contact": (19, 35, 522, -8, 20),
    "juggle_hit": (35, 75, 480, -7, 26),
    "kick_launch": (48, 70, 410, -8, 38),
    "fighter_grab": (21, 42, 512, -7, 13),
    "land_hard": (17, 33, 375, -7, 24),
    "pot_body": (12, 33, 735, -7, 38),
    "staff_body": (28, 56, 1470, -8, 41),
    "ball_deflect": (10, 28, 827, -9, 16),
    "nunchaku_swing": (29, 52, 782, -7, 25),
    "target_bare": (24, 48, 1150, -8, 33),
    "star_hit": (58, 83, 2500, -9, 34),
    "firefly_contact": (80, 123, 1230, -10, 42),
    "slam_crack": (55, 88, 914, -8, 28),
}


FOLLOW = {
    "combo_follow": ("N1510-5200/16/65@77 + R813,1690/2/32@87", [0, -6]),
    "torso_contact": ("R995,1560/2/23@43", [-8]),
    "juggle_hit": ("N60-255/29/132@62 + Q2200/17/112@102 + N3820-6640/12/57@36", [-3, -3, -10]),
    "throw_release": ("Q470/44/75@21 + N270-3450/35/99@88 + Q432/46/100@62 + N2150-4920/24/48@96 + N85-245/48/98@22", [0, -3, -1, -6, -5]),
    "fighter_grab": ("R531,1004/4/52@72 + N3100-6100/2/19@82", [-7, -9]),
    "pot_body": ("N990-3240/27/98@91 + R863,1650/25/96@68", [0, -7]),
    "staff_body": ("N1250-4040/26/88@88 + R2418,3810/4/69@96 + R7360,8680/3/43@31", [-1, -8, -14]),
    "nunchaku_swing": ("R745,855/5/28@15", [-6]),
    "star_hit": ("N681-7304/31/99@71 + R2210,4030/2/71@74", [-1, -6]),
    "target_bare": ("N1950-3530/20/78@84 + R3140,4560/4/63@86 + N7000-9800/11/48@68 + R8130,9410/3/35@33", [-5, -12, -9, -11]),
    "firefly_contact": ("N1700-7200/19/139@80 + Q88/48/148", [-3, -1]),
    "slam_crack": ("N2100-5270/34/97@56 + R2470,3970/3/62 + N2440-9270/17/139@103", [-2, -10, -8]),
}


# Direct edge relative to the body peak. For softer touches the audible
# difference is primarily in the release, not the high octave.
IMPACT_EDGE = {
    "swing_pop": -22, "punch_rise": -33, "kick_launch": -37, "combo_follow": -34,
    "torso_contact": -26, "juggle_hit": -14, "fighter_grab": -35, "throw_release": -51,
    "staff_body": -23, "pot_body": -23, "target_bare": -24, "star_hit": -11,
    "land_hard": -36, "ball_deflect": -29, "nunchaku_swing": -34,
    "head_contact": -25, "low_contact": -27, "aerial_strike": -27,
}


EXTENDED = set(IMPACT_EDGE) | {"statue_pickup", "firefly_contact", "slam_crack", "whip_wuff"}


def taper(length):
    """Smooth pressure release with zero slope at both ends."""
    return np.cos(np.linspace(0, np.pi/2, length))**2


def filter_band(x, low, high, order=2):
    return signal.sosfilt(signal.butter(order, [low, high], "bandpass", fs=RATE, output="sos"), x)


class Take:
    def __init__(self, event, index):
        self.name = event["id"]
        self.rng = np.random.Generator(np.random.PCG64(0xD0A0 + 256 * crc32(self.name.encode()) + index))
        p = event["proposal"]
        self.cents = self.rng.uniform(-.75, .75) * p["jitter_cents"]
        self.pitch = 2 ** (self.cents / 1200)
        self.loop = LOOPS.get(self.name, 0)
        duration = event["median"]["duration_ms"]
        if event["confidence"] == "C":
            duration = np.clip(duration + 29, 77, 110)
        else:
            duration += 60
        end = self.loop or TAIL_END_MS.get(self.name, duration)
        if "steps" in p:
            step = p["steps"][index]
            end = max([0] + [d for d, _ in step["echoes"]]) + 193
        if self.name in EXTENDED and self.name != "whip_wuff":
            end += 142
        self.output = np.zeros(samples(end))
        self.exciter = np.zeros_like(self.output)
        if "steps" in p:
            self.bell(step)
        elif self.name in CONTACT or self.name in ("ceramic_scatter", "lightning_bass", "whip_wuff"):
            getattr(self, self.name)()
        else:
            recipe = p["recipe"]
            self.recipe(*SHAPES.get(self.name, (recipe, [0, -4, -8][:recipe.count("+")+1])))
            if self.name in RATTLES:
                a, b, f, level, decay = RATTLES[self.name]
                delay = self.rng.uniform(a, b)
                self.burst(f"R{f},{2.14*f},{3.66*f}", .65, decay, level, delay)
                self.burst(f"N{f}-{min(9700, 5*f)}", .42, 6, level-2, delay)
                self.burst("R1340,2310,3060", .6, 17, -12)
            if self.name in FOLLOW:
                self.recipe(*FOLLOW[self.name])
            if self.name == "statue_pickup":
                self.edge(-64)
            if self.name in IMPACT_EDGE:
                self.edge(IMPACT_EDGE[self.name])
                if self.name == "swing_pop":
                    self.burst("N1290-11600", 21, 31, -15)
                if self.name in RATTLES:
                    f = RATTLES[self.name][2]
                    self.grains(4, 67, 6, f*1.3, min(5*f, 5900), -13, 10)

    def add(self, x, gain, delay, *, direct=False):
        i = samples(delay)
        n = min(len(x), len(self.output)-i)
        if n <= 0:
            return
        destination = self.exciter if direct else self.output
        destination[i:i+n] += db(gain)*unit(x[:n])

    def drift(self, t, spacing):
        grid = np.arange(0, t[-1]+spacing, spacing)
        return np.interp(t, grid, self.rng.uniform(-1, 1, len(grid)))

    def mode(self, t, f, decay, fixed):
        """Detuning with strain, beating and a noisy forcing term for bass modes."""
        low = f < 310
        cents = self.rng.uniform(-1, 1) * (0 if fixed else 15)
        f *= self.pitch * 2**(cents/1200)
        bend = 0 if fixed else (.16 if low else .018)
        wander = self.drift(t, 26 if low else 14)
        hz = f*(1 + bend*(np.exp(-t/(.51*decay))-.39+.36*wander))
        phi = 2*np.pi*np.cumsum(hz)/RATE
        x = np.sin(phi+self.rng.uniform(-.65, .65))
        x *= 1 + .13*self.drift(t, 18)
        if low and not fixed:
            driven = signal.lfilter(*signal.iirpeak(f, self.rng.uniform(3, 6), fs=RATE),
                                    self.rng.standard_normal(len(t)))
            x = .47*x + .53*driven/max(driven.std(), 1e-8)
        return x

    def burst(self, spec, attack, decay, gain, delay=0, *, fixed=False, length=None, direct=False):
        kind, arg = spec[0], spec[1:]
        if not fixed:
            attack *= self.rng.uniform(.91, 1.09)
            decay *= self.rng.uniform(.92, 1.08)
            gain += self.rng.uniform(-.75, .75)
        n = min(samples(length or (attack + 5*decay)), len(self.output) - samples(delay))
        if n < 3:
            return
        t = np.arange(n) * (1000 / RATE)
        env = np.sin(np.minimum(t / attack, 1) * np.pi / 2)**2
        env *= np.exp(-np.maximum(t - attack, 0) / decay)
        # Each resonator dies independently. A final master fade alone leaves
        # clicks when a short layer ends in the middle of a longer one.
        if not self.loop or n < len(self.output)-samples(delay):
            release = min(n//2, samples(max(38, .94*decay)))
            env[-release:] *= taper(release)
        if kind == "S":
            first, last = map(float, arg.split(">"))
            # Continue through the nominal endpoint instead of holding it.
            ratio = np.log(last/first)
            u = t/(attack+decay)
            freq = first*np.exp(ratio*(1-np.exp(-1.12*u))*1.32)
            freq *= 1+.04*self.drift(t, 11)
            x = np.sin(2*np.pi*self.pitch*np.cumsum(freq)/RATE)
            if min(first, last) < 160:
                x *= np.exp(-.95*t/decay)
        elif kind == "R":
            x = np.zeros(n)
            for k, f in enumerate(map(float, arg.split(","))):
                x += .64**k * self.mode(t, f, decay, fixed)*np.exp(-.19*k*t/decay)
        elif kind == "N":
            lo, hi = np.array(arg.split("-"), float) * self.pitch
            x = filter_band(self.rng.standard_normal(n), lo, hi, 3)
            # Irregular changing contact pressure instead of a constant noise band.
            x *= 1+.24*self.drift(t, 4)+.18*self.drift(t, 20)
        else:
            assert kind == "Q"
            x = signal.lfilter(*signal.iirpeak(float(arg)*self.pitch, self.rng.uniform(3, 7),
                                              fs=RATE), self.rng.standard_normal(n))
        self.add(x*env, gain, delay, direct=direct)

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

    def shell(self, level=-12):
        self.burst("R1290,2240,3070", .55, 18, level)
        self.burst("N1300-3280", .45, 5, level+1)

    def membrane(self, start, end, fall_ms, decay, length, gain, drive=0):
        t = np.arange(samples(length)) * 1000 / RATE
        # An elastic membrane continues to lose tension through release.
        bend = np.expm1(-2.1*t/fall_ms)/np.expm1(-2.1)
        hz = start + (end-start)*bend
        jitter = .011 if start > 500 else .046
        hz *= self.pitch * (1+jitter*self.drift(t, 9))
        x = np.sin(2*np.pi*np.cumsum(hz)/RATE)
        if drive:
            x = np.tanh(x*db(drive))
        env = np.exp(-t/decay)*np.minimum(1, t/1.8)**2
        release = (len(t)+1)//2
        env[-release:] *= taper(release)
        self.add(x*env, gain, 0)

    def pressure(self, start, floor, decay, gain):
        """Short, lightly swept pressure wave coupled to the body resonance."""
        t = np.arange(samples(5*decay))*1000/RATE
        hz = floor + (start-floor)*np.exp(-t/(.42*decay))
        hz *= self.pitch * (1+.032*self.drift(t, 12))
        wave = np.sin(2*np.pi*np.cumsum(hz)/RATE)
        wave *= (1-np.exp(-t/1.4))*np.exp(-t/decay)
        wave[-samples(decay):] *= taper(samples(decay))
        self.add(wave, gain, 0)
        self.burst("N145-425", 2, 1.25*decay, gain+9)
        self.burst("Q287", 2.2, decay, gain+6)

    def edge(self, level, delay=0):
        """Short collision exciter. The upper octave dies before the body."""
        self.burst("N2300-15500", .23, self.rng.uniform(.65, 1.25), level, delay, direct=True)
        self.burst("N7600-13500", .41, self.rng.uniform(7, 14), level-5, delay, direct=True)

    def grains(self, start, span, count, lo, hi, level, fall, *, slope=1.5):
        """Poisson shot noise. Scattering rate and strike energy fall separately."""
        # Invert the integrated rate conditional on the event count.
        u = self.rng.random(self.rng.poisson(count))
        times = -np.log1p(u*np.expm1(-slope))/slope
        for a in times:
            delay = start + span*a
            f = self.rng.uniform(lo, hi)
            gain = level + self.rng.uniform(-4, 2) - fall*a
            # Local scraping, followed by a pair of bending modes. Limit
            # upper modes below Nyquist even at the highest playback pitch.
            self.burst(f"N{.58*f}-{min(14700, 1.8*f)}", .33, self.rng.uniform(.8, 2.5),
                       gain, delay)
            self.burst(f"R{f},{f*self.rng.uniform(1.22, 1.73)}", .52,
                       self.rng.uniform(3, 10), gain-5, delay)

    def whip_wuff(self):
        # Leave the peak close to contact and keep air moving past the
        # nominal 90 ms wind-up, even at the fastest playback pitch.
        t = np.arange(len(self.output))*1000/RATE
        peak = self.rng.uniform(68, 79)
        envelope = np.sin(np.minimum(1, t/peak)*np.pi/2)**1.8
        envelope *= np.exp(-np.maximum(0, t-peak)/29)
        for lo, hi, gain in ((1220, 4380, 0), (3650, 7800, -7), (7300, 12700, -12)):
            noise = filter_band(self.rng.standard_normal(len(t)), lo, hi, 4)
            self.add(noise*envelope*(1+.15*self.drift(t, 8)), gain, 0)

    def punch_light(self):
        self.pressure(181, 112, 19, -18)
        self.burst("N1300-4880", .72, 11, 1)
        self.burst("N510-3980", 1, 24, 0)
        self.burst("Q370", 1.3, 23, -5)
        self.burst("R370,846,1026", 1.2, 17, -7)
        self.burst("Q846", 2, 32, -4, 3)
        self.burst("N4550-7190", 1, 25, -11)
        self.burst("N1150-4300", 10, 72, -8, 8)
        self.shell(-12)
        self.edge(-15.5)
        self.grains(2, 48, 7, 1200, 4100, -7, 7)

    def kick_body(self):
        self.pressure(193, 104, 39, -19)
        self.burst("N480-3420", 1.2, 39, -1)
        self.burst("N248-730", 3.5, 46, -9)
        self.burst("N1400-4200", .8, 28, 1)
        for freq, level in [(600, -9), (1900, -3), (3400, -5), (4500, -10)]:
            self.burst(f"Q{freq}", 3, 42, level, self.rng.uniform(2, 8))
        self.burst("R591,1131,1860", 2, 30, -8)
        self.burst("R1905,3410,4526", 1.3, 32, -9)
        self.burst("N3960-6250", 3, 28, -11)
        self.burst("N1030-4430", 17, 113, -10, 12)
        self.shell()
        self.edge(-27)
        self.grains(4, 83, 15, 1700, 4310, -4, 10)
        self.grains(85, 194, 13, 1400, 3750, -15, 12)

    def wall_slam(self):
        rebound = self.rng.uniform(223, 237)
        for at, gain in [(0, 0), (rebound, -3)]:
            self.burst("N83-249", 2.5, 48, gain, at)
            self.burst("Q185", 4, 55, gain-1, at)
            self.burst("R292,500,812", 1, 39, gain-6, at)
            self.burst("N330-2340", 1.3, 38, gain-2, at)
        self.burst("Q76", 6, 97, -3)
        self.burst("N1700-4750", 1, 18, 1)
        self.shell()
        self.edge(-28.5)
        # The wall yields until the bounce. Strain releases quickly while
        # dislodged chips keep striking, with a few much later returns.
        t = np.arange(len(self.output))*1000/RATE
        crush = filter_band(self.rng.standard_normal(len(t)), 1730, 4900, 4)
        crush *= (1-np.exp(-t/4))*np.exp(-np.maximum(0, t-245)/18)
        self.add(crush*(1+.42*self.drift(t, 6)), 1, 0)
        self.burst("Q2500", 24, 150, -1, length=340)
        self.burst("N700-3340", 46, 123, -3, length=342)
        self.burst("Q750", 31, 105, -4, 11, length=315)
        self.grains(4, 260, 47, 1250, 4070, -2, 2, slope=.53)
        self.grains(268, 355, 16, 2350, 4430, -22, 15)
        self.burst("N2460-4390", 47, 184, -18, 247)

    def ko_hit(self):
        # A swept membrane with lossy, inharmonic modes and random tension.
        # 150 -> 75 Hz in 120 ms. A later compression excites the same skin
        # near the measured 140 Hz partial. No sustained bass oscillator.
        t = np.arange(len(self.output))*1000/RATE
        freq = 69 + 81*np.exp(-t/46)
        for ratio, gain, decay in ((1, 0, 90), (1.53, -5, 83), (2.17, -9, 61), (3.44, -12, 54)):
            hz = freq*ratio*self.pitch*(1+.061*self.drift(t, 11))
            phase = 2*np.pi*np.cumsum(hz)/RATE
            wave = np.sin(phase+self.rng.uniform(-1, 1))*(1+.19*self.drift(t, 8))
            shape = (1-np.exp(-t/6))*np.exp(-t/decay)
            self.add(np.tanh(db(3)*wave)*shape, gain, 0)
        self.burst("N70-240", 14, 76, -3)
        self.burst("Q129", 33, 52, 1, 85)
        self.burst("S158>98", 41, 47, 2, 83)
        self.burst("N90-166", 35, 47, -3, 85)
        self.burst("R466,844,1380", 1.6, 61, -6)
        self.burst("N320-3690", .8, 71, 1)
        self.burst("N1950-7150", .36, 54, -6)
        self.edge(-26)
        # Modal spread of a struck metal plate, with a persistent central
        # partial. A broad noisy excitation decays under its beating ring.
        for f, level in ((588, -14), (599, -10), (613, -16)):
            self.burst(f"R{f}", 5, 147, level, self.rng.uniform(8, 18))
        # A Q16 resonant skirt broadens the gong without another bass tone.
        plate = signal.lfilter(*signal.iirpeak(598, 16, fs=RATE), self.rng.standard_normal(len(t)))
        self.add(plate*(1-np.exp(-t/13))*np.exp(-t/155), -13, 8)
        self.burst("Q844", 52, 159, -5, 18)
        self.burst("N367-1600", 64, 214, -5, 93)
        self.burst("N3710-9880", 18, 208, -12, 22)
        self.grains(2, 174, 18, 1620, 6090, -8, 6)
        self.grains(84, 590, 54, 3100, 8690, -15, 16)

    def pieces(self, count, start, end, level):
        # Conditional Poisson arrivals with exponentially decreasing rate.
        for u in np.sort(self.rng.uniform(0, 1, count)):
            a = -np.log(1-u*(1-np.exp(-1.25)))/1.25
            at = start + a*(end-start)
            f = self.rng.choice([2870, 3810, 5100, 6400, 7760, 7880, 8770])*self.rng.uniform(.85, 1.15)
            gain = level - 11*a + self.rng.uniform(-3, 3)
            self.burst("N2100-10100", .33, 1.6, gain, at, length=self.rng.uniform(2, 5))
            self.burst(f"R{f},{f*1.31}", .49, self.rng.uniform(8, 29), gain-4, at)
            if self.rng.random() < .34:
                self.burst(f"R{f*1.025}", .51, 12, gain-8, at+self.rng.uniform(7, 24))

    def ceramic_break(self):
        # Fracture, vessel and rim share an impulse. Keep the strike distinct
        # from the much lower, separately routed pot-on-fighter collision.
        self.burst("N1430-4180", .63, 120, 1)
        self.burst("Q3110", 3, 110, -1, 1)
        self.burst("N2300-9700", 5, 67, -9, 4)
        self.burst("N740-2060", 2, 78, -5, 2)
        self.edge(-35)
        self.burst("R7250", .74, 73, -9, fixed=True)
        self.burst(f"R{7660/self.pitch}", .68, 83, -3, fixed=True)
        self.burst("R3510,5500", 1.6, 49, -9)
        self.membrane(872, 784, 310, 96, 411, -12)
        self.burst("R281", 1.8, 83, -28, fixed=True)
        self.burst("R481", 1.6, 92, -19)
        self.burst("N235-605", 2, 63, -28)
        for f in (3190, 3820, 4780, 5500, 6260, 7880, 9200):
            self.burst(f"R{f}", .7, self.rng.uniform(42, 83), -13, self.rng.uniform(7, 39))
        # Conditional Poisson arrivals with an exponentially thinning rate.
        # A short impulse starts 2–4 damped modes. The contact keeps feeding
        # each high-Q resonator as the fragment skitters over the ground.
        count = self.rng.integers(35, 46)
        # Stratify the late bounces so even a sparse take has some
        # fragments returning to the floor after the initial collapse.
        cdf = np.expm1(-2.1*np.array([0, .37, .48, .60, .72, 1]))/np.expm1(-2.1)
        arrivals = [self.rng.uniform(a, b, n) for a, b, n in
                    zip(cdf, cdf[1:], (count-10, 3, 3, 2, 2))]
        for u in np.sort(np.concatenate(arrivals)):
            a = -np.log1p(u*np.expm1(-2.1))/2.1
            at = 4 + 824*a
            # The first cluster skitters. Later pieces strike the floor
            # once, with less sustained friction between distinct clinks.
            gain = self.rng.uniform(-9, -4) - 11*min(a, .42)
            impulse = 12 + 60*np.clip((a-.2)/.12, 0, 1)
            self.burst("N2100-11500", .27, 1.04, gain-3, at)
            for _ in range(self.rng.integers(2, 5)):
                f = self.rng.uniform(1520, 9980)
                q = self.rng.uniform(25, 60)
                decay = self.rng.uniform(20, 70-41*a)
                n = samples(6*decay)
                t = np.arange(n)*1000/RATE
                drive = self.rng.standard_normal(n)*np.exp(-t/decay)
                drive[0] += impulse
                ring = signal.lfilter(*signal.iirpeak(f, q, fs=RATE), drive)
                ring[-samples(24):] *= taper(samples(24))
                self.add(ring, gain-self.rng.uniform(3, 8), at)

    def ceramic_scatter(self):
        # Already delayed by CombatSound. A few lighter bounces, no second smash.
        self.burst("N310-4200", 1, 8, 0)
        self.burst("R744,1350,3270", .9, 11, -6)
        self.pieces(7, 65, 194, -20)
        self.burst("R558,1160", 3, 13, -6)
        self.burst("N1520-5200", 4, 8, -5)

    def lightning_zap(self):
        self.burst("N1600-5200", .48, 6, 1)
        self.edge(-34)
        for f, gain, tau in ((7250, -11, 72), (2500, -13, 62), (3200, -12, 55)):
            self.burst(f"R{f}", .76, tau, gain, fixed=True)

        t = np.arange(len(self.output))*1000/RATE
        rise = np.sin(np.clip((t-34)/9, 0, 1)*np.pi/2)**2
        # The thunder lags the electric flash. Slow swells are independent
        # of the short irregular discharges. No fixed-rate chopping.
        swell = 3.7*np.exp(-((t-144)/72)**2) + 4*np.exp(-((t-550)/88)**2)
        swell -= 2.5*np.exp(-((t-338)/76)**2)
        release = np.maximum(0, t-1052)
        roll = rise*db(swell+1.6*self.drift(t, 62))*np.exp(-release/59)
        for lo, hi, gain in ((43, 139, 4), (98, 265, 0), (211, 430, 2.65), (315, 1090, -3)):
            rumble = filter_band(self.rng.standard_normal(len(t)), lo, hi, 3)
            self.add(roll*rumble, gain, 0)
        # Uneven high-voltage arcs. Each short spark re-ionizes a broader
        # filament. Discharge times are shared across the two upper bands.
        arc = np.zeros(len(t))
        at = self.rng.uniform(9, 19)
        while at < 1035:
            i = samples(at)
            arc[i] = self.rng.uniform(.58, 1)
            self.burst("N2070-11000", .22, self.rng.uniform(.75, 1.6),
                       self.rng.uniform(-2, 2), at)
            at += self.rng.uniform(15, 60)
        field = signal.lfilter([1], [1, -np.exp(-1/samples(8.6))], arc)
        fade = np.exp(-np.maximum(0, t-1022)/16)
        for lo, hi, level in ((740, 3350, -3), (2050, 10200, -2)):
            plasma = filter_band(self.rng.standard_normal(len(t)), lo, hi, 3)
            shape = .78+.22*self.drift(t, 19)+1.04*field
            self.add(plasma*fade*shape*(1-np.exp(-t/9)), level, 0)
        self.grains(7, 1020, 94, 1700, 7440, -12, 1, slope=.19)

    def lightning_bass(self):
        self.membrane(127, 54, 61, 88, 172, -6)
        self.burst("Q59", 15, 298, 0)
        self.burst("N44-245", 12, 401, -1)
        self.burst("N182-790", 33, 248, -7)
        self.burst("N45-177", 76, 307, -3, 132)
        self.burst("N45-258", 9, 68, 0)
        self.recipe("G20:850-7260/1/24@8-377", [-13])

    def bell(self, step):
        for f, level in zip(step["modes_hz"], (-11, -13, 0)):
            self.burst(f"R{f}", 2, 41, level, fixed=True)
        self.burst("N2700-8000", 1, 6, -11)
        self.burst("N380-2100", 2, 24, -5)
        self.burst("R690,1380", 5, 27, -6)
        self.burst("R280,560", 8, 26, -9)
        for delay, hz in step["echoes"]:
            self.burst(f"R{hz}", 2, 49, -4, delay, fixed=True)

    def room(self):
        # Keep mono for Godot spatialization. Reflections vary in delay,
        # polarity and high-frequency absorption with the strike position.
        dry = unit(self.output)
        if self.name in EXTENDED:
            # Keep the room response alive after the driven layers settle.
            dry = np.pad(dry, (0, samples(142)))
        wet = np.zeros_like(dry)
        wall = filter_band(dry, 165, 4680)
        for ms, gain in ((8.7, .129), (13.2, -.1), (20.8, .085), (31.3, -.058)):
            i = samples(ms+self.rng.uniform(-1, 1))
            wet[i:] += gain*wall[:-i]
        rt60 = {"punch_light": .235, "kick_body": .333, "wall_slam": .275,
                "ko_hit": .363, "ceramic_break": .229, "lightning_zap": .228}.get(self.name)
        if self.name in EXTENDED:
            rt60 = .338
        if rt60:
            # Two reflection paths with different absorption and damping.
            # The late field extends into the residual noise floor.
            wet *= .29
            for start, decay, gain in ((7, .59*rt60, .21), (21, rt60, .27)):
                t = np.arange(round(RATE*decay))/RATE
                impulse = self.rng.standard_normal(len(t))*np.exp(-6.91*t/decay)
                impulse[:samples(start)] = 0
                wet += gain*signal.fftconvolve(wall, impulse/np.linalg.norm(impulse))[:len(wet)]
        else:
            t = np.arange(samples(164))/RATE
            impulse = self.rng.standard_normal(len(t))*np.exp(-t/.037)
            impulse[:samples(17)] = 0
            impulse[-samples(40):] *= taper(samples(40))
            wet += .11*signal.fftconvolve(wall, impulse/np.linalg.norm(impulse))[:len(wet)]
        mix = np.tanh(1.23*unit(dry+wet))
        # Keep the collision edge through the upper octave after saturation.
        cutoff = {"statue_pickup": 4020, "kick_launch": 4980, "throw_release": 4250,
                  "combo_follow": 4980, "fighter_grab": 4920}.get(self.name)
        if self.name in CONTACT:
            cutoff = {"punch_light": 5450, "kick_body": 5200, "wall_slam": 5610,
                      "ko_hit": 10500}.get(self.name, 15300)
        if cutoff:
            mix = signal.sosfilt(signal.butter(3, cutoff, fs=RATE, output="sos"), mix)
        # The tiniest collisions radiate directly. Body damping and room
        # absorption must never low-pass this brief high-frequency edge.
        mix[:len(self.exciter)] += self.exciter
        return mix

    def finish(self, target):
        mix = self.room()
        n = len(mix)
        if self.name == "lightning_hold":
            t = np.arange(n)/RATE
            mix *= 1 - .66*np.exp(-((t-.224)/.062)**2) + .12*np.sin(2*np.pi*9*t)
        if self.name in CONTACT:
            # Shape the existing contact, preserving its material and the
            # later body crest. Bring the first 4 ms up to the peak of the
            # take with a smooth localized gain curve, never a hard splice.
            span = samples(4)
            edge = samples(1.1)
            shape = np.ones(span)
            shape[:edge] = taper(edge)[::-1]
            shape[-edge:] = taper(edge)
            direct = np.max(abs(mix[:span])*shape)
            lift = 1.05*abs(mix).max()/direct
            mix[:span] *= 1 + (lift-1)*shape
        # Short diffuse residual, well below the foreground, also under
        # gaps between shard bounces and later bell returns.
        floor = filter_band(self.rng.standard_normal(n), 115, 3980)
        floor *= db(min(-73, target-34))/floor.std()
        level = target + self.rng.uniform(-.42, .42)
        mix *= db(level-loudness(mix))
        floor[:samples(4)] *= taper(samples(4))[::-1]
        mix[:samples(.4)] *= taper(samples(.4))[::-1]
        if self.loop:
            mix += floor
            fade = samples(85)
            start = n//2
            w = np.linspace(0, np.pi/2, fade)
            mix[-fade:] = mix[-fade:]*np.cos(w) + mix[start-fade:start]*np.sin(w)
        else:
            fade = min(n//2, samples(np.clip(n/RATE*260, 44, 230)))
            if self.name in EXTENDED:
                fade = samples(80)
            if self.name == "lightning_zap":
                # Let the low roll decay freely beneath the extinguished arc.
                fade = samples(86)
            if self.name in CONTACT or self.name in EXTENDED:
                # Smooth exponential crossfade to the room floor. Any
                # remaining signal is buried before the final 16-bit fade.
                u = np.linspace(0, 1, fade)
                mix[-fade:] *= np.exp(-7*u**2)
            else:
                mix[-fade:] *= taper(fade)
            floor[-samples(42):] *= taper(samples(42))
            mix += floor
        mix *= min(db(level-loudness(mix)), .77/abs(mix).max())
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
    if name in LEAD_MS:
        row["lead_ms"] = LEAD_MS[name]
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
