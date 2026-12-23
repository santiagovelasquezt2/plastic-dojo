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
casting_normals = []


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
    def patina(name, field, tint, amount):
        save(name, field[:, :, None]+amount[:, :, None]*np.array(tint))

    moss = np.clip(.9*noise(6, 11)+.42*noise(26)+.23*noise(73), 0, 1)
    bark = 116+28*noise(13, 4)+9*noise(162, 49)+17*grooves
    bark += -24*np.maximum(0, grooves-.65)+18*np.maximum(0, np.roll(grooves, 5, 1)-.53)
    patina('bark', bark, (12, 22, -6), moss)
    grain = noise(21)+.35*noise(70)
    cracks = np.exp(-abs(grain+.18*noise(143))*5)
    stone = 127+9*noise(5)+5*grain+11*noise(123)+12*noise(370)
    stone += 6*np.roll(cracks, 4, 0)-14*cracks
    patina('stone', stone, (6, 9, -5), moss)
    pits = noise(35)+.65*noise(83)+.6*noise(250)
    metal = 131+15*noise(7)+12*pits-37*np.maximum(0, pits-1.15)
    patina('bronze', metal, (-29, -11, 8), np.clip(noise(13)-.48, 0, 1))
    fields = 125+13*noise(5)+6*noise(27)+3*noise(85)+3*noise(320, 163)
    patina('grass', fields, (4, 2, -2), noise(8))
    # V1 sky field covers (-300,-300) to (940,380).
    u, v = 1240*x-300, 680*y-300
    cloud = 3*noise(23, 12)+1.6*noise(65)
    v += cloud*.65
    stops = [-300, -80, 18, 70, 101, 123, 145, 162, 220, 380]
    rgb = [(55,128,203),(143,194,248),(204,246,255),(139,206,252),(134,202,250),
           (182,233,255),(234,255,252),(255,255,209),(231,206,126),(150,162,92)]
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
        for i, ((x, y, z), u, v, c, *normal) in enumerate(row):
            k = len(points)
            # Blender Z up. glTF export converts to Godot Y up, camera at +Z.
            points.append(((x-320)*unit, depth-z*unit, 2.7+(184-y)*unit))
            uv.append((u, 1-v))
            # Aerial perspective is baked by depth, strongest over the saddle.
            if depth >= 7 and mat != 'sky':
                glow = exp(-((x-353)/56)**2-((y-155)/30)**2)
                haze = (.019 if depth < 14 else .06) + .32*glow
                air = (175,191,203)
                if depth == 7:
                    # The low sun wraps around the near edge of the gate.
                    haze += .14*exp(-((x-349)/13)**2-((y-160)/12)**2)
                    air = (197,210,220)
                if depth in (10,11) and y > 125:
                    air = (97,97,77)
                    haze += .34*min(1,(y-125)/69)
                if depth in (14,16):
                    haze += .22
                    air = (148,156,110)
                elif depth == 19:
                    haze += .06
                    air = (165,178,202)
                c = tuple(a+(b-a)*haze for a,b in zip(c,air))
            polish = 1
            if mat == 'bronze':
                n = normal[0]
                casting_normals.append((n.x,-n.z,-n.y))
                polish = bronze_polish(x,y,z)
            colors.append((*c, 255*polish))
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
            n = (right*sin(ang)+front*cos(ang)/flatten-axis*slope).normalized()
            row.append((pos, j/sides, length/84, scale(paint(c, pos, n), 1+1.7*ripple), n))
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
            row.append((p, i/sides, j/rings, scale(paint(c, p, n), k), n))
        rows.append(row)
    grid(mat, rows)


def horizon():
    layer(38)
    grid('sky', [[((x,y,0),i,j,(128,128,128)) for i,x in enumerate((-300,940))]
                 for j,y in enumerate((-300,380))])
    # Two distant pagodas and overlapping, hazy slopes.
    layer(19)
    for x, y, w in [(431, 88, 21), (382, 130, 8.6)]:
        s = w/21
        sweep([(x,y-8*s,0,.2*s),(x,y,0,2*s),(x,y+62*s,0,8*sqrt(s)),(x,y+87*s,0,13*s)], (86,61,52))
        for k in range(3 if w > 10 else 2):
            roof(x, y+(10+14*k)*s, (17+4*k)*s, 9*s, 0, True)
    for dist, cx, cy, radius, c in [(16,215,134,135,(102,103,57)),
                                   (14,452,132,135,(90,96,44))]:
        layer(dist)
        rows = []
        for j in range(15):
            row = []
            for i in range(89):
                x = i*10-100
                t = (x-cx)/radius
                y = cy+26*t*t+1.3*sin(x*.061)+j*7
                if dist == 14:
                    y += 21*exp(-((x-356)/41)**2)
                glow = exp(-((x-361)/58)**2-((y-151)/29)**2)
                value = 1.035-.052*min(j,13)+.38*glow+.028*sin(.048*x+j*.4)
                row.append(((x,y,12*sin(t)-j), x/86,y/76,scale(c,value)))
            rows.append(row)
        grid('grass', rows)


def roof(cx, y, w, h, tilt, far=False):
    # Swept eaves, with a second continuous rolled lip and dark soffit.
    wall = (76,46,42) if far else (27,22,19)
    tile = (72,53,51) if far else (58,56,51)
    sweep([(cx,y-h*.59,-7,w*.47),(cx,y+1,-7,w*.66),(cx,y+h*1.6,-7,w*.63)],
          wall, sides=8, flatten=.6)
    for lower in (False, True):
        rows = []
        for j in range(5):
            v = j/4
            row = []
            for i in range(21):
                t = (i-10)/10
                s = .5+.5*v
                x = cx+t*w*s
                up = (.11+(.34 if far else .53)*v)*abs(t)**5*h
                py = y-h*(1-v)**2-up+tilt*t*s
                z = w*(.67*v-.13*abs(t))
                if lower:
                    py += h*.26*v
                    z -= .8
                color = scale(tile, (.59 if lower else .92+.09*cos(i*pi)+.14*(1-v)))
                row.append(((x,py,z), i/20,v,color))
            rows.append(row)
        grid('stone', rows)
        sweep([(*p,h*.061) for p,_,_,_ in rows[-1]], scale(tile,.75), sides=5)
    sweep([(cx+t*w*.55,y-h*(1.02+.14*t**6)+tilt*t*.55,0,h*.069)
           for t in [-1,-.88,-.5,0,.5,.88,1]], tile, sides=6)


def hillside():
    layer(11)
    # Rear walls close the space between the three stepped pavilions.
    grid('stone', [[((x,y,-15),x/87,y/60,(36,30,24))
                    for x,y in zip((87,145,181,218,260),profile)]
                   for profile in [(117,114,108,105,133),(193,193,193,193,193)]])
    for x,y,w,t in [(140,124,43,-7),(193,94,37,0),(248,130,30,6)]:
        roof(x,y,w,25,t)
    for x,y,w,h in [(199,197,28,61),(145,198,36,45),(246,194,39,39)]:
        # Broad stratified rock shelves beneath the roofs.
        for i in range(6):
            t = i/5
            u = x+rand(-5,5)
            v = y-h*(1-t)
            r = w*(.65+.48*t)
            sweep([(u,v-4,0,.72*r),(u,v,0,r),(u-3,v+5,0,.96*r),
                   (u-6,v+h*.27,0,r*.83)],
                  scale((76,72,49),.29+.65*t),'stone',13,.14,.81)
            for j in range(2):
                px = u+rand(-.74,.74)*r
                oval((px,v+rand(-2,2),r*.73),(rand(7,17),rand(3,6),6),
                     scale((92,91,54),.28+.75*t),'grass',rough=.2,sides=7,rings=3)
    # Central incline, widening into the clearing below the high pavilion.
    layer(10)
    for side in (-1,1):
        sweep([(201+side*8,127,21,2),(199+side*12,166,26,3),
               (198+side*21,217,44,3)],(54,52,34),sides=9,rough=.19)
    rows = []
    for j in range(21):
        t = j/20
        width = 8+14*t**1.6+1.25*sin(j*1.9)
        row = []
        for i in range(9):
            u = i/4-1
            c = scale((109,111,60),(.24+.74*t+.07*(j%2))*(1-.38*u**4))
            row.append(((200+u*width+1.7*sin(t*5),124+94*t+2*u*u*sin(j),26+24*t),u*.32,t*1.1,c))
        rows.append(row)
    grid('stone',rows)
    layer(9)
    # Continuous earth beyond the grassy lip, visible from the higher V2 lens.
    grid('stone', [[((u,v,0), u/110,v/94,(22,23,11)) for u in (-160,800)]
                   for v in (219,520)])
    for x,y,w,h in [(126,212,95,22),(251,236,111,29),(404,231,114,37),(499,209,77,28)]:
        oval((x,y,0),(w,h,18),(66,69,37),'grass',rough=.08,sides=32)
    # A continuous, uneven moss bank masks the gate footings. Darker
    # horizontal shelves tie the foot of the colossus to the pedestal.
    layer(5.8)
    rows = []
    for j in range(10):
        row = []
        for i in range(44):
            x = 285 + 6*i
            y = 212-.11*(x-353)+2*sin(x*.092)+1.3*cos(x*.21)+j*10
            z = 5*sin(x*.032)+j*2
            light = 1-.085*j+.21*sin(x*.051+.56*j)+.11*cos(x*.18-j)
            light += .84*exp(-((x-402)/32)**2-((j-3.4)/.81)**2)
            row.append(((x,y,z),x/123,y/74,scale((40,41,23),light)))
        rows.append(row)
    grid('grass',rows)
    # Red gate behind the right shoulder.
    layer(7)
    for x in (354,390):
        sweep([(x,161,0,2.7),(x,173,0,2.55),(x,219,0,3.3)], (67,44,29),'bark')
        sweep([(x,196,0,3.5),(x,219,0,4.1)], (41,36,22))
    sweep([(341,159,1,1),(349,161,1,3.2),(365,163,1,3.8),(378,163,1,3.8),
           (397,161,1,3.2),(406,159,1,1)], (82,46,30),'bark')
    sweep([(346,172,1,1.45),(398,172,1,1.45)], (81,47,32),'bark')
    sweep([(372,163,1,2),(372,172,1,2)], (85,57,34))


def bronze_polish(x,y,z):
    """Mask for the view-dependent reflections, stored in vertex alpha."""
    if y < 142:
        return .23 if y < 120 or z < 9 else .77
    if y < 181:
        return .29 if z < 22 or x > 274 else .96
    if y < 224:
        return .45 if y > 197 else .21
    if y < 253:
        return .28
    if y > 267:
        return exp(-((x-290)/29)**4)
    return .81 if z > 22 else .24


def bronze(p, n):
    # The oxidised alloy and the broad reflections are baked. The scene adds
    # the small, moving reflections over this using the smooth casting normals.
    key = max(0, n.dot(V((.40,-.48,.78))))
    spec = max(0, n.dot(V((.38,-.46,.803))))**23
    rim = max(0, n.dot(V((-.84,-.4,.36))))**16
    warm = exp(-((p.x-279)/17)**2-((p.y-162)/25)**2)
    palm = exp(-((p.x-250)/8)**4-((p.y-152)/10)**4)
    shade = (.11+.48*warm+.22*palm)*key**2+.075*warm
    shine = spec*.41+rim*.24+.19*max(0,-n.y)**10
    if p.y < 142:
        face = min(1, max(0, (p.y-117)/6))
        shade += (.143+.089*face)*key+(.133+.057*face)*max(0,n.z)
        # A small worn patch extends from the forehead to the bridge.
        shade += .48*exp(-((p.x-280)/2.73)**2-((p.y-123)/6.3)**2)*max(0,n.z)
        shine *= .67+.33*face
        shine += .25*face*max(0, n.dot(V((.38,-.25,.89))))**22
    elif p.y < 181:
        chin = exp(-((p.x-279)/14)**2-((p.y-143)/10)**2)
        shade = shade*(1-.61*chin)+.26*warm*max(0,n.z)*(1-.37*chin)
        shade += .09*palm*max(0,n.z)
        if p.z > 24:
            shine += .81*exp(-((p.x-253)/2.3)**2-((p.y-156)/2.6)**2)*max(0,n.z)
            shine += .53*exp(-((p.x-247)/2.2)**2-((p.y-149)/5)**2)*max(0,n.z)
        shade += .42*exp(-((p.y-170)/3.6)**2-((p.x-279)/10)**2)
        shine *= (.56+.43*palm)*(1-.77*chin)
    if p.y > 174:
        shade *= .77
        shine *= .57
        if p.z > 29:
            shine += .61*exp(-((p.y-194)/1.6)**2-((p.x-267)/7)**2)*max(0,n.z)
    if 195 < p.y < 227:
        shade += .28*key*exp(-((p.y-202)/6)**2)
        shade *= 1-.59*exp(-((p.x-278)/19)**2)
        shine += .32*max(0, n.dot(V((.12,-.86,.49))))**27
    if 257 < p.y < 267:
        shine += .125*exp(-((p.y-262)/3.4)**2)*max(0,n.z)**7
    if p.y > 265:
        # Worn gilding on the chamfers, rubbed away on the shaded left.
        foot = exp(-((p.x-291)/29)**4-((p.y-278)/6)**2)
        shade += foot*(.21+.51*key**2)
        shine += foot*(.28*spec+.22*max(0, n.z)**4)
    alloy = (150,143,101) if p.y < 142 else (166,141,72)
    fill = (14,12,6) if p.y < 225 else (7,6,2)
    return tuple(min(250, f+a*shade+h*shine)
                 for f,a,h in zip(fill,alloy,(197,180,114)))


def lotus(x):
    # Shallow overlapping leaves wrap around the seat. The recurved lip
    # turns skyward along its centre, then rolls into the shaded corners.
    for j in range(3):
        radius = (49,53,51)[j]
        for i in range(-4,5):
            a = (i-.5*(j%2))*.434+.032*sin(5*i+3*j)
            py = 229+j*7.8+.84*sin(2.4*i+j)
            rows = []
            for v, width, rise, ny in [(-4, .66, -2, -.4), (-2.8, .91, 2, -.91),
                                       (-2, 1, 3.4, -.81), (-1.2, 1, 4, -.36),
                                       (1, .86, 3.8, .24), (3, .63, 2, .77),
                                       (5, .06, .2, .96)]:
                row = []
                for k in range(13):
                    u = k/6-1
                    angle = a+u*width*.266
                    r = radius+rise-3*u*u+.4*u
                    y = py+v+1.14*u*u-.13*cos(5*u)
                    p = V((x+r*sin(angle), y, .7*r*cos(angle)))
                    lateral = angle+.61*u
                    nz = sqrt(1-ny*ny)
                    n = V((sin(lateral)*nz,ny,cos(lateral)*nz))
                    c = scale(bronze(p,n),.68)
                    if v < -1:
                        polish = exp(-((v+2)/.71)**2-(u/.46)**4)*(1+.14*cos(i*4+j))
                        c = tuple(b+l*polish for b,l in zip(c,(110,102,69)))
                    row.append((p,(u+1)*.28,v*.06,c,n))
                rows.append(row)
            grid('bronze',rows)


def cast(path, color=bronze, sides=16, flatten=1):
    sweep(path,color,'bronze',sides,flatten=flatten)


def bead(p, size, tilt=0, color=bronze, sides=14):
    oval(p,size,color,'bronze',tilt,sides=sides,rings=max(6,sides//2))


def statue():
    layer(2.55)
    x = 279
    # From the floor up, flared foot, engraved band, turned neck, lotus seat.
    profile = [(297,47),(279,48),(278,49),(277,49),(275,45),(274,43),(271,43),
               (270,46),(268,45),(266,38),(263,35),(259,31),(254,31),
               (252,46),(250,50),(243,51),(235,50),(228,48)]
    cast([(x,y,0,w) for y,w in profile], sides=64, flatten=.68)
    for y,r,w in [(278.4,48,.86),(275,45,.64),(268,45,.74)]:
        cast([(x+r*sin(a*.05),y-1.84*sin(a*.05),r*.68*cos(a*.05),w)
              for a in range(-32,33)],sides=10)
    # Sparse chased leaves on the concave neck of the casting.
    for i in range(-3,4):
        a = i*.67
        bead((x+37*sin(a),262.6,24*cos(a)),(5.8,5.7,3.8),.26*sin(a),sides=16)
    foot_end = len(batches['bronze'][0])
    lotus(x)
    lotus_end = len(batches['bronze'][0])
    # Seated robe, outward knees and folded hems.
    bead((x,211,0),(41,18,22),sides=26)
    for sign in [-1,1]:
        bead((x+sign*25,212,9),(23,14.5,19),-sign*.26,sides=24)
        for j in range(2):
            cast([(x+sign*u, v+5*j+sign, z-j, r) for u,v,z,r in
                  [(1,214,21,.3),(14,210,26,2.3),(29,205+j,26,3.8),
                   (39,205,22,2.1),(45,208,16,.4)]],flatten=.48)
        for k in range(3):
            cast([(x+sign*u,v+k*2.32+sin(k+u*.2),z,1.55) for u,v,z in
                  [(7,219,32),(14,223,35),(26,225,34),(35,223,30),(42,219,25)]])
    knees_end = len(batches['bronze'][0])
    cast([(x,209,1,30),(x,183,0,24),(x,157,0,28),(x,148,0,20),
          (x,142,0,11),(x,137,0,9)],sides=40,flatten=.68)
    # Cast shadow from the collar and overlapping hems.
    def fold(p,n):
        return scale(bronze(p,n),.68+.14*max(0,-n.y))

    for sign in (-1,1):
        # Wide shallow creases follow the V of the robe into the lap.
        for k in range(2):
            cast([(x+sign*u,v+sign*2*sin(k+v*.08),z,r) for u,v,z,r in [
                (14+5*k,145+2*k,6,.4),(15+5*k,150+2*k,11-k,3),
                (14+5*k,157+3*k,16-k,3.8),(11+4*k,168+5*k,17-k,3.1),
                (7+2*k,177+4*k,18,2.3),(-4,182+2*k,19,.4)]],color=fold,flatten=.49)
        bead((x+sign*27,171,2),(12,24,14),-.22*sign,sides=22)
    # The inner robe crosses the lower chest above the upturned hand.
    for j in range(2):
        cast([(x+u,v+3*j,z,r) for u,v,z,r in [
            (-13,164,16,.3),(-8,169,19,2.1),(1,171,19,2.1),
            (9,169,18,1.7),(15,165,15,.25)]],color=fold,flatten=.52)
    # Raised right palm, sleeve and cuff. Opposite hand faces up over the lap.
    cast([(245,186,8,11),(246,181,16,12),(249,167,22,9),(250,161,23,6)],flatten=.75)
    bead((250,154,24),(5,7,3),-.13)
    for j in range(4):
        u = 246+j*2.31
        v = 146-2.7*sin(j*1.03)
        cast([(u,154,25,1.21),(u-.6,149,26,1.15),(u-.9,v,27,.94),(u-.38,v+.32,28,.54)], sides=9)
    cast([(253,158,26,1.9),(255,154,27,1.5),(258,151,26,1.1),(258,150,26,.5)])
    cast([(307,173,6,11),(304,186,13,11),(297,190,19,10),(289,189,23,6)])
    bead((285,187,25),(9,4.3,5),-.2)
    for j in range(4):
        cast([(287,188+j*.72,27+j,1.28),(281,186+j,29+j,1.22),(277,182+j,27+j,.89)],sides=8)
    cast([(257,184,27,.33),(260,191,30,1.1),(265,194,31,1.22),
          (272,195,31,1.1),(278,193,29,.5)])
    # The fabric pools around the waist and bridges the knees and elbows.
    bead((x,193,3),(34,12,18),sides=26)
    for j in range(3):
        cast([(x+u,v+j*2.5,z,r) for u,v,z,r in [
            (-30,183,20,1),(-17,188,25,2),(-8,190,24,1.7),
            (3,190,23,1.2),(18,187,23,1.5),(29,182,17,.7)]])
    for i in range(3):
        cast([(249+i*2,165,30,1),(251+i*2,178,30,1.3),(256+i*2,189,28,1.1),
              (261+i*2,193,26,1),(268+i*2,193,24,.8)])
    head_start = len(batches['bronze'][0])
    # Model the forehead, sockets, cheeks and jaw as one curved surface.
    def cheek(u,v):
        relief = 1.35*exp(-((v-132)/2.6)**2)-.58*exp(-((v-128)/1.8)**2)
        return exp(-((abs(u)-4.6)/3.3)**2)*relief

    profile = [(143,5,3),(141,5,5.3),(138,4.4,7.2),(135,4,8.7),
               (132,3.4,9.65),(129,3,10),(126,2.8,10.3),(123,2.6,10.5),
               (120,2,10.5),(116,2,8),(113,2,3)]
    rows = []
    for j,(y,z,r) in enumerate(profile):
        row = []
        for k in range(41):
            a = k*tau/40
            dx = r*sin(a)
            p = V((x+dx,y,z+r*cos(a)+cheek(dx,y)*max(0,cos(a))))
            slope = (.72 if y >= 141 else .21 if y >= 135 else -.08)
            n = V((sin(a), slope, cos(a)))
            if cos(a) > 0:
                n.x -= cheek(dx+.5,y)-cheek(dx-.5,y)
                n.y -= .76*(cheek(dx,y+.5)-cheek(dx,y-.5))
            n.normalize()
            row.append((p,k/40,j/26,bronze(p,n),n))
        rows.append(row)
    grid('bronze',rows)
    # Ears, downcast lids, bridge of the nose and coiled hair.
    bead((x,114,2),(11,6.4,10),sides=24)
    bead((x,108,1),(5.1,4.1,5))
    for j in range(3):
        for i in range(11):
            a = (i-5+.4*(j%2))*.29
            bead((x+(11-j)*sin(a),119-j*3,2+(10.3-j)*cos(a)), (1.65,1.5,1.4),sides=8)
    for sign in [-1,1]:
        bead((x+sign*10.1,131,3),(1.56,5.25,1.7),.14*sign)
        bead((x+sign*4.3,128,12.55),(3.05,1.19,1.45),-.14*sign)
        for y, color in [(125,bronze),(129,(19,15,7))]:
            cast([(x+sign*u,y+v,z,.71) for u,v,z in
                  [(1,.35,14),(3,-.5,14.4),(5,-.7,13.8),(8,.19,11)]],color,sides=8)
        bead((x+sign*1.6,133,14),(1.1,.78,1))
    cast([(x,125,13,.87),(x,130,14.8,1.15),(x,133,15.8,1.55),(x,134,14,.5)])
    for v in (136,137.5):
        bead((x,v,13.25),(2.72,.68,1.06))

    bead((x,140,11),(3.4,1.72,1.9))
    bead((x,122.5,13),(1.13,1.13,.87))
    # Register the casting to the V1 centreline and foreshorten the base.
    points = batches['bronze'][0]
    for i,(px,py,pz) in enumerate(points):
        if i < foot_end:
            width = .78
        elif i < lotus_end:
            width = .914
        elif i < knees_end:
            width = 1.04
        elif i < head_start:
            width = .95
        else:
            width = .93
        u = px/unit-(x-320)
        points[i] = ((x-323+u*width)*unit,py,pz-(2.4 if i>=head_start else 0)*unit)


def flower(x,y,z,size):
    sweep([(x-3,y+size*2,z-4,1),(x,y,z-2,.7)],(44,52,19),'grass',6)
    # Three overlapping whorls with a cupped, uneven rim and pale inner petals.
    for ring, count in enumerate((12,9,6)):
        for j in range(count):
            a = (j+rand(-.13,.13))*tau/count+ring*.66
            r = size*rand(.86,1.08)*(1-.24*ring)
            p = (x+r*.56*cos(a),y+r*.51*sin(a),z+ring*1.45+rand(-.51,.51))
            color = scale((127,74,80),(rand(.68,1.15)+.085*ring)*(.74 if x>320 else 1))
            color = scale(color,.83-.21*sin(a)+.11*ring)
            oval(p,(r*.51,r*.35,1.7),color,'grass',a+rand(-.45,.11),sides=8,rings=4)
    oval((x,y,z+4),(size*.24,size*.22,1.4),(133,76,51),'grass')


def garden():
    layer(1.25)
    # Capped stone lantern, adjacent to the two daisies in V3.
    sweep([(218,283,0,6),(218,278,0,4),(218,269,0,4),(218,266,0,7)],
          (49,44,39), sides=8)
    sweep([(218,266,0,5),(218,256,0,5)],(96,84,79),sides=4)
    for x in (214,222):
        sweep([(x,266,4,.7),(x,256,4,.7)],(34,29,24),sides=6)
    sweep([(218,257,0,9),(218,255,0,8),(218,249,0,2),(218,246,0,.6)],
          (72,65,61), sides=8)
    for x,y,z,r in [(199,260,4,15),(224,276,9,10),(347,271,10,11)]:
        flower(x,y,z,r)
    # Small mossy stones nestle into the bases of the flower stalks.
    for x,y,z,w in [(192,272,11,9),(235,283,12,13),(351,279,7,14)]:
        oval((x,y,z),(w,4,3),(40,41,24),'stone',rough=.16,sides=9,rings=4)
    layer(-.25)
    flower(120,286,114,8)



def crag(x,y,w,h,z,light=1,head=False):
    # Fractured contours and bands of lichen. On the right the front surface
    # rolls inward into a shadowed hollow, with a lit lower lip.
    rows = []
    phase = rand(0,tau)
    sides,rings = (32,21) if head else (11,8)
    for j in range(rings+1):
        b = pi*(j/rings-.5)
        row = []
        for i in range(sides+1):
            a = tau*i/sides
            u,v = sin(a)*cos(b), sin(b)
            k = .065*sin(a*4+b*3+phase)+.055*cos(a*7-b*6)+.046*sin(9*a+phase)
            px = x+w*(u*(1+k)+.14*v)
            py = y+h*(v+.4*k)
            pz = z+min(w,h)*.69*(cos(a)*cos(b)+k)
            moss = max(0,-v+.31*sin(a*6+phase)+k*2)
            value = .68-.28*u-.24*v+k*1.34+.082*sin(phase+j*2+i*.5)
            if not head and x>490 and h>45:
                value = .08+.33*value
                value += .27*max(0,-u)**4
            if head:
                value = .61*value+.42*exp(-((px-516)/18)**2-((py-70)/34)**2)
                value *= 1-.46*exp(-((py-103)/13)**2)
            if head and cos(a)>0:
                r = sqrt(((px-533)/26)**2+((py-73+.33*(px-533))/21)**2)
                pz -= 22*exp(-r**4)
                value += .62*exp(-(r*1.28)**4)
                value += 1.28*exp(-((r-.91)/.28)**2)*max(0,(py-68)/23)
            c = (33+3*moss,33+4*moss,27-3*moss)
            if 150 <= x < 400:
                c = (39+6*moss,37+7*moss,25-4*moss)
            if x < 150:
                # Warm reflected light from the clearing lifts the lower planes.
                c = (47+6*moss,46+8*moss,41-6*moss)
                value = .14+.55*value+.56*exp(-((py-209)/24)**2)
            row.append(((px,py,pz), (px+.43*pz)/114,py/100,scale(c,light*value)))
        rows.append(row)
    grid('stone',rows)


def grove():
    layer(5)
    for x,y,w,h in [(22,156,44,54),(51,215,62,75),(552,174,60,81),
                    (601,202,62,91),(659,174,38,71),(-23,94,35,61)]:
        crag(x,y,w,h,0)
    crag(550,76,46,47,13,1.13,True)
    for x,y,w,h in [(471,187,8,17),(485,218,15,21),(459,238,17,13),(489,244,28,18),
                    (429,260,20,13),(103,192,22,23),(122,215,28,18),(150,234,21,15),
                    (173,246,13,17),(641,218,40,52)]:
        crag(x,y,w,h,14,1.17)
    for j in range(65):
        x = rand(88,550)
        y = 241+rand(-13,15)-.00064*(x-310)**2
        # Low, overlapping ledges rather than isolated round clumps.
        y += 12 if 318 < x < 442 else 3
        oval((x,y,rand(-11,4)), (rand(13,32),rand(5,11),7),
             scale((40,41,28),rand(.68,1.26)), 'stone',tilt=-.16*sin(x*.042),
             rough=.16,sides=9,rings=5)
    # Trunks at staggered depths and irregular buttress roots.
    for x, d, s, y, w in [(91,6,1,210,15),(686,5,-1,231,24),
                          (86,3.3,1,233,22),(609,2.3,-1,255,21),(-25,1,1,238,36)]:
        layer(d)
        def bark(p, n):
            band = .49+.84*max(0,n.x*s)+.19*n.z+.16*sin(p.y*.06)
            band += .37*exp(-((p.y-146)/21)**2)
            band += .12*sin(p.x*.49+.74*sin(p.y*.12))
            return scale((62,55,37),band*(.94 if s>0 else .41))
        bends = [(0,y+22,1.68),(-4,y-9,1.31),(2,y-45,.94),(8,147,.69),
                 (3,113,.87),(-4,79,.92),(-2,45,1.03),(2,3,.89),
                 (4,-44,1.2),(0,-150,.53)]
        sweep([(x+dx*s,py,0,w*r) for dx,py,r in bends],bark,'bark',27,.089)
        for k in (-.65,-.16,.51):
            sweep([(x+s*(dx+k*w*r+3*sin(py*.1)),py,.76*w*r,w*.14*r)
                   for dx,py,r in bends],bark,'bark',7,.17)
        for sign in [-1,1]:
            sweep([(x,y-55,6,w*.51),(x+sign*w*.73,y-6,10,w*.58),
                   (x+sign*w*1.56,y+16,21,w*.35),(x+sign*w*2.6,y+26,30,1)],
                  bark,'bark',11,.091)
            sweep([(x,19,0,w*.46),(x+sign*34,-25,1,w*.47),(x+sign*79,-55,0,9),
                   (x+sign*118,-70,0,1)],bark,'bark',11,.063)
        for j in range(16):
            px = x+rand(-115,116)
            py = rand(-105,-37)+.14*(90-abs(px-x))
            oval((px,py,rand(-20,21)),(rand(21,41),rand(17,37),22),
                 (32,38,18),'grass',rough=.18,sides=9,rings=5)
        for j in range(142):
            a = rand(-1,1)
            px,py = x+a*133, -11-48*a*a+rand(-28,17)
            # Small overlapping leaves only need a diamond at this scale.
            z,rx,ry = rand(5,33),rand(2,6),rand(1,3)
            c = scale((42,49,21),rand(.51,1.42))
            grid('grass', [[((px+u*rx,py+v*ry,z+v),u,v,c) for u,v in pair]
                           for pair in [((-1,0),(0,1)),((0,-1),(1,0))]])
        for j in range(24):
            a = rand(-1.35,1.48)
            px = x+s*w*sin(a)
            py = 99+rand(-21,21)+a*31
            oval((px,py,w*cos(a)+1),(rand(3,8),rand(1.4,3),1.8),
                 scale((54,54,26),rand(.58,1.24)), 'grass',rand(-1,1),sides=6,rings=3)
    layer(2.0)
    for x,y,w,h in [(45,137,35,35),(51,187,37,41),(72,216,40,28),(105,234,41,20),
                    (510,172,20,51),(570,166,32,66),(501,217,16,24),(478,246,18,18),
                    (203,253,16,20),(335,257,15,14),(226,230,17,23)]:
        crag(x,y,w,h,0,1.26)
    crag(56,240,54,20,0,.65)
    # Round left boulder and overlapping stone shelves below the right arm.
    crag(73,212,34,31,15,1.39)
    crag(89,234,41,12,21,.94)
    crag(114,242,33,11,16,.63)
    crag(500,216,21,21,21,1.39)
    crag(481,241,23,13,26,1.11)
    for x,y in [(471,213),(490,239),(450,242),(122,230),(215,226),(339,248)]:
        for j in range(6):
            crag(x+rand(-16,16),y+rand(-12,12),rand(5,14),rand(4,10),17,rand(.75,1.34))
    for x,y,w,h in [(130,261,61,22),(184,271,32,14),(365,270,33,9),
                    (430,264,41,18),(545,250,52,21),(564,231,17,16)]:
        oval((x,y,0),(w,h,13),(35,38,15),'grass',rough=.11)
    crag(145,249,22,12,24,.77)
    crag(452,226,28,16,19,1.16)
    crag(432,247,24,14,23,1.29)
    # Turn the shoulder into the light. Recess the line down the inner arm.
    layer(1.9)
    def arm(p,n):
        falloff = max(0, 1-((p.y-151)/72)**2)
        return scale((43,44,39), .18+falloff*(.32-.36*n.x-.19*n.y))
    sweep([(538,112,3,2),(522,124,13,11),(513,143,14,14),
           (508,173,15,14),(506,194,12,11),(506,209,9,3)],arm,'stone',19,.067)
    oval((554,229,15),(21,13,17),(47,48,25),'grass',-.25,.09)
    crag(466,202,17,11,14,.89)
    crag(602,236,37,31,25,1.9)
    layer(-3.6)
    crag(573,343,52,38,2,.68)
    layer(10)
    # Broken stones along the stair soften the transition into the slope.
    for j in range(15):
        t = j/14
        for side in (-1,1):
            x = 200+side*(11+15*t**1.6+rand(-3,3))
            y = 138+73*t+rand(-3,3)
            oval((x,y,32+24*t),(rand(4,10),rand(2,6),4),
                 scale((86,83,45),.46+.57*t), 'stone',rough=.2,sides=8,rings=4)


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
    for j in range(39):
        row = []
        z = (j-16)*9
        for i in range(108):
            x = i*8-100
            waves = sin(x*.064+z*.072)+.49*cos(x*.123-z*.09)+.2*sin(x*.32-z*.31)
            back, front = max(0,-z-12), max(0,z-12)
            hollow = exp(-((x-272)/102)**4)
            y = floor_y(x)+back*(.344*hollow-.09-.064*waves)+front*(.21+.024*waves)
            # Sunlight breaks through the canopy in irregular patches.
            cloud = sin(.037*x+.068*z+.8*waves)+.59*cos(.077*x-.042*z)
            sun = .99+.063*waves+.12*exp(-((z-9)/31)**2)
            sun += .118*cloud+.061*max(0,cloud)**2
            sun *= 1-.36*exp(-((x-422)/104)**2)
            sun += .55*exp(-((x-502)/43)**2-((z-15)/24)**2)
            sun += .99*exp(-((x-89)/55)**2-((z-17)/23)**2)
            sun += .11*exp(-((x-237)/100)**2-((z-56)/31)**2)
            sun *= .69+.31*exp(-((x-311)/255)**4)
            sun *= 1-.48*min(1,back/52)-.26*min(1,front/62)
            sun *= 1-.64*exp(-((x-274)/73)**2-((z+41)/34)**2)
            sun *= 1-.35*exp(-((x-174)/44)**2-((z+7)/21)**2)
            sun *= 1-.23*exp(-((x-350)/38)**2-((z+8)/19)**2)
            row.append(((x,y,z),(x+7*waves)/178,z/127,scale((60,62,30),sun)))
        rows.append(row)
    grid('grass', rows[::-1])
    for i in range(380):
        x, z = rand(23,632), rand(-22,30)
        y = floor_y(x)+max(0,z-12)*.21
        height, lean = rand(.38,1.42),rand(-2,2)
        col = scale((57,60,29),rand(.81,1.34))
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
        if name == 'bronze':
            mesh.normals_split_custom_set_from_vertices(casting_normals)
        mesh.update()
        bpy.context.collection.objects.link(bpy.data.objects.new(name, mesh))
    bpy.ops.export_scene.gltf(filepath=str(OUT/'village.glb'),export_format='GLB',
        export_materials='NONE',export_normals=True,export_vertex_color='ACTIVE',export_animations=False,
        export_cameras=False,export_lights=False,export_yup=True)


textures()
horizon()
hillside()
grove()
statue()
garden()
ground()
export()
