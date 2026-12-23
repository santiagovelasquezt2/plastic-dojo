"""Blender background build for Ninja Hideout. No input images or meshes.

Draft in N1 screen coordinates and depth away from the fighting plane.
p() inverts the perspective projection. Depth changes for flat decks and
stairs are projected explicitly so their walking surfaces stay level.
"""
from collections import defaultdict
from math import cos, sin, pi, tau, radians, tan
from pathlib import Path
import random

import bpy
import numpy as np
from PIL import Image
from mathutils import Vector as V

OUT = Path(__file__).resolve().parents[2] / 'assets/stages/ninja_hideout'
TEX = OUT / 'textures'
TEX.mkdir(exist_ok=True, parents=True)
FOCAL = 180/tan(radians(17.5))
rng = random.Random(713)
r = rng.uniform
batches = defaultdict(lambda: ([], [], [], []))


def textures():
    source = np.random.default_rng(109)
    size = 256

    def noise(w, h):
        grid = source.standard_normal((h, w)).astype('f')
        return np.array(Image.fromarray(np.tile(grid, (3, 3))).resize(
            (size, size), Image.Resampling.BICUBIC, box=(w, h, 2*w, 2*h)))

    def save(name, values):
        im = Image.fromarray(np.clip(values, 0, 255).astype('uint8'))
        im.convert('RGB').save(TEX / (name + '.png'))

    y, x = np.mgrid[:size, :size]/size
    grain = 128+33*noise(6, 20)+32*noise(7, 113)+21*noise(90, 256)
    grain += 10*np.sin(tau*(y*29+noise(4, 7)*.37))
    save('wood', 128+(grain-128)*.46)
    cleavage = noise(12, 8) + .42*noise(27, 29)
    fissures = np.exp(-34*cleavage**2)
    stone = 133+18*noise(8, 9)+13*noise(19, 24)+14*noise(52, 49)+14*noise(214, 246)
    save('stone', 128+.38*(stone-128)-13*fissures+5*np.roll(fissures, 3, axis=0))

    # Sky and cloud bank. The distant plane is wider than the fall camera.
    size = 512
    y, x = np.mgrid[:size, :size]*2.
    y -= 332
    x -= 192

    def ramp(t, stops):
        return np.stack([np.interp(t, [k for k, c in stops], [c[i] for k, c in stops])
                         for i in range(3)], axis=-1)

    cloud = noise(13, 16)*5+noise(39, 45)*2.7+noise(123, 111)
    sky = ramp(y+cloud*.7-.045*(x-80), [
        (214, (6, 7, 9)), (249, (27, 39, 46)), (310, (45, 59, 67)), (369, (74, 86, 87))])

    # Diagonal banks curling in from the edges, below a clear central valley.
    bank = np.minimum(277+.335*x, 317+.4*abs(x-550))
    drift = y-bank+cloud*.46+noise(38, 144)*1.2
    mist = ramp(drift, [(-7,(0,0,0)), (-2,(8,9,9)), (5,(48,48,41)),
                        (32,(36,30,23)), (88,(6,6,4))])
    left = np.clip((240-x)/100,0,1)[...,None]
    sky += mist*(.67+.33*left)*np.clip(1+cloud[..., None]*.038,.55,1.32)*(1-left*[.13,.31,.40])
    valley = np.exp(-((x-330)/60)**2)*np.clip((y-272)/79,0,1)
    wisp = np.exp(-((y-316-.36*(x-545)+cloud*.24)/10)**2)*np.clip((x-511)/42,0,1)
    # Lift the diagonal plume off the cooler, darker floor of the valley.
    sky -= (np.clip((y-315)/34,0,1)*np.exp(-((x-90)/58)**2))[...,None]*[21,21,19]
    sky += np.exp(-((x-25)/32)**2-((y-301)/20)**2)[...,None]*[5,6,6]
    sky -= np.clip((drift-16)/41,0,1)[...,None]*left*[35,32,27]
    sky -= np.clip((x-535)/34,0,1)[...,None]*np.clip((y-278)/45,0,1)[...,None]*[3,5,7]
    sky += valley[...,None]*[21,24,17]+wisp[...,None]*[10,10,7]

    # Break up the smooth bank with the thin horizontal streaks below it.
    streak = np.exp(-((y-338+.045*x+cloud*.8)/8)**2)
    sky += (streak*left[:,:,0])[...,None]*[4,6,5]

    # The outer limb appears through a band of smoke on the amber side.
    radius = np.hypot(x-396, y-115)
    grain = noise(29, 26)*6+noise(74, 74)*3.1+noise(134, 99)*1.9
    halo = ramp(radius+grain*.31, [(90,(139,136,120)), (103,(143,141,128)),
                (110,(85,85,81)), (119,(30,31,28)), (130,(0,0,0))])
    rim = np.exp(-((radius-100+grain*.18)/2.95)**2)
    smoke = np.exp(-((radius-85)/17)**2)
    halo += (rim*24 + smoke*(grain*3.4-29))[...,None]
    # Waves of thin cloud scatter the warmer light above the cable.
    veil = np.exp(-((y-49)/20)**2-((x-334)/49)**2)
    halo += (veil*np.clip((124-radius)/21,0,1))[...,None]*[58,49,29]
    inner = np.hypot(x-407, y-102)+grain*.69
    # Vapour crosses the lower left of the disk, where it meets the stairs.
    inner += 18*np.exp(-((x-315)/15)**2-((y-170)/34)**2)
    width = np.interp(x, [320,355,460], [23,22,21])
    inner += 3*np.exp(-((x-320)/18)**2-((y-80)/41)**2)
    inner -= np.clip((y-132)/4,0,11)+2*np.cos(y*.11)
    alpha = np.clip(.5+(87-inner)/width, 0, 1)[..., None]
    gold = ramp(x+grain+np.minimum((y-91)*.32,11), [(312,(249,192,109)), (334,(255,249,155)),
                          (357,(255,254,182)), (465,(255,255,236))])
    alpha += (1-alpha)*np.clip((x-451)/17,0,1)[...,None]*np.clip((105-radius)/15,0,1)[...,None]*.65
    alpha += (1-alpha)*np.exp(-((x-482)/24)**2-((y-169)/23)**2)[...,None]*.42
    gold -= (np.clip((y-156)/32,0,1)*np.clip((442-x)/56,0,1))[...,None]*[9,22,26]
    # Cool reflected light at the white limb around the far colonnade.
    gold += np.exp(-((x-479)/23)**2-((y-164)/39)**2)[...,None]*[8,9,7]
    gold += np.exp(-((x-340)/32)**2-((y-105)/40)**2)[...,None]*[15,12,3]
    gold -= np.exp(-((x-363)/19)**2-((y-161)/24)**2)[...,None]*[3,6,10]
    alpha *= np.clip((y-18)/27,0,1)[...,None]
    # Scatter through the thin cloud between the stair and lower cable.
    haze = np.exp(-((x-344)/18)**2-((y-192)/28)**2)
    halo += haze[...,None]*[81,71,37]
    halo -= np.exp(-((x-314)/14)**2-((y-166)/31)**2)[...,None]*[23,23,19]
    halo -= np.exp(-((x-303)/12)**2-((y-124)/30)**2)[...,None]*[11,12,10]
    halo += np.exp(-((x-291)/10)**2-((y-147)/33)**2)[...,None]*[21,19,16]
    halo += np.exp(-((x-351)/20)**2-((y-20)/12)**2)[...,None]*[24,24,23]
    # Soft maria under finer drifting clouds, strongest at the amber limb.
    cloudlet = noise(90, 76)*3.2+noise(185, 181)*2.7+noise(368, 306)*2
    maria = np.clip(3+noise(32, 30)*5+cloudlet, -5, 23)
    gold -= maria[...,None]*[.82,1,.88]
    halo += (cloudlet*np.clip((125-radius)/27,0,1))[...,None]
    sky += (np.clip((y-204)/90,0,1)*cloudlet*.38)[...,None]
    amber = np.exp(-((x-343)/24)**2-((y-166)/29)**2)
    sky += (np.exp(-((y-309-.335*(x-93))/19)**2)*left[:,:,0])[...,None]*[4,3,2]
    save('sky', sky+halo*(1-alpha)+gold*alpha+amber[...,None]*[9,0,-14])


def tint(c, factor):
    return tuple(v*factor for v in c)


def face(points, color, mat='wood', uv=None):
    verts, colors, coords, faces = batches[mat]
    n = len(verts)
    if uv is None:
        # Maintain grain scale on narrow timbers as well as wide bays.
        a, b, c = (V(p) for p in points[:3])
        u, v = (b-a).length/56, (c-b).length/56
        x, y = (a.x+a.z)/41, a.y/41
        uv = [(x,y), (x+u,y), (x+u,y+v), (x,y+v)]
        if mat == 'wood' and v > u:
            uv = [(t,s) for s,t in uv]
    verts.extend(points)
    coords.extend(uv[:len(points)])
    colors.extend(color if isinstance(color, list) else [color]*len(points))
    for k in range(2, len(points)):
        faces.append((n, n+k-1, n+k))


def strip(a, b, c, mat='wood', factors=(1,), closed=True):
    for i in range(len(a) if closed else len(a)-1):
        j = (i+1) % len(a)
        face([a[i], a[j], b[j], b[i]], tint(c, factors[i % len(factors)]), mat)


def beam(a, b, w, c, depth=None, mat='wood'):
    """Square-section joinery with separate highlights along the top arris."""
    a, b = V(a), V(b)
    delta = (b-a).normalized()
    normal = V((0, 0, 1)) if abs(delta.z) < .97 else V((0, -1, 0))
    side = delta.cross(normal).normalized()
    front = side.cross(delta).normalized()
    corners = [side*s*w*.5+front*t*(depth or w)*.5 for s, t in [(1,-1),(-1,-1),(-1,1),(1,1)]]
    u, v = [[p+d for d in corners] for p in [a,b]]
    strip(u, v, c, mat, (1, .6, .72, 1.6))
    face(u, tint(c, .77), mat)
    face(v, tint(c, .9), mat)


def ring(x, y, d, radius, n=8, aspect=1, phase=0):
    return [V((x+sin(phase+i*tau/n)*radius, y, d-cos(phase+i*tau/n)*aspect*radius))
            for i in range(n)]


def turned(x, y, d, path, c, n=8, mat='stone', lean=0):
    prev = None
    for h, rad, k in path:
        row = ring(x+lean*h, y+h, d, rad, n)
        if prev:
            strip(prev, row, tint(c, k), mat, (1, .65, .52, .45, .4, .46, .68, 1.27))
        prev = row


def rock(x, y, d, width, depth, height, light, shift=0):
    """Chipped blocks along the inner wall of the stair."""
    n = 11
    angles = [i*tau/n+r(-.14,.14) for i in range(n)]
    lobes = [r(.83,1.14) for _ in angles]
    faults = [r(-1,1) for _ in angles]
    # The shoulder narrows below a chipped edge and breaks again lower down.
    profile = [(.4,.73,1.96),(2,1,1.73),(7,.94,.79),
               (.36*height,.99,.85),(.44*height,.89,.55),(height,1,.42)]
    prev = [V((x,screen_y(y,d),d))]*n
    for h, radius, value in profile:
        row = []
        for a, lobe, fault in zip(angles,lobes,faults):
            f = radius*lobe*(1+fault*min(h/85,.25)+r(-.07,.07))
            u = x+shift*h/height+width*f*sin(a)
            z = d-depth*f*cos(a)
            v = screen_y(y,z)+h+fault*min(h*.6+1,11)-.085*(z-d)
            row.append(V((u,v,z)))
        for i in range(n):
            j = (i+1)%n
            edge = row[j]-row[i]
            rim = max(0,edge.z/edge.length * (-1 if x<320 else 1))
            side = .41+.98*rim if h>2 else 1
            k = light*side*value*r(.69,1.18)
            c = tint((1,.99,1.015), 7+k)
            points = [prev[i],prev[j],row[j],row[i]]
            colors = [tint(c,v) for v in (1.21,1.03,.74,.89)]
            if h < 1:
                points, colors = points[1:], colors[1:]
            face(points,colors,'stone',[(0,0),(.4,0),(.4,.65),(0,.65)])
        prev = row


def screen_y(y, d):
    return 180+(y-180)*FOCAL/(FOCAL+d)


def slate(rows, tone=(1,.99,.96)):
    """Interpolate the relief and baked light together across each shoulder."""
    def rounded(data):
        # Catmull-Rom with repeated end points, first across then down.
        padded = np.concatenate((data[:1], data, data[-1:]))
        result = []
        for i in range(len(data)-1):
            a,b,c,d = padded[i:i+4]
            for t in (0, .25, .5, .75):
                result.append(b+.5*t*(c-a+t*(2*a-5*b+4*c-d+t*(3*(b-c)+d-a))))
        return np.array(result+[data[-1]])

    grid = rounded(rounded(np.asarray(rows).swapaxes(0,1)).swapaxes(0,1))
    for top,bottom in zip(grid,grid[1:]):
        for i in range(len(top)-1):
            quad = [top[i],top[i+1],bottom[i+1],bottom[i]]
            face([p[:3] for p in quad],[tint(tone,p[3]) for p in quad],
                 'stone',[(x/55+z/78,(y+.2*x)/53) for x,y,z,_ in quad])


def shelf(left, right, y, back, front, light, rise=0, overlap=None):
    """Round over the illuminated lip into a shadowed return."""
    rows = []
    n = round((right-left)/8)
    for i in range(n+1):
        t = i/n
        x = left+(right-left)*t
        end = abs(2*t-1)**6
        d = front+end*11+2*sin(11*t)+r(-1,1)
        h = screen_y(y,d)-rise+.65*sin(x*.21)+r(-.4,.4)
        rear = -10 if overlap and x<overlap else back
        k = light*r(.69,1.13)*(1-.42*end)
        if left < 320:
            h += 1.24*cos(7*t)+.81*sin(19*t)+.38*sin(33*t)
            k *= 1.19-.46*t if y<260 else 1
        k *= .97+.12*sin(x*.45)
        rows.append([(x+end*(1-2*t)*7,screen_y(y,back)-rise,rear,k*.73),
                     (x,h-1.7,d+4,k*1.1),(x,h,d,k*.98),
                     (x,h+1.9,d+1,k*.36),(x,h+r(6,10),d+10,k*.12)])
    slate(rows)


def cliffs():
    # Recessed continuous cores keep the fissures dark from side views.
    for left,right,top,z in [(125,244,249,33),(218,303,318,28),
                             (363,517,223,47),(370,531,311,18)]:
        foot = 376 if left==363 else left
        face([(left,top,z),(right,top,z),(right,484,z),(foot,484,z)],(11,9,10),'stone')

    # The outer wall swells out under the ledge and rolls back into shadow.
    slate([
        [(122,247,9,35),(133,245,1,44),(166,248,2,9),(207,245,3,22),(244,238,28,11)],
        [(121,255,0,14),(130,253,-8,25),(156,251,-13,12),(202,252,-11,26),(244,250,12,14)],
        [(121,269,-7,63),(127,263,-15,51),(150,256,-14,35),(180,255,-15,15),(243,261,-3,15)],
        [(122,283,-8,24),(135,283,-14,31),(156,275,-16,18),(179,268,-18,11),(244,264,-4,17)],
        [(117,302,-6,84),(129,304,-16,39),(150,304,-19,9),(180,301,-17,10),(240,289,1,16)],
        [(116,321,-4,68),(127,322,-12,21),(148,323,-13,12),(174,326,-15,24),(243,322,9,13)],
        [(121,335,3,16),(132,340,-8,12),(161,344,-10,15),(184,344,-11,16),(243,356,9,10)],
        [(128,364,15,14),(141,362,2,12),(157,367,-4,11),(202,370,0,12),(245,368,7,10)],
        [(133,462,19,13),(141,455,2,12),(157,465,-4,11),(202,465,0,12),(245,475,7,10)]])
    slate([
        [(208,312,9,22),(231,311,7,15),(258,312,7,26),(285,312,13,19),(301,314,18,13)],
        [(214,317,-2,16),(239,319,-7,9),(256,313,-6,13),(286,314,0,9),(307,316,8,11)],
        [(220,343,6,11),(237,334,-2,12),(264,343,-4,12),(294,341,4,16),(306,336,10,15)],
        [(220,455,8,16),(246,458,0,14),(260,464,8,17),(275,461,12,14),(298,449,27,13)]])
    # Two overlapping lobes with a narrow cleft beneath the landing.
    slate([
        [(126,259,-16,23),(139,252,-18,19),(152,250,-19,24),(163,250,-17,13),(173,252,-12,7)],
        [(124,268,-19,51),(135,264,-25,36),(149,257,-29,61),(161,254,-24,38),(170,258,-18,9)],
        [(124,278,-16,25),(134,274,-23,42),(143,266,-31,46),(161,266,-28,28),(171,273,-20,11)],
        [(128,288,-16,28),(135,285,-24,34),(143,279,-30,22),(159,280,-28,14),(172,287,-21,10)],
        [(126,306,-14,44),(133,302,-22,29),(144,300,-29,13),(157,298,-27,9),(175,300,-20,10)],
        [(127,323,-11,19),(136,318,-18,14),(147,318,-21,10),(160,315,-21,9),(177,318,-17,11)]])
    slate([
        [(172,260,-16,9),(186,254,-21,24),(202,250,-21,27),(212,248,-16,15),(217,251,-13,28)],
        [(173,267,-19,13),(187,260,-25,31),(198,255,-28,37),(211,256,-24,16),(217,261,-16,25)],
        [(174,283,-20,10),(185,274,-27,13),(201,268,-31,14),(211,271,-26,10),(216,276,-17,21)],
        [(175,320,-16,12),(191,306,-23,10),(208,307,-24,12),(212,302,-20,17),(218,301,-17,17)]])
    # Rounded spur on the exposed west side. The narrow seam separates
    # its reflected light from the broad lobe behind it in the close view.
    slate([
        [(121,260,-15,15),(126,255,-20,19),(134,253,-22,31),(141,251,-20,13)],
        [(120,268,-17,47),(124,262,-25,62),(132,259,-30,38),(138,256,-26,20)],
        [(120,274,-13,36),(123,271,-23,52),(129,270,-33,28),(134,270,-29,14)],
        [(122,280,-10,18),(127,278,-21,21),(130,282,-28,17),(134,278,-25,22)],
        [(124,285,-7,17),(129,288,-16,24),(133,289,-22,19),(137,284,-17,18)]])
    # Continue the tower footing into the inner stair wall.
    slate([
        [(230,218,48,9),(245,213,49,8),(259,210,57,19),(274,200,64,12)],
        [(230,246,28,12),(246,241,29,9),(254,234,43,23),(271,230,51,9)],
        [(226,274,19,13),(245,275,15,12),(253,268,24,24),(266,257,34,10)],
        [(227,312,15,8),(244,309,11,9),(255,304,12,13),(266,301,24,14)]])
    # A spur behind the stair darkens the far edge of the crossing.
    slate([
        [(291,254,91,15),(298,251,103,31),(307,256,116,24)],
        [(286,286,78,13),(299,274,83,28),(313,283,107,19)],
        [(285,308,71,16),(308,304,86,22),(321,303,103,15)],
        [(291,313,71,11),(309,311,92,12),(318,309,104,12)]])
    # Recessed foundations. A single broad slate face turns into the right rim.
    slate([
        [(349,215,36,19),(365,217,22,14),(410,216,17,10),(461,217,12,12),(503,219,13,18)],
        [(355,225,24,24),(369,223,15,14),(413,225,9,12),(467,222,9,16),(519,226,7,18)],
        [(353,268,17,17),(365,262,10,16),(422,271,4,11),(458,267,3,14),(522,270,7,15)],
        [(362,320,10,15),(388,322,7,18),(418,312,3,15),(462,316,-2,16),(525,317,3,20)]])
    slate([
        [(451,224,10,19),(469,219,7,21),(499,220,6,29),(518,218,4,40),(525,226,15,25)],
        [(452,238,-10,27),(464,228,-17,23),(497,228,-19,24),(521,225,-14,40),(530,235,0,45)],
        [(451,252,-12,21),(464,242,-22,19),(499,239,-25,20),(525,239,-19,25),(535,249,-3,47)],
        [(452,267,-12,20),(462,264,-22,14),(504,263,-26,16),(526,264,-16,16),(535,266,3,38)],
        [(451,281,-10,26),(465,279,-16,18),(504,276,-20,12),(527,278,-8,13),(532,279,-1,20)],
        [(453,295,-7,16),(469,292,-12,16),(506,291,-15,19),(524,294,-8,18),(530,294,3,25)],
        [(458,307,-2,13),(469,304,-9,12),(510,309,-7,14),(523,306,-4,10),(530,301,3,18)]],
        (.99,1,1.05))
    slate([
        [(351,303,14,19),(391,303,7,23),(447,295,5,15),(501,285,3,16),(532,289,9,18)],
        [(354,311,-2,18),(396,310,-8,14),(447,310,-12,13),(512,306,-13,21),(542,311,6,16)],
        [(360,337,-1,19),(403,325,-13,20),(467,318,-14,17),(521,319,-21,15),(550,333,7,14)],
        [(357,363,4,14),(393,359,-10,15),(467,355,-18,14),(523,351,-15,12),(552,350,4,15)],
        [(366,474,9,18),(417,471,-2,13),(466,471,-13,14),(520,473,-9,10),(554,470,12,10)]])
    # The lower boulder turns into the dark mass under the fence.
    slate([
        [(466,296,-13,13),(493,289,-14,12),(516,291,-12,14),(529,290,-7,26)],
        [(461,311,-18,16),(496,302,-22,17),(518,304,-22,24),(530,300,-15,41)],
        [(461,339,-22,13),(497,325,-30,13),(519,324,-31,15),(528,319,-23,27)],
        [(466,367,-18,14),(494,361,-26,11),(517,355,-28,14),(523,351,-19,18)]])
    # Pale fractured shelf silhouettes the crossing lamp.
    slate([
        [(344,263,15,71),(353,262,10,73),(375,265,8,61),(406,270,8,24),(450,266,2,15)],
        [(340,271,9,83),(350,268,2,99),(375,266,1,99),(398,272,-2,35),(452,269,-3,22)],
        [(342,285,6,36),(356,276,-4,61),(374,277,-6,79),(394,281,-4,26),(454,277,-6,13)],
        [(346,292,3,29),(352,293,-4,22),(377,292,-7,32),(398,288,-7,17),(453,297,-8,17)],
        [(354,303,8,15),(359,305,-3,21),(381,305,-5,19),(406,310,-4,16),(453,310,-6,14)]])
    # Rolled shoulder catching the cool sky along the far edge.
    prev = None
    for x,y,strength in [(512,217,.86),(521,221,1),(527,226,1.15),
                         (531,237,.83),(535,247,1.04),(535,261,.83),
                         (532,269,.7),(532,277,.54),(525,295,.19)]:
        row = [V((x-u,y+v,d)) for u,v,d in [(16,11,-19),(6+sin(y*.27),3,-27),(2,0,-14),(-1,1,6)]]
        if prev:
            for i in range(3):
                points = [prev[i],prev[i+1],row[i+1],row[i]]
                levels = [18,44,103,47]
                face(points,[tint((.99,1,1.02),strength*levels[k]) for k in (i,i+1,i+1,i)],
                     'stone',[(p.x/31,p.y/28) for p in points])
        prev = row
    shelf(117,214,249,20,-16,98,3.5)
    shelf(205,288,318,31,-18,91,9.0,overlap=247)
    shelf(354,406,310,34,-19,116,8)
    shelf(375,523,224,52,-19,111,4.3)


def post(x, y, d, height=27):
    beam((x,y,d),(x,y-height,d),4.2,(23,19,17))
    for h, w in [(2,5.5),(height-4,5.2),(height,6)]:
        beam((x,y-h,d),(x,y-h-2,d),w,(31,26,23))


def lamp(x, y, d, size=1, hanging=False, lean=0, stretch=1, iron=32):
    path = [(-1, 6, 0), (-3, 6, 1), (-4, 4, 1.5), (-5, 4, .88), (-7, 2, 1.3),
            (-11, 1.5, .74), (-16, 4, .65), (-17, 5, 1.6), (-19, 5, .68)]
    if hanging:
        path = [(-13, .2, 0), (-17, 4, 1), (-19, 5, .78)]
    path.extend([(-20, 4, 1.3), (-26, 4, .4), (-27, 7.8, .72), (-29, 4.4, 1.35),
                 (-30, 3, .75), (-32, 4, .8), (-34, 2.9, 1.68), (-35, .1, 2.2)])
    turned(x, y, d, [(h*size*stretch,w*size*.94,k) for h,w,k in path], (iron,iron*.94,iron*.94), lean=lean)
    for i in [-1,0,1]:
        a = i*.94
        u, z = x-23*size*stretch*lean+sin(a)*4.3*size, d-cos(a)*4.3*size
        face([(u+(cos(a)*s+t*lean)*size, y+(t-23)*size*stretch, z+sin(a)*s*size)
              for s,t in [(-1,-1.95),(1,-1.95),(1,1.95),(-1,1.95)]],
             tint((253,232,225), (1-.65*abs(i))*(1.11 if hanging else (.86 if iron<20 else .84))), 'plain')


def line(a, b, sag, width):
    prev = V(a)
    for i in range(1,17):
        t = i/16
        p = V(a).lerp(V(b), t)+V((0,4*t*(1-t)*sag,0))
        beam(prev, p, width, (10, 9, 10), mat="plain")
        prev = p


def crossing():
    # Two continuous stringers and a middle bearer slope up to the far
    # landing. Light shows through the gaps between the transverse slats.
    def pt(x,d,h=0):
        return V((x,screen_y(315.5-(x-282)*6.2/77,d)-h,d))
    for d in (0,15,30):
        beam(pt(281,d),pt(361,d),2.65,(12,8,12),2.4)
    for i in range(9):
        x = 282+i*9.45+.48*sin(2.1*i)
        beam(pt(x,-1),pt(x+.62*cos(i),31),2.35,(16,13,17),2.6)
        for d in (6,22):
            beam(pt(x+1.1,d,1),pt(x+8.5,d,1),1.79,
                 tint((181,167,193),r(.66,1.12)),1,'plain')
    # Catch reflected light on the stone behind the dark fence.
    def fence(t,h):
        return V((399+75*t,308+5*sin(t*pi*.77)+2*t-h,-49-9*sin(t*pi*.86)))
    n = 14
    for i in range(n+1):
        t = (i+.17*sin(i*2.37))/n
        if i%7 == 0:
            post(*fence(t,0),19)
        else:
            beam(fence(t,0),fence(t,15),3.05+.43*cos(15*t),(8,7,8))
        if i:
            u = (i-1+.17*sin((i-1)*2.37))/n
            rear = V((0,0,7))
            quad = [fence(u,14),fence(t,14),fence(t,3),fence(u,3)]
            face([p+rear for p in quad],[tint((1,.98,.95),k*(1-.72*t**2))
                 for k in (48,48,154,154)],'stone')
            for h,w,c in [(2,3,(12,10,10)),(15,3.6,(12,11,10)),(16,1,(24,23,22))]:
                beam(fence(t,h),fence(u,h),w,c)
    lamp(145,243,18,1.15,lean=.04,stretch=1.01,iron=29)
    lamp(505,218,17,1.2,iron=26)
    lamp(358,304,-30,.94,lean=.08,stretch=1.16,iron=10)
    # Parabolic approximation of a shallow catenary in the grip plane.
    line((289,99,0),(354,111,0),2.45,1.23)
    line((309,201,104),(352,190,62),1.05,1.17)


def steps():
    # The flight turns away behind the leaning tower. Draw the stone curbs
    # along both edges of the same curve as the risers.
    def edge(t, s, lift=0):
        x = 276+20*(.5-.5*cos(pi*t))+10*t**4-37*t**14
        d = 24+108*t+s*14*t**6
        return V((x+s*(17-4.8*t**6+1.2*sin(2*pi*t)), 303-135*t+lift+s*(5*t**7-2.2*t**2+.88*sin(17*t)), d))

    # A recessed masonry return follows the inside of the bend.
    # The scattered coping stones interrupt this plane near the tower.
    def backing(t):
        top = edge(t,-1,-3)-V((0,0,23))
        span = 5+1.1*sin(16*t)+3*t**4
        return [top,top+V((-span,4,0)),top+V((-span-3,23,5))]

    # Unequal runs where the stair disappears around the tower.
    count = 32
    runs = [i/count+.036*sin(pi*i/count)+.003*sin(2.25*i)*sin(pi*i/count)
            for i in range(count+1)]
    for i,(a,b) in enumerate(zip(runs,runs[1:])):
        # The upper bend catches the moon. The middle of the flight is
        # in the cast shadow of the deck, with just a few silver nosings.
        k = (.20+.57*a**3+.81*np.exp(-((a-.82)/.067)**2))*r(.61,1.32)
        if i in (7,17,19):
            k += .39
        p,q = edge(a,-1),edge(a,1)
        run = (b-a)*135
        u,v = edge(b,-1,run*.69),edge(b,1,run*.76)
        face([p,q,v,u],[tint((115,113,117),k*f) for f in (1.34,.76,.48,1)],'stone')
        bounce = 22*np.exp(-((a-.84)/.09)**2)
        face([u,v,edge(b,1),edge(b,-1)],(6+bounce,4+bounce,7+bounce),'stone')
        beam(p,p.lerp(q,r(.56,1)),r(.43,.74),tint((83,79,80),k),mat='stone')
        if i in (4,10,12,14,17,19,23):
            rock(p.x-r(9,14),p.y+r(-3,3),p.z-28,r(4,6),7,r(18,29),r(22,33),-2)
        back_a,back_b = backing(a), backing(b)
        for j in range(2):
            k = .61+.21*sin(31*a)+1.52*a**3
            face([back_a[j],back_b[j],back_b[j+1],back_a[j+1]],
                 [tint((1,.96,.94),f*k) for f in
                  ((62,56,43,34) if j==0 else (33,24,16,14))],'stone')

    # Exposed masonry catches reflected light through the stairwell.
    slate([
        [(251,228,39,21),(256,220,37,51),(263,211,38,24)],
        [(249,240,23,29),(254,234,21,66),(260,228,24,15)],
        [(249,257,14,47),(255,255,11,32),(262,248,12,11)],
        [(247,262,10,26),(254,267,4,52),(266,259,8,53)],
        [(250,282,4,32),(253,282,2,52),(263,272,8,66)],
        [(251,294,2,8),(255,294,1,15),(258,286,3,27)]])
    for i in range(4):
        rock(253+2*sin(i*2),223+9*i,24-i*3,4,6,12,39)
    # Rounded coping, darker on its return into the tower foundation.
    for side in (-1,1):
        rows = []
        for t in runs:
            e = edge(t,side,-2.1-3*t+.64*sin(49*t+side))
            width = 4.9+.6*cos(29*t)
            k = (.77+.34*sin(pi*t)+.27*cos(12*t-3))*r(.8,1.22)
            if side == -1:
                k = .97+.31*sin(14*t-2)+1.05*t**3
            rows.append([(*(e+V((side*u*width,h,0))),v*k) for u,h,v in
                         [(0,18,14),(0,2,26),(.32,0,51),(.72,0,58),
                          (1,2,31),(1.13,10,19),(1.25,36,9)]])
        slate(rows)
    face([edge(0,-1),edge(0,1),edge(0,1,15),edge(0,-1,15)],(12,10,10),'stone')
    # Broad final tread where the stair turns onto the left landing.
    face([edge(0,-1),edge(0,1),(287,311,0),(246,311,0)],
         [(35,34,34),(43,42,41),(77,76,76),(64,62,59)],'stone')
    for x in [253,294]:
        beam((x,310,12),(x,295,12),6,(20,18,19))
        post(x,297,12,7)


def deck(left, right, ya, yb, n):
    def point(t, d):
        x = left+(right-left)*t
        return V((320+(x-320)*FOCAL/(FOCAL+d), screen_y(ya+(yb-ya)*t, d), d))
    for i in range(n):
        a, b = i/n, (i+.96)/n
        front, back = -10+r(-.8,.8), 35
        top = [point(a,front), point(a,back), point(b,back), point(b,front)]
        c = tint((85,78,74),r(.86,1.04))
        bottom = [p+V((0,3,0)) for p in top]
        face(top,c)
        strip(top,bottom,c,factors=(.55,.24,.31,.53))
        face(bottom,tint(c,.21))
    beam(point(0,-8)+V((0,4,0)),point(1,-8)+V((0,4,0)),3.5,(26,21,20),6)
    for t in ([.33,.72] if left>320 else [.12,.85]):
        beam(point(t,-6)+V((0,5,0)),point(t,33)+V((0,21,0)),5,(19,15,13))


def tower(left):
    # Inclination is visible in both post and sill directions in N2.
    base = 175 if left else 214
    middle = 69 if left else 124
    crown = -27 if left else 44
    tilt = .137 if left else -.033
    d = 88 if left else 82
    radius = 54 if left else 45.5
    phase = .11 if left else -.26

    def locate(y, dx, dz):
        x = (215 if left else 422)+(base-y)*tilt
        if left:
            x += 1.6*sin(y*.087)+.8*cos(dz*.17)+3.2*sin(dx*.14+y*.061)
            y += 1.1*sin(dx*.18+y*.15)
        elif y < middle and abs(dx) < 55:
            x -= 1.6
        return V((x+dx, y+tilt*dx, d+dz))

    def corners(y, rad):
        return [locate(y, p.x, p.z) for p in ring(0,0,0,rad,8,1,phase)]

    def band(y, rad, h, col, top=False, slope=0):
        a, b = corners(y,rad), corners(y+h,rad)
        if slope:
            for v in a+b:
                v.y += slope*(414-v.x)
        if not left and rad>65:
            for v in a+b:
                v.x += 3.0
                v.y += 1.7 if y<170 else 0
        strip(a,b,col,factors=(1,1.18,.78,.68,.7,.8,1.3,1.12))
        if top:
            for i in range(8):
                j = (i+1)%8
                face([locate(y,0,0),a[i],a[j]],tint(col,2))
                face([locate(y+h,0,0),b[i],b[j]],tint(col,.4))

    first_wood = len(batches["wood"][1])
    first_stone = len(batches["stone"][1])
    # Masonry courses recessed behind the timber frame.
    for j in range(7 if left else 0):
        y = base+9+j*11
        a = corners(y, radius+1)
        b = corners(y+11,radius+1)
        for i in [0,1,2,5,6,7]:
            k = (i+1)%8
            face([a[i],a[k],b[k],b[i]],(11,10,9),'stone')
            offset = V(((a[i].x+a[k].x)*.5-locate(y,0,0).x,0,
                        (a[i].z+a[k].z)*.5-d)).normalized()
            split = r(.21,.79)
            for l,u in [(0,split-.01),(split+.01,1)]:
                frame = [a[i].lerp(a[k],l),a[i].lerp(a[k],u),
                         b[i].lerp(b[k],u),b[i].lerp(b[k],l)]
                ctr = sum(frame,V())*.25
                block = [v.lerp(ctr,r(.05,.29))+offset*r(.8,4.5) for v in frame]
                light = 1.36 if i in [1,6] else .92
                c = tint((15,14,13),r(.62,1.26)*light)
                strip(frame,block,c,'stone',(1.14,.73,.63,.91))
                face(block,c,'stone')
            if i in (1,6,7) and j < 5:
                # Short, splayed corbels die into the foundation.
                head = a[i]+offset*(6-j)+V((sin(j)*2,0,0))
                foot = b[i]+offset*(5-j)+V((sin(j+1)*2,0,0))
                beam(head,foot,10-j,(17,15,14))

    # Framed openings in selected bays of the octagonal galleries.
    for floor, ceiling in [(base,middle+10),(middle-1,crown)]:
        bay = radius*1.05 if left and floor!=base else radius
        lower, upper = corners(floor,bay),corners(ceiling,bay)
        for i in range(8):
            j = (i+1)%8
            normal = V(((lower[i].x+lower[j].x)*.5-locate(floor,0,0).x,0,
                        (lower[i].z+lower[j].z)*.5-d)).normalized()
            def frame(w, h, depth):
                l, u = .5-w, .5+w
                return [lower[i].lerp(lower[j],x).lerp(upper[i].lerp(upper[j],x),t)+normal*depth
                        for x,t in [(l,.5+h),(u,.5+h),(u,.5-h),(l,.5-h)]]
            value = (.95 if left else .85)*(.97 if floor==base else .84)
            prev = frame(.5,.5,0)
            opening = i==0 and (not left or floor==base)
            if not opening:
                base_color = (28,29,30) if left else (20,18,16)
                # Deep lintel shadow and uneven limewash between the stud posts.
                for k in range(6):
                    l, u = k/6, (k+1)/6
                    patch = [prev[0].lerp(prev[1],l),prev[0].lerp(prev[1],u),
                             prev[3].lerp(prev[2],u),prev[3].lerp(prev[2],l)]
                    shade = r(.74,1.22) if left else r(.46,1.47)
                    face(patch,[tint(base_color,shade*r(.69,1.3)*v)
                                for v in (.47,.64,1.14,.96)])
                    if k%2 and not left:
                        beam(patch[0],patch[3],1.3,(14,12,12))
                beam(lower[i],upper[i],r(8.2,11.4) if left else r(6.4,9.8),(22,21,21))
                for t in [.09,.87]:
                    beam(lower[i].lerp(upper[i],t),lower[j].lerp(upper[j],t),4,(28,27,25))
                if left and i==7 and floor==base:
                    # A shallow boarded recess breaks up the leaning facade.
                    sill = frame(.31,.26,2)
                    face(sill,[(16,17,17),(21,23,24),(31,31,31),(23,24,24)])
                    for k in range(4):
                        beam(sill[k-1],sill[k],3,(28,26,24))
                    for t in (.28,.69):
                        beam(sill[0].lerp(sill[1],t),sill[3].lerp(sill[2],t+.06),2,(15,15,15))
                    for j in (0,4,9):
                        lift = V((0,j,-.5))
                        beam(sill[2]+lift,sill[3]+lift,3,(29-j,28-j,27-j))
                if left and i in (1,2):
                    beam(lower[i]+V((4,0,-4)),upper[i]+V((4,0,-4)),2.1,(59,57,52))
                continue
            for w,h,z,col in [(.37,.36,0,(19,17,16)),(.34,.34,2,(29,25,23)),
                              (.31,.32,2,(22,20,19)),(.285,.29,0,(15,12,12)),
                              (.235,.26,0,(26,23,22)),(.21,.24,-3,(36,32,30))]:
                row = frame(w,h,z)
                if not left and floor==base:
                    # The transom sits just below the gallery lintel.
                    for point in row[:2]:
                        point.y -= 10
                    for point in row[2:]:
                        point.y -= 4
                strip(prev,row,tint(col,value),factors=(.54,.93,1.57,1.17))
                prev = row
            c = (42,40,36) if left else ((116,114,110) if floor==base else (46,46,44))
            if left:
                face(prev,[tint(c,v) for v in [.32,.44,1.13,.91]], "stone")
            else:
                # Deep reveal, narrow paper screen and transom in the front bay.
                screen = frame(.143 if floor==base else .19,.23 if floor==base else .17,-2)
                # Age the edges and leave a shadow under the deep lintel.
                if floor==base:
                    for point in screen[:2]:
                        point.y -= 10
                    for point in screen[2:]:
                        point.y -= 4
                screen[0].x += 1.2
                screen[2].x -= 1
                screen[3].x -= .65
                strip(prev,screen,(12,11,10))
                face(screen,[tint(c,v) for v in (.69,.54,1.04,1.12)],"stone")
                if floor==base:
                    beam(screen[0].lerp(screen[3],.26),screen[1].lerp(screen[2],.26),
                         4.4,(9,8,8))
            if not left and floor==base:
                # Side of the pillar nearest the red paper light.
                beam((461,139,15),(461,177,15),4.6,(45,36,34))
                beam((465,136,15),(465,181,15),4.3,(53,41,35))
            if left:
                beam(prev[0].lerp(prev[1],.47),prev[3].lerp(prev[2],.47),1.5,(17,16,16))
            beam(lower[i],upper[i],9,(29,27,26) if left else (20,16,14))

            for t in [.08,.93]:
                beam(lower[i].lerp(upper[i],t),lower[i].lerp(upper[i],t+3/(floor-ceiling)),10,(25,22,21))

    if left:
        # Worn sill plates and staggered corbels underneath the high deck.
        beam((163,166,35),(175,85,34),6.5,(33,30,29))
        beam((177,59,31),(184,-17,36),7,(23,24,24))
        beam((272,61,18),(281,-14,27),5,(41,43,39))
        beam((278,57,24),(287,-4,27),2,(55,53,49))
        # Split cap timbers under the balcony carry the lantern bracket.
        beam((162,62,21),(180,63,21),6,(23,22,20))
        beam((164,61,21),(170,81,20),5,(32,30,28))
        for j,x in enumerate((165,177,196,211,235,267,280)):
            h = 62+(x-164)*.135
            beam((x,h,28),(x-2,h+8+j%3*3,38),5,(24,22,21))
            beam((x-4,h,25),(x+5,h+.8,25),3.3,(39,36,34))
        for x in (174,199,243,268):
            y = 171+(x-180)*.12
            beam((x-8,y,18),(x+9,y+1,18),1.6,(52,49,44))

    for y in [base,middle]:
        rad = (63 if y==middle else 64) if left else 75
        band(y-8,radius+5,9,(22,18,17))
        band(y,rad+2,10,(22,19,19),True)
        band(y,rad+2.5,2.1,(43,43,42))
        band(y+8,rad-2,3,(15,13,13))
        band(y+11,radius+6,3,(10,9,9))
        if y == middle:
            band(y+4,rad+3,6,(13,11,12))
            band(y+10,rad,2,(32,29,26))
        if left:
            if y == middle:
                # Straight, tilted front rail set out beyond the octagonal wall.
                # The short return curves behind the moon-facing corner.
                def picket(t, h):
                    return V((226+62*t+3*h/23,56+13*t-h,14+55*t**3))
                for i in range(15):
                    t = i/14
                    main = i in (0,7,14)
                    beam(picket(t,0),picket(t,27 if main else 22),
                         3.1 if main else 1.95,(17,17,17))
                    if i:
                        for h,w,c in [(0,3,(24,23,21)),(21,3,(34,33,32)),(23,1.3,(108,109,106))]:
                            beam(picket(t,h),picket((i-1)/14,h),w,c)
                for i in range(2):
                    t = i*.5
                    face([picket(u,h)+V((0,0,7)) for u,h in
                          [(t,19),(t+.5,19),(t+.5,3),(t,3)]],(50,53,52))
            continue

        def rail(t, h):
            rise = h*(.96 if y==middle else 1.1)
            if t < -.8:
                rise = h*(.96 if y==middle else 1.27)
            radius_rail = rad-6
            if t < -.7:
                radius_rail -= 1 if y==middle else 0
            pt = locate(y-rise, radius_rail*sin(t), -radius_rail*cos(t))
            if t < -.7:
                pt.x += 2.0
                if y == base:
                    pt.y -= 4*h/23
                else:
                    pt.y += 3*h/23
            if y == middle:
                # Sink the feet into the projecting fascia at both corners.
                pt.y += 4.8*max(0,1-h/15)
                pt.x -= 2*max(0,min(1,(t-.56)*4))
                if t < -.8:
                    pt.y -= 4*max(0,(t+1.45)/.7)*h/23
            return pt

        # N1 and N2 show the upper-right rail behind the projecting lip.
        spans = [(-1.65,-.76),(-.07,1.40)]
        for start,end in spans:
            n = round((end-start)*10)
            for i in range(n+1):
                t = start+(end-start)*i/n
                main = i%8==0 or i==n
                if start < -1:
                    main = i in (0,n)
                height = (28 if main else 23)+.77*sin(11*t)
                if start < -1 and i==n-1:
                    height += 4
                if t<-.8:
                    height = min(height,25 if y==middle else 27)
                beam(rail(t,0),rail(t,height),4.6 if main else 2.22,tint((44,41,37),r(.51,1.41)))
                if start < -1 and i > n//2:
                    # The shadowed side return stops below the rail.
                    back = t-(end-start)/n
                    face([rail(t,0),rail(back,0),rail(back,18),rail(t,19)],
                         (19,18,14))
                if main:
                    for h in [3,height-5,height-1]:
                        beam(rail(t,h),rail(t,h+2),6,(36,31,27))
                if i:
                    beam(rail(t,21.5),rail(t-(end-start)/n,21.5),3.2,(38,37,36))
                    if t>0:
                        beam(rail(t,23),rail(t-(end-start)/n,23),1.44,(105,104,99))
    if not left:
        # Recessed return wall and infill beneath the gallery, leaving
        # a shaft of light behind the freestanding corner column.
        for i in range(4):
            x = 374+4*i
            beam((x,217,68),(x,136,68),4.4,(28,23,17))
        for y,w in [(133,8),(137,3),(208,7)]:
            beam((352,y,64),(379,y,64),w,(21,18,15))
        beam((353,134,64),(368,137,64),3,(31,26,19))
        beam((361,178,34),(373,178,34),5,(29,23,16))
        beam((365,176,35),(365,216,35),8,(19,17,14))
        for x in [352,485.5]:
            width, color = (5.25,(34,27,21)) if x<400 else (8.7,(70,64,59))
            beam((x,216,60),(x,130,60),width,color)
            if x>400:
                beam((x-2.6,146,55),(x-2.6,178,55),2.6,(124,119,104))
            for y,w in [(135,11),(140,8),(211,10)]:
                beam((x,y,60),(x,y+4,60),w,(32,25,18))
        for x,c,w in [(396,(94,89,85),2.48),(459,(139,91,92),4.2)]:
            beam((x,136,14),(x,143,14),1.1,(16,12,10))
            length = 1.0 if x==396 else 1.28
            profile = [(0,1,0),(1,w+1,.24),(2,w*.7,.73),(5,w,1.08),
                       (8,w,.93),(10,w*.81,.68),(11,w+1,.29),(12,.4,.22)]
            turned(x,142 if x==396 else 138,14,[(h*length,u,k) for h,u,k in profile],
                   c,mat='plain')
    else:
        for x,y,anchor in [(155,85,(168,74,43)),(301,101,(286,95,43))]:
            beam(anchor,(x,y+1,19),2.1,(30,25,23))
            beam((x-(4 if x<200 else 9),y,19),(x+4,y,19),2.45,(22,18,15))
            beam((anchor[0],y+6,40),(x,y,19),1.83,(20,17,15))
            lamp(x,y+12,9,.92 if x<200 else .73,True)
        # Fade towards the unlit upper wall in world space, preserving
        # the glint along the moon-facing side of the leaning tower.
        for mat,start in [('wood',first_wood),('stone',first_stone)]:
            verts, colors = batches[mat][:2]
            for i in range(start,len(colors)):
                x,y,_ = verts[i]
                fade = min(1,max(0,(y+8)/95))
                light = .43+.29*fade+.28*min(1,max(0,(x-227)/48))
                if y > base+8:
                    light = .68+max(0,1-abs(x-177)/33)*.77
                if x > 246 and y < base:
                    light *= .88
                if y < middle and x > 232:
                    light *= 1.18
                if middle-7 < y < middle+16:
                    light *= .85
                cool = min(1,max(0,(middle-y)/40))
                colors[i] = tuple(v*light+k*cool for v,k in zip(colors[i],(-2,1.6,5.2)))

    if not left:
        # Indirect illumination under the eaves, including reflected light
        # from the paper pendant and the bright outer rim of the moon.
        for mat,start in [('wood',first_wood),('stone',first_stone)]:
            verts, colors = batches[mat][:2]
            for i in range(start,len(colors)):
                x,y,z = verts[i]
                rim = max(0,1-min(abs(x-371),abs(x-462))/26)**2
                if y>130 and 437<x<470:
                    rim += .66*max(0,1-abs(y-162)/46)
                red = max(0,1-((x-459)**2+(y-146)**2+.31*(z-14)**2)/475)**2
                colors[i] = tuple(.65*c+rim*w+red*v for c,w,v in
                                  zip(colors[i],(29,28,15),(59,26,24)))


    # Broken-pitch hip roof. Each panel runs between two swept corner
    # rafters. Only the lip of each matte tile catches the sky.
    band(crown-3,radius+5,13,(15,14,13),True)
    band(crown+8,radius+9,4,(20,19,18))

    def tile(a, t, rad, h):
        v = V((sin(a),0,-cos(a))).lerp(V((sin(a+pi/4),0,-cos(a+pi/4))),t)
        # Sweep the hips, then scallop the heavy tile course between them.
        corner = 6-1.5*v.x
        scallop = 1.34*cos(4*pi*t)+.65*sin(6*pi*t)
        rise = (corner*abs(2*t-1)**2.4+scallop)*(rad/76)**4
        x = v.x*rad
        if not left:
            # The return sweeps down into the side brackets.
            rise -= (x/74)**4*(rad/75)**2*(8-v.x)
            # Leave a sliver of sky under the upturned ridge on the west hip.
            rise -= max(0,-v.x)**6*14*max(0,1-abs(rad-62)/14)
        if left:
            return V((240+x,crown+h+.105*x-rise,d+v.z*rad))
        return V((414+x,crown+h-.12*x-rise-2.1,d+v.z*rad))

    if not left:
        # Splayed eave supports close the deep shadow over each corner.
        for side in (-1,1):
            x = 417+side*45
            h = 54-2*side
            beam((x,h+5,49),(x+side*18,h-12,49),15,(12,11,10))
            beam((x+side*3,h+10,43),(x+side*9,h+7,43),3,(22,20,19))
            beam((x,h+13,44),(x+side*15,h-6,43),9,(14,12,11))
            beam((x+side*4,h+7,43),(x+side*23,h-9,44),6,(18,15,14))
            beam((x+side*9,h+6,45),(x+side*13,h+7,45),2,(31,27,23))
            beam((x,h+14,43),(x+side*8,h+11,41),3,(19,17,14))
    profile = [(40,-33),(45,-30),(52,-21),(66,-14),(75,-11)]
    for i in range(8):
        a = i*pi/4+.045
        for j in range(12):
            t, u = j/12, (j+1)/12
            col = tint((10,10,10),r(.49,1.17))
            for (rad,h),(rad2,h2) in zip(profile,profile[1:]):
                p,b = tile(a,t,rad,h),tile(a,u,rad,h)
                q,w = tile(a,t,rad2,h2),tile(a,u,rad2,h2)
                face([p,b,w,q],col,'stone')
                beam(p,q,4.1 if j==0 else 2.5,tint(col,1.55),mat='stone')
            apron = [tile(a,v,75,-2) for v in (t,u)]
            inner = [tile(a,v,68,6) for v in (t,u)]
            face([q,w,*reversed(apron)],tint(col,1.19))
            face(apron+inner[::-1],(10,9,9))
            beam(*inner,4,(15,14,13))
            beam(*apron,3,tint((27,26,25),r(.46,1.49)))
            beam(q,w,3.5,(24,23,22))
            turned(q.x,q.y,q.z,[(-2,1,1),(0,2.7,1.21),(3,2.9,.81),(5,.7,.41)],
                   tint((30,29,28),r(.62,1.54)),6)
        tip = 77 if i in (6,7) else 73
        path = [(56,-17,3),(67,-10,3),(73,-6,3),(tip-1,-10,2),(tip,-15,1)]
        if i==6:
            # Split lip of the upturned corner, with daylight under the tip.
            start = tile(a,0,56,-21)
            bend = tile(a,0,68,-16)
            beam(start,bend,1.7,(39,37,30))
            beam(bend,tile(a,0,76,-18),1.5,(35,33,27))
        for (u,y,w),(v,h,_) in zip(path,path[1:]):
            beam(tile(a,0,u,y),tile(a,0,v,h),w,(33,31,29))
        if i in (1,2,6,7):
            hook = tile(a,0,60,7)
            beam(hook,tile(a,0,51,15),2.2,(23,21,19))
            # Pierced corner pendant, open to the sky between the stays.
            stay = tile(a,0,56,12)
            for sign in (-1,1):
                elbow = stay+V((sign*1.8,2,0))
                beam(stay,elbow,1.2,(32,30,25))
                beam(elbow,stay+V((0,4,0)),1.3,(31,28,25))
            for offset in (6,10):
                last = tile(a,0,67-offset,8)
                for t in np.linspace(0,5.6,13):
                    q = tile(a,0,64-offset+(3.8-t*.53)*cos(t),9+offset*.18+(2.8-t*.42)*sin(t))
                    beam(last,q,1.35,(29,28,25))
                    last = q
    band(crown-36,42,5,(13,13,13),True)
    # Tilt the ridge board with the eaves.
    band(crown-36,44,6,(19,18,17),True,slope=0 if left else .08)
    turned(240 if left else 414,crown-44,d,
           [(0,.2,1),(1,14,.9),(2,16,1.3),(4,16,.7),(10,15,.62)],
           (23,22,21),mat='wood')


def export():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name,(verts,colors,uvs,tris) in batches.items():
        def p(x,y,d):
            k = 1+d/FOCAL
            return ((x-320)*k/34,d/34,(134+(180-y)*k)/34)
        # Coherent warping keeps the joints closed on aged timber.
        if name == 'wood':
            def weather(x,y,z):
                warp = .65 if x < 300 else .45
                return (x+warp*(.77*sin(y*.19)+.45*cos(z*.22+y*.37)),
                        y+warp*(.73*sin(x*.17+y*.08)+.51*cos(x*.35+z*.23)),z)
            verts = [weather(*v) for v in verts]
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([p(*v) for v in verts],[],tris)
        uv = mesh.uv_layers.new()
        coords = np.array(uvs,'f')
        coords[:,1] = 1-coords[:,1]
        uv.data.foreach_set('uv',coords[np.ravel(tris)].ravel())
        if name == 'wood':
            # A neutral ash stain ties the two galleries to the crossing.
            rgb = np.asarray(colors)
            gray = rgb.mean(axis=1)[:,None]
            colors = .78*rgb+.22*gray
        if name in ('wood','stone'):
            # Cool sky fill reaches the shaded faces but falls away on
            # already bright stone and gilded edges.
            rgb = np.asarray(colors)
            shade = np.clip((89-rgb.mean(axis=1)[:,None])/70,0,1)
            colors = rgb+shade*([5.2,5.1,4.4] if name == 'wood' else [4.6,4.4,3.9])
        attr = mesh.color_attributes.new(name='Light',type='FLOAT_COLOR',domain='POINT')
        # Clamp before quantization so hot paper lanterns retain their hue.
        rgb = np.clip(np.asarray(colors,'f')/255,0,1)
        attr.data.foreach_set('color',np.column_stack([rgb,np.ones(len(colors),'f')]).ravel())
        mesh.color_attributes.active_color = attr
        mesh.update()
        obj = bpy.data.objects.new(name,mesh)
        bpy.context.collection.objects.link(obj)
    bpy.ops.export_scene.gltf(filepath=str(OUT/'ninja_hideout.glb'),export_format='GLB',
        export_materials='NONE',export_vertex_color='ACTIVE',export_normals=False,
        export_animations=False,
        export_cameras=False,export_lights=False,export_yup=True)


textures()
cliffs()
steps()
crossing()
tower(True)
tower(False)
deck(210,281,179,183,9)
deck(208,292,74,80,11)
deck(351,439,134,134,11)
face([(-192,-332,1440),(832,-332,1440),(832,692,1440),(-192,692,1440)],
     (128,128,128),'sky',[(0,0),(1,0),(1,1),(0,1)])
export()
