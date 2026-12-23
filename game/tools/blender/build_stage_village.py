"""blender -b -t 4 --python-exit-code 1 -P game/tools/blender/build_stage_village.py

Village, using the active rectangle of the V1 survey. No reference files are
read. Each group is modelled in local picture units at a chosen depth.
"""
from collections import defaultdict
from math import cos, exp, pi, sin, sqrt, tau
from pathlib import Path
import random

import bpy
from mathutils import Vector
import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parents[2] / 'assets/stages/village'
TEX = OUT / 'textures'
TEX.mkdir(exist_ok=True, parents=True)
rng = random.Random(2301)
rand = rng.uniform
V = Vector
D = 12.845
batches = defaultdict(lambda: ([], [], [], []))


def textures():
    size = 512
    gen = np.random.default_rng(739)
    y, x = np.mgrid[:size, :size] / size

    def noise(w, h=None):
        h = h or w
        tile = gen.standard_normal((h, w)).astype('f')
        return np.array(Image.fromarray(np.tile(tile, (3, 3))).resize(
            (size, size), Image.Resampling.BICUBIC, box=(w, h, w*2, h*2)))

    def save(name, value):
        Image.fromarray(np.clip(value, 0, 255).astype('uint8')).save(TEX / (name+'.png'))

    # Multipliers are stored around 128. Warp the bark along the trunk.
    shift = .03*noise(5, 2)+.006*noise(23, 6)
    grooves = noise(57, 6)[np.arange(size)[:, None], ((x+shift)*size).astype(int) % size]
    save('bark', 128+13*noise(13, 4)+7*noise(162, 49)+10*grooves
         -55*np.maximum(0, grooves-.95)+19*np.maximum(0, np.roll(grooves, 2, 1)-.9))
    save('stone', 128+13*noise(5)+11*noise(23)+7*noise(123)+4*noise(370))
    save('bronze', 128+5*noise(9)+4*noise(50)+6*noise(250)-18*np.maximum(0, noise(140)-1.5))
    fields = 127+13*noise(5)+10*noise(27)+8*noise(85)+12*noise(320, 163)
    save('grass', np.stack([fields, fields+3*noise(16), fields-6*noise(7)], 2))
    # V1 sky field covers (-300,-300) to (940,380).
    u, v = 1240*x-300, 680*y-300
    cloud = 3*noise(23, 12)+1.6*noise(65)
    v += cloud*.65
    stops = [-300, -80, 18, 70, 101, 123, 145, 162, 220, 380]
    rgb = [(55,128,203),(143,194,248),(192,234,255),(139,206,252),(134,202,250),
           (165,227,255),(229,255,232),(255,255,181),(231,206,126),(150,162,92)]
    sky = np.stack([np.interp(v, stops, channel) for channel in zip(*rgb)], 2)
    save('sky', sky+cloud[:, :, None])


def scale(c, k):
    return tuple(max(0, min(255, a*k)) for a in c)


def layer(distance):
    global depth, unit
    depth = distance
    unit = (1+depth/D)/40


def grid(mat, rows):
    points, uv, colors, faces = batches[mat]
    width = len(rows[0])
    for j, row in enumerate(rows):
        for i, ((x, y, z), u, v, c) in enumerate(row):
            k = len(points)
            # Blender Z up. glTF export converts to Godot Y up, camera at +Z.
            points.append(((x-320)*unit, depth-z*unit, 2.7+(184-y)*unit))
            uv.append((u, 1-v))
            colors.append((*c, 255))
            if j and i:
                faces.append((k-width-1, k-width, k, k-1))


def paint(c, p, n):
    if callable(c):
        return c(p, n)
    return scale(c, .74-.29*n.y+.16*n.x+.13*n.z)


def sweep(path, c, mat='stone', sides=12, rough=0, flatten=1):
    """Tapered limbs and turned metal, with a transported radial frame."""
    path = [V(p) for p in path]
    front = V((0, 0, 1))
    rows = []
    length = 0
    phase = rand(0, tau)
    for i, p in enumerate(path):
        a, b = path[max(i-1, 0)], path[min(i+1, len(path)-1)]
        if i:
            length += (p.xyz-a.xyz).length
        axis = (b.xyz-a.xyz).normalized()
        if abs(front.dot(axis)) > .99:
            front = V((0, 1, 0))
        right = axis.cross(front).normalized()
        front = right.cross(axis).normalized()
        slope = (b.w-a.w)/(b.xyz-a.xyz).length
        row = []
        for j in range(sides+1):
            ang = j*tau/sides
            ripple = rough*(sin(5*ang+phase+length*.02)+.48*cos(9*ang-phase)+.25*sin(13*ang))
            radial = right*sin(ang)+front*cos(ang)*flatten
            pos = p.xyz+radial*p.w*(1+ripple)
            n = (radial-axis*slope).normalized()
            row.append((pos, j/sides, length/84, scale(paint(c, pos, n), 1+1.7*ripple)))
        rows.append(row)
    grid(mat, rows)


def oval(center, radii, c, mat='stone', tilt=0, rough=0, sides=12, rings=7):
    w, h, d = radii
    phase = rand(0, tau)
    rows = []
    for j in range(rings+1):
        b = pi*(j/rings-.5)
        row = []
        for i in range(sides+1):
            a = tau*i/sides
            x, y, z = sin(a)*cos(b), sin(b), cos(a)*cos(b)
            k = 1+rough*(sin(a*3+b+phase)+.54*sin(7*a-b*3))*cos(b)
            n = V((x/w, y/h, z/d)).normalized()
            n.xy = (n.x*cos(tilt)-n.y*sin(tilt), n.y*cos(tilt)+n.x*sin(tilt))
            p = V(center)+V((x*w*cos(tilt)-y*h*sin(tilt), y*h*cos(tilt)+x*w*sin(tilt), z*d))*k
            row.append((p, i/sides, j/rings, scale(paint(c, p, n), k)))
        rows.append(row)
    grid(mat, rows)


def horizon():
    layer(38)
    grid('sky', [[((x,y,0),i,j,(128,128,128)) for i,x in enumerate((-300,940))]
                 for j,y in enumerate((-300,380))])
    # Two distant pagodas and overlapping, hazy slopes.
    layer(19)
    for x, y, w in [(432, 86, 21), (382, 127, 9)]:
        s = w/21
        sweep([(x,y-8*s,0,.2*s),(x,y,0,2*s),(x,y+62*s,0,8*s),(x,y+87*s,0,13*s)], (108,88,73))
        for k in range(3):
            roof(x, y+(10+15*k)*s, (16+4*k)*s, 9*s, 0, True)
    for dist, cx, cy, radius, c in [(16,215,137,135,(131,132,68)),
                                   (14,464,134,143,(126,127,66))]:
        layer(dist)
        rows = []
        for j in range(22):
            row = []
            for i in range(141):
                x = i*6-100
                t = (x-cx)/radius
                y = cy+32*t*t+1.3*sin(x*.061)+j*7
                glow = exp(-((x-361)/58)**2-((y-151)/29)**2)
                value = .97-.046*min(j,13)+.35*glow+.05*sin(.048*x+j*.4)
                row.append(((x,y,12*sin(t)-j), x/250,y/220,scale(c,value)))
            rows.append(row)
        grid('grass', rows)


def roof(cx, y, w, h, tilt, far=False):
    # Swept eaves, with a second continuous rolled lip and dark soffit.
    wall = (93,61,50) if far else (37,29,24)
    tile = (91,78,80) if far else (61,57,52)
    sweep([(cx,y-h*.59,-7,w*.47),(cx,y+1,-7,w*.66),(cx,y+h*1.6,-7,w*.63)],
          wall, sides=8, flatten=.6)
    for lower in (False, True):
        rows = []
        for j in range(7):
            v = j/6
            row = []
            for i in range(41):
                t = (i-20)/20
                s = .5+.5*v
                x = cx+t*w*s
                up = (.14+.45*v)*abs(t)**5*h
                py = y-h*(1-v)**2-up+tilt*t*s
                z = w*(.67*v-.13*abs(t))
                if lower:
                    py += h*.26*v
                    z -= .8
                color = scale(tile, (.59 if lower else .92+.09*cos(i*pi)+.14*(1-v)))
                row.append(((x,py,z), i/40,v,color))
            rows.append(row)
        grid('stone', rows)
        sweep([(*p,h*.061) for p,_,_,_ in rows[-1]], scale(tile,.75), sides=6)
    sweep([(cx+t*w*.55,y-h*(1.02+.21*t**6)+tilt*t*.55,0,h*.069)
           for t in [-1,-.88,-.5,0,.5,.88,1]], tile, sides=6)


def hillside():
    layer(11)
    for x,y,w,t in [(145,128,42,-7),(194,95,37,0),(246,130,37,6)]:
        roof(x,y,w,25,t)
    for x,y,w,h in [(194,188,29,89),(145,198,36,58),(246,194,39,49)]:
        sweep([(x,y-h,-10,w*.67),(x,y-h*.74,-10,w*.85),(x,y-h*.66,-10,w*.74),
               (x,y-h*.36,-9,w*.98),(x,y,-10,w),(x,y+85,-10,w*1.71)],
              (62,61,38), 'stone', 17, .102)
        for i in range(14):
            u,v = rand(-.94,.94), rand(.19,1)
            oval((x+u*w, y-h*(1-v), w*.54), (rand(5,19),rand(4,10),7),
                 scale((87,88,54),.48+v*.66), 'grass', rough=.19, sides=8, rings=4)
    layer(9)
    # Continuous earth beyond the grassy lip, visible from the higher V2 lens.
    grid('stone', [[((u,v,0), u/110,v/94,(22,23,11)) for u in (-160,800)]
                   for v in (219,520)])
    for x,y,w,h in [(126,212,95,22),(251,236,111,29),(404,241,114,37),(499,209,77,28)]:
        oval((x,y,0),(w,h,18),(66,69,37),'grass',rough=.08,sides=32)
    # Red gate behind the right shoulder.
    layer(7)
    for x in (352,391):
        sweep([(x,159,0,2.3),(x,173,0,2.05),(x,227,0,2.95)], (78,48,29),'bark')
        sweep([(x,206,0,3.5),(x,227,0,4.1)], (41,36,22))
    sweep([(342,156,1,1),(348,159,1,3),(365,161,1,3.5),(378,161,1,3.5),
           (397,159,1,3),(404,156,1,1)], (102,55,33),'bark')
    sweep([(345,170,1,1.45),(398,170,1,1.45)], (81,47,32),'bark')
    sweep([(371,162,1,2),(371,170,1,2)], (85,57,34))


def bronze(p, n):
    # Narrow warm highlights on the cast rim, soft light on the face and chest.
    key = max(0, n.dot(V((.37,-.53,.762))))
    spec = max(0, n.dot(V((.26,-.44,.859))))**29
    rim = max(0, n.dot(V((-.84,-.4,.36))))**16
    warm = exp(-((p.x-279)/20)**2-((p.y-150)/31)**2)
    foot = exp(-((p.x-285)/25)**4-((p.y-278)/7)**2)
    shade = .074+(.21+.56*warm+1.1*foot)*key**1.45+.106*warm+.4*foot
    if p.y < 145:
        shade += .09*key
    shine = spec*.88+rim*.45+.36*max(0,-n.y)**7
    if p.y < 141:
        shine += .34*max(0, n.dot(V((.41,-.31,.855))))**8
    if 141 < p.y < 203:
        # Deep occlusion inside both draped sleeves.
        cover = min(1, abs(p.x-279)/23) * min(1, (p.y-141)/20)
        shade *= 1-.49*cover
        shine *= 1-.48*cover
    if p.y > 174:
        shade *= .73+.27*foot
        shine *= .38+.34*foot
        if 199 < p.y < 252 and n.z > .14:
            shine += .56*max(0, -n.y)**10
    return tuple(min(255, s+h*shine) for s,h in zip(scale((151,124,65),shade),(183,174,151)))


def cast(path, color=bronze, sides=16, flatten=1):
    sweep(path,color,'bronze',sides,flatten=flatten)


def bead(p, size, tilt=0, color=bronze, sides=14):
    oval(p,size,color,'bronze',tilt,sides=sides,rings=max(6,sides//2))


def statue():
    layer(2.55)
    x = 279
    # From the floor up, flared foot, engraved band, turned neck, lotus seat.
    profile = [(297,48),(278,48),(277,49),(276,47),(275,43),(271,43),(270,46),(268,45),
               (266,38),(263,36),(259,32),(255,32),(253,46),(250,51),(243,53),(235,52),(228,49)]
    cast([(x,y,0,w) for y,w in profile], sides=64, flatten=.68)
    for i in range(34):
        a = (i-16.5)*.088
        bead((x+43*sin(a),274,29.2*cos(a)),(1.25,2.15,1.12),.19,sides=8)
    for i in range(9):
        a = (i-4)*.356
        bead((x+34*sin(a),262,23*cos(a)), (5,4.4,3.5),sides=10)
    for j in range(3):
        for i in range(11):
            a = (i-5+.5*(j%2))*.308
            radius = 50+4*sin(j*1.6)
            px, pz = x+radius*sin(a),radius*.7*cos(a)
            py = 229+j*8
            cast([(px,py+8,pz,1),(px,py+6,pz,5),(px,py+1,pz,8.5),
                  (px,py-2,pz+1,7.3),(px,py-5,pz,3.8),(px,py-9,pz-1,.32)],
                 sides=12,flatten=.62)
    # Seated robe, outward knees and folded hems.
    bead((x,211,0),(41,18,22),sides=26)
    for sign in [-1,1]:
        bead((x+sign*25,212,9),(23,14.5,19),-sign*.26,sides=24)
        for j in range(3):
            cast([(x+sign*u, v+4*j, z, r) for u,v,z,r in
                  [(4,210,23,1),(14,208,27,2),(29,204,26,2.4),(39,204,23,2),(45,208,16,.5)]])
        for k in range(3):
            cast([(x+sign*u,v+k*2.45,z,1.2) for u,v,z in
                  [(7,219,32),(14,223,35),(26,225,34),(35,223,30),(42,219,25)]])
    cast([(x,209,1,30),(x,183,0,24),(x,157,0,28),(x,148,0,20),
          (x,142,0,11),(x,137,0,9)],sides=40,flatten=.68)
    for sign in (-1,1):
        for k in range(4):
            cast([(x+sign*u,v,z,r) for u,v,z,r in [
                (14+3*k,146+k,8,2.5),(14+3*k,155+k,16-k,2.2),(11+3*k,168+k,18-k,2.3),
                (7+2*k,177+k*2,19,2),(2,180+3*k,20,1.5)]])
        bead((x+sign*27,171,2),(12,24,14),-.22*sign,sides=22)
    # Raised right palm, sleeve and cuff. Opposite hand faces up over the lap.
    cast([(245,186,8,11),(246,181,16,12),(249,167,22,9),(250,161,23,6)],flatten=.75)
    bead((250,154,24),(5,7,3),-.13)
    for j in range(4):
        u = 246+j*2.31
        v = 143-2*sin(j*1.03)
        cast([(u,154,25,1.21),(u-.6,149,26,1.15),(u-.75,v,25,.78),(u-.68,v-.55,25,.22)], sides=9)
    cast([(253,158,26,1.9),(255,154,27,1.5),(258,151,26,1.1),(258,150,26,.5)])
    cast([(307,173,6,11),(304,185,13,12),(297,189,19,11),(289,187,23,6)])
    bead((285,184,25),(9,4.3,5),-.2)
    for j in range(4):
        cast([(287,185+j*.72,27+j,1.28),(281,183+j,29+j,1.22),(277,179+j,27+j,.89)],sides=8)
    for i in range(3):
        cast([(249+i*2,165,30,1),(251+i*2,178,30,1.3),(256+i*2,189,28,1.1),
              (261+i*2,193,26,1),(268+i*2,193,24,.8)])
    # Tapered jaw, ears, downcast lids, bridge of the nose and coiled hair.
    cast([(x,143,5,3),(x,141,5,6),(x,136,4,9),(x,130,3,10.5),
          (x,121,2,10.6),(x,116,2,8),(x,113,2,3)],sides=32)
    bead((x,114,2),(11,6.4,10),sides=24)
    bead((x,108,1),(5.1,4.1,5))
    for j in range(3):
        for i in range(11):
            a = (i-5+.4*(j%2))*.29
            bead((x+(11-j)*sin(a),119-j*3,2+(10.3-j)*cos(a)), (1.75,1.75,1.65),sides=8)
    for sign in [-1,1]:
        bead((x+sign*10.7,132,3),(2.1,6.3,2),.14*sign)
        bead((x+sign*4.4,128,12.65),(3.25,1.32,1.4),-.14*sign)
        for y, color in [(125,bronze),(129,(37,27,13))]:
            cast([(x+sign*u,y+v,z,.64) for u,v,z in
                  [(1,.35,14),(3,-.5,14.4),(5,-.7,13.8),(8,.19,11)]],color,sides=8)
        bead((x+sign*1.6,133,14),(1.1,.78,1))
    cast([(x,125,13,1.1),(x,130,14,1.4),(x,133,15,1.7),(x,134,14,.5)])
    for v in (136,137.5):
        bead((x,v,13),(3,.66,.98))


def flower(x,y,z,size):
    sweep([(x-3,y+size*2,z-4,1),(x,y,z-2,.7)],(44,52,19),'grass',6)
    for j in range(20):
        a = j*tau/20
        r = size*rand(.87,1.06)
        oval((x+r*.57*cos(a), y+r*.57*sin(a), z+rand(-.5,.5)), (r*.49,r*.129,1.1),
             scale((145,60,72),rand(.74,1.14)), 'grass', a, sides=8, rings=4)
    oval((x,y,z+1),(size*.26,size*.26,1.6),(169,108,55),'grass')


def garden():
    layer(1.28)
    # Capped stone lantern, adjacent to the two daisies in V3.
    sweep([(218,283,0,6),(218,278,0,4),(218,269,0,4),(218,266,0,7)],
          (49,44,39), sides=8)
    sweep([(218,266,0,5),(218,256,0,5)],(96,84,79),sides=4)
    for x in (214,222):
        sweep([(x,266,4,.7),(x,256,4,.7)],(34,29,24),sides=6)
    sweep([(218,257,0,9),(218,255,0,8),(218,249,0,2),(218,246,0,.6)],
          (72,65,61), sides=8)
    for x,y,z,r in [(200,259,4,13),(224,275,9,9),(346,268,2,9)]:
        flower(x,y,z,r)
    layer(-.25)
    flower(93,281,62,10)
    flower(122,292,64,6)
    flower(586,278,39,14)


def grove():
    layer(5)
    # Tall, rounded formations framing the clearing.
    for x,y,w,h in [(22,156,44,54),(51,215,62,75),(542,173,49,75),(557,70,45,54),
                    (601,202,62,91),(659,174,38,71),(-23,94,35,61)]:
        oval((x,y,0),(w,h,24),(30,29,24),'stone',rand(-.26,.26),.082,18,12)
    for x,y,w,h in [(470,190,8,24),(485,218,15,21),(459,238,17,13),(489,244,28,18),
                    (429,260,20,13),(103,192,22,23),(122,215,28,18),(150,234,21,15),
                    (173,246,13,17),(641,218,40,52)]:
        oval((x,y,14),(w,h,13),(39,38,31),rough=.12)
    for j in range(65):
        x = rand(88,550)
        y = 241+rand(-13,15)-.00064*(x-310)**2
        oval((x,y,rand(-11,4)), (rand(7,24),rand(6,15),7),
             scale((37,40,20),rand(.55,1.32)), 'grass',rough=.17,sides=9,rings=5)
    # Trunks at staggered depths and irregular buttress roots.
    for x, d, s, y, w in [(122,6,1,210,15),(686,5,-1,231,24),
                          (87,3.3,1,233,24),(600,2.3,-1,255,34),(-25,1,1,238,36)]:
        layer(d)
        def bark(p, n):
            band = .45+.42*max(0,n.x*s)+.13*n.z+.12*sin(p.y*.06)
            return scale((56,48,33),band)
        sweep([(x+dx*s,py,0,w*r) for dx,py,r in [
              (0,y+22,1.68),(0,y-9,1.21),(1,y-45,.91),(4,130,.81),
              (0,69,.88),(-3,3,.95),(-10,-44,1.2),(0,-150,.53)]],
              bark,'bark',20,.064)
        for sign in [-1,1]:
            sweep([(x,y-55,6,w*.51),(x+sign*w*.73,y-6,10,w*.58),
                   (x+sign*w*1.56,y+16,21,w*.35),(x+sign*w*2.6,y+26,30,1)],
                  bark,'bark',11,.091)
            sweep([(x,19,0,w*.46),(x+sign*34,-25,1,w*.47),(x+sign*79,-55,0,9),
                   (x+sign*118,-70,0,1)],bark,'bark',11,.063)
        for j in range(23):
            px = x+rand(-115,116)
            py = rand(-105,-37)+.14*(90-abs(px-x))
            oval((px,py,rand(-20,21)),(rand(21,41),rand(17,37),22),
                 (32,38,18),'grass',rough=.18,sides=9,rings=5)
        for j in range(240):
            a = rand(-1,1)
            px,py = x+a*133, -11-48*a*a+rand(-28,17)
            oval((px,py,rand(5,33)),(rand(2,6),rand(1,3),1.7),
                 scale((42,49,21),rand(.51,1.42)), 'grass',rand(-1,1),sides=6,rings=3)
        for j in range(60):
            a = rand(-1.35,1.48)
            px = x+s*w*sin(a)
            py = 97+rand(-16,16)+a*17
            oval((px,py,w*cos(a)+3),(rand(2,6),rand(2,4),2),
                 scale((60,63,24),rand(.46,1.54)), 'grass',rand(-1,1),sides=6,rings=3)
    layer(2.0)
    for x,y,w,h in [(42,189,31,71),(74,211,23,35),(108,238,36,17),
                    (528,166,32,48),(544,78,29,39),(505,222,15,27),(478,246,18,18),
                    (203,253,16,20),(339,261,18,16),(226,230,17,23)]:
        oval((x,y,0),(w,h,14),(32,31,27),rough=.12,sides=14)
    for x,y,w,h in [(130,261,61,22),(184,271,32,14),(365,270,33,9),
                    (430,264,41,18),(545,250,52,21),(564,231,17,16)]:
        oval((x,y,0),(w,h,13),(35,38,15),'grass',rough=.11)


# V1 standing contour. Distances in metres from the centre of the active image.
TRACK = [(32,252),(49,255),(92,267),(127,283),(154,292),(358,288),(538,281),(608,270)]


def floor_y(x):
    for (a,b),(c,d) in zip(TRACK,TRACK[1:]):
        if a <= x <= c:
            return b+(x-a)*(d-b)/(c-a)
    return 252 if x < 32 else 270


def ground():
    layer(0)
    rows = []
    for j in range(57):
        row = []
        z = (j-24)*6
        for i in range(171):
            x = i*5-100
            waves = sin(x*.064+z*.072)+.49*cos(x*.123-z*.09)+.2*sin(x*.32-z*.31)
            back, front = max(0,-z-12), max(0,z-12)
            hollow = exp(-((x-272)/102)**4)
            y = floor_y(x)+back*(.344*hollow-.09-.064*waves)+front*(.21+.024*waves)
            sun = .96+.071*waves+.16*exp(-((z-9)/31)**2)
            sun += .41*exp(-((x-505)/46)**2-((z-15)/24)**2)
            sun += .3*exp(-((x-76)/66)**2-((z-10)/18)**2)
            sun *= .65+.35*exp(-((x-311)/255)**4)
            sun *= 1-.46*min(1,back/52)-.34*min(1,front/62)
            sun *= 1-.48*exp(-((x-274)/73)**2-((z+41)/34)**2)
            row.append(((x,y,z),x/137,z/119,scale((64,67,33),sun)))
        rows.append(row)
    grid('grass', rows[::-1])
    for i in range(1600):
        x, z = rand(23,632), rand(-22,30)
        y = floor_y(x)+max(0,z-12)*.21
        height, lean = rand(.48,3.2),rand(-2,2)
        col = scale((53,57,26),rand(.46,1.37))
        grid('grass', [[((x+u+lean*v,y-height*v,z),u,v,col)
                        for u in (-.49*(1-v),.49*(1-v))] for v in (0,.99)])


def export():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name, (points, uv, colors, faces) in batches.items():
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(points, [], faces)
        mesh.uv_layers.new().data.foreach_set('uv', np.asarray(uv,'f')[np.ravel(faces)].ravel())
        color = mesh.color_attributes.new(name='Light',type='FLOAT_COLOR',domain='POINT')
        color.data.foreach_set('color', (np.asarray(colors,'f')/255).ravel())
        mesh.color_attributes.active_color = color
        mesh.shade_smooth()
        mesh.update()
        bpy.context.collection.objects.link(bpy.data.objects.new(name, mesh))
    bpy.ops.export_scene.gltf(filepath=str(OUT/'village.glb'),export_format='GLB',
        export_materials='NONE',export_vertex_color='ACTIVE',export_animations=False,
        export_cameras=False,export_lights=False,export_yup=True)


textures()
horizon()
hillside()
grove()
statue()
garden()
ground()
export()
