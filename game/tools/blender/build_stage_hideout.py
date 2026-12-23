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
    save('wood', 128+(grain-128)*.58)
    cleavage = noise(12, 8) + .42*noise(27, 29)
    fissures = np.exp(-34*cleavage**2)
    stone = 133+18*noise(8, 9)+13*noise(19, 24)+14*noise(52, 49)+14*noise(214, 246)
    save('stone', 128+.73*(stone-128)-32*fissures+13*np.roll(fissures, 3, axis=0))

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
        (214, (6, 7, 9)), (249, (24, 35, 42)), (310, (45, 59, 67)), (369, (74, 86, 87))])

    # Diagonal banks curling in from the edges, below a clear central valley.
    bank = np.minimum(275+.39*x, 317+.4*abs(x-550))
    drift = y-bank+cloud*.46+noise(38, 144)*1.2
    mist = ramp(drift, [(-7,(0,0,0)), (-2,(8,9,9)), (5,(48,48,41)),
                        (32,(36,30,23)), (88,(6,6,4))])
    left = np.clip((240-x)/100,0,1)[...,None]
    sky += mist*(.67+.33*left)*np.clip(1+cloud[..., None]*.038,.55,1.32)*(1-left*[.13,.31,.40])
    valley = np.exp(-((x-330)/60)**2)*np.clip((y-272)/79,0,1)
    wisp = np.exp(-((y-316-.36*(x-545)+cloud*.24)/10)**2)*np.clip((x-511)/42,0,1)
    # Lift the diagonal plume off the cooler, darker floor of the valley.
    sky -= np.clip((drift-16)/41,0,1)[...,None]*left*[35,32,27]
    sky -= np.clip((x-535)/34,0,1)[...,None]*np.clip((y-278)/45,0,1)[...,None]*[2,3,6]
    sky += valley[...,None]*[21,24,17]+wisp[...,None]*[10,10,7]

    # Break up the smooth bank with the thin horizontal streaks below it.
    streak = np.exp(-((y-338+.045*x+cloud*.8)/8)**2)
    sky += (streak*left[:,:,0])[...,None]*[4,6,5]

    # The outer limb appears through a band of smoke on the amber side.
    radius = np.hypot(x-396, y-115)
    grain = noise(29, 26)*6+noise(74, 74)*3.1+noise(134, 99)*1.9
    halo = ramp(radius+grain*.31, [(90,(139,136,120)), (103,(143,141,128)),
                (110,(85,85,81)), (119,(30,31,28)), (130,(0,0,0))])
    rim = np.exp(-((radius-100+grain*.18)/1.9)**2)
    smoke = np.exp(-((radius-85)/17)**2)
    halo += (rim*34 + smoke*(grain*3.6-32))[...,None]
    # Waves of thin cloud scatter the warmer light above the cable.
    veil = np.exp(-((y-49)/20)**2-((x-334)/49)**2)
    halo += (veil*np.clip((124-radius)/21,0,1))[...,None]*[58,49,29]
    inner = np.hypot(x-407, y-102)+grain*.69
    # Vapour crosses the lower left of the disk, where it meets the stairs.
    inner += 10*np.exp(-((x-316)/13)**2-((y-165)/37)**2)
    width = np.interp(x, [320,355,460], [23,22,21])
    inner -= np.clip((y-132)/4,0,11)+2*np.cos(y*.11)
    alpha = np.clip(.5+(87-inner)/width, 0, 1)[..., None]
    gold = ramp(x+grain+np.minimum((y-91)*.32,11), [(312,(249,192,109)), (334,(255,249,155)),
                          (357,(255,254,182)), (465,(255,255,236))])
    alpha += (1-alpha)*np.clip((x-451)/17,0,1)[...,None]*np.clip((105-radius)/15,0,1)[...,None]*.65
    alpha += (1-alpha)*np.exp(-((x-482)/24)**2-((y-169)/23)**2)[...,None]*.42
    gold -= (np.clip((y-156)/32,0,1)*np.clip((442-x)/56,0,1))[...,None]*[9,22,26]
    # Cool reflected light at the white limb around the far colonnade.
    gold += np.exp(-((x-479)/23)**2-((y-164)/39)**2)[...,None]*[8,9,7]
    gold += np.exp(-((x-340)/32)**2-((y-105)/40)**2)[...,None]*[11,8,2]
    alpha *= np.clip((y-18)/27,0,1)[...,None]
    # Scatter through the thin cloud between the stair and lower cable.
    haze = np.exp(-((x-344)/18)**2-((y-192)/28)**2)
    halo += haze[...,None]*[81,71,37]
    # Soft maria under finer drifting clouds, strongest at the amber limb.
    cloudlet = noise(90, 76)*3.2+noise(185, 181)*2.7+noise(368, 306)*2
    maria = np.clip(3+noise(32, 30)*5+cloudlet, -5, 23)
    gold -= maria[...,None]*[.82,1,.88]
    halo += (cloudlet*np.clip((125-radius)/27,0,1))[...,None]
    sky += (np.clip((y-204)/90,0,1)*cloudlet*.38)[...,None]
    amber = np.exp(-((x-343)/24)**2-((y-166)/29)**2)
    sky += (np.exp(-((y-311-.39*(x-93))/19)**2)*left[:,:,0])[...,None]*[4,3,2]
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
    """Join hand-shaped break lines with split, gently eroded rock planes.

    Each control point holds screen x, height, depth and baked light.
    Keep fractures continuous along a sheet, including around the rim.
    """
    previous = None
    for row in rows:
        points = []
        for a,b in zip(row,row[1:]):
            for t in (0,.5):
                x,y,z,k = [u+(v-u)*t for u,v in zip(a,b)]
                if t:
                    x,y,z = x+r(-1,1), y+r(-1,1), z+r(-2,2)
                points.append((x,y,z,k*r(.88,1.12)))
        points.append(row[-1])
        if previous:
            for i in range(len(points)-1):
                quad = [previous[i],previous[i+1],points[i+1],points[i]]
                for a,b,c in [(0,1,2),(0,2,3)]:
                    facet = r(.77,1.23)
                    # Exposed fractures pick up the grazing sky light.
                    if i == 0 or i == len(points)-2:
                        facet *= 1.16
                    tri = [quad[j] for j in (a,b,c)]
                    face([p[:3] for p in tri],[tint(tone,p[3]*facet) for p in tri],
                         'stone',[(x/44+z/78,(y+.2*x)/43) for x,y,z,_ in tri])
        previous = points


def shelf(left, right, y, back, front, light, rise=0, overlap=None):
    """Flat landing, chipped arris and a deep return into the rock."""
    n = round((right-left)/11)
    prev = None
    for i in range(n+1):
        t = i/n
        x = left+(right-left)*t
        end = abs(2*t-1)**8
        d = front+r(-3,3)+end*9
        lip = V((x,screen_y(y,d)+r(-.52,.52)-rise,d))
        # The front half of the landing wraps over the cliff at the stair foot.
        rear = -10 if overlap and x<overlap else back
        row = [V((x+end*(1-2*t)*7,screen_y(y,back)+r(-.9,.9)-rise,rear)),
               lip, lip+V((0,r(1.3,2.6),1)), lip+V((0,r(8,14),10))]
        if prev:
            for j,k in enumerate((1,.51,.18)):
                points = [prev[j],row[j],row[j+1],prev[j+1]]
                c = tint((1,.98,.96),light*k*r(.78,1.09))
                face(points,[tint(c,f) for f in (.91,.93,1.04,1.02)],'stone',
                     [(p.x/55,(p.z-p.y)/63) for p in points])
        prev = row


def cliffs():
    # Recessed continuous cores keep the fissures dark from side views.
    for left,right,top,z in [(125,244,249,33),(218,303,318,28),
                             (363,517,223,47),(370,531,311,18)]:
        foot = 376 if left==363 else left
        face([(left,top,z),(right,top,z),(right,484,z),(foot,484,z)],(11,9,10),'stone')

    # Left escarpment. A sloping cap shears away from the vertical bedding.
    slate([
        [(121,246,13,52),(136,243,3,32),(164,245,5,9),(206,244,4,31),(245,239,31,11)],
        [(117,255,8,79),(131,252,-9,47),(155,249,-12,16),(194,248,-10,42),(243,248,14,16)],
        [(121,269,-3,24),(127,263,-15,31),(146,257,-14,35),(176,252,-16,16),(236,260,-3,13)],
        [(122,292,7,25),(134,283,-6,33),(147,275,-12,18),(180,264,-18,10),(244,263,-4,18)],
        [(114,314,3,77),(132,310,-12,29),(151,299,-14,13),(180,304,-17,10),(240,289,1,16)],
        [(117,330,2,31),(126,335,-11,15),(153,332,-9,10),(175,324,-13,11),(243,322,9,13)],
        [(127,364,18,14),(131,365,-3,17),(161,369,-4,13),(184,360,-9,16),(243,356,9,10)],
        [(132,462,19,13),(141,455,2,12),(157,465,-4,11),(202,465,0,12),(245,475,7,10)]])
    slate([
        [(166,250,-9,10),(181,248,-17,32),(204,245,-14,36),(231,249,-7,16)],
        [(157,259,-17,9),(177,256,-22,19),(202,249,-23,27),(231,248,-15,15)],
        [(167,301,-16,11),(179,310,-21,12),(209,299,-17,10),(226,294,-10,17)],
        [(168,338,-8,10),(175,334,-17,15),(208,332,-18,11),(230,330,-6,14)]])
    slate([
        [(208,312,9,22),(231,311,7,15),(258,312,7,26),(285,312,13,19),(301,314,18,13)],
        [(214,317,-2,16),(239,319,-7,9),(256,313,-6,13),(286,314,0,9),(307,316,8,11)],
        [(220,343,6,11),(237,334,-2,12),(264,343,-4,12),(294,341,4,16),(306,336,10,15)],
        [(220,455,8,16),(246,458,0,14),(260,464,8,17),(275,461,12,14),(298,449,27,13)]])
    # Compression fractures on the upper lip catch the sidelight.
    slate([
        [(121,250,-16,61),(133,247,-17,79),(145,251,-18,44),(168,247,-19,13)],
        [(119,254,-21,83),(128,251,-23,54),(142,254,-25,29),(167,248,-21,9)],
        [(122,266,-16,24),(129,259,-22,12),(143,269,-24,61),(155,260,-23,27)],
        [(125,275,-12,15),(132,268,-18,32),(142,280,-22,24),(158,282,-21,11)],
        [(126,289,-8,29),(135,281,-11,24),(152,291,-15,14),(162,294,-17,10)]])
    # Broad split faces under the overhang, with a broken silver arris.
    slate([
        [(119,283,-13,38),(131,273,-23,64),(154,260,-25,24),(172,251,-22,11)],
        [(117,310,-11,58),(128,291,-25,54),(148,280,-26,15),(171,266,-23,12)],
        [(115,317,-8,65),(126,315,-19,29),(139,305,-26,16),(167,316,-21,11)],
        [(121,330,-10,24),(127,334,-17,18),(143,329,-19,11),(173,344,-18,12)]])
    slate([
        [(175,257,-21,12),(188,251,-25,41),(201,249,-25,63),(216,248,-18,13)],
        [(174,266,-20,10),(190,260,-25,17),(205,254,-28,29),(217,259,-21,10)],
        [(175,327,-19,12),(191,306,-23,12),(208,307,-24,15),(218,301,-17,11)]])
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
        [(447,221,10,23),(463,216,7,26),(500,218,6,32),(520,221,4,40),(525,226,15,25)],
        [(453,232,-10,28),(464,227,-15,24),(497,226,-14,20),(521,227,-11,33),(530,235,0,42)],
        [(451,242,-12,25),(459,236,-17,19),(502,231,-16,18),(525,234,-15,32),(535,249,-3,36)],
        [(454,267,-12,21),(461,269,-17,15),(503,268,-18,16),(529,276,-12,16),(534,267,3,31)],
        [(452,277,-10,20),(469,275,-12,13),(503,277,-15,12),(527,281,-8,11),(534,276,-1,19)],
        [(458,307,-7,13),(469,298,-10,18),(510,309,-11,15),(527,298,-6,17),(531,294,3,13)]],
        (.97,1,1))
    slate([
        [(351,303,14,19),(391,303,7,23),(447,295,5,15),(501,285,3,16),(532,289,9,18)],
        [(354,311,-2,18),(396,310,-8,14),(447,310,-12,13),(512,306,-13,21),(542,311,6,16)],
        [(360,337,-1,19),(403,325,-13,20),(467,318,-14,17),(521,319,-21,15),(550,333,7,14)],
        [(357,363,4,14),(393,359,-10,15),(467,355,-18,14),(523,351,-15,12),(552,350,4,15)],
        [(366,474,9,18),(417,471,-2,13),(466,471,-13,14),(520,473,-9,10),(554,470,12,10)]])
    # Pale fractured shelf silhouettes the crossing lamp.
    slate([
        [(344,263,15,56),(353,262,10,73),(375,265,8,61),(406,270,8,24),(450,266,2,15)],
        [(340,271,9,83),(350,268,2,99),(375,266,1,87),(398,272,-2,35),(452,269,-3,22)],
        [(342,285,6,36),(356,276,-4,61),(374,277,-6,70),(394,281,-4,34),(454,277,-6,13)],
        [(346,292,3,29),(352,293,-4,22),(377,292,-7,42),(398,288,-7,17),(453,297,-8,17)],
        [(354,303,8,15),(359,305,-3,21),(381,305,-5,19),(406,310,-4,16),(453,310,-6,14)]])
    # Rolled shoulder catching the cool sky along the far edge.
    prev = None
    for x,y,strength in [(512,217,.86),(521,221,1),(527,226,1.15),
                         (531,237,.83),(535,247,1.04),(535,261,.83),
                         (532,269,.7),(532,277,.54),(525,295,.19)]:
        row = [V((x-u,y+v,d)) for u,v,d in [(16,11,-19),(5+2*sin(y),3,-23),(2,0,-14),(-1,1,6)]]
        if prev:
            for i in range(3):
                points = [prev[i],prev[i+1],row[i+1],row[i]]
                levels = [15,42,93,38]
                face(points,[tint((.99,1,1.02),strength*levels[k]) for k in (i,i+1,i+1,i)],
                     'stone',[(p.x/31,p.y/28) for p in points])
        prev = row
    shelf(119,214,249,20,-16,95,4.2)
    shelf(205,289,318,31,-18,88,9.6,overlap=247)
    shelf(354,406,310,34,-19,106,8.5)
    shelf(375,523,224,52,-19,101,4.6)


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
             tint((253,232,225), (1-.47*abs(i))*(1.45 if hanging else (.88 if iron<20 else 1.12))), 'plain')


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
        beam(pt(281,d),pt(361,d),2.3,(12,8,12),2.4)
    for i in range(9):
        x = 282+i*9.45+.48*sin(2.1*i)
        beam(pt(x,-1),pt(x+.62*cos(i),31),2.35,(16,13,17),2.6)
        for d in (6,22):
            beam(pt(x+1.1,d,1),pt(x+8.5,d,1),1.52,
                 tint((181,167,193),r(.69,1.18)),1,'plain')
    # Catch reflected light on the stone behind the dark fence.
    def fence(t,h):
        return V((399+75*t,308+5*sin(t*pi*.77)+2*t-h,-49-9*sin(t*pi*.86)))
    n = 14
    for i in range(n+1):
        t = i/n
        if i%7 == 0:
            post(*fence(t,0),19)
        else:
            beam(fence(t,0),fence(t,15),2.9+.3*cos(15*t),(8,7,8))
        if i:
            u = t-1/n
            rear = V((0,0,7))
            quad = [fence(u,14),fence(t,14),fence(t,3),fence(u,3)]
            face([p+rear for p in quad],[tint((1,.98,.95),k*(1-.72*t**2))
                 for k in (59,59,131,131)],'stone')
            for h,w,c in [(2,3,(12,10,10)),(15,3.6,(12,11,10)),(16,1,(32,32,31))]:
                beam(fence(t,h),fence(u,h),w,c)
    lamp(143,244,18,1.29,lean=.04)
    lamp(504,218,17,1.22)
    lamp(358,304,-30,.94,lean=.08,stretch=1.16,iron=10)
    # Parabolic approximation of a shallow catenary in the grip plane.
    line((289,99,0),(354,111,0),2.45,1.0)
    line((309,201,104),(352,190,62),1.05,1.04)


def steps():
    # The flight turns away behind the leaning tower. Draw the stone curbs
    # along both edges of the same curve as the risers.
    def edge(t, s, lift=0):
        x = 273+22*(.5-.5*cos(pi*t))+9*t**4-39*t**13
        d = 24+108*t+s*14*t**6
        return V((x+s*(16.5-4*t**5+1.3*sin(2*pi*t)), 303-135*t+lift+s*(5*t**6+.55*sin(17*t)), d))

    # A recessed masonry return follows the inside of the bend.
    # The scattered coping stones interrupt this plane near the tower.
    def backing(t):
        top = edge(t,-1,-3)-V((0,0,23))
        span = 10+2*sin(16*t)
        return [top,top+V((-span,4,0)),top+V((-span-3,23,5))]

    # Unequal runs where the stair disappears around the tower.
    runs = [i/26+.005*sin(2.25*i)*sin(pi*i/26) for i in range(27)]
    for i in range(26):
        a, b = runs[i:i+2]
        k = (.21+1.07*a**2)*r(.45,1.47)
        p, q = edge(a,-1), edge(a,1)
        u, v = edge(b,-1,4.1-.66*a+.42*sin(i)), edge(b,1,4.19-.68*a+.39*cos(i))
        face([p,q,v,u],[tint((121,120,121),k*f) for f in (1.39,.85,.39,.91)],'stone')
        face([u,v,edge(b,1),edge(b,-1)],(9,7,10),'stone')
        # A worn nose catches a sliver of light even on the lower flight.
        beam(p,p.lerp(q,r(.56,1)),r(.51,.96),tint((85,82,80),k),mat='stone')
        if i in (2,7,9,13,14,18,22):
            rock(p.x-r(9,14),p.y+r(-3,3),p.z-21,r(3,6),7,r(16,29),r(15,25),-2)
        back_a,back_b = backing(a), backing(b)
        for j in range(2):
            k = .86+.27*sin(31*a)+.22*a
            face([back_a[j],back_b[j],back_b[j+1],back_a[j+1]],
                 [tint((1,.96,.94),f*k) for f in
                  ((81,69,59,49) if j==0 else (42,29,20,18))],'stone')
        for s in [-1,1]:
            inner = [edge(t,s,-2.5-4*t+sin(65*t+s)*.8) for t in [a,b]]
            outer = [p+V((s*(5.6+1.8*t+1.3*cos(51*t)),r(-1.2,1.2),0))
                     for p,t in zip(inner,(a,b))]
            high = (.57+.5*sin(pi*a))*r(.61,1.45)
            face(inner+outer[::-1],tint((56,54,53),high),'stone')
            for row, c in [(inner,(28,27,26)),(outer,(25,24,24))]:
                face(row+[p+V((0,37,0)) for p in reversed(row)],tint(c,high),'stone')
            if i%3 != 1:
                beam(*outer,1.6,tint((65,64,61),high),mat='stone')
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
    for t in ([.33,.85] if left>320 else [.12,.85]):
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
        bay = radius*.91 if left and floor!=base else radius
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
                base_color = (29,30,31) if left else (20,18,16)
                # Deep lintel shadow and uneven limewash between the stud posts.
                for k in range(6):
                    l, u = k/6, (k+1)/6
                    patch = [prev[0].lerp(prev[1],l),prev[0].lerp(prev[1],u),
                             prev[3].lerp(prev[2],u),prev[3].lerp(prev[2],l)]
                    shade = r(.46,1.47)
                    face(patch,[tint(base_color,shade*r(.69,1.3)*v)
                                for v in (.47,.64,1.14,.96)])
                    if k%2 and not left:
                        beam(patch[0],patch[3],1.3,(14,12,12))
                beam(lower[i],upper[i],r(6.4,9.8),(22,21,21))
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
                    beam(lower[i]+V((4,0,-4)),upper[i]+V((4,0,-4)),2.1,(66,64,60))
                continue
            for w,h,z,col in [(.37,.36,0,(19,17,16)),(.34,.34,2,(29,25,23)),
                              (.31,.32,2,(22,20,19)),(.285,.29,0,(15,12,12)),
                              (.235,.26,0,(26,23,22)),(.21,.24,-3,(36,32,30))]:
                row = frame(w,h,z)
                strip(prev,row,tint(col,value),factors=(.54,.93,1.57,1.17))
                prev = row
            c = (42,40,36) if left else ((84,81,75) if floor==base else (48,47,42))
            face(prev,[tint(c,v) for v in [.32,.44,1.13,.91]], "stone")
            if not left and floor==base:
                # Side of the pillar nearest the red paper light.
                beam((461,139,15),(461,171,15),4.6,(38,29,27))
                beam((464,142,15),(464,181,15),1.8,(51,39,31))
            if left:
                beam(prev[0].lerp(prev[1],.47),prev[3].lerp(prev[2],.47),1.5,(17,16,16))
            beam(lower[i],upper[i],9,(29,27,26) if left else (20,16,14))

            for t in [.08,.93]:
                beam(lower[i].lerp(upper[i],t),lower[i].lerp(upper[i],t+3/(floor-ceiling)),10,(25,22,21))

    if left:
        # Worn sill plates and staggered corbels underneath the high deck.
        for j,x in enumerate((165,177,196,211,235,267,280)):
            h = 62+(x-164)*.135
            beam((x,h,28),(x-2,h+8+j%3*3,38),5,(24,22,21))
            beam((x-4,h,25),(x+5,h+.8,25),3.3,(39,36,34))
        for x in (174,199,243,268):
            y = 171+(x-180)*.12
            beam((x-8,y,18),(x+9,y+1,18),1.6,(52,49,44))

    for y in [base,middle]:
        rad = (60 if y==middle else 64) if left else 75
        band(y-8,radius+5,9,(22,18,17))
        band(y,rad+2,10,(22,19,19),True)
        band(y,rad+2.5,2.1,(43,43,42))
        band(y+8,rad-2,3,(15,13,13))
        band(y+11,radius+6,3,(10,9,9))
        if y == middle:
            band(y+4,rad+3,6,(13,11,12))
            band(y+10,rad,2,(32,29,26))
        if y == base and left:
            continue

        def rail(t, h):
            rise = h*((1.53+.04*sin(9*t)) if left else 1.02)
            if not left and t < -.8:
                rise = h*(.9 if y==middle else 1.57)
            radius_rail = rad-6+(1.5*sin(13*t) if left else 0)
            if not left and t < -.7:
                radius_rail -= 1 if y==middle else 0
            pt = locate(y-rise, radius_rail*sin(t), -radius_rail*cos(t))
            if not left and t < -.7:
                pt.x += 1.2
                if y == base:
                    pt.y -= 4*h/23
                else:
                    pt.y += 3*h/23
            return pt

        # N1 and N2 show the upper-right rail behind the projecting lip.
        spans = [(.035,1.78)] if left else [(-1.65,-.76),(-.07,1.40)]
        for start,end in spans:
            n = round((end-start)*(8 if left else 10))
            for i in range(n+1):
                t = start+(end-start)*i/n
                main = i%8==0 or i==n
                if not left and start < -1:
                    main = i in (0,n)
                height = (28 if main else 23)+.77*sin(11*t)
                if not left and start < -1 and i==n-1:
                    height += 4
                if not left and t<-.8:
                    height = min(height,25 if y==middle else 27)
                beam(rail(t,0),rail(t,height),4.3 if main else (2.55 if left else 2.05),tint((44,41,37),r(.51,1.41)))
                if not left and start < -1 and i > n//2:
                    # The shadowed side return stops below the rail.
                    back = t-(end-start)/n
                    face([rail(t,0),rail(back,0),rail(back,14),rail(t,16)],
                         (19,18,14))
                if main:
                    for h in [3,height-5,height-1]:
                        beam(rail(t,h),rail(t,h+2),6,(36,31,27))
                if i:
                    beam(rail(t,21.5),rail(t-(end-start)/n,21.5),3.2,((54,53,50) if left else (38,37,36)))
                    if left or t>0:
                        beam(rail(t,23),rail(t-(end-start)/n,23),1.44,((126,130,128) if left else (122,121,114)))
                    if left:
                        beam(rail(t,4),rail(t-(end-start)/n,4),2,(54,52,49))
    if not left:
        # Recessed return wall and infill beneath the gallery, leaving
        # a shaft of light behind the freestanding corner column.
        for i in range(4):
            x = 374+4*i
            beam((x,217,68),(x,136,68),4.4,(28,23,17))
        for y,w in [(133,8),(137,3),(208,7)]:
            beam((352,y,64),(379,y,64),w,(21,18,15))
        beam((353,134,64),(368,137,64),3,(31,26,19))
        for x in [352,485]:
            beam((x,216,60),(x,130,60),5.25,(34,27,21))
            for y,w in [(135,10),(137,7),(211,10)]:
                beam((x,y,60),(x,y+4,60),w,(32,25,18))
        for x,c,w in [(396,(141,137,130),2.55),(459,(182,111,115),4.32)]:
            beam((x,136,14),(x,143,14),1.1,(16,12,10))
            turned(x,142 if x==396 else 138,14,
                   [(0,1,0),(1,w+1,.24),(2,w*.7,.73),(5,w,1.08),
                    (8,w,.93),(10,w*.81,.68),(11,w+1,.29),(12,.4,.22)],c,mat='plain')
    else:
        for x,y,anchor in [(154,81,(172,70,43)),(301,101,(286,95,43))]:
            beam(anchor,(x,y+1,19),2.1,(30,25,23))
            beam((x-12,y,19),(x+4,y,19),2.45,(22,18,15))
            beam((anchor[0],y+6,40),(x,y,19),1.83,(20,17,15))
            lamp(x,y+12,9,.97 if x<200 else .73,True)
        # Fade towards the unlit upper wall in world space, preserving
        # the glint along the moon-facing side of the leaning tower.
        for mat,start in [('wood',first_wood),('stone',first_stone)]:
            verts, colors = batches[mat][:2]
            for i in range(start,len(colors)):
                x,y,_ = verts[i]
                fade = min(1,max(0,(y+8)/95))
                light = .43+.29*fade+.28*min(1,max(0,(x-227)/48))
                if y > base+8:
                    light = .74+max(0,1-abs(x-172)/29)*.61
                if x > 246 and y < base:
                    light *= .85
                if y < middle and x > 232:
                    light *= 1.13
                cool = min(1,max(0,(middle-y)/40))
                colors[i] = tuple(v*light+k*cool for v,k in zip(colors[i],(-1,1,2.8)))

    if not left:
        # Indirect illumination under the eaves, including reflected light
        # from the paper pendant and the bright outer rim of the moon.
        for mat,start in [('wood',first_wood),('stone',first_stone)]:
            verts, colors = batches[mat][:2]
            for i in range(start,len(colors)):
                x,y,z = verts[i]
                rim = max(0,1-min(abs(x-371),abs(x-462))/26)**2
                red = max(0,1-((x-459)**2+(y-146)**2+.31*(z-14)**2)/475)**2
                colors[i] = tuple(.65*c+rim*w+red*v for c,w,v in
                                  zip(colors[i],(27,26,10),(74,22,22)))


    # Broken-pitch hip roof. Each panel runs between two swept corner
    # rafters. Only the lip of each matte tile catches the sky.
    band(crown-3,radius+5,13,(15,14,13),True)
    band(crown+8,radius+9,4,(20,19,18))

    def tile(a, t, rad, h):
        v = V((sin(a),0,-cos(a))).lerp(V((sin(a+pi/4),0,-cos(a+pi/4))),t)
        # Sweep the hips, then scallop the heavy tile course between them.
        corner = 6-1.5*v.x
        scallop = 1.75*cos(4*pi*t)+.86*sin(6*pi*t)
        rise = (corner*abs(2*t-1)**2.4+scallop)*(rad/76)**4
        x = v.x*rad
        if not left:
            # The return sweeps down into the side brackets.
            rise -= (x/74)**4*(rad/75)**2*(7-2*v.x)
            # Leave a sliver of sky under the upturned ridge on the west hip.
            rise -= max(0,-v.x)**6*11*max(0,1-abs(rad-62)/14)
        if left:
            return V((240+x,crown+h+.105*x-rise,d+v.z*rad))
        return V((414+x,crown+h-.125*x-rise,d+v.z*rad))

    profile = [(44,-33),(49,-30),(56,-21),(68,-14),(75,-11)]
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
            beam(*apron,3,tint((35,34,33),r(.58,1.69)))
            beam(q,w,3.5,(24,23,22))
            turned(q.x,q.y,q.z,[(-2,1,1),(0,2.7,1.21),(3,2.9,.81),(5,.7,.41)],
                   tint((32,31,30),r(.64,1.78)),6)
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
            hook = tile(a,0,62,8)
            beam(hook,tile(a,0,49,17),2.2,(23,21,19))
            # Pierced corner pendant, open to the sky between the stays.
            stay = tile(a,0,57,14)
            for sign in (-1,1):
                elbow = stay+V((sign*2.6,3,0))
                beam(stay,elbow,1.2,(32,30,25))
                beam(elbow,stay+V((0,6,0)),1.3,(31,28,25))
            for offset in (4,10):
                last = tile(a,0,70-offset,8)
                for t in np.linspace(0,5.6,13):
                    q = tile(a,0,64-offset+(6-t*.79)*cos(t),10+offset*.25+(4-t*.5)*sin(t))
                    beam(last,q,1.35,(29,28,25))
                    last = q
    band(crown-33,46,5,(13,13,13),True)
    # Tilt the ridge board with the eaves.
    band(crown-34,49,3,(19,18,17),True,slope=0 if left else .13)
    turned(240 if left else 414,crown-39,d,
           [(0,.2,1),(1,14,.9),(2,16,1.3),(4,16,.7),(7,15,.62)],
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
                warp = 1.0 if x < 300 else .42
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
