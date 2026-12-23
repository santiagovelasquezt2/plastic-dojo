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
    bark = 119+14*noise(13, 4)+15*noise(102, 69)+18*grooves
    bark += -18*np.maximum(0, grooves-.65)+13*np.maximum(0, np.roll(grooves, 4, 1)-.53)
    patina('bark', bark, (12, 25, -6), moss)
    grain = noise(21)+.35*noise(70)
    cracks = np.exp(-abs(grain+.18*noise(143))*5)
    stone = 126+10*noise(6)+8*grain+18*noise(89)+19*noise(370)
    stone += 11*np.roll(cracks, 4, 0)-19*cracks
    patina('stone', stone, (7, 13, -7), moss)
    pits = noise(35)+.65*noise(83)+.6*noise(250)
    metal = 129+12*noise(7)+13*pits-36*np.maximum(0, pits-.95)
    patina('bronze', metal, (-31, -11, 11), np.clip(noise(13)-.41, 0, 1))
    tuft = noise(63, 39)+.63*noise(110, 93)
    fields = 126+6*noise(5)+7*noise(27)+7*tuft+12*noise(294, 153)
    patina('grass', fields, (6, 9, -8), noise(8))
    # Cool upper sky, streaks of high cloud and an ivory opening in the saddle.
    u, v = 1280*x-320, 760*y-360
    wisp = noise(10, 27)+.55*noise(21, 70)+.22*noise(52, 173)
    wisp = wisp[((y+.015*np.sin(8*x)+.005*noise(9))*size).astype(int) % size, np.arange(size)]
    cloud = 5.8*np.maximum(0, wisp-.13)+2*noise(51, 32)
    v += 2*noise(11, 8)
    stops = [-360, -80, 0, 40, 86, 109, 129, 151, 217, 400]
    rgb = [(55,128,203),(137,194,249),(194,241,255),(137,205,255),(121,195,255),
           (155,220,255),(209,246,253),(255,255,210),(231,206,126),(150,162,92)]
    sky = np.stack([np.interp(v, stops, channel) for channel in zip(*rgb)], 2)
    blue = np.clip((125-u)/97,0,1)*np.exp(-((v-32)/87)**2)
    valley = np.exp(-((u-349)/74)**2-((v-142)/16)**2)
    sky -= blue[:,:,None]*(19,13,0)
    sky += cloud[:,:,None]*(1,.73,.34)+valley[:,:,None]*(22,15,-9)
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
                haze = .024 + .43*glow
                air = (241,246,209)
                if depth == 7:
                    haze = .012+.13*glow+.57*exp(-((x-349)/20)**2-((y-153)/8)**2)
                    air = (197,211,219)
                elif depth == 19:
                    haze = .078+.13*glow
                    air = (167,179,209)
                elif depth in (10,11) and y > 124:
                    haze += .3*min(1,(y-124)/80)
                    air = (98,98,78)
                c = tuple(a+(b-a)*haze for a,b in zip(c,air))
            response = .43 if mat == 'grass' and panel else 1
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


def oval(center, radii, c, mat='stone', tilt=0, rough=0, sides=12, rings=7, grain_scale=None):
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
            if grain_scale:
                uv = ((p.x+.41*p.z)/grain_scale,(p.y-.28*p.z)/grain_scale)
            row.append((p, *uv, scale(paint(c, p, n), k), n))
        rows.append(row)
    grid(mat, rows)


def horizon():
    layer(38)
    grid('sky', [[((x,y,0),i,j,(128,128,128)) for i,x in enumerate((-320,960))]
                 for j,y in enumerate((-360,400))])

    # At the crest only the cap of the second pavilion clears the hill.
    layer(19)
    sweep([(444,69,0,.25),(444,74,0,1.8),(444,82,0,3)], (54,43,39))
    for level in range(3):
        y = 85+16*level
        w = 18+5*level
        roof(444,y,w,10,-1.7,far=True)
        sweep([(444,y-9,-4,12+level),(444,y+1,-4,14+level),
               (444,y+17,-4,15+level)], (85,53,47),sides=10)
    roof(390,126,10,8,-1.5,far=True)
    sweep([(390,123,-2,5.4),(389,140,-2,7.6)],(69,48,37),sides=8)

    # Traverse the overlapping ridges separately so a pan opens the valley.
    for dist,profile in [
            (16,[(-120,179),(69,119),(211,115),(260,126),(308,138),
                 (346,151),(392,168),(580,206),(800,244)]),
            (14,[(-120,300),(228,217),(312,175),(355,159),(378,137),
                 (417,131),(442,123),(465,124),(511,133),(608,155),(800,193)])]:
        layer(dist)
        rows = []
        xx = np.arange(-120,805,5)
        crest = np.interp(xx,*zip(*profile))
        for j in range(19):
            row = []
            for x,y0 in zip(xx,crest):
                y = y0+.78*sin(x*.09)+j*7
                value = 1-.026*j+.042*sin(.048*x+j*.4)
                value += .16*exp(-((x-412)/18)**2-((y-134)/10)**2)
                value += .23*exp(-((x-453)/37)**2-((y-173)/9)**2)
                value -= .39*min(1,max(0,(y-177)/48))
                value -= .21*exp(-((x-384)/37)**2-((y-167)/23)**2)
                value += .46*exp(-((x-455)/8)**2-((y-179)/4)**2)
                row.append(((x,y,8*sin(x*.021)-j),x/84,y/62,scale((118,123,63),value)))
            rows.append(row)
        grid('grass',rows)


def roof(cx, y, w, h, tilt, far=False):
    # Ridge, pitched tile field, thin returning lip and shaded soffit.
    tile = (63,49,47) if far else (67,62,54)
    ridge = .48 if far else .59
    rows = []
    for v,drop,k in [(0,0,.84),(.1,0,1.1),(.23,0,.93),(.65,0,1),(.92,0,.94),
                     (1,0,.79),(1,.09,.51),(.86,.18,.33),(.51,.22,.29)]:
        row = []
        for i in range(33):
            t = (i-16)/16
            s = ridge+(1-ridge)*(v if far else v**2.4)
            lip = abs(t)**8*(.12+.23*v**3)
            py = y+h*(drop-(1-v)**(1.48 if far else 1.32)-lip)+tilt*t*s
            z = w*(.72*v-.14*abs(t))
            row.append(((cx+t*w*s,py,z),i/30,v*.4,scale(tile,k*(1+.068*cos(i*pi)))))
        rows.append(row)
    grid('stone',rows)
    if not far:
        sweep([(cx+t*w*.62,y-h*(1.01+.15*t**8)+tilt*t*.62,0,1.15)
               for t in [-1,-.9,-.6,0,.6,.9,1]],tile,sides=6)
        for side in (-1,1):
            sweep([(cx+side*w*t,y+side*tilt-h*rise,w*.58,r)
                   for t,rise,r in [(.77,.06,2.1),(.99,.21,1.85),
                                    (1.1,.36,1.31),(1.15,.53,.37)]],tile,sides=7)


def hillside():
    layer(11)
    for x,y,w,h,t in [(114,115,43,30,-9),(177,76,39,24,0),(241,116,37,26,4)]:
        # A narrow slot of daylight separates each wing from the gatehouse.
        grid('stone',[[((x+u*w,py+t*u,z),u,py/91,scale((35,27,20),light))
                       for u in [-.91,-.65,0,.65,.91]]
                      for py,z,light in [(y-h*.5,-2,1),(y+3,12,.58),
                                          (y+21,11,.95),(y+59,10,.6)]])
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
    layer(10)
    rows = []
    # Soft turf over shallow worn steps with irregular, feathered margins.
    for j in range(18):
        for step,light in [(0,.94),(.66,1.04),(.98,.88)]:
            t = (j+step)/18
            width = 13+20*t**1.22
            row = []
            for i in range(21):
                u = i/10-1
                y = 108+121*t+1.8*u*sin(j*.9)
                x = 177+7*sin(t*3)+u*(width+2*sin(j*.82+u))
                value = (.44+.63*t+.097*sin(j*1.42)+.047*cos(j*.91+u*3))
                c = scale((97,100,54),light*value*(1-.4*u**4))
                row.append(((x,y,29+18*t+step),u*.74,t*2,c))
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
            light += 1.43*exp(-((x-416)/31)**2-((y-242+.19*(x-410))/7)**2)
            row.append(((x,y,z),x/123,y/74,scale((39,40,23),light)))
        rows.append(row)
    grid('grass',rows)
    # Mortised torii. The post ends disappear into the shadow of the bank.
    layer(7)
    for x,lean in [(355,-1.2),(398,1.1)]:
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
        return .23 if y > 106 else .09
    if y < 195:
        return .4 if z > 20 else .18
    if y < 232:
        return .16
    if y < 282:
        return .11
    return .34*exp(-((x-287)/28)**4)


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
            for i in range(41):
                t = i/40
                dx,dz = w*(u+(a-u)*t),.76*w*(v+(b-v)*t)
                py = y-.075*dx+1.9*(dz/w-.7)+.7
                nick = .18*sin(2.3*dx+.71*j)+.11*cos(1.3*dx-j)
                p = V((x+dx,py+nick,dz))
                n = V((v-b, -.42 if j in (6,9,11) else .05, a-u)).normalized()
                rub = exp(-((dx-13)/24)**4)
                gleam = .115+1.01*rub if edge == 2 else .37
                if j < 6:
                    gleam *= .56
                elif j in (9,10):
                    gleam *= .93+.34*cos(5.5*dx+j)
                color = scale((187,173,79),.034+k*gleam*(1+.57*nick))
                row.append((p,dx/43,y/56,color,n))
            rows.append(row)
        grid('bronze',rows)
    for dx in (-24,33):
        cast([(x+dx,290-.07*dx,34,3.4),(x+dx,294-.07*dx,35,4),
              (x+dx,298-.07*dx,35,2.4)],(81,73,36),sides=6)
    # Embossed medallions on the splayed neck catch three separated glints.
    def emboss(p,n):
        light = max(0,n.dot(V((.31,-.28,.91))))
        return scale((154,144,84),.08+.93*light**8)

    for dx in (-21,2,23):
        bead((x+dx,274-.07*dx,28.1),(6.7,6,2.45),.023*dx,emboss)


def lotus(x):
    # Narrow rolled lips above the shaded returns. The middle row is
    # staggered halfway around a petal. The last row tucks under the seat.
    for j,radius in enumerate((49,52,51)):
        for i in range(-4,5):
            a = (i-.5*(j%2))*.414+.019*sin(5*i+3*j)
            py = 237+j*8.1+1.02*sin(2.4*i+j)
            rows = []
            for v,width,rise,ny in [(-5,.46,-3,-.28),(-3,.91,1,-.88),
                                     (-2.25,1,3,-.68),(-1.25,1,3.5,-.22),
                                     (1,.92,3,.32),(3,.69,1.6,.77),(6,.07,0,.95)]:
                row = []
                for k in range(15):
                    u = k/7-1
                    angle = a+u*width*.24
                    r = radius+rise-3*u*u+.4*u
                    y = py+v+1.58*u*u-.16*cos(5*u)+.54*u*sin(3*i+j)
                    p = V((x+r*sin(angle),y,.77*r*cos(angle)))
                    lateral = angle+.61*u
                    nz = sqrt(1-ny*ny)
                    n = V((sin(lateral)*nz,ny,cos(lateral)*nz))
                    shine = exp(-((v+2.1)/.86)**2-((u+.23*sin(a))/.57)**4)
                    shine *= (.84+.37*cos(i*4+j))*max(.26,cos(a))
                    c = scale((179,158,105),.049+.096*max(0,-ny)+shine)
                    row.append((p,(u+1)*.28,v*.06,c,n))
                rows.append(row)
            grid('bronze',rows)


def knees(x):
    # A continuous apron of cloth. Three oblique pleats turn around each
    # shin, converging below the hands. A looser edge hangs over the lotus.
    rows = []
    for j in range(39):
        t = j/38
        row = []
        for i in range(81):
            u = i/40-1
            q = abs(u)
            dx = u*(52+3*sin(pi*t)-7*(1-t)**6-3*t**6)
            top = 195+6*exp(-(q/.4)**2)+6*q**6-2*u+1.4*sin(7*u)
            bottom = 229+7*exp(-((q-.52)/.31)**2)-1.1*u
            y = top+(bottom-top)*t
            crease = y+12*q-1.8*sin(4*q)-1.7*u
            line = .72*cos(.84*crease)+.28*cos(1.56*crease)
            bulge = sin(pi*t)**.54*sqrt(max(0,1-q**6))
            knee = exp(-((q-.62)/.32)**2)
            hem = exp(-((t-.87)/.115)**2)
            z = 6+bulge*(23+4*knee+1.05*line)+hem*12+8*t
            p = V((x+dx,y,z))
            n = V((u**3,.48*sin(.84*crease)+1.6*t-.8,bulge+.1)).normalized()
            lit = .1+.089*q+.43*knee*exp(-((t-.24)/.21)**2)
            lit += (.205*line+.057*sin(1.34*crease))*knee
            lit += hem*(.18+.27*knee+.25*cos(47*t))
            c = scale((139,123,72),max(.065,lit))
            row.append((p,u*.79,t*.66,c,n))
        rows.append(row)
    grid('bronze',rows)
    bead((x,211,0),(50,20,17),color=(29,23,13),sides=30)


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
            u = q+19*t*t+2.6*sin(4*t+.08*dx)
            groove = exp(-((u-18)/7)**2)
            wrinkle = .72*cos(.91*u)+.28*sin(1.75*u+.3*y)
            sash = exp(-((y-170+.012*dx*dx)/3.3)**2)
            z = (10+9*sin(pi*t)**.65)*cos(a)
            z += front*(groove*(2.7+1.4*wrinkle)+1.9*sash)
            p = V((x+dx,y,z))
            n = V((sin(a)+.37*groove*sin(.91*u),.29*(2*t-1),cos(a))).normalized()
            light = exp(-((y-158)/22)**4-((dx-1)/16)**2)
            glow = .18+.565*light+.43*sash+.12*sin(a)+groove*(.06+.23*wrinkle)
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
                r = 1+.075*crease
                p = V((cx+w*sin(a)*r,cy+.54*crease,z+d*cos(a)*r))
                na = a-.24*cos(angle)
                n = V((sin(na),-.21*cos(side+.66*j)+.18*crease,cos(na))).normalized()
                bounce = exp(-((cy-161)/25)**2)*(.46+.25*side)
                c = scale(bronze(p,n),.29+bounce+.16*crease)
                if side > 0:
                    # Broad reflected sky from the opening on the right.
                    fill = exp(-((p.x-297)/9)**2-((cy-164)/27)**2)*max(0,n.z)
                    c = tuple(q+fill*f for q,f in zip(c,(62,63,53)))
                row.append((p,i/40,j/13,c,n))
            rows.append(row)
        grid('bronze',rows)

    for side in (-1,1):
        sleeve([(x+side*u,y,z,w,d) for u,y,z,w,d in [
            (16,136,0,3,3),(21,139,1,7,8),(24,144,1,9,12),
            (26,153,2,10,14),(28,165,3,11,15),(29,175,6,11,16),
            (28,185,8,11,14),(22,193,9,8,10),(19,196,8,4,4)]],side)
    # Raised palm, cuff and individually curled fingers.
    sleeve([(242,154,21,5,4),(241,159,21,7,6),(239,166,20,8,8),
            (238,175,19,9,10),(238,185,17,10,11),(241,191,14,9,9),
            (245,196,11,7,8),(251,198,10,3,5)],-1)
    cast([(241,165,22,5),(242,158,24,4.1),(243,150,25,3.8)],flatten=.74)

    def palm(p,n):
        wear = exp(-((p.x-245)/3.1)**2-((p.y-150)/4)**2)
        return scale(bronze(p,n),1.32+1.07*wear+.45*max(0,n.x))

    bead((243,149,25),(5.4,6.9,3.25),-.16,palm)
    for j in range(4):
        u = 239.4+j*2.1
        v = (141,138.5,138,139)[j]
        lean = .43*(j-1.7)
        cast([(u,149,26,1.13),(u+lean,143,27,1.02),(u+lean-.31,v+1,27,1.1),
              (u+lean+.15,v,28,.94),(u+lean+.77,v+.63,28.6,.23)],palm,sides=10)
    cast([(245,153,26,2),(247,149,28,1.59),(249,146,28,1.18),
          (248,144,29,.81),(247,143,29,.3)],palm)
    # A fine turned hem delineates the dark cuff in the closer fight view.
    cast([(248,163,28,.18),(251,176,30,.74),(256,191,30,.9),
          (261,198,31,1),(268,199,31,.86),(273,197,31,.14)],(114,101,75))
    sleeve([(299,166,12,7,8),(299,174,14,10,10),(295,181,16,12,11),
            (290,188,17,12,10),(284,193,17,10,9),(281,196,14,4,5)],1)
    bead((278,181,25),(10,5.3,5),-.17)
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
            cheek = exp(-((abs(dx)-5)/3.8)**2-((y-124)/3)**2)
            p = V((x+dx,y,3+w*cos(a)+(1.7*cheek-1.48*socket)*front))
            n = V((sin(a),.12+.52*max(0,(y-128)/12),cos(a))).normalized()
            shine = exp(-((y-112)/3.2)**2-((dx-1)/3.83)**2)+.61*cheek
            glow = .1+.47*front+.21*sin(a)+.87*shine-.23*socket
            c = scale((164,151,103),glow*(1-.5*max(0,(y-131)/8)))
            row.append((p,k/47,j/50,c,n))
        rows.append(row)
    grid('bronze',rows)
    # Stepped fillet and low knot, with curls clustered behind the brow.
    cast([(x,94,0,1),(x,95,0,4),(x,98,0,5),(x,100,0,8),
          (x,103,0,11),(x,107,0,12)],(77,72,48),sides=24)
    cast([(x,105,1,11),(x,106,1.8,13),(x,108,1.8,13),(x,109,1,11.8)],(106,94,62),sides=32)
    for j in range(2):
        for i in range(11):
            a = (i-5+.4*(j%2))*.29
            bead((x+(11-j)*sin(a),104-j*2.6,2+(9-j)*cos(a)),
                 (1.49,1.36,1.28),color=(106,97,66),sides=8)
    for sign in [-1,1]:
        bead((x+sign*12.1,122,3),(1.85,6.4,1.7),.14*sign)
        for y,color in [(116,bronze),(120,(33,27,13))]:
            cast([(x+sign*u,y+v,z,.71) for u,v,z in
                  [(1,.35,14.6),(3,-.27,15.3),(5,-.42,14.8),(9,.7,11.6)]],color,sides=8)
        bead((x+sign*1.6,125,14),(1.14,.86,1))
    cast([(x,116,14,.94),(x,121,15.1,1.39),(x,125,16,1.65),(x,126,14,.51)],(142,127,84))
    bead((x,128,13.5),(3.4,.72,1.14),color=(52,37,16))
    bead((x,130,13),(2.85,.79,1.1))
    bead((x,134,11),(3.7,1.97,1.92))
    bead((x,113,14.5),(.88,.88,.82))


def statue():
    layer(2.55)
    plinth(272)
    lotus(272)
    knees(270)
    mantle(270)
    head(270)


def flower(x,y,z,size):
    sweep([(x-3,y+size*2,z-4,1),(x,y,z-2,.7)],(44,52,19),'grass',6)
    # Overlapping cupped whorls close around a subdued russet heart.
    for ring, count in enumerate((17,12,8)):
        for j in range(count):
            a = (j+rand(-.12,.12))*tau/count+ring*.66
            r = size*rand(.92,1.05)*(1-.24*ring)
            p = (x+r*.56*cos(a),y+r*.51*sin(a),z+ring*1.45+rand(-.36,.36))
            color = scale((159,95,96),rand(.83,1.12)*(.72 if x>320 else 1))
            color = scale(color,.87-.2*sin(a)+.07*ring)
            oval(p,(r*.55,r*.34,1.5),color,'grass',a+rand(-.23,.15),sides=8,rings=4)
    oval((x,y,z+4),(size*.24,size*.21,1.4),(108,50,40),'grass')


def garden():
    layer(1.25)
    for x,y,w,h in [(169,278,18,8),(192,283,17,9),(216,288,12,6),
                    (331,282,18,9),(355,285,16,6)]:
        crag(x,y,w,h,0,.69)
    # Unlit stone lantern between the daisies, visible edge-on in V3.
    sweep([(206,256,3,.4),(206,257,3,2),(206,264,3,8.7),
           (206,265,3,8.7),(206,266,3,5),(206,281,3,5)],
          (89,81,93),sides=6)
    for x,y,z,r in [(185,263,4,13.7),(211,283,11,8.7),(348,276,10,10.4)]:
        flower(x,y,z,r)
    layer(-4.1)
    flower(36,326,11,9.2)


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
    def carve(profile, arch=False):
        rows = []
        for j,(cx,y,z,w,d) in enumerate(profile):
            row = []
            for i in range(65):
                a = i*tau/64
                u,v = sin(a),cos(a)
                ridge = .015*sin(6*a+y*.026)+.012*cos(11*a+y*.045)
                px = cx+w*u*(1+ridge)
                py = y+ridge*35
                pz = z+d*v*(1+ridge)
                if arch:
                    py -= 32*exp(-((px-575)/23)**2)*(j/(len(profile)-1))**3
                light = .34+.39*max(0,-u+.25*v)+.041*sin(a*11+y*.029)+ridge
                if arch:
                    light += .16*exp(-((py-134)/16)**2)
                    light *= 1-.44*exp(-((py-112)/12)**2)
                else:
                    light *= .71
                row.append(((px,py,pz), (px+.72*pz)/82,py/96,
                            scale((40,41,37),light)))
            rows.append(row)
        grid('stone',rows)

    layer(4.6)
    oval((569,226,-9),(43,42,21),(39,43,23),'grass',rough=.06,sides=22)
    oval((571,225,19),(25,18,13),(45,49,28),'grass',tilt=-.3,rough=.07,sides=24)
    boulder(571,242,37,16,29,.5,-.14)
    layer(3.7)
    for x in (533,608):
        carve([(x,178,0,19,16),(x,200,2,21,19),(x,219,3,18,18),
               (x-3,235,5,23,22),(x-6,258,7,26,23)])
    carve([(592,92,0,37,18),(585,109,0,39,25),(575,118,0,47,31),
           (568,135,0,52,35),(567,159,0,53,36),(566,186,0,53,34),
           (566,203,0,51,32),(566,227,0,51,30),(566,240,0,47,27)],arch=True)

    # Deep, off-axis dished face with reflected light along its lower lip.
    rows = []
    for j in range(61):
        b = pi*(j/60-.5)
        row = []
        for i in range(81):
            a = tau*i/80
            u,v = sin(a)*cos(b),sin(b)
            k = .012*sin(5*a+3*b)+.015*cos(9*a-6*b)+.009*sin(17*a+b)
            px = 576+50*(u/(.79+.21*abs(u))+.06*v+k)
            py = 54+59*(v/(.88+.12*abs(v))+.35*k)
            pz = 1+38*(cos(a)*cos(b)+k)
            key = .43-.32*u-.14*v+1.51*k
            bowl = 0
            if cos(a)>0:
                dx,dy = (px-557)/30,(py-54+.41*(px-557))/25
                r = sqrt(dx*dx+dy*dy)+k
                bowl = exp(-(r/.86)**4)
                lip = exp(-((r-1)/.17)**2)
                pz += 2.8*lip-13*bowl
                key += (.2+.34*dy)*lip+(.28+.77*dy-.12*dx)*bowl
                key -= .12*exp(-((r-.7)/.25)**2)*max(0,-dy)
            key *= 1-.4*exp(-((py-100)/20)**2)
            row.append(((px,py,pz),(px+.37*pz)/93,py/93,
                        scale((48+14*bowl,51+12*bowl,52+6*bowl),key)))
        rows.append(row)
    grid('stone',rows)
    layer(2.1)
    def arm(p,n):
        band = .45-.26*n.x-.19*n.y+.04*sin(p.x*.69+p.y*.14)
        return scale((43,46,45),band*(.96+1.62*exp(-((p.y-123)/23)**2)))
    sweep([(552,110,1,4),(536,121,6,11),(526,131,10,14),
           (521,143,12,15),(517,159,13,14),(514,176,14,14),
           (511,195,16,13),(510,209,16,12),(512,218,16,6),
           (515,220,16,1)],arm,'stone',32,.021)


def boulder(x,y,w,h,z,light,tilt=0):
    def granite(p,n):
        moss = max(0,-n.y-.35+.09*sin(p.x*.32))
        shade = .53-.29*n.y-.18*n.x+.18*n.z+.06*sin(p.x*.24+p.y*.09)
        return scale((47+4*moss,46+7*moss,43-10*moss),light*shade)
    oval((x,y,z),(w,h,min(w,h)*.78),granite,tilt=tilt,rough=.051,sides=24,rings=14,grain_scale=62)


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
            py = y+.42*x+2.4*sin(x*.055+j*.29)-19*u**7
            pz = z+8*sin(3.3*u)+2*sin(.082*x+j*.13)-11*u**6
            shade = .28+.98*min(1,max(0,x/49))+.08*cos(.17*x+j*.52)
            shade += .65*exp(-((x-83)/23)**2-((j-5)/.8)**2)
            c = scale((42,42,41),light*shade)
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
            band += .46*exp(-((p.y-66)/26)**2)*max(0,n.x)
            band += .7*exp(-((p.y-146)/16)**2)+.067*sin(.25*p.y+sin(p.x*.22))
            band += .12*sin(p.x*.6+.51*sin(p.y*.09))
            if s < 0:
                return scale((42,41,39),band)
            return scale((62,56,42),band*(.79+.38*max(n.x,0)))
        bends = [(0,y+22,1.68),(-3,y-9,1.21),(5,y-45,1.04),(6,147,.98),
                 (4,132,1.02),(0,113,1.07),(-2,85,1.05),(-2,67,1.09),
                 (0,45,1.05),(3,3,.99),(4,-44,1.2),(0,-150,.53)]
        sweep([(x+dx*s,py,0,w*r) for dx,py,r in bends],bark,'bark',44,.037)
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
    for j in range(54):
        x = rand(29,64)
        y = rand(21,107)
        oval((x,y,31-.019*(x-59)**2),(rand(2,8),rand(2,5),2),
             scale((51,54,23),rand(.48,1.39)), 'grass',rand(-.42,.32),.23,sides=8,rings=4)
    for i in range(6):
        oval((80+rand(-4,6),132+5*i,26),(rand(4,10),2.8,5),
             (62,55,34),tilt=.27,rough=.13)
    layer(2)
    bluff()
    boulder(3,127,58,41,16,.82,.42)
    for rock in [(212,227,14,24,0,1.26,.2),(326,240,21,14,0,1.55,.4),
                 (341,263,20,9,2,1.36,.31),(455,218,20,32,7,.91,.62),
                 (468,207,19,30,8,.95,.48),(486,201,12,14,14,.63,.24),
                 (517,214,24,21,15,1.31,.12),(496,229,19,18,28,1.19,.43),
                 (492,251,23,12,31,1.32,-.26),(462,258,17,22,19,.75,.6),
                 (628,235,17,38,11,1.57,.51),(638,265,33,18,13,.62,.4)]:
        boulder(*rock)
    # Thin angular silhouette seen above the slanted crag in V1 and V3.
    sweep([(485,158,9,.7),(484,162,10,4.3),(486,169,11,7),
           (485,177,11,5.8),(487,189,11,7),(483,208,11,10)],
          (28,30,21),'stone',sides=7,rough=.12)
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
    layer(-3.6)
    boulder(620,369,81,53,2,.4,-.31)
    boulder(8,343,51,54,4,.81,.09)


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
            sun = 1.024+.035*waves+.12*exp(-((z-9)/31)**2)
            sun += .081*cloud+.036*max(0,cloud)**2
            sun *= 1-.3*exp(-((x-422)/104)**2)
            sun += .44*exp(-((x-478)/45)**2-((z-29)/19)**2)
            sun += .5*exp(-((x-380)/44)**2-((z+9)/20)**2)
            sun += 1.0*exp(-((x-516)/31)**2-((z+1)/21)**2)
            sun += .16*exp(-((x-510)/52)**2-((z+17)/31)**2)
            sun += 1.01*exp(-((x-106)/34)**2-((z-7)/16)**2)
            sun += .11*exp(-((x-237)/100)**2-((z-56)/31)**2)
            sun += .19*exp(-((x-349)/75)**2-((z-6)/32)**2)
            sun *= .43+.57*exp(-((x-311)/252)**4)
            sun *= 1-.69*exp(-((x-584)/33)**2-((z-3)/54)**2)
            sun *= 1-.55*min(1,back/52)-.23*min(1,front/62)
            sun *= 1-.64*exp(-((x-274)/73)**2-((z+41)/34)**2)
            sun *= 1-.42*exp(-((x-182)/43)**2-((z+12)/27)**2)
            sun *= 1-.23*exp(-((x-350)/38)**2-((z+8)/19)**2)
            row.append(((x,y,z),(x+2*waves)/134,z/217,scale((56,58,33),sun)))
        rows.append(row)
    grid('grass', rows[::-1])
    for i in range(1950):
        x, z = rand(23,632), rand(-22,30)
        y = floor_y(x)+max(0,z-12)*.12
        height, lean = rand(.25,1.36),rand(-2,2)
        col = scale((57,60,29),rand(.62,1.38))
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
