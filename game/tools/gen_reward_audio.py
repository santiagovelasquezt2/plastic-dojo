"""Independently struck reward chimes for gen_call_audio. Time is in ms."""
from gen_call_audio import attack


def mallet(s, at, strength, decay):
    """Contact, scrape, then diffuse vibration of the metal rim."""
    s.grains(2450, 8250, strength-13, [at, 0, at+4, 1, at+11, .58, at+30, .1, at+52, 0], 14500)
    for low, high, db, tau in [(380, 1240, -17, 1.1), (1350, 2880, -14, 1),
                               (2330, 4950, -17, .89), (4450, 6750, -22, .72)]:
        time = decay*tau
        s.grains(low, high, strength+db, [at, 0, at+8, .81, at+25, 1, at+52, .73,
                                         at+time, .39, at+time*2, .14, at+time*4, 0], 7600)
    return s.force(at, .19, [(1.3, .31), (3.5, .18), (8.7, .09)])


def damp(s, start, end):
    s.room(331, -14, 5740)
    s.y *= attack(end-s.t, end-start)


def bronze(s):
    drive = mallet(s, 0, -1, 113)
    s.ring(drive, [(307, -16, 88, 6), (591, -7, 113, 7), (644, 0, 129, 4),
                   (1233, -9, 43, 4), (1557, -12, 73, 5), (1611, -7, 137, 6),
                   (1680, -11, 94, 9), (2416, -11, 93, 5), (3544, -12, 82, 6)], split=5)
    damp(s, 238, 453)


def flourish(s, tier):
    """Two coupled cups. A small bend in the first leads into the second."""
    sustain, relative, release = {
        'silver': (266, -3.5, 572), 'gold': (424, -2, 1015), 'all_challenges': (465, -1, 1080)
    }[tier]
    drive = mallet(s, 0, 0, 172)
    s.mode(drive, 644, 0, 124, 5, bend=[0, 620, 16, 633, 46, 644, 94, 659, 152, 674])
    s.ring(drive, [(318, -19, 105, 11), (628, -10, 96, 6), (1235, -6, 61, 4),
                   (1289, -13, 75, 10), (1611, -8, 163, 7), (1685, -10, 134, 5),
                   (2523, -11, 191, 8), (3544, -12, 106, 4)], split=4.8)
    # The second hammer seats gently. Keep the overlapping modes free to beat.
    at = 140
    reply = mallet(s, at, relative-1, 214)
    s.mode(reply, 698, relative, sustain, 16, at,
           bend=[0, 683, 42, 692, 127, 698, 351, 701, 708, 703])
    s.ring(reply, [(695, relative-11, sustain*.72, 45), (1396, relative-13, 171, 11),
                   (1611, relative-9, sustain*.82, 28), (1723, relative-11, 155, 9),
                   (2577, relative-10, sustain*.89, 16), (4403, relative-16, 183, 19)],
           at, split=6.3)
    if tier == 'gold':
        s.mode(reply, 1244, -12, 339, 36, at)
        s.mode(reply, 2847, -16, 281, 53, at)
    if tier == 'all_challenges':
        s.ring(reply, [(1229, -12, 329, 18), (2309, -11, 381, 56),
                       (2925, -17, 252, 87), (3624, -21, 207, 43)], at, split=3.6)
    damp(s, release*.57, release)


def plastic(s):
    """Two coupled cup strikes and a short low pressure wave."""
    for at, strength in [(0, 0), (210, -1)]:
        drive = s.force(at, .24, [(1.7, .21), (4, .17), (10.3, .09)])
        for lo, hi, db, duration in [(374, 1490, -13, 90), (1100, 3920, -15, 76),
                                     (2470, 5900, -13, 28), (4820, 8300, -20, 24)]:
            s.grains(lo, hi, strength+db, [at, 0, at+3, 1, at+duration*.52, .55,
                                           at+duration, .18, at+duration*2, 0], 9100)
        if not at:
            s.mode(drive, 54, 5, 61, 9, bend=[0, 86, 34, 57, 58, 54, 170, 52])
            s.mode(drive, 483, 0, 110, 6, bend=[0, 483, 37, 498, 97, 500, 192, 545])
            s.mode(drive, 698, -3, 205, 30, bend=[0, 617, 47, 632, 122, 673, 218, 698])
            modes = [(299, -11, 120, 9), (431, -8, 169, 24), (987, -4, 99, 8),
                     (1235, -7, 171, 6), (1611, -9, 150, 10), (1675, -11, 142, 5),
                     (1986, -9, 124, 9), (2577, -12, 179, 14), (2792, -13, 244, 35),
                     (3919, -10, 327, 7), (3947, -12, 277, 22), (4671, -16, 187, 9)]
        else:
            s.mode(drive, 890, 0, 168, 24, at, [0, 859, 31, 888, 123, 892, 224, 913, 303, 885])
            modes = [(413, -6, 182, 36), (705, -7, 169, 13), (882, -9, 149, 33),
                     (1235, -8, 174, 23), (1611, -13, 167, 9), (1775, -6, 142, 14),
                     (2255, -7, 168, 9), (2577, -13, 133, 22), (2792, -4, 215, 25),
                     (3537, -13, 189, 14), (3919, -12, 270, 11), (4671, -17, 161, 24)]
        s.ring(drive, modes, at, split=3.7)
    s.room(383, -12, 5300)
    s.y *= attack(873-s.t, 336)


# Target LUFS precede the common -8 dB game trim.
PATCHES = {
    'reward.bronze': (bronze, -25.1),
    'reward.silver': (lambda s: flourish(s, 'silver'), -21.4),
    'reward.gold': (lambda s: flourish(s, 'gold'), -20.5),
    'reward.all_challenges': (lambda s: flourish(s, 'all_challenges'), -19.5),
    'reward.plastic': (plastic, -29.2),
}


def soft(s, tier):
    """Felt contact with a slowly opening rim and fast loss above 1 kHz."""
    def strike(at, modes, strength):
        drive = s.force(at, .21, [(2.1, .23), (4.7, .12)])
        s.grains(1200, 3800, strength-19, [at, 0, at+5, 1, at+16, .35, at+40, 0], 10600)
        s.grains(1420, 3530, strength-17, [at, 0, at+11, 1, at+66, .56, at+167, .29,
                                           at+328, .08, at+593, 0], 6100)
        s.grains(3500, 6300, strength-28, [at, 0, at+14, 1, at+83, .64, at+230, .13, at+426, 0])
        for hz, db, decay in modes:
            rise = 18 if hz < 1000 else 9
            s.mode(drive, hz, db+strength, decay, rise, at)
            s.mode(drive, hz+s.rng.uniform(.8, 1.5), db+strength-9, decay*.83, rise+6, at)

    if tier == 'plastic':
        strike(11, [(698, 0, 310), (1235, -5, 168), (1611, -6, 147), (2255, -9, 192),
                    (3919, -7, 320), (4671, -12, 240)], -1)
        light = s.force(220, .18)
        s.mode(light, 859, -1, 108, 15, 220)
        s.mode(light, 2792, -3, 94, 18, 220)
    elif tier == 'bronze':
        strike(11, [(644, 0, 160), (1235, -7, 81), (1611, -9, 116), (2416, -17, 84),
                    (2523, -11, 96), (3544, -14, 81), (5638, -25, 69), (6013, -29, 53)], 0)
    else:
        tau = {'silver': 264, 'gold': 389, 'all_challenges': 432}[tier]
        strike(11, [(644, 0, 126), (1235, -6, 73), (1611, -7, 119), (1685, -11, 108),
                    (2255, -14, 86), (2523, -10, 139), (3544, -13, 91)], 0)
        answer = [(698, 0, tau), (1396, -13, 112), (1611, -10, 121), (1718, -12, 89),
                  (2577, -13, 141), (2846, -15, 123), (4403, -17, 91)]
        if tier == 'gold':
            answer += [(5047, -22, 106), (1235, -11, 159)]
        if tier == 'all_challenges':
            answer += [(2309, -12, 127), (1235, -11, 146), (5638, -24, 85), (7089, -29, 71)]
        strike(155, answer, -3 if tier == 'silver' else -1)
    s.room(409, -18, 5520)


SOFT = {f'reward.{tier}': (lambda s, tier=tier: soft(s, tier), level)
        for tier, level in [('bronze', -33.5), ('silver', -29.8), ('gold', -29.2),
                            ('all_challenges', -29.1), ('plastic', -35.5)]}
