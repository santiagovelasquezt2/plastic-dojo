"""Selected procedural fighter performances and interface cues.

Rebuild with the --approved renderers in gen_call_audio_v4 and gen_call_audio.
All gestures use milliseconds and Hz. No recordings or analysis files are inputs.
"""
import numpy as np

from gen_call_audio import FS, attack, gain


def vowel(v, t, pitch, level, formants, rough=9, leak=-32):
    """Voiced pulse train through a moving, parallel bank of resonances.

    Specify each resonance as (center, half width, dB). Evaluate the response
    at harmonics of the unperturbed pitch, then add common cycle jitter.
    A soft floor between formants keeps the upper harmonics connected.
    """
    phase, _ = v.pitch(t, pitch, rough)
    hz = v.curve(t, pitch)*v.speed
    env = gain(v.curve(t, level))
    def path(value):
        return value if np.isscalar(value) else v.curve(t, value)
    tracks = [(path(center), width, gain(path(db))) for center, width, db in formants]
    for h in range(1, min(48, int(5550/min(pitch)))+1):
        f = h*hz
        power = (.032/(1+f/2000))**2
        for center, width, amp in tracks:
            power += (amp/(1+((f-center)/width)**2))**2
        lowpass = np.clip((5480-f)/660, 0, 1)
        v.line(h*phase, env*np.sqrt(power)*lowpass, .012+.0014*h)
    v.breath(580, 2100, t, np.asarray(level)+leak, .9)
    v.breath(2650, 4890, t, np.asarray(level)+leak-1, 1.1)
    return phase, env


def entrance(v):
    t = [0, 12, 42, 106, 164, 223, 277, 331, 396, 462, 540, 613, 699,
         764, 817, 886, 944, 986, 1025, 1072, 1116, 1171, 1216, 1268, 1303, 1344]
    f = [338, 351, 366, 378, 387, 375, 359, 366, 373, 370, 364, 363, 369,
         373, 389, 401, 412, 408, 377, 336, 340, 359, 387, 398, 385, 358]
    p = [-43, -21, -18, -17, -15, -16, -18, -19, -18, -16, -18, -16, -17,
         -18, -17, -16, -16, -17, -19, -20, -19, -18, -17, -19, -31, -78]
    edge = np.interp(t, [0, 145, 284, 440, 630, 763, 903, 977, 1065, 1148, 1270],
                     [4930, 4640, 4610, 4840, 4720, 4820, 4140, 3710, 3590, 3760, 4010])
    jaw = np.interp(t, [0, 245, 398, 740, 925, 1080, 1245, 1344], [0,.15,.4,.48,1,.52,.89,.2])
    phase, env = vowel(v, t, f, p, [(368, 133, -3-3*jaw), (685+121*jaw, 166, -9+6*jaw),
                                    (1022+120*jaw, 188, -13+3*jaw), (1810, 306, -22),
                                    (edge*.79, 326, -16+4*jaw), (edge, 374, -11+5*jaw)], 6)
    v.line(phase*.5, env*gain(v.curve([0, 207, 305, 670, 983, 1267], [-26,-18,-7,-8,-10,-16])), .04)


def rise(v):
    t = [0, 14, 61, 108, 147, 212, 262, 309, 362, 418, 498, 575, 653, 709,
         803, 894, 969, 1047, 1136, 1208, 1270, 1355, 1410, 1462, 1515, 1567,
         1613, 1666, 1715, 1742, 1782]
    f = [306, 322, 326, 336, 345, 343, 352, 361, 369, 370, 360, 351, 348, 349,
         342, 344, 339, 340, 342, 346, 344, 350, 354, 363, 371, 366, 383, 391, 383, 371, 330]
    p = [-42, -17, -16, -18, -19, -18, -17, -16, -17, -18, -20, -21, -21, -22,
         -21, -22, -21, -22, -21, -20, -19, -17, -17, -18, -19, -20, -18, -18, -20, -39, -83]
    mouth = np.interp(t, [0, 140, 343, 544, 882, 1150, 1330, 1430, 1650, 1740],
                      [1, .97, .85, .22, 0, .15, .82, 1, .95, .72])
    edge = np.interp(t, [0, 90, 210, 384, 535, 890, 1180, 1410, 1650, 1740],
                     [3255, 3270, 3395, 3310, 3170, 3060, 3095, 3180, 3520, 3390])
    vowel(v, t, f, p, [(357, 115, -10), (725, 149, -11), (1035, 186, -6),
                       (1690, 295, -21), (2490, 288, -23), (edge, 237, 0),
                       (4175, 351, -23+13*mouth)], 8, -29)


def chatter(v):
    # Hold, five separate tongue closures, then a small final sigh.
    t = [0, 13, 45, 86, 151, 224, 287, 319, 354, 379]
    f = [429, 472, 552, 540, 531, 529, 526, 537, 545, 514]
    p = [-48, -23, -19, -16, -14, -17, -15, -17, -24, -44]
    for at, hz, db in [(386, 524, -21), (503, 527, -19), (615, 516, -20),
                       (724, 533, -17), (825, 495, -18)]:
        t += [at, at+13, at+28, at+52, at+71, at+89]
        f += [hz-28, hz+6, hz, hz-15, hz-39, hz-48]
        p += [db-21, db-4, db, db-2, db-16, db-25]
    t += [960, 1010, 1073, 1142, 1206, 1242, 1281]
    f += [443, 428, 416, 379, 350, 346, 322]
    p += [-43, -36, -32, -31, -30, -43, -78]
    vowel(v, t, f, p, [(530, 194, -7), (1030, 196, -12), (1680, 221, -18),
                       (2185, 340, -20), (3192, 345, 0), (4240, 281, -10)], 8, -29)


def falsetto(v):
    t = [0, 19, 42, 77, 104, 155, 235, 301, 365, 448, 503, 582, 656, 733,
         780, 826, 901, 977, 1014, 1050, 1098]
    f = [569, 609, 628, 642, 634, 627, 587, 554, 537, 562, 580, 596, 597, 619,
         635, 621, 655, 672, 661, 639, 599]
    p = [-45, -19, -17, -16, -22, -34, -44, -38, -33, -26, -24, -21, -20, -17,
         -19, -18, -16, -15, -17, -24, -80]
    vowel(v, t, f, p, [(664, 183, -6), (1278, 184, -13), (2376, 238, -20),
                       (3280, 384, 0), (4140, 465, -9)], 13, -34)


VOICES = {
    'intro.bao': (82111, entrance, -24.2),
    'win.tang_rise': (82349, rise, -23.7),
    'intro.chatter': (82379, chatter, -23.6),
    'win.mask_high': (82625, falsetto, -25.3),
}
