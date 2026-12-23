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
                for channel in ((173,251,241,172,98), (87,191,160,110,68), (48,134,107,69,58))]
    # Scattered light on the open eastern horizon.
    amber = np.exp(-((u-520)/102)**2-((v-21)/96)**2)
    glow += 1.17*np.exp(-((u-352)/73)**2-((v-111)/47)**2)
    glow += .33*np.exp(-((u-322)/68)**2-((v-32)/69)**2)
    save('sky', np.stack([a+clouds+b*glow+c*amber
                          for a,b,c in zip(gradient, (29,73,49), (0,28,24))], 2))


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
    layer(-770, 'pagoda', shift=2)
    # Eaves flare upward at the tips. Distant surfaces pick up amber mist.
    def haze(pos, n):
        t = max(0,min(1,(pos[1]-42)/118))
        edge = max(0, (abs(pos[0]-318)-13)/28)
        return (89+27*t+9*edge,62+21*t+7*edge,43+18*t+5*edge)
    block(318, 48, 0, 61, 200, 57, haze, contrast=.14)
    for j, y in enumerate((6,26,48,72,98)):
        w = 33+4.5*j
        rows = []
        for f,width,k in [(-18,.44,1.07),(-8,.62,1.03),(-4,.98,1),(5,.97,.93),(10,.91,.89),(13,.61,.91)]:
            row = []
            for i in range(-10,11):
                t = i/10
                p = (318+t*w*width,y+f-6*t**4+cos(20*t)*.54,8+width*6)
                row.append((p,(t,f/81),tint(haze(p,None),k*(1+.025*cos(20*t)))))
            rows.append(row)
        grid(rows)
        for side in (-1,1):
            tube([(318+side*w*.85,y-4,14,3),(318+side*w,y-7,14,2.3),
                  (318+side*(w+1),y-10,14,.8)],haze,sides=5)
        for x in (302,334):
            block(x,y-18,4,5,27,6,haze)
    for x in [297,303,333,339]:
        block(x,120,6,6,34,7,haze,contrast=.1)
    layer(-520, 'pagoda')
    def landing(p,n):
        k = 1+.12*exp(-((p[0]-321)/26)**2-((p[1]-155)/23)**2)
        return tint((96,67,53),k)
    block(319,177,0,215,91,65,landing,contrast=.08,spacing=11)
    for x in (282,355):
        block(x,139,4,20,25,15,(101,74,57))
    # Fade the nosings into the landing. Shallower spacing and reduced
    # contrast at the top leave the lower twelve treads legible.
    def step_y(i):
        return 294-12.65*i+.148*i*i+.32*sin(i*1.5)
    for i in range(16):
        z = -85-i*21
        layer(z, 'pagoda' if i >= 9 else 'stone')
        top = step_y(i)
        width = 79-i*2.2
        fog = (min(i,12)/15)**1.84
        shade = (25+155*fog, 18+123*fog, 18+103*fog)
        def riser(p,n):
            # Diffuse light from the landing washes over the last few steps.
            haze = .48*fog*exp(-((p[0]-314)/25)**2)
            pool = exp(-((p[0]-315)/28)**2)
            return tint(shade, (1.12+haze)*(.84+.16*pool+.07*cos(p[0]*.24+i)+.05*sin(i*1.87)))
        visibility = min(1,((15-i)/9.5)**2.5)
        block(315, top+7, 0, width+6, 14, 24/unit, riser, 1, contrast=.5*visibility,spacing=10)
        block(315, top, .8, width+6, 2.95, 22/unit,
              lambda p,n: tint(riser(p,n),1+(.77-.7*fog)*visibility),
              1.03, wear=.29, contrast=.61*visibility,spacing=10)
        for side in (-1,1):
            block(315+side*(width/2+5), top-5, 1, 10, 27, 24/unit,
                  tint(shade, 1.36-.37*fog),contrast=.56)
    layer(-79)
    block(315,307,4,88,7,19,(80,58,42),1.3,0,.24,spacing=9)
    # Run a sloping stone stringer along each stair edge.
    layer(-85)
    for side in (-1,1):
        path = []
        for i in range(15):
            depth = -i*21/unit
            factor = 1-depth/FOCAL
            path.append((320+(-5+side*(43-1.14*i+2.3*sin(i*.32)))*factor,
                         180+(step_y(i)-195)*factor,depth,5.9*factor))
        def rail(p,n):
            t = min(1,max(0,-p.z*unit/315))
            return tint((36+143*t,23+108*t,21+91*t),.86-.29*n.y)
        tube(path,rail,1,12)
    layer(-84)
    for x in [272,358]:
        block(x, 293, 5, 13, 32, 14, (70,52,44))
        block(x, 275, 6, 16, 6, 16, (52,39,34))
        oval((x,267,3), (7.4,8.6,7.4), (68,51,48))
        oval((x,261,3), (4.6,4.4,4.6), (74,55,52))
        tube([(x,267,9,2.2),(x,272,9,3.6),(x,275,9,4.6)],(90,64,55),.61,9)
        for y in (281,300):
            block(x,y,7,15,4,17,(65,47,38),1.3)


def architecture(side):
    layer(-220, 'stone', side)
    block(136, 228, 0, 285, 168, 68, (26,17,14))
    # Recessed joints in staggered courses. A worn projecting sill casts
    # shade onto the blocks below, with light reflected from the paving.
    for row,(y,h,z,col) in enumerate([
            (231,15,6,(93,69,46)),(217,14,8,(119,84,55)),
            (202,15,5,(56,38,28)),(188,13,13,(130,99,66)),
            (174,15,5,(62,45,30)),(163,7,10,(51,31,22)),
            (154,11,14,(68,44,29))]):
        x = 82 if row%2 else 102
        while x < 269:
            w = min(270-x,rand(13,22) if row in (2,4) else rand(27,45))
            if 270-x-w < 12:
                w = 270-x
            tone = rand(.84,1.06)
            def masonry(p,n):
                wash = .49+.58*exp(-((p[0]-209)/54)**2)
                shade = 1-.41*exp(-((p[1]-196)/6)**2)
                return tint(col,tone*wash*shade)
            block(x+w/2,y,z+rand(-.55,.55),w-1.46,h-.84,20,
                  masonry,1.68,rand(-.024,.024),.36,contrast=.92,spacing=11)
            if row in (2,4) and w>16:
                # Shallow lozenge carved across the broad recessed faces.
                for sign in (-1,1):
                    tube([(x+3,y,7,.4),(x+w*.31,y+sign*3,7,1.8),
                          (x+w*.5,y+sign*4,7,2),(x+w*.69,y+sign*3,7,1.8),
                          (x+w-3,y,7,.4)],masonry,.85,7)
            x += w
    block(180,148,15,169,5,31,(50,32,23),1.5,.006,.32)
    block(31, 182, 3, 59, 170, 44, (28,21,21))
    if side:
        block(31, 69, 15, 80, 162, 44, (40,29,26))
        block(31, 12, 16, 82, 28, 48, (50,35,30))
    # Leave daylight outside the helmets and over the two cornices.
    lift = 7 if side else 0
    if not side:
        layer(-220, shift=0)
    block(95, 133-lift, 17, 83, 184, 45, (29,19,17), 3)
    for j in range(5):
        block(134,94+j*32-lift,18,19,31,45,(31,23,18),2.3,.02,.33)
    block(94, 45-lift, 18, 78, 28, 55, (42,31,25), 3, -.05 if side else .05)
    block(94, 51-lift, 21, 82, 7, 60, (45,28,22))
    # Set the upper left courses back to leave a strip of sky in L4.
    layer(16 if side else 196,'stone',side,-10 if side else 1)
    for i in range(10):
        col = (32,21,20) if i<3 else (53,32,26)
        if side:
            col = tint(col,1.22)
        course = tint(col,rand(.76,1.02))
        def reflected(p,n):
            glow = exp(-((p[1]-208)/93)**2-((p[0]-16)/31)**2)
            return tuple((t+glow*b)*(.81 if side else .38+.29*max(0,n.x))
                         for t,b in zip(course,(76,56,32)))
        block(-23 if side else (-29 if i<3 else -30),-4+i*42,rand(0,4),78+rand(-3,3),41.8,24 if not side and i<3 else 41,
              reflected, 2.8, rand(-.04,.04),.36,spacing=13)


def pavement():
    layer(0,'floor')
    # Dark bedding is visible through the joints and below the projecting curb.
    block(313,350,85,680,33,240,(62,41,27))
    block(313,344,85,680,5,84,(104,71,45),1.1)
    # The projecting nosing catches the sun just below the worn tile faces.
    for j in range(12):
        block(-9+j*59,341.4,91,58.6,3.6,17,(103,73,48),1.1,rand(-.009,.009),.22)
    for near, depth in [(-22,113),(48,70),(89,41)]:
        x = -28+rand(-18,18)
        def sunlight(p,n):
            px, _, z = p
            k = .985-.11*exp(-((px-320)/202)**4)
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
            k *= 1-.26*exp(-((abs(px-313)-181)/96)**2-((z+32)/67)**2)
            k *= 1-.37*exp(-((abs(abs(px-313)-163)-32)/19)**2-((z+27)/26)**2)
            if z>84 and n.z>.25:
                # Raking light across uneven courses of the front step.
                wash = .86+.12*sin(px*.065)+.33*exp(-((p[1]-342)/2.8)**2)
                return tint((68,44,33),k*wash*tone)
            # Broad reflection across the honed flat, broken at the tile bevels.
            sheen = exp(-((px-312+.54*z)/114)**2-((z-52)/52)**2)
            edge = min(1,abs(px-313)/170)
            return tint((116+4*sheen,93+5*sheen-6*edge,50+4*sheen+8*edge),k*tone)
        while x < 680:
            w = rand(48,71)
            tone = rand(.95,1.05)
            dz = rand(-1.6,1.6) if near>80 else 0
            block(x+w/2,336+rand(-.5,.5),near+dz,w-.84,14,depth+dz-2.9,
                  sunlight,1.85,rand(-.016,.016),.36,contrast=.86,spacing=6)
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
        return tint(chip,.71+.31*max(0,-n[1]))
    for side in (-1,1):
        px = 313+side*84
        for i in range(40):
            scatter = i >= 24
            x = px+rand(-41,41) if scatter else px+rand(-26,26)
            z = rand(-39,12) if scatter else rand(-66,-42)
            h = rand(1.1,3.7) if scatter else rand(3.0,7.4)
            width = h*rand(1.05,1.88)
            tilt = rand(-.55,.55)
            chip = tint((93,69,47),rand(.65,1.09))
            oval((x,328.5,z-2),(width*.85,.65,h*1.6),(36,23,17),0,7,3)
            if i%3==0:
                oval((x,329-h*.27,z),(width*.65,h*.63,h*.93),
                     rubble_light,tilt,7,5,.19)
            else:
                block(x,329-h*.35,z,width,h,h*1.3,rubble_light,.93,tilt,.66)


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
        light = .29+.74*u*u*(3-2*u)
        light *= 1-.33*min(1,max(0,(p[1]-284)/35))
        light *= 1-.19*max(0,(p[0]-x)/17)
        return tint((111,80,53),light*(.92 if side else 1))
    for j, (a,b) in enumerate(zip(courses,courses[1:])):
        block(x, (a+b)/2, rand(-.4,.8), 35+rand(-1.5,1.6), b-a-.75, 50,
              under_bridge,2.75 if j>=2 else 2.2,rand(-.036,.036),.41,
              contrast=.44 if j<2 else .89,spacing=7)
    for y in (243,264,285):
        # Traces of the same lotus on the eroded courses below the deck.
        relief(x,y,-.42,(.73 if side else .83)*(.65 if y==243 else 1), worn=True)
    # A projecting plinth catches reflected light at the stair threshold.
    block(x,320,3,38,11,43,under_bridge,1.8,0,.44)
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


def relief(x,y,z,k,worn=False):
    # Mirror two carved cloud scrolls around a pointed lotus bud.
    def carved(p,n):
        tooling = .11*n[2]-.26*n[1]+.15*sin(p[0]*2+p[1])
        return tint((126,94,58),k*(.96+tooling*(.47 if worn else 1)))
    for sign in (-1,1):
        for path in [
            [(0,8,1),(6,5,2),(13,4,2),(16,0,1.1),(14,-4,1.7),
             (10,-5,1.8),(8,-2,1.6),(10,0,1.4),(12,-1,.4)],
            [(0,6,1),(4,3,2),(5,-2,1.4),(0,-9,.6)],
            [(0,1,.7),(2,-4,1.6),(9,-8,1.2),(15,-7,.3)]]:
            tube([(x+sign*u,y+v,z,r) for u,v,r in path],carved,.41 if worn else .72,8)
    oval((x,y,z),(2,4,1.6),carved,0,8,5)


def platforms():
    layer(0, 'deck')
    # L4 standing lines mapped to L1, all intersecting the Z=0 lane.
    block(313,181,22,175,5,90,(43,30,23))
    joints = [225,263,315,352,401]
    for x0,x1 in zip(joints, joints[1:]):
        block((x0+x1)/2,180.1,rand(27,30),x1-x0-.7,rand(9.7,10.6),94,
              tint((106,86,59),rand(.98,1.05)),1.38,rand(-.013,.013),.33,spacing=6)
    for x in [233,391]:
        block(x,174.4,42,20,5,69,(108,83,53),1.0)
        block(x,170,33,14,5,50,(102,80,48),.7)
    # Stepped stone returns, with a broad haunch at the bearing.
    for s in (-1,1):
        for j,(dx,w) in enumerate([(64,27),(68,19),(71,14)]):
            block(313+s*dx,186.5+j*4,2-j*3,w,6,45,
                  (44-j*5,30-j*3,21-j*2),1.4,.04*s,.21)
        # Inclined corbels spring from the inner faces behind the drum.
        block(313+s*56,192,-33,21,9,44,(23,16,12),1.5,s*.69,.36)
        block(313+s*56,195,-31,20,2.4,21,(49,35,25),.7,s*.69,.24)
    layer(-64, 'stone')
    for a,b,h in [(265,286,17),(286,303,19),(303,319,20),(319,337,19),(337,360,17)]:
        block((a+b)/2,175-h/2,0,b-a-.7,h,14,tint((97,74,48),rand(.75,1.06)),2,rand(-.06,.06))
    # A fixed cast half-round socket hangs flush against the deck soffit.
    layer(0, 'stone')
    for r,z,t in [(10,7,(33,23,19)),(7,8,(38,27,21))]:
        grid([[((301+d*r*cos(a),185+d*r*sin(a)*.7,z),(cos(a)*.2,d*.2),t)
               for a in (pi*i/20 for i in range(21))] for d in (.01,1)])
    ledge(False, [96,119,146,174,210], 51)
    ledge(True, [413,441,469,494,521,541], 43)


def ledge(right, edges, front):
    # Shared fracture paths run across the whole depth of each slab.
    # Profiles stay aligned across the gap, even where a corner has spalled.
    layer(0, 'deck')
    fractures = []
    for edge in edges:
        lean = rand(-6,6)
        fractures.append([edge+lean*(j/12-.5)+rand(-2.2,2.2) for j in range(13)])
    for i,(left,right_edge) in enumerate(zip(fractures, fractures[1:])):
        z0 = front+rand(-5,5)
        top = 245+rand(-.55,.55)
        tone = rand(.91,1.05)
        rows = []
        for j in range(13):
            row = []
            for u,drop,lit in [(0,7,.2),(0,2,.44),(.04,.3,1.14),(.2,0,1),
                               (.42,0,1),(.63,0,1),(.8,0,1),(.94,.4,.99),(1,2,.52),(1,7,.2)]:
                x = left[j]+.42+u*(right_edge[j]-left[j]-.84)
                if right and i == len(edges)-2:
                    x -= 17*u*(j/12)**2
                elif not right and i == 0:
                    x += 14*(1-u)*(j/12)**2
                z = -58+(z0+58)*j/12+rand(-1.35,1.35)
                corner = (1-u if right else u)
                end_piece = (right and i==0) or (not right and i==len(edges)-2)
                if end_piece:
                    z -= 19*corner**2*(j/12)**3
                    x += (7 if right else -6)*corner**3*max(0,(j-5)/7)
                if not right:
                    # The broken inner corner recedes to the back of the shelf.
                    x -= 32*max(0,(x-146)/64)**1.76*(j/12)**1.68
                k = tone*lit*(1.07-.0036*abs(x-(415 if right else 204)))
                y = top+drop+rand(-.33,.33)
                if not right:
                    y += 1.2+min(2.1,max(0,(179-x)*.035))
                    k *= .81+.16*exp(-((x-150)/27)**2)
                else:
                    y += .3*(j/12)**2
                    k *= .92
                if end_piece:
                    y += max(0, (j-6)*.69)*corner**3
                    if not right:
                        k *= 1-.56*corner**1.25
                        x -= 6*corner**1.2*(j/12)**2
                k *= 1-.32*(1-abs(u*2-1))**9*max(0,(j-10)/2)
                row.append(((x,y,z),(x/98,z/98),tint((105,79,54),k*rand(.81,1.17))))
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
        block(center,254,front-11,99,5,90,(26,17,14))
        for x in (442,508):
            for y,w,h in [(259,28,6),(264,21,5),(272,18,11),(284,17,13),
                          (295,18,9),(303,22,7),(310,26,7)]:
                block(x,y,-25,w*.88,h,24,tint((39,26,20),.56+(y-259)*.007),
                      1.5,rand(-.026,.026),.28)
    else:
        block(140,259,front-6,78,4,88,(31,21,17),1,-.026)
        for x in (111,173):
            block(x,282,-37,11,55,32,(27,19,15),2)
            block(x,310,-31,16,6,36,(34,23,19),1.4)
            block(x,267,-36,14,5,32,(29,21,18),1.4)
    # Deep shadow inside the arcade behind the freestanding columns.
    block(center,292,-117,123,72,26,(18,12,11))
    for i in range(4):
        block(center-45+i*30,319,-93,30,11,35,(34,24,19),2,.025,.36)
    block(center,317,-48,108,3,52,(30,22,19),1.1,-.01,.23)
    for i in range(12):
        h = rand(3,7)
        block(center+rand(-47,47),316-.4*h,rand(-81,-44),rand(4,9),h,9,
              tint((59,40,28),rand(.63,1)),1,rand(-.24,.24),.4)


def lion():
    # A single carving shared by the guardians. Work in a local frame with
    # +z out through the nose, then turn the entire skull towards the stairs.
    layer(-320, 'lions')
    step = 1.32
    origin = np.array([-111, -115, -85])
    shape = (169, 178, 144)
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
            for x,y,z,r in np.linspace(p,q,5):
                sculpt((x,y,z),(r,r,r),blend=blend,cut=cut)

    # The neck is buried between two ranks of cloud-shaped locks. Sweep the
    # outside locks up the temple, with shorter volutes below the ears.
    sculpt((0,-4,-5),(63,68,50),blend=10)
    sculpt((0,47,-27),(59,55,34),blend=12)
    sculpt((0,3,24),(52,51,31),blend=9)
    for s in (-1,1):
        for i,(x,y,z,r) in enumerate([
                (62,-51,-1,32),(78,-17,-9,25),(79,14,-7,23),
                (72,42,-5,22),(56,68,-3,21),(33,83,-8,17),
                (21,-60,22,29),(48,-41,31,25),(60,-10,26,20),
                (63,19,19,18),(56,46,15,16),(42,66,13,14)]):
            sculpt((s*x,y,z),(r*1.03,r*1.16,r),s*.35,7)
            curl = []
            for t in np.linspace(0,1,21):
                a = -.9 + .43*i + t*tau*1.17
                d = (1.08-.98*t)*r
                curl.append((s*(x+d*cos(a)),y+d*sin(a),z+r*(.48+.60*t),r*(.33-.16*t)))
            stroke(curl,2.6)
        # Flared cheeks and an upswept folded ear.
        sculpt((s*43,20,28),(16,31,18),s*.36,7)
        sculpt((s*54,-30,24),(14,29,18),s*.74,6)
        sculpt((s*55,-32,39),(9,20,11),s*.74,3,True)
        # Overhanging double brow and inset, forward-looking eye.
        sculpt((s*26,-18,43),(28,17,17),-s*.47,7)
        sculpt((s*11,-28,47),(12,25,12),-s*.49,6)
        stroke([(s*x,y,z,r) for x,y,z,r in [
            (6,-5,52,5),(15,-9,58,7),(29,-17,56,7),(41,-24,47,6),
            (43,-30,44,4),(38,-32,45,3),(35,-29,47,1.5)]])
        sculpt((s*25,1,49),(17,9,14),-s*.24,2.3,True)
        sculpt((s*25,1,43),(9,8,10),0,1.6)
        stroke([(s*x,y,z,r) for x,y,z,r in [
            (12,5,51,2),(24,10,48,4),(37,7,43,5),(45,-3,38,3)]])
        # The beard folds back from the corners of the mouth.
        stroke([(s*x,y,z,r) for x,y,z,r in [
            (49,9,37,1),(46,22,43,6),(38,37,39,7),(30,51,32,3)]])
    # Squat nose, curled flanges, divided upper lip and deeply cut nares.
    sculpt((0,2,50),(15,22,11),blend=6)
    sculpt((0,14,64),(18,11,10),blend=4)
    sculpt((0,18,68),(9,9,7),blend=3)
    for s in (-1,1):
        sculpt((s*15,27,53),(23,14,17),-s*.24,5)
        sculpt((s*16,14,65),(8,8,9),0,3)
        sculpt((s*12,17,72),(6,3.9,7),s*.4,1.4,True)
        stroke([(s*x,y,z,r) for x,y,z,r in [
            (2,34,66,3),(11,36,66,4),(23,34,60,4),(32,28,53,4),
            (34,22,52,3),(30,20,54,2)]])
    sculpt((0,33,68),(2,9,3),0,1.2,True)
    # Separate lower jaw. Excavate the throat across the jowls so the
    # fangs read in silhouette against the unlit back of the mouth.
    sculpt((0,60,30),(32,16,26),blend=5)
    sculpt((0,61,46),(26,12,15),blend=4)
    sculpt((0,45,52),(34,12,31),0,1.7,True)
    for s in (-1,1):
        stroke([(s*x,y,z,r) for x,y,z,r in [
            (0,62,57,4),(16,61,54,5),(26,55,47,5),
            (33,42,39,4),(36,34,39,2)]])
        stroke([(s*x,y,z,r) for x,y,z,r in [
            (6,64,51,3),(14,68,45,4),(24,66,36,4),(31,60,28,1)]])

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
        faces.extend(q[:,::-1].tolist())

    # Broad warm reflection on the polished crown and sharp glints on ridges.
    normals = np.stack([g[mask] for g in np.gradient(field)],axis=1)
    normals /= np.maximum(.001,np.linalg.norm(normals,axis=1,keepdims=True))
    # Tilt the ridge of the forehead down toward the central lane. The
    # survey gives projected coordinates, so undo the projection as we
    # place each vertex back at its carved depth.
    yaw, pitch, roll = .78, .485, .27
    rotation = np.array([[cos(roll),-sin(roll),0],[sin(roll),cos(roll),0],[0,0,1]]) @ np.array(
        [[cos(yaw),0,sin(yaw)],[0,1,0],[-sin(yaw),0,cos(yaw)]]) @ np.array(
        [[1,0,0],[0,cos(pitch),sin(pitch)],[0,-sin(pitch),cos(pitch)]])
    def bow(points):
        return (np.asarray(points) @ rotation.T)*[.815,1,1] + [219, 15, 7]
    normals = normals @ rotation.T
    x,y,z = bow(coords).T
    nx,ny,nz = normals.T
    def spec(direction, power):
        return np.maximum(0,normals@direction)**power
    diffuse = .62+.36*nz-.24*ny+.13*nx
    diffuse *= .83+.39*np.exp(-((y-14)/41)**2)
    diffuse *= 1-.21*np.exp(-((y-100)/27)**2)
    glint = .35*spec([.36,-.56,.746],8)+.86*spec([.31,-.54,.782],48)
    glint += .56*spec([-.64,-.26,.722],30)
    rim = .97*spec([.91,-.24,.337],6)+.78*spec([-.91,-.38,.16],5)
    light = (rim+glint)*(.4+.38*np.exp(-((y-28)/55)**2))
    light += .42*np.exp(-((x-146)/16)**2-((y-7)/55)**2)
    light += .63*np.exp(-((x-284)/17)**2-((y-63)/37)**2)
    light += .28*np.exp(-((x-234)/23)**2-((y-6)/33)**2)
    color = diffuse[:,None]*[47,38,32]+light[:,None]*[65,51,42]
    color *= (1-.11*np.exp(-((y-78)/24)**2))[:,None]
    # Deep cavities retain very little of the light reaching the ridges.
    u,v,w = coords.T
    color[(abs(u)<32)&(v>33)&(v<53)&(w<50)] *= .28
    color[(abs(u)<18)&(v>13)&(v<21)&(w>65)&(w<69)] *= .68
    depth = unit*(1-z/FOCAL)
    verts.extend(np.stack((7+(x-320)*depth,-base-z*unit,149+(180-y)*depth),axis=1)/H)
    uvs.extend(np.stack(((x-.38*z)/122,1-(y+.24*z)/122),axis=1))
    colors.extend(np.column_stack((color.clip(0,255),np.full(len(x),255))))
    for s in (-1,1):
        oval(bow([s*24,1,52]),(4.6,4.4,2.3),(23,16,13))
        oval(bow([s*24+1,-1,54]),(1.5,1.5,1.1),(128,99,60),sides=8,rings=5)
        tube([(*bow([s*a,b,c]),r) for a,b,c,r in [
            (20,31,63,4.6),(21,39,65,3.8),(20,47,64,2.5),(17,53,62,.4)]],
             (102,79,59))
        tube([(*bow([s*14,b,c]),r) for b,c,r in [
            (60,54,3.5),(55,55,2.9),(49,55,.3)]],(53,41,33))
        for j in range(3):
            oval(bow([s*(3+5*j),38,61-j]),(2.7,3.2,3),(61,49,40),sides=8,rings=5)
    # Throat and the last, billowing row of the mane descending into
    # the collar behind the chin. Smaller locks overlap the deep return.
    oval((219,73,-41),(56,60,30),(32,23,19),.18,22,13,.06)
    for i,(x,y,z,r) in enumerate([(283,12,-29,21),(282,36,-28,18),
                                  (272,57,-27,16),(259,79,-28,17),
                                  (244,98,-30,17),(226,108,-25,13)]):
        def backlight(p,n):
            glow = min(1,max(0,(p[0]-x)/r))
            k = .78+.29*n[2]-.26*n[1]+.39*n[0]
            return tuple(v*k+b*glow*glow for v,b in zip((46,36,32),(60,43,31)))
        oval((x,y,z),(r,r*1.12,r*.95),backlight,.44,18,11,.05)
        arc = []
        for t in np.linspace(0,1,28):
            a = .87*i+1.87-t*tau*1.19
            d = r*(1-.89*t)
            arc.append((x+d*cos(a),y+d*sin(a),z+r*(.34+.68*t),r*(.28-.11*t)))
        tube(arc,backlight,1.14,10)
    # Lion's shoulder, raised collar and three knuckles on the plinth.
    oval((167,127,-34),(84,43,35),(33,26,24),.45,26,14,.03)
    tube([(108,61,-4,11),(138,86,0,23),(169,110,5,27),
          (202,125,3,21),(241,135,0,9)],(41,32,29),.95,22)
    for j in (0,1):
        tube([(108,73+10*j,4,3),(142,99+10*j,19,6),
              (173,118+10*j,24,5),(208,133+10*j,22,5),
              (245,135+10*j,11,2)],(52,39,31),.81,12)
    for j in range(3):
        oval((191+13*j,128+j*2,25),(11,16,10),(42,33,28),-.53,14,8,.04)


def guardian():
    layer(-157, 'guards')
    def bronze(p,n):
        x,y,z = n
        k = .57+.18*z-.36*y+.16*x
        k += .47*max(0,.47*x-.66*y+.58*z)**16
        k += .46*max(0,-x)**8+.46*max(0,x)**7
        k *= .61+.5*exp(-((p[0]-121)/23)**2)+.43*exp(-((p[1]-229)/22)**2)
        k += .55*max(0,.86*x-.5*y)**7
        k *= .9+.1*sin(p[0]*.46+p[1]*.22)
        # Raking sunlight across the crest, sleeve and folds of the skirt.
        upper = exp(-((p[1]-66)/39)**4)
        rim = .83*max(0,.91*x-.41*y)**5 * exp(-((p[1]-141)/59)**4)
        rim += upper*(1.58*max(0,-.81*x-.56*y+.13*z)**6
                      + .44*max(0,.85*x-.44*y+.21*z)**6)
        k += upper*(.14+.65*max(0,-.23*x-.65*y+.72*z)**16)
        k += .33*exp(-((p[0]-85)/19)**2-((p[1]-139)/17)**2)
        k += .72*exp(-((p[0]-81)/12)**2-((p[1]-53)/9)**2)
        k += .25*exp(-((p[0]-80)/29)**2-((p[1]-36)/9)**2)
        k += .44*exp(-((p[0]-75)/8)**2-((p[1]-56)/9)**2)
        k += .26*exp(-((p[0]-119)/33)**2-((p[1]-289)/12)**2)
        k += .27*exp(-((p[0]-128)/9)**2-((p[1]-193)/14)**2)
        k += .43*exp(-((p[0]-118)/15)**2-((p[1]-206)/38)**2)
        k += .27*exp(-((p[0]-92)/17)**2-((p[1]-125)/42)**2)
        k += .25*exp(-((p[0]-65)/26)**2-((p[1]-290)/18)**2)
        k += .32*exp(-((p[0]-85)/24)**2-((p[1]-217)/29)**2)
        return tuple(a+rim*b for a,b in zip(tint((38,29,24),k),(43,30,17)))

    def gilt(p,n):
        return tint(bronze(p,n),1.14+.28*max(0,-n[1]))

    def shadow(p,n):
        return tint(bronze(p,n),.58)

    # Tapering greaves, upturned shoe tips, and the separate stone soles.
    for s in (-1,1):
        x = 85+25*s
        tube([(x,228,-2,14),(x,255,0,13),(x+s*2,271,2,10),
              (x+s*3,286,4,11)],bronze,1.2,16)
        for y,w in [(261,13),(273,12),(281,13)]:
            tube([(x+s*2,y-3,3,w-2),(x+s*2,y,3,w),
                  (x+s*2,y+2,3,w-2)],gilt,1.03,14)
        tube([(x+s*2,274,3,8),(x+s*4,286,8,11),(x+s*10,293,14,9),
              (x+s*23,294,18,6),(x+s*27,289,19,2)],bronze,1.18,16)
        block(x+s*11,299,23,38,6,40,(38,26,21),2.4)
    for y,h,w,z in [(305,6,114,26),(317,18,107,19)]:
        block(85,y,z,w,h,78,(29,19,17),2,0,.43)
    # Recessed robe and a stepped, split apron. The return of each panel
    # curls around the hips and tucks under the next course at the belt.
    tube([(85,137,0,27),(85,181,0,35),(85,226,0,41),
          (85,244,0,48),(85,250,0,44)],shadow,.64,26)

    def panel(lo,hi,top,bottom,curve,front,tone):
        rows = []
        for v,rim,k in [(0,-2,.54),(.07,0,.92),(.43,0,1),(.8,0,1),
                        (.89,-.5,.74),(.94,.6,1.25),(1,.5,.92),(1.02,-3,.41)]:
            row = []
            for i in range(19):
                u = i/18
                d = lo+(hi-lo)*u
                dx = d*(.82+.21*v*v)
                y = top+v*(bottom-top+curve(u))
                z = front+v*4-.013*dx**2+rim
                if i in (0,18):
                    z -= 2
                p = (85+dx,y,z)
                c = bronze(p,(dx*.017,-.13-.17*v,1-dx*dx*.00023))
                edge = .45 if i in (0,18) else 1.13 if i in (1,17) else 1
                row.append((p,(u,v),tint(c,tone*k*edge)))
            rows.append(row)
        grid(rows)

    panel(-52,52,183,257,lambda u:-12*(2*u-1)**2,26,.96)
    panel(-21,21,180,253,lambda u:-11*(2*u-1)**4,30,.69)
    panel(-14,14,185,248,lambda u:-8*(2*u-1)**4,32,.88)
    for s in (-1,1):
        tube([(85+s*d,y,37-.013*d*d,r) for d,y,r in [
            (14,193,.8),(15,222,1.6),(14,239,1.9),(11,246,2.4),(6,248,2.4),
            (0,249,1.9)]],gilt,.95,9)
        for y in (113,120):
            tube([(85+s*7,y+5,27,1),(85+s*24,y,19,1.7),
                  (85+s*30,y-1,12,.5)],bronze,.85,7)
    for s in (-1,1):
        panel(12*s,47*s,171,201,lambda u:35*(1-(1-u)**2),34,1.09)
        tube([(85+s*d,y,38-.013*d*d,w) for d,y,w in [
            (11,200,1.6),(16,214,2.1),(25,226,2.3),(38,233,2.4),(48,234,1)]],gilt,.82,8)
    for j in range(2):
        w = 42-j*5
        for a,b in [(-w,-19),(-19,19),(19,w)]:
            panel(a,b,156-j*12,197-22*j,lambda u:1.4*sin(u*pi),38+j*2,1-.11*j)
    # Cuirass and girdle. One small cast lion head sits between the straps.
    tube([(85,84,0,13),(85,99,1,36),(85,114,0,32),(85,134,1,28),
          (85,149,2,29),(85,164,1,34)],bronze,.88,28)
    for y,w in [(128,30),(136,29),(146,30),(154,31),(164,33)]:
        tube([(85,y-8,3,w-2),(85,y-2,3,w),(85,y,3,w+1),
              (85,y+1,3,w-2)],bronze,.93,22)
    for s in (-1,1):
        tube([(85+s*11,88,21,2),(85+s*6,99,29,3),
              (85+s*2,110,31,2),(85,133,35,1.5)],gilt,.91,8)
        for d in [10,23]:
            tube([(85+s*d,146,35-.014*d*d,1.8),
                  (85+s*(d+1),164,39-.014*d*d,2.3)],gilt,.71,8)
        for d in (16,23):
            oval((85+s*d,138,32-.016*d*d),(1.3,1.2,1),gilt,0,7,4)
    oval((85,138,34),(14,9.5,5),gilt)
    for s in (-1,1):
        tube([(85+s,137,39,1.3),(85+s*5,135,39,2),
              (85+s*10,134,37,1.3),(85+s*13,131,35,.5)],gilt,.9,8)
        oval((85+s*5,138,38),(2.5,1.3,1),shadow,0,8,4)
        tube([(85,142,38,2),(85+s*5,143,38,2.4),
              (85+s*9,141,37,1)],gilt,.86,7)
    oval((85,139,39),(3.5,2.7,2.8),gilt,0,10,6)
    # Hanging open hands with a gap between the thumb and fingertips.
    for s in (-1,1):
        x = 85+45*s
        tube([(x-s*5,109,3,11),(x-s,126,4,10),(x+s*2,140,6,9),
              (x+s*2,154,7,7.6),(x+s*3,161,8,8.6)],bronze,1.12,14)
        tube([(x+s*2,158,7,7),(x+s*3,164,10,8.8),(x+s*3,176,12,7),
              (x+s,185,15,6)],bronze,1.15,14)
        for y,w in [(152,9),(160,10),(182,7)]:
            tube([(x+s*2,y-2,9,w-1),(x+s*2,y,9,w+1),(x+s*2,y+2,9,w-.8)],gilt,1.12,12)
        oval((x+s,189,16),(7.1,8.9,6.3),bronze,-.23*s,12,7)
        for i in range(4):
            d = x+s*(6.8-3.81*i)
            length = (9,13,15,12)[i]
            tube([(d,193,14+i*1.6,2),(d+s*.9,197,15+i*1.6,1.85),
                  (d+s*.4,192+length,16+i*1.6,1.58),
                  (d-s*2,193+length,17+i*1.6,.75)],gilt,1.25,7)
        tube([(x-s*3,186,20,2.6),(x-s*7,190,22,2.8),
              (x-s*12,195,21,2.1),(x-s*11,199,20,.8)],gilt,1,8)
        # Flared shoulder shells, with a raised ridge and a rolled lower hem.
        for j in (1,0):
            rows = []
            for i in range(11):
                v = i/10
                row = []
                for m in range(17):
                    u = m/16
                    x = 85+s*(11+45*u+4*v-2*j)
                    y = 87+12*(1-(1-u)**3)-2*u**6+8*v+5*j
                    z = 18+8*sin(pi*u)-9*u*u+4*sin(v*pi)-3*j
                    c = bronze((x,y,z),(s*(u-.5),v-.72,.74))
                    k = (.66 if j else 1.16)*(.56 if i==10 else 1.34 if i in (1,8) else 1)
                    row.append(((x,y,z),(u,v),tint(c,k)))
                rows.append(row)
            grid(rows)
        tube([(85+s*14,88,17,2),(85+s*24,96,24,2.8),
              (85+s*38,98,25,1.8),(85+s*49,98,17,1),
              (85+s*56,97,11,.4)],gilt,1,8)
        for j in range(3):
            oval((85+s*(28+8*j),105+j*.6,27-j*2),(1.55,1.6,1.6),gilt,0,7,4)

    # Human features under the brim. Light on the nose, cheeks, folded
    # moustache and lower lip breaks up the shadow cast by the helmet.
    def face(p,n):
        return tint((39,32,27),.51+.41*n[2]-.21*n[1]-.42*n[0])
    oval((85,74,10),(17,23,16),shadow,0,22,12)
    oval((85,73,20),(13.8,17,12),face,0,20,12)
    for s in (-1,1):
        oval((85+s*7.6,76,28),(5.4,5.1,3.3),face,.36*s,10,7)
        oval((85+s*5.6,72,31),(4,1.5,1.2),(18,12,12),-.23*s,10,5)
        tube([(85+s*1,71,32,1.35),(85+s*6,68,33,2.3),
              (85+s*11,68,29,1.14)],face,1,9)
        tube([(85+s,80,33,1.5),(85+s*6,81,32,1.8),
              (85+s*10,85,29,.5)],shadow,1,8)
        tube([(85+s*15,61,16,3),(85+s*17,72,17,4),
              (85+s*19,85,11,5),(85+s*22,93,6,2)],bronze,1.42,10)
    tube([(85,69,31,1.6),(85,76,34,2.3),(85,78,34,3),
          (85,79,32,1)],face,1.12,12)
    oval((85,83,31),(4.3,1.4,2),face,0,10,5)
    tube([(85,84,24,10),(85,91,25,8),(85,96,24,6),(85,99,23,2)],bronze,.88,14)
    for i in (-1,0,1):
        tube([(85+i*5,85,31,2.4),(85+i*4,90,32,2.1),
              (85+i*2,94,29,1.3)],bronze,1,7)
    # Turned conical cap with an everted brim, upstanding finial and ribs.
    tube([(85,32,7,.5),(85,37,7,5),(85,44,7,7),(85,47,7,12),
          (85,53,7,14),(85,60,7,18),(85,63,7,21),(85,65,7,23),
          (85,66,7,18)],bronze,1.04,32)
    oval((85,37,7),(4.4,4.4,4.4),gilt,0,10,6)
    for s in (-1,1):
        tube([(85,45,14,.7),(85+s*8,51,18,.9),
              (85+s*14,59,20,1.3),(85+s*17,63,22,.7)],bronze,1,8)
        tube([(85,61,30,1.1),(85+s*9,63,29,1.6),
              (85+s*19,65,22,1.3),(85+s*24,64,7,.5)],shadow,1,9)


def blossoms():
    layer(0,'flowers')
    # Foreground flower head sits in front of the near jamb. The other
    # clusters grow from the footings, partially enclosing the stem.
    for u,v,size,aspect,z in [(179,312,10.8,1,-18),(265,306,10.2,.53,-59),
                              (416,290,10.7,.89,-74),(422,315,7.4,.93,-47),
                              (574,319,9.4,1,-11),(2,346,3.8,1,307)]:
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
        for count,scale,depth in [(21,1,0),(13,.62,.068)]:
            for j in range(count):
                a = (j+rand(-.16,.16))*tau/count+depth*25
                length = scale*size*rand(.91,1.11)
                tone = rand(.68,1.08)*(.68 if u>500 or u<10 else .9)
                rows = []
                for r,w,k in [(.09,.03,.68),(.38,.067,.78),(.72,.09,1),
                              (.92,.083,1.03),(1,.038,.88)]:
                    row = []
                    for f in (-1,0,1):
                        dx = length*(r*cos(a)-w*f*sin(a))
                        dy = length*(r*sin(a)+w*f*cos(a))
                        p = (x+dx*aspect,y+dy,z+size*(depth+.026*f*f+.055*sin(4*r)))
                        c = tint((190,135,144),tone*k*(.86 if f else 1.09))
                        row.append((p,(.5+.05*f,r*.2),c))
                    rows.append(row)
                grid(rows)
        oval((x,y,z+.16*size),(size*.24*aspect,size*.24,size*.098),(215,165,83))
    layer(0,'petals')
    # Two-sided cupped petals. Radial coverage and distance to the lens
    # drive soft edges in the translucent pass. No dust particle layer.
    for i in range(125):
        x,y = rand(-28,666),rand(-14,346)
        z = rand(-126,76) if i%10 else rand(100,208)
        a = rand(-pi,pi)
        size = rand(1.51,3.12) if z<80 else rand(2.3,4.2)
        aspect = rand(.37,.73)
        color = tint((226,145,171),rand(.69,1.1))
        rows = []
        for j in range(4):
            r = j/3
            row = []
            for k in range(10):
                t = k*tau/9
                dx = r*size*cos(t)
                dy = r*size*aspect*sin(t)*(1+.27*cos(t))
                p = (x+dx*cos(a)-dy*sin(a),y+dy*cos(a)+dx*sin(a),z+.32*size*r*r)
                row.append((p,(1-r,y/360),tint(color,.87+.17*cos(t)*r)))
            rows.append(row)
        grid(rows)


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
    for radius,z,tone in [(0,-16,.42),(18,-16,.41),(21,-13,.49),(21,9,.48),
                          (20.6,12,.78),(19.7,13,.93),(18.5,13,.74),
                          (18,10,.39),(17,10,.42),(16.7,12,1.01),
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
                finish += .085*hammer
                z_face = z+.29*hammer
            else:
                z_face = z
            if 18 < radius <= 20.6:
                finish *= 1.01+.28*cos(2*a+1)+.17*sin(4*a)
            color = tint((78,53,41),finish*(1-.12*sin(a)+shine*1.24))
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
    weight = .031 if batch_name == "lions" else .039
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
            simplify.ratio = min(1, 23600 / len(points))
            bpy.ops.object.modifier_apply(modifier=simplify.name)
        if name in ('guards','lions'):
            # Instance the same mesh across the stair axis, including bevels,
            # AO and the UV map. The columns are closer than the lions.
            twin = bpy.data.objects.new(name+'_east', obj.data)
            twin.scale.x = -1
            gap, depth = (13,320) if name == 'lions' else (-2,157)
            twin.location.x = (14+gap*(1+depth/FOCAL))/H
            bpy.context.collection.objects.link(twin)
    bpy.ops.export_scene.gltf(filepath=str(OUT/'lion_temple.glb'),export_format='GLB',
        export_normals=True,export_materials='NONE',export_vertex_color='ACTIVE',export_animations=False,
        export_cameras=False,export_lights=False,export_yup=True)


textures()
vista()
lion()
guardian()
for side in [False, True]:
    architecture(side)
    pier(side)
pavement()
platforms()
blossoms()
pendulum()
export()
