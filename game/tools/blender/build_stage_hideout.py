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
    grain = 128+27*noise(6, 20)+25*noise(7, 113)+10*noise(90, 256)
    grain += 10*np.sin(tau*(y*29+noise(4, 7)*.37))
    save('wood', grain)
    save('stone', 128+14*noise(8, 9)+11*noise(19, 24)+9*noise(52, 49)+7*noise(214, 246))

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
    bank = np.minimum(276+.42*x, 314+.35*abs(x-550))
    drift = y-bank+cloud*.92+noise(38, 144)*2.1
    mist = ramp(drift, [(-22,(0,0,0)), (-5,(13,13,12)), (7,(44,40,33)),
                        (32,(36,30,23)), (88,(6,6,4))])
    left = np.clip((240-x)/100,0,1)[...,None]
    sky += mist*np.clip(1+cloud[..., None]*.033,.55,1.3)*(1-left*[.14,.32,.41])
    valley = np.exp(-((x-330)/66)**2)*np.clip((y-272)/79,0,1)
    wisp = np.exp(-((y-320-.29*(x-545)+cloud*.24)/10)**2)*np.clip((x-511)/42,0,1)
    # Lift the diagonal plume off the cooler, darker floor of the valley.
    sky -= np.clip((drift-17)/39,0,1)[...,None]*left*[24,25,23]
    sky -= np.clip((x-535)/34,0,1)[...,None]*np.clip((y-278)/45,0,1)[...,None]*[6,5,5]
    sky += valley[...,None]*[27,31,23]+wisp[...,None]*[14,9,3]

    # The outer limb appears through a band of smoke on the amber side.
    radius = np.hypot(x-394, y-117)
    grain = noise(29, 26)*6+noise(74, 74)*3.1+noise(134, 99)*1.9
    halo = ramp(radius+grain*.25, [(90,(139,136,120)), (103,(143,141,128)),
                (111,(96,96,89)), (121,(40,40,36)), (134,(0,0,0))])
    rim = np.exp(-((radius-100+grain*.13)/3.3)**2)
    smoke = np.exp(-((radius-85)/17)**2)
    halo += (rim*28 + smoke*(grain*4.8-23))[...,None]
    # Waves of thin cloud scatter the warmer light above the cable.
    veil = np.exp(-((y-49)/20)**2-((x-334)/49)**2)
    halo += (veil*np.clip((124-radius)/21,0,1))[...,None]*[58,49,29]
    inner = np.hypot(x-403, y-116)+grain*.88
    width = np.interp(x, [320,355,460], [29,23,19])
    inner -= np.clip((y-132)/5,0,8)+2*np.cos(y*.11)
    alpha = np.clip(.5+(87-inner)/width, 0, 1)[..., None]
    gold = ramp(x+grain+np.minimum((y-91)*.32,11), [(312,(251,199,110)), (334,(255,249,155)),
                          (357,(255,254,182)), (465,(255,255,236))])
    alpha += (1-alpha)*np.clip((x-451)/17,0,1)[...,None]*np.clip((105-radius)/15,0,1)[...,None]*.65
    gold -= np.clip((y-157)/28,0,1)[...,None]*[6,19,16]
    # Scatter through the thin cloud between the stair and lower cable.
    haze = np.exp(-((x-318)/32)**2-((y-190)/21)**2)
    halo += haze[...,None]*[50,47,37]
    save('sky', sky+halo*(1-alpha)+gold*alpha)


def tint(c, factor):
    return tuple(v*factor for v in c)


def face(points, color, mat='wood', uv=None):
    verts, colors, coords, faces = batches[mat]
    n = len(verts)
    if uv is None:
        uv = [(0, 0), (1, 0), (1, .33), (0, .33)]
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


def boulder(x, y, d, width, height, depth, light, lean=0):
    """Broken granite shoulders with a shaded waist below the overhang."""
    n = 10
    angles = [i*tau/n+r(-.14,.14) for i in range(n)]
    last = [V((x,y,d))]*n
    shade = [light*.47]*n
    for h, radius, value in [(.09,.77,1), (.32,1,.89), (.66,.96,.62),
                             (.91,.78,.29), (1,.24,.19)]:
        row, levels = [], []
        for a in angles:
            a += r(-.13,.13)
            f = radius*r(.91,1.08)
            z = d-depth*f*cos(a)
            row.append(V((x+lean*h+width*f*sin(a), y+height*(h+r(-.06,.06)), z)))
            # Silvery grazing light, with dark joints between adjacent stones.
            edge = max(0,-sin(a+.18))**2
            bounce = .15+.14*max(0,cos(a*2+.96))
            levels.append(light*value*(bounce+edge*1.09)*r(.73,1.25))
        for i in range(n):
            j = (i+1)%n
            points = [last[i],last[j],row[j],row[i]]
            # Broken planes catch the high left key. Keep the seam at the
            # foot of each outcrop in shadow, even on the bright side.
            normal = (row[j]-last[i]).cross(last[j]-row[i]).normalized()
            key = max(0,normal.dot(V((-.69,-.68,-.25))))
            facet = .62+key*.85
            fill = (4+key*8)*value
            if x>320 and (y<240 or y>=300):
                fill *= .55
                facet *= .72
            if x>475 and y<240:
                fill += 4+key*3
            colors = [tint((1,.98,.95), 6+fill+v*facet)
                      for v in [shade[i],shade[j],levels[j],levels[i]]]
            if h == .09:
                points, colors = points[1:], colors[1:]
            face(points,colors,'stone',[(p.x/56+p.z/83,p.y/56) for p in points])
        last, shade = row, levels


def shelf(left, right, y, back, front, light, rise=0):
    """Flat landing, chipped arris and a deep return into the rock."""
    n = round((right-left)/11)
    prev = None
    for i in range(n+1):
        t = i/n
        x = left+(right-left)*t
        end = abs(2*t-1)**8
        d = front+r(-3,3)+end*9
        lip = V((x,screen_y(y,d)+r(-.52,.52)-rise,d))
        row = [V((x+end*(1-2*t)*7,screen_y(y,back)+r(-.9,.9)-rise,back)),
               lip, lip+V((0,r(2,3.5),1)), lip+V((0,r(8,14),10))]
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

    for args in [
        (146,248,14,27,45,26,66,2), (144,271,8,28,102,28,47,-3),
        (162,248,8,24,111,26,31,17), (204,246,13,30,95,20,32,-10),
        (233,242,44,23,78,20,26,-3), (175,325,9,56,165,23,19,9),
        (246,324,9,44,149,26,14,5), (285,320,6,25,95,23,16,-7),
        (385,219,34,37,76,21,19,5), (427,219,34,46,95,24,16,3),
        (371,263,24,32,44,20,78,4), (403,267,21,39,44,21,57,-3),
        (454,235,14,49,85,27,12,-16), (493,220,8,40,95,28,25,6),
        (514,225,14,23,81,17,25,3), (506,288,8,38,106,30,19,11),
        (396,305,10,44,134,27,19,9), (469,305,5,64,163,35,23,4),
        (523,311,12,28,93,23,24,4)]:
        boulder(*args)
    # Rolled shoulder catching the cool sky along the far edge.
    prev = None
    for x,y,strength in [(512,217,.86),(521,221,1),(527,226,1.15),
                         (531,237,.83),(535,247,1.04),(535,261,.83),
                         (532,269,.7),(532,277,.54),(525,295,.19)]:
        row = [V((x-u,y+v,d)) for u,v,d in [(16,11,-19),(5+2*sin(y),3,-23),(2,0,-14),(-1,1,6)]]
        if prev:
            for i in range(3):
                points = [prev[i],prev[i+1],row[i+1],row[i]]
                levels = [15,36,84,31]
                face(points,[tint((.99,1,1.02),strength*levels[k]) for k in (i,i+1,i+1,i)],
                     'stone',[(p.x/31,p.y/28) for p in points])
        prev = row
    shelf(119,212,249,48,-11,84,3.3)
    shelf(204,292,318,55,-3,87,2.7)
    shelf(351,406,310,44,-5,95,2.2)
    shelf(375,523,224,52,-12,95,3.5)


def post(x, y, d, height=27):
    beam((x,y,d),(x,y-height,d),4.2,(23,19,17))
    for h, w in [(2,5.5),(height-4,5.2),(height,6)]:
        beam((x,y-h,d),(x,y-h-2,d),w,(31,26,23))


def lamp(x, y, d, size=1, hanging=False, lean=0):
    path = [(-1, 6, 0), (-3, 6, 1), (-4, 4, 1.5), (-5, 4, .88), (-7, 2, 1.3),
            (-11, 1.5, .74), (-16, 4, .65), (-17, 5, 1.6), (-19, 5, .68)]
    if hanging:
        path = [(-13, .2, 0), (-17, 4, 1), (-19, 5, .78)]
    path.extend([(-20, 4, 1.3), (-26, 4, .4), (-27, 7.8, .72), (-29, 4.4, 1.35),
                 (-30, 3, .75), (-32, 4, .8), (-34, 2.9, 1.68), (-35, .1, 2.2)])
    turned(x, y, d, [(h*size,w*size*.94,k) for h,w,k in path], (36,34,34), lean=lean)
    for i in [-1,0,1]:
        a = i*.94
        u, z = x-23*size*lean+sin(a)*4.3*size, d-cos(a)*4.3*size
        face([(u+(cos(a)*s+t*lean)*size, y+(t-23)*size, z+sin(a)*s*size)
              for s,t in [(-.84,-1.82),(.84,-1.82),(.84,1.82),(-.84,1.82)]],
             tint((211,198,183), 1-.62*abs(i)), 'plain')


def line(a, b, sag, width):
    prev = V(a)
    for i in range(1,17):
        t = i/16
        p = V(a).lerp(V(b), t)+V((0,4*t*(1-t)*sag,0))
        beam(prev, p, width, (18, 14, 12), mat="plain")
        prev = p


def crossing():
    def pt(x,d):
        return (x, screen_y(316-(x-282)*5/77,d), d)
    for d in [4,14]:
        a,b = V(pt(276,d)),V(pt(358,d))
        beam(a,b,4.7,(15,8,10),4.8)
        beam(a-V((0,4.7,0)),b-V((0,4.7,0)),2.5,(20,12,13))
        if d == 14:
            continue
        for i in range(9):
            p = a.lerp(b,i/9)
            q = a.lerp(b,(i+.85)/9)
            for h in (0,4.7):
                lift = V((0,h+.6,4.5))
                beam(p-lift,q-lift,1.28,(160,147,140),1,mat='plain')
            beam(p+V((0,2,-3)),p-V((0,5,3)),1.9,(14,9,10))
    for i in range(12):
        x = 280+i*6.65
        beam(pt(x,4),pt(x,14),4.6,(27,18,20),3.8)
    # Bend around the front of the terrace, clear of the granite in depth.
    def fence(t,h):
        return (396+80*t,309+5*sin(t*pi)+2*t-h,-52-9*sin(t*pi))
    for i in range(17):
        t = i/16
        if i%8 == 0:
            post(*fence(t,0),21)
        else:
            beam(fence(t,0),fence(t,17),3.2,(17,13,12))
            rim = V((-1,0,-2.2))
            beam(V(fence(t,4))+rim,V(fence(t,14))+rim,1.57,(75,69,66))
        if i:
            for h,w,c in [(2,3,(21,17,16)),(16,3.5,(28,25,23)),(18,1.3,(59,56,52))]:
                beam(fence(t,h),fence(t-1/16,h),w,c)
    lamp(143,244,18,1.23)
    lamp(504,218,17,1.13)
    lamp(358,304,-5,1.04,lean=.12)
    # Parabolic approximation of a shallow catenary in the grip plane.
    line((289,102,0),(354,115,0),2.6,1.27)
    line((309,201,104),(352,190,62),1.2,1.48)


def steps():
    # The flight turns away behind the leaning tower. Draw the stone curbs
    # along both edges of the same curve as the risers.
    def edge(t, s, lift=0):
        x = 275+20*(.5-.5*cos(pi*t))+10*t**4-42*t**13
        d = 24+108*t+s*14*t**6
        return V((x+s*(13-2*t**5), 302-131*t+lift+s*5*t**6, d))

    # A recessed masonry return follows the inside of the bend.
    # The scattered coping stones interrupt this plane near the tower.
    def backing(t):
        top = edge(t,-1,-3)-V((0,0,15))
        span = 13+3*sin(16*t)
        return [top,top+V((-span,4,0)),top+V((-span-3,23,5))]

    for i in range(26):
        a, b = i/26, (i+1)/26
        k = (.08+.78*a**2)*r(.44,1.48)
        p, q = edge(a,-1), edge(a,1)
        u, v = edge(b,-1,3.8-.45*a+.27*sin(i)), edge(b,1,3.7-.47*a+.28*cos(i))
        face([p,q,v,u],tint((130,123,119),k),'stone')
        face([u,v,edge(b,1),edge(b,-1)],(9,7,10),'stone')
        if i%3 == 0:
            rock(p.x-14,p.y-7,p.z,11,9,40,r(7,14),-2)
        back_a,back_b = backing(a), backing(b)
        for j in range(2):
            k = .76+.18*sin(31*a)+.22*a
            face([back_a[j],back_b[j],back_b[j+1],back_a[j+1]],
                 [tint((1,.96,.94),f*k) for f in
                  ((55,51,30,26) if j==0 else (23,26,16,13))],'stone')
        for s in [-1,1]:
            inner = [edge(t,s,-4-5*t) for t in [a,b]]
            outer = [p+V((s*(8 if s>0 else 6),0,0)) for p in inner]
            high = (.46+.28*sin(pi*a))*(1 if s>0 else .72)
            face(inner+outer[::-1],tint((81,80,76),high),'stone')
            for row, c in [(inner,(41,37,38)),(outer,(32,29,29))]:
                face(row+[p+V((0,37,0)) for p in reversed(row)],tint(c,high),'stone')
            if s>0:
                beam(*outer,2.4,tint((65,64,61),high),mat='stone')
    face([edge(0,-1),edge(0,1),edge(0,1,15),edge(0,-1,15)],(12,10,10),'stone')
    # Broad final tread where the stair turns onto the left landing.
    face([edge(0,-1),edge(0,1),(287,315,0),(246,315,0)],
         [(62,61,61),(68,67,65),(89,87,87),(71,68,65)],'stone')
    for x in [257,292]:
        beam((x,311,12),(x,295,12),8,(41,36,33))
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
    for t in [.12,.85]:
        beam(point(t,-6)+V((0,5,0)),point(t,33)+V((0,21,0)),5,(19,15,13))


def tower(left):
    # Inclination is visible in both post and sill directions in N2.
    base = 176 if left else 215
    middle = 73 if left else 128
    crown = -45 if left else 46
    tilt = .132 if left else -.034
    d = 88 if left else 82
    radius = 57 if left else 46
    phase = .11 if left else -.26

    def locate(y, dx, dz):
        x = (207 if left else 421)+(base-y)*tilt
        return V((x+dx, y+tilt*dx, d+dz))

    def corners(y, rad):
        return [locate(y, p.x, p.z) for p in ring(0,0,0,rad,8,1,phase)]

    def band(y, rad, h, col, top=False):
        a, b = corners(y,rad), corners(y+h,rad)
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
            split = r(.2,.8)
            for l,u in [(0,split-.01),(split+.01,1)]:
                frame = [a[i].lerp(a[k],l),a[i].lerp(a[k],u),
                         b[i].lerp(b[k],u),b[i].lerp(b[k],l)]
                ctr = sum(frame,V())*.25
                block = [v.lerp(ctr,r(.10,.22))+offset*r(1.1,2.5) for v in frame]
                light = 1.36 if i in [1,6] else .92
                c = tint((15,13,12),r(.64,1.14)*light)
                strip(frame,block,c,'stone',(1.14,.73,.63,.91))
                face(block,c,'stone')
            if j==0:
                beam(a[i]+offset,corners(y+77,radius+3)[i],8,(22,17,15))

    # Framed openings in selected bays of the octagonal galleries.
    for floor, ceiling in [(base,middle+10),(middle-1,crown)]:
        bay = radius*.83 if left and floor!=base else radius
        lower, upper = corners(floor,bay),corners(ceiling,bay)
        for i in range(8):
            j = (i+1)%8
            normal = V(((lower[i].x+lower[j].x)*.5-locate(floor,0,0).x,0,
                        (lower[i].z+lower[j].z)*.5-d)).normalized()
            def frame(w, h, depth):
                l, u = .5-w, .5+w
                return [lower[i].lerp(lower[j],x).lerp(upper[i].lerp(upper[j],x),t)+normal*depth
                        for x,t in [(l,.5+h),(u,.5+h),(u,.5-h),(l,.5-h)]]
            value = (.88 if left else .73)*(.97 if floor==base else .84)
            prev = frame(.5,.5,0)
            opening = (floor==base and i in (0,7)) if left else i==0
            if not opening:
                base_color = (33,31,30) if left else (18,16,13)
                # Deep lintel shadow and uneven limewash between the stud posts.
                for k in range(4):
                    l, u = k/4, (k+1)/4
                    patch = [prev[0].lerp(prev[1],l),prev[0].lerp(prev[1],u),
                             prev[3].lerp(prev[2],u),prev[3].lerp(prev[2],l)]
                    face(patch,[tint(base_color,r(.73,1.3)*v) for v in (.38,.53,1.18,.86)],'stone')
                beam(lower[i],upper[i],9,(24,22,21))
                for t in [.07,.12,.86,.91]:
                    beam(lower[i].lerp(upper[i],t),lower[j].lerp(upper[j],t),4,(28,27,25))
                if left and i==1:
                    beam(lower[i]+V((4,0,-4)),upper[i]+V((4,0,-4)),2,(65,62,60))
                continue
            for w,h,z,col in [(.37,.36,0,(19,17,16)),(.34,.34,2,(29,25,23)),
                              (.31,.32,2,(22,20,19)),(.285,.29,0,(15,12,12)),
                              (.235,.26,0,(26,23,22)),(.21,.24,-3,(36,32,30))]:
                row = frame(w,h,z)
                strip(prev,row,tint(col,value),factors=(.54,.93,1.57,1.17))
                prev = row
            c = (33,32,30) if left else ((68,65,60) if floor==base else (38,37,32))
            face(prev,[tint(c,v) for v in [.32,.44,1.13,.91]], "stone")
            if left:
                beam(prev[0].lerp(prev[1],.47),prev[3].lerp(prev[2],.47),1.5,(17,16,16))
            beam(lower[i],upper[i],9,(29,27,26) if left else (20,16,14))

            for t in [.08,.93]:
                beam(lower[i].lerp(upper[i],t),lower[i].lerp(upper[i],t+3/(floor-ceiling)),10,(25,22,21))

    for y in [base,middle]:
        rad = 67 if left else (75 if y==base else 79)
        band(y-8,radius+5,9,(22,18,17))
        band(y,rad+2,10,(22,19,19),True)
        band(y,rad+2.5,2.4,(49,46,45))
        band(y+8,rad-2,3,(15,13,13))
        band(y+11,radius+6,3,(10,9,9))
        if y == middle:
            band(y+4,rad+3,6,(13,11,12))
            band(y+10,rad,2,(32,29,26))
        if y == base and left:
            continue

        def rail(t, h):
            rise = h*(1.22 if left else 1.06)
            if not left and t < -.8:
                rise = h*(.99 if y==middle else 1.28)
            return locate(y-rise, (rad-6)*sin(t), -(rad-6)*cos(t))

        # N1 and N2 show the upper-right rail behind the projecting lip.
        spans = [(-1.86,-.93),(-.08,1.86)] if left else [(-1.86,-.82),(-.13,1.86)]
        for start,end in spans:
            n = round((end-start)*9)
            for i in range(n+1):
                t = start+(end-start)*i/n
                main = i%8==0 or i==n
                if not left and start < -1:
                    main = i in (0,n)
                    if y == middle and i == 0:
                        continue
                height = 28 if main else 23
                if not left and t<-.8:
                    height = min(height,25 if y==middle else 27)
                beam(rail(t,0),rail(t,height),4.3 if main else 2.7,tint((28,25,24),r(.7,1.15)))
                if main:
                    for h in [3,height-5,height-1]:
                        beam(rail(t,h),rail(t,h+2),6,(36,31,27))
                if i:
                    beam(rail(t,21.5),rail(t-(end-start)/n,21.5),3.2,(48,44,40))
                    if left or t>0:
                        beam(rail(t,23),rail(t-(end-start)/n,23),1.25,(88,85,80))
                    if left:
                        beam(rail(t,4),rail(t-(end-start)/n,4),2,(54,52,49))
    if not left:
        # Recessed return wall and infill beneath the gallery, leaving
        # a shaft of light behind the freestanding corner column.
        for i in range(4):
            x = 372+4*i
            beam((x,217,68),(x,136,68),4.4,(28,23,17))
        for y,w in [(138,13),(146,5),(208,7)]:
            beam((352,y,64),(379,y,64),w,(21,18,15))
        beam((353,143,64),(372,156,64),4,(31,26,19))
        for x in [351,486]:
            beam((x,216,60),(x,132,60),6.4,(34,27,21))
            for y,w in [(140,11),(144,9),(211,10)]:
                beam((x,y,60),(x,y+4,60),w,(32,25,18))
        for x,c,w in [(396,(133,128,126),2.45),(459,(165,93,92),3.27)]:
            beam((x,136,14),(x,143,14),1.1,(16,12,10))
            turned(x,142 if x==396 else 140,14,
                   [(0,1,0),(1,w+1,.24),(2,w,.84),(5,w,1.21),
                    (10,w,.93),(11,w+1,.29),(12,.4,.22)],c,mat='plain')
    else:
        for x,y,anchor in [(151,80,(172,70,43)),(301,101,(286,95,43))]:
            beam(anchor,(x,y+1,19),2.1,(30,25,23))
            beam((x-12,y,19),(x+4,y,19),2.45,(22,18,15))
            beam((anchor[0],y+6,40),(x,y,19),1.83,(20,17,15))
            lamp(x,y+12,19,.73,True)
        # Fade towards the unlit upper wall in world space, preserving
        # the glint along the moon-facing side of the leaning tower.
        for mat,start in [('wood',first_wood),('stone',first_stone)]:
            verts, colors = batches[mat][:2]
            for i in range(start,len(colors)):
                x,y,_ = verts[i]
                fade = min(1,max(0,(y+8)/95))
                light = .31+.48*fade+.17*min(1,max(0,(x-233)/44))
                if y > base+8:
                    light = 1
                colors[i] = tint(colors[i],light)

    if not left:
        # Indirect illumination under the eaves, including reflected light
        # from the paper pendant and the bright outer rim of the moon.
        for mat,start in [('wood',first_wood),('stone',first_stone)]:
            verts, colors = batches[mat][:2]
            for i in range(start,len(colors)):
                x,y,z = verts[i]
                rim = max(0,1-min(abs(x-371),abs(x-462))/25)**2
                red = max(0,1-((x-459)**2+(y-146)**2+(z-14)**2)/780)**2
                colors[i] = tuple(.85*c+rim*w+red*v for c,w,v in
                                  zip(colors[i],(27,24,9),(41,14,10)))

    # Broken-pitch hip roof. Each panel runs between two swept corner
    # rafters. Only the lip of each matte tile catches the sky.
    band(crown-3,radius+5,13,(15,14,13),True)
    band(crown+8,radius+9,4,(20,19,18))

    def tile(a, t, rad, h):
        v = V((sin(a),0,-cos(a))).lerp(V((sin(a+pi/4),0,-cos(a+pi/4))),t)
        rise = 10*abs(2*t-1)**2.4*(rad/76)**4
        x = v.x*rad
        return V(((414 if not left else 237)+x,crown+h-.06*x-rise,d+v.z*rad))

    profile = [(42,-31),(49,-19),(59,-9),(68,-4),(76,-4)]
    for i in range(8):
        a = i*pi/4
        for j in range(9):
            t, u = j/9, (j+1)/9
            col = tint((16,15,15),r(.65,1.24))
            for (rad,h),(rad2,h2) in zip(profile,profile[1:]):
                p,b = tile(a,t,rad,h),tile(a,u,rad,h)
                q,w = tile(a,t,rad2,h2),tile(a,u,rad2,h2)
                face([p,b,w,q],col,'stone')
                beam(p,q,4.6 if j==0 else 2.5,tint(col,1.29),mat='stone')
            inner = [tile(a,v,70,5) for v in (t,u)]
            face([q,w,*reversed(inner)],(10,9,9))
            beam(*inner,4,(16,14,13))
            beam(q,w,4,(23,21,20))
            turned(q.x,q.y,q.z,[(-3,1,1),(-1,3.3,1.19),(2,3.3,.74),(4,.7,.38)],
                   tint((27,26,25),r(.66,1.8)),6)
        path = [(56,-13,6),(68,-4,8),(76,-2,7),(79,-4,5),(81,-7,2)]
        for (u,y,w),(v,h,_) in zip(path,path[1:]):
            beam(tile(a,0,u,y),tile(a,0,v,h),w,(33,31,29))
        if i in (1,2,6,7):
            hook = tile(a,0,71,7)
            beam(hook,tile(a,0,49,17),3.6,(23,21,19))
            beam(hook,hook+V((0,6,0)),1.6,(26,24,20))
            turned(*hook,[(4,.5,1),(6,2,1.1),(10,3,.76),(11,4,1.36),
                          (12,.9,.44),(15,.3,1)],(33,30,25))
            for offset in (0,8):
                last = tile(a,0,70-offset,8)
                for t in np.linspace(0,5.6,13):
                    q = tile(a,0,64-offset+(6-t*.79)*cos(t),11+offset*.3+(5-t*.6)*sin(t))
                    beam(last,q,1.65,(29,28,25))
                    last = q
    band(crown-34,46,6,(24,22,21),True)
    band(crown-36,48,3,(28,26,23),True)
    turned(414 if not left else 237,crown-48,d,
           [(0,.2,1),(3,18,.9),(5,19,1.3),(7,16,.7),(13,15,.62)],
           (28,25,21),mat='wood')


def export():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name,(verts,colors,uvs,tris) in batches.items():
        def p(x,y,d):
            k = 1+d/FOCAL
            return ((x-320)*k/34,d/34,(134+(180-y)*k)/34)
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([p(*v) for v in verts],[],tris)
        uv = mesh.uv_layers.new()
        coords = np.array(uvs,'f')
        coords[:,1] = 1-coords[:,1]
        uv.data.foreach_set('uv',coords[np.ravel(tris)].ravel())
        if name == 'wood':
            # Neutral ash stain. Retain a trace of red in the bridge slats.
            rgb = np.asarray(colors)
            gray = rgb.mean(axis=1)[:,None]
            colors = .24*rgb+.76*gray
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
# Outcrops across the seams of the deeper, load-bearing rock.
boulder(140,246,-8,24,38,15,52,13)
boulder(176,246,-8,21,32,15,42,-5)
boulder(185,276,-11,32,78,15,19,-11)
boulder(425,263,-9,34,41,19,36,-7)
boulder(482,221,-11,37,64,23,21,14)
boulder(132,247,5,14,46,19,40,5)
deck(210,281,179,183,9)
deck(208,292,74,80,11)
deck(363,439,134,134,10)
face([(-192,-332,1440),(832,-332,1440),(832,692,1440),(-192,692,1440)],
     (128,128,128),'sky',[(0,0),(1,0),(1,1),(0,1)])
export()
