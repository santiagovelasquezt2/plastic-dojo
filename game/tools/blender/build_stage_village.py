"""Build with the slotted Blender command in the Village comparison guide.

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

    # Data maps are neutral at 128. Break the bark into long, split fibres.
    def patina(name, field, tint, amount):
        save(name, field[:, :, None]+amount[:, :, None]*np.array(tint))

    warp = .012*noise(5, 2)+.004*noise(23, 6)
    grooves = noise(75, 5)[np.arange(size)[:, None], ((x+warp)*size).astype(int) % size]
    moss = np.clip(.9*noise(6, 11)+.42*noise(26)+.23*noise(73), 0, 1)
    bark = 123+22*noise(13, 4)+14*noise(102, 69)+27*grooves
    bark -= 29*np.maximum(0, grooves-.65)-22*np.maximum(0, np.roll(grooves, 4, 1)-.53)
    patina('bark', bark, (16, 27, -11), moss)

    # Broken beds and patches of lichen at two scales. Retain the ridges
    # through minification by pairing each fissure with a weathered lip.
    beds = noise(8, 12)+.52*noise(19, 23)+.21*noise(66)
    grain = noise(21)+.35*noise(70)
    cracks = np.exp(-abs(beds+.12*noise(91))*4)
    stone = 127+17*noise(5)+18*grain+19*noise(89)+15*noise(370)
    stone += 28*np.roll(cracks, 6, 0)-38*cracks
    lichen = np.clip((noise(7, 9)+.6*noise(16)+.32*noise(68)+.14*noise(161)-.48)*2,0,1)
    patina('stone', stone, (9, 17, -13), lichen)

    pits = noise(28)+.6*noise(83)+.43*noise(250)
    metal = 132+15*noise(9)+16*pits-53*np.maximum(0, pits-.87)
    oxide = np.clip(noise(12)+.3*noise(63)-.51,0,1)
    patina('bronze', metal, (-25, -9, 9), oxide)
    tuft = noise(53, 39)+.58*noise(110, 93)
    sod = noise(6, 5)+.51*noise(10, 16)+.31*noise(22, 27)
    fields = 127+11*sod+5*noise(27)+4*tuft+6*noise(294, 153)
    patina('grass', fields, (1, 5, -5), noise(7)+.43*sod)
    # Cool upper sky, streaks of high cloud and an ivory opening in the saddle.
    u, v = 1280*x-320, 760*y-360
    wisp = noise(10, 27)+.55*noise(21, 70)+.22*noise(52, 173)
    wisp = wisp[((y+.015*np.sin(8*x)+.005*noise(9))*size).astype(int) % size, np.arange(size)]
    cloud = 10.3*np.maximum(0, wisp-.24)+2.1*noise(51, 32)
    v += 2*noise(11, 8)
    stops = [-360, -80, 0, 40, 86, 109, 129, 151, 217, 400]
    rgb = [(55,128,203),(137,194,249),(197,244,255),(137,206,255),(116,191,252),
           (151,218,255),(201,245,255),(252,255,231),(231,206,126),(150,162,92)]
    sky = np.stack([np.interp(v, stops, channel) for channel in zip(*rgb)], 2)
    blue = np.clip((125-u)/97,0,1)*np.exp(-((v-32)/87)**2)
    valley = np.exp(-((u-349)/74)**2-((v-142)/19)**2)
    sky -= blue[:,:,None]*(19,13,0)
    sky += cloud[:,:,None]*(1,.73,.34)+valley[:,:,None]*(17,11,2)
    save('sky',sky)


def scale(c, k):
    return tuple(max(0, min(255, a*k)) for a in c)


def layer(distance, survey=False):
    global depth, unit, panel
    depth = distance
    panel = not survey
    unit = (1+depth/D)/40


def grid(mat, rows):
    points, uv, colors, faces = batches[mat]
    width = len(rows[0])
    for j, row in enumerate(rows):
        for i, ((x, y, z), u, v, c, *normal) in enumerate(row):
            k = len(points)
            # V1 landmarks are in the 640x360 active picture. Back-project
            # each at its own depth, including the relief of the sculpture.
            # The floor keeps the original 576x324 collision survey units.
            if panel:
                z *= .9
                pitch = .9 * (1-z/(40*D))
                dx, dy = (x-320)*pitch, (180-y)*pitch
            else:
                dx, dy = x-320, 184-y
            points.append((dx*unit, depth-z*unit, 2.7+dy*unit))
            uv.append((u, 1-v))
            if depth >= 7 and mat != 'sky':
                glow = exp(-((x-350)/43)**2-((y-149)/23)**2)
                haze = .024 + .51*glow
                air = (242,249,222)
                if depth == 7:
                    haze = .018+.089*glow+.19*exp(-((x-349)/20)**2-((y-153)/8)**2)
                    air = (191,206,216)
                elif depth == 19:
                    haze = .052+.13*glow
                    air = (156,162,191)
                elif depth in (10,11) and y > 124:
                    haze += .3*min(1,(y-124)/80)
                    air = (98,98,78)
                c = tuple(a+(b-a)*haze for a,b in zip(c,air))
            response = 1
            if mat == 'grass':
                response = .58 if panel else .82
            elif mat == 'stone':
                if depth in (10, 11):
                    response = .33 if y < 121 else .63
                elif depth < 6:
                    response = .84
            if mat == 'bronze':
                n = normal[0]
                casting_normals.append((n.x,-n.z,-n.y))
                response = bronze_polish(x,y,z)
            colors.append((*c, 255*response))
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
            uv = (i/sides,j/rings)
            row.append((p, *uv, scale(paint(c, p, n), k), n))
        rows.append(row)
    grid(mat, rows)


def horizon():
    layer(38)
    grid('sky', [[((x,y,0),i,j,(128,128,128)) for i,x in enumerate((-320,960))]
                 for j,y in enumerate((-360,400))])

    # The high camera (6sV, 18 s) reveals a pair of three-tier towers.
    layer(19)
    for cx,base,size in [(445,119,1), (390,134,.47)]:
        sweep([(cx,base-53*size,0,.3),(cx,base-47*size,0,1.5*size),
               (cx,base-40*size,0,3.7*size)], (66,43,34),sides=7)
        for level in range(3):
            y = base-(2-level)*16*size
            w = (20+5.5*level)*size
            rise = -(2.6+.68*level)*size
            roof(cx,y,w,10.2*size,rise,far=True)
            # Narrow red timber storeys and dark horizontal galleries.
            rows = []
            for v, dz, k in [(-9,-3,.63),(1,0,.47),(5,0,1.1),(12,0,.95),(15,0,.6)]:
                rows.append([((cx+t*w*.627, y+v*size+t*rise*.6, dz+size*(6-5*t*t)),
                              t,v*.08,scale((86,49,41),k*(.94+.18*t+.17*cos(16*t))))
                             for t in np.linspace(-1,1,11)])
            grid('bark',rows)

    # Traverse the overlapping ridges separately so a pan opens the valley.
    for dist,profile in [
            (16,[(-120,179),(69,119),(211,115),(260,126),(308,138),
                 (346,151),(392,168),(580,206),(800,244)]),
            (14,[(-120,300),(228,217),(312,175),(355,159),(378,137),
                 (417,132),(442,126),(465,122),(511,132),(608,155),(800,193)])]:
        layer(dist)
        rows = []
        xx = np.arange(-120,805,5)
        crest = np.interp(xx,*zip(*profile))
        for j in range(19):
            row = []
            for x,y0 in zip(xx,crest):
                y = y0+.95*sin(x*.09)+.59*sin(.32*x)+j*7
                value = 1-.026*j+.042*sin(.048*x+j*.4)
                value += .16*exp(-((x-412)/18)**2-((y-134)/10)**2)
                value += .23*exp(-((x-453)/37)**2-((y-173)/9)**2)
                value -= .39*min(1,max(0,(y-177)/48))
                value -= .15*exp(-((x-384)/37)**2-((y-167)/23)**2)
                value += .32*exp(-((x-455)/8)**2-((y-179)/4)**2)
                value += .058*cos(x*.082+y*.091)+.041*sin(x*.114-y*.33)
                value -= .055*exp(-((x-490)/16)**2-((y-153)/12)**2)
                row.append(((x,y,8*sin(x*.021)-j),x/146,y/105,scale((118,123,65),value)))
            rows.append(row)
        grid('grass',rows)


def roof(cx, y, w, h, tilt, far=False):
    # Ridge, pitched tile field, thin returning lip and shaded soffit.
    tile = (55,39,36) if far else (55,50,43)
    ridge = .46 if far else .6
    rows = []
    for v,drop,k in [(0,0,.84),(.1,0,1.1),(.23,0,.93),(.65,0,1),(.92,0,.94),
                     (1,0,.79),(1,.09,.51),(.86,.18,.33),(.51,.22,.29)]:
        row = []
        for i in range(33):
            t = (i-16)/16
            s = ridge+(1-ridge)*(v if far else v**2.4)
            lip = abs(t)**6*(.15+(.41 if far else .28)*v**3)
            py = y+h*(drop-(1-v)**(1.48 if far else 1.32)-lip)+tilt*t*s
            z = w*(.84*v-.11*abs(t))
            row.append(((cx+t*w*s,py,z),i/30,v*.4,scale(tile,k*(1+.068*cos(i*pi)))))
        rows.append(row)
    grid('stone',rows)
    if not far:
        sweep([(cx+t*w*.62,y-h*(1.01+.15*t**8)+tilt*t*.62,0,1.15)
               for t in [-1,-.9,-.6,0,.6,.9,1]],tile,sides=6)
        for side in (-1,1):
            sweep([(cx+side*w*t,y+side*tilt-h*rise,w*.58,r)
                   for t,rise,r in [(.73,.09,2.3),(.98,.23,2.15),
                                    (1.12,.37,1.55),(1.21,.58,.43)]],tile,sides=7)


def hillside():
    layer(11)
    for x,y,w,h,t in [(112,115,43,32,-9),(177,78,41,27,0),(240,117,37,26,5)]:
        # A narrow slot of daylight separates each wing from the gatehouse.
        grid('stone',[[((x+u*w,py+t*u,z),u,py/91,scale((28,21,16),light))
                       for u in [-.82,-.58,0,.58,.82]]
                      for py,z,light in [(y-h*.53,-2,1),(y+3,9,.26),
                                          (y+11,9,.85),(y+25,8,1.2),(y+57,9,.52)]])
        for u in [-.76,-.43,.43,.76]:
            px = x+w*u
            sweep([(px,y+t*u+v,z,r) for v,z,r in
                   [(-3,18,2.9),(4,18,3.8),(7,16,2.5),(29,15,2.4),(36,14,3.3)]],
                  (40,30,21),'bark',8)
        for v,r in [(4,2.5),(23,1.8)]:
            sweep([(x+w*u,y+t*u+v,15,r) for u in (-.87,0,.87)],(24,16,10),'bark',6)
        roof(x,y,w,h,t)
    # Continuous, eroded terraces. The upper courses are in roof shadow.
    rows = []
    for j in range(29):
        row = []
        for i in range(75):
            x = 18+i*3.87
            y = 105+5*j+.34*abs(x-177)+2*sin(x*.055+j*.28)
            x -= max(0,i-63)*min(3.2,.87+.13*j)
            z = 15+.64*j+1.72*sin(j*.92+x*.023)
            light = .3+.63*min(1,j/10)+.15*sin(2.1*j+.028*x)+.13*cos(x*.15+.6*j)
            row.append(((x,y,z),x/109,y/92,scale((62,57,39),light)))
        rows.append(row)
    grid('stone',rows)
    # Scatter the exposed retaining stones up both shoulders of the path.
    for j in range(9):
        for side in (-1,1):
            for i in range(4):
                x = 178+side*(16+3*j+14*i+rand(-5,5))
                y = 125+12*j+4*i+rand(-4,4)
                crag(x,y,rand(7,16),rand(5,10),31+j,.63+.14*j, sides=8)
    layer(10)
    rows = []
    # Soft turf over shallow worn steps with irregular, feathered margins.
    for j in range(14):
        for step,light in [(0,.91),(.61,1.14),(.68,.97),(.98,.72)]:
            t = (j+step)/14
            width = 12+19*t**1.22
            row = []
            for i in range(21):
                u = i/10-1
                y = 108+120*t+2.7*u*sin(j*.9)+1.2*sin(6*u+j*.6)
                x = 177+7*sin(t*3)+u*(width+3.4*sin(j*.82+u))
                value = (.44+.63*t+.097*sin(j*1.42)+.047*cos(j*.91+u*3))
                c = scale((94,96,53),light*value*(1-.36*u**4)*(1-.17*t**5))
                row.append(((x,y,29+29*t+2.4*min(1,step*1.62)),u*.74,t*2,c))
            rows.append(row)
    grid('stone',rows)
    layer(9)
    grid('stone', [[((u,v,0),u/110,v/94,(22,23,11)) for u in (-160,800)]
                   for v in (232,520)])
    for x,y,w,h in [(117,248,111,22),(246,250,111,23),(407,254,114,32),(509,239,77,28)]:
        oval((x,y,0),(w,h,18),(51,54,27),'grass',rough=.06,sides=32)
    layer(5.8)
    rows = []
    for j in range(12):
        row = []
        for i in range(56):
            x = 283+6*i
            y = 218-.16*(x-353)+2*sin(x*.092)+1.3*cos(x*.21)+j*8
            z = 5*sin(x*.032)+j*2
            light = .95-.073*j+.24*sin(x*.051+.56*j)+.09*cos(x*.18-j)
            light += 2.03*exp(-((x-416)/30)**2-((y-242+.19*(x-410))/7)**2)
            row.append(((x,y,z),x/123,y/74,scale((39,40,23),light)))
        rows.append(row)
    grid('grass',rows)
    # Broken vegetation crosses the join between the terraces and bank.
    # Preserve the rock scatter when adjusting this independent planting.
    state = rng.getstate()
    for x,y,r in [(109,223,17),(135,234,16),(153,236,9),(192,231,11),
                  (166,246,17),(225,224,19),(377,233,17),(423,224,19)]:
        leaves(x,y,4,r)
        crag(x+6,y+5,r*1.1,r*.67,2,1.1)
    rng.setstate(state)
    # Mortised torii. The post ends disappear into the shadow of the bank.
    layer(7)
    for x,lean in [(355.5,-.45),(398,1.1)]:
        sweep([(x,155,0,2.75),(x,166,0,2.54),(x+lean,195,0,2.8),
               (x+lean,227,0,2.96)], (51,36,25),'bark',rough=.045)
    sweep([(336,153,1,.45),(343,156,1,3.3),(355,157,1,4.2),
           (374,156,1,4.3),(401,152,1,4),(413,150,1,2.8),(420,147,1,.4)],
          (74,43,30),'bark',flatten=.74)
    sweep([(347,166,1,1.9),(405,164,1,2.14),(411,163,1,.82)],(62,39,25),'bark')
    sweep([(376,155,1,2.92),(376,165,1,2.6)],(62,41,28))


def bronze_polish(x,y,z):
    """Vertex alpha masks the broad, view-dependent sky reflections."""
    if y < 137:
        return .24 if y > 106 else .11
    if y < 195:
        return .3 if z > 20 else .21
    if y < 232:
        return .115
    if y < 282:
        return .085
    return .245*exp(-((x-287)/28)**4)


def bronze(p,n):
    key = max(0,n.dot(V((.38,-.46,.8))))
    edge = max(0,n.dot(V((-.84,-.4,.36))))
    light = .13+.48*key**2+.28*edge**7+.27*key**14
    return scale((149,131,82),light)


def cast(path, color=bronze, sides=16, flatten=1):
    sweep(path,color,'bronze',sides,flatten=flatten)


def bead(p, size, tilt=0, color=bronze, sides=14):
    oval(p,size,color,'bronze',tilt,sides=sides,rings=max(6,sides//2))


def plinth(x):
    # Chased octagonal brass, with a recessed waist and projecting corners.
    # Duplicate the edges to keep each bevel's reflection on its own facet.
    corners = [(-1,-.46),(-1,.44),(-.56,1),(.76,1),(1,.49),(1,-.49),(.57,-1),(-.57,-1)]
    profile = [(252,49,.1),(258,48,.064),(261,38,.08),(265,35,.17),
               (275,38,.32),(279,40,.19),(281,42,.48),(282,40,.16),
               (284,40,.23),(285,44,.85),(288,44,.52),(290,46,1.05),
               (293,46,.75),(294,43,.12),(299,43,.09)]
    for edge,(u,v) in enumerate(corners):
        a,b = corners[(edge+1)%8]
        rows = []
        for j,(y,w,k) in enumerate(profile):
            row = []
            samples = 44 if edge == 2 else 13
            for i in range(samples+1):
                t = i/samples
                dx,dz = w*(u+(a-u)*t),.76*w*(v+(b-v)*t)
                py = y-.075*dx+1.9*(dz/w-.7)+.7
                nick = .18*sin(2.3*dx+.71*j)+.11*cos(1.3*dx-j)
                p = V((x+dx,py+nick,dz))
                n = V((v-b, -.42 if j in (6,9,11) else .05, a-u)).normalized()
                rub = exp(-((dx-13)/24)**4)
                gleam = .125+.97*rub if edge == 2 else .31
                if j < 6:
                    gleam *= .56
                elif j in (9,10):
                    gleam *= .94+.19*cos(4.2*dx+j)+.11*sin(1.4*dx)
                color = scale((187,173,79),.034+k*gleam*(1+.57*nick))
                row.append((p,dx/43,y/56,color,n))
            rows.append(row)
        grid('bronze',rows)
    for dx in (-24,33):
        cast([(x+dx,290-.07*dx,34,3.4),(x+dx,294-.07*dx,35,4),
              (x+dx,298-.07*dx,35,2.4)],(81,73,36),sides=6)
    # Three low repoussé panels curl into the waist. The reflection
    # follows the rubbed lower edges instead of a spherical boss.
    for index,dx in enumerate((-21,1,22)):
        rows = []
        for v,w in [(-1,.88),(-.87,1),(-.5,.99),(.35,.9),(.78,.74),(.91,.6),(1,.5)]:
            row = []
            for u in np.linspace(-1,1,13):
                px = x+dx+u*w*10.7
                py = 272.1+6.5*v-.068*(px-x)-u*u
                pz = 28.8+2.7*(1-u*u)+1.5*v
                n = V((.69*u,.65*v+.06,1)).normalized()
                glint = exp(-((u+.17*index-.19)/.49)**2-((v-.07-.29*u*u)/.39)**2)
                bevel = max(0,(abs(u)-.78)*3, (v-.68)*2.6)
                level = .14+(.75,1.09,.87)[index]*glint+.11*bevel
                c = scale((167,151,87),level)
                row.append(((px,py,pz),u*.12,v*.097,c,n))
            rows.append(row)
        grid('bronze',rows)


def lotus(x):
    # Narrow rolled lips above the shaded returns. The middle row is
    # staggered halfway around a petal. The last row tucks under the seat.
    for j,radius in enumerate((49,52,51)):
        for i in range(-4,5):
            a = (i-.5*((j+1)%2))*.446+.041*sin(5*i+3*j)
            py = 237.4+j*7.87+1.04*sin(2.4*i+j)-1.03*sin(a)
            rows = []
            for v,width,rise,ny in [(-5,.46,-3,-.28),(-3,.91,1,-.88),
                                     (-2.25,1,3,-.68),(-1.25,1,3.5,-.22),
                                     (1,.92,3,.32),(3,.79,1.6,.77),(5.6,.49,0,.95)]:
                row = []
                for k in range(15):
                    u = k/7-1
                    angle = a+u*width*.266
                    r = radius+rise-3*u*u+.4*u
                    y = py+v+2.25*u*u+.11*cos(5*u)+1.31*u*sin(3*i+j)
                    p = V((x+r*sin(angle),y,.77*r*cos(angle)))
                    lateral = angle+.61*u
                    nz = sqrt(1-ny*ny)
                    n = V((sin(lateral)*nz,ny,cos(lateral)*nz))
                    shine = exp(-((v+2.1)/.87)**2-((u+.26*sin(a))/.54)**4)
                    shine *= (1.01+.35*cos(i*4+j))*max(.25,cos(a))
                    c = scale((179,158,105),.035+.062*max(0,-ny)+shine)
                    row.append((p,(u+1)*.28,v*.06,c,n))
                rows.append(row)
            grid('bronze',rows)


def knees(x):
    # The principal folds fan inward from the knees. Shorter folds die
    # away before the centre and the heavy hem sags over the lotus.
    rows = []
    for j in range(48):
        t = j/47
        row = []
        for i in range(85):
            u = i/42-1
            q = abs(u)
            dx = u*(52+3*sin(pi*t)-7*(1-t)**6-3*t**6)
            top = 194+7*exp(-(q/.39)**2)+8*q**7-1.8*u+1.1*sin(7*u)
            bottom = 228+8*exp(-((q-.57)/.26)**2)-1.4*u+.71*sin(11*u)
            y = top+(bottom-top)*t
            knee = exp(-((q-.63)/.32)**2)
            fan = (1-q)**1.55
            features = [
                (204+14*fan+1.4*sin(5*u),4.1,.48*knee),
                (210+12*fan-1.7*u,2.34,.36*exp(-((q-.56)/.25)**2)),
                (216+7*fan+1.4*sin(5*q+u),1.8,.31*exp(-((q-.5)/.23)**2)),
                (bottom-6.3+1.1*sin(7*u),2.7,.31*(.17+1.07*knee)),
                (bottom-1.16,1.44,.44*(.13+.85*knee))]
            relief = slope = glint = 0
            for center,width,k in features:
                v = (y-center)/width
                relief += 5.7*k*exp(-v*v)
                slope += 8*k*v*exp(-v*v)/width
                glint += k*(exp(-((v+.46)/.74)**2)-.37*exp(-((v-.68)/.66)**2))
            bulge = sin(pi*t)**.61*sqrt(max(0,1-q**6))
            z = 6+bulge*(24+4*knee)+relief+7*t+9*exp(-((t-.86)/.125)**2)
            p = V((x+dx,y,z))
            n = V((u**3+.21*slope, slope+1.5*t-.78,bulge+.22)).normalized()
            lit = .09+.087*q+.27*knee*exp(-((t-.21)/.24)**2)
            lit += glint*(.77+.14*sin(19*u+5*t)+.125*sin(32*u-9*t))
            lit += .26*exp(-((t-.93)/.093)**2)*knee
            lit += .135*exp(-((t-.28-.24*u)/.39)**2-((q-.82)/.21)**2)
            lit += .039*sin(15*u+4*t)+.065*cos(6*u)*t
            c = scale((140,119,68),max(.06,lit))
            row.append((p,u*.79,t*.66,c,n))
        rows.append(row)
    grid('bronze',rows)
    bead((x,211,0),(50,20,17),color=(29,23,13),sides=30)
    # The return of the drape curls down over the top row of petals.
    # Keep the back of this lip closed even when viewed from below.
    rows = []
    for dy,z,level in [(-5,17,.13),(-3,29,.14),(-1,37,.29),
                       (.35,40,.54),(1.4,39,.22),(2,35,.09),(7,15,.05)]:
        row = []
        for i in range(73):
            u = (i-36)/36
            q = abs(u)
            side = exp(-((q-.61)/.31)**2)
            py = 228+7.8*side-1.4*u+.9*sin(11*u)+dy
            px = x+u*(50.3+sin(u*6))
            pz = z*(1-.54*u*u)+2.1*cos(8*u)
            n = V((.57*u,dy*.24,1)).normalized()
            shine = level*(.17+.93*side)*(.88+.15*sin(19*u)-.14*cos(27*u))
            row.append(((px,py,pz),u*.59,dy*.046,scale((150,131,84),shine),n))
        rows.append(row)
    grid('bronze',rows)


def mantle(x):
    # The mantle and collar share a surface. Sculpt the shallow diagonal
    # ridges directly into the chest and roll them around the sleeves.
    rows = []
    for j in range(48):
        t = j/47
        y = 132+70*t
        w = 10+23*(1-exp(-t*11))+3*sin(pi*t)
        row = []
        for i in range(85):
            a = tau*i/84
            dx = w*sin(a)
            q = abs(dx)
            front = max(0,cos(a))
            u = q+15*t+3*t*t+1.4*sin(4*t+.08*dx)
            groove = exp(-((u-23)/7.6)**2)
            wrinkle = .74*cos(.97*u)+.26*sin(1.78*u+.13*y)
            sash = exp(-((y-170+.012*dx*dx)/3.3)**2)
            z = (10+9*sin(pi*t)**.65)*cos(a)
            z += front*(groove*(4.1+2.35*wrinkle)+1.9*sash)
            p = V((x+dx,y,z))
            n = V((sin(a)+.67*groove*sin(.97*u),.29*(2*t-1)+.17*groove*wrinkle,cos(a))).normalized()
            light = exp(-((y-158)/22)**4-((dx-1)/16)**2)
            glow = .18+.59*light+.38*sash+.1*sin(a)+groove*(.045+.39*wrinkle)
            glow -= .27*exp(-((y-173+.011*dx*dx)/1.61)**2)*front
            glow -= .14*exp(-((y-142-.18*abs(dx))/2.1)**2)
            glow += .065*sin(.31*dx+.43)*light
            glow *= .23+.77*front
            glow += .28*exp(-((dx-20)/13)**2-((y-150)/18)**2)*front
            glow += .13*exp(-((dx+13)/8)**2-((y-145)/12)**2)*front
            glow *= 1-.69*exp(-((y-193)/15)**2)
            c = scale((166,139,74),max(.08,glow))
            row.append((p,i/44,t,c,n))
        rows.append(row)
    grid('bronze',rows)

    def sleeve(path,side):
        rows = []
        for j,(cx,cy,z,w,d) in enumerate(path):
            row = []
            for i in range(41):
                a = tau*i/40
                angle = 6*a+.48*j+side+.4*sin(j*.61)
                crease = .64*sin(angle)+.31*sin(10*a-.38*j)
                r = 1+.129*crease
                p = V((cx+w*sin(a)*r,cy+.54*crease,z+d*cos(a)*r))
                na = a-.24*cos(angle)
                n = V((sin(na),-.21*cos(side+.66*j)+.18*crease,cos(na))).normalized()
                bounce = exp(-((cy-161)/25)**2)*(.44+.23*side)
                c = scale(bronze(p,n),.24+bounce+.32*crease)
                if side > 0:
                    # Broad reflected sky from the opening on the right.
                    fill = exp(-((p.x-297)/9)**2-((cy-164)/27)**2)*max(0,n.z)
                    c = tuple(q+fill*f for q,f in zip(c,(60,61,55)))
                row.append((p,i/40,j/13,c,n))
            rows.append(row)
        grid('bronze',rows)

    for side in (-1,1):
        sleeve([(x+side*u,y,z,w,d) for u,y,z,w,d in [
            (16,136,0,3,3),(21,139,1,7,8),(24,144,1,9,12),
            (26,153,2,10,14),(28,165,3,11,15),(29,175,6,11,16),
            (28,185,8,11,14),(22,193,9,8,10),(19,196,8,4,4)]],side)
    # The palm projects higher in V3 as the camera drops below the
    # shoulder. Carry the wrist forward from the elbow to give it depth.
    sleeve([(241,153,52,5,4),(240,158,48,7,6),(239,166,42,8,8),
            (238,175,32,9,10),(238,185,23,10,11),(241,191,14,9,9),
            (245,196,11,7,8),(251,198,10,3,5)],-1)
    cast([(240,163,43,5.2),(241,155,53,4.1),(242,148,59,3.63)],flatten=.79)

    def palm(p,n):
        wear = exp(-((p.x-244)/3.21)**2-((p.y-147)/3.98)**2)
        side = exp(-((p.x-237)/1.43)**2)
        return scale(bronze(p,n),.47+2.24*wear+.88*side+.24*max(0,n.x))

    bead((241.7,146,59),(5.82,7.24,3.65),-.23,palm)
    for j in range(4):
        u = (237.3,240.2,243.2,246)[j]
        v = (137.4,135.3,134.6,136.9)[j]
        lean = (-1.49,-.82,.14,.84)[j]
        cast([(u,146,60,1.37),(u+lean,141,61,1.21),(u+lean-.31,v+1,61,1.19),
              (u+lean+.17,v,62,1.02),(u+lean+.69,v+.86,63,.64)],palm,sides=9)
    cast([(244,151,60,2.2),(247,147,62,1.82),(249.4,144,62,1.33),
          (249,141.4,63,.96),(248,141,63,.43)],palm,sides=9)
    # The bright line in the close view is a rolled edge on a wide,
    # dark triangular drape. Turn the highlight on near its bottom.
    rows = []
    for j in range(22):
        t = j/21
        x0 = 247+5*t+19*t**3
        y0 = 157+42*sin(t*pi*.55)
        row = []
        for u in [-1,-.64,-.33,-.15,-.08,0]:
            py = y0+u*(2+7*t)
            px = x0+u*(8+5*t)
            pz = 31+22*(1-t)**2+1.9*cos(9*u+t)
            n = V((.68*sin(9*u+t),.35*t,.9)).normalized()
            k = .12+.076*cos(9*u+t)+(.18+.85*t**3 if u==0 else 0)
            row.append(((px,py,pz),u*.15,t*.55,scale((143,122,73),k),n))
        rows.append(row)
    grid('bronze',rows)
    # A thin, continuous highlight on the turned under-edge of the cuff.
    cast([(251,179,32,.11),(254,190,34,.32),(257,195,34,.55),
          (261,198,35,.78),(266,198.9,35,.76),(270,197.8,34,.18)],
         (147,125,86),sides=8)
    for u in [0,4.1,8.5]:
        cast([(303-u,168+u*.39,24,.47),(301-u,176,27,1.53),
              (296-u,183,29,1.38),(286-u*.52,191,28,.58)],(96,83,52),sides=7)
    sleeve([(299,166,12,7,8),(299,174,14,10,10),(295,181,16,12,11),
            (290,188,17,12,10),(284,193,17,10,9),(281,196,14,4,5)],1)
    # Two long ridges fold back from the collar, with a deep crease
    # between the rolled layers above the cupped left hand.
    for i in range(3):
        cast([(288+2.8*i,140+1.4*i,15,1),(286+3*i,149,21,1.82),
              (281+3.2*i,161,22,1.7),(275+3.4*i,174,23,.77)],
             ((98,78,40),(52,41,24),(117,97,59))[i],sides=8)
    bead((278,181,25),(10,5.3,5),-.17,color=(54,41,21))
    for j in range(4):
        cast([(281,182+j*.83,27+j,1.3),(274,180+j,29+j,1.18),
              (269,177+j,27+j,.84)],sides=8)


def head(x):
    # Tapered jaw, cheekbones and temples, with shadow in the eye sockets.
    rows = []
    for j in range(32):
        y = 104+1.1*j
        w = 11.6-5.9*max(0,(y-122)/16)**2
        row = []
        for k in range(49):
            a = tau*k/48
            dx = w*sin(a)
            front = max(0,cos(a))
            socket = exp(-((abs(dx)-5)/3.8)**2-((y-119)/2.3)**2)
            cheek = exp(-((abs(dx)-4.8)/3.48)**2-((y-123)/2.77)**2)
            p = V((x+dx,y,3+w*cos(a)+(1.7*cheek-1.48*socket)*front))
            brow = exp(-((y-116+.66*cos(.53*dx))/1.34)**2)*front
            lip = exp(-((y-128-.13*abs(dx))/1.33)**2-(dx/5.1)**2)*front
            p.z += 1.15*brow+.62*lip
            n = V((sin(a)+.19*sin(.62*dx),.08+.54*max(0,(y-128)/12)
                   +.53*brow-.45*cheek+.26*socket,cos(a))).normalized()
            shine = exp(-((y-111)/3.5)**2-((dx-1)/4.03)**2)+.54*cheek
            glow = .11+.39*front+.16*sin(a)+.76*shine-.29*socket
            glow += .48*brow-.23*lip+.2*sin(dx*.89+.8)*front
            glow += .33*exp(-((y-132)/3.9)**2-(dx/3.7)**2)
            glow -= .25*exp(-((abs(dx)-4.5)/1.1)**2-((y-129)/5.5)**2)
            c = scale((164,151,103),glow*(1-.5*max(0,(y-131)/8)))
            row.append((p,k/47,j/50,c,n))
        rows.append(row)
    grid('bronze',rows)
    # Stepped fillet and low knot, with curls clustered behind the brow.
    cast([(x,94,0,1),(x,95,0,4),(x,98,0,5),(x,100,0,8),
          (x,103,0,11),(x,107,0,12)],(77,72,48),sides=24)
    cast([(x,105,1,11),(x,106,1.8,13),(x,108,1.8,13),(x,109,1,11.8)],(106,94,62),sides=32)
    for j in range(3):
        for i in range(11):
            a = (i-5+.4*(j%2))*.29
            bead((x+(11.5-1.55*j)*sin(a),104-j*2.68+.54*cos(3*a),2+(10.4-j)*cos(a)),
                 (1.68,1.59,1.65),color=scale((109,99,62),.91+.36*sin(5*i+j)),sides=8)
    cast([(x+12.2*sin(a),108+.6*cos(a),3+12.9*cos(a),1.04)
          for a in np.linspace(-1.47,1.47,19)], (48,38,21),sides=7)
    for sign in [-1,1]:
        bead((x+sign*12.1,122,3),(1.85,6.4,1.7),.14*sign)
        for y,color in [(116,bronze),(120,(33,27,13))]:
            cast([(x+sign*u,y+v,z,.71) for u,v,z in
                  [(1,.82,15.9),(3,-.38,16.1),(5,-1.06,15.3),(9,.86,12.8)]],color,sides=8)
        bead((x+sign*1.6,125,14),(1.14,.86,1))
    cast([(x,116,14,.94),(x,121,15.1,1.39),(x,125,16,1.65),(x,126,14,.51)],(168,147,94))
    bead((x,128,14.1),(3.4,.79,1.19),color=(40,28,16))
    bead((x,130,13),(2.85,.79,1.1))
    bead((x,134,11),(3.7,1.97,1.92))
    bead((x,113,14.5),(.49,.54,.39),color=(96,81,46),sides=8)


def statue():
    layer(2.55)
    plinth(272)
    lotus(272)
    knees(270)
    mantle(270)
    head(270)


def lantern(x,y,z,size,light):
    """Panelled stone housing with a dark sill and ribs on a flared cap."""
    def cap(p,n):
        return scale((83,77,86),light*(.76+.39*n.x-.15*n.y))
    def ring(profile,color):
        sweep([(x,y+v*size,z,r*size) for v,r in profile],color,sides=8)
    ring([(8,5.4),(12,6.5),(22,6.9),(24,8.3),(30,7.5)],scale((52,47,52),light))
    ring([(1,1),(3,2),(9,9.5),(10,9.9)],cap)
    ring([(9.8,10),(11.7,9),(12.3,6.2)],scale((27,24,21),light))
    ring([(-1,.2),(.5,2),(2,1.3),(3,3)],scale((52,48,43),light))
    for u in (-.74,.14,.85):
        sweep([(x+u*r*size,y+v*size,z+r*sqrt(1-u*u)*size,.74*size)
               for v,r in [(2,2.6),(9.7,10.2),(12,7),(22,7.2)]],
              scale((28,24,24),light),sides=5)


def leaves(x,y,z,r):
    for j in range(14):
        a = rand(-3.32,.28)
        length = r*rand(.46,1.25)
        width = rand(2.1,5.3)
        tone = rand(.54,1.21)
        rows = []
        for v,w in [(0,.17),(.54,1),(.76,.76),(1,.025)]:
            row = []
            for u in [-1,0,1]:
                px = x+length*v*cos(a)-width*w*u*sin(a)
                py = y+length*v*sin(a)+width*w*u*cos(a)+v*v*2
                shade = (.34+.74*v+.18*u+.31*(u==0))*tone
                row.append(((px,py,z+j*.34+3*w-u*u),u*.14,v*.27,scale((29,33,15),shade)))
            rows.append(row)
        grid('grass',rows)


def flower(x,y,z,size):
    # Thin, folded ray florets, with gaps between the outer tips. Rotate
    # the shorter inner whorl halfway into those gaps and lift its tips.
    leaves(x,y+size*.98,z-6,size*1.22)
    exposure = .59 if x>320 else (.71 if size<12 else .795)
    for ring,count in enumerate((17,13)):
        for j in range(count):
            a = (j+rand(-.053,.053))*tau/count+ring*.48
            r = size*rand(.91,1.09)*(1-.32*ring)
            width = size*rand(.095,.139)
            bend = rand(-.093,.093)
            lift = rand(-1.4,1.4)
            tone = exposure*rand(.83,1.13)*(1-.13*sin(a))
            rows = []
            for v,w,k in [(.1,.15,.46),(.38,.78,.84),(.67,1,1.07),(.88,.73,1.14),(1,.08,.88)]:
                row = []
                angle = a+bend*v
                for u in (-1,0,1):
                    dx = r*v*cos(angle)-u*w*width*sin(angle)
                    dy = r*v*sin(angle)+u*w*width*cos(angle)
                    p = (x+dx,y+.89*dy,z+1.4*ring+lift*v+u*u*.63+v*v*1.8)
                    value = tone*k*(1+.14*u-.09*u*u)
                    row.append((p,u*.06,v*.12,scale((167,89,98),value)))
                rows.append(row)
            grid('grass',rows)
    oval((x,y,z+3),(size*.27,size*.26,1.4),scale((119,44,35),exposure),'grass')
    oval((x-.2,y-.4,z+4),(size*.192,size*.18,1.4),scale((199,108,53),exposure),'grass')


def garden():
    layer(1.25)
    for x,y,w,h in [(167,278,19,8),(192,283,17,9),(216,288,13,6),
                    (331,282,18,9),(355,285,16,6)]:
        crag(x,y,w,h,0,.78)
    for x,y,r in [(148,258,19),(173,272,22),(196,256,15),(216,272,22),
                  (329,251,21),(334,267,18),(352,282,17),(368,279,14)]:
        leaves(x,y,-4,r)
    lantern(205,256,2,1.08,1)
    for x,y,z,r in [(185,263,9,15.8),(211,283,13,11.1),(348,276,11,11.65)]:
        flower(x,y,z,r)
    layer(-4.1)
    flower(36,326,11,12.3)


def crag(x,y,w,h,z,light=1, sides=13):
    """Broken blocks with sheared beds, chipped corners and lichen on the ledges."""
    rows = []
    phase = rand(0,tau)
    tilt = rand(-.33,.33)
    if x < 150:
        tilt = .34+rand(-.11,.14)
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
            if depth == 11:
                c = (52+7*moss,48+8*moss,37-7*moss)
                value = .45+.44*facet+.07*sin(px*.51)+.16*step
                value *= 1-.39*min(1,max(0,(py-173)/49))-.17*exp(-((py-140)/16)**2)
            row.append(((px,py,pz), (px+.43*pz)/87, (py+.22*pz)/70,
                        scale(c,light*value)))
        rows.append(row)
    grid('stone',rows)


def guardian():
    """A seated carving with a single chamfered shoulder and recessed face."""
    layer(4.6)
    boulder(570,221,37,18,18,1.29,-.48, turf=True)
    boulder(566,242,39,15,29,.65,-.14, turf=True)

    # Broad planes intersect at small bevels. Carry the cuts across layers
    # and chip the surface on a finer pitch than the outside profile.
    layer(3.7)
    profile = [(90,553,617,20),(106,546,622,26),(115,532,623,29),
               (123,525,624,33),(131,520,625,35),(149,517,626,35),
               (176,516,626,36),(194,516,624,36),(207,515,621,35),
               (218,514,619,33),(242,513,617,28),(256,508,615,24)]
    rows = []
    for y,left,right,d in profile:
        row = []
        for i in range(49):
            a = i*tau/48
            u,v = sin(a),cos(a)
            chip = .9*sin(a*6+y*.029)+.53*cos(a*13+y*.071)+.36*sin(y*.26+a*9)
            x = left+(right-left)*(.5+.5*u*(1+.18*v*v))+chip
            z = d*v+chip
            py = y+chip*.8
            arch = exp(-((x-571)/17.8)**4)*min(1,max(0,(y-181)/75))**2
            py -= arch*51
            seam = exp(-((x-536-.14*(165-y))/4)**2)
            z += v*(2.5*cos(.104*x)-3.4*seam)
            key = .34+.19*max(0,-u+.25*v)+.053*chip+.081*sin(.12*x+.035*y)
            key += .53*exp(-((x-542)/7)**2-((py-131)/41)**2)
            key += .23*exp(-((py-125)/14)**2-((x-576)/22)**2)
            key *= 1-.4*exp(-((py-110)/12)**2)-.17*seam
            key *= 1-.4*exp(-((py-195)/28)**2)
            row.append(((x,py,z),(x+.48*z)/124,py/116,scale((48,50,45),key)))
        rows.append(row)
    grid('stone',rows)

    # The brow rolls over a dished, slanted plane. The lower chisel cut
    # catches cool light; the right cheek and underside stay in shade.
    rows = []
    for j in range(61):
        b = pi*(j/60-.5)
        row = []
        for i in range(81):
            a = tau*i/80
            u,v = sin(a)*cos(b),sin(b)
            chips = .011*sin(5*a+3*b)+.012*cos(9*a-6*b)+.01*sin(17*a+b)
            chips += .006*cos(29*a+7*b)+.005*sin(9*a-27*b)
            px = 576+50*(u/(.83+.17*abs(u))+.054*v+chips)
            py = 54+59*(v/(.78+.22*abs(v))+.58*chips)
            pz = 1+38*(cos(a)*cos(b)+chips)
            key = .48-.31*u-.06*v+2.74*chips
            bowl = 0
            if cos(a)>0:
                dx,dy = (px-556)/29,(py-52+.44*(px-556))/23
                r = (abs(dx)**2.65+abs(dy)**2.65)**(1/2.65)+2.5*chips
                bowl = exp(-(r/.93)**6)
                lip = exp(-((r-1)/.16)**2)
                hollow = exp(-((dx-.41)/.31)**2-((dy+.12)/.65)**2)
                cut = exp(-((dy-.55+.32*dx)/.19)**2)*bowl
                pz += 3.3*lip-14*bowl-5*hollow+1.7*cut
                key += (.07+.23*dy)*lip+(.16+.52*dy-.13*dx)*bowl
                key += .19*cut-.21*hollow
                key -= .23*exp(-((r-.76)/.22)**2)*max(0,-dy)
            key *= 1-.46*exp(-((py-100)/17)**2)
            row.append(((px,py,pz),(px+.33*pz)/125,py/131,
                        scale((48+14*bowl,50+10*bowl,53+3*bowl),key)))
        rows.append(row)
    grid('stone',rows)

    # A narrow ledge across the top of the upper arm and a long, nearly
    # vertical hewn face. The reveal down the inner edge joins the torso.
    layer(2.1)
    rows = []
    for left,right,y,z in [(544,548,108,0),(527,548,114,5),(519,544,120,9),
                           (515,538,126,13),(511,535,133,15),(508,532,146,16),
                           (505,530,162,17),(502,528,180,17),(499,526,193,18),
                           (499,524,207,16),(504,522,216,13)]:
        row = []
        for i in range(25):
            u = i/24
            chip = .82*sin(y*.19+u*6)+.64*cos(y*.048+u*23)
            x = left+(right-left)*u+chip
            py = y-2*u+.52*chip
            pz = z+10*min(1,u*4,(1-u)*3)+chip
            shade = .93-.7*u+.093*chip+.16*sin(12*u+.031*y)
            shade *= 1.06+1.24*exp(-((y-122)/21)**2)
            row.append(((x,py,pz),x/72,py/113,scale((46,49,50),shade)))
        rows.append(row)
    grid('stone',rows)


def boulder(x,y,w,h,z,light,tilt=0,turf=False):
    """Intersect a rounded core with oblique fracture planes and erode the seams."""
    phase = rand(0,tau)
    cuts = []
    for i in range(9):
        angle = phase+i*tau/9
        normal = V((cos(angle),sin(angle),rand(-.35,.63))).normalized()
        cuts.append((normal,rand(.79,.99)))
    cuts.append((V((.16,-.27,.95)).normalized(),.89))
    rows = []
    ns,nt = (27,16) if w>35 else (18,12)
    for j in range(nt+1):
        row = []
        b = pi*(j/nt-.5)
        for i in range(ns+1):
            a = i*tau/ns
            v = V((sin(a)*cos(b),sin(b),cos(a)*cos(b)))
            dot,normal = max(((v.dot(n)/r,n) for n,r in cuts),key=lambda pair:pair[0])
            n = v.lerp(normal,.82*min(1,max(0,(dot-.93)*12)))
            u,vv,d = v
            split = vv+.23*u+.17*d+.08*sin(phase+8*u)
            chip = .029*sin(a*6+phase+b*4)+.021*sin(11*a-b*3+phase)
            k = 1/max(1,dot)+chip*cos(b)-.09*exp(-(split/.094)**2)
            px = x+k*(w*u*cos(tilt)-h*vv*sin(tilt))
            py = y+k*(h*vv*cos(tilt)+w*u*sin(tilt))
            pz = z+k*min(w,h)*.89*d
            moss = max(0,-n.y-.12+.16*sin(px*.36+py*.09))
            shade = .51-.32*n.y-.16*n.x+.17*n.z+2*chip
            shade += .19*exp(-((split+.14)/.088)**2)-.31*exp(-(split/.1)**2)
            shade *= .62+.38*min(1,(1-vv)*1.2)
            c = (48+6*moss,48+6*moss,46-6*moss)
            if turf:
                c = (47+9*moss,51+11*moss,27-9*moss)
            row.append(((px,py,pz),(px+.42*pz)/89,(py-.33*pz)/93,scale(c,light*shade)))
        rows.append(row)
    grid('stone',rows)


def bluff():
    # One sheared outcrop. A weathered seam follows the dipping slate bed.
    rows = []
    for j,(y,z,w,light) in enumerate([(147,-6,19,.52),(161,5,36,.87),(181,18,55,1),
                                      (192,21,63,.73),(199,17,69,.49),(202,21,77,.86),
                                      (210,28,94,.76),(230,23,128,.56),(254,12,169,.38),
                                      (283,-5,197,.33),(307,-9,190,.21)]):
        row = []
        for i in range(51):
            u = i/50
            x = -75+u*(w+75)
            py = y+.42*x+3.3*sin(x*.055+j*.29)-19*u**7+1.46*sin(x*.23+j*.13)
            pz = z+8*sin(3.3*u)+2*sin(.082*x+j*.13)-11*u**6
            shade = .25+.84*min(1,max(0,x/49))+.08*cos(.17*x+j*.52)
            shade += 1.13*exp(-((x-79)/23)**2-((j-5)/.74)**2)+.16*sin(x*.24+j*1.3)
            c = scale((44,43,39),light*shade)
            row.append(((x,py,pz),(x+.14*pz)/123,(py-.34*x)/97,c))
        rows.append(row)
    grid('stone',rows)


def grove():
    guardian()
    layer(5)
    for x,y,w,h in [(8,134,54,46),(-21,178,64,59),(663,174,38,71),(-50,94,35,61)]:
        boulder(x,y,w,h,0,.96)
    for j in range(31):
        x = rand(102,568)
        y = 269+rand(-9,12)-.00049*(x-310)**2
        crag(x,y,rand(13,32),rand(6,14),rand(-11,4),rand(.61,1.11))
    for x,d,s,y,w in [(39,6,1,203,13),(711,5,-1,235,24),
                      (61,3.3,1,233,28),(631,2.3,-1,255,14),(-57,1,1,238,36)]:
        layer(d)
        def bark(p,n):
            band = .52+.66*max(0,n.x*s)+.19*n.z+.09*sin(p.y*.059)
            band += .63*exp(-((p.y-66)/26)**2)*max(0,n.x)
            band += .5*exp(-((p.y-146)/16)**2)+.067*sin(.25*p.y+sin(p.x*.22))
            band += .17*sin(p.x*.58+.91*sin(p.y*.09))+.079*sin(p.x*1.08+.31*sin(p.y*.24))
            band += .13*sin(p.x*.27+.8*cos(p.y*.049))
            if s < 0:
                return scale((38,37,36),band*(1-.52*exp(-((p.y-151)/57)**2)))
            return scale((57,51,39),band*(.72+.35*max(n.x,0)))
        bends = [(0,y+22,1.68),(-3,y-9,1.21),(5,y-45,1.04),(6,147,.98),
                 (4,132,1.02),(0,113,1.07),(-3,85,1.06),(-1,68,1.04),
                 (2,52,.99),(1,36,1.08),(5,22,.94),(4,3,.91),(4,-44,1.2),(0,-150,.53)]
        sweep([(x+dx*s,py,0,w*r) for dx,py,r in bends],bark,'bark',48,.058)
        for sign in [-1,1]:
            sweep([(x,y-55,6,w*.51),(x+sign*w*.73,y-6,10,w*.58),
                   (x+sign*w*1.56,y+16,21,w*.35),(x+sign*w*2.6,y+26,30,1)],
                  bark,'bark',11,.091)
            sweep([(x,-7,0,w*.46),(x+sign*31,-41,1,w*.47),(x+sign*79,-55,0,9),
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
    # Clusters on the shadow side of the trunk and tiny shelf fungi.
    layer(3.3)
    # Split, twisting fibres and ledges on the lit face of the trunk.
    state = rng.getstate()
    for i in range(9):
        x = 38+5.7*i
        points = []
        for j in range(17):
            y = -4+j*12
            px = x+4.2*cos(.039*y)+2.7*sin(.073*y+i*.61)
            z = 31-((x-60)/5.2)**2+.96*sin(j*.93)
            points.append((px,y,z,rand(.81,2.36)))
        sweep(points,scale((42,37,23),.67+.095*i),'bark',6,.13)
    rng.setstate(state)
    for j in range(54):
        x = rand(29,61)
        y = rand(21,107)
        oval((x,y,31-.019*(x-59)**2),(rand(2,8),rand(2,5),2),
             scale((51,54,23),rand(.48,1.39)), 'grass',rand(-.42,.32),.23,sides=8,rings=4)
    for i in range(6):
        oval((80+rand(-4,6),132+5*i,31),(rand(4,10),2.8,5),
             (101,89,64) if i%2 == 0 else (39,33,22),tilt=.27,rough=.13)
    layer(2)
    bluff()
    boulder(3,130,62,40,16,.82,.53)
    for rock in [(212,227,16,25,0,1.21,.19),(332,239,19,12,0,1.17,.45),
                 (344,259,16,8,2,1.37,.24),(453,221,21,31,7,.82,.59),
                 (469,207,23,30,8,.95,.5),(489,199,13,16,14,.67,.24),
                 (518,218,23,27,15,1.44,.14),(503,232,16,17,26,1.02,.47),
                 (490,251,20,11,31,1.36,-.12),(455,251,19,27,19,.74,.43),
                 (632,237,23,39,11,1.55,.55),(638,265,33,18,13,.68,.4)]:
        boulder(*rock)
    # A second unlit lantern sits on the sloping outcrop (Vrqi, 37.54).
    lantern(486,160,14,.96,.48)
    crag(465,212,14,33,24,1.16)
    crag(451,236,22,17,12,.76)
    crag(483,238,15,18,19,.83)
    for x,y in [(132,250),(207,242),(341,245),(439,258),(502,258),(555,249),(598,254)]:
        for j in range(6):
            crag(x+rand(-13,13),y+rand(-9,9),rand(6,14),rand(4,9),17,rand(.58,1.17))
    # Low grass catches the same patch of light as the right clearing.
    layer(1.6)
    for x,y,w,h in [(404,272,32,12),(508,270,30,10),(549,278,44,16)]:
        oval((x,y,0),(w,h,13),(29,32,15),'grass',tilt=-.21,rough=.21,sides=23)
    boulder(418,258,35,11,11,.74,-.21,turf=True)
    boulder(431,250,17,9,19,.8,.14,turf=True)
    layer(-3.6)
    boulder(627,373,85,55,2,.46,-.31)
    boulder(5,347,52,51,4,.72,.09)


# V1 standing contour. Distances in metres from the centre of the active image.
TRACK = [(32,252),(49,255),(92,267),(127,283),(154,292),(358,288),(538,281),(608,270)]


def floor_y(x):
    for (a,b),(c,d) in zip(TRACK,TRACK[1:]):
        if a <= x <= c:
            return b+(x-a)*(d-b)/(c-a)
    return 252 if x < 32 else 270


def ground():
    layer(0, survey=True)
    rows = []
    for j in range(39):
        row = []
        z = (j-16)*9
        for i in range(108):
            x = i*8-100
            waves = sin(x*.064+z*.072)+.49*cos(x*.123-z*.09)+.2*sin(x*.32-z*.31)
            back, front = max(0,-z-12), max(0,z-12)
            hollow = exp(-((x-272)/102)**4)
            y = floor_y(x)+back*(.344*hollow-.025-.006*waves)+front*(.12+.003*waves)
            # Sunlight breaks through the canopy in irregular patches.
            cloud = sin(.037*x+.068*z+.8*waves)+.59*cos(.077*x-.042*z)
            sun = 1.045+.047*waves+.12*exp(-((z-9)/31)**2)
            sun += .097*cloud+.039*max(0,cloud)**2
            sun *= 1-.3*exp(-((x-422)/104)**2)
            sun += .44*exp(-((x-478)/45)**2-((z-29)/19)**2)
            sun += .44*exp(-((x-380)/44)**2-((z+9)/20)**2)
            sun += .52*exp(-((x-519)/31)**2-((z-12)/19)**2)
            sun += .16*exp(-((x-510)/52)**2-((z+17)/31)**2)
            sun += 1.16*exp(-((x-105)/38)**2-((z-8)/23)**2)
            sun += .07*exp(-((x-259)/90)**2-((z-15)/15)**2)
            sun -= .12*exp(-((x-206)/41)**2-((z-39)/19)**2)
            sun += .11*exp(-((x-237)/100)**2-((z-56)/31)**2)
            sun += .19*exp(-((x-349)/75)**2-((z-6)/32)**2)
            sun *= .37+.63*exp(-((x-311)/252)**4)
            sun *= 1-.56*exp(-((x-588)/33)**2-((z-3)/54)**2)
            sun *= 1-.55*min(1,back/52)-.23*min(1,front/62)
            sun *= 1-.64*exp(-((x-274)/73)**2-((z+41)/34)**2)
            sun *= 1-.42*exp(-((x-182)/43)**2-((z+12)/27)**2)
            sun *= 1-.23*exp(-((x-350)/38)**2-((z+8)/19)**2)
            row.append(((x,y,z),(x+2*waves)/174,z/276,scale((56,58,33),sun)))
        rows.append(row)
    grid('grass', rows[::-1])
    for i in range(920):
        x, z = rand(23,632), rand(-22,30)
        y = floor_y(x)+max(0,z-12)*.12
        height, lean = rand(.17,.71),rand(-1.3,1.3)
        blade_light = .37+.63*exp(-((x-311)/252)**4)
        blade_light += .44*exp(-((x-515)/35)**2)+.44*exp(-((x-102)/34)**2)
        col = scale((57,60,31),rand(.86,1.16)*blade_light)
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
