"""Build Lion Temple from the L1/L4 measurements, without reading images.

blender -b -t 4 --python-exit-code 1 -P game/tools/blender/build_stage_lion.py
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
    stone = 128+1.02*stain-46*pits+27*np.roll(pits, -2, axis=0)
    # Fissures with a sunlit lip, warped so seams do not repeat in rows.
    rock = noise(6)+.14*noise(32)+.032*noise(92)
    cuts = np.exp(-260*rock**2)*np.clip(dust+.55,0,1)
    stone += 32*np.roll(cuts, -3, axis=0)-68*cuts
    save('stone', np.stack((stone, stone-3*dust, stone-7*dust), 2))
    patina = .81*stain+9*noise(18,49)-31*pits-36*cuts
    save('carving', np.stack((128+patina-4*dust,128+patina,128+patina+4*dust),2))
    save('metal', 128+12*noise(8)+16*noise(125, 57)+14*noise(425)-49*pits)
    # Amber sky and centre light behind the pagoda. UV range extends well
    # beyond L1 for the lateral camera positions.
    u, v = x*1240-300, y*760-250
    clouds = 3*noise(13, 6)+1.4*noise(38, 15)+noise(90, 60)
    glow = np.exp(-((u-325)/114)**2-((v-121)/76)**2)
    gradient = [np.interp(v, [-250, 0, 92, 205, 510], channel)
                for channel in ((173,255,255,172,98), (88,180,173,114,69), (55,137,124,72,60))]
    save('sky', np.stack([a+clouds+b*glow for a, b in zip(gradient, (22,80,63))], 2))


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
                y += 4
                x, z = 216+(x-216)*cos(turn)+(z-15)*sin(turn), 15+(z-15)*cos(turn)-(x-216)*sin(turn)
            x = (640-x if mirror else x)+offset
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
            uv = (p[0]/640, p[1]/360) if batch == 'petals' else (i/sides, j/rings)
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


def block(x, y, z, w, h, d, color, bevel=1.4, tilt=0, wear=.18):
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
                div = max(1,min(8,int(a/(7 if batch in ('deck','floor') else 16))))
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
                        chip -= .92*max(0,cos(1.21*u+v+y)-.48)
                    dx, dy, dz = Vector(core)+n*(radius+chip)
                    p = (x+dx-tilt*dy, y+dy+tilt*dx, z+dz-half[2])
                    k = 1+.23*max(0, -n.y)-.41*max(0, n.y)-.31*abs(n.x)
                    if n.y < -.1 and n.z > .1:
                        k += .31
                    if n.z < 0:
                        k *= .65
                    if callable(color):
                        c = color(p, n)
                    else:
                        c = color
                    row.append((p, (u0+u/92, v0+v/92), tint(c, k*(1+.36*chip))))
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
        return (81+49*t,62+45*t,46+39*t)
    block(318, 48, 0, 43, 200, 57, haze)
    for j, y in enumerate((-6,19,45,73,106)):
        w = 22+4.36*j
        rows = []
        for f,width,k in [(-19,.53,1),(-7,.69,1.05),(-1,.99,1),(3,1,.96),(7,.61,.93)]:
            row = []
            for i in range(-10,11):
                t = i/10
                p = (318+t*w*width,y+f-9*t**4+cos(20*t)*.7,8+width*6)
                row.append((p,(t,f/81),tint(haze(p,None),k*(1+.025*cos(20*t)))))
            rows.append(row)
        grid(rows)
        for side in (-1,1):
            tube([(318+side*w*.85,y-4,14,3),(318+side*w,y-9,14,2),
                  (318+side*(w+1),y-16,14,.3)],haze,sides=5)
        for x in (297,338):
            block(x,y-18,4,5,27,6,haze)
    for x in [297,304,332,339]:
        block(x,120,6,4,34,7,haze)
    layer(-520, 'pagoda')
    block(319,177,0,215,91,65,(132,104,84))
    for x in (282,355):
        block(x,141,4,19,23,15,(101,74,57))
    # Each tread runs back from its nose to the riser behind.
    for i in range(16):
        z = -85-i*21
        layer(z)
        top = 303-10.65*i
        width = 81-i*1.86
        fog = (i/15)**1.8
        shade = (21+134*fog, 16+113*fog, 16+91*fog)
        block(315, top+7, 0, width+6, 14, 24/unit, shade, 1)
        block(315, top, .8, width+6, 3.5, 22/unit,
              tint(shade, 1.84-.88*fog), .62)
        for side in (-1,1):
            block(315+side*(width/2+5), top-5, 1, 10, 27, 24/unit,
                  tint(shade, 1.36-.37*fog))
    # Run a sloping stone stringer along each stair edge.
    layer(-85)
    for side in (-1,1):
        path = []
        for i in range(15):
            depth = -i*21/unit
            factor = 1-depth/FOCAL
            path.append((320+(-5+side*(45-.93*i))*factor,
                         180+(108-10.65*i)*factor,depth,5.3*factor))
        def rail(p,n):
            t = min(1,max(0,-p.z*unit/315))
            return tint((42+101*t,31+91*t,32+76*t),.82-.25*n.y)
        tube(path,rail,1,8)
    layer(-84)
    for x in [272,358]:
        block(x, 293, 5, 13, 32, 14, (70,52,44))
        block(x, 275, 6, 16, 6, 16, (52,39,34))
        oval((x,268,0), (7,8,7), (58,42,40))


def architecture(side):
    layer(-181, 'stone', side)
    block(136, 228, 0, 285, 168, 68, (31,21,20))
    # Shadowed niches between continuous string courses and deep corbels.
    for y,h,z,col in [(224,28,6,(99,76,53)),(207,5,9,(65,47,32)),
                       (189,13,9,(102,76,51)),(176,5,6,(61,43,31)),
                       (162,9,10,(57,37,27)),(152,6,14,(80,55,37))]:
        for i in range(2):
            block(139+i*87,y,z,86.6,h,29,tint(col,rand(.81,1.05)*(.81 if i==0 else 1)),1.45,rand(-.013,.013),.38)
    for i in range(6):
        block(121+i*24,184,4,12,56,15,(47,33,26),1.8,0,.3)
    block(31, 192, 3, 59, 150, 44, (28,21,21))
    if side:
        block(31, 69, 15, 66, 162, 44, (40,29,26))
        block(31, 12, 16, 74, 28, 48, (50,35,30))
    block(102, 126, 17, 87, 184, 45, (40,25,24), 3)
    block(102, 44, 18, 92, 29, 55, (53,34,26), 3, -.05 if side else .05)
    block(102, 47, 21, 98, 8, 60, (45,28,22))
    # Stacked blocks at both boundaries of the playing field.
    layer(21,'stone',side)
    for i in range(10):
        col = (32,21,20) if i<3 else (53,32,26)
        if side:
            col = tint(col,1.18)
        block(-34+(17 if side else 0),-4+i*42,rand(0,4),78+rand(-3,3),41.8,47,
              tint(col,rand(.77,1.09)), 2.8, rand(-.04,.04),.36)


def pavement():
    layer(0,'floor')
    block(313,348,94,680,33,240,(36,23,20))
    for near, depth in [(-39,79),(37,76),(96,59)]:
        x = -28+rand(-18,18)
        def sunlight(p,n):
            px, _, z = p
            k = .71+.29*exp(-((px-310)/223)**4)
            k *= .96+.04*sin(px*.039+z*.02)
            k *= 1-.55*exp(-((abs(px-313)-77)/27)**2-((z+18)/36)**2)
            k *= 1-.78*exp(-((abs(px-313)-181)/96)**2-((z+32)/67)**2)
            k *= 1-.52*exp(-((abs(abs(px-313)-163)-32)/19)**2-((z+27)/26)**2)
            if z>94 and n.z>.25:
                return tint((41,27,22),k)
            return tint((108,89,54),k*tone)
        while x < 680:
            w = rand(44,72)
            tone = rand(.89,1.08)
            block(x+w/2,338,near,w-1.12,18,depth-1.14,sunlight,2.15,rand(-.017,.017),.49)
            x += w
    layer(0)
    for i in range(136):
        s = rng.choice([-1,1])
        x = 313+s*(77+rand(-24,24) if i < 65 else rand(123,265))
        a = rand(1.2,5.6)
        block(x,329-a*.46,rand(-48,22),a*1.7,a,a*1.63,
              tint((97,78,55),rand(.55,1.28)),.73,rand(-.52,.52))


def pier(side):
    # The columns sit behind the lane and leave the whole sweep unobstructed.
    layer(-10, 'stone', side, -13 if side else 0)
    x = 237
    block(x,252,-7,36,163,70,(26,17,16))
    for j, (a,b) in enumerate(zip([178,205,232,253,274,295,316],
                                  [205,232,253,274,295,316,329])):
        k = [.34,.38,.67,.96,1.12,.96,.77][j]*(.77 if side else 1)
        def under_bridge(p,n):
            # Occlusion rolls off from the soffit and the recessed inside edge.
            t = min(1,max(0,(p[1]-187)/59))
            light = .96+.21*t-.35*max(0,(p[0]-x)/17)
            return tint((98,77,57),k*light)
        block(x, (a+b)/2, rand(-.4,.8), 33+rand(-1,2), b-a-.4, 50,
              under_bridge,1.85,rand(-.056,.056),.53)
        if j in (2,3,4):
            relief(x, (a+b)/2, 1.15, k*.78)
    layer(-80, 'stone', side, -8 if side else 0)
    for y,h,w in [(166,14,39),(145,27,38),(125 if side else 122,15,45)]:
        block(241,y,0,w,h,40,tint((104,83,55),.62 if side else .91),1.8,-.18 if side else 0)
    relief(241,145,.95,.61 if side else .94)
    block(241,125 if side else 122,2,46,5,45,(105,83,55),1,-.19 if side else 0)


def relief(x,y,z,k):
    # Raised gilt lotus, with a worn central boss and turned stems.
    gold = tint((154,124,78),k)
    for i in range(8):
        a = i*tau/8
        tube([(x+cos(a),y+sin(a),z,.62),
              (x+5*cos(a+.27),y+4*sin(a+.27),z+.5,2.2),
              (x+8*cos(a+.44),y+6*sin(a+.44),z,.32)],gold,.57,6)
    oval((x,y,z+.5),(2.3,2.1,1.5),gold,0,7,4)
    for s in (-1,1):
        tube([(x+s*6,y-3*s,z,1),(x+s*11,y-4*s,z,1.45),
              (x+s*14,y,z,1.4),(x+s*10,y+s,z,.3)],gold,.52,6)


def platforms():
    layer(0, 'deck')
    # L4 standing lines mapped to L1, all intersecting the Z=0 lane.
    block(313,183,35,175,8,98,(43,30,23))
    for x0,x1 in zip([225,240,259,286,317,348,370],[240,259,286,317,348,370,401]):
        block((x0+x1)/2,180.5,rand(39,43),x1-x0-.45,rand(10,12),106,
              tint((107,93,67),rand(.85,1.13)),1.63,rand(-.032,.032),.51)
    for x in [230,394]:
        block(x,174.4,42,20,5,69,(108,83,53),1.0)
        block(x,170,33,14,5,50,(102,80,48),.7)
    layer(-64, 'stone')
    for i in range(5):
        block(278+i*18,165,0,17.6,20,12,tint((89,71,49),rand(.77,1.09)))
    for s in (-1,1):
        layer(0,'deck')
        center = 313+s*163
        for z in [69,32,-5]:
            for i in range(4):
                x = center+29*(i-1.5)+s
                c = tint((77,63,49),rand(.79,1.15))
                if (x-center)*s < -31:
                    c = tint(c,.55)
                def shelf(p,n):
                    return tint(c,.57+.49*max(0,-n.y))
                block(x,250+rand(-.48,.48),z+rand(-2,2),28.44,9,37,shelf,
                      2.1,rand(-.046,.046),.66)
        layer(0)
        block(center+s,256,55,113,9,96,(18,14,14))
        for x in [center-34,center+34]:
            for k in range(3):
                block(x,275+k*21,-20,18,21,39,tint((33,26,26),.73+.18*k))
            block(x,322,-17,23,14,42,(32,25,22))
            block(x,265,-17,30,14,45,(23,16,17))


def lion(right):
    # A three-quarter view on the left, a shorter, more oblique muzzle on
    # the right. The mane and the far shoulder are in relief behind the jaw.
    layer(-284, 'lions', right, 7 if right else 12)
    stone = (63,52,44)
    def patina(p, n):
        x,y,z = n
        rim = max(0, .88*x-.46*y-.06*z)**4 + max(0, -.92*x-.28*y)**6
        warm = max(0,.43*x-.61*y+.664*z)**9
        shade = .52+.42*max(0,z)-.22*y+.22*x
        shade *= .76+.51*exp(-((p[1]-24)/67)**2)
        shade += .51*exp(-((p[0]-209)/15)**2-((p[1]-56)/18)**2)
        highlight = max(0,.33*x-.54*y+.77*z)**29
        shade *= .83+.17*cos(p[0]*.18+p[1]*.08)
        light = 2.05*rim+.77*warm+1.26*highlight
        if p[1]>100:
            light *= .41
            shade *= 1.36 if right else .98
        # Amber skylight along the inward-facing silhouettes.
        bounce = .27*exp(-((p[0]-255)/26)**2-((p[1]-84)/57)**2)
        return tint(stone,shade+light+bounce)

    oval((171,120,-13),(99,68,27),tint(stone,.56),.44,22,12,.047)
    tube([(138,79,2,39),(168,96,6,39),(200,114,8,28),
          (216,128,9,25),(218,143,7,12)],patina,.86,16)
    for i in range(4):
        x,y = 174+11*i,121+i*3
        tube([(x-12,y-20,14,8),(x-4,y-9,18,10),(x+4,y+3,21,8),
              (x+5,y+8,19,6),(x+6,y+11,17,2)],patina,.92,8)
    layer(-284, 'lions', right, -5 if right else 12, .89 if right else .34)
    oval((216,13,-8),(75,111,38),(29,22,21),-.14,20,13,.055)
    for j in range(18):
        a = tau*j/18+.11*right
        x,y = 218+60*cos(a), 12+87*sin(a)
        oval((x,y,4),(17,24,19),patina,a+.56,14,9,.08)
        tube([(x+(14-1.9*t)*cos(a+t),y+(19-2*t)*sin(a+t),17+2*t,6-t*.74)
              for t in (0,1,2,3,4,5)],patina,.82,7)
    # Cheek roll, lower jaw and dark gap between the lips.
    oval((217,17,19),(58,74,28),patina,-.18,20,12,.045)
    oval((222,65,39),(42,23,14),(31,24,22),-.47)
    oval((228,78,35),(34,18,16),patina,-.39,16,8,.08)
    for i in range(5):
        oval((202+i*10,83-i*2,39),(8,12,9),patina,-.41,11,6,.08)
    for i in range(5):
        x = 202+9*i
        oval((x,68-2*i,49),(3.3,6.5 if i in (0,4) else 4,3),(59,45,36),-.2,9,5)
    tube([(180,30,37,7),(186,48,40,8),(196,64,41,8),
          (218,76,40,6),(240,69,44,3)],patina,1,12)
    # The profile at screen right exposes the brow and curl of the lip.
    shift = 8 if right else -1
    oval((187,8,44),(17,15,11),(36,27,23),-.34)
    oval((190,8,52),(9,8,6),patina)
    tube([(166,21,36,3),(170,3,47,12),(187,-11,49,14),
          (207,-13,45,11),(217,1,47,5)],patina,1,14)
    oval((214,47,47),(29,22,18),patina,.45,16,9,.102)
    oval((245+shift,49,45),(25,22,18),patina,-.44,16,10,.04)
    oval((228+shift,23,56),(27,32,15),patina,-.45,19,11,.043)
    oval((234+shift,36,61),(20,14,9),patina,-.25,14,8,.092)
    for x in (205,247):
        tube([(x,56,57,3),(x+1,61,57,2),(x+3,66,56,.4)],(86,70,55),.85,7)
    for x in (225,244):
        oval((x+shift,41,68),(4,1.8,1.6),(36,29,22),-.31,8,5)
    tube([(192,49,51,4),(203,58,59,5),(221,63,56,4),(232,60,53,1)],patina)
    tube([(233,49,53,2),(245,52,57,5),(260,49,48,4),(269,39,37,2)],patina)


def guardian(right):
    layer(-103, 'guards', right, -10 if right else 3)
    def bronze(p,n):
        x,y,z = n
        k = .55+.23*z-.32*y+.16*x
        k += .58*max(0,.47*x-.66*y+.58*z)**16
        k += .82*max(0,-x)**8+.52*max(0,x)**7
        k *= .45+.64*exp(-((p[0]-113)/23)**2)+.33*exp(-((p[1]-229)/19)**2)
        k *= 1.15 if right else .99
        k += (1.02 if right else .8)*max(0,.86*x-.5*y)**7
        k *= .9+.1*sin(p[0]*.46+p[1]*.22)
        if p[1]<91:
            k *= .93
        return tint((55,45,38), k+.49*max(0,.3*x-.56*y+.77*z)**28)
    edge = (63,49,37) if right else (45,33,29)
    dark = (23,15,16)
    # Boots, bell-shaped skirt and overlapping apron mouldings.
    for s in (-1,1):
        x = 84+23*s
        tube([(x,225,0,16),(x,268,1,14),(x+s*5,286,0,16),
              (x+s*6,302,0,14)],bronze)
        oval((x+s*6,303,7),(25,10,17),bronze)
    block(84,314,23,102,10,60,(35,24,20))
    tube([(84,136,0,31),(84,175,1,40),(84,220,1,44),
          (84,249,0,51),(84,254,0,46)],bronze,.58,24)
    for s in (-1,1):
        for index in range(2):
            x = 84+s*(15+index*7)
            tube([(x,182,29,2),(x+s,213,29,2.3),(x,239,29,2),
                  (x-s*5,247,25,3),(84,251-index*5,26,2)],edge,.67)
        tube([(84+s*22,194,26,6),(84+s*27,216,26,6),
              (84+s*37,228,20,5),(84+s*48,231,12,2)],bronze,.8)
        tube([(84+s*33,249,14,2),(84+s*19,254,26,2),
              (84,256,26,2)],edge)
        tube([(84+s*14,159,22,3),(84+s*21,176,29,3),
              (84+s*27,195,27,3)],edge)
        for y in [162, 191]:
            tube([(84,y,36,1),(84+s*28,y+1,29,1),
                  (84+s*42,y-1,14,1)],dark)
    for y, r in [(178,38),(194,42)]:
        tube([(84,y-19,4,r-6),(84,y-3,4,r),(84,y,4,r),
              (84,y+2,4,r-5)],bronze,.68,20)
        for i in range(3):
            x = 84+s*(11+9*i)
            tube([(x,165,32,1),(x+s*4,185,33,1.5),(x+s*6,197,31,.65)],
                 bronze,.58,6)
        for y in (161,194):
            for i in range(4):
                oval((84+s*(5+i*8),y,33-i*1.4),(1.3,1.1,1.1),edge,0,6,3)
    # Cuirass, sash, central medallion and layered shoulder wings.
    tube([(84,83,0,18),(84,105,0,41),(84,124,0,36),
          (84,153,3,33),(84,164,2,34)], bronze,.7,20)
    for y in (125,135,144,156):
        tube([(84,y-2,2,34),(84,y,2,36),(84,y+2,2,34)],edge,.75,18)
    for s in (-1,1):
        x = 84+41*s
        oval((x,136,0),(15,34,13),bronze,s*-.13)
        tube([(x+s*3,154,3,13),(x+s*6,165,7,14),
              (x+s*6,184,12,11),(x+s*5,189,13,9)],bronze)
        for y in (153,160,181):
            tube([(x+s*5,y-2,8,12),(x+s*5,y,8,14),(x+s*5,y+2,8,12)],bronze,1,10)
        oval((x+s*5,195,13),(9,14,10),bronze)
        for i in range(4):
            oval((x+s*(i*3+1),201-i,19),(2.4,7,3),bronze,.12*s,7,5)
        oval((x-s*2,191,23),(4,9,4),edge,.57*s,9,6)
        for y in [95,101]:
            tube([(84+s*16,y-6,16,7),(84+s*29,y+1,13,9),
                  (84+s*48,y+4,9,8),(84+s*66,y+3,6,1)],bronze,1.6,12)
        tube([(84+s*6,94,18,2),(84+s*21,102,25,2.4),
              (84+s*36,105,24,1.7),(84+s*52,106,15,1)],edge)
        tube([(84+s*10,85,23,1),(84+s*25,96,25,2.2),
              (84+s*36,99,26,1),(84+s*54,102,21,.8)],edge)
        for y in [127,139,146,156]:
            tube([(84,y,35,1),(84+s*26,y+2,26,1.3),
                  (84+s*34,y+5,13,1.2)],dark)
    oval((84,135,31),(18,12,6),bronze)
    oval((84,134,37),(8,7,4),bronze)
    for i in range(7):
        a = i*tau/7
        oval((84+6*cos(a),134+5*sin(a),41),(2.7,1.5,1.5),bronze,a,7,4)
    # Helmet, recessed face, brow, moustache and beard.
    oval((84,76,5),(23,26,18),dark)
    oval((84,72,19),(14,19,11),bronze)
    for s in (-1,1):
        oval((84+s*16,73,10),(6,20,8),bronze,-.14*s)
        oval((84+s*6,69,29),(5,3,3),(9,7,9),-.21*s)
        oval((84+s*6,70,32),(2.2,.8,1),bronze,-.21*s,9,4)
        oval((84+s*6,65,29),(7,3,3),bronze,-.31*s)
        tube([(84,77,30,3),(84+s*6,79,28,3),
              (84+s*12,83,25,1)],bronze)
    tube([(68,61,19,1),(74,58,25,1.5),(84,55,26,2.4),
          (94,58,25,1.5),(100,61,19,1)],edge)
    oval((84,72,31),(3,6,4),bronze)
    tube([(84,80,24,10),(84,90,24,8),(84,99,29,4),
          (85,105,31,1)],bronze,.84)
    tube([(84,36,5,1),(84,41,5,10),(84,49,5,16),
          (84,59,5,21),(84,62,5,23),(84,64,5,18)],bronze,1,20)
    oval((84,38,6),(6,6,6),bronze)
    tube([(84,40,12,.5),(84,49,20,2.6),(84,59,26,3),
          (84,64,29,.4)],edge)


def blossoms():
    layer(0,'flowers')
    for u,v,size,aspect,z in [(179,313,11,1,4),(265,302,9,.55,-13),
                              (417,290,10,.86,10),(421,315,6,.9,4),
                              (574,319,9,1,-17),(0,347,10,.84,6)]:
        x = 320+(u-320)*(1-z/FOCAL)
        y = 180+(v-180)*(1-z/FOCAL)
        tube([(x+2,329,z,1.1),(x-2,y+9,z,.8),(x,y,z,.4)], (45,40,19),1,6)
        for j in range(19):
            a = j*tau/19
            r = size*rand(.49,.71)
            pos = (x+r*cos(a)*aspect,y+r*sin(a),z+rand(0,.9))
            oval(pos, (size*.39*aspect, size*.149, 1.2),
                 tint((195,141,157),rand(.84,1.16)),a,6,3)
        oval((x,y,z+2),(size*.24*aspect,size*.24,2),(193,140,74))
    layer(0,'petals')
    for i in range(196):
        x, y, z = rand(25,615),rand(-16,330),rand(-85,54)
        size = rand(.94,2.96)
        oval((x,y,z),(size,size*rand(.35,.82),size*.3),
             tint((195,140,158),rand(.7,1.29)),rand(-pi,pi),4,2)


def pendulum():
    layer(0,'pendulum')
    block(301,189,6,15,8,13,(46,33,26))
    oval((301,189,7),(5,5,2),(78,57,39),0,9,5)
    block(301,244,2.6,6.2,111,5.2,(60,42,31),1.33)
    block(298.6,244,2.8,1.2,106,2,(113,82,53),.35)
    block(301,294,4,10,10,9,(95,68,44))
    # Lathed drum, turned lip, dark studs and rounded cap.
    y = 311
    rows = []
    for radius,z,tone in [(0,-16,.48),(18,-16,.47),(21,-13,.66),(21,9,.73),
                          (20.5,11,1.3),(19.2,11,1.43),(18,10,.63),
                          (16,12,1),(12,14,1.06),(7,15,1.08),(.01,16,1)]:
        row = []
        for i in range(49):
            a = tau*i/48
            dx,dy = radius*cos(a),radius*sin(a)
            shine = exp(-((dx-9)/3.5)**2-((dy+10)/2.5)**2)
            finish = tone
            if 18 <= radius <= 20.5:
                finish = 1.29+.66*cos(2*a+1)+.36*sin(4*a)
            color = tint((75,55,44),finish*(.91-.08*sin(a)+shine*2.28))
            row.append(((301+dx,y+dy,z), (i/48,radius/26),color))
        rows.append(row)
    grid(rows)
    for i in range(8):
        a = tau*i/8
        oval((301+14*cos(a),y+14*sin(a),13),(1.4,1.4,1.45),(63,39,28),0,8,5)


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
