"""Blender background build for Ninja Hideout. No input images or meshes.

Draft in N1 screen coordinates and depth away from the fighting plane.
p() inverts the perspective projection. Depth changes for flat decks and
stairs are projected explicitly so their walking surfaces stay level.
"""
from collections import defaultdict
from math import cos, sin, pi, tau, exp, radians, tan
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
    grain = 128+12*noise(6, 20)+17*noise(7, 113)+10*noise(90, 256)
    grain += 10*np.sin(tau*(y*29+noise(4, 7)*.37))
    save('wood', grain)
    save('stone', 128+14*noise(8, 9)+13*noise(19, 24)+11*noise(52, 49)+8*noise(214, 246))

    # Sky and cloud bank. The distant plane is wider than the fall camera.
    size = 512
    y, x = np.mgrid[:size, :size]*2.
    y -= 332
    x -= 192

    def ramp(t, stops):
        return np.stack([np.interp(t, [k for k, c in stops], [c[i] for k, c in stops])
                         for i in range(3)], axis=-1)

    sky = ramp(y-0.04*(x-80)+noise(13, 17)*3, [
        (220, (6, 7, 10)), (240, (16, 25, 32)), (310, (44, 64, 72)), (380, (78, 94, 97))])
    sky += np.maximum(0, noise(18, 12)+noise(55, 52)*.45)[..., None]*[.7, .25, 1.35]
    stars = ((noise(512, 512) > 2.62)*r(5, 10))[..., None]
    bank = 345-59*np.exp(-(x/99)**2)-27*np.exp(-((x-535)/88)**2)
    cloud = noise(18, 15)*6+noise(43, 45)*3+noise(105, 112)*1.2
    k = np.clip(.55+(y-bank+cloud)/19, 0, 1)[..., None]
    mist = 77+cloud+23*np.exp(-((y-bank-12)/22)**2)
    sky = sky*(1-k)+(mist[..., None]+[-5, 1, -2])*k

    # Pearly outer disc, asymmetric umbra and a gold core blowing out to
    # white on the right. Two radii keep the crescent visible through the gap.
    radius = np.hypot(x-397, y-118)
    haze = ramp(radius, [(86, (242, 237, 206)), (100, (164, 165, 148)),
                         (108, (104, 106, 100)), (120, (38, 39, 40)), (138, (0, 0, 0))])
    umbra = np.hypot(x-381, y-112)+noise(32, 29)*1.5
    grain = noise(20, 17)*9+noise(49, 38)*4
    shadow = (np.clip((90-umbra)/8, 0, 1)*np.clip((350-x)/32, 0, 1))[..., None]
    haze = haze*(1-shadow)+shadow*([146, 136, 105]+grain[..., None])
    inner = np.hypot(x-406, y-119)+noise(20, 23)*3.4
    alpha = np.clip((94-inner)/20, 0, 1)[..., None]
    gold = ramp(x+grain*.4, [(321,(252,236,122)), (344,(255,254,174)),
                            (392,(255,255,222)), (468,(255,255,255))])
    save('sky', sky+stars*(radius > 121)[..., None]+haze*(1-alpha)+gold*alpha
         +30*np.exp(-((umbra-89)/2.6)**2)[..., None]*(radius < 108)[..., None])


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


def rock(x, y, d, width, depth, height, light, cap, shift=0, flat=False):
    """Rounded, cleft basalt in offset rings, with soft occlusion near breaks."""
    n = 13
    angles = [i*tau/n+r(-.13, .13) for i in range(n)]
    lobes = [r(.89, 1.1) for i in angles]
    prev = None
    profile = [(0, .025, cap), (.008, .66, cap), (.026, .87, cap*.96),
               (.066, .97, light*1.26), (.18, 1, light*.87), (.38, .94, light*.54),
               (.71, .98, light*.38), (1, .82, light*.32)]
    for t, radius, value in profile:
        row, col = [], []
        for a, lobe in zip(angles, lobes):
            f = lobe*radius*r(.95, 1.06)
            u = x+shift*t+width*f*sin(a)
            z = d-depth*f*cos(a)
            v = y+t*height+r(-1, 1)*min(1+t*20, height*.065)
            if flat:
                v = screen_y(v, z) - max(z, 0)*.12
            row.append((u, v, z))
            side = -sin(a) if x < 320 else sin(a)
            k = (.5+.35*side+.5*max(0, side)**4) if t > .03 else 1
            col.append(tint((1, .98, .96) if t < .03 else (1, .97, 1.01),
                            r(.82, 1.16)*max(8, value*k)))
        if prev:
            for i in range(n):
                j = (i+1) % n
                face([prev[i], prev[j], row[j], row[i]],
                     [colors[i], colors[j], col[j], col[i]], 'stone',
                     [(0,0),(.37,0),(.37,max(.1,t*2)),(0,max(.1,t*2))])
        else:
            for i in range(1, n-1):
                face([row[0], row[i], row[i+1]], col[i], 'stone')
        prev, colors = row, col


def screen_y(y, d):
    return 180+(y-180)*FOCAL/(FOCAL+d)


def cliffs():
    # Back masses, protruding vertical lobes, separate worn standing stones.
    for params in [
        (195, 245, 60, 83, 45, 298, 26, 32, 12),
        (154, 251, 16, 41, 36, 190, 47, 55, 2),
        (146, 261, 1, 24, 31, 46, 49, 46, -9),
        (180, 256, -4, 23, 25, 62, 28, 32, 5),
        (185, 252, 5, 29, 31, 156, 25, 39, 3),
        (222, 249, 26, 28, 21, 164, 29, 32, 5),
        (268, 305, 85, 46, 28, 218, 20, 30, -18),
        (253, 322, 8, 57, 21, 184, 19, 28, -8),
        (444, 273, 53, 104, 57, 224, 24, 48, 13),
        (396, 270, 32, 54, 25, 133, 59, 80, 9),
        (370, 277, 18, 26, 21, 38, 62, 75, 4),
        (478, 286, 24, 80, 43, 219, 29, 40, 5),
        (495, 225, 19, 44, 43, 192, 50, 76, 2),
        (411, 315, 1, 54, 19, 161, 24, 40, 0)]:
        rock(*params)
    for x, y, w, c in [(135,249,21,81),(168,249,21,73),(197,249,17,61),
                       (225,318,24,61),(260,318,26,77),(372,310,19,88),
                       (397,310,19,68),(432,311,30,56),(488,224,33,78)]:
        rock(x, y, 3, w, 28, 13, 32, c, flat=True)
    for a,b in [((198,222,25),(201,242,8)),((201,242,8),(208,252,-19)),
                ((208,252,-19),(214,322,-26)),((214,322,-26),(211,407,-27))]:
        beam(a, b, 1.8, (25, 23, 22))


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
    turned(x, y, d, [(h*size,w*size,k) for h,w,k in path], (49, 46, 49), lean=lean)
    for i in [-1,0,1]:
        a = i*.94
        u, z = x-23*size*lean+sin(a)*4.3*size, d-cos(a)*4.3*size
        face([(u+(cos(a)*s+t*lean)*size, y+(t-23)*size, z+sin(a)*s*size)
              for s,t in [(-1.55,-2),(1.55,-2),(1.55,2),(-1.55,2)]],
             tint((224,177,158), 1-.37*abs(i)), 'plain')


def line(a, b, sag):
    prev = V(a)
    for i in range(1,17):
        t = i/16
        p = V(a).lerp(V(b), t)+V((0,4*t*(1-t)*sag,0))
        beam(prev, p, .91, (27, 20, 18))
        prev = p


def crossing():
    def pt(x,d):
        return (x, screen_y(316-(x-282)*5/77,d), d)
    for d in [-10,10]:
        beam(pt(279,d),pt(363,d),3.4,(36,24,28),3.5)
    for i in range(13):
        x = 283+i*6.25
        beam(pt(x,-10),pt(x,10),3.1,(40,29,32),2.6)
    for x in range(402,468,6):
        beam((x,316,-10),(x,299,-10),2.4,(18,13,13))
    for x in [402,463]:
        post(x,317,-10,21)
    beam((401,299,-10),(464,299,-10),3,(28,20,19))
    lamp(141,246,17,1.13)
    lamp(509,222,21,1.19)
    lamp(358,307,2,.99,lean=.13)
    line((299,101,39),(356,113,40),1.6)
    line((248,209,131),(368,188,127),10)


def steps():
    # The flight turns away behind the leaning tower. Draw the stone curbs
    # along both edges of the same curve as the risers.
    def edge(t, s, lift=0):
        x = 272+23*(.5-.5*cos(pi*t))+11*t**4-42*t**13
        d = 18+114*t+s*14*t**6
        return V((x+s*(18-6*t**5), 309-138*t+lift+s*(5*t**6+.65*sin(41*t)), d))

    for i in range(26):
        a, b = i/26, (i+1)/26
        k = (.25+.75*a**2)*r(.66,1.26)
        p, q = edge(a,-1), edge(a,1)
        u, v = edge(b,-1,3.2+.41*sin(i)), edge(b,1,3.1+.5*cos(i))
        face([p,q,v,u],tint((107,102,99),k),'stone')
        face([u,v,edge(b,1),edge(b,-1)],tint((19,16,18),k+.33),'stone')
        for s in [-1,1]:
            inner = [edge(a,s,-4),edge(b,s,-4)]
            outer = [p+V((s*7,0,0)) for p in inner]
            face(inner+outer[::-1],tint((83,80,76),k),'stone')
            for row, c in [(inner,(39,34,33)),(outer,(43,40,40))]:
                face(row+[p+V((0,34,0)) for p in reversed(row)],tint(c,k),'stone')
    face([edge(0,-1),edge(0,1),edge(0,1,15),edge(0,-1,15)],(12,10,10),'stone')
    for x in [250,294]:
        beam((x,314,12),(x,300,12),9,(26,23,23))
        post(x,303,12,7)


def deck(left, right, ya, yb, n):
    def point(t, d):
        x = left+(right-left)*t
        return V((320+(x-320)*FOCAL/(FOCAL+d), screen_y(ya+(yb-ya)*t, d), d))
    for i in range(n):
        a, b = i/n, (i+.96)/n
        front, back = -10+r(-.8,.8), 35
        top = [point(a,front), point(a,back), point(b,back), point(b,front)]
        c = tint((85,78,74),r(.86,1.23))
        bottom = [p+V((0,3,0)) for p in top]
        face(top,c)
        strip(top,bottom,c,factors=(.55,.24,.31,.53))
        face(bottom,tint(c,.21))
    beam(point(0,-8)+V((0,4,0)),point(1,-8)+V((0,4,0)),3.5,(26,21,20),6)
    for t in [.12,.85]:
        beam(point(t,-6)+V((0,5,0)),point(t,33)+V((0,21,0)),5,(19,15,13))


def tower(left):
    # Inclination is visible in both post and sill directions in N2.
    base = 176 if left else 217
    middle = 77 if left else 130
    crown = -45 if left else 45
    tilt = .132 if left else -.018
    d = 88 if left else 82
    radius = 59 if left else 49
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

    # Masonry courses recessed behind the timber frame.
    for j in range(7):
        y = base+9+j*11
        a = corners(y, radius+1)
        b = corners(y+11,radius+1)
        for i in [0,1,2,5,6,7]:
            k = (i+1)%8
            face([a[i],a[k],b[k],b[i]],(10,8,7),'stone')
            offset = V(((a[i].x+a[k].x)*.5-locate(y,0,0).x,0,
                        (a[i].z+a[k].z)*.5-d)).normalized()
            split = r(.2,.8)
            for l,u in [(0,split-.01),(split+.01,1)]:
                frame = [a[i].lerp(a[k],l),a[i].lerp(a[k],u),
                         b[i].lerp(b[k],u),b[i].lerp(b[k],l)]
                ctr = sum(frame,V())*.25
                block = [v.lerp(ctr,r(.10,.22))+offset*r(1.1,2.5) for v in frame]
                light = 1.65 if (left and i in [1,6]) or (not left and i==7) else 1
                c = tint((20,16,15),r(.55,1.12)*light)
                strip(frame,block,c,'stone',(1.4,.65,.52,.87))
                face(block,c,'stone')
            if j==0:
                beam(a[i]+offset,corners(y+77,radius+3)[i],8,(22,17,15))

    # Eight bays. A recessed paper panel, sill and two stepped surrounds.
    for floor, ceiling in [(base,middle+10),(middle-1,crown)]:
        lower, upper = corners(floor,radius),corners(ceiling,radius)
        for i in range(8):
            j = (i+1)%8
            normal = V(((lower[i].x+lower[j].x)*.5-locate(floor,0,0).x,0,
                        (lower[i].z+lower[j].z)*.5-d)).normalized()
            def frame(w, h, depth):
                l, u = .5-w, .5+w
                return [lower[i].lerp(lower[j],x).lerp(upper[i].lerp(upper[j],x),t)+normal*depth
                        for x,t in [(l,.5+h),(u,.5+h),(u,.5-h),(l,.5-h)]]
            value = (1.08 if left else .8)*(.97 if floor==base else .84)
            prev = frame(.5,.5,0)
            for w,h,z,col in [(.37,.36,0,(19,17,16)),(.34,.34,2,(29,25,23)),
                              (.31,.32,2,(22,20,19)),(.285,.29,0,(15,12,12)),
                              (.235,.26,0,(26,23,22)),(.21,.24,-3,(36,32,30))]:
                row = frame(w,h,z)
                strip(prev,row,tint(col,value),factors=(.54,.93,1.57,1.17))
                prev = row
            lit = (i==0 and floor==base)
            c = (46,43,41) if lit else (23,22,21)
            face(prev,[tint(c,v) for v in [.45,.56,1.36,.94]])
            beam(prev[0].lerp(prev[1],.47),prev[3].lerp(prev[2],.47),1.2,(21,19,18))
            if lit:
                face([v+normal*.2 for v in (prev[0].lerp(prev[3],.69),
                      prev[1].lerp(prev[2],.3),prev[2],prev[3])],
                     [(29,27,25),(35,34,33),(72,68,64),(58,57,55)],'plain')
            beam(lower[i],upper[i],8,(28,24,22) if left else (20,16,14))
            for t in [.08,.93]:
                beam(lower[i].lerp(upper[i],t),lower[i].lerp(upper[i],t+3/(floor-ceiling)),10,(25,22,21))

    for y in [base,middle]:
        rad = (67 if y==base else 71) if left else 77
        band(y-8,radius+5,9,(22,18,17))
        band(y,rad,8,(22,19,19),True)
        band(y,rad+.3,1.4,(42,39,38))
        band(y+8,rad-2,3,(15,13,13))
        band(y+11,radius+6,3,(10,9,9))
        if y == base and left:
            continue

        def rail(t, h):
            rise = h*(1.38 if left else 1.12)
            return locate(y-rise, (rad-6)*sin(t), -(rad-6)*cos(t))

        # The front is open where the projecting strip enters each gallery.
        for start,end in [(-1.86,-.93),(-.08 if left else -.06,1.86)]:
            n = round((end-start)*9)
            for i in range(n+1):
                t = start+(end-start)*i/n
                main = i in (0,n,n//2)
                beam(rail(t,0),rail(t,28 if main else 23),4.3 if main else 2.7,(21,17,15))
                if main:
                    for h in [3,23,27]:
                        beam(rail(t,h),rail(t,h+2),6,(36,31,27))
                if i:
                    beam(rail(t,21.5),rail(t-(end-start)/n,21.5),3.2,(43,39,35))
    if not left:
        for x in [353,488]:
            beam((x,216,60),(x,136,60),7.5,(30,24,17))
            for y,w in [(142,11),(146,9),(211,10)]:
                beam((x,y,60),(x,y+4,60),w,(32,25,18))
        for x,c in [(398,(101,91,74)),(430,(57,57,83)),(462,(176,79,71))]:
            beam((x,136,14),(x,144,14),.9,(16,12,10))
            turned(x,143,14,[(0,2,0),(1,3,.32),(2,3.6,.9),(6,4,1.12),
                             (10,3.7,.82),(11,2.6,.61),(13,2,.35),(14,.3,.26)],c,mat='plain')
    else:
        for x,y in [(151,76),(299,97)]:
            anchor = (160,68,49) if x < 200 else (285,91,49)
            beam(anchor,(x,y+4,39),2.7,(35,28,23))
            beam((x-9,y+4,39),(x+7,y+4,39),2.6,(23,19,16))
            lamp(x,y+14,39,.62,True)
    # Eaves with upward-curled corners, scalloped tile ends and ridge caps.
    band(crown-3,radius+5,13,(15,12,9),True)
    band(crown+8,radius+9,4,(20,16,13))
    for i in range(8):
        angle = i*pi/4
        def tile(t, rad, h):
            a = angle+t*pi/4
            rise = abs(2*t-1)**2.7
            return locate(crown+h-rise*11*(rad/85)**3,rad*sin(a),-rad*cos(a))
        for j in range(10):
            t, u = j/10,(j+1)/10
            col = tint((22,21,21),r(.72,1.24))
            for rad,h,rad2,h2 in [(18,-42,52,-32),(52,-32,69,-10),(69,-10,84,0)]:
                a,b = tile(t,rad,h),tile(u,rad,h)
                v,w = tile(t,rad2,h2),tile(u,rad2,h2)
                face([a,b,w,v],col)
                if i in [0,1,6,7] or j==0:
                    beam(a,v,4.6 if j==0 else 2,tint(col,1.47))
            a,b = tile(t,84,0),tile(u,84,0)
            mid = a.lerp(b,.5)+V((0,2.4,0))
            beam(a,mid,2.8,(40,37,34))
            beam(mid,b,2.8,(31,28,27))
            face([a,b,tile(u,66,9),tile(t,66,9)],(14,12,11))
        beam(tile(0,80,-1),tile(0,88,-4),5,(39,36,31))
        beam(tile(0,74,8),tile(0,62,21),3,(31,24,19))
        if i in [2,6]:
            beam(tile(0,74,7),tile(0,74,17),1.2,(24,18,16))
            lamp(*tile(0,74,31),.54,True)
    band(crown-43,53,6,(28,26,23),True)
    band(crown-50,18,7,(30,29,26),True)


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
        attr = mesh.color_attributes.new(name='Light',type='FLOAT_COLOR',domain='POINT')
        attr.data.foreach_set('color',np.column_stack([np.asarray(colors,'f')/255,
                                                      np.ones(len(colors),'f')]).ravel())
        mesh.color_attributes.active_color = attr
        mesh.update()
        obj = bpy.data.objects.new(name,mesh)
        bpy.context.collection.objects.link(obj)
    bpy.ops.export_scene.gltf(filepath=str(OUT/'ninja_hideout.glb'),export_format='GLB',
        export_materials='NONE',export_vertex_color='ACTIVE',export_animations=False,
        export_cameras=False,export_lights=False,export_yup=True)


textures()
cliffs()
steps()
crossing()
tower(True)
tower(False)
deck(210,281,179,183,9)
deck(208,292,74,80,11)
deck(379,481,224,224,16)
deck(363,439,134,134,10)
face([(-192,-332,1440),(832,-332,1440),(832,692,1440),(-192,692,1440)],
     (128,128,128),'sky',[(0,0),(1,0),(1,1),(0,1)])
export()
