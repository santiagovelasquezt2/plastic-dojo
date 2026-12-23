"""Optional English accessibility calls. No spoken game reference was found.

An airflow-driven reed excites an articulating acoustic tube. Areas are
design choices in cm², from the larynx to the lips. This experiment is
separate from the default round, score, reward and victory effects.
"""
import numpy as np
from numba import njit
from scipy import signal


# 21 bidirectional unit delays, about 16.3 cm at 44.1 kHz.
AREAS = {
    'A': [1.1, .46, .44, .61, .94, 2.2, 4.7, 6.0, 6.6, 5.9, 4.3],
    'E': [1.1, 1.1, 1.6, 2.5, 3.2, 2.5, 1.8, 1.1, 1.0, 2.3, 3.2],
    'I': [1.0, 1.6, 2.9, 4.2, 5.4, 4.3, 2.1, .83, .54, 1.7, 2.6],
    'i': [.88, 1.7, 3.4, 5.0, 5.8, 4.3, 1.4, .34, .21, .82, 1.7],
    'O': [1.0, .66, .51, .73, 1.1, 2.6, 4.7, 5.0, 3.2, 2.3, 1.0],
    'U': [.95, 1.2, 1.6, 1.4, .62, .37, 1.8, 4.1, 3.7, 1.6, .33],
    'a': [1.1, .74, .66, .91, 1.5, 2.0, 3.0, 3.0, 2.3, 3.5, 4.6],
    'R': [1.2, 1.1, 1.2, 1.6, 2.8, 4.3, 2.7, .67, .39, 3.7, .91],
    'L': [1.2, 1.1, 1.4, 1.5, 1.7, 2.5, 3.2, 3.8, 2.1, .23, 1.8],
    'N': [1.2, 1.3, 1.7, 1.6, 2.6, 3.4, 2.7, 2.3, .80, .19, .51],
    'W': [1.0, .94, 1.1, 1.2, .29, .38, 1.2, 3.8, 3.7, 1.2, .17],
    'M': [1., 1.5, 1.7, 1.8, 2.2, 3.0, 3.3, 2.8, 2.3, 1.4, .09],
    'K': [1.1, 1.2, 1.8, 2.7, 2.4, 1.8, .11, 1.1, 2.1, 2.6, 2.1],
}

# Milliseconds, tract pose, reed frequency, breath pressure. Unvoiced
# consonants are independent turbulent jets timed at the constriction.
PLANS = {
    'round': ([(0,'R',137,0),(56,'R',159,.54),(107,'a',184,.83),(170,'A',203,1),
               (253,'A',189,.93),(350,'U',162,.78),(406,'N',148,.54),(484,'N',126,.27),
               (503,'N',115,0)], [(482,19,2180,.24)]),
    'fight': ([(0,'A',143,0),(83,'a',175,0),(132,'A',201,.91),(205,'A',232,1),
               (257,'A',222,1),(359,'I',183,.88),(421,'i',157,.51),(451,'i',133,0)],
              [(0,111,3270,.28),(486,38,6200,.51),(493,57,3450,.18)]),
    'finish': ([(0,'I',145,0),(67,'I',171,0),(114,'I',212,.91),(174,'I',204,.82),
                (218,'N',173,.64),(314,'N',164,.55),(356,'I',193,.92),(398,'I',169,.76),
                (462,'I',135,.54),(489,'I',121,0)], [(0,88,2960,.27),(466,144,3570,.46)]),
    'ko': ([(0,'K',153,0),(31,'K',168,0),(75,'E',204,.9),(139,'E',227,1),
            (222,'I',209,.79),(285,'i',186,.57),(321,'i',177,0),(360,'O',171,0),
            (413,'O',208,.84),(484,'O',239,1),(594,'O',216,.99),(708,'U',181,.82),
            (801,'W',142,.48),(837,'W',123,0)], [(6,21,2950,.72),(13,68,3820,.18)]),
    'winner': ([(0,'W',131,0),(61,'W',151,.61),(114,'I',196,.84),(179,'I',218,1),
                (249,'I',201,.75),(286,'N',184,.61),(359,'N',172,.66),(413,'a',177,.85),
                (486,'R',154,.89),(577,'R',136,.73),(670,'R',119,.21),(690,'R',106,0)], []),
    'bronze': ([(0,'M',131,0),(42,'M',141,.33),(75,'R',158,.48),(116,'R',166,.66),(150,'O',207,.97),
                (215,'A',219,1),(303,'O',192,.93),(406,'N',146,.62),(474,'N',132,.43),
                (534,'N',118,0)], [(43,26,1170,.60),(441,140,5290,.32)]),
    'silver': ([(0,'I',150,0),(121,'I',179,0),(157,'I',219,.93),(216,'I',207,1),
                (303,'L',170,.57),(357,'L',161,.21),(405,'E',153,.52),(464,'a',181,.86),
                (529,'R',160,.8),(613,'R',132,.56),(668,'R',111,0)],
               [(0,130,7110,.39),(317,109,2850,.37)]),
    'gold': ([(0,'K',129,0),(42,'K',147,.32),(81,'O',183,.84),(166,'O',234,1),
              (265,'O',208,1),(336,'U',181,.87),(405,'L',155,.69),(476,'L',133,.41),
              (512,'L',129,0)], [(38,30,1810,.69),(537,35,3350,.35)]),
    'plastic': ([(0,'M',124,0),(40,'M',148,0),(78,'L',179,.55),(99,'L',191,.65),(166,'a',223,1),
                 (258,'a',198,.88),(327,'E',161,.39),(349,'E',154,0),(470,'I',146,0),
                 (509,'I',191,.93),(572,'I',175,.86),(627,'K',151,.37),(643,'K',143,0)],
                [(42,28,1710,.69),(317,121,6130,.52),(455,31,4690,.44),(670,39,2520,.57)]),
}


@njit
def tube(pitch, pressure, noise, areas, rate):
    """Scatter traveling pressure at each area change and radiate at lips."""
    n = areas.shape[1]
    left = np.zeros(n)
    right = np.zeros(n)
    back = np.zeros(n)
    fore = np.zeros(n)
    sound = np.zeros(len(pitch))
    pos, vel = .14, .7
    lip = prev = 0.
    for j in range(len(sound)):
        # Self-excited soft reed with nonlinear damping and pressure leakage.
        step = 2*np.pi*pitch[j]/rate
        vel += step*(-pos + .64*(1-pos*pos)*vel + .014*noise[j])
        pos += step*vel
        flow = max(.0, pos+.42) * (.97 + noise[j]*.028)
        fore[0] = pressure[j]*flow + .66*left[0]
        for i in range(n-1):
            a, b = areas[j, i], areas[j, i+1]
            scatter = (a-b)/(a+b) * (right[i]-left[i+1])
            fore[i+1] = .997*(right[i]+scatter)
            back[i] = .997*(left[i+1]+scatter)
        lip += .69*(right[-1]-lip)
        back[-1] = -.86*lip
        sound[j] = lip-prev
        prev = lip
        left, back = back, left
        right, fore = fore, right
    return sound


def speak(s, word, rate):
    plan, jets = PLANS[word]
    at, pose, hz, amount = zip(*plan)
    t = s.t
    rng = s.rng
    grid = np.arange(0, t[-1]+10, 9)
    fine = np.interp(t, grid, rng.normal(size=len(grid)))
    pressure = np.interp(t, at, amount)*(1+.055*fine)
    pitch = np.interp(t, at, hz)*s.scale*(1+.010*fine)
    tract = np.array([np.interp(np.arange(21)*.5, np.arange(11), AREAS[v]) for v in pose])
    areas = np.array([np.interp(t, at, z) for z in tract.T]).T.copy()
    voice = tube(pitch, pressure, rng.normal(size=len(t)), areas, rate)
    low = signal.sosfilt(signal.butter(2, 3250, fs=rate, output='sos'), voice)
    voice = .22*voice+.78*low
    # The velum opens on nasals, diverting radiation into the longer,
    # narrower passage. Preserve a low murmur during mouth closure.
    nose = np.interp(t, at, [float(v in ('N', 'M')) for v in pose])
    murmur = signal.sosfilt(signal.butter(2, [126, 518], fs=rate, btype='bandpass',
                                          output='sos'), voice)
    voice = (1-.94*nose)*voice + 1.8*nose*murmur
    s.y += .105*voice/np.std(voice)
    for offset in {'bronze': [42], 'plastic': [41, 453], 'gold': [37], 'ko': [6]}.get(word, []):
        burst = s.force(offset, .84, [(2.1,.58), (6.7,.21)])
        s.ring(burst, [(235,-22,16,4), (570,-23,17,4), (991,-26,14,3)], offset)
    if word in {'finish', 'fight'}:
        s.grains(390, 1890, -30, [0,0, 29,.72, 71,1, 118,0], 8400)
    for start, length, center, level in jets:
        stop = start+length
        s.grains(center*.55, min(11500, center*1.63), 20*np.log10(level*.19),
                 [start,0, start+length*.19,1, start+length*.59,.8, stop,0], 11200)
    s.room(408, -12, 3830)
