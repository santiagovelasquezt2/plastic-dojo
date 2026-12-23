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
    stone += 26*np.roll(cuts, -3, axis=0)-52*cuts
    # Raking sunlight catches the high side of small changes in stone relief.
    relief = np.roll(stain,-1,axis=0)-np.roll(stain,1,axis=0)
    stone += np.clip(.85*relief,-14,21)
    save('stone', np.stack((stone, stone-3*dust, stone-7*dust), 2))
    patina = .61*stain+8*noise(18,49)-28*pits-31*cuts
    save('carving', np.stack((128+patina-4*dust,128+patina,128+patina+4*dust),2))
    save('metal', 128+9*noise(8)+17*noise(65, 57)+9*noise(425)-38*pits+29*np.roll(pits,3,axis=0))
    # Amber sky and centre light behind the pagoda. UV range extends well
    # beyond L1 for the lateral camera positions.
    u, v = x*1240-300, y*760-250
    clouds = 3*noise(13, 6)+1.4*noise(38, 15)+noise(90, 60)
    glow = np.exp(-((u-325)/114)**2-((v-121)/76)**2)
    gradient = [np.interp(v, [-250, 0, 92, 205, 510], channel)
                for channel in ((173,251,241,172,98), (87,183,150,110,68), (48,121,96,69,58))]
    # Scattered light on the open eastern horizon.
    amber = np.exp(-((u-520)/102)**2-((v-21)/96)**2)
    glow += .86*np.exp(-((u-352)/66)**2-((v-112)/36)**2)
    save('sky', np.stack([a+clouds+b*glow+c*amber
                          for a,b,c in zip(gradient, (29,55,55), (0,21,23))], 2))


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
    radius = min(bevel, min(half)*.87)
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
                        k *= 1+.22*n.x-.35*abs(n.z)
                    if n.z < 0:
                        k *= .65
                    if callable(color):
                        c = color(p, n)
                    else:
                        c = color
                    k = 1+contrast*(k*(1+.36*chip)-1)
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
        return (72+35*t+10*edge,52+26*t+7*edge,36+22*t+5*edge)
    block(318, 48, 0, 52, 200, 57, haze, contrast=.14)
    for j, y in enumerate((6,26,48,72,98)):
        w = 32+4.1*j
        rows = []
        for f,width,k in [(-17,.43,1.1),(-6,.64,1.08),(0,.99,1),(3,1,.91),(5,.58,.89)]:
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
        for x in (302,334):
            block(x,y-18,4,5,27,6,haze)
    for x in [297,303,333,339]:
        block(x,120,6,6,34,7,haze,contrast=.1)
    layer(-520, 'pagoda')
    def landing(p,n):
        k = 1+.12*exp(-((p[0]-321)/26)**2-((p[1]-155)/23)**2)
        return tint((102,70,55),k)
    block(319,177,0,215,91,65,landing,contrast=.08,spacing=11)
    for x in (282,355):
        block(x,139,4,20,25,15,(101,74,57))
    # Fade the nosings into the landing. Shallower spacing and reduced
    # contrast at the top leave the lower twelve treads legible.
    def step_y(i):
        return 295-12.0*i+.117*i*i+.32*sin(i*1.5)
    for i in range(16):
        z = -85-i*21
        layer(z, 'pagoda' if i >= 9 else 'stone')
        top = step_y(i)
        width = 81-i*1.86
        fog = (min(i,12)/15)**1.95
        shade = (27+140*fog, 19+117*fog, 18+96*fog)
        def riser(p,n):
            # Diffuse light from the landing washes over the last few steps.
            haze = .48*fog*exp(-((p[0]-314)/25)**2)
            pool = exp(-((p[0]-315)/28)**2)
            return tint(shade, (1.07+haze)*(.84+.16*pool+.07*cos(p[0]*.24+i)+.05*sin(i*1.87)))
        visibility = min(1,((15-i)/9.5)**2.5)
        block(315, top+7, 0, width+6, 14, 24/unit, riser, 1, contrast=.5*visibility,spacing=10)
        block(315, top, .8, width+6, 2.95, 22/unit,
              lambda p,n: tint(riser(p,n),1+(.77-.7*fog)*visibility),
              1.03, wear=.29, contrast=.61*visibility,spacing=10)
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
                         180+(step_y(i)-195)*factor,depth,5.9*factor))
        def rail(p,n):
            t = min(1,max(0,-p.z*unit/315))
            return tint((34+122*t,22+94*t,20+77*t),.86-.29*n.y)
        tube(path,rail,1,8)
    layer(-84)
    for x in [272,358]:
        block(x, 293, 5, 13, 32, 14, (70,52,44))
        block(x, 275, 6, 16, 6, 16, (52,39,34))
        oval((x,268,0), (7,8,7), (58,42,40))


def architecture(side):
    layer(-181, 'stone', side)
    block(136, 228, 0, 285, 168, 68, (45,29,22))
    # Recessed joints in staggered courses. A worn projecting sill casts
    # shade onto the blocks below, with light reflected from the paving.
    for row,(y,h,z,col) in enumerate([
            (231,15,6,(89,63,41)),(217,14,8,(112,80,53)),
            (202,15,5,(58,39,29)),(188,13,13,(111,85,53)),
            (174,15,5,(75,55,37)),(163,7,10,(51,31,22)),
            (154,11,14,(68,44,29))]):
        x = 82 if row%2 else 102
        while x < 269:
            w = min(270-x,rand(26,47) if row in (2,4) else rand(44,74))
            if 270-x-w < 12:
                w = 270-x
            tone = rand(.84,1.06)
            def masonry(p,n):
                wash = .46+.51*exp(-((p[0]-209)/54)**2)
                shade = 1-.34*exp(-((p[1]-194)/6)**2)
                return tint(col,tone*wash*shade)
            block(x+w/2,y,z+rand(-.55,.55),w-.48,h-.36,26,
                  masonry,1.95,rand(-.024,.024),.34,contrast=.68,spacing=8)
            if row in (2,4):
                # Shallow lozenge carved across the broad recessed faces.
                for sign in (-1,1):
                    tube([(x+3,y,7,.4),(x+w*.31,y+sign*3,7,1.8),
                          (x+w*.5,y+sign*4,7,2),(x+w*.69,y+sign*3,7,1.8),
                          (x+w-3,y,7,.4)],masonry,.85,7)
            x += w
    block(180,148,15,169,5,31,(50,32,23),1.5,.006,.32)
    block(31, 182, 3, 59, 170, 44, (28,21,21))
    if side:
        block(39, 69, 15, 75, 162, 44, (40,29,26))
        block(39, 12, 16, 73, 28, 48, (50,35,30))
    # Leave daylight outside the helmets and over the two cornices.
    lift = 7 if side else 0
    if not side:
        layer(-181, shift=11)
    block(95, 133-lift, 17, 83, 184, 45, (40,25,24), 3)
    block(94, 45-lift, 18, 78, 28, 55, (53,34,26), 3, -.05 if side else .05)
    block(94, 51-lift, 21, 82, 7, 60, (45,28,22))
    # Set the upper left courses back to leave a strip of sky in L4.
    layer(16 if side else 244,'stone',side,1 if side else 7)
    for i in range(10):
        col = (32,21,20) if i<3 else (53,32,26)
        if side:
            col = tint(col,1.18)
        course = tint(col,rand(.76,1.02))
        def reflected(p,n):
            glow = exp(-((p[1]-208)/93)**2-((p[0]-16)/31)**2)
            return tuple((t+glow*b)*(.85 if side else .47+.38*max(0,n.x))
                         for t,b in zip(course,(76,56,32)))
        block(-23 if side else (-36 if i<3 else -35),-4+i*42,rand(0,4),78+rand(-3,3),41.8,24 if not side and i<3 else 41,
              reflected, 2.8, rand(-.04,.04),.36,spacing=13)


def pavement():
    layer(0,'floor')
    # Dark bedding is visible through the joints and below the projecting curb.
    block(313,350,85,680,33,240,(62,41,27))
    block(313,344,91,680,5,84,(104,71,45),1.1)
    for near, depth in [(-18,117),(53,71),(90,37)]:
        x = -28+rand(-18,18)
        def sunlight(p,n):
            px, _, z = p
            k = .97-.05*exp(-((px-320)/202)**4)
            k *= 1-.025*exp(-((px-335)/122)**2-((z-83)/37)**2)
            k *= 1-.40*exp(-((px-78)/91)**2-((z+13)/76)**2)
            k *= 1-.32*exp(-((px-561)/86)**2-((z-7)/58)**2)
            k *= .49+.51*min(1,max(0,(z+84)/61))
            k *= 1-.44*exp(-((abs(px-313)-244)/71)**2-((z+35)/42)**2)
            # Ground the arch and its rubble against the stair threshold.
            k *= 1-.39*exp(-((px-313)/60)**2-((z+78)/24)**2)
            k *= .96+.04*sin(px*.039+z*.02)
            k *= 1-.38*exp(-((abs(px-313)-77)/24)**2-((z+21)/27)**2)
            k *= 1-.26*exp(-((abs(px-313)-181)/96)**2-((z+32)/67)**2)
            k *= 1-.37*exp(-((abs(abs(px-313)-163)-32)/19)**2-((z+27)/26)**2)
            if z>80 and n.z>.25:
                # Raking light across uneven courses of the front step.
                wash = .86+.12*sin(px*.065)+.33*exp(-((p[1]-342)/2.8)**2)
                return tint((82,52,36),k*wash*tone)
            # Broad reflection across the honed flat, broken at the tile bevels.
            sheen = exp(-((px-312+.54*z)/114)**2-((z-52)/52)**2)
            return tint((117+6*sheen,88+7*sheen,50+4*sheen),k*tone)
        while x < 680:
            w = rand(48,71)
            tone = rand(.95,1.05)
            dz = rand(-1.6,1.6) if near>80 else 0
            block(x+w/2,336+rand(-.5,.5),near+dz,w-.78,14,depth+dz-1.68,
                  sunlight,1.73,rand(-.016,.016),.35,contrast=.89,spacing=6)
            x += w
    layer(0)
    # Narrow chips crossing the courses with a sunlit edge on one side.
    for x,z,dx in [(117,2,16),(204,35,-12),(230,39,-9),(283,-18,10),
                   (337,20,7),(393,54,15),(464,9,-8),(542,65,17)]:
        path = [(x+dx*t+sin(17*t+x)*2,328.6,z+t*31,.12+.34*sin(pi*t))
                for t in (j/8 for j in range(9))]
        tube(path,(81,59,35),.77,6)
        tube([(a+1.1,b,c,r*.6) for a,b,c,r in path],(148,110,63),.72,6)

    def rubble_light(p,n):
        return tint(chip,.66+.45*max(0,-n[1]))
    # Broken footings straddle the step from the piers to the fighting lane.
    for side in [-1,1]:
        px = 313+side*83
        for i in range(11):
            z = rand(-61,-21)
            x = px+rand(-32,32)
            h = rand(1.4,4.4)*(.82-z/185)
            chip = tint((83,63,44),rand(.65,1.04))
            width, tilt = h*rand(1.1,1.87), rand(-.44,.44)
            if i%3:
                # Chisel the exposed face into low stone spalls.
                oval((x,329-h*.2,z),(width*.65,h*.68,h*.98),
                     rubble_light,tilt,7,5,.18)
            else:
                block(x,329-h*.33,z,width,h,h*1.65,rubble_light,1.1,tilt,.7)
    for i in range(14):
        s = rng.choice([-1,1])
        x = 313+s*(77+rand(-24,24) if i < 19 else rand(123,265))
        a = rand(1.1,3.6)
        z = rand(-48,22)
        chip = tint((97,78,55),rand(.48,.93))
        block(x,329-a*.41,z,a*1.7,a,a*1.63,rubble_light,.73,rand(-.52,.52))


def pier(side):
    # The columns sit behind the lane and leave the whole sweep unobstructed.
    layer(-72, 'stone', side, -19 if side else -2)
    x = 237
    block(x,257,-7,36,156,70,(26,17,16))
    courses = [178,205,232,253,274,295,316,329]
    def under_bridge(p,n):
        # Continuous penumbra across courses, with a second shadow
        # along the inside return and bounce at the base.
        u = min(1,max(0,(p[1]-219)/58))
        light = .31+.77*u*u*(3-2*u)
        light *= 1-.45*min(1,max(0,(p[1]-284)/35))
        light *= 1-.35*max(0,(p[0]-x)/17)
        return tint((111,80,53),light*(.92 if side else 1))
    for j, (a,b) in enumerate(zip(courses,courses[1:])):
        block(x, (a+b)/2, rand(-.4,.8), 35+rand(-1.5,1.6), b-a-.75, 50,
              under_bridge,3.1 if j>=2 else 2.2,rand(-.036,.036),.41,
              contrast=.44 if j<2 else .89,spacing=7)
    # A projecting plinth catches reflected light at the stair threshold.
    oval((x,313,1),(20,5,10),under_bridge,0,18,7,.04)
    layer(-111 if side else -78, 'stone', side, -17 if side else -2)
    lean = -.123 if side else -.018
    courses = ([(170,22,48),(148,23,48),(130,13,53)] if side
               else [(169,21,42),(145,27,42),(124,16,45)])
    for y,h,w in courses:
        block(241+(145-y)*lean,y,0,w,h,40,tint((118,85,53),.75 if side else .87),
              2.8,lean,.32,spacing=8)
    top = 126 if side else 118
    for y,h,w in [(top,5,50),(top+5,6,48),(top+12,4,46)]:
        block(241+(145-y)*lean,y,3,w,h,45,tint((116,83,51),.68 if side else .87),
              1.25,lean,.23,spacing=6)
    relief(241,148 if side else 145,1.55,.66 if side else .88)


def relief(x,y,z,k):
    # Mirror two carved cloud scrolls around a pointed lotus bud.
    def carved(p,n):
        return tint((123,91,54),k*(.88+.09*n[2]-.23*n[1]+.15*sin(p[0]*2+p[1])))
    for sign in (-1,1):
        for path in [
            [(0,8,1),(6,5,2),(13,4,2),(16,0,1.1),(14,-4,1.7),
             (10,-5,1.8),(8,-2,1.6),(10,0,1.4),(12,-1,.4)],
            [(0,6,1),(4,3,2),(5,-2,1.4),(0,-9,.6)],
            [(0,1,.7),(2,-4,1.6),(9,-8,1.2),(15,-7,.3)]]:
            tube([(x+sign*u,y+v,z,r) for u,v,r in path],carved,.72,8)
    oval((x,y,z),(2,4,1.6),carved,0,8,5)


def platforms():
    layer(0, 'deck')
    # L4 standing lines mapped to L1, all intersecting the Z=0 lane.
    block(313,181,22,175,5,90,(43,30,23))
    joints = [225,263,315,352,401]
    for x0,x1 in zip(joints, joints[1:]):
        block((x0+x1)/2,180.1,rand(27,30),x1-x0-.32,rand(9.7,10.6),94,
              tint((101,80,54),rand(.98,1.05)),1.38,rand(-.013,.013),.33,spacing=6)
    for x in [230,394]:
        block(x,174.4,42,20,5,69,(108,83,53),1.0)
        block(x,170,33,14,5,50,(102,80,48),.7)
    # Stepped stone returns, with a broad haunch at the bearing.
    for s in (-1,1):
        for j,(dx,w) in enumerate([(67,25),(69,19),(71,14)]):
            block(313+s*dx,186.5+j*4,2-j*3,w,6,45,
                  (44-j*5,30-j*3,21-j*2),1.4,.04*s,.21)
    layer(-64, 'stone')
    for a,b,h in [(265,291,17),(291,308,20),(308,337,19),(337,360,17)]:
        block((a+b)/2,175-h/2,0,b-a-.7,h,14,tint((97,74,48),rand(.75,1.06)),2,rand(-.06,.06))
    # A fixed cast half-round socket hangs flush against the deck soffit.
    layer(0, 'stone')
    for r,z,t in [(10,7,(33,23,19)),(7,8,(38,27,21))]:
        grid([[((301+d*r*cos(a),185+d*r*sin(a)*.7,z),(cos(a)*.2,d*.2),t)
               for a in (pi*i/20 for i in range(21))] for d in (.01,1)])
    ledge(False, [93,129,164,210], 51)
    ledge(True, [413,449,477,513,541], 51)


def ledge(right, edges, front):
    # Shared fracture paths run across the whole depth of each slab.
    # Profiles stay aligned across the gap, even where a corner has spalled.
    layer(0, 'deck')
    fractures = []
    for edge in edges:
        lean = rand(-6,6)
        fractures.append([edge+lean*(j/12-.5)+rand(-1.1,1.1) for j in range(13)])
    for i,(left,right_edge) in enumerate(zip(fractures, fractures[1:])):
        z0 = front+rand(-4,4)
        top = 245+rand(-.55,.55)
        tone = rand(.93,1.07)
        rows = []
        for j in range(13):
            row = []
            for u,drop,lit in [(0,7,.2),(0,2,.44),(.04,.3,1.14),(.2,0,1),
                               (.42,0,1),(.63,0,1),(.8,0,1),(.94,.4,.99),(1,2,.52),(1,7,.2)]:
                x = left[j]+.14+u*(right_edge[j]-left[j]-.28)
                if right and i == len(edges)-2:
                    x -= 10*u*(j/12)**2
                elif not right and i == 0:
                    x += 10*(1-u)*(j/12)**2
                z = -58+(z0+58)*j/12+rand(-1.1,1.1)
                if not right:
                    # The broken inner corner recedes to the back of the shelf.
                    x -= 29*max(0,(x-146)/64)**1.76*(j/12)**1.6
                k = tone*lit*(1.07-.0036*abs(x-(415 if right else 204)))
                y = top+drop+rand(-.33,.33)
                if not right:
                    y += 1.2+min(2.1,max(0,(179-x)*.035))
                    k *= .84+.14*exp(-((x-150)/27)**2)
                else:
                    y += .3*(j/12)**2
                    k *= .92
                if (right and i==0) or (not right and i==len(edges)-2):
                    y += max(0, (j-6)*.56)*(1-u if right else u)**3
                row.append(((x,y,z),(x/98,z/98),tint((97,73,50),k*rand(.87,1.11))))
            rows.append(row)
        for drop,inset,lit in [(1.2,1,1.08),(3,1.5,.83),(6,1,.56),(7,-1,.29)]:
            lip = []
            for corner,((x,y,z),uv,c) in enumerate(rows[12]):
                # Terminate the side returns at the same depth as the lip.
                fall = (.08 if corner in (0,9) else 1)*drop + rand(-.65,.65)
                lip.append(((x,y+fall,z+inset), (uv[0],uv[1]+drop/98), tint(c,lit)))
            rows.append(lip)
        grid(rows)
    layer(0)
    # Cantilever from a deep wall pocket. Keep the space below the lip open.
    center = 477 if right else 147
    if right:
        block(center,254,front-7,111,4,99,(29,19,15))
        for x in (442,508):
            for y,w,h in [(259,28,6),(264,21,5),(272,18,11),(284,17,13),
                          (295,18,9),(303,22,7),(310,26,7)]:
                block(x,y,-13,w,h,24,tint((46,30,21),.51+(y-259)*.009),
                      1.5,rand(-.026,.026),.28)
    else:
        block(140,259,front-6,78,4,88,(31,21,17),1,-.026)
        for x in (111,173):
            block(x,275,-38,18,42,38,(24,16,14),2)
    # Deep shadow inside the arcade behind the freestanding columns.
    block(center,293,-114,119,69,26,(23,15,14))
    for i in range(4):
        block(center-45+i*30,319,-93,30,11,35,(41,27,20),2,.025,.36)
    for i in range(6):
        h = rand(3,6)
        block(center+rand(-41,41),324-.4*h,rand(-81,-63),rand(4,9),h,9,
              tint((59,40,28),rand(.63,1)),1,rand(-.24,.24),.4)


def lion(right):
    layer(-284, 'lions', right, 4 if right else 2)
    # Ellipsoidal volumes in the head's local coordinates. Blend the cheek,
    # jowls and chin into one continuous carving before cutting the features.
    step = 1.65
    origin = np.array([98,-104,-74])
    shape = (131,164,108)
    field = np.full(shape,100.,'f')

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

    sculpt((207,19,-1),(63,87,45),-.22,9)
    sculpt((190,93,-15),(49,79,36),-.66,12)
    sculpt((217,37,26),(51,60,30),-.26,10)
    sculpt((190,52,36),(22,43,21),-.49,7)
    if right:
        sculpt((240,45,25),(36,54,31),.31,10)
        sculpt((248,87,34),(33,20,24),.17,6)
        sculpt((230,72,40),(30,22,21),.59,7)
        sculpt((249,63,51),(27,18,19),.53,6)
        sculpt((271,66,34),(14,16,15),-.2,4)
        sculpt((263,36,44),(15,32,18),-.51,6)
        sculpt((276,56,52),(16,12,14),.26,3)
        eyes = [(234,39,55,1)]
        sculpt((259,83,55),(23,2.45,18),.13,1.6,True)
        sculpt((272,57,65),(6,3,5),.24,1.6,True)
        sculpt((285,58,60),(3,3,5),.5,1.2,True)
        sculpt((215,20,51),(32,16,15),.37,7)
        sculpt((240,26,54),(21,14,14),.53,6)
        sculpt((246,-7,37),(22,37,18),-.23,7)
    else:
        sculpt((245,41,28),(41,51,29),.28,8)
        sculpt((243,87,42),(35,19,24),.01,6)
        sculpt((219,68,46),(31,18,19),.28,6)
        sculpt((260,66,45),(23,18,21),-.35,5)
        sculpt((243,32,55),(21,39,18),-.10,7)
        sculpt((247,53,69),(24,13,13),.08,4)
        eyes = [(212,42,56,1),(271,42,46,-1)]
        sculpt((244,84,60),(24,2.45,17),-.065,2,True)
        for s in (-1,1):
            sculpt((247+s*13,54,80),(6,3.7,6),-.32*s,1.7,True)
        sculpt((206,22,52),(28,17,17),.44,6)
        sculpt((268,23,44),(21,17,17),-.55,6)
        sculpt((247,74,66),(2,11,4),0,1.6,True)
    # Paired ridges flow from the nose into the brow. A softer crease
    # follows the outer cheek down to the hinge of the jaw.
    for s in (-1,1):
        if right:
            sculpt((261+7*s,29,60),(5,23,5),-.43,3)
        else:
            sculpt((244+9*s,24,71),(5,25,5),-.12,3)
    for x,y,z,s in eyes:
        sculpt((x-4*s,y-9,z+9),(19,5,5),s*.44,3)
        sculpt((x-16*s,y+18,z),(6,18,6),-s*.74,3)
        sculpt((x,y,z),(15,6,11),.19*s,2.8,True)
        sculpt((x+2*s,y,z-4),(9,7,8),0,1)
        sculpt((x-2*s,y+8,z-3),(15,4,5),.29*s,2)
    # Low relief curls set into a common bed, behind the projecting brow.
    curls = [(168,-2,28,20),(166,30,27,18),(172,59,26,16),
             (186,82,23,14),(201,101,19,12),(196,-19,37,18),
             (220,-31,31,18),(248,-37,29,17)]
    if right:
        curls += [(157,11,42,16),(156,36,43,16),(165,60,41,15),
                  (181,79,42,14),(199,94,39,13)]
    else:
        curls += [(282,-10,22,19),(292,17,17,16),(288,43,14,15),
                  (282,68,13,14),(266,89,12,14),(250,108,10,12)]
    for i,(x,y,z,r) in enumerate(curls):
        sculpt((x,y,z),(r*1.08,r*1.15,r*.91),0,7)
        for j in range(32):
            t = j/31
            a = i*.73+t*tau*1.28
            rr = (.97-.86*t)*r
            w = r*(.31-.109*t)
            sculpt((x+rr*cos(a),y+rr*sin(a),z+r*(.57+.58*t)),(w,w,w*1.18),0,1.8)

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
        faces.extend((q if right else q[:,::-1]).tolist())

    # Broad warm reflection on the polished crown and sharp glints on ridges.
    normals = np.stack([g[mask] for g in np.gradient(field)],axis=1)
    normals /= np.maximum(.001,np.linalg.norm(normals,axis=1,keepdims=True))
    # Bow both heads toward the lane, pitching about the cheekbone.
    pitch,roll = (.16,.084) if right else (.215,.23)
    anchor = np.array([226,45,34])
    rotation = np.array([[cos(roll),-sin(roll),0],
                         [sin(roll),cos(roll),0],[0,0,1]]) @ np.array(
                         [[1,0,0],[0,cos(pitch),sin(pitch)],[0,-sin(pitch),cos(pitch)]])
    def bow(points):
        return (points-anchor) @ rotation.T+anchor
    normals = normals @ rotation.T
    x,y,z = bow(coords).T
    if right:
        x = x+np.maximum(0,195-x)*.39
    else:
        x = x+np.maximum(0,180-x)*.20
    nx,ny,nz = normals.T
    def spec(direction, power):
        return np.maximum(0,normals@direction)**power
    diffuse = .62+.41*nz-.24*ny+.18*nx
    diffuse *= .87+.37*np.exp(-((y-14)/41)**2)
    diffuse *= 1-.21*np.exp(-((y-100)/27)**2)
    glint = .46*spec([.36,-.56,.746],8)+.88*spec([.31,-.54,.782],48)
    glint += .69*spec([-.64,-.26,.722],30)
    rim = .88*spec([.91,-.24,.337],6)+.84*spec([-.91,-.38,.16],5)
    rim += np.exp(-((x-173)/14)**2-((y-6)/40)**2)*.89
    light = (rim+glint)*(.47+.41*np.exp(-((y-28)/55)**2))
    color = diffuse[:,None]*[46,36,29]+light[:,None]*[65,51,38]
    verts.extend(np.stack((7+(((320-x) if right else (x-320))+offset)*unit,
                           -base-z*unit,149+(180-y)*unit),axis=1)/H)
    uvs.extend(np.stack(((x-.38*z)/122,1-(y+.24*z)/122),axis=1))
    colors.extend(np.column_stack((color.clip(0,255),np.full(len(x),255))))
    # Incised iris beneath the overhanging stone lid.
    for x,y,z,s in eyes:
        oval(bow([x+4*s,y,z+3]),(4,4,2),(35,24,21))
        oval(bow([x+5*s,y-2,z+5]),(1.3,1.3,1),(82,66,45))
    # Swept carving on the shoulder below the mane.
    for j in range(3):
        tube([(149,86+10*j,6,1),(173,101+10*j,16,5),
              (195,112+9*j,21,7),(214,119+9*j,21,6),
              (241,121+8*j,14,1)],(40,31,24),.79,12)
    # Rest the head on the sloped haunch, well clear of the lower jaw.
    oval((162,128,-18),(83,55,23),(28,21,18),.38,24,14,.02)
    if right:
        oval((229,121,-8),(29,28,19),(37,28,22),.26,24,13,.03)
    tube([(128,73,-6,35),(157,96,1,31),(187,117,3,24),
          (207,128,2,17),(224,142,0,10)],(45,34,26),.91,20)


def guardian(right):
    layer(-103, 'guards', right, -9 if right else 12)
    def bronze(p,n):
        x,y,z = n
        k = .55+.23*z-.32*y+.16*x
        k += .58*max(0,.47*x-.66*y+.58*z)**16
        k += .82*max(0,-x)**8+.52*max(0,x)**7
        k *= .63+.48*exp(-((p[0]-113)/23)**2)+.33*exp(-((p[1]-229)/19)**2)
        k *= .84 if right else .66
        k += (.73 if right else .55)*max(0,.86*x-.5*y)**7
        k *= .9+.1*sin(p[0]*.46+p[1]*.22)
        if p[1]<91:
            k *= .63
        # Skylight rakes the outer helmet and both pauldron edges.
        upper = exp(-((p[1]-73)/44)**4)
        rim = max(0,.91*x-.41*y)**5 * exp(-((p[1]-141)/59)**4)
        rim += upper*(2.12*max(0,-.81*x-.56*y+.13*z)**6
                      + .66*max(0,.85*x-.44*y+.21*z)**6)
        k += upper*(.17+1.1*max(0,-.23*x-.65*y+.72*z)**16)
        k += .51*exp(-((p[0]-80)/19)**2-((p[1]-137)/17)**2)
        k += .33*exp(-((p[0]-85)/24)**2-((p[1]-217)/29)**2)
        k += .86*exp(-((p[0]-79)/12)**2-((p[1]-56)/12)**2)
        return tuple(a+rim*b for a,b in zip(tint((48,35,28),
                     k+.69*max(0,.3*x-.56*y+.77*z)**36),(38,28,15)))
    edge = (47,34,26) if right else (43,31,25)
    dark = (23,15,16)

    def gilt(p,n):
        # Polished crests over the oxidized bronze.
        return tint(bronze(p,n),1.11+.28*max(0,-n[1]))

    # Boots, bell-shaped skirt and overlapping apron mouldings.
    for s in (-1,1):
        x = 84+23*s
        tube([(x,225,0,16),(x,268,1,14),(x+s*5,286,0,16),
              (x+s*6,290,0,14)],bronze)
        oval((x+s*7,291,10),(23,15,19),bronze)
        for y,w,z in [(271,16,2),(279,18,4),(297,22,11)]:
            tube([(x+s*6,y-3,z,w-2),(x+s*6,y,z,w),
                  (x+s*6,y+3,z,w-1)],gilt,.93,16)
        tube([(x+s*4,277,20,1),(x+s*8,285,25,3),
              (x+s*13,291,27,3),(x+s*18,295,23,.7)],gilt)
    for y,h,w,z in [(303,6,94,18),(317,22,102,23)]:
        block(84,y,z,w,h,78,(29,19,17),2,0,.43)
    tube([(84,136,0,31),(84,175,1,40),(84,220,1,44),
          (84,249,0,51),(84,254,0,46)],bronze,.58,24)
    # Overlapping tassets with bevelled rims and deep returns cut into
    # the flared skirt. The centre plate hangs below its two neighbours.
    for s in (-1,1):
        for tier in (0,1):
            rows = []
            for v,fall in [(0,-2),(.05,0),(.21,0),(.48,0),(.75,0),(.93,0),(1,-1),(1.04,-6)]:
                row = []
                for j in range(15):
                    u = j/14
                    dx = 12+u*28+v*v*(21-6*u)
                    y = 176+15*tier+v*(59-24*u)+6*sin(u*pi)*v
                    z = 39+3*tier-20*u**1.7+fall
                    if j in (0,14):
                        z -= 4
                    p = (84+s*dx,y,z)
                    c = bronze(p,(s*u*.55,.14-.47*v,1-u*.29))
                    k = (.66 if j in (0,14) or fall<0 else 1.07)+.16*sin(pi*u)
                    row.append((p,(u,v),tint(c,k)))
                rows.append(row)
            grid(rows)
    # A recessed field and broad raised border around the central pendant.
    oval((84,216,37),(20,38,9),bronze,0,24,14)
    for radius,z,w in [(18,40,4),(14,43,2.1)]:
        tube([(84+radius*cos(a),215+33*sin(a),z,w)
              for a in (tau*j/44 for j in range(45))],bronze,.87,12)
    for y,w in [(201,3.3),(213,2.4),(224,2)]:
        oval((84,y,46),(w,w,2.1),gilt)
    # Breastplate tapers into the belt, then flares in two shorter courses.
    tube([(84,85,0,17),(84,99,0,38),(84,114,1,37),
          (84,132,2,31),(84,152,1,29),(84,164,1,32)],bronze,.79,26)
    for y,r in [(194,39),(171,34)]:
        # A bevel under the fauld catches the reflected light of the paving.
        tube([(84+d,y-3,37-.011*d*d,1.6) for d in range(-30,31,5)],edge,.81)
        tube([(84,y-24,3,r-8),(84,y-9,4,r-3),(84,y,4,r),
              (84,y+2,4,r-4)],bronze,.81,24)
    for s in (-1,1):
        tube([(84,148,31,3),(84+s*16,147,26,3.3),
              (84+s*28,144,17,3),(84+s*32,143,5,2)],edge)
        for y in [112,124,136]:
            tube([(84+s*7,y+5,29,.7),(84+s*20,y,25,1.7),
                  (84+s*30,y-1,15,1.4),(84+s*34,y,6,.4)],bronze)
        for dx in [10,20,28]:
            oval((84+s*dx,149-dx*.14,34-.019*dx*dx),(1.7,1.7,1.5),gilt,0,8,5)
        for dx in [14,29]:
            tube([(84+s*dx*.8,157,30-.014*dx**2,1),
                  (84+s*dx,189,37-.016*dx**2,1.05),
                  (84+s*dx,194,36-.016*dx**2,1)],edge,.69)
    for s in (-1,1):
        x = 84+40*s
        oval((x,136,0),(15,35,16),bronze,s*-.13)
        tube([(x+s*3,154,3,13),(x+s*6,165,7,13.5),
              (x+s*6,184,12,11),(x+s*5,189,13,8)],bronze)
        for y in (153,160,181):
            tube([(x+s*5,y-2,8,10),(x+s*5,y,8,11.8),(x+s*5,y+2,8,10)],gilt,1,10)
        oval((x+s*5,195,13),(9,14,10),bronze)
        for i in range(4):
            oval((x+s*(i*3+1),201-i,19),(2.4,7,3),bronze,.12*s,7,5)
        oval((x-s*2,191,23),(4,9,4),edge,.57*s,9,6)
        for y in [95,101]:
            tube([(84+s*14,y-7,16,7),(84+s*25,y+1,13,8),
                  (84+s*41,y+4,10,9),(84+s*53,y+4,7,7),
                  (84+s*60,y+2,6,2)],bronze,1.6,12)
            tube([(84+s*11,y-10,24,.4),(84+s*24,y-1,26,2.2),
                  (84+s*37,y+3,22,1.6),(84+s*48,y+3,16,1.3),
                  (84+s*53,y+2,8,.4)],gilt,.86,8)
        for i in range(3):
            oval((84+s*(28+8*i),103+i,26-i*3),(1.7,1.6,1.6),gilt,0,7,4)
    # A cast guardian mask on the gorget. The raised brows, snout, fangs
    # and cloud scrolls cast their own short-range occlusion onto the boss.
    for s in (-1,1):
        tube([(84+s*22,91,21,4),(84+s*16,105,29,3),
              (84+s*8,116,34,2),(84,123,35,2)],bronze)
    oval((84,136,34),(17,15,7),bronze,0,24,13)
    for i in range(12):
        a = tau*i/12
        oval((84+14*cos(a),136+12*sin(a),38),(4.5,2.8,3.1),gilt,a,10,6)
    oval((84,135,40),(11,10,4),gilt,0,18,9)
    for s in (-1,1):
        oval((84+5*s,135,44),(4,2.6,1.4),dark)
        oval((84+5*s,135,45),(1.7,1.6,1.4),gilt)
        tube([(84+s*1,134,45,1),(84+s*4,131,45,2.6),
              (84+s*9,130,43,2),(84+s*12,127,41,.5)],gilt)
        tube([(84+s*2,139,46,2),(84+s*7,140,45,1.8),
              (84+s*10,137,44,2),(84+s*9,135,44,.5)],gilt)
        oval((84+s*5,142,45),(1.4,3,1.7),gilt,-.24*s)
    oval((84,137,46),(4,3,3),gilt)
    # Deep visor shadow with a narrow nose guard, swept cheek plates
    # and a pointed, ridged helmet rising behind the brow.
    oval((84,76,8),(21,25,18),dark)
    oval((84,76,20),(14,18,10),(17,12,11))
    tube([(84,69,29,1.7),(84,76,32,2),(84,78,33,1)],bronze)
    for s in (-1,1):
        tube([(84+s*4,76,29,1.1),(84+s*10,73,26,2.2),
              (84+s*12,71,22,.6)],edge)
    for s in (-1,1):
        tube([(84+s*15,65,19,4),(84+s*16,73,20,5),
              (84+s*16,85,16,6),(84+s*20,95,10,3)],bronze,1.45,12)
        tube([(84+s*4,89,26,4),(84+s*10,83,26,5),
              (84+s*13,76,24,2)],dark)
    tube([(84,64,29,3),(84,72,30,2.5),(84,77,31,1)],edge)
    tube([(84,39,7,.4),(84,43,7,5),(84,49,7,11),(84,56,7,16),
          (84,64,7,19),(84,68,7,20),(84,70,7,17)],bronze,1.16,28)
    tube([(84,39,8,.35),(84,49,20,1.4),(84,58,27,2.2),
          (84,66,31,1.9)],bronze)
    for s in (-1,1):
        tube([(84,65,31,2.7),(84+s*9,67,28,2.5),
              (84+s*17,69,19,2.5),(84+s*20,71,9,.7)],bronze)
        tube([(84,45,13,.5),(84+s*9,54,21,1.5),
              (84+s*13,62,23,1.1),(84+s*14,68,23,.6)],edge)


def blossoms():
    layer(0,'flowers')
    # Foreground flower head sits in front of the near jamb. The other
    # clusters grow from the footings, partially enclosing the stem.
    for u,v,size,aspect,z in [(179,311,9.2,1,63),(265,304,9.2,.65,-59),
                              (416,290,10,.92,-74),(422,315,7.1,.99,-47),
                              (574,319,9.3,1,-11),(2,346,2.68,1,337)]:
        x = 320+(u-320)*(1-z/FOCAL)
        y = 180+(v-180)*(1-z/FOCAL)
        if z < 100:
            tube([(x,y,z-2,.52),(x+1,y+7,z-3,.55),(x-3,y+14,z-3,.64)],(72,52,30),1,6)
            for s in (-1,1):
                for i in range(3):
                    oval((x+s*(3+i*2),y+size*.76+i,z-2),(5,1.8,1.2),
                         (55,44,26),-s*(.28+i*.19),7,4)
        for count,scale,depth in [(21,1,0),(16,.70,.068)]:
            for j in range(count):
                a = (j+rand(-.16,.16))*tau/count+depth*25
                length = scale*size*rand(.91,1.11)
                tone = rand(.81,1.08)*(.74 if u>500 or u<10 else .94)
                rows = []
                for r,w,k in [(.09,.03,.68),(.38,.073,.78),(.76,.108,1),
                              (.9,.087,1.03),(1,.025,.88)]:
                    row = []
                    for f in (-1,0,1):
                        dx = length*(r*cos(a)-w*f*sin(a))
                        dy = length*(r*sin(a)+w*f*cos(a))
                        p = (x+dx*aspect,y+dy,z+size*(depth+.026*f*f+.055*sin(4*r)))
                        c = tint((187,126,143),tone*k*(.89 if f else 1.13))
                        row.append((p,(.5+.05*f,r*.2),c))
                    rows.append(row)
                grid(rows)
        oval((x,y,z+.16*size),(size*.24*aspect,size*.24,size*.098),(214,162,95))
    layer(0,'petals')
    for i in range(223):
        x,y = rand(-28,666),rand(-14,346)
        z = rand(-118,76) if i%9 else rand(82,156)
        if i<132:
            size = rand(.69,1.68)
            color = (248,201,167)
            aspect = rand(.75,1)
        else:
            size = rand(1.37,3.1) if z<80 else rand(2.6,4.2)
            color = (215,143,173)
            aspect = rand(.43,.67)
        oval((x,y,z),(size,size*aspect,size*.35),
             tint(color,rand(.69,1.1)),rand(-pi,pi),9,5)


def pendulum():
    layer(0,'pendulum')
    block(301,188,6,8,6,11,(31,21,17))
    oval((301,188,9),(4,4,2),(49,33,24),0,14,6)
    oval((301,188,11),(1.8,1.8,1),(31,21,17),0,8,5)
    block(301,244,2.6,6.8,111,5.2,(54,39,30),1.33)
    block(298.6,244,2.8,1.2,106,2,(86,63,47),.35)
    block(301,289,5,9,11,10,(57,39,28),1.8)
    for y in (284,290):
        block(301,y,6,10,2.5,11,(71,49,33),1)
    # Lathed drum, turned lip, dark studs and rounded cap.
    y = 311
    rows = []
    for radius,z,tone in [(0,-16,.48),(18,-16,.47),(21,-13,.66),(21,9,.73),
                          (20.6,12,.9),(19.7,13,1.16),(18.5,13,1.1),
                          (18,10,.57),(17,10,.51),(16.7,12,1.08),
                          (16,12,.96),(14,13,.99),(12,14,.94),(10,14.5,.90),
                          (7,15,.92),(4,15.5,.91),(.01,16,.89)]:
        row = []
        for i in range(49):
            a = tau*i/48
            dx,dy = radius*cos(a),radius*sin(a)
            shine = exp(-((dx-6)/3.6)**2-((dy+13)/2.3)**2)
            finish = tone
            if z>=12 and radius>1:
                hammer = sin(13*a+radius)*cos(7*a-radius*1.3)
                finish += .11*hammer
                z_face = z+.29*hammer
            else:
                z_face = z
            if 18 < radius <= 20.6:
                finish *= 1.01+.28*cos(2*a+1)+.17*sin(4*a)
            color = tint((76,54,43),finish*(.98-.12*sin(a)+shine*1.55))
            row.append(((301+dx,y+dy,z_face-9), (i/48,radius/26),color))
        rows.append(row)
    grid(rows)
    for i in range(8):
        a = tau*i/8
        oval((301+16*cos(a),y+16*sin(a),4.4),(1.12,1.12,1.2),(63,39,28),0,8,5)


def carve_light(points, faces, colors, batch_name):
    # Bake short-range occlusion under overlapping scales, brows and curls.
    tree = BVHTree.FromPolygons(points,faces)
    rays = [Vector((cos(i*2.4),-.2-.14*i,sin(i*2.4))).normalized() for i in range(12)]
    weight = .031 if batch_name == "lions" else .05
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
    bpy.ops.export_scene.gltf(filepath=str(OUT/'lion_temple.glb'),export_format='GLB',
        export_normals=True,export_materials='NONE',export_vertex_color='ACTIVE',export_animations=False,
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
