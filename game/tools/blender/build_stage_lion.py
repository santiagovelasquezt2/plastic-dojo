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
                for channel in ((173,251,241,172,98), (93,201,167,114,69), (55,145,114,72,60))]
    # Scattered light on the open eastern horizon.
    amber = np.exp(-((u-520)/102)**2-((v-21)/96)**2)
    glow += .86*np.exp(-((u-352)/66)**2-((v-112)/36)**2)
    save('sky', np.stack([a+clouds+b*glow+c*amber
                          for a,b,c in zip(gradient, (11,50,50), (0,30,28))], 2))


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
                # Pitch the entire cranium around the cheek, then turn it
                # toward the stairs. The projecting nose drops with the jaw.
                pitch = .16 if mirror else .35
                dy, dz = y-38, z-34
                y = (46 if mirror else 55)+dy*cos(pitch)+dz*sin(pitch)
                z = 34+dz*cos(pitch)-dy*sin(pitch)
                yaw_x = (x-216)*cos(turn)+(z-15)*sin(turn)
                if mirror:
                    yaw_x -= 18*exp(-((y+22)/39)**2)
                z = 15+(z-15)*cos(turn)-(x-216)*sin(turn)
                roll = .06 if mirror else .31
                x, y = 216+(.97 if mirror else .86)*yaw_x-(y-55)*roll, y+yaw_x*roll
            x = (640-x if mirror else x)+offset
            if batch == 'lions':
                # Broad light reflected by the sky along the crown and outer mane.
                u = 320+(x-320)/(1-z/FOCAL)
                v = 180+(y-180)/(1-z/FOCAL)
                edge = 1.24*exp(-((u-151)/16)**2) + 1.28*exp(-((u-471)/21)**2)
                edge *= exp(-((v-9)/54)**2)
                edge += .66*exp(-((abs(u-320)-43)/17)**2-((v-74)/36)**2)
                if mirror:
                    # Tuck the rear ruff beneath the sunlit outer curls.
                    x -= .94*max(0,x-469)*exp(-((v+6)/48)**2)
                crown = exp(-((u-222)/36)**2-((v-3)/26)**2)
                c = tuple(value+(edge+.44*crown)*light for value,light in zip(c,(53,40,31)))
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
                        k *= 1+.30*n.x-.47*abs(n.z)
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
        return (79+35*t+10*edge,56+31*t+7*edge,42+26*t+5*edge)
    block(318, 48, 0, 57, 200, 57, haze, contrast=.14)
    for j, y in enumerate((6,26,48,72,98)):
        w = 30+4.2*j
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
        k = 1+.24*exp(-((p[0]-321)/26)**2-((p[1]-155)/23)**2)
        return tint((103,76,62),k)
    block(319,177,0,215,91,65,landing,contrast=.08,spacing=11)
    for x in (282,355):
        block(x,139,4,20,25,15,(101,74,57))
    # Fade the nosings into the landing. Shallower spacing and reduced
    # contrast at the top leave the lower twelve treads legible.
    def step_y(i):
        return 302-13.35*i+.177*i*i+.32*sin(i*1.5)
    for i in range(16):
        z = -85-i*21
        layer(z, 'pagoda' if i >= 9 else 'stone')
        top = step_y(i)
        width = 81-i*1.86
        fog = (i/15)**1.84
        shade = (28+110*fog, 20+89*fog, 19+74*fog)
        def riser(p,n):
            # Diffuse light from the landing washes over the last few steps.
            haze = .29*fog*exp(-((p[0]-314)/29)**2)
            pool = exp(-((p[0]-315)/28)**2)
            return tint(shade, (1.05+haze)*(.84+.16*pool+.07*cos(p[0]*.24+i)+.05*sin(i*1.87)))
        visibility = min(1,((15-i)/6.4)**1.7)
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
                         180+(step_y(i)-195)*factor,depth,5.3*factor))
        def rail(p,n):
            t = min(1,max(0,-p.z*unit/315))
            return tint((38+102*t,26+78*t,24+64*t),.86-.29*n.y)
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
            (232,15,6,(103,74,50)),(216,16,7,(113,83,55)),
            (201,13,5,(57,36,25)),(188,12,11,(110,81,51)),
            (174,15,5,(55,35,26)),(162,8,8,(63,40,28)),
            (153,8,13,(77,50,34))]):
        x = 80 if row%2 else 105
        while x < 269:
            w = min(270-x,rand(32,67))
            if 270-x-w < 12:
                w = 270-x
            tone = rand(.84,1.06)
            def masonry(p,n):
                wash = .61+.31*exp(-((p[0]-209)/54)**2)
                shade = 1-.34*exp(-((p[1]-194)/6)**2)
                return tint(col,tone*wash*shade)
            block(x+w/2,y,z+rand(-.6,.6),w-.55,h-.36,26,
                  masonry,1.65,rand(-.022,.022),.37,contrast=.55,spacing=8)
            x += w
    # Recessed corbels support the projecting course.
    for x in [137,163,187,215,242]:
        for y,h in [(174,15),(201,12)]:
            tube([(x-1,y-h*.52,6,5),(x,y,6,4.4),(x,y+h*.51,6,5.1)],
                 (78,57,40),.92,8)
    block(31, 182, 3, 59, 170, 44, (28,21,21))
    if side:
        block(39, 69, 15, 75, 162, 44, (40,29,26))
        block(39, 12, 16, 73, 28, 48, (50,35,30))
    # Leave daylight outside the helmets and over the two cornices.
    lift = 7 if side else 0
    block(95, 133-lift, 17, 83, 184, 45, (40,25,24), 3)
    block(97, 45-lift, 18, 85, 28, 55, (53,34,26), 3, -.05 if side else .05)
    block(97, 51-lift, 21, 90, 7, 60, (45,28,22))
    # The closer left jamb occludes the plinth in the oblique L4 view.
    layer(16 if side else 270,'stone',side,1 if side else 4)
    for i in range(10):
        col = (32,21,20) if i<3 else (53,32,26)
        if side:
            col = tint(col,1.18)
        course = tint(col,rand(.76,1.02))
        def reflected(p,n):
            glow = exp(-((p[1]-208)/93)**2-((p[0]-16)/31)**2)
            return tuple((t+glow*b)*(1 if side else .46+.34*max(0,n.x))
                         for t,b in zip(course,(76,56,32)))
        block(-23 if side else (-28 if i==0 else -33),-4+i*42,rand(0,4),78+rand(-3,3),41.8,34 if not side else 47,
              reflected, 2.8, rand(-.04,.04),.36,spacing=13)


def pavement():
    layer(0,'floor')
    # Dark bedding is visible through the joints and below the projecting curb.
    block(313,350,85,680,33,240,(32,19,15))
    block(313,344,88,680,4,84,(63,40,28),1.1)
    for near, depth in [(-31,104),(47,78),(89,42)]:
        x = -28+rand(-18,18)
        def sunlight(p,n):
            px, _, z = p
            k = .99-.05*exp(-((px-320)/202)**4)
            k *= 1-.075*exp(-((px-335)/72)**2-((z-83)/51)**2)
            k *= 1-.21*exp(-((px-78)/99)**2-((z+13)/65)**2)
            k *= 1+.11*exp(-((px-516)/92)**2-((z-31)/54)**2)
            k *= .49+.51*min(1,max(0,(z+84)/61))
            k *= 1-.44*exp(-((abs(px-313)-244)/71)**2-((z+35)/42)**2)
            # Ground the arch and its rubble against the stair threshold.
            k *= 1-.39*exp(-((px-313)/60)**2-((z+78)/24)**2)
            k *= .96+.04*sin(px*.039+z*.02)
            k *= 1-.55*exp(-((abs(px-313)-77)/27)**2-((z+18)/36)**2)
            k *= 1-.26*exp(-((abs(px-313)-181)/96)**2-((z+32)/67)**2)
            k *= 1-.37*exp(-((abs(abs(px-313)-163)-32)/19)**2-((z+27)/26)**2)
            if z>86 and n.z>.25:
                return tint((52,33,26),k)
            # Broad reflection across the honed flat, broken at the tile bevels.
            sheen = exp(-((px-312+.54*z)/114)**2-((z-52)/52)**2)
            return tint((117+8*sheen,89+9*sheen,52+5*sheen),k*tone)
        while x < 680:
            w = rand(46,76)
            tone = rand(.95,1.05)
            block(x+w/2,338,near,w-1.24,18,depth-2.55,sunlight,1.91,rand(-.011,.011),.29,spacing=7)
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
        for i in range(37):
            z = rand(-76,-12)
            x = px+rand(-32,32)
            h = rand(2,8)*(.86-z/185)
            chip = tint((83,63,44),rand(.65,1.04))
            width, tilt = h*rand(1.1,1.87), rand(-.44,.44)
            if i%3:
                # Chisel the exposed face into low stone spalls.
                oval((x,329-h*.2,z),(width*.65,h*.68,h*.98),
                     rubble_light,tilt,7,5,.18)
            else:
                block(x,329-h*.33,z,width,h,h*1.65,rubble_light,1.1,tilt,.7)
    for i in range(30):
        s = rng.choice([-1,1])
        x = 313+s*(77+rand(-24,24) if i < 19 else rand(123,265))
        a = rand(1.6,5.4)
        z = rand(-48,22)
        chip = tint((97,78,55),rand(.48,.93))
        block(x,329-a*.41,z,a*1.7,a,a*1.63,rubble_light,.73,rand(-.52,.52))


def pier(side):
    # The columns sit behind the lane and leave the whole sweep unobstructed.
    layer(-91, 'stone', side, -19 if side else -2)
    x = 237
    block(x,252,-7,36,163,70,(26,17,16))
    courses = [178,205,232,253,274,295,316,329]
    def under_bridge(p,n):
        # Continuous penumbra across courses, with a second shadow
        # along the inside return and bounce at the base.
        u = min(1,max(0,(p[1]-213)/63))
        light = .31+.77*u*u*(3-2*u)
        light *= 1-.36*min(1,max(0,(p[1]-284)/35))
        light *= 1-.35*max(0,(p[0]-x)/17)
        return tint((101,78,52),light*(.92 if side else 1))
    for j, (a,b) in enumerate(zip(courses,courses[1:])):
        block(x, (a+b)/2, rand(-.4,.8), 35+rand(-1.5,1.6), b-a-.75, 50,
              under_bridge,3.1 if j>=2 else 2.2,rand(-.036,.036),.41,
              contrast=.44 if j<2 else .89,spacing=7)
    # A projecting plinth catches reflected light at the stair threshold.
    oval((x,313,1),(20,5,10),under_bridge,0,18,7,.04)
    layer(-91, 'stone', side, -16 if side else -2)
    lean = -.123 if side else -.018
    courses = ([(166,13,48),(148,23,48),(130,13,53)] if side
               else [(166,14,42),(145,27,42),(124,16,45)])
    for y,h,w in courses:
        block(241+(145-y)*lean,y,0,w,h,40,tint((110,83,54),.72 if side else .84),
              2.8,lean,.32,spacing=8)
    relief(241,148 if side else 145,1.55,.66 if side else .88)


def relief(x,y,z,k):
    # Mirror two carved cloud scrolls around a pointed lotus bud.
    def carved(p,n):
        return tint((112,87,55),k*(.88+.09*n[2]-.23*n[1]+.15*sin(p[0]*2+p[1])))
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
    block(313,181,30,175,5,90,(43,30,23))
    joints = [225,263,315,352,401]
    for x0,x1 in zip(joints, joints[1:]):
        block((x0+x1)/2,180,rand(35,38),x1-x0-.32,rand(9.7,10.6),94,
              tint((103,85,59),rand(.98,1.05)),1.38,rand(-.013,.013),.33,spacing=6)
    for x in [230,394]:
        block(x,174.4,42,20,5,69,(108,83,53),1.0)
        block(x,170,33,14,5,50,(102,80,48),.7)
    # Stepped stone returns, with a broad haunch at the bearing.
    for s in (-1,1):
        for j,(dx,w) in enumerate([(67,25),(69,19),(71,14)]):
            block(313+s*dx,186.5+j*4,2-j*3,w,6,45,
                  (44-j*5,30-j*3,21-j*2),1.4,.04*s,.21)
    layer(-64, 'stone')
    for a,b,h in [(268,291,15),(291,308,17),(308,337,16),(337,358,14)]:
        block((a+b)/2,175-h/2,0,b-a-.7,h,14,tint((101,78,49),rand(.8,1.1)),2,rand(-.06,.06))
    # A fixed cast half-round socket hangs flush against the deck soffit.
    layer(0, 'stone')
    for r,z,t in [(10,7,(33,23,19)),(7,8,(38,27,21))]:
        grid([[((301+d*r*cos(a),185+d*r*sin(a)*.7,z),(cos(a)*.2,d*.2),t)
               for a in (pi*i/20 for i in range(21))] for d in (.01,1)])
    ledge(False, [90,115,145,169,207], 57)
    ledge(True, [413,449,477,513,541], 51)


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
            for u,drop,lit in [(0,7,.2),(0,2,.44),(.04,.3,1.14),(.2,0,1),
                               (.42,0,1),(.63,0,1),(.8,0,1),(.94,.4,.99),(1,2,.52),(1,7,.2)]:
                x = left[j]+.47+u*(right_edge[j]-left[j]-.94)
                if right and i == len(edges)-2:
                    x -= 10*u*(j/12)**2
                elif not right and i == 0:
                    x += 10*(1-u)*(j/12)**2
                z = -58+(z0+58)*j/12+rand(-1.7,1.7)
                if not right:
                    # The broken inner corner recedes to the back of the shelf.
                    x -= 32*max(0,(x-146)/61)**1.32*(j/12)**1.6
                k = tone*lit*(1.07-.0036*abs(x-(415 if right else 204)))
                y = top+drop+rand(-.56,.56)
                if not right:
                    y += .8+min(6.5,max(0,(179-x)*.093))
                    k *= .84+.14*exp(-((x-150)/27)**2)
                else:
                    y += 1.6*(j/12)**2
                    k *= .92
                if (right and i==0) or (not right and i==len(edges)-2):
                    y += max(0, (j-6)*.56)*(1-u if right else u)**3
                row.append(((x,y,z),(x/98,z/98),tint((94,76,52),k*rand(.87,1.11))))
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
        block(center,255,front-6,109,4,102,(31,21,17))
        for column in (443,506):
            for j,(w,z) in enumerate([(38,29),(31,19),(24,11),(22,6),(24,7)]):
                block(column,261+9*j,z,w,9,66,
                      tint((48,33,24),.62+.07*j),1.55,rand(-.024,.024),.45)
    else:
        block(140,262,front-6,67,4,88,(31,21,17),1,-.09)
    block(center,299,-113,103,62,32,(19,13,12))
    for j in range(3):
        x = center+34*(j-1)
        block(x,291,-79,32,46,42,(21,15,14),2.7,.03*(j-1),.62)
        block(x,310,-72,32,8,51,(32,22,18),2,-.025,.4)
        block(x,301,-78,32,6,44,(32,22,18),1.6)
    for i in range(3):
        block(center-29+30*i,325,-45,28,7,19,(43,30,23),1.6,.05,.61)
    for x in (center-34,center+36):
        for y,w,depth in [(261,25,5),(268,20,-12),(274,13,-29)]:
            block(x,y,depth,w,8,78,(30,20,18),1.4,rand(-.08,.08),.48)
    for i in range(10):
        h = rand(4,12)
        block(center+rand(-43,43),321-.4*h,rand(-67,-31),rand(5,15),h,12,
              tint((56,39,28),rand(.6,1.03)),1.2,rand(-.42,.42),.7)


def lion(right):
    # A three-quarter view on the left, a shorter, more oblique muzzle on
    # the right. The mane and the far shoulder are in relief behind the jaw.
    layer(-284, 'lions', right, 10 if right else 12)
    stone = (54,44,37)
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
        light = 1.06*rim+.34*warm+.89*highlight
        if p[1]>100:
            light *= .73
            shade *= 1.63 if right else 1.25
        # Amber skylight along the inward-facing silhouettes.
        bounce = .27*exp(-((p[0]-255)/26)**2-((p[1]-84)/57)**2)
        color = tint(stone,(shade+light+bounce)*(1 if right else .83))
        if right:
            # Exposed scrolls on the back of the mane catch the sunset.
            edge = exp(-((p[0]-162)/24)**2-((p[1]-34)/58)**2)
            edge *= .39+1.11*max(0,-.78*x-.58*y+.23*z)**4
            edge *= .72 if p[2]>29 else 1
            color = tuple(v+edge*r for v,r in zip(color,(63,47,34)))
            # Reflected sky on the inward-facing muzzle, above the lip.
            bounce = exp(-((p[0]-239)/29)**2-((p[1]-48)/20)**2)
            color = tuple(v+bounce*r for v,r in zip(color,(14,9,7)))
            color = tint(color,1-.66*exp(-((p[0]-212)/31)**2-((p[1]-106)/21)**2))
        return color

    oval((167,121,-13),(91,68,27),tint(stone,.56 if right else .39),.44,22,12,.047)
    tube([(138,79,2,39),(168,96,6,39),(200,114,8,28),
          (216,128,9,25),(218,143,7,12)],patina,.86,16)
    for i in range(4):
        x,y = 174+11*i,121+i*3
        depth = 42 if right else 24
        tube([(x-12,y-20,depth-7,8),(x-4,y-9,depth-3,10),(x+4,y+3,depth,8),
              (x+5,y+8,depth-2,6),(x+6,y+11,depth-4,2)],patina,.92,8)
    # The rear ruff fades into the foreleg behind the near cheek.
    if right:
        oval((187,69,18),(36,52,21),patina,-.41,18,12,.04)
        for i in range(4):
            x = 162+i*8
            tube([(x+11,26,24,1),(x,38+i*9,32,10),(x+4,54+i*9,33,11),
                  (x+19,67+i*9,37,8),(x+28,69+i*9,32,1)],patina,.9,12)
        # Rest the cheek on the near foreleg, in the shade of the mane.
        tube([(166,98,31,18),(187,90,40,13),(206,81,45,10),
              (217,74,43,3)],patina,1.15,18)
        for i in range(3):
            tube([(154,54+i*11,25,1),(163,68+i*9,38,6),
                  (180,75+i*10,45,7),(207,70+i*9,46,2)],patina,1,12)
        # The tilted jaw blends into the foreleg in bands of swept fur.
        for j in range(3):
            tube([(154,57+16*j,32,1),(172+7*j,71+17*j,38,7),
                  (197+8*j,83+14*j,40,11-j),(229,95+10*j,44,14-j),
                  (251,102+9*j,39,10),(269,110+8*j,30,6)],patina,.81,13)
    layer(-284, 'lions', right, -2 if right else 13, 1.27 if right else .16)
    oval((216,11,-8),(80,100,46),(38,30,25),-.07,24,14,.035)

    def scroll(x,y,z,r,angle):
        # The recessed bed shows through the channel between turns.
        oval((x,y,z),(r,r*1.18,r*.77),(42,33,26),angle,16,9,.024)
        path = []
        for i in range(37):
            f = i/36
            a = angle+f*tau*1.43
            radius = r*(.96-.91*f)
            path.append((x+radius*cos(a),y+1.18*radius*sin(a),
                         z+r*(.48+.51*f),r*(.27-.14*f) if i else .36))
        tube(path,patina,1.26,9)

    for i in range(16):
        a = tau*i/16
        x,y = 216+68*cos(a),1+84*sin(a)
        if y<52 or (not right and x>224):
            scroll(x,y,13,20,a)
    # Forehead curls rise proud of the swept-back cheek and brow.
    for x,y,z,r in [(159,-23,32,16),(182,-42,32,15),(207,-49,33,16),
                    (233,-51,34,16),(260,-40,33,16),(275,-16,32,14),
                    (149,14,30,17),(158,42,30,13)]:
        scroll(x,y,z+4,r,.045*x)
    # The rear curls wrap around the neck in a separate plane from the face.
    head_offset, head_yaw = offset, turn
    layer(-284, 'lions', right)
    for x,y,z,r in [(172,34,27,18),(164,58,24,15),(174,78,25,13)]:
        scroll(x,y,z if right else z-4,r,.06*y)
    layer(-284, 'lions', right, head_offset, head_yaw)
    # Cheek roll, lower jaw and dark gap between the lips.
    if right:
        for x,y,r in [(156,0,14),(153,24,16),(162,47,14)]:
            scroll(x,y,23,r,.062*y)
    oval((217,17,19),(61,70,32),patina,-.18,20,12,.045)
    gap = (29,20,18)
    oval((224,62,48),(39,11,13),gap,-.29)
    if right:
        # The lower lip projects below the muzzle in profile. Sweep the
        # beard into the neck so that the jaw overlaps the distant eaves.
        oval((223,81,57),(33,13,19),patina,-.57,18,10,.052)
        tube([(229,76,70,5),(224,83,67,8),(217,91,53,10),
              (209,99,42,10),(191,105,39,5)],patina,1.18,14)
        oval((211,103,37),(29,26,24),patina,-.31,19,11,.045)
        tube([(202,39,52,2),(206,58,62,6),(214,71,68,6),
              (226,78,70,5),(238,77,68,2)],patina,.86,12)
    else:
        oval((228,74,42),(39,15,18),patina,-.42,18,8,.055)
    for i in range(5):
        oval((202+i*10,81-i*2,46),(7,9,8),patina,-.41,11,6,.055)
    for i in range(5):
        x = 202+9*i
        oval((x,70-i,59),(3,5.5 if i in (0,4) else 3,3),(32,24,20),-.2,9,5)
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
    oval((187,24,45),(16,9,10),groove,.17)
    oval((190,25,55),(9,7,7),patina,.18)
    oval((193,25,62),(3.6,4,1.7),(28,21,18))
    oval((195,23,64),(1.5,1.3,.8),(129,99,76),sides=8,rings=4)
    tube([(172,22,47,.4),(180,29,53,2.9),(189,32,56,3.1),
          (198,30,54,2.5),(203,26,51,.5)],patina,.85)
    tube([(163,29,38,1),(170,14,45,9),(183,8,51,15),
          (196,14,54,13),(207,20,51,8),(216,8,43,.4)],patina,1,14)
    tube([(166,24,44,.4),(179,15,58,3.3),(193,18,62,3.5),
          (203,23,59,2.8),(210,22,51,.4)],patina,.81)
    for j in range(3):
        tube([(168,-8-j*9,39,.4),(183,-16-j*8,48,4.2),
              (199,-10-j*8,51,4),(210,3-j*7,56,3),(216,5-j*7,54,.4)],patina)
    # The far orbit is foreshortened behind the bridge of the nose.
    if not right:
        oval((258,24,44),(13,8,8),groove,-.23)
        tube([(233,21,48,3),(246,12,53,10),(264,9,46,13),
              (275,14,37,7),(280,26,30,1)],patina,1.18,14)
        tube([(239,33,57,.6),(250,33,54,3.6),(263,28,49,4),
              (273,18,35,.7)],patina,.97)
    # Muzzle and nasal ridges. The lip turns up steeply in the side view.
    oval((211,45,48),(26,18,18),patina,.38,20,11,.042)
    oval((245+shift,45,45),(23,18,18),patina,-.41,18,10,.034)
    oval((228+shift,21,55),(23,33,16),patina,-.34,19,11,.039)
    for s in (-1,1):
        tube([(224+s*8,0,61,.6),(224+s*9,16,68,3),
              (229+s*10,31,69,2.7),(232+s*11,40,64,.4)],patina,.77)
    oval((229+shift,39,67),(24,14,11),groove,-.17,18,9,.058)
    for x in (205,247):
        tube([(x,54,63,4),(x+1,61,65,3),(x+4,63,62,.4)],(42,32,26),.85,7)
    for s in (-1,1):
        x = 229+shift+12*s
        oval((x,40,77),(6,4,1.6),gap,-.34*s,10,5)
        tube([(x-5*s,42,78,.3),(x,36,78,2.6),(x+5*s,37,76,2.8),
              (x+9*s,44,70,.4)],patina,.76)
    tube([(184,36,42,.3),(193,46,56,4),(206,57,61,4),
          (221,61,56,3),(232,56,53,.4)],groove)
    tube([(232,55,55,.3),(245,56,60,4),(261,49,52,3),(269,36,36,.3)],patina)


def guardian(right):
    layer(-103, 'guards', right, -8 if right else 17)
    def bronze(p,n):
        x,y,z = n
        k = .55+.23*z-.32*y+.16*x
        k += .58*max(0,.47*x-.66*y+.58*z)**16
        k += .82*max(0,-x)**8+.52*max(0,x)**7
        k *= .63+.48*exp(-((p[0]-113)/23)**2)+.33*exp(-((p[1]-229)/19)**2)
        k *= .91 if right else .71
        k += (.89 if right else .7)*max(0,.86*x-.5*y)**7
        k *= .9+.1*sin(p[0]*.46+p[1]*.22)
        if p[1]<91:
            k *= 1.04
        # Skylight rakes the outer helmet and both pauldron edges.
        upper = exp(-((p[1]-73)/44)**4)
        rim = max(0,.91*x-.41*y)**5 * exp(-((p[1]-141)/59)**4)
        rim += upper*(2.12*max(0,-.81*x-.56*y+.13*z)**6
                      + .66*max(0,.85*x-.44*y+.21*z)**6)
        k += upper*(.31+1.3*max(0,-.23*x-.65*y+.72*z)**16)
        k += .16*exp(-((p[0]-80)/23)**2-((p[1]-140)/29)**2)
        return tuple(a+rim*b for a,b in zip(tint((48,35,28),
                     k+.69*max(0,.3*x-.56*y+.77*z)**36),(38,28,15)))
    edge = (47,34,26) if right else (43,31,25)
    dark = (23,15,16)

    def gilt(p,n):
        # Polished crests over the oxidized bronze.
        return tint(bronze(p,n),1.01+.19*max(0,-n[1]))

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
    # Split hip armour. The two outer tassets fan out above the hem.
    oval((84,216,26),(18,35,7),bronze)
    for s in (-1,1):
        for i in range(2):
            rows = []
            for j in range(8):
                v = j/7
                row = []
                for k in range(10):
                    u = k/9
                    dx = 11+u*24+(v**2.4)*(31-21*u)
                    p = (84+s*dx,178+14*i+v*(47-16*u),35-11*u-3*v+i*2)
                    n = (s*u*.55,.1-.35*v,1-u*.29)
                    c = tint(bronze(p,n),(.54 if k==0 else 1.04)+.15*sin(pi*u))
                    row.append((p,(u,v),c))
                rows.append(row)
            grid(rows)
            tube([(*row[0][0],1.45) for row in rows]+[(*rows[-1][5][0],1)],edge,.8)
        for w in (13,18):
            tube([(84+s*w,188,34,1),(84+s*w,226,34,1.6),
                  (84+s*w*.8,237,33,2),(84+s*w*.45,241+w*.32,31,2),
                  (84,243+w*.36,31,1.8)],gilt,.7)
        tube([(84+s*47,239,13,1),(84+s*29,252,21,2),(84,256,26,2)],edge)
    # Breastplate tapers into the belt, then flares in two shorter courses.
    tube([(84,85,0,17),(84,99,0,38),(84,114,1,37),
          (84,132,2,31),(84,152,1,29),(84,164,1,32)],bronze,.79,26)
    for y,r in [(194,39),(171,34)]:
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
    # Domed medallion with concentric rolled edges on a braided cord.
    tube([(84,87,26,1.9),(84,102,31,2.6),(84,122,34,2.4),
          (84,145,35,3.5),(84,161,35,1)],edge,.73)
    for y in (98,108,151):
        oval((84,y,34),(2.8,2.4,2),gilt,0,8,6)
    oval((84,137,36),(14,13,5),bronze,0,28,12)
    for radius,depth,width in [(12,39,1.45),(8,40,.85)]:
        tube([(84+radius*cos(i*pi/16),137+radius*sin(i*pi/16),depth,width)
              for i in range(33)],gilt,.9,8)
    oval((84,137,41),(7,7,2.3),gilt,0,18,8)
    # Helmet, recessed face, brow, moustache and beard.
    oval((84,76,5),(23,26,18),dark)
    oval((84,72,19),(12,18,10),bronze)
    for s in (-1,1):
        oval((84+s*16,73,10),(6,20,8),bronze,-.14*s)
        oval((84+s*6,69,29),(5,3,3),(9,7,9),-.21*s)
        oval((84+s*6,65,29),(7,3,3),bronze,-.31*s)
        tube([(84,77,30,3),(84+s*6,79,28,3),
              (84+s*12,83,25,1)],bronze)
    tube([(68,61,19,1),(74,58,25,1.5),(84,55,26,2.4),
          (94,58,25,1.5),(100,61,19,1)],edge)
    oval((84,72,31),(2.7,5.8,4),bronze)
    oval((84,71,35),(1.55,2,.9),(128,98,77),0,8,4)
    oval((84,87,25),(10,10,7),bronze)
    for s in (-1,0,1):
        tube([(84+s*5,80,30,3),(84+s*6,87,31,3.7),
              (84+s*5,93-abs(s),30,3),(84+s*4,96-abs(s),28,.4)],bronze,.84)
    # Low domed bell, rolled visor and cheek flaps.
    tube([(84,42,5,.2),(84,42,5,7),(84,44,5,13),(84,48,5,17),
          (84,55,5,20),(84,60,5,21),(84,62,5,24),(84,64,5,18)],bronze,1,28)
    for s in (-1,1):
        tube([(84,42,12,.7),(84+s*7,47,20,1.6),(84+s*12,57,22,1.3),
              (84+s*14,61,23,.6)],edge)
        tube([(84,56,27,1.4),(84+s*12,60,25,2),
              (84+s*21,65,14,2),(84+s*23,67,7,.5)],gilt)


def blossoms():
    layer(0,'flowers')
    for u,v,size,aspect,z in [(179,313,11,1.03,-25),(265,304,9,.65,-55),
                              (417,294,10,.94,-66),(422,315,6.5,.94,-29),
                              (574,319,9,1,-11),(1,345,11,.95,98)]:
        x = 320+(u-320)*(1-z/FOCAL)
        y = 180+(v-180)*(1-z/FOCAL)
        # Short stems inside broken footings, hidden by leaves at the base.
        foot = max(330,y+size*.82)
        for i in range(11):
            lateral = rand(-1,1)
            angle = rand(-.48,.48)
            h = (foot-y-size*.39)*(1-.58*abs(lateral))
            oval((x+lateral*size,foot-.45*h,z+rand(-6,0)),(6,h*.71,5),
                 tint((61,44,29),rand(.69,1.22)),angle,8,5,.17)
        for s in (-1,1):
            for i in range(3):
                oval((x+s*(3+i*2),y+size*.68+i,z+2),(5,1.8,1.2),
                     (55,44,26),-s*(.28+i*.19),7,4)
        for count,scale,depth in [(22,1,0),(17,.74,1.2),(11,.46,2.35)]:
            for j in range(count):
                a = (j+rand(-.18,.18))*tau/count+depth
                r = size*scale*rand(.53,.67)
                pos = (x+r*cos(a)*aspect,y+r*sin(a),z+depth+rand(0,.8))
                oval(pos,(size*.43*scale*aspect,size*.137*scale,1.08),
                     tint((150,95,114),rand(.83,1.24)),a,8,4)
        oval((x,y,z+3.5),(size*.22*aspect,size*.22,1.3),(209,161,105))
    layer(0,'petals')
    for i in range(113):
        x, y = rand(16,625),rand(-16,343)
        z = rand(-108,77) if i<100 else rand(82,151)
        size = rand(1.4,3.05) if z<80 else rand(2.6,4.1)
        oval((x,y,z),(size,size*rand(.39,.65),size*.3),
             tint((216,138,158),rand(.79,1.17)),rand(-pi,pi),9,5)


def pendulum():
    layer(0,'pendulum')
    block(301,188,6,8,6,11,(31,21,17))
    oval((301,188,9),(4,4,2),(49,33,24),0,14,6)
    oval((301,188,11),(1.8,1.8,1),(31,21,17),0,8,5)
    block(301,244,2.6,6.8,111,5.2,(54,39,30),1.33)
    block(298.6,244,2.8,1.2,106,2,(86,63,47),.35)
    block(301,289,6,12,12,13,(72,49,33),1.8)
    for y in (284,290):
        block(301,y,7,13,3,14,(91,64,42),1)
    # Lathed drum, turned lip, dark studs and rounded cap.
    y = 311
    rows = []
    for radius,z,tone in [(0,-16,.48),(18,-16,.47),(21,-13,.66),(21,9,.73),
                          (20.6,12,.9),(19.7,13,1.33),(18.5,13,1.1),
                          (18,10,.46),(17,10,.38),(16.7,12,1.27),
                          (16,12,.96),(14,13,.99),(12,14,.94),(10,14.5,.90),
                          (7,15,.92),(4,15.5,.91),(.01,16,.89)]:
        row = []
        for i in range(49):
            a = tau*i/48
            dx,dy = 1.035*radius*cos(a),1.035*radius*sin(a)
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
            color = tint((80,57,45),finish*(.98-.12*sin(a)+shine*1.55))
            row.append(((301+dx,y+dy,z_face-9), (i/48,radius/26),color))
        rows.append(row)
    grid(rows)
    for i in range(8):
        a = tau*i/8
        oval((301+16*cos(a),y+16*sin(a),4.4),(1.12,1.12,1.2),(63,39,28),0,8,5)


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
