"""Render the v2 instrumental scores to a separate audition directory.

Only note, instrument and envelope parameters are inputs. No recordings,
sample libraries, measured phase, stored spectra or audio readers are used
by the synthesizer. Encoding and post-decode validation use gen_music.
"""
import argparse
import json
from pathlib import Path

import numpy as np
import pyloudnorm as pyln
from scipy import signal

RATE = 44100
TAU = 2*np.pi
SPEC = Path(__file__).resolve().parents[2]/'research/audio/v2_music_spec'
BANDS = (30,130,240,430,770,1340,2200,3400,5200,7900,11200,14900)

# Attack, release, modal stretch, freely added vibrato depth in cents.
# Remaining pitch motion and harmonics belong to the performance.
PATCH = {
    'guitar': (3,27,.000064,1.5), 'koto': (2,37,.00012,2.5),
    'bell': (2,46,.00032,1), 'bass': (4,15,.000022,1),
    'flute': (16,31,0,4), 'erhu': (9,30,.000012,5),
    'wah': (6,28,.00003,4), 'pad': (19,48,.00002,3),
    'slide': (11,42,.00004,3), 'lead': (11,26,0,8),
    'nasal': (7,17,0,13), 'cry': (4,15,0,17),
    'kick': (2,12,0,0), 'snare': (1,16,0,0), 'tom': (2,21,0,0)
}
ROOM = {'menu': (.025,.807), 'editor': (.020,.921)}

# Six-second programme anchors from music_score.WINDOWS, in quarter notes
# and stereo LUFS. Ride the corresponding musical phrases, including reprises.
# Bar intervals are zero-based and exclude the end bar.
LEVELS = {
    'menu': (0, -19.589, [(0,4)]),
    'editor': (32, -22.729, [(8,12),(26,30),(50,54)]),
    'tutorial': (16, -19.852, [(4,8),(22,26)]),
    'reeds': (144, -25.605, [(12,16),(36,40),(48,52)]),
    'forest': (59, -25.854, [(14,18),(30,34)]),
    'twang': (86.572829, -22.414, [(20,25)]),
    'plucks': (6.538666, -22.847, [(0,7)]),
    'groove': (64+.115/.52235, -20.82, [(16,20),(48,52)]),
}


def gain(db):
    return 10.**(.05*db)


def add(track, start, y):
    start %= len(track)
    count = min(len(track)-start,len(y))
    track[start:start+count] += y[:count]
    if count<len(y):
        track[:len(y)-count] += y[count:]


def controls(values, n):
    return np.interp(np.arange(n),np.linspace(0,n-1,len(values)),values).astype('f')


def play_note(mix, rng, event, step):
    i,d,kind,key,width,bend,modes = event
    attack,release,stiff,vibrato = PATCH[kind]
    vocal = kind in ('lead','nasal','cry') and len(modes)>=3
    struck = kind in ('tom','kick','snare')
    plucked = kind in ('koto','guitar','bell','bass')
    n = round(d*step)
    tail = round(release*.001*RATE)
    t = np.arange(n+tail,dtype='f')/RATE
    hz = 440.*2.**((key-69)/12)
    # Independent clocks. A small force-dependent excursion at the bridge
    # dies away before the measured vibrato becomes prominent.
    tune = np.pad(controls(bend,n),(0,tail),mode='edge')
    if plucked:
        tune += rng.uniform(2,12)*np.exp(-t*48)
    if struck:
        tune += (178 if kind=='kick' else 76)*np.exp(-t*107)
    elif vibrato:
        depth = vibrato * np.minimum(1., t*5.8)
        tune += depth*np.sin(rng.uniform(4.95,5.83)*TAU*t+rng.uniform(0,TAU))
    if vocal:
        tune -= rng.uniform(21,64)*np.exp(-t*32)
        tune += 3*np.sin(TAU*12.2*t)+1.4*np.sin(TAU*27.4*t)
    phase = np.cumsum(2.**(tune/1200),dtype='d') * (TAU*hz/RATE)
    phase = phase.astype('f')
    y = np.zeros(n+tail,'f')
    base = rng.uniform(0,TAU)
    # Vowel gains are fitted per harmonic. A differentiated flow source
    # is represented by coherent harmonic phases, with moving closure time.
    if vocal:
        closure = .592+.049*np.sin(15*t+base)
        phase += .26*np.sin(12*t+base)
    for h,*levels in modes:
        if h*hz>15000:
            continue
        energy = controls(gain(np.asarray(levels,dtype='f')),n)
        env = np.pad(energy,(0,tail),mode='edge')
        if vocal:
            phi = h*(phase+base)+np.arctan(h*.72)
            env *= 1.+.105*np.sin(TAU*h*closure)
        else:
            phi = phase*(h*np.sqrt(1+stiff*(h*h-1)))+rng.uniform(0,TAU)
            if plucked and h>1:
                env *= .88+.25*np.exp(-t*h*1.65)
        y += env*np.sin(phi)
    if vocal:
        # Weak glottal leakage and an aspirated onset. The turbulent
        # component follows the syllable without modulating every partial.
        breath = rng.standard_normal(len(t),dtype='f')
        breath[1:] -= .87*breath[:-1]
        y += breath*(.025+.11*np.exp(-t*35))*np.sqrt(np.mean(y*y))
    elif kind in ('wah','guitar','koto','flute','erhu') and hz<1450:
        # Sympathetic string or bore mode. A slightly different period for
        # each attack keeps sustained unisons from turning into static lines.
        y += .145*env*np.sin(phase*rng.uniform(.994,1.006)+base)
    y *= np.minimum(1.,t*(1000/attack))
    y[n:] *= np.linspace(1,0,tail,dtype='f')**2
    # Mean stereo power of a 1 RMS mode stays at unity when panned.
    pan = min(width*.01,.52)*rng.choice((-1.,1.))
    if hz<145 or struck:
        pan *= .21
    if vocal:
        pan *= .32
    start = round(i*step)
    add(mix[:,0],start,y*(np.sqrt(2*(1-pan*pan))+np.sqrt(2)*pan))
    add(mix[:,1],start,y*(np.sqrt(2*(1-pan*pan))-np.sqrt(2)*pan))


def strike_envelopes(strokes, step, length, rng, mix):
    frames = round(length/step)
    controls = np.zeros((frames+1,len(BANDS)-1),'f')
    # Every attack shares the previous ring. Unstruck gaps continue the
    # previous excitation. No clocked noise gate on the eighth notes.
    last = gain(np.array(strokes[-1][-1],dtype='f'))
    for i,d,kind,attack,crest,ring,end in strokes:
        c,r,z = gain(np.asarray([crest,ring,end],dtype='f'))
        at = min(attack,max(1,d//3))
        if kind == 'air':
            at = max(2,d//4)
        mid = max(at+1,round(.54*d))
        for a,b,x,y in ((0,at,last,c),(at,mid,c,r),(mid,d,r,z)):
            if b<=a:
                continue
            u = np.arange(b-a,dtype='f')[:,None]/(b-a)
            if a==at and kind!='air':
                u = 1-(1-u)**1.68
            controls[i+a:i+b] = (1-u)*x+u*y
        last = z
        if kind not in ('snare','tom','taiko','wood','kick'):
            continue
        # Shell, wood and beater share only weak resonances with the
        # scored pitched membrane. Trigger the rebound independently.
        freq,decay,drive = {
            'snare':(181,.051,.34), 'kick':(94,.036,.28),
            'tom':(147,.068,.34), 'taiko':(85,.10,.43),
            'wood':(643,.023,.27)
        }[kind]
        t = np.arange(round(decay*4*RATE),dtype='f')/RATE
        phase = TAU*freq*rng.uniform(.96,1.04)*(t-.003*np.exp(-t/.009))
        y = np.sin(phase)+.51*np.sin(1.805*phase)+.26*np.sin(3.31*phase)
        y *= np.minimum(t*850,1)*np.exp(-t/decay)*drive*c[0 if freq<125 else 1]
        add(mix,round(i*step),y[:,None])
    controls[-1] = controls[0]
    return controls


def percussion(mix,rng,strokes,step,name,shape=None):
    env = strike_envelopes(strokes,step,len(mix),rng,mix)
    env *= np.array([1.,1.,1.08,1.01,.96,.96,1.02,1.,1.,.97,.74],dtype='f')
    bands = BANDS
    if shape is not None:
        shape(env,strokes,name)
        bands = (*BANDS[:-1], 17300)
    # Free-running filtered noise. Split the low drum excitation, brush,
    # wires and metal into broad bands and apply the scored dynamics.
    n = len(mix)
    for b,(low,high) in enumerate(zip(bands,bands[1:])):
        sos = signal.butter(3,[low,high],btype='bandpass',fs=RATE,output='sos')
        # Use stable double-precision filtering for the lowest modes.
        width = (.08,.15,.22,.27,.30,.32,.36,.38,.41,.44,.48)[b]
        # Extend the controls in small blocks to bound temporary memory.
        block = 441000
        noise = rng.standard_normal((n,2),dtype='f')
        # Prime the filter from the preceding cycle. Carry its double
        # precision state while reusing one float buffer for the whole band.
        _, state = signal.sosfilt(sos,noise[-8192:],axis=0,zi=np.zeros((len(sos),2,2)))
        for a in range(0,n,block):
            chunk = noise[a:a+block]
            chunk[:],state = signal.sosfilt(sos,chunk,axis=0,zi=state)
        # The original Menu and Editor auditions used scipy's channel-major
        # output. Preserve that float32 summation order for bit-exact RMS
        # normalization. Other cues used the interleaved block renderer.
        if name in ('menu','editor'):
            noise = np.asfortranarray(noise)
        noise /= np.sqrt(np.mean(noise*noise))
        ticks = np.linspace(0,n,len(env))
        for a in range(0,n,block):
            m,s = noise[a:a+block].T
            g = np.interp(np.arange(a,a+len(m)),ticks,env[:,b]).astype('f')
            m *= g*np.sqrt(1-width*width)
            s *= g*width
            mix[a:a+block,0] += m+s
            mix[a:a+block,1] += m-s


def room(mix,name,rng,*,tight=False):
    delay,tail = (.011,.62) if tight else ROOM.get(name,(.021,.79))
    src = mix.mean(axis=1)
    ir_size = round(tail*.61*RATE)
    t = np.arange(ir_size,dtype='f')/RATE
    send = signal.butter(4 if tight else 2,[285,8500] if tight else [215,4850],
                         btype='bandpass',output='sos',fs=RATE)
    dry = signal.sosfilt(send,np.r_[src[-4096:],src])[4096:].astype('f')
    for channel in range(2):
        impulse = rng.standard_normal(ir_size,dtype='f')
        impulse *= np.exp(-6.91*t/(tail*.61))*np.minimum(t/.027,1)
        impulse *= .154/np.linalg.norm(impulse)
        for strength,offset in ((.104,1),(-.069,1.68),(.042,2.41)):
            impulse[round(RATE*(delay*offset+channel*.0035))] += strength
        if tight:
            impulse *= .67
        wet = signal.oaconvolve(dry,impulse)
        mix[:,channel] += wet[:len(mix)]
        mix[:ir_size-1,channel] += wet[len(mix):]


def balance(mix, score, target):
    """Match the exposed phrase after FX while preserving programme headroom."""
    beat, reference, sections = LEVELS[score['id']]
    quarter = RATE*60/score['bpm']
    start = round(beat*quarter)
    meter = pyln.Meter(RATE)
    # Allow for the small loudness loss in the Vorbis encoder.
    foreground = gain(reference+.10-meter.integrated_loudness(mix[start:start+6*RATE]))
    overall = gain(target+.10-meter.integrated_loudness(mix))

    # One beat into and out of each passage. Wrap the pickup at beat zero.
    knots = []
    for a,b in sections:
        knots.extend(((4*a-1,0),(4*a,1),(4*b,1),(4*b+1,0)))
    beats, weights = np.array(knots).T
    def ride(frames):
        return np.interp(frames/quarter, beats, weights, period=score['bars']*4)

    # Solve for the remaining power on the other sections at the centre
    # of each 400 ms K-weighted block. Never compress the individual hits.
    power = 10.**(.1*np.asarray(meter.blockwise_loudness))
    weight = ride((np.arange(len(power))*.1+.2)*RATE)
    share = np.average(weight, weights=power)
    background = (overall**2-share*foreground**2)/(1-share)
    if background <= 0:
        raise ValueError(f"Insufficient headroom for {score['id']}")
    for i in range(0,len(mix),RATE*10):
        chunk = mix[i:i+RATE*10]
        w = ride(np.arange(i,i+len(chunk)))
        chunk *= np.sqrt(background + (foreground**2-background)*w)[:,None]
    return mix


def synthesize(score, target):
    name = score['id']
    parts = json.loads((SPEC/'parts'/(name+'.json')).read_text())
    assert parts['id']==name
    rng = np.random.default_rng(score['seed']+29013)
    samples = RATE*60/score['bpm']
    step = samples/parts['ticks_per_beat']
    mix = np.zeros((round(score['bars']*4*samples),2),'f')
    for event in parts['notes']:
        play_note(mix,rng,event,step)
    percussion(mix,rng,parts['strokes'],step,name)
    room(mix,name,rng)
    return finish(mix,score,target)


def finish(mix,score,target):
    balance(mix,score,target)
    if np.max(np.abs(mix))>.86:
        # Soft knee, only for exceptional coincident peaks.
        high = np.abs(mix)>.65
        mix[high] = np.sign(mix[high])*(.65+.21*np.tanh((np.abs(mix[high])-.65)/.21))
    return np.rint(mix*32767).astype('<i2')


def main():
    import gen_music
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('tracks',nargs='+',choices=list(gen_music.TARGETS))
    parser.add_argument('--out',type=Path,required=True)
    args = parser.parse_args()
    if args.out.resolve().is_relative_to(gen_music.MUSIC.resolve()):
        parser.error('audition directory must be outside game audio')
    args.out.mkdir(parents=True,exist_ok=True)
    for name in args.tracks:
        score = json.loads((gen_music.SCORES/(name+'.json')).read_text())
        pcm = synthesize(score,gen_music.TARGETS[name])
        path = args.out/(name+'.ogg')
        gen_music.encode(pcm,path)
        print(gen_music.measure(path,score),flush=True)


if __name__=='__main__':
    main()
