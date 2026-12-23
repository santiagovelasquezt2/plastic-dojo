"""Build Lion Temple from the L1/L4 measurements, without reading images.

/workspace/plastic-dojo-rebuild/with_render_slot.sh blender -b -t 4 --python-exit-code 1 -P game/tools/blender/build_stage_lion.py
"""
from collections import defaultdict
from math import cos, sin, tau, pi, exp, radians, tan
from pathlib import Path
from random import Random

import bpy
import bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parents[2] / "assets/stages/lion_temple"
MAPS = OUT / "textures"
MAPS.mkdir(exist_ok=True, parents=True)
rng = Random(65)
rand = rng.uniform
H = 46.25
FOCAL = 180 / tan(radians(17.5))
batches = defaultdict(lambda: ([], [], [], []))


def textures():
    rng = np.random.default_rng(315)
    size = 512
    y, x = np.mgrid[:size, :size] / size

    def noise(w, h=None):
        h = h or w
        tile = rng.standard_normal((h, w)).astype('f')
        return np.array(Image.fromarray(np.tile(tile, (3, 3))).resize(
            (size, size), Image.Resampling.BICUBIC, box=(w, h, 2*w, 2*h)))

    def save(name, values):
        Image.fromarray(np.clip(values, 0, 255).astype('uint8')).save(MAPS / (name+'.png'))

    # Tiling limestone and darker, smoother carved stone. Relief in the
    # pores has a light north rim and an ochre deposit in the recess.
    pits = np.maximum(0, noise(105)-1.03)
    dust = noise(13)
    stain = 12*noise(5)+7*dust+9*noise(35)+7*noise(160)+6*noise(318)
    stone = 128+.87*stain-53*pits+32*np.roll(pits, -2, axis=0)
    # Fissures with a sunlit lip, warped so seams do not repeat in rows.
    rock = noise(6)+.14*noise(32)+.032*noise(92)
    cuts = np.exp(-260*rock**2)*np.clip(dust+.55,0,1)
    stone += 26*np.roll(cuts, -3, axis=0)-52*cuts
    # Raking sunlight catches the high side of small changes in stone relief.
    relief = np.roll(stain,-1,axis=0)-np.roll(stain,1,axis=0)
    stone += np.clip(.85*relief,-14,21)
    save('stone', np.stack((stone, stone-3*dust, stone-7*dust), 2))
    patina = .76*stain+10*noise(18,49)-38*pits-41*cuts
    save('carving', np.stack((128+patina-4*dust,128+patina,128+patina+4*dust),2))
    save('metal', 128+9*noise(8)+17*noise(65, 57)+9*noise(425)-38*pits+29*np.roll(pits,3,axis=0))
    # Amber sky and centre light behind the pagoda. UV range extends well
    # beyond L1 for the lateral camera positions.
    u, v = x*1240-300, y*760-250
    clouds = 3*noise(13, 6)+1.4*noise(38, 15)+noise(90, 60)
    glow = np.exp(-((u-325)/114)**2-((v-121)/76)**2)
    gradient = [np.interp(v, [-250, 0, 92, 205, 510], channel)
                for channel in ((173,251,241,172,98), (87,191,160,110,68), (48,134,107,69,58))]
    # Scattered light on the open eastern horizon.
    amber = np.exp(-((u-520)/102)**2-((v-21)/96)**2)
    glow += .81*np.exp(-((u-352)/73)**2-((v-111)/47)**2)
    glow += .33*np.exp(-((u-322)/68)**2-((v-32)/69)**2)
    save('sky', np.stack([a+clouds+b*glow+c*amber
                          for a,b,c in zip(gradient, (31,65,34), (0,26,21))], 2))


def tint(c, k):
    return tuple(min(255, max(0, v*k)) for v in c)


def layer(z, group='stone', reflect=False, shift=0):
    """Local drawing units are pixels on a plane projected at depth z."""
    global base, unit, batch, mirror, offset
    base, unit, batch, mirror, offset = z, 1-z/FOCAL, group, reflect, shift


def grid(rows):
    verts, uvs, colors, faces = batches[batch]
    width = len(rows[0])
    for j, row in enumerate(rows):
        for i, (p, uv, c) in enumerate(row):
            x, y, z = p
            x = (640-x if mirror else x)+offset
            # Carvings are laid out in projected L1 coordinates. Undo the
            # perspective divide and map the grain across their intersecting parts.
            if batch in ('guards','lions'):
                uv = ((x-.38*z)/122, (y+.24*z)/122)
                x = 320+(x-320)*(1-z/FOCAL)
                y = 180+(y-180)*(1-z/FOCAL)
            k = len(verts)
            # Blender +Z is up. The pendulum has its own local pivot.
            if batch == 'pendulum':
                pos = (x-301, -z, 188-y)
            else:
                pos = (7+(x-320)*unit, -base-z*unit, 149+(180-y)*unit)
            verts.append(tuple(v/H for v in pos))
            uvs.append((uv[0], 1-uv[1]))
            colors.append((*c, 255))
            if i and j:
                face = (k-width-1, k-width, k, k-1)
                faces.append(face[::-1] if mirror else face)


def paint(color, p, normal):
    if callable(color):
        return color(p, normal)
    x, y, z = normal
    key = max(0, .61*x-.74*y+.28*z)
    glint = max(0, .42*x-.6*y+.68*z)**15
    return tint(color, .54+.24*z+.58*key+.34*glint)


def oval(p, r, c, angle=0, sides=14, rings=8, chisel=0):
    rows = []
    a, b = cos(angle), sin(angle)
    for j in range(rings+1):
        v = pi*(j/rings-.5)
        row = []
        for i in range(sides+1):
            u = tau*i/sides
            nx, ny, nz = cos(v)*sin(u), sin(v), cos(v)*cos(u)
            f = 1+chisel*cos(v)*(sin(5*u+3*v)+.5*cos(7*u-2*v))
            dx, dy = nx*r[0]*f, ny*r[1]*f
            point = (p[0]+a*dx-b*dy, p[1]+b*dx+a*dy, p[2]+nz*r[2]*f)
            n = (a*nx-b*ny, b*nx+a*ny, nz)
            uv = (i/sides, j/rings)
            row.append((point, uv, tint(paint(c, point, n), f)))
        rows.append(row)
    grid(rows)


def tube(path, c, flat=1, sides=10):
    """Path entries are x, down, toward camera, radius."""
    rows = []
    path = [Vector(a) for a in path]
    for j, p in enumerate(path):
        prev, nex = path[max(j-1, 0)], path[min(j+1, len(path)-1)]
        axis = (nex.xyz-prev.xyz).normalized()
        across = Vector((axis.y, -axis.x, 0)).normalized()
        front = across.cross(axis)
        row = []
        for i in range(sides+1):
            a = tau*i/sides
            n = across*sin(a)+front*cos(a)
            point = p.xyz+p.w*(across*sin(a)+flat*front*cos(a))
            row.append((point, (i/sides, j/len(path)), paint(c, point, n)))
        rows.append(row)
    grid(rows)


def intaglio(u,v,key):
    """Depth of a worn diagonal blossom or a pair of coiled leaves.
    Coordinates run from -1 to 1 across the flat part of the stone."""
    u += .035*sin(13*v+key)+.016*sin(22*u+v*11)
    v += .04*sin(9*u+key)
    if key == 2:
        u = abs(u)-.46
        r = ((u/.26)**2+((v-.08)/.47)**2)**.5
        return max(exp(-12*(r-.82)**2),exp(-55*(u+.11*v)**2-7*(v+.18)**2),
                   exp(-60*(v-.36+u*.34)**2-12*(u-.19)**2))
    z = exp(-65*(v-u*.71)**2-1.42*u*u)
    for x,y,w,h,a in [(-.49,.21,.17,.23,-.4),(-.26,.42,.21,.18,-.3),
                      (.03,-.35,.18,.41,.45),(.36,-.2,.29,.16,-.5),
                      (.57,.09,.18,.12,-.3),(-.32,-.51,.21,.12,.38),
                      (.09,.46,.14,.24,-.44)]:
        dx,dy = u-x,v-y
        d = ((dx*cos(a)+dy*sin(a))/w)**2+((dy*cos(a)-dx*sin(a))/h)**2
        z = max(z,exp(-d*d))
    return z


def block(x, y, z, w, h, d, color, bevel=1.4, tilt=0, wear=.18, contrast=1, spacing=0, yaw=0, motif=0):
    """Quarried blocks, specified at the centre of the forward face.
    Round off arrises, nick the silhouette and darken the joints.
    """
    half = (w/2, h/2, d/2)
    radius = min(bevel, min(half)*.87)
    u0, v0 = rand(0, 1), rand(0, 1)
    # Rubble needs only its broken top and sides, without a bevel grid.
    simple = w < 9 and h < 6
    for normal, horizontal, vertical in [(2,0,1), (1,0,2), (0,2,1)]:
        for sign in (-1, 1):
            if normal == 2 and sign < 0:
                continue  # The tracked camera always looks down -Z.
            if (simple or batch == 'floor') and normal == 1 and sign > 0:
                continue
            rows = []
            def samples(axis):
                a = half[axis]
                if simple:
                    return [-a,a]
                step = spacing or (14 if batch in ('deck','floor') else 32)
                if batch == 'floor' and (normal != 1 or z < -10):
                    step = max(16,step)
                div = max(1,min(10,int(2*a/step)))
                if motif and normal == 2:
                    div = 32 if axis == 0 else 18
                return [-a]+[(a-radius)*(2*i/div-1) for i in range(div+1)]+[a]
            for v in samples(vertical):
                row = []
                for u in samples(horizontal):
                    raw = [0]*3
                    raw[normal] = sign*half[normal]
                    raw[horizontal], raw[vertical] = u, v
                    core = [max(radius-a, min(a-radius, f)) for f, a in zip(raw, half)]
                    n = (Vector(raw)-Vector(core)).normalized()
                    chip = wear*(sin(raw[0]*.83+raw[1]*.4+z)+.65*cos(raw[2]+raw[0]*.37+y))
                    if batch in ('deck','floor'):
                        chip -= .63*max(0,cos(1.21*u+v+y)-.48)
                    dx, dy, dz = Vector(core)+n*(radius+chip)
                    dz -= half[2]
                    cut = 0
                    if motif and normal == 2 and n.z>.99:
                        cut = intaglio(u/(half[0]-radius),v/(half[1]-radius),motif)
                        dz -= 1.26*cut
                    rx = cos(yaw)*dx-sin(yaw)*dz
                    p = (x+rx-tilt*dy, y+dy+tilt*rx, z+sin(yaw)*dx+cos(yaw)*dz)
                    k = 1+.23*max(0, -n.y)-.41*max(0, n.y)-.31*abs(n.x)
                    if n.y < -.1 and n.z > .1:
                        k += .31
                    if batch == 'floor' and n.y < -.99:
                        chip *= .32
                    if batch == 'floor' and n.y < -.1:
                        # The chamfer catches light on the broken edge facing the sun.
                        k *= 1+.27*n.x-.18*abs(n.z)
                        if abs(n.x)>.2:
                            k *= .68+.26*n.x
                        if n.z>.25:
                            k *= 1.14
                    if n.z < 0:
                        k *= .65
                    if callable(color):
                        c = color(p, n)
                    else:
                        c = color
                    k = 1+contrast*(k*(1+(.06 if motif else .36)*chip)-1)
                    if yaw and normal == 0 and sign>0:
                        k *= 2.16
                    if motif and normal == 2 and n.z>.99:
                        # Dark inside return, glint on the chipped lower edge.
                        lip = intaglio(u/(half[0]-radius),v/(half[1]-radius)-.19,motif)
                        k *= 1+.47*cut+.61*(lip-cut)+.13*cut*sin(u*3+v*7)
                    grain = 77 if batch == 'floor' else 92
                    row.append((p, (u0+u/grain, v0+v/grain), tint(c, k)))
                rows.append(row)
            # Outward-facing normals after the conversion from image axes.
            grid(rows if (normal != 2) == (sign > 0) else rows[::-1])


def vista():
    layer(-1250, 'sky')
    grid([[((1240*u-300,760*v-250,0), (u,v), (128,128,128))
           for u in (0, 1)] for v in (0, 1)])
    layer(-770, 'pagoda', shift=3)
    # Eaves flare upward at the tips. Distant surfaces pick up amber mist.
    def haze(pos, n):
        t = max(0,min(1,(pos[1]-42)/118))
        edge = max(0, (abs(pos[0]-318)-13)/28)
        h = max(0,min(1,(pos[1]-103)/53))
        return (87+11*t+14*edge+35*h,60+11*t+9*edge+31*h,43+11*t+8*edge+25*h)
    # Thin flying corners against the backlight. The bottom eave has the
    # broadest overhang, with the tower receding into the haze above it.
    block(318, 48, 0, 46, 192, 43, haze, contrast=.09)
    for j, y in enumerate((-2,16,36,56,79,103)):
        w = 28+4.34*j
        rows = []
        for f,width,k in [(-15,.44,1.02),(-6,.62,1.01),(-2,.85,1),(-1,1,1),
                          (1,1,.93),(4,.87,.92),(7,.57,.94)]:
            row = []
            for i in range(-16,17):
                t = i/16
                p = (318+t*w*width,y+f-9*(abs(t)*width)**6+.26*cos(t*23),7+width*6)
                row.append((p,(t,f/81),tint(haze(p,None),k)))
            rows.append(row)
        grid(rows)
        for side in (-1,1):
            tube([(318+side*w*.88,y-5,14,1.7),(318+side*w*.99,y-10,14,1.25),
                  (318+side*(w+2),y-15,14,.14)],haze,sides=5)
    for x in [297,303,333,339]:
        block(x,120,6,6,34,7,haze,contrast=.1)
    layer(-520, 'pagoda')
    def landing(p,n):
        k = .86+.28*exp(-((p[0]-321)/31)**2-((p[1]-154)/27)**2)
        return tint((115,81,65),k)
    block(319,177,0,215,96,65,landing,contrast=.08,spacing=11)
    for x in (282,355):
        block(x,139,4,20,25,15,(101,74,57))
    # Fade the nosings into the landing. Shallower spacing and reduced
    # contrast at the top leave the lower twelve treads legible.
    def step_y(i):
        return [292,278,265,254,244,234,225,217,210,203,197,191,
                186,181,176,171,166,161,156][i]
    for i in range(19):
        z = -85-i*21
        layer(z, 'pagoda' if i >= 10 else 'stone')
        top = step_y(i)
        width = 77-i*1.94
        fog = min(1,(i/13)**1.78)
        shade = (23+115*fog,17+87*fog,18+64*fog)
        def riser(p,n):
            pool = exp(-((p[0]-315)/28)**2)
            return tint(shade,.94+.11*pool+.06*cos(p[0]*.24+i)+.045*sin(i*1.87))
        visibility = 1-.96*min(1,i/14)**1.6
        block(315, top+7, 0, width+5, 14, 24/unit, riser, .75, contrast=.53*visibility)
        block(315, top, .8, width+5, 3.6, 22/unit,
              lambda p,n: tint(riser(p,n),1+(.98-.81*fog)*visibility),
              .93, wear=.22, contrast=.53*visibility,spacing=12)
        for side in (-1,1):
            block(315+side*(width/2+5), top+2, 0, 10, 24, 24/unit,
                  tint(shade,.79),contrast=.38)
    layer(-79)
    for x in [294,336]:
        block(x,307,4,41.6,7,19,(72,51,39),1.1,0,.19,spacing=9)
        block(x,305.5,5,41.8,2.4,15,(110,89,68),.8,0,.21,spacing=8)
    # Square stringers. Only the narrow top catches the reflected sky,
    # interrupted twice by short posts before it enters the sun.
    for side in (-1,1):
        layer(-85)
        rows = []
        for i in range(17):
            depth = -i*21/unit
            f = 1-depth/FOCAL
            x = 315+side*(42-i*.98)
            y = step_y(i)-17
            light = min(1,i/9)**1.72
            tone = (33+118*light,26+100*light,29+89*light)
            row = []
            for u,v,k in [(-5,16,.33),(-5,2,.54),(-4,0,.92),
                          (3,0,1.03),(5,2,.72),(5,16,.43)]:
                pt = (320+(x-320+u*side)*f,180+(y+v-180)*f,depth)
                row.append((pt, (u/29,i/7), tint(tone,k)))
            rows.append(row)
        grid(rows)
        for i in (2,5,10,15):
            layer(-85-i*21)
            x = 315+side*(42-i*.98)
            y = step_y(i)-17
            tone = (min(136,28+6*i),min(112,19+5*i),min(93,24+4*i))
            block(x,y+8,2,11,22,12,tone,1.1)
            block(x,y,3,12,4,13,tint(tone,1.27),.9)
        layer(-84)
        x = 315+side*42
        block(x,292,5,12,32,14,(53,38,32))
        block(x,275,6,13,5,14,(42,29,28))
        oval((x,268,3), (5.5,7,5.5), (47,36,34),sides=10,rings=5)
        oval((x,262,3), (3.7,4,3.7), (49,40,38),sides=9,rings=5)
        for y in (281,300):
            block(x,y,7,13,3,15,(55,37,32),1.1)


def architecture(side):
    layer(-220, 'stone', side)
    block(136, 228, 0, 285, 168, 68, (26,17,14))
    # Alternating projecting bands and recessed square dentils, lit by
    # broad pools of light under the statue plinths.
    for row,(y,h,z,col) in enumerate([
            (231,15,6,(85,57,37)),(218,14,8,(113,78,49)),
            (203,15,5,(60,37,25)),(189,13,13,(111,79,48)),
            (174,16,5,(52,31,22)),(163,8,10,(41,25,18)),
            (154,11,14,(58,36,22))]):
        x = 82 if row%2 else 102
        while x < 269:
            recess = row in (2,4)
            w = min(270-x,rand(20,26) if recess else rand(42,73))
            if 270-x-w < 12:
                w = 270-x
            tone = rand(.89,1.04)
            def masonry(p,n):
                wash = .25+1.01*exp(-((p[0]-(181 if side else 201))/38)**2)
                wash *= 1+.13*sin(.082*p[0])+.08*cos(.17*p[1])
                shade = 1-.28*exp(-((p[1]-196)/7)**2)
                return tint(col,tone*wash*shade)
            block(x+w/2,y,z+rand(-.4,.4),w-(6 if recess else .5),h-.31,20,
                  masonry,1.7,rand(-.015,.015),.16,contrast=.58,spacing=14)
            x += w
    block(180,148,15,169,5,31,(58,36,24),1.5,.006,.32)
    block(184,159,15,165,3,22,(37,21,15),.8)
    block(31, 191, 3, 59, 165, 44, (28,21,21))
    if side:
        block(31, 69, 15, 75, 162, 44, (40,29,26))
        block(31, 12, 16, 74, 28, 48, (50,35,30))
    # Leave daylight outside the helmets and over the two cornices.
    lift = 7 if side else 0
    def sandstone(p,n):
        mottled = .76+.26*sin(p[1]*.08+p[0]*.019)
        glow = exp(-((p[0]-58)/31)**2-((p[1]-102)/84)**2)
        return tint((58,39,28),mottled+.43*glow)
    block(97, 136-lift, 17, 74, 184, 45, sandstone, 3,spacing=16)
    for j in range(5):
        block(130,88+j*32-lift,18,21,31,45,sandstone,2.3,.02,.33)
    for y,w,h,z in [(47,93,14,20),(36,85,16,22),(30,76,7,24)]:
        block(97,y-lift,z,w-7,h,54,(49,33,23),2.8,-.04 if side else .05)
    # Deep foreground jambs give the opening its parallax in L4.
    layer(138 if side else 269,'stone',side,-7 if side else 0)
    for i in range(10):
        col = (32,19,18) if i<3 else (46,26,22)
        if side:
            col = tint(col,1.22)
        course = tint(col,rand(.76,1.02))
        def reflected(p,n):
            glow = exp(-((p[1]-208)/93)**2-((p[0]-16)/31)**2)
            return tuple((t+glow*b)*(.89 if side else .46+.39*max(0,n.x))
                         for t,b in zip(course,(76,56,32)))
        # Staggered jamb with the larger blocks projecting towards the lane.
        x = -20 if side else (-25 if i<3 else -27)
        y,z = -4+i*42,rand(0,4)
        block(x,y,z,78+rand(-3,3),41.6,24 if not side and i<3 else 40,
              reflected,2.1,rand(-.038,.038),.27,spacing=13)
        if 3 <= i <= 8:
            for k,d in [(.78,0),(1.14,1.8)]:
                path = [(x+u,y+v+d,z+.18,.71) for u,v in
                        [(10,9),(20,-2),(25,3),(20,8),(11,-1),(21,-11),(33,1)]]
                tube(path,lambda p,n:tint(reflected(p,n),k),.8,5)


def pavement():
    layer(0,'floor')
    # Dark bedding is visible through the joints and below the projecting curb.
    block(313,351,81,680,34,240,(51,33,23))
    block(313,344,91,680,5,84,(104,71,45),1.1)
    # The projecting nosing catches the sun just below the worn tile faces.
    for j in range(12):
        block(-9+j*59,343,93,58.6,3.6,17,(103,73,48),1.1,rand(-.009,.009),.22)
    for near, depth in [(-39,96),(18,57),(90,72)]:
        x = -36+rand(-12,12)
        def sunlight(p,n):
            px, _, z = p
            k = .99-.122*exp(-((px-320)/202)**4)
            k *= 1-.025*exp(-((px-335)/122)**2-((z-83)/37)**2)
            k *= 1-.24*exp(-((px-78)/91)**2-((z+13)/76)**2)
            k *= 1-.17*exp(-((px-561)/86)**2-((z-7)/58)**2)
            k *= .56+.44*min(1,max(0,(z+84)/61))
            k *= 1-.44*exp(-((abs(px-313)-244)/71)**2-((z+35)/42)**2)
            # Ground the arch and its rubble against the stair threshold.
            k *= 1-.39*exp(-((px-313)/60)**2-((z+78)/24)**2)
            k *= .98+.02*sin(px*.039+z*.02)
            k *= 1-.47*exp(-((abs(px-313)-245)/90)**2-((z+51)/43)**2)
            k *= 1-.48*exp(-((abs(px-313)-77)/27)**2-((z+32)/31)**2)
            k *= 1-.42*exp(-((px-172)/40)**2-((z+9)/42)**2)
            k *= 1-.11*exp(-((abs(px-313)-220)/63)**2-((z-20)/73)**2)
            k *= 1-.29*exp(-((abs(px-313)-181)/96)**2-((z+32)/67)**2)
            k *= 1-.23*exp(-((abs(abs(px-313)-163)-32)/19)**2-((z+27)/26)**2)
            # The near step has a continuous dark edge across the lane.
            k *= 1-.22*exp(-((z-18)/4)**2)
            if z>84 and n.z>.25:
                # Raking light across uneven courses of the front step.
                wash = .86+.12*sin(px*.065)+.33*exp(-((p[1]-342)/2.8)**2)
                return tint((61,40,30),k*wash*tone)
            # Broad reflection across the honed flat, broken at the tile bevels.
            sheen = exp(-((px-312+.54*z)/114)**2-((z-52)/52)**2)
            edge = min(1,abs(px-313)/170)
            return tint((120+4*sheen,93+5*sheen-8*edge,48+3*sheen+8*edge),k*tone)
        while x < 680:
            w = rand(48,71)
            tone = rand(.94,1.04)
            dz = rand(-1.7,1.7) if near>80 else rand(-1.1,1.1)
            block(x+w/2,336+rand(-.95,.95),near+dz,w-.34,14,depth+dz-3.1,
                  sunlight,1.72,rand(-.019,.019),.32,contrast=.77,spacing=7)
            x += w
    layer(0)
    # Narrow chips crossing the courses with a sunlit edge on one side.
    for x,z,dx in [(117,2,16),(204,35,-12),(230,39,-9),(283,-18,10),
                   (337,20,7),(393,54,15),(464,9,-8),(542,65,17)]:
        path = [(x+dx*t+sin(17*t+x)*2,328.6,z+t*31,.12+.34*sin(pi*t))
                for t in (j/8 for j in range(9))]
        tube(path,(81,59,35),.77,6)
        tube([(a+1.1,b,c,r*.6) for a,b,c,r in path],(148,110,63),.72,6)

    # Stacked fragments, with dark contact patches on the paving. A broad
    # base sits under the columns, with a looser scatter toward the lane.
    def rubble_light(p,n):
        return tint(chip,.78+.23*max(0,-n[1]))
    for side in (-1,1):
        px = 313+side*80
        for i in range(19 if side<0 else 27):
            scatter = i >= 10
            x = px+rand(-46,53) if scatter else px+rand(-22,26)
            z = rand(-27,12) if scatter else rand(-42,-22)
            h = rand(1.7,4.2) if scatter else rand(3.1,6.7)
            width = h*rand(1.05,1.88)
            tilt = rand(-.55,.55)
            chip = tint((111,83,56),rand(.77,1.03))
            oval((x,328.5,z-2),(width*.72,.55,h*1.3),(60,40,27),0,7,3)
            if i%3==0:
                oval((x,329-h*.27,z),(width*.65,h*.63,h*.93),
                     rubble_light,tilt,7,5,.19)
            else:
                block(x,329-h*.35,z,width,h,h*1.3,rubble_light,.93,tilt,.66)


def pier(side):
    # The columns sit behind the lane and leave the whole sweep unobstructed.
    layer(-28, 'stone', side, -19 if side else -2)
    x = 237
    block(x,257,-7,36,156,70,(26,17,16))
    courses = [178,205,232,253,274,295,316,329]
    def under_bridge(p,n):
        # Continuous penumbra across courses, with a second shadow
        # along the inside return and bounce at the base.
        u = min(1,max(0,(p[1]-210)/65))
        light = .2+.75*u*u*(3-2*u)
        light *= 1-.29*min(1,max(0,(p[1]-284)/35))
        light *= 1-.19*max(0,(p[0]-x)/17)
        return tint((119,88,58),light*(.79 if side else 1.04))
    for j, (a,b) in enumerate(zip(courses,courses[1:])):
        block(x, (a+b)/2, rand(-.4,.8), 35+rand(-1.5,1.6), b-a-.75, 50,
              under_bridge,1.88 if j>=2 else 2.2,rand(-.036,.036),.28,
              contrast=.44 if j<2 else .89,spacing=7,motif=[0,0,1,2,1,0,0][j])
    # A projecting plinth catches reflected light at the stair threshold.
    block(x,319,3,37,10,43,under_bridge,1.8,0,.44)
    layer(-111 if side else -78, 'stone', side, -17 if side else -2)
    # The east cap is seen in three-quarter view, with its inside return
    # washed by the stair light. Its courses lean together around the base.
    lean = -.22 if side else -.018
    yaw = .49 if side else -.055
    cx = 233 if side else 241
    courses = ([(170,22,35),(148,23,35),(130,13,37)] if side
               else [(169,21,42),(145,27,42),(124,16,45)])
    def crest(p,n):
        u = (p[0]-cx)/18
        k = (.51+.23*max(0,n.x)) if side else (.96-.18*u*u)
        k *= 1-.26*exp(-((p[1]-(138 if side else 132))/5)**2)
        return tint((122,87,55),k)
    for y,h,w in courses:
        block(cx+(145-y)*lean,y,0,w,h,34,crest,2.5,lean,.25,
              spacing=8,yaw=yaw,motif=int(y in (145,148)))
    top = 125 if side else 116
    for y,h,w in [(top,5,49),(top+5,6,47),(top+12,4,45)]:
        block(cx+(145-y)*lean,y,3,w-(9 if side else 0),h,39,crest,
              1.24,lean,.22,spacing=7,yaw=yaw)


def platforms():
    layer(0, 'deck')
    # L4 standing lines mapped to L1, all intersecting the Z=0 lane.
    block(313,181,22,175,5,90,(43,30,23))
    joints = [225,263,315,352,401]
    for x0,x1 in zip(joints, joints[1:]):
        block((x0+x1)/2,180.1,rand(27,30),x1-x0-.7,rand(9.2,10.25),94,
              tint((104,84,59),rand(.94,1.03)),1.35,rand(-.013,.013),.22,spacing=6)
    for x in [233,391]:
        block(x,174.4,42,20,5,69,(108,83,53),1.0)
        block(x,170,33,14,5,50,(102,80,48),.7)
    # Thin highlights break across the forward joints of the lintel.
    for start,end in [(222,239),(262,283),(318,337),(352,377),(382,399)]:
        path = [(start,177.4,30,.1),((start+end)/2,177.1,30,.66),
                (end,177.5,30,.34)]
        tube(path,(149,120,84),.62,5)
    # Straight lintel bearings, in deep shadow under the outer ends.
    for s in (-1,1):
        block(313+s*72,190,-9,40,10,45,(23,14,11),1.1,.024*s,.2)
        block(313+s*72,198,-13,35,8,43,(19,12,12),1.4,-.02*s,.19)
    layer(-64,'stone')
    for a,b,h in [(265,285,12),(285,303,18),(303,321,16),(321,338,17),(338,359,15)]:
        block((a+b)/2,175-h/2,0,b-a-.8,h+1,14,tint((109,81,51),rand(.86,1.19)),
              2.25,rand(-.053,.053),.34)
    for i in range(20):
        x = rand(223,266) if i<12 else rand(361,398)
        h = rand(2,5.3)
        block(x,174-h*.34,rand(-37,20),rand(3.4,9.2),h,7,
              tint((98,74,50),rand(.68,1.04)),.64,rand(-.095,.095),.38)
    # Fixed iron saddle tucked behind the lip of the lintel.
    layer(0,'stone')
    block(301,186,7,26,6,18,(31,21,17),1.2)
    block(301,190,9,18,5,17,(31,20,16),1)
    oval((301,189,11),(9,5,3),(36,25,19),0,12,5)
    ledge(False, [96,119,146,174,210], 51)
    ledge(True, [413,441,469,494,521,541], 43)


def ledge(right, edges, front):
    # Shared fracture paths run across the whole depth of each slab.
    # Profiles stay aligned across the gap, even where a corner has spalled.
    layer(0, 'deck')
    fractures = []
    for edge in edges:
        lean = rand(-6,6)
        fractures.append([edge+lean*(j/12-.5)+rand(-1.25,1.25) for j in range(13)])
    for i,(left,right_edge) in enumerate(zip(fractures, fractures[1:])):
        z0 = front+rand(-2.6,2.6)
        top = 245+rand(-.55,.55)
        tone = rand(.89,1.03)
        rows = []
        for j in range(13):
            row = []
            for u,drop,lit in [(0,7,.2),(0,2,.34),(.04,.3,1.26),(.2,0,1),
                               (.42,0,1),(.63,0,1),(.8,0,1),(.94,.4,1.04),(1,2,.36),(1,7,.2)]:
                x = left[j]+.42+u*(right_edge[j]-left[j]-.84)
                if right and i == len(edges)-2:
                    x -= 17*u*(j/12)**2
                elif not right and i == 0:
                    x += 14*(1-u)*(j/12)**2
                z = -58+(z0+58)*j/12+rand(-.98,.98)
                corner = (1-u if right else u)
                end_piece = (right and i==0) or (not right and i==len(edges)-2)
                if end_piece:
                    z -= 19*corner**2*(j/12)**3
                    x += (7 if right else -6)*corner**3*max(0,(j-5)/7)
                if not right:
                    # The broken inner corner recedes to the back of the shelf.
                    x -= 32*max(0,(x-146)/64)**1.76*(j/12)**1.68
                k = tone*lit*(1.07-.0036*abs(x-(415 if right else 204)))
                y = top+drop+rand(-.23,.23)
                if not right:
                    y += .9+.5*sin(x*.09)
                    k *= .76+.17*exp(-((x-150)/27)**2)
                else:
                    y += .3*(j/12)**2
                    k *= .97
                if end_piece:
                    y += max(0, (j-6)*.69)*corner**3
                    if not right:
                        k *= 1-.56*corner**1.25
                        x -= 6*corner**1.2*(j/12)**2
                # Separate the small rear pavers from the projecting slab.
                if j in (4,8):
                    k *= .47+.07*sin(i*3+j)
                    y += .63
                if j == 11:
                    k *= .92
                row.append(((x,y,z),(x/98,z/98),tint((114,86,61),k*rand(.84,1.15))))
            rows.append(row)
        for drop,inset,lit in [(.82,1,1.49),(2.2,1.3,.96),(7.7,1,.66),(9,-1,.21)]:
            lip = []
            for corner,((x,y,z),uv,c) in enumerate(rows[12]):
                # Terminate the side returns at the same depth as the lip.
                fall = (.08 if corner in (0,9) else 1)*drop + rand(-.5,.5)
                lip.append(((x,y+fall,z+inset), (uv[0],uv[1]+drop/98), tint(c,lit)))
            rows.append(lip)
        grid(rows)
    layer(0)
    # Cantilever from a deep wall pocket. Keep the space below the lip open.
    center = 477 if right else 147
    block(center,258,front-12,103,6,90,(17,11,10))
    # Rectangular drums support the two shelves. Bake the light reflected
    # from the lane on the bottom steps of the plinths.
    for x in ((442,508) if right else (109,173)):
        for y,w,h,z in [(261,27,8,-20),(267,21,5,-21),(274,19,10,-24),
                        (285,18,12,-23),(296,19,10,-22),(304,23,6,-20),
                        (312,28,9,-17)]:
            def bounce(p,n):
                light = .24+.56*exp(-((p[1]-309)/19)**2)
                light *= 1+.35*sin(p[0]*.21)+.19*n.x
                return tint((42,31,23),light)
            block(x,y,z,w*.89,h,32,bounce,1.65,rand(-.029,.029),.33,spacing=11)
    for j in range(3):
        for i in range(4):
            block(center-51+i*34,281+j*19,-194,34,19,26,
                  tint((16,12,10),rand(.71,1.1)+j*.22),2,rand(-.03,.03))
    block(center,318,-48,111,6,54,(27,19,16),1.1,-.01,.23)
    for i in range(15):
        h = rand(4,10)
        block(center+rand(-47,47),314-.4*h,rand(-84,-42),rand(6,13),h,11,
              tint((51,37,27),rand(.46,.91)),1.25,rand(-.43,.43),.47)


def lion(east):
    # The trailer and the moving hill camera show different carvings. Plot
    # both on the west side, then reflect the eastern profile at export.
    # +Z here is depth towards the lens, measured in L1 drawing units.
    layer(-331, 'lions')
    step = 1.36
    origin = np.array([74, -119, -116])
    shape = (190, 242, 192)
    field = np.full(shape, 100., 'f')

    def sculpt(center, radii, angle=0, blend=5, cut=False):
        radius = np.array(radii)
        reach = radius + abs(sin(angle))*np.array([radius[1],radius[0],0]) + blend*2+6
        lo = np.maximum(0, ((center-origin-reach)/step).astype(int))
        hi = np.minimum(shape, ((center-origin+reach)/step).astype(int))
        box = tuple(slice(a,b) for a,b in zip(lo,hi))
        x,y,z = [(g*step+o-c).astype('f') for g,o,c in zip(np.ogrid[box],origin,center)]
        a,b = cos(angle),sin(angle)
        distance = (np.sqrt(((x*a+y*b)/radius[0])**2+((y*a-x*b)/radius[1])**2
                            +(z/radius[2])**2)-1)*min(radius)
        old = -field[box] if cut else field[box]
        new = np.minimum(old,distance)-np.maximum(0,blend-abs(old-distance))**2/(4*blend)
        field[box] = -new if cut else new

    def stroke(points, blend=2.3, cut=False):
        for p,q in zip(points,points[1:]):
            count = max(3,int(np.linalg.norm(np.subtract(p,q))/min(p[3],q[3])*1.7))
            for x,y,z,r in np.linspace(p,q,count):
                sculpt((x,y,z),(r,r,r),blend=blend,cut=cut)

    # Shoulder and breast disappear behind the wall. The doubled collar
    # runs down from the outside of the shoulder to the throat.
    sculpt((176,132,-27),(82,46,54),.37,13)
    sculpt((196,74,-36),(62,74,54),.21,13)
    sculpt((155,97,7),(62,33,40),.65,9)
    sculpt((197,119,23),(31,18,32),.31,8)
    stroke([(122,82,28,5),(147,105,44,8),(176,128,45,7),
            (203,139,41,6),(222,135,39,3)],4)
    stroke([(136,105,24,6),(159,128,35,6),(190,142,33,5),(212,146,31,3)],4)

    if east:
        # The stair-side edge is uninterrupted from brow to nose, then
        # steps back twice, under the upper lip and under the jaw.
        sculpt((206,26,0),(57,70,62),.23,10)
        sculpt((217,7,1),(56,54,55),.4,8)
        for x,y,r in [(175,-22,25),(165,5,24),(165,32,23),(161,56,19),
                      (177,78,18),(197,91,17),(214,98,16)]:
            sculpt((x,y,17),(r,r*.91,r*1.14),.3,8)
        for i in range(4):
            sculpt((183-i*2,7+18*i,37),(22,13,15),-.51,6)
        sculpt((205,39,47),(19,48,14),.27,8)
        stroke([(201,-12,51,7),(196,9,56,7),(196,39,58,6),(203,61,51,5),
                (216,73,41,3)],3)
        for i in range(3):
            x,y = 170-3*i,12+21*i
            stroke([(x+13,y+6,47,4),(x+4,y-1,53,6),(x-6,y,48,6),
                    (x-10,y+6,41,3)],3)
        sculpt((229,26,41),(24,47,25),.46,8)
        # Canted skull, arched brow and shadow of the upper eyelid.
        sculpt((240,8,42),(36,23,23),.23,5)
        sculpt((245,27,58),(22,8,16),.41,2,True)
        sculpt((244,29,47),(13,4,10),.39,3)
        stroke([(208,5,55,4),(222,7,64,7),(238,17,64,6),
                (250,28,54,4),(259,26,44,3)],3)
        # Broad wedge of the muzzle, rolled nose and flared nostril.
        sculpt((253,39,32),(21,37,28),-.64,6)
        sculpt((272,49,27),(13,17,19),.31,4)
        sculpt((264,53,44),(14,12,13),.62,4)
        sculpt((272,57,50),(6,8,7),.55,2,True)
        sculpt((238,43,54),(30,15,14),.48,6)
        stroke([(211,31,54,6),(219,43,62,8),(237,57,61,6),
                (252,60,48,3)],4)
        # A hooked upper lip with an undercut back to the jaw hinge.
        sculpt((246,64,34),(30,12,17),.48,3)
        stroke([(210,42,53,3),(224,55,62,6),(246,67,55,6),
                (264,72,43,6),(273,68,37,3)],2)
        sculpt((228,95,6),(28,17,36),.37,4)
        sculpt((235,95,23),(33,12,25),.30,4)
        sculpt((208,120,-26),(60,33,42),-.19,9)
        sculpt((247,81,42),(37,11,38),.41,1.3,True)
        sculpt((267,94,8),(18,9,21),.33,1.7,True)
        stroke([(208,61,41,2),(222,83,48,4),(241,95,43,6),
                (253,99,40,5),(261,97,34,2)],2)
        stroke([(247,67,55,5),(249,76,51,3.6),(247,84,45,1.3)],1.2)
        stroke([(231,89,44,3),(234,80,45,1.1)],1.4)
        # Recut the socket after forming the cheek. The upper eyelid turns
        # into a long sweeping brow broken by a small crest at the temple.
        sculpt((235,35,66),(23,9,15),.56,1.6,True)
        sculpt((239,38,53),(10,5.8,7),.4,1.2)
        stroke([(211,5,57,4),(224,14,69,6),(238,22,71,6),
                (249,33,67,5),(256,36,60,2)],2)
        stroke([(215,29,59,2),(231,43,65,3),(244,46,64,2)],1.5)
        sculpt((268,55,53),(6,8,9),.6,1.3,True)
    else:
        # Bowed western head. The huge forehead is cropped in L1. The
        # nose sits high above the breast and the inner cheek turns away.
        sculpt((220,5,-4),(72,79,63),.24,11)
        sculpt((224,46,9),(51,54,44),-.28,9)
        for x,y,r in [(172,-43,30),(169,-4,27),(164,30,23),(168,51,19),
                      (280,-17,27),(289,9,19),(286,32,18),(279,54,17),
                      (271,76,16),(257,94,16),(243,106,14)]:
            sculpt((x,y,-5),(r,r*1.22,r*1.18),.35,6)
        sculpt((195,12,31),(19,63,21),.28,6)
        sculpt((237,-3,40),(51,47,44),.38,9)
        sculpt((248,1,63),(42,36,28),.38,6)
        sculpt((239,-22,74),(15,39,18),-.35,6)
        sculpt((217,13,64),(29,18,30),.46,6)
        stroke([(224,-23,85,4),(221,-7,90,6),(222,10,90,5),
                (229,23,88,4),(241,30,82,3)],3)
        stroke([(199,-10,76,3),(197,6,82,5),(202,18,82,5),
                (211,25,86,3)],2)
        # Eroded brow, recessed slits and sweeping cheek ridges.
        sculpt((209,37,68),(22,9,16),.35,3,True)
        sculpt((208,37,58),(14,5,9),.35,2)
        sculpt((267,38,62),(18,9,14),-.28,2,True)
        sculpt((264,40,54),(11,5,7),-.28,2)
        stroke([(190,4,57,4),(200,17,70,7),(215,26,81,8),
                (232,31,83,7),(244,29,80,4)],4)
        stroke([(252,29,79,5),(264,28,69,6),(275,24,54,4)],4)
        sculpt((206,53,65),(27,14,22),.54,6)
        sculpt((192,35,43),(13,38,19),-.32,5)
        stroke([(187,-15,45,6),(185,11,47,7),(175,33,40,7),(174,48,34,5),
                (182,67,29,3)],3)
        for x,y,r in [(294,6,15),(291,31,14),(280,55,14),(269,78,12),(257,96,11)]:
            sculpt((x,y,9),(r,r*1.04,r*1.38),.32,3.5)
        sculpt((261,57,47),(29,16,18),-.57,5)
        stroke([(270,43,60,4),(283,34,51,5),(294,16,28,3)],3)
        stroke([(177,47,41,3),(181,66,43,6),(190,79,42,4),
                (204,88,35,2)],2.5)
        stroke([(244,51,71,4),(256,55,66,6),(270,50,60,6),
                (282,38,44,5),(289,25,31,3)],3)
        # A cast ridge around the near nostril catches the skylight.
        sculpt((238,45,80),(20,19,17),.25,5)
        sculpt((227,51,86),(16,12,14),.4,4)
        sculpt((222,56,96),(7,10,12),-.23,2,True)
        sculpt((249,56,92),(5,7,9),.32,2,True)
        stroke([(210,48,91,2),(217,43,96,3),(225,44,97,3),
                (230,49,98,2),(229,58,97,2)],2)
        # Two rolled lobes above an arched opening. Set the roots of the
        # stone teeth into the undercut, leaving a dark space behind them.
        sculpt((212,63,72),(20,11,19),.36,3)
        sculpt((243,65,70),(16,10,17),-.4,3)
        sculpt((229,93,43),(30,12,27),.13,4)
        sculpt((225,80,70),(33,9.3,37),.19,1.4,True)
        stroke([(191,50,65,4),(199,71,67,5),(214,87,61,5),
                (231,94,58,4),(249,89,56,5),(269,65,48,4)],2)
        stroke([(242,100,39,4),(258,90,43,6),(275,65,38,5),
                (286,45,28,3)],2)
        for x,y,z in [(206,65,82),(245,69,77)]:
            stroke([(x,y,z,4.5),(x+1,y+9,z-3,3.6),(x+4,y+16,z-7,1.3)],1.2)
        for x,y in [(213,87),(240,92)]:
            stroke([(x,y,66,3.6),(x+1,y-7,69,1.2)],1.3)
        for x,y,z,angle in [(212,34,78,.45),(264,38,66,-.48)]:
            sculpt((x,y,z),(19,8.5,18),angle,1.6,True)
            sculpt((x,y+1,z-13),(9,6,9),angle,1.2)
        stroke([(192,11,69,3),(199,19,81,5),(213,24,85,6),
                (223,30,86,4),(230,32,80,2)],2)
        stroke([(248,32,74,2),(259,29,72,5),(272,24,62,5),
                (280,15,53,2)],1.9)
        stroke([(251,43,68,2),(261,49,67,4),(275,43,59,3),
                (287,27,42,2)],1.7)
        stroke([(200,39,84,2),(209,44,85,3.4),(218,43,89,2)],1.8)

    # Nested locks. The root of each whorl disappears into its neighbour,
    # then lifts out of the stone and curls back over a drilled recess.
    locks = ([(166,-10,47,20),(158,17,47,18),(164,43,46,17),
              (172,66,34,14),(183,87,27,13),(190,1,55,14),(186,26,55,13),
              (185,51,53,12)] if east else
             [(167,-13,33,21),(158,16,27,18),(161,44,21,16),(170,68,17,15),
              (290,-3,25,16),(294,22,23,14),(287,48,26,14),(275,70,22,14),
              (262,90,23,12)])
    for j,(x,y,z,r) in enumerate(locks):
        sculpt((x,y,z-7),(r,r*1.1,r*.78),.35,3)
        sculpt((x,y,z+6),(r*.65,r*.68,r*.34),.35,1.5,True)
        path = []
        for t in np.linspace(0,1,26):
            angle = j*.7+(1 if x<200 else -1)*tau*(1.22*t-.08)
            d = r*(1.02-.96*t)
            path.append((x+d*cos(angle),y+d*sin(angle),z+r*(.12+.39*t),
                         r*(.27-.119*t)))
        stroke(path,1.35)
    # Break the very smooth planes with shallow facets, preserving creases.
    inside = np.nonzero(abs(field)<3)
    u,v,w = [a.astype('f')*step for a in inside]
    field[inside] += .46*np.sin(u*.41+v*.29)*np.cos(w*.36-v*.23)+.22*np.sin(w+u*.68-v*.81)
    # A checkerboard of signs across a voxel face would make two patches
    # share a single edge. Shave the shallower of the two stone corners
    # before generating the surface net so decimation cannot tear it.
    for _ in range(8):
        changed = False
        for axis in range(3):
            slab = np.moveaxis(field, axis, 2)
            solid = slab < 0
            a,b,c,d = solid[:-1,:-1],solid[1:,:-1],solid[1:,1:],solid[:-1,1:]
            i,j,k = np.nonzero((a == c) & (b == d) & (a != b))
            if len(i):
                changed = True
                left = j + b[i,j,k]
                right = j + a[i,j,k]
                take_left = slab[i,left,k] > slab[i+1,right,k]
                slab[i+(~take_left),np.where(take_left,left,right),k] = .12
        if not changed:
            break
    # Surface nets. Each cell straddling the stone surface gets one vertex
    # at the mean of its interpolated crossings. Shared edges make quads.
    inside = field<0
    sums = np.zeros(shape+(4,),'f')
    quads = []
    for axis in range(3):
        ids = np.array(np.nonzero(np.diff(inside,axis=axis))).T
        ids = ids[np.all(ids>0,axis=1)]
        a,b,c = np.roll(np.eye(3,dtype=int),-axis,axis=0)
        cells = ids[:,None,:]-np.array([a*0,b,b+c,c])
        v0,v1 = field[tuple(ids.T)],field[tuple((ids+a).T)]
        crossing = ids+(v0/(v0-v1))[:,None]*a
        for corners in cells.transpose(1,0,2):
            sums[tuple(corners.T)] += np.column_stack((crossing,np.ones(len(ids))))
        cells[v0>0] = cells[v0>0,::-1]
        quads.append(cells)
    mask = sums[...,3]>0
    data = sums[mask]
    coords = origin+step*data[:,:3]/data[:,3:]
    verts,uvs,colors,faces = batches[batch]
    indices = np.zeros(shape,int)
    indices[mask] = np.arange(len(coords))+len(verts)
    for corners in quads:
        q = indices[tuple(corners.transpose(2,0,1))]
        faces.extend((q if east else q[:,::-1]).tolist())

    normals = np.stack([g[mask] for g in np.gradient(field)],axis=1)
    normals /= np.maximum(.001,np.linalg.norm(normals,axis=1,keepdims=True))
    x,y,z = coords.T
    nx,ny,nz = normals.T

    def pool(cx,cy,rx,ry):
        return np.exp(-((x-cx)/rx)**2-((y-cy)/ry)**2)

    def spec(direction, power):
        return np.maximum(0,normals@direction)**power

    # Large planes of green-black stone. Warm reflection on the cheek and
    # shoulder, grazing light on the scalloped silhouette, cool deep cuts.
    diffuse = .57+.37*nz-.26*ny+.16*nx
    diffuse *= 1-.22*pool(206,76,51,36)
    diffuse *= 1+.11*pool(171,105,55,34)
    diffuse *= 1-.22*pool(174,127,29,18)
    rim = spec([.94,-.16,.30],6) + .62*spec([-.89,-.38,.24],6)
    glint = .31*spec([-.42,-.48,.768],12)+.47*spec([-.31,-.54,.782],68)
    light = (.64*rim+glint)*(.45+.51*pool(235,21,72,60))
    if east:
        light += .21*pool(267,55,18,49)+.45*pool(168,17,21,33)
        light += .28*pool(238,21,25,34)+.18*pool(242,102,22,13)
        diffuse *= 1-.16*pool(202,60,32,42)
        light += .65*pool(175,13,14,28)+.21*pool(253,76,24,12)
        diffuse *= 1-.28*pool(208,55,33,45)
        light *= 1-.45*pool(239,60,35,48)
        light += .12*pool(203,37,7,38)
        light += .23*pool(239,44,19,10)
    else:
        light += .34*pool(269,54,16,27)+.83*pool(237,1,32,29)
        light += .32*pool(228,2,7,15)+.42*pool(211,51,13,9)
        diffuse *= 1-.27*pool(189,43,17,57)
        light += .38*pool(155,1,16,40)+.33*pool(198,46,17,14)
        light += .63*pool(224,45,9,7)
        light += .16*pool(212,75,21,18)+.21*pool(234,97,27,15)
        light += .46*pool(291,37,10,39)
    if east:
        throat = pool(244,79,24,14)
        socket = pool(235,36,16,8)
        light += .46*pool(255,36,12,24)+.38*pool(248,99,14,6)
        light += .63*pool(232,16,5,9)+.3*pool(255,59,13,9)
        teeth = pool(249,77,4,6)+.66*pool(233,86,4,5)
        eyes = pool(239,38,6,4)
    else:
        throat = pool(226,79,24,13)
        socket = pool(212,34,14,8)+pool(264,38,13,8)
        light += .67*pool(271,51,19,5)+.39*pool(255,78,8,27)
        light += .87*pool(219,45,8,5)+.47*pool(232,12,6,17)
        teeth = pool(207,74,4,6)+pool(246,78,4,6)+.55*pool(214,85,3,5)
        eyes = pool(212,35,6,4)+pool(264,39,6,4)
    # Depth inside the mouth and orbital cavities occludes the sky. Preserve
    # glints only on the projecting jaw, upper canines and brow ridges.
    cavity = 1-.61*throat*(z<(36 if east else 60))-.65*socket
    light += .52*rim+.46*glint
    light += 1.25*teeth*(z>(41 if east else 63))+1.16*eyes
    if east:
        light += .58*pool(233,24,20,8)+.43*pool(247,58,16,8)
        light += .33*pool(224,108,31,6)
    else:
        light += .33*pool(203,46,17,12)+.83*pool(219,45,6,3)
        light += .57*pool(280,52,11,16)+.51*pool(248,86,14,8)
    cavity += .41*eyes
    color = (diffuse[:,None]*[39,31,28]+light[:,None]*[66,50,36])*cavity[:,None]
    if east:
        color *= (1-.38*pool(260,53,28,54)+.18*pool(193,108,41,29))[:,None]
    else:
        color *= (1-.37*pool(174,103,46,32)-.27*pool(264,43,24,24))[:,None]
    color *= (1+.1*pool(160,112,55,35))[:,None]
    if east:
        x = 640-x-4*pool(175,8,30,32)
        y += 5.2
    else:
        # Bring the bowed muzzle around toward the stairs. The near mane
        # stays on the neck while the nose projects over the breast.
        x += .12*np.maximum(0,z-34)+.065*(y-41)*np.clip(z/47,0,1)
        y += 3.25
    depth = unit*(1-z/FOCAL)
    verts.extend(np.stack((7+(x-320)*depth,-base-z*unit,149+(180-y)*depth),axis=1)/H)
    uvs.extend(np.stack(((x-.38*z)/137,1-(y+.24*z)/137),axis=1))
    colors.extend(np.column_stack((color.clip(0,255),np.full(len(x),255))))


def guardian():
    layer(-157, 'guards')
    cx = 90

    def bronze(p,n):
        # Large reflected pools on the inward arm and skirt. The opposite
        # shoulder picks up a thin line of the sky beyond the pedestal.
        x,y,z = n
        px,py = p[:2]
        inward = exp(-((px-128)/23)**2)
        skirt = exp(-((py-235)/27)**2)
        upper = exp(-((py-66)/48)**2)
        medallion = exp(-((py-137)/16)**2-((px-cx)/20)**2)
        k = .53+.33*z-.29*y+.17*x
        k *= .62+.39*inward+.49*skirt+.44*upper+.45*medallion
        k *= 1-.16*exp(-((py-121)/53)**2-((px-132)/25)**2)
        k += .23*inward*max(0,x*.43+z*.75-y*.27)**3
        k += .35*inward*exp(-((py-193)/18)**2)
        k += .33*exp(-((px-78)/11)**2-((py-52)/10)**2)
        k += .3*exp(-((py-185)/19)**2-((px-86)/24)**2)
        k *= .90+.10*min(1,(py-35)/100)
        k += .17*exp(-((px-69)/21)**2-((py-111)/24)**2)
        rim = max(0,-.83*x-.51*y+.22*z)**8*(.28+1.36*upper)
        rim += max(0,.90*x-.39*y+.18*z)**7*(.32+.38*inward)
        glint = max(0,-.36*x-.55*y+.752*z)**24
        glint *= .35+1.08*upper+1.38*medallion+.25*inward
        k *= 1+.22*exp(-((px-97)/22)**2-((py-230)/28)**2)
        k *= 1-.2*exp(-((py-92)/28)**2)
        k *= 1-.28*exp(-((px-89)/17)**2-((py-139)/18)**2)
        k *= 1+.36*upper+.21*medallion+.27*exp(-((py-186)/40)**2)
        k += .23*exp(-((py-102)/21)**2)+.28*exp(-((py-134)/13)**2-((px-cx)/18)**2)
        k += .49*exp(-((py-228)/26)**2-((px-cx)/22)**2)
        k += .37*exp(-((py-53)/10)**2-((px-cx+6)/10)**2)
        k *= 1-.29*exp(-((px-140)/18)**2-((py-162)/54)**2)
        k *= 1-.19*exp(-((px-69)/24)**2-((py-122)/83)**2)
        return tuple(a*k+b*(glint+rim) for a,b in zip((33,25,21),(47,37,27)))

    def gilt(p,n):
        return tint(bronze(p,n),1.19+.22*max(0,-n[1]))

    def shade(p,n):
        return tint(bronze(p,n),.64)

    # Put the toes in front of the rear paving line. The boot emerges from
    # the robe and turns outwards over the rim of the low stone dais.
    def leather(p,n):
        edge = max(0,.59*n[2]-.79*n[1])
        return tint((37,29,26),.46+.59*n[2]+.85*edge**4)
    for s in (-1,1):
        x = cx+28*s
        tube([(x,231,7,18),(x,252,10,15),(x,261,12,12),(x,278,14,11),
              (x+6*s,285,18,13),(x+13*s,287,25,11)],shade,1.21,12)
        for y,w in [(263,14),(277,12)]:
            tube([(x,y-4,14,w-2),(x,y,14,w+1),(x,y+2,14,w-1)],leather,1.13,12)
        oval((x+6*s,288,21),(18,11,17),leather,-s*.06,16,8,.03)
        oval((x+15*s,288,29),(11,8,12),leather,-s*.28,14,7,.036)
        oval((x+9*s,295,23),(20,4.2,19),shade,-s*.04,16,5)
    for y,h,w,z in [(299,5,130,41),(309,16,124,37)]:
        block(cx,y,z,w,h,72,(26,17,15),1.7,0,.32)

    def shell(profile,material,flat=.87,flutes=0):
        # Horizontal sections with a rolled return. The short radius varies
        # independently to avoid pinching plates where they overlap.
        rows = []
        for y,w,z,k in profile:
            row = []
            for i in range(29):
                a = tau*i/28
                f = 1+.022*cos(a*flutes) if flutes else 1
                p = (cx+w*sin(a)*f,y,z+w*flat*cos(a)*f)
                n = (sin(a),-.09,cos(a))
                row.append((p,(i/28,y/100),tint(material(p,n),k)))
            rows.append(row)
        grid(rows)

    # Apron and hanging tassets. Two sweeping side guards overlap the
    # central rounded panel. The upper set flares out below the belt.
    shell([(152,32,1,.7),(193,39,2,.67),(230,48,3,.78),(248,52,4,.91),
           (255,54,4,.86),(259,52,3,.48),(259,49,3,.27)],bronze,.6,15)
    # Recess the apron, stepping its moulding up to the overlapping hip plates.
    for s in (-1,1):
        for r,h,mat in [(19,251,shade),(16,247,bronze),(12,241,shade)]:
            tube([(cx+s*d,y,37-.012*d*d,w) for d,y,w in [
                (r-6,186,1.4),(r,217,2.3),(r-1,233,2.4),(r-3,h-5,2.4),
                (r-7,h-1,2.1),(0,h,1.8)]],mat,1,8)
        for j in range(3):
            tube([(cx+s*(d+6*j),y,34-.008*d*d-j,r) for d,y,r in [
                (15,184,6),(17,201,7),(23,215,7),(31,228,6),(42,237,2)]],
                 bronze,.83,9)
        for offset,m in [(0,shade),(-4,bronze)]:
            tube([(cx+s*d,y+offset,43-.008*d*d,r) for d,y,r in [
                (14,195,1.4),(21,215,2.1),(30,227,2.7),(41,235,3),(51,240,1.4)]],m,1,9)
    shell([(152,32,6,.62),(163,35,7,.88),(184,41,7,.97),(191,42,7,.88),
           (194,43,7,1.07),(197,42,7,.54),(198,37,7,.32)],bronze,.91,10)
    for d in (-32,-14,14,32):
        tube([(cx+d*t,y,depth-.013*d*d*t,r) for t,y,depth,r in [
            (.76,162,41,1),(.9,177,43,1.2),(1,195,47,1.5)]],shade,1,7)
    # Bulging cuirass, flared collar and overlapping lamellar waist plates.
    shell([(80,18,1,.63),(92,38,2,.71),(109,42,2,1.18),(121,37,3,1.13),
           (139,35,4,.85),(162,37,4,1)],bronze,.98)
    for j,y in enumerate((129,140,151,164)):
        w = 37+abs(1-j)
        shell([(y-12,w-3,7+j,.55),(y-5,w,7+j,1),(y-2,w,7+j,1.06),
               (y,w+1,7+j,1.27 if j==0 else .93),(y+2,w-1,7+j,.44)],bronze,.96)
    tube([(cx,85,29,4.6),(cx,102,43,3.2),(cx,115,44,2.9),
          (cx,130,45,4)],bronze,.65,10)
    for d in (-23,-10,10,23):
        tube([(cx+d,146,46-.012*d*d,1.9),(cx+d,162,49-.012*d*d,2.7)],shade,.81,8)
    # Squat mask at the belt. A scalloped forehead, deep eye sockets and
    # paired hooked cheeks catch a few highlights on worn metal.
    oval((cx,136,47),(18,14,9),shade,.1,18,10,.044)
    oval((cx,132,52),(14,10,8),bronze,-.11,18,9,.07)
    for s in (-1,1):
        for j in range(2):
            tube([(cx+s*(7+j*3),131,56,2.2),(cx+s*(11+j*3),127,54,2.7),
                  (cx+s*(10+j*3),123+j*3,51,1)],bronze,1,7)
        oval((cx+s*6,136,60),(4,3,2.2),shade,-.27*s,10,5)
        tube([(cx+s,135,62,1.7),(cx+s*5,132,62,3.2),(cx+s*10,131,59,2),
              (cx+s*13,127,55,1)],bronze,1,8)
        tube([(cx+s*15,132,51,1),(cx+s*14,138,53,3),(cx+s*9,142,58,2.7),
              (cx+s*7,139,61,1.4)],bronze,1,8)
        oval((cx+s*3,139,63),(4,2.5,3.2),bronze,-.37*s,10,5,.11)
        tube([(cx,146,57,2.7),(cx+s*6,145,59,2.6),(cx+s*12,142,55,1)],shade,.96,8)
        tube([(cx+s*6,139,62,1.5),(cx+s*5,143,63,.6)],gilt,.96,6)
    oval((cx,137,65),(3.6,3,2.6),gilt,0,10,6,.08)

    for s in (-1,1):
        # Slightly flexed elbows. The knuckles curl back to the palm under
        # the thumb, just below the heavy cuff of the bracer.
        def arm(points,material,flat=1,sides=14):
            tube([(cx+s*d,y,z,w) for d,y,z,w in points],material,flat,sides)
        arm([(41,103,3,14),(46,116,5,14),(51,136,2,12),
             (54,154,1,10),(54,166,7,11),(50,184,19,8)],bronze,1.21)
        arm([(54,151,4,10),(54,157,6,12),(53,168,10,10.8),
             (50,182,20,8),(50,185,20,6)],bronze,1.16)
        for d,y,z,w in [(54,155,5,12),(50,182,19,8.5)]:
            arm([(d,y-2,z,w-1),(d,y,z,w+.9),(d,y+2,z,w-1)],gilt,1.12,12)
        oval((cx+s*49,191,24),(8,9,7),bronze,.18*s,14,8)
        for j in range(4):
            d = 55-3.9*j
            tip = [203,207,209,207][j]
            arm([(d,191,26,2.2),(d,197,29,2.2),(d+1,tip-4,30,1.9),
                 (d-1,tip,28,1.6),(d-2,tip,26,.8)],bronze,1.15,7)
        arm([(45,186,27,3.7),(41,191,32,3.5),(40,195,34,2.7),(42,198,32,1.6)],bronze,1,9)

        # Overlapping swept pauldrons. The rolled edge dips at the arm
        # and turns up at the tip, with a ridge following the shoulder.
        for j in range(2):
            rows = []
            for v,k in [(0,.64),(.24,1.04),(.68,.86),(.82,1.18),(.94,.68),(1,.33)]:
                row = []
                for i in range(19):
                    u = i/18
                    d = 5+52*u+7*u*v-2*j
                    y = 80+19*(1-(1-u)**2)+1.6*sin(3*pi*u)+v*(18-10*u)+5*j
                    z = 21+17*sin(pi*u)-12*u*u+11*sin(v*2.1)-j*5
                    p = (cx+s*d,y,z)
                    n = (s*(u-.4),-cos(pi*v),.78*sin(pi*v))
                    row.append((p,(u,v),tint(bronze(p,n),k)))
                rows.append(row)
            grid(rows)
        arm([(11,84,28,2),(20,92,37,2),(30,97,41,2.6),(41,98,41,1.8),
             (47,101,35,1.1)],bronze,1,9)

    # Recessed face and cheek guards beneath the low visor.
    oval((cx,73,11),(22,26,19),shade,0,22,12)
    oval((cx,76,23),(15,17,12),bronze,0,18,10)
    for s in (-1,1):
        oval((cx+s*9,76,30),(5,6,5),bronze,.4*s,10,6)
        tube([(cx+s*2,71,33,1.5),(cx+s*6,69,34,2.8),
              (cx+s*12,67,30,1.2)],shade,1,9)
        oval((cx+s*6,72,34),(3.7,1.6,1.6),shade,-.15*s,9,4)
        tube([(cx+s,81,35,1.7),(cx+s*6,82,34,1.5),
              (cx+s*9,84,30,.6)],shade,1,7)
        tube([(cx+s*16,58,16,4),(cx+s*18,71,19,5),
              (cx+s*20,85,14,6),(cx+s*24,91,8,2)],bronze,1.31,10)
    tube([(cx,68,32,1.4),(cx,75,35,2.4),(cx,78,35,3.2),
          (cx,80,32,1.7)],bronze,1.18,10)
    oval((cx,88,26),(10,10,8),shade,0,13,7)
    # Pointed helm with a separate peaked crest and narrow brow return.
    shell([(32,.6,7,.74),(36,5,9,1.2),(43,9,9,.83),(44,11,10,.54),
           (48,15,11,1.1),(56,19,12,1),(63,21,13,.74),
           (66,20,13,.49),(67,16,13,.26)],bronze,1.07,6)
    for s in (-1,1):
        tube([(cx,42,21,1.1),(cx+s*9,48,28,1.4),(cx+s*16,57,27,1.5),
              (cx+s*20,64,22,.8)],bronze,1,8)
        tube([(cx,59,36,1.5),(cx+s*9,61,34,2.3),(cx+s*16,66,29,2.5),
              (cx+s*20,70,21,1.3)],shade,1,9)
    tube([(cx,31,7,1),(cx-1,35,14,2.8),(cx,41,18,1.8),
          (cx,51,29,1.7),(cx,61,35,.9)],bronze,1,8)


def blossoms():
    layer(0,'flowers')
    # Foreground flower head sits in front of the near jamb. The other
    # clusters grow from the footings, partially enclosing the stem.
    for u,v,size,aspect,z in [(179,313,11.1,1,-12),(265,304,9.6,.55,-59),
                              (414,288,10.6,.89,-81),(421,313,7.3,.93,-36),
                              (574,319,9.8,1,4),(2,341,5.2,1,287)]:
        x = 320+(u-320)*(1-z/FOCAL)
        y = 180+(v-180)*(1-z/FOCAL)
        if z < 100:
            tube([(x,y,z-2,.64),(x+1,y+7,z-3,.81),(x-3,329,z-3,.87)],(72,52,30),1,6)
            oval((x,328,z-4),(size*1.12,.99,size*.74),(46,32,23),0,10,4)
            for j in range(5):
                h = rand(2.2,4.3)
                block(x+rand(-11,11),328-h*.29,z-3,h*1.72,h,6,(62,44,31),.8,rand(-.45,.45))
            for s in (-1,1):
                for i in range(3):
                    oval((x+s*(3+i*2),y+size*.76+i,z-2),(5,1.8,1.2),
                         (55,44,26),-s*(.28+i*.19),7,4)
        # Eighteen tips spaced around the yellow centre in the 282.5 s
        # hill close-up. The short inner petals stay in its shadow.
        for count,scale,depth in [(18,1,0),(10,.55,.047)]:
            for j in range(count):
                a = (j+rand(-.095,.095))*tau/count+depth*25
                length = scale*size*rand(.96,1.04)
                tone = rand(.86,1.07)*(.63 if u>500 or u<10 else .91 if u==179 else .81)
                rows = []
                for r,w,k in [(.09,.04,.68),(.38,.11,.84),(.68,.121,.99),
                              (.88,.116,1.03),(.97,.078,.87),(1,.029,.54)]:
                    row = []
                    for f in (-1,0,1):
                        dx = length*(r*cos(a)-w*f*sin(a))
                        dy = length*(r*sin(a)+w*f*cos(a))
                        p = (x+dx*aspect,y+dy,z+size*(depth+.052*f*f+.078*sin(4*r)+.13*dy/size))
                        c = tint((207,139,148),tone*k*(.78 if f else 1.07)*(1+.11*cos(a)-.09*sin(a)))
                        row.append((p,(.5+.05*f,r*.2),c))
                    rows.append(row)
                grid(rows)
        oval((x,y,z+.16*size),(size*.28*aspect,size*.28,size*.108),(207,155,79))
    layer(0,'petals')
    # Cupped petals and much smaller suspended dust share a draw call.
    # UV.x stores the radial mask. Use the upper range for the motes.
    for i in range(316):
        dust = i>=164
        x,y = rand(-22,658),rand(-10,349)
        z = rand(-212,109) if dust or i%9 else rand(150,279)
        a = rand(-pi,pi)
        if dust:
            size,aspect = rand(.56,1.54),rand(.65,1)
            color = tint((255,215,164),rand(.85,1))
        else:
            size = rand(1.71,3.67) if z<110 else rand(3.9,6.5)
            aspect = rand(.39,.82)
            color = tint((242,164,179),rand(.66,1.06))
        rows = []
        for r in ((0,1) if dust else (0,.48,1)):
            row = []
            sides = 5 if dust else 8
            for k in range(sides+1):
                t = k*tau/sides
                dx = r*size*cos(t)
                dy = r*size*aspect*sin(t)*(1+.27*cos(t))
                p = (x+dx*cos(a)-dy*sin(a),y+dy*cos(a)+dx*sin(a),z+.26*size*r*r)
                row.append((p,((3 if dust else 1)-r,y/360),tint(color,.91+.14*cos(t)*r)))
            rows.append(row)
        grid(rows)


def pendulum():
    layer(0,'pendulum')
    block(301,188,6,8,6,11,(31,21,17))
    oval((301,188,9),(4,4,2),(49,33,24),0,14,6)
    oval((301,188,11),(1.8,1.8,1),(31,21,17),0,8,5)
    block(301,244,2.6,6.4,111,5.2,(57,39,28),1.33)
    block(298.8,244,2.8,.9,106,2,(86,63,47),.35)
    block(301,289,5,11,12,10,(60,42,30),1.8)
    oval((301,287,6),(2.1,2.1,1.6),(43,30,21),0,10,5)
    for y in (284,290):
        block(301,y,6,12.3,2.8,11,(78,54,37),1)
    # Lathed drum, turned lip, dark studs and rounded cap.
    y = 311
    rows = []
    for radius,z,tone in [(0,-16,.42),(18,-16,.41),(21,-13,.49),(21,9,.52),
                          (20.6,12,.79),(20,13,1.05),(19.4,12,.79),
                          (18.9,11,.88),(17.7,12,.99),
                          (16,12,.96),(14,13,.99),(12,14,.94),(10,14.5,.90),
                          (7,15,.92),(4,15.5,.91),(.01,16,.89)]:
        row = []
        for i in range(49):
            a = tau*i/48
            dx,dy = radius*cos(a),radius*sin(a)
            finish = tone
            if z>=12 and radius>1:
                hammer = sin(13*a+radius)*cos(7*a-radius*1.3)
                finish += .061*hammer
                z_face = z+.29*hammer
            else:
                z_face = z
            if 18 < radius <= 20.6:
                finish *= 1.01+.28*cos(2*a+1)+.17*sin(4*a)
            color = tint((74,50,38),finish*(1-.09*sin(a)))
            row.append(((301+dx,y+dy,z_face-9), (i/48,radius/26),color))
        rows.append(row)
    grid(rows)
    for i in range(10):
        a = tau*i/10
        oval((301+16*cos(a),y+16*sin(a),4.4),(1.12,1.12,1.2),(63,39,28),0,8,5)


def carve_light(points, faces, colors, batch_name):
    # Bake short-range occlusion under overlapping scales, brows and curls.
    tree = BVHTree.FromPolygons(points,faces)
    rays = [Vector((cos(i*2.4),-.2-.14*i,sin(i*2.4))).normalized() for i in range(12)]
    weight = .044 if batch_name == "lions" else .049
    for i, point in enumerate(points):
        start = Vector(point)
        hits = sum(tree.ray_cast(start+.012*d,d,.31)[0] is not None for d in rays)
        colors[i] = (*tint(colors[i][:3],1.12-weight*hits),255)


def export():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name, (points, uv, colors, faces) in batches.items():
        if name in ('guards','lions'):
            carve_light(points,faces,colors,name)
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(points, [], faces)
        mesh.uv_layers.new().data.foreach_set('uv', np.asarray(uv,'f')[np.ravel(faces)].ravel())
        color = mesh.color_attributes.new(name='Light', type='FLOAT_COLOR', domain='POINT')
        color.data.foreach_set('color', (np.asarray(colors,'f')/255).ravel())
        mesh.color_attributes.active_color = color
        mesh.shade_smooth()
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        if name == 'pendulum':
            obj.location = (-12/H, 0, 141/H)
            obj.rotation_euler.y = -.676
        bpy.context.collection.objects.link(obj)
        if name == 'lions':
            # Keep the high resolution field for casting occlusion. Collapse
            # the smooth expanses after baking, retaining the tight creases.
            bpy.context.view_layer.objects.active = obj
            simplify = obj.modifiers.new("Carving", 'DECIMATE')
            simplify.ratio = min(1, 26700 / len(points))
            bpy.ops.object.modifier_apply(modifier=simplify.name)
            # A tiny isolated pocket of the field can collapse to one loose
            # triangle. Discard just those remnants after simplification.
            carved = bmesh.new()
            carved.from_mesh(obj.data)
            loose = [v for v in carved.verts if len(v.link_faces) <= 1]
            if loose:
                bmesh.ops.delete(carved, geom=loose, context='VERTS')
                carved.to_mesh(obj.data)
            carved.free()
        if name == 'guards':
            # Instance the same mesh across the stair axis, including bevels,
            # AO and the UV map. The columns are closer than the lions.
            twin = bpy.data.objects.new(name+'_east', obj.data)
            twin.scale.x = -1
            gap, depth = 6,157
            twin.location.x = (14+gap*(1+depth/FOCAL))/H
            bpy.context.collection.objects.link(twin)
    bpy.ops.export_scene.gltf(filepath=str(OUT/'lion_temple.glb'),export_format='GLB',
        export_normals=True,export_materials='NONE',export_vertex_color='ACTIVE',export_animations=False,
        export_cameras=False,export_lights=False,export_yup=True)


textures()
vista()
lion(False)
lion(True)
guardian()
for side in [False, True]:
    architecture(side)
    pier(side)
pavement()
platforms()
blossoms()
pendulum()
export()
