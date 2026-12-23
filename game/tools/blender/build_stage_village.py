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
    bark = 111+23*noise(11, 7)+21*noise(102, 69)+12*grooves
    bark += -24*np.maximum(0, grooves-.65)+18*np.maximum(0, np.roll(grooves, 5, 1)-.53)
    patina('bark', bark, (13, 24, -9), moss)
    grain = noise(21)+.35*noise(70)
    cracks = np.exp(-abs(grain+.18*noise(143))*5)
    stone = 126+14*noise(6)+11*grain+23*noise(89)+21*noise(370)
    stone += 13*np.roll(cracks, 4, 0)-29*cracks
    patina('stone', stone, (10, 17, -10), moss)
    pits = noise(35)+.65*noise(83)+.6*noise(250)
    metal = 132+16*noise(7)+19*pits-56*np.maximum(0, pits-1.02)
    patina('bronze', metal, (-29, -11, 8), np.clip(noise(13)-.48, 0, 1))
    fields = 125+9*noise(5)+9*noise(27)+13*noise(79)+19*noise(294, 153)
    patina('grass', fields, (5, 6, -6), noise(8))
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
                haze = (.019 if depth < 14 else .06) + (.12 if depth == 7 and x>360 else .32)*glow
                air = (175,191,203)
                if depth == 7:
                    # The low sun wraps around the near edge of the gate.
                    haze += .21*exp(-((x-349)/13)**2-((y-160)/12)**2)
                    air = (197,210,220)
                if depth in (10,11) and y > 125:
                    air = (97,97,77)
                    haze += .34*min(1,(y-125)/69)
                if depth in (14,16):
                    haze += .22
                    air = (148,156,110)
                    if depth == 14 and x < 390:
                        air = (141,144,98)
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
    for x, y, w in [(429, 86, 21), (383, 130, 10)]:
        s = w/21 if w > 10 else .44
        if w > 10:
            sweep([(x,y-8*s,0,.2*s),(x,y,0,2*s),(x,y+53*s,0,10*s),
                   (x,y+75*s,0,15*s)], (86,61,52))
        for k in range(3 if w > 10 else 2):
            width = (15+4.3*k)*w/21
            roof(x, y+(10+15*k)*s, width, 9*s, -1.2, True)
    for dist, cx, cy, radius, c in [(16,215,131,135,(102,103,57)),
                                   (14,451,134,121,(90,96,44))]:
        layer(dist)
        rows = []
        for j in range(15):
            row = []
            for i in range(89):
                x = i*10-100
                t = (x-cx)/radius
                y = cy+26*t*t+1.3*sin(x*.061)+j*7
                if dist == 14:
                    y += 15*exp(-((x-354)/37)**2)
                glow = exp(-((x-361)/58)**2-((y-151)/29)**2)
                value = 1.03-.057*min(j,13)+.11*glow+.028*sin(.048*x+j*.4)
                row.append(((x,y,12*sin(t)-j), x/80,y/62,scale(c,value)))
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
                up = (.13+(.72 if far else .56)*v)*abs(t)**8*h
                py = y-h*(1-v)**2-up+tilt*t*s
                z = w*(.67*v-.13*abs(t))
                if lower:
                    py += h*.21*v*(1-.76*abs(t)**6)
                    z -= .8
                color = scale(tile, (.59 if lower else .92+.09*cos(i*pi)+.14*(1-v)))
                row.append(((x,py,z), i/20,v,color))
            rows.append(row)
        grid('stone', rows)
        sweep([(*p,h*.045) for p,_,_,_ in rows[-1]], scale(tile,.75), sides=5)
    sweep([(cx+t*w*.55,y-h*(1.02+.14*t**6)+tilt*t*.55,0,h*.069)
           for t in [-1,-.88,-.5,0,.5,.88,1]], tile, sides=6)


def hillside():
    layer(11)
    # Rear walls close the space between the three stepped pavilions.
    grid('stone', [[((x,y,-15),x/87,y/60,(36,30,24))
                    for x,y in zip((87,145,181,218,260),profile)]
                   for profile in [(117,96,78,91,133),(193,193,193,193,193)]])
    for x,y,w,t in [(140,121,44,-7),(193,91,37,0),(248,127,30,6)]:
        roof(x,y,w,22,t)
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
        width = 10+15*t**1.6+1.25*sin(j*1.9)
        row = []
        for i in range(9):
            u = i/4-1
            c = scale((113,117,65),(.26+.73*t+.05*cos(j*2.6+u)+.12*sin(j*1.23+u*2))*(1-.42*u**4))
            row.append(((200+u*width+1.7*sin(t*5),124+94*t+2*u*u*sin(j),26+24*t),u*.32,t*1.1,c))
        rows.append(row)
    grid('stone',rows)
    layer(9)
    # Continuous earth beyond the grassy lip, visible from the higher V2 lens.
    grid('stone', [[((u,v,0), u/110,v/94,(22,23,11)) for u in (-160,800)]
                   for v in (219,520)])
    for x,y,w,h in [(126,219,95,22),(251,237,111,29),(404,243,114,37),(499,216,77,28)]:
        oval((x,y,0),(w,h,18),(66,69,37),'grass',rough=.08,sides=32)
    # A continuous, uneven moss bank masks the gate footings. Darker
    # horizontal shelves tie the foot of the colossus to the pedestal.
    layer(5.8)
    rows = []
    for j in range(10):
        row = []
        for i in range(44):
            x = 285 + 6*i
            y = 217-.12*(x-353)+2*sin(x*.092)+1.3*cos(x*.21)+j*10
            z = 5*sin(x*.032)+j*2
            light = .94-.085*j+.21*sin(x*.051+.56*j)+.11*cos(x*.18-j)
            light += .84*exp(-((x-402)/32)**2-((j-3.4)/.81)**2)
            row.append(((x,y,z),x/123,y/74,scale((40,41,23),light)))
        rows.append(row)
    grid('grass',rows)
    # Red gate behind the right shoulder.
    layer(7)
    for x in (354,392):
        sweep([(x,159,0,2.35),(x,170,0,2.1),(x,223,0,2.9)], (58,36,23),'bark')
        sweep([(x,207,0,3.25),(x,223,0,3.8)], (42,36,21))
    sweep([(341,158,1,.6),(349,160,1,2.6),(365,161,1,3.3),(378,160,1,3.4),
           (398,157,1,2.8),(410,154,1,.65)], (77,43,26),'bark')
    sweep([(345,170,1,1.75),(402,169,1,1.75)], (69,41,26),'bark')
    sweep([(374,160,1,2),(374,169,1,2)], (76,50,28))


def bronze_polish(x,y,z):
    """Mask for the view-dependent reflections, stored in vertex alpha."""
    if y < 142:
        return .28 if y < 120 or z < 9 else .93
    if y < 181:
        return .38 if z < 22 or x > 274 else .96
    if y < 224:
        return .48 if y > 197 else .28
    if y < 253:
        return .28
    if y > 267:
        return .56*exp(-((x-289)/30)**4)
    return .46 if z > 22 else .19


def bronze(p, n):
    # The oxidised alloy and the broad reflections are baked. The scene adds
    # the small, moving reflections over this using the smooth casting normals.
    key = max(0, n.dot(V((.40,-.48,.78))))
    spec = max(0, n.dot(V((.38,-.46,.803))))**23
    rim = max(0, n.dot(V((-.84,-.4,.36))))**16
    warm = exp(-((p.x-279)/17)**2-((p.y-162)/25)**2)
    palm = exp(-((p.x-250)/8)**4-((p.y-152)/10)**4)
    shade = (.13+.48*warm+.36*palm)*key**2+.075*warm
    shine = spec*.41+rim*.24+.19*max(0,-n.y)**10
    if p.y < 142:
        face = min(1, max(0, (p.y-117)/6))
        shade += (.151+.112*face)*key+(.146+.073*face)*max(0,n.z)
        # A small worn patch extends from the forehead to the bridge.
        shade += .48*exp(-((p.x-280)/2.73)**2-((p.y-123)/6.3)**2)*max(0,n.z)
        shine *= .67+.33*face
        shine += .25*face*max(0, n.dot(V((.38,-.25,.89))))**22
    elif p.y < 181:
        chin = exp(-((p.x-279)/14)**2-((p.y-143)/10)**2)
        shade = shade*(1-.61*chin)+.26*warm*max(0,n.z)*(1-.37*chin)
        shade += .17*palm*max(0,n.z)
        shade += .115*max(0,-n.y) + .13*max(0,n.x)*max(0,n.z)
        shade += .083*warm*max(0,n.z)
        shine += .21*exp(-((p.y-172)/4)**2-((p.x-279)/14)**2)*max(0,n.z)
        # Bright sky reflected down the turned outer sleeve.
        shine += .54*exp(-((p.x-306)/5)**2-((p.y-170)/13)**2)*max(0,n.z)**2
        if p.z > 24:
            shine += .81*exp(-((p.x-253)/2.3)**2-((p.y-156)/2.6)**2)*max(0,n.z)
            shine += .53*exp(-((p.x-247)/2.2)**2-((p.y-149)/5)**2)*max(0,n.z)
        shade += .42*exp(-((p.y-170)/3.6)**2-((p.x-279)/10)**2)
        shine *= (.67+.53*palm)*(1-.77*chin)
    if p.y > 174:
        shade *= .77
        shine *= .62
        if p.z > 29:
            shine += .61*exp(-((p.y-194)/1.6)**2-((p.x-267)/7)**2)*max(0,n.z)
    if 195 < p.y < 227:
        shade += .27*key*exp(-((p.y-202)/6)**2)
        shade *= 1-.59*exp(-((p.x-278)/19)**2)
        shine += .32*max(0, n.dot(V((.12,-.86,.49))))**27
    if 257 < p.y < 267:
        shine += .125*exp(-((p.y-262)/3.4)**2)*max(0,n.z)**7
    if p.y > 265:
        # Worn gilding on the chamfers, rubbed away on the shaded left.
        foot = exp(-((p.x-290)/30)**4-((p.y-278)/5.9)**2)
        shade += foot*(.31+.36*key**2)
        shine += foot*(.17*spec+.18*max(0, n.z)**4)
    alloy = (150,143,101) if p.y < 142 else (166,141,72)
    if p.y > 265:
        alloy = (158,146,53)
    fill = (17,15,9) if p.y < 194 else (10,9,4)
    return tuple(min(250, f+a*shade+h*shine)
                 for f,a,h in zip(fill,alloy,(197,180,114)))


def lotus(x):
    # Shallow overlapping leaves wrap around the seat. The recurved lip
    # turns skyward along its centre, then rolls into the shaded corners.
    for j in range(3):
        radius = (46,51,53)[j]
        for i in range(-4,5):
            a = (i-.5*(j%2))*.434+.032*sin(5*i+3*j)
            py = 230+j*7.6+1.24*sin(2.4*i+j)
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
                    y = py+v+1.86*u*u-.23*cos(5*u)+.72*u*sin(3*i+j)
                    p = V((x+r*sin(angle), y, .7*r*cos(angle)))
                    lateral = angle+.61*u
                    nz = sqrt(1-ny*ny)
                    n = V((sin(lateral)*nz,ny,cos(lateral)*nz))
                    c = scale(bronze(p,n),.8)
                    if v < -1:
                        polish = exp(-((v+2)/.71)**2-(u/.46)**4)*(1+.35*cos(i*4+j))
                        c = tuple(b+l*polish for b,l in zip(c,(121,107,71)))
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
    profile = [(297,53,0),(281,55,.44),(279,55,.09),(278,54,-.66),(276,51,-.15),
               (274,49,.33),(272,48,.56),(271,50,-.38),(269,48,-.68),
               (266,39,-.47),(263,36,-.22),(258,33,0),(253,41,.38),
               (250,50,.34),(243,51,.13),(235,50,.05),(228,48,0)]
    # Small dents interrupt the rolled edge and break up the reflection.
    rows = []
    for j,(y,r,slope) in enumerate(profile):
        row = []
        for i in range(129):
            a = tau*i/128
            dent = .26*sin(33*a+.7*j)+.18*sin(49*a-1.3*j)
            p = V((x+(r+dent)*sin(a), y-2.6*sin(a)+dent, r*.66*cos(a)))
            n = V((.76*sin(a)+.22*dent,slope+.26*dent,cos(a))).normalized()
            row.append((p,3*i/128,y/48,bronze(p,n),n))
        rows.append(row)
    grid('bronze',rows)
    for y,r,w in [(279.4,55,.74),(275,50,.68),(270,49,.78)]:
        cast([(x+r*sin(a*.05),y-2.6*sin(a*.05),r*.66*cos(a*.05),w)
              for a in range(-32,33)],sides=10)
    # Fan-shaped low relief along the neck, chased into the concave wall.
    for i in range(-2,3):
        a = i*.69+.037*sin(4*i)
        for k in (-1,0,1):
            cast([(x+r*sin(a+u*k),y,r*.67*cos(a+u*k),w)
                  for r,u,y,w in [(33,0,256,.1),(35,.06,260,2.1),
                                   (37,.14,263,2.7),(39,.23,265,.23)]],flatten=.6)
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

    def sleeve(path,phase):
        # Flute the cloth across the arm and let the ridges spiral into the cuff.
        rows = []
        for j,(cx,cy,z,w,d) in enumerate(path):
            row = []
            for i in range(41):
                a = tau*i/40
                angle = 6*a+.43*j+phase+.4*sin(j*.61)
                crease = .65*sin(angle)+.28*sin(10*a-.38*j)
                r = 1+.17*crease
                p = V((cx+w*sin(a)*r,cy+.61*crease,z+d*cos(a)*r))
                na = a-.41*cos(angle)
                n = V((sin(na),-.25*cos(phase+.66*j)+.18*crease,cos(na))).normalized()
                row.append((p,i/40,j/15,scale(bronze(p,n),.89+.24*crease),n))
            rows.append(row)
        grid('bronze',rows)

    for sign in (-1,1):
        # Wide shallow creases follow the V of the robe into the lap.
        for k in range(2):
            cast([(x+sign*u,v+sign*2*sin(k+v*.08),z,r) for u,v,z,r in [
                (14+5*k,145+2*k,6,.4),(15+5*k,150+2*k,11-k,3),
                (14+5*k,157+3*k,16-k,3.8),(11+4*k,168+5*k,17-k,3.1),
                (7+2*k,177+4*k,18,2.3),(-4,182+2*k,19,.4)]],color=fold,flatten=.49)
        sleeve([(x+sign*u,y,z,w,d) for u,y,z,w,d in [
            (18,146,1,3,3),(21,149,1,9,9),(25,156,1,11,12),
            (27,165,1,11,14),(29,174,3,12,15),(29,183,6,12,16),
            (28,188,8,11,14),(25,193,9,8,10),(23,195,8,2,4)]],sign*.55)
    # The inner robe crosses the lower chest above the upturned hand.
    for j in range(2):
        cast([(x+u,v+3*j,z,r) for u,v,z,r in [
            (-13,164,16,.3),(-8,169,19,2.1),(1,171,19,2.1),
            (9,169,18,1.7),(15,165,15,.25)]],color=fold,flatten=.52)
    # Raised right palm, sleeve and cuff. Opposite hand faces up over the lap.
    sleeve([(250,160,22,5,4),(249,164,22,7,6),(247,169,21,7.8,8),
            (246,175,20,9,10),(245,183,17,11,12),(246,188,14,11,12),
            (249,193,12,8,10),(251,195,10,3,5)],.9)
    cast([(249,165,23,3.9),(250,159,24,3.1),(250,155,25,4)],flatten=.66)
    bead((250,154,25),(4.4,6.4,3.05),-.19)
    for j in range(4):
        u = 246.5+j*2.04
        v = (146,143,142,144.5)[j]
        lean = .44*(j-1.7)
        cast([(u,153,26,1.15),(u+lean,149,27,1.03),(u+lean-.4,v+1,27,.91),
              (u+lean+.15,v,28,.8),(u+lean+.77,v+.63,28.6,.23)], sides=10)
    cast([(252,158,26,2),(254,154,28,1.59),(256,151,28,1.18),
          (255,149,29,.81),(254,148,29,.3)])
    sleeve([(304,171,10,9,8),(305,177,12,10,10),(302,182,16,12,11),
            (300,188,17,12,11),(297,192,17,10,10),(295,196,14,5,6)],2.1)
    for k in range(3):
        cast([(310-k*3,173-k*2,21,.4),(307-k*3,182,25,1.7),
              (301-k*2,188-k,28,2.6),(293,191-k*2,29,1.65),
              (289,190-k*2,26,.35)],color=fold,flatten=.68)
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
        relief = 1.69*exp(-((v-132)/3.2)**2)-.86*exp(-((v-128)/1.8)**2)
        return exp(-((abs(u)-4.6)/3.3)**2)*relief

    profile = [(143,5,3),(141,5,5.6),(138,4.4,8.25),(135,4,9.87),
               (132,3.4,10.72),(129,3,10.93),(126,2.8,10.83),(123,2.6,10.5),
               (120,2,10.5),(116,2,8),(113,2,3)]
    rows = []
    for j,(y,z,r) in enumerate(profile):
        row = []
        for k in range(41):
            a = k*tau/40
            dx = r*sin(a)
            p = V((x+dx,y,z+r*cos(a)+cheek(dx,y)*max(0,cos(a))))
            slope = (1.12 if y >= 141 else .48 if y >= 135 else .12 if y >= 129 else -.14)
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
    bead((x,108,1),(4.7,3.4,5))
    for j in range(3):
        for i in range(11):
            a = (i-5+.4*(j%2))*.29
            bead((x+(11-j)*sin(a),119-j*3,2+(10.3-j)*cos(a)), (1.65,1.5,1.4),sides=8)
    for sign in [-1,1]:
        bead((x+sign*11.1,131,3),(1.56,5.25,1.7),.14*sign)
        bead((x+sign*4.5,128,13.35),(3.05,1.19,1.45),-.14*sign)
        for y, color in [(125,bronze),(129,(19,15,7))]:
            cast([(x+sign*u,y+v,z,.71) for u,v,z in
                  [(1,.35,14.3),(3,-.27,14.85),(5,-.42,14.25),(8,.45,11.6)]],color,sides=8)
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
            width = .842
        elif i < lotus_end:
            width = .902
        elif i < knees_end:
            width = 1.04
        elif i < head_start:
            width = .95
        else:
            width = 1.0
        u = px/unit-(x-320)
        # Shorten the crown above a rounder jaw. Raise the shoulders and
        # palm with it, easing back to the seated knees at the plinth.
        v = 184-(pz-2.7)/unit
        if i >= head_start:
            v = 141+(v-143)*.938
        elif i >= knees_end:
            v -= 2.55*min(1,max(0,(198-v)/37))
        elif i >= lotus_end:
            v += 2
        points[i] = ((x-323+u*width)*unit,py,2.7+(184-v)*unit)


def flower(x,y,z,size):
    sweep([(x-3,y+size*2,z-4,1),(x,y,z-2,.7)],(44,52,19),'grass',6)
    # Three overlapping whorls with a cupped, uneven rim and pale inner petals.
    for ring, count in enumerate((12,9,6)):
        for j in range(count):
            a = (j+rand(-.13,.13))*tau/count+ring*.66
            r = size*rand(.86,1.08)*(1-.24*ring)
            p = (x+r*.56*cos(a),y+r*.51*sin(a),z+ring*1.45+rand(-.51,.51))
            color = scale((122,76,75),(rand(.68,1.15)+.085*ring)*(.78 if x>320 else 1))
            color = scale(color,.83-.21*sin(a)+.11*ring)
            oval(p,(r*.61,r*.41,1.7),color,'grass',a+rand(-.45,.11),sides=8,rings=4)
    oval((x,y,z+4),(size*.24,size*.22,1.4),(133,76,51),'grass')


def garden():
    layer(1.25)
    # Broken shale and short foliage occupy the gap between the blossoms.
    for j in range(7):
        crag(212+rand(-7,7),272+rand(-4,5),rand(4,8),rand(3,6),2,.91)
        sweep([(214,276,4,1),(218+j-4,268,5,1.8),
               (221+2*j,262+sin(j)*4,6,.12)], (38,45,23),'grass',5)
    crag(195,278,15,9,0,1.16)
    crag(226,266,17,7,-5,.78)
    for x,y,z,r in [(200,260,4,13),(224,276,9,9),(345,270,10,10)]:
        flower(x,y,z,r)
    # Small mossy stones nestle into the bases of the flower stalks.
    for x,y,z,w in [(192,272,11,9),(235,283,12,13),(351,279,7,14)]:
        crag(x,y,w,5,z,.92)
    layer(-.25)
    flower(120,286,114,8)


def crag(x,y,w,h,z,light=1):
    """Broken blocks with sheared beds, chipped corners and lichen on the ledges."""
    rows = []
    phase = rand(0,tau)
    tilt = rand(-.33,.33)
    if x < 150:
        tilt = .34+rand(-.11,.14)
    sides = 13
    corners = [(sin(a),cos(a),rand(.84,1.15),rand(-.22,.22))
               for a in (i*tau/sides+phase for i in range(sides))]
    for j,(v,r) in enumerate([(-1,0),(-.89,.57),(-.64,.87),(-.47,1),
                               (-.28,.93),(.36,1),(.67,.95),(.94,.65),(1,0)]):
        row = []
        for i,(sx,sz,chip,step) in enumerate(corners+corners[:1]):
            u = sx*r*chip
            # Shared fractures continue through several beds.
            ledge = sin(phase+2*j+sx*3+sz)*.09
            px = x+w*(u*(1+ledge)-.21*v)
            py = y+h*(v+step*r+.1*ledge)+tilt*u*min(w,1.6*h)
            pz = z+min(w,h)*.91*sz*r*(chip+ledge)
            moss = max(0,-v+.41*sin(phase+sx*7)+step)
            facet = (.94,1.1,.86,.72,.38,.69,.48,.29,.21)[j]
            value = facet*(1-.24*u+step+ledge)+.06*sin(px+py)
            c = (39+6*moss,39+8*moss,34-9*moss)
            if 150 <= x < 400:
                c = (39+6*moss,37+8*moss,26-6*moss)
            if x < 150:
                c = (42+4*moss,40+6*moss,37-5*moss)
                value *= .61+.62*exp(-((py-207)/36)**2)
            row.append(((px,py,pz), (px+.43*pz)/87, (py+.22*pz)/70,
                        scale(c,light*value)))
        rows.append(row)
    grid('stone',rows)


def guardian():
    # The lower edge of the cuirass arches above two separate carved legs.
    def carve(profile,arch=False):
        rows = []
        for j,(cx,y,z,w,d) in enumerate(profile):
            row = []
            for i in range(49):
                a = i*tau/48
                u,v = sin(a),cos(a)
                ridge = .035*sin(6*a+y*.026)+.017*cos(11*a+y*.045)
                px = cx+w*u*(1+ridge)
                py = y+ridge*41
                pz = z+d*v*(1+ridge)
                if arch:
                    # The passage runs obliquely through the stone. The rear
                    # of the opening follows the front under perspective.
                    offset = px-554+.44*pz
                    py -= 26*exp(-(offset/18)**2)*(j/(len(profile)-1))**3
                key = max(0,-u+.25*v)
                seam = exp(-((px-543+.13*(py-125))/4)**2)
                lit = .31+.43*key+.11*sin(a*11+y*.029)+ridge
                if arch:
                    lit += .15*exp(-((py-128)/14)**2)
                    lit *= 1-.53*seam-.32*exp(-((py-108)/9)**2)
                else:
                    lit *= .72
                row.append(((px,py,pz), (px+.72*pz)/82,py/96,
                            scale((43,45,39),lit)))
            rows.append(row)
        grid('stone',rows)

    layer(4.6)
    crag(559,229,36,26,-9,1.32)
    grid('grass', [[((x,y,20),x/84,y/79,scale((78,82,39),k))
                    for x in (532,548,564,580,596)]
                   for y,k in [(185,.41),(207,.99),(217,.84),(233,.29),(258,.19)]])
    layer(3.7)
    for x in (519,589):
        carve([(x,167,0,14,14),(x,198,2,19,24),(x,218,5,18,22),
               (x-4,231,7,20,26),(x-7,258,8,21,29)])
    carve([(566,85,0,24,22),(564,110,0,34,28),(566,117,0,44,29),
           (566,131,0,49,33),(563,155,0,50,34),(562,187,1,49,35),
           (561,205,2,49,31),(561,219,2,48,29)])
    # Rounded rectangular head with an actual dished face cut into the front.
    rows = []
    def bevel(q):
        return q/(.75+.25*abs(q))

    for j in range(55):
        b = pi*(j/54-.5)
        row = []
        for i in range(81):
            a = tau*i/80
            u,v = sin(a)*cos(b),sin(b)
            k = .021*sin(5*a+3*b)+.026*cos(9*a-6*b)+.012*sin(17*a+b)
            px = 560+48*(bevel(u)+.06*v+k)
            py = 65+66*(bevel(v)+.47*k)
            pz = 14+42*(bevel(cos(a)*cos(b))+k)
            key = .52-.44*u-.15*v+1.61*k
            if cos(a)>0:
                dx,dy = (px-539)/24,(py-73+.29*(px-539))/22
                r = sqrt(dx*dx+dy*dy)+k*.57
                bowl = exp(-(r/.83)**5)
                lip = exp(-((r-1)/.19)**2)
                pz += 3*lip-19*bowl
                key *= 1-.81*bowl
                key += (.23+.39*dy)*lip+(.24+.38*dy-.21*dx)*bowl
            key *= 1-.33*exp(-((py-111)/18)**2)
            row.append(((px,py,pz),(px+.37*pz)/93,py/93,
                        scale((48,50,45),key)))
        rows.append(row)
    grid('stone',rows)
    # Lit shoulder, deep inside crease and an articulated wrist.
    layer(2.1)
    def arm(p,n):
        band = .56-.44*n.x-.26*n.y+.073*sin(p.x*.69+p.y*.14)
        return scale((48,50,44),band*(.77+.84*exp(-((p.y-139)/33)**2)))
    sweep([(545,111,4,3),(529,119,10,13),(520,132,14,17),
           (516,149,15,16),(513,160,16,13),(510,176,18,15),
           (509,192,20,12),(506,200,20,10),(506,211,18,4)],arm,'stone',26,.062)
    sweep([(530,120,16,1),(524,133,28,5),(519,150,29,4),
           (514,172,30,2),(511,186,31,.5)],arm,'stone',11,.13)


def grove():
    guardian()
    layer(5)
    for x,y,w,h in [(22,156,44,54),(51,215,62,75),(659,174,38,71),(-23,94,35,61)]:
        crag(x,y,w,h,0)
    for x,y,w,h in [(471,187,8,17),(485,218,15,21),(459,238,17,13),(489,244,28,18),
                    (429,260,20,13),(103,192,22,23),(122,215,28,18),(150,234,21,15),
                    (173,246,13,17),(641,218,40,52)]:
        crag(x,y,w,h,14,1.17)
    for j in range(39):
        x = rand(88,529)
        y = 250+rand(-8,12)-.00064*(x-310)**2
        crag(x,y,rand(17,36),rand(6,14),rand(-11,4),rand(.61,1.11))
    # Trunks at staggered depths and irregular buttress roots.
    for x, d, s, y, w in [(81,6,1,210,16),(686,5,-1,231,24),
                          (80,3.3,1,233,24),(621,2.3,-1,255,21),(-25,1,1,238,36)]:
        layer(d)
        def bark(p, n):
            band = .49+.84*max(0,n.x*s)+.19*n.z+.16*sin(p.y*.06)
            band += .64*exp(-((p.y-146)/16)**2) + .14*sin(.28*p.y+sin(p.x*.22))
            band += .12*sin(p.x*.49+.74*sin(p.y*.12))
            return scale((60,56,39),band*(.85 if s>0 else .45))
        bends = [(0,y+22,1.68),(-4,y-9,1.31),(6,y-45,1.04),(9,147,.85),
                 (7,132,1.02),(-3,113,1.07),(-5,85,1.05),(-5,67,1.09),
                 (-3,45,1.05),(5,3,.99),
                 (4,-44,1.2),(0,-150,.53)]
        sweep([(x+dx*s,py,0,w*r) for dx,py,r in bends],bark,'bark',31,.104)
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
    # A healed branch scar and shorter flutes interrupt the vertical grain.
    layer(3.3)
    for j in range(3):
        sweep([(57+j*3,66,14,1),(62+j*4,82,24,3),(77+j*4,96,27,3.5),
               (85+j*4,112,24,2),(86+j*4,130,21,.2)],
              scale((65,57,39),.56+.23*j),'bark',9,.17)
    oval((74,91,25),(7,5,3),(34,29,17),'bark',.42,.24)
    layer(2.0)
    for x,y,w,h in [(43,139,35,36),(46,182,39,42),(72,214,42,27),(105,234,41,20),
                    (501,217,16,24),(478,246,18,18),(203,253,16,20),
                    (335,257,15,14),(226,230,17,23)]:
        crag(x,y,w,h,0,1.16)
    # Interlocking strata descend toward the left flower bank.
    for x,y,w,h,z,r in [(53,243,62,28,1,.67),(65,205,37,27,15,1.54),
                         (82,224,49,15,24,1.06),(107,238,46,12,22,.92),
                         (124,248,48,16,18,.61),(501,216,21,21,21,1.39),
                         (481,241,23,13,26,1.11),(452,226,28,16,19,1.16),
                         (432,247,24,14,23,1.29),(466,202,17,11,14,.89),
                         (608,247,31,32,17,1.82)]:
        crag(x,y,w,h,z,r)
    for x,y in [(471,213),(490,239),(450,242),(122,230),(215,226),(339,248)]:
        for j in range(6):
            crag(x+rand(-16,16),y+rand(-12,12),rand(5,14),rand(4,10),17,rand(.75,1.34))
    for x,y,w,h in [(130,261,61,22),(184,271,32,14),(365,270,33,9),
                    (430,264,41,18),(543,272,49,18)]:
        crag(x,y,w,h,0,.83)
    layer(-3.6)
    crag(573,355,52,38,2,.68)
    layer(10)
    # Broken stones along the stair soften the transition into the slope.
    for j in range(15):
        t = j/14
        for side in (-1,1):
            x = 200+side*(11+15*t**1.6+rand(-3,3))
            y = 138+73*t+rand(-3,3)
            crag(x,y,rand(4,9),rand(2,6),32+20*t,1.12+1.04*t)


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
            y = floor_y(x)+back*(.344*hollow-.052-.016*waves)+front*(.12+.006*waves)
            # Sunlight breaks through the canopy in irregular patches.
            cloud = sin(.037*x+.068*z+.8*waves)+.59*cos(.077*x-.042*z)
            sun = 1.04+.029*waves+.12*exp(-((z-9)/31)**2)
            sun += .065*cloud+.022*max(0,cloud)**2
            sun *= 1-.3*exp(-((x-422)/104)**2)
            sun += .68*exp(-((x-503)/44)**2-((z-13)/26)**2)
            sun += .6*exp(-((x-89)/44)**2-((z-12)/19)**2)
            sun += .11*exp(-((x-237)/100)**2-((z-56)/31)**2)
            sun += .19*exp(-((x-349)/75)**2-((z-6)/32)**2)
            sun *= .69+.31*exp(-((x-311)/255)**4)
            sun *= 1-.48*min(1,back/52)-.23*min(1,front/62)
            sun *= 1-.64*exp(-((x-274)/73)**2-((z+41)/34)**2)
            sun *= 1-.35*exp(-((x-174)/44)**2-((z+7)/21)**2)
            sun *= 1-.23*exp(-((x-350)/38)**2-((z+8)/19)**2)
            row.append(((x,y,z),(x+2*waves)/170,z/171,scale((56,58,32),sun)))
        rows.append(row)
    grid('grass', rows[::-1])
    for i in range(1150):
        x, z = rand(23,632), rand(-22,30)
        y = floor_y(x)+max(0,z-12)*.12
        height, lean = rand(.4,1.34),rand(-2,2)
        col = scale((57,60,29),rand(.57,1.41))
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
