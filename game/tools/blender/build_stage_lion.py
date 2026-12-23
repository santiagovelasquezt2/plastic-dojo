"""Build Lion Temple from the L1/L4 measurements, without reading images.

/workspace/plastic-dojo-rebuild/with_render_slot.sh blender -b -t 4 --python-exit-code 1 -P game/tools/blender/build_stage_lion.py
"""
from collections import defaultdict
from math import cos, sin, tau, pi, exp, radians, tan
from pathlib import Path
from random import Random

import bpy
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
    stone += 43*np.roll(cuts, -4, axis=0)-96*cuts
    save('stone', np.stack((stone, stone-3*dust, stone-7*dust), 2))
    patina = .61*stain+8*noise(18,49)-28*pits-31*cuts
    save('carving', np.stack((128+patina-4*dust,128+patina,128+patina+4*dust),2))
    save('metal', 128+12*noise(8)+16*noise(125, 57)+14*noise(425)-49*pits)
    # Amber sky and centre light behind the pagoda. UV range extends well
    # beyond L1 for the lateral camera positions.
    u, v = x*1240-300, y*760-250
    clouds = 3*noise(13, 6)+1.4*noise(38, 15)+noise(90, 60)
    glow = np.exp(-((u-325)/114)**2-((v-121)/76)**2)
    gradient = [np.interp(v, [-250, 0, 92, 205, 510], channel)
                for channel in ((173,255,255,172,98), (93,191,181,114,69), (55,134,124,72,60))]
    # Scattered light on the open eastern horizon.
    amber = np.exp(-((u-520)/102)**2-((v-21)/96)**2)
    glow += .59*np.exp(-((u-352)/66)**2-((v-112)/36)**2)
    save('sky', np.stack([a+clouds+b*glow+c*amber
                          for a,b,c in zip(gradient, (9,53,47), (0,36,36))], 2))


def tint(c, k):
    return tuple(min(255, max(0, v*k)) for v in c)


def layer(z, group='stone', reflect=False, shift=0, yaw=0):
    """Local drawing units are pixels on a plane projected at depth z."""
    global base, unit, batch, mirror, offset, turn
    turn = yaw
    base, unit, batch, mirror, offset = z, 1-z/FOCAL, group, reflect, shift


def grid(rows):
    verts, uvs, colors, faces = batches[batch]
    width = len(rows[0])
    for j, row in enumerate(rows):
        for i, (p, uv, c) in enumerate(row):
            x, y, z = p
            if turn:
                # Rotate the lions about the base of the neck.
                y += 19 if mirror else 16
                x, z = 216+(x-216)*cos(turn)+(z-15)*sin(turn), 15+(z-15)*cos(turn)-(x-216)*sin(turn)
                if mirror and x < 198:
                    x += .38*(198-x)
            x = (640-x if mirror else x)+offset
            if batch == 'lions':
                # Broad light reflected by the sky along the crown and outer mane.
                u = 320+(x-320)/(1-z/FOCAL)
                v = 180+(y-180)/(1-z/FOCAL)
                edge = exp(-((u-151)/16)**2) + .45*exp(-((u-469)/19)**2)
                edge *= exp(-((v-9)/48)**2)
                crown = exp(-((u-222)/36)**2-((v-3)/26)**2)
                c = tuple(value+(edge+.32*crown)*light for value,light in zip(c,(53,40,31)))
            # Continuous weathering across the small intersecting carvings.
            if batch in ('guards','lions'):
                uv = ((x-.38*z)/122, (y+.24*z)/122)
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
            # The petal shader needs a common wrap origin for every vertex.
            uv = (.5+.5*nz, p[1]/360) if batch == 'petals' else (i/sides, j/rings)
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


def block(x, y, z, w, h, d, color, bevel=1.4, tilt=0, wear=.18, contrast=1, spacing=0):
    """Quarried blocks, specified at the centre of the forward face.
    Round off arrises, nick the silhouette and darken the joints.
    """
    half = (w/2, h/2, d/2)
    radius = min(bevel, min(half)*.8)
    u0, v0 = rand(0, 1), rand(0, 1)
    # Rubble needs only its broken top and sides, without a bevel grid.
    simple = w < 9 and h < 6
    for normal, horizontal, vertical in [(2,0,1), (1,0,2), (0,2,1)]:
        for sign in (-1, 1):
            if normal == 2 and sign < 0:
                continue  # The tracked camera always looks down -Z.
            if simple and normal == 1 and sign > 0:
                continue
            rows = []
            def samples(axis):
                a = half[axis]
                if simple:
                    return [-a,a]
                step = spacing or (14 if batch in ('deck','floor') else 32)
                div = max(1,min(10,int(2*a/step)))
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
                    p = (x+dx-tilt*dy, y+dy+tilt*dx, z+dz-half[2])
                    k = 1+.23*max(0, -n.y)-.41*max(0, n.y)-.31*abs(n.x)
                    if n.y < -.1 and n.z > .1:
                        k += .31
                    if batch == 'floor' and n.y < -.99:
                        chip *= .44
                    if batch == 'floor' and n.y < -.1:
                        # The chamfer catches light on the broken edge facing the sun.
                        k *= 1+.31*n.x-.57*abs(n.z)
                    if n.z < 0:
                        k *= .65
                    if callable(color):
                        c = color(p, n)
                    else:
                        c = color
                    k = 1+contrast*(k*(1+.36*chip)-1)
                    grain = 95 if batch == 'floor' else 92
                    row.append((p, (u0+u/grain, v0+v/grain), tint(c, k)))
                rows.append(row)
            # Outward-facing normals after the conversion from image axes.
            grid(rows if (normal != 2) == (sign > 0) else rows[::-1])


def vista():
    layer(-1250, 'sky')
    grid([[((1240*u-300,760*v-250,0), (u,v), (128,128,128))
           for u in (0, 1)] for v in (0, 1)])
    layer(-770, 'pagoda')
    # Eaves flare upward at the tips. Distant surfaces pick up amber mist.
    def haze(pos, n):
        t = max(0,min(1,(pos[1]-42)/118))
        edge = max(0, (abs(pos[0]-318)-13)/28)
        return (73+43*t+14*edge,51+36*t+10*edge,38+31*t+7*edge)
    block(318, 48, 0, 43, 200, 57, haze)
    for j, y in enumerate((-6,19,45,73,102)):
        w = 24+4.1*j
        rows = []
        for f,width,k in [(-19,.53,1),(-7,.69,1.05),(-1,.99,1),(3,1,.96),(7,.61,.93)]:
            row = []
            for i in range(-10,11):
                t = i/10
                p = (318+t*w*width,y+f-7*t**4+cos(20*t)*.7,8+width*6)
                row.append((p,(t,f/81),tint(haze(p,None),k*(1+.025*cos(20*t)))))
            rows.append(row)
        grid(rows)
        for side in (-1,1):
            tube([(318+side*w*.85,y-4,14,3),(318+side*w,y-9,14,2),
                  (318+side*(w+1),y-13,14,.3)],haze,sides=5)
        for x in (297,338):
            block(x,y-18,4,5,27,6,haze)
    for x in [297,304,332,339]:
        block(x,120,6,4,34,7,haze,contrast=.35)
    layer(-520, 'pagoda')
    def landing(p,n):
        k = 1+.14*exp(-((p[0]-321)/26)**2-((p[1]-155)/23)**2)
        return tint((128,100,88),k)
    block(319,177,0,215,91,65,landing,contrast=.08,spacing=11)
    for x in (282,355):
        block(x,141,4,19,23,15,(101,74,57))
    # Fade the nosings into the landing. Shallower spacing and reduced
    # contrast at the top leave the lower twelve treads legible.
    def step_y(i):
        return 303-12.1*i+.097*i*i
    for i in range(16):
        z = -85-i*21
        layer(z, 'pagoda' if i >= 9 else 'stone')
        top = step_y(i)
        width = 81-i*1.86
        fog = (i/15)**1.9
        shade = (24+134*fog, 17+104*fog, 17+82*fog)
        def riser(p,n):
            # Diffuse light from the landing washes over the last few steps.
            haze = .3*fog*exp(-((p[0]-314)/29)**2)
            return tint(shade,1+haze)
        visibility = min(1,((15-i)/6.4)**1.7)
        block(315, top+7, 0, width+6, 14, 24/unit, riser, 1, contrast=.5*visibility,spacing=10)
        block(315, top, .8, width+6, 3.9, 22/unit,
              lambda p,n: tint(riser(p,n),1+(.73-.56*fog)*visibility),
              1.22, contrast=.45*visibility,spacing=10)
        for side in (-1,1):
            block(315+side*(width/2+5), top-5, 1, 10, 27, 24/unit,
                  tint(shade, 1.36-.37*fog),contrast=.56)
    # Run a sloping stone stringer along each stair edge.
    layer(-85)
    for side in (-1,1):
        path = []
        for i in range(15):
            depth = -i*21/unit
            factor = 1-depth/FOCAL
            path.append((320+(-5+side*(45-.93*i+4*sin(i*.32)))*factor,
                         180+(step_y(i)-195)*factor,depth,5.3*factor))
        def rail(p,n):
            t = min(1,max(0,-p.z*unit/315))
            return tint((38+143*t,26+114*t,24+79*t),.89-.32*n.y)
        tube(path,rail,1,8)
    layer(-84)
    for x in [272,358]:
        block(x, 293, 5, 13, 32, 14, (70,52,44))
        block(x, 275, 6, 16, 6, 16, (52,39,34))
        oval((x,268,0), (7,8,7), (58,42,40))


def architecture(side):
    layer(-181, 'stone', side)
    block(136, 228, 0, 285, 168, 68, (45,29,22))
    # Shadowed niches between continuous string courses and deep corbels.
    for y,h,z,col in [(224,28,6,(99,76,53)),(207,5,9,(65,47,32)),
                       (189,13,9,(102,76,51)),(176,5,6,(61,43,31)),
                       (162,9,10,(57,37,27)),(152,6,14,(80,55,37))]:
        for i in range(2):
            block(139+i*87,y,z,86.6,h,29,tint(col,rand(.81,1.05)*(.81 if i==0 else 1)),1.45,rand(-.013,.013),.38)
    for i in range(6):
        block(121+i*24,184,7,12,56,15,(61,41,28),1.8,0,.3)
        tube([(121+i*24,165,5,4),(121+i*24,174,6,5),
              (121+i*24,180,5,4)],(58,43,32),.84,7)
    block(31, 192, 3, 59, 150, 44, (28,21,21))
    if side:
        block(31, 69, 15, 66, 162, 44, (40,29,26))
        block(31, 12, 16, 74, 28, 48, (50,35,30))
    lift = 5 if side else 0
    block(102, 126-lift, 17, 87, 184, 45, (40,25,24), 3)
    block(102, 44-lift, 18, 92, 29, 55, (53,34,26), 3, -.05 if side else .05)
    block(102, 47-lift, 21, 98, 8, 60, (45,28,22))
    # Stacked blocks at both boundaries of the playing field.
    layer(21,'stone',side,-4 if side else 4)
    for i in range(10):
        col = (32,21,20) if i<3 else (53,32,26)
        if side:
            col = tint(col,1.18)
        course = tint(col,rand(.76,1.02))
        def reflected(p,n):
            glow = exp(-((p[1]-208)/93)**2-((p[0]-26)/31)**2)
            return tuple(t+glow*b*(1 if side else .45)
                         for t,b in zip(course,(57,44,27)))
        block(-34+(17 if side else 0),-4+i*42,rand(0,4),78+rand(-3,3),41.8,47,
              reflected, 2.8, rand(-.04,.04),.36,spacing=13)


def pavement():
    layer(0,'floor')
    block(313,348,110,680,33,240,(40,25,19))
    block(313,344,115,680,5,84,(69,46,31),1.1)
    for near, depth in [(-39,79),(45,84),(112,67)]:
        x = -28+rand(-18,18)
        def sunlight(p,n):
            px, _, z = p
            k = .69+.32*exp(-((px-320)/202)**4)
            k *= 1-.095*exp(-((px-335)/72)**2-((z-83)/51)**2)
            k *= 1-.28*exp(-((px-78)/99)**2-((z+13)/65)**2)
            k *= 1+.11*exp(-((px-516)/92)**2-((z-31)/54)**2)
            k *= .49+.51*min(1,max(0,(z+84)/61))
            k *= 1-.44*exp(-((abs(px-313)-244)/71)**2-((z+35)/42)**2)
            # Ground the arch and its rubble against the stair threshold.
            k *= 1-.39*exp(-((px-313)/60)**2-((z+78)/24)**2)
            k *= .96+.04*sin(px*.039+z*.02)
            k *= 1-.55*exp(-((abs(px-313)-77)/27)**2-((z+18)/36)**2)
            k *= 1-.52*exp(-((abs(px-313)-181)/96)**2-((z+32)/67)**2)
            k *= 1-.37*exp(-((abs(abs(px-313)-163)-32)/19)**2-((z+27)/26)**2)
            if z>108 and n.z>.25:
                return tint((52,33,26),k)
            return tint((109,84,51),k*tone)
        while x < 680:
            w = rand(44,72)
            tone = rand(.95,1.05)
            block(x+w/2,338,near,w-1.3,18,depth-2.3,sunlight,1.82,rand(-.023,.023),.48,spacing=7)
            x += w
    layer(0)
    # Narrow chips crossing the courses with a sunlit edge on one side.
    for x,z,dx in [(117,2,16),(204,35,-12),(230,39,-9),(283,-18,10),
                   (337,20,7),(393,54,15),(464,9,-8),(542,65,17)]:
        path = [(x+dx*t+sin(17*t+x)*2,328.6,z+t*31,.2+.6*sin(pi*t))
                for t in (j/8 for j in range(9))]
        tube(path,(52,33,19),.77,6)
        tube([(a+1.1,b,c,r*.6) for a,b,c,r in path],(148,110,63),.72,6)

    def rubble_light(p,n):
        return tint(chip,.68+.32*max(0,-n.y))
    for i in range(136):
        s = rng.choice([-1,1])
        x = 313+s*(77+rand(-24,24) if i < 65 else rand(123,265))
        a = rand(1.2,5.6)
        z = rand(-48,22)
        chip = tint((97,78,55),rand(.55,1.28))
        block(x,329-a*.41,z,a*1.7,a,a*1.63,rubble_light,.73,rand(-.52,.52))


def pier(side):
    # The columns sit behind the lane and leave the whole sweep unobstructed.
    layer(-91, 'stone', side, -19 if side else -2)
    x = 237
    block(x,252,-7,36,163,70,(26,17,16))
    courses = [178,205,232,253,274,295,316,329]
    for j, (a,b) in enumerate(zip(courses,courses[1:])):
        def under_bridge(p,n):
            # Continuous penumbra across courses, with a second shadow
            # along the inside return and bounce at the base.
            u = min(1,max(0,(p[1]-213)/63))
            light = .3+.83*u*u*(3-2*u)
            light *= 1-.36*min(1,max(0,(p[1]-284)/35))
            light *= 1-.35*max(0,(p[0]-x)/17)
            return tint((98,77,57),light*(.95 if side else 1))
        block(x, (a+b)/2, rand(-.4,.8), 34+rand(-1,2), b-a-.9, 50,
              under_bridge,1.85,rand(-.046,.046),.43,
              contrast=.33 if j<2 else .96,spacing=6)
        if j == 3:
            relief(x, (a+b)/2, 1.15, .69 if side else .72)
    layer(-91, 'stone', side, -10 if side else -2)
    lean = -.155 if side else -.018
    for y,h,w in [(166,14,39),(145,27,39),(124,16,43)]:
        block(241+(145-y)*lean,y,0,w,h,40,tint((108,81,53),.7 if side else .89),
              2.8,lean,.32,spacing=8)
    relief(241,145,1.55,.71 if side else .92)


def relief(x,y,z,k):
    # Shallow stone rosette with chipped edges, cut from the same sandstone.
    def carved(p,n):
        return tint((114,88,61),k*(.93+.17*n[2]-.18*n[1]+.1*sin(p[0]*2+p[1])))
    for i in range(8):
        a = i*tau/8
        tube([(x+cos(a),y+sin(a),z,.62),
              (x+5*cos(a+.27),y+4*sin(a+.27),z+.5,2.9),
              (x+10*cos(a+.44),y+8*sin(a+.44),z,.7)],carved,.57,6)
    oval((x,y,z+.5),(2.3,2.1,1.5),carved,0,7,4)
    for s in (-1,1):
        tube([(x+s*6,y-3*s,z,1),(x+s*11,y-4*s,z,1.45),
              (x+s*14,y,z,1.4),(x+s*10,y+s,z,.3)],carved,.52,6)


def platforms():
    layer(0, 'deck')
    # L4 standing lines mapped to L1, all intersecting the Z=0 lane.
    block(313,183,35,175,8,98,(43,30,23))
    for x0,x1 in zip([225,240,259,286,317,348,370],[240,259,286,317,348,370,401]):
        block((x0+x1)/2,180.5,rand(39,43),x1-x0-.45,rand(10,12),106,
              tint((107,89,63),rand(.85,1.13)),1.63,rand(-.032,.032),.51)
    for x in [230,394]:
        block(x,174.4,42,20,5,69,(108,83,53),1.0)
        block(x,170,33,14,5,50,(102,80,48),.7)
    # Stepped stone returns, with a broad haunch at the bearing.
    for s in (-1,1):
        for j,(dx,w) in enumerate([(60,31),(63,23),(66,15)]):
            block(313+s*dx,188+j*5,2-j*3,w,6,45,
                  (44-j*5,30-j*3,21-j*2),1.4,.04*s,.21)
    layer(-64, 'stone')
    for i in range(5):
        block(278+i*18,167,0,17.6,16,12,tint((106,84,57),rand(.77,1.09)))
    ledge(False, [91,130,166,205], 61)
    ledge(True, [416,452,478,512,536], 54)


def ledge(right, edges, front):
    # Shared fracture paths run across the whole depth of each slab.
    # Profiles stay aligned across the gap, even where a corner has spalled.
    layer(0, 'deck')
    fractures = []
    for edge in edges:
        lean = rand(-6,6)
        fractures.append([edge+lean*(j/12-.5)+rand(-2.5,2.5) for j in range(13)])
    for i,(left,right_edge) in enumerate(zip(fractures, fractures[1:])):
        z0 = front+rand(-4,4)
        top = 245+rand(-.55,.55)
        tone = rand(.93,1.07)
        rows = []
        for j in range(13):
            row = []
            for u,drop,lit in [(0,12,.2),(0,2,.44),(.06,.3,1.14),(.2,0,1),
                               (.42,0,1),(.63,0,1),(.8,0,1),(.94,.4,.99),(1,2,.52),(1,12,.2)]:
                x = left[j]+.83+u*(right_edge[j]-left[j]-1.66)
                if right and i == len(edges)-2:
                    x -= 7*u*(j/12)**2
                elif not right and i == 0:
                    x += 13*(1-u)*(j/12)**2
                z = -58+(z0+58)*j/12+rand(-1.7,1.7)
                k = tone*lit*(1.09-.0037*abs(x-(415 if right else 204)))
                y = top+drop+rand(-.64,.64)
                row.append(((x,y,z),(x/98,z/98),tint((91,72,51),k*rand(.87,1.11))))
            rows.append(row)
        for drop,inset,lit in [(1.5,1,.94),(4,1.5,.65),(8,1,.46),(9,-1,.28)]:
            lip = []
            for (x,y,z),uv,c in rows[12]:
                lip.append(((x,max(y,top+drop+rand(-1,1)),z+inset), (uv[0],uv[1]+drop/98), tint(c,lit)))
            rows.append(lip)
        grid(rows)
    layer(0)
    center = 476 if right else 146
    block(center,256,front-11,109,6,100,(21,14,12))
    block(center,289,-63,109,58,35,(22,14,14))
    if right:
        block(center,322,6,117,14,66,(36,23,19),2)
        block(center,313,4,105,7,59,(51,36,25))
        for x in [441,511]:
            # Rounded plinths and turned neck mouldings frame the recess.
            for y,w,h in [(306,26,9),(299,22,6),(264,29,9)]:
                block(x,y,2,w,h,46,(39,26,20),2)
            tube([(x,261,-14,15),(x,269,-14,13),(x,271,-14,10),
                  (x,290,-14,10),(x,294,-14,12),(x,299,-14,12)],(41,29,22),1,16)
    else:
        for x in [107,179]:
            for j in range(3):
                block(x+rand(-3,3),271+j*22,-43,23+rand(-4,4),24,42,
                      (24,16,15),3,rand(-.12,.12),.83)
    for i in range(17):
        x = center+rand(-27,27)
        h = rand(3,10)
        block(x,(310 if right else 322)-.35*h,rand(-49,-22),rand(5,16),h,12,
              tint((55,37,29),rand(.47,.94)),1.2,rand(-.42,.42),.7)


def lion(right):
    # A three-quarter view on the left, a shorter, more oblique muzzle on
    # the right. The mane and the far shoulder are in relief behind the jaw.
    layer(-284, 'lions', right, 4 if right else 12)
    stone = (62,50,41)
    def patina(p, n):
        x,y,z = n
        rim = max(0, .88*x-.46*y-.06*z)**4 + max(0, -.92*x-.28*y)**6
        warm = max(0,.43*x-.61*y+.664*z)**9
        shade = .61+.28*max(0,z)-.18*y+.13*x
        shade *= .88+.34*exp(-((p[1]-14)/67)**2)
        shade += .42*exp(-((p[0]-211)/41)**2-((p[1]+5)/26)**2)
        shade += .22*exp(-((p[0]-209)/15)**2-((p[1]-56)/18)**2)
        # Deep shade under the chin, where the mane meets the foreleg.
        if not right:
            shade *= 1-.59*exp(-((p[0]-183)/55)**2-((p[1]-96)/34)**2)
        highlight = max(0,.33*x-.54*y+.77*z)**29
        shade *= .83+.17*cos(p[0]*.18+p[1]*.08)
        light = 1.32*rim+.72*warm+.94*highlight
        if p[1]>100:
            light *= .41
            shade *= 1.46 if right else 1.08
        # Amber skylight along the inward-facing silhouettes.
        bounce = .27*exp(-((p[0]-255)/26)**2-((p[1]-84)/57)**2)
        color = tint(stone,shade+light+bounce)
        if right:
            # Exposed scrolls on the back of the mane catch the sunset.
            edge = exp(-((p[0]-162)/24)**2-((p[1]-34)/58)**2)
            edge *= .095+.87*max(0,-.78*x-.58*y+.23*z)**4
            edge *= .72 if p[2]>29 else 1
            color = tuple(v+edge*r for v,r in zip(color,(63,47,34)))
            # Reflected sky on the inward-facing muzzle, above the lip.
            bounce = exp(-((p[0]-239)/29)**2-((p[1]-48)/20)**2)
            color = tuple(v+bounce*r for v,r in zip(color,(14,9,7)))
        return color

    oval((171,120,-13),(99,68,27),tint(stone,.56 if right else .39),.44,22,12,.047)
    tube([(138,79,2,39),(168,96,6,39),(200,114,8,28),
          (216,128,9,25),(218,143,7,12)],patina,.86,16)
    for i in range(4):
        x,y = 174+11*i,121+i*3
        tube([(x-12,y-20,14,8),(x-4,y-9,18,10),(x+4,y+3,21,8),
              (x+5,y+8,19,6),(x+6,y+11,17,2)],patina,.92,8)
    # The rear ruff fades into the foreleg behind the near cheek.
    if right:
        oval((187,69,18),(36,52,21),patina,-.41,18,12,.04)
        for i in range(4):
            x = 158+i*8
            tube([(x+11,26,24,1),(x,38+i*9,32,10),(x+4,54+i*9,33,11),
                  (x+19,67+i*9,37,8),(x+28,69+i*9,32,1)],patina,.9,12)
        # Rest the cheek on the near foreleg, in the shade of the mane.
        oval((188,88,41),(32,31,15),(35,26,22),-.38,19,10,.047)
    layer(-284, 'lions', right, -6 if right else 13, .92 if right else .36)
    oval((216,13,-8),(79,98,46),(37,29,24),-.14,20,13,.055)
    for j in range(18):
        a = tau*j/18+.11*right
        x,y = 218+63*cos(a), 10+77*sin(a)
        if right and y>48:
            continue
        oval((x,y,4),(17,24,19),patina,a+.56,16,9,.044)
        # Recess the roots of each spiral and roll their tips back into
        # the mane. Closing the ends avoids hollow tubes in profile.
        curl = [(x+(16-2*t)*cos(a+t), y+(20-2.6*t)*sin(a+t),
                 13+11*sin(.46*t), 5.7-.59*t) for t in (i*.5 for i in range(13))]
        tube(curl,patina,.9,9)
    # Cheek roll, lower jaw and dark gap between the lips.
    oval((217,17,19),(64,80,32),patina,-.18,20,12,.045)
    gap = (32,22,18)
    oval((224,63,42),(42,13,15),gap,-.41)
    oval((228,70,40),(39,19,18),patina,-.38,18,8,.055)
    for i in range(5):
        oval((202+i*10,78-i*2,39),(8,11,9),patina,-.41,11,6,.055)
    for i in range(5):
        x = 202+9*i
        oval((x,65-2*i,53),(3,5.5 if i in (0,4) else 4,3),(41,29,24),-.2,9,5)
    # A continuous cheek supports the carved ridges in profile.
    oval((183,44,34),(19,35,13),patina,-.63,18,10,.04)
    def groove(p,n):
        return tint(patina(p,n),.8)
    # Striations sweep from the orbit to the jaw.
    for i in range(3):
        tube([(164+i*7,15+i*6,30,.4),(165+i*8,41,37,5.4),
              (175+i*8,57-i*2,40+i*2,5),(189+i*7,68-i*3,42,3),
              (204+i*6,72-i*4,38,1.8),(218,74-i*3,36,.4)],groove,.88,10)
    shift = 6 if right else -1
    # Undercut eye socket with a raised lid and a burnished stone iris.
    oval((187,24,45),(18,11,10),gap,.17)
    oval((190,25,54),(8,6,5),groove,.18)
    oval((193,25,59),(3.6,4,1.7),(28,21,18))
    oval((195,23,61),(1.7,1.3,.8),(81,60,44),sides=8,rings=4)
    tube([(172,22,47,.4),(180,29,53,2.9),(189,32,56,3.1),
          (198,30,54,2.5),(203,26,51,.5)],patina,.85)
    tube([(163,29,38,1),(170,14,45,9),(183,8,51,15),
          (196,14,54,13),(207,20,51,8),(216,8,43,.4)],patina,1,14)
    tube([(166,24,44,.4),(179,15,58,3.3),(193,18,62,3.5),
          (203,23,59,2.8),(210,22,51,.4)],patina,.81)
    # Muzzle and nasal ridges. The lip turns up steeply in the side view.
    oval((211,45,48),(32,20,19),patina,.38,20,11,.042)
    oval((245+shift,45,45),(28,20,19),patina,-.41,18,10,.034)
    oval((228+shift,21,55),(31,38,19),patina,-.34,19,11,.039)
    for s in (-1,1):
        tube([(224+s*8,0,61,.6),(224+s*9,16,68,3),
              (229+s*10,31,69,2.7),(232+s*11,40,64,.4)],patina,.77)
    oval((233+shift,39,63),(23,14,10),groove,-.17,18,9,.058)
    for x in (205,247):
        tube([(x,54,57,3),(x+1,60,57,2),(x+3,66,56,.4)],(52,38,30),.85,7)
    for s in (-1,1):
        x = 233+shift+10*s
        oval((x,40,71),(5.2,3.1,1.6),gap,-.34*s,10,5)
        tube([(x-5*s,42,72,.3),(x,37,72,2),(x+5*s,37,70,1.5),
              (x+7*s,42,67,.4)],patina,.76)
    tube([(184,36,42,.3),(193,46,56,4),(206,57,61,4),
          (221,61,56,3),(232,56,53,.4)],groove)
    tube([(232,55,55,.3),(245,56,60,4),(261,49,52,3),(269,36,36,.3)],patina)


def guardian(right):
    layer(-103, 'guards', right, -14 if right else 14)
    def bronze(p,n):
        x,y,z = n
        k = .55+.23*z-.32*y+.16*x
        k += .58*max(0,.47*x-.66*y+.58*z)**16
        k += .82*max(0,-x)**8+.52*max(0,x)**7
        k *= .45+.64*exp(-((p[0]-113)/23)**2)+.33*exp(-((p[1]-229)/19)**2)
        k *= 1.22 if right else .91
        k += (1.02 if right else .8)*max(0,.86*x-.5*y)**7
        k *= .9+.1*sin(p[0]*.46+p[1]*.22)
        if p[1]<91:
            k *= .79
        rim = max(0,.91*x-.41*y)**5 * exp(-((p[1]-141)/59)**4)
        return tuple(a+rim*b for a,b in zip(tint((48,35,28),
                     k+.33*max(0,.3*x-.56*y+.77*z)**28),(29,18,8)))
    edge = (52,37,28) if right else (33,24,20)
    dark = (23,15,16)

    def gilt(p,n):
        # Polished crests over the oxidized bronze.
        return tint(bronze(p,n),1.09+.23*max(0,-n[1]))

    # Boots, bell-shaped skirt and overlapping apron mouldings.
    for s in (-1,1):
        x = 84+23*s
        tube([(x,225,0,16),(x,268,1,14),(x+s*5,286,0,16),
              (x+s*6,290,0,14)],bronze)
        oval((x+s*6,293,7),(22,12,17),bronze)
    for y,h,w,z in [(300,7,103,22),(307,8,109,26),(317,12,119,32),(326,7,126,36)]:
        block(84,y,z,w,h,78,(29,19,17),2,0,.43)
    tube([(84,136,0,31),(84,175,1,40),(84,220,1,44),
          (84,249,0,51),(84,254,0,46)],bronze,.58,24)
    # Folds return into the hem, beneath the overhanging plates.
    for s in (-1,1):
        for j in range(3):
            tube([(84+s*(18+6*j),189,21-j*2,3),(84+s*(19+6*j),215,22-j*2,5),
                  (84+s*(22+7*j),240,21-j*2,5),(84+s*(26+7*j),249,20-j*2,3)],bronze,.78)
        tube([(84+s*48,238,9,1),(84+s*36,245,19,3),
              (84+s*18,253,24,3),(84,254,24,1)],edge)
    # Rounded apron with a recessed centre below two overlapping plates.
    oval((84,213,24),(19,36,8),bronze)
    for s in (-1,1):
        for w in (14,19):
            tube([(84+s*w,190,29,1.2),(84+s*w,225,30,1.7),
                  (84+s*w*.74,230+w*.62,29,2),(84+s*w*.38,231+w,28,2),
                  (84,232+w,28,1.7)],edge,.74)
        tube([(84+s*44,239,13,1),(84+s*29,252,21,2),
              (84,256,26,2)],edge)
    for y, r in [(194,41),(177,38)]:
        tube([(84,y-23,5,r-6),(84,y-4,6,r),(84,y,6,r),
              (84,y+2,6,r-5)],bronze,.79,26)
    # Cuirass, sash, central medallion and layered shoulder wings.
    tube([(84,83,0,18),(84,105,0,41),(84,124,0,36),
          (84,153,3,33),(84,164,2,34)], bronze,.7,20)
    for y in (125,135,144,156):
        tube([(84,y-2,2,34),(84,y,2,36),(84,y+2,2,34)],edge,.75,18)
    for s in (-1,1):
        x = 84+39*s
        oval((x,136,0),(12,34,12),bronze,s*-.13)
        tube([(x+s*3,154,3,11),(x+s*6,165,7,11.5),
              (x+s*6,184,12,9),(x+s*5,189,13,8)],bronze)
        for y in (153,160,181):
            tube([(x+s*5,y-2,8,10),(x+s*5,y,8,11.8),(x+s*5,y+2,8,10)],gilt,1,10)
        oval((x+s*5,195,13),(9,14,10),bronze)
        for i in range(4):
            oval((x+s*(i*3+1),201-i,19),(2.4,7,3),bronze,.12*s,7,5)
        oval((x-s*2,191,23),(4,9,4),edge,.57*s,9,6)
        for y in [95,101]:
            tube([(84+s*14,y-7,16,6),(84+s*25,y+1,13,8),
                  (84+s*39,y+4,10,7),(84+s*50,y+4,7,5),
                  (84+s*54,y+2,6,2)],bronze,1.6,12)
            tube([(84+s*11,y-10,24,.4),(84+s*24,y-1,26,2.2),
                  (84+s*37,y+3,22,1.6),(84+s*48,y+3,16,1.3),
                  (84+s*53,y+2,8,.4)],gilt,.86,8)
        for i in range(3):
            oval((84+s*(28+8*i),103+i,26-i*3),(1.7,1.6,1.6),gilt,0,7,4)
        for y in [127,139,146,156]:
            tube([(84,y,35,1),(84+s*26,y+2,26,1.3),
                  (84+s*34,y+5,13,1.2)],dark)
    oval((84,135,31),(15,11,6),bronze)
    oval((84,134,37),(7,7,4),gilt)
    for i in range(7):
        a = i*tau/7
        oval((84+6*cos(a),134+5*sin(a),41),(2.7,1.5,1.5),gilt,a,7,4)
    # Helmet, recessed face, brow, moustache and beard.
    oval((84,76,5),(23,26,18),dark)
    oval((84,72,19),(12,18,10),bronze)
    for s in (-1,1):
        oval((84+s*16,73,10),(6,20,8),bronze,-.14*s)
        oval((84+s*6,69,29),(5,3,3),(9,7,9),-.21*s)
        oval((84+s*6,70,32),(1.6,1,1),(72,54,39),-.21*s,9,4)
        oval((84+s*6,65,29),(7,3,3),bronze,-.31*s)
        tube([(84,77,30,3),(84+s*6,79,28,3),
              (84+s*12,83,25,1)],bronze)
    tube([(68,61,19,1),(74,58,25,1.5),(84,55,26,2.4),
          (94,58,25,1.5),(100,61,19,1)],edge)
    oval((84,72,31),(2.7,5.8,4),edge)
    oval((84,87,25),(10,10,7),bronze)
    for s in (-1,0,1):
        tube([(84+s*5,80,30,3),(84+s*6,87,31,3.7),
              (84+s*5,93-abs(s),30,3),(84+s*4,96-abs(s),28,.4)],bronze,.84)
    tube([(84,31,5,.4),(84,42,5,7),(84,49,5,14),
          (84,59,5,21),(84,62,5,23),(84,64,5,18)],bronze,1,20)
    tube([(84,40,12,.5),(84,49,20,2.6),(84,59,26,3),
          (84,64,29,.4)],edge)


def blossoms():
    layer(0,'flowers')
    for u,v,size,aspect,z in [(179,314,11,1,4),(265,304,9,.55,-13),
                              (417,293,10,.86,10),(421,315,6,.9,4),
                              (574,319,9,1,5),(0,347,10,.84,91)]:
        x = 320+(u-320)*(1-z/FOCAL)
        y = 180+(v-180)*(1-z/FOCAL)
        # Broken stone and leaves gathered around each stem.
        foot = 329
        for s in (-1,1):
            oval((x+s*4,foot-2,z+1),(6,3,3),(63,49,30),s*.23,8,4,.19)
            oval((x+s*4,foot-5,z+2),(5,1.8,1.2),(54,48,25),-s*.58,7,3)
        for i in range(6):
            oval((x+rand(-6,6),foot-rand(2,9),z),(5,2,2),(49,40,27),rand(-1,1),7,4,.14)
        tube([(x+2,foot,z,.54),(x-2,(y+foot)/2,z,.45),(x,y,z,.3)], (34,25,18),1,6)
        for j in range(19):
            a = j*tau/19
            r = size*rand(.55,.68)
            pos = (x+r*cos(a)*aspect,y+r*sin(a),z+rand(0,.9))
            oval(pos, (size*.42*aspect, size*.103, .84),
                 tint((167,118,136),rand(.82,1.12)),a,6,3)
        oval((x,y,z+2),(size*.16*aspect,size*.16,1.3),(181,143,103))
    layer(0,'petals')
    for i in range(104):
        x, y, z = rand(25,615),rand(-16,330),rand(-85,54)
        size = rand(1.4,3.25)
        oval((x,y,z),(size,size*rand(.36,.57),size*.3),
             tint((212,139,157),rand(.82,1.14)),rand(-pi,pi),8,4)


def pendulum():
    layer(0,'pendulum')
    block(301,189,6,18,11,15,(43,29,23))
    oval((301,189,7),(7,7,3),(76,54,38),0,14,6)
    oval((301,189,10),(4,4,2),(41,28,20),0,8,5)
    block(301,244,2.6,6.2,111,5.2,(60,42,31),1.33)
    block(298.6,244,2.8,1.2,106,2,(113,82,53),.35)
    block(301,289,6,12,12,13,(72,49,33),1.8)
    for y in (284,290):
        block(301,y,7,13,3,14,(91,64,42),1)
    # Lathed drum, turned lip, dark studs and rounded cap.
    y = 311
    rows = []
    for radius,z,tone in [(0,-16,.48),(18,-16,.47),(21,-13,.66),(21,9,.73),
                          (20.6,12,.9),(19.7,13,1.58),(18.5,13,1.1),
                          (18,10,.46),(17,10,.38),(16.7,12,1.27),
                          (16,12,.96),(14,13,.99),(12,14,.94),(10,14.5,.90),
                          (7,15,.92),(4,15.5,.91),(.01,16,.89)]:
        row = []
        for i in range(49):
            a = tau*i/48
            dx,dy = radius*cos(a),radius*sin(a)
            shine = exp(-((dx-6)/2.8)**2-((dy+12)/1.7)**2)
            finish = tone
            if z>=12 and radius>1:
                hammer = sin(13*a+radius)*cos(7*a-radius*1.3)
                finish += .07*hammer
                z_face = z+.29*hammer
            else:
                z_face = z
            if 18 < radius <= 20.6:
                finish *= 1.02+.33*cos(2*a+1)+.2*sin(4*a)
            color = tint((81,58,45),finish*(.97-.07*sin(a)+shine*2.28))
            row.append(((301+dx,y+dy,z_face), (i/48,radius/26),color))
        rows.append(row)
    grid(rows)
    for i in range(8):
        a = tau*i/8
        oval((301+14*cos(a),y+14*sin(a),13.4),(1.12,1.12,1.2),(63,39,28),0,8,5)


def carve_light(points, faces, colors):
    # Bake short-range occlusion under overlapping scales, brows and curls.
    tree = BVHTree.FromPolygons(points,faces)
    rays = [Vector((cos(i*2.4),-.2-.14*i,sin(i*2.4))).normalized() for i in range(12)]
    for i, point in enumerate(points):
        start = Vector(point)
        hits = sum(tree.ray_cast(start+.012*d,d,.31)[0] is not None for d in rays)
        colors[i] = (*tint(colors[i][:3],1.14-.056*hits),255)


def export():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name, (points, uv, colors, faces) in batches.items():
        if name in ('guards','lions'):
            carve_light(points,faces,colors)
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
    bpy.ops.export_scene.gltf(filepath=str(OUT/'lion_temple.glb'),export_format='GLB',
        export_normals=False,export_materials='NONE',export_vertex_color='ACTIVE',export_animations=False,
        export_cameras=False,export_lights=False,export_yup=True)


textures()
vista()
for side in [False, True]:
    lion(side)
    architecture(side)
    guardian(side)
    pier(side)
pavement()
platforms()
blossoms()
pendulum()
export()
