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
        return (91+13*t+14*edge,63+13*t+9*edge,46+12*t+8*edge)
    block(318, 48, 0, 53, 200, 57, haze, contrast=.14)
    for j, y in enumerate((6,26,48,72,98)):
        w = 30+4.6*j
        rows = []
        for f,width,k in [(-18,.44,1.07),(-5,.62,1.03),(-4,.98,1),(3,.97,.93),(6,.86,.89),(10,.58,.91)]:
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
        return tint((83,57,45),k)
    block(319,177,0,215,102,65,landing,contrast=.08,spacing=11)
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
        fog = (min(i,12)/15)**2.12
        shade = (25+144*fog, 18+112*fog, 19+97*fog)
        def riser(p,n):
            # Diffuse light from the landing washes over the last few steps.
            haze = .32*fog*exp(-((p[0]-314)/25)**2)
            pool = exp(-((p[0]-315)/28)**2)
            return tint(shade, (1.12+haze)*(.84+.16*pool+.07*cos(p[0]*.24+i)+.05*sin(i*1.87)))
        visibility = min(1,((14-i)/9.5)**2.4) if i<14 else 0
        block(315, top+7, 0, width+6, 14, 24/unit, riser, 1, contrast=.5*visibility,spacing=10)
        block(315, top, .8, width+6, 2.95, 22/unit,
              lambda p,n: tint(riser(p,n),1+(.77-.7*fog)*visibility),
              1.03, wear=.29, contrast=.61*visibility,spacing=10)
        for side in (-1,1):
            block(315+side*(width/2+5), top-5, 1, 10, 27, 24/unit,
                  tint(shade, 1.36-.37*fog),contrast=.56)
    layer(-79)
    block(315,307,4,88,7,19,(88,66,48),1.3,0,.24,spacing=9)
    block(315,305.5,5,86,2.4,15,(154,129,94),.8,0,.18,spacing=8)
    # Run a sloping stone stringer along each stair edge.
    layer(-85)
    for side in (-1,1):
        path = []
        for i in range(15):
            depth = -i*21/unit
            factor = 1-depth/FOCAL
            path.append((320+(-5+side*(43-1.14*i+2.3*sin(i*.32)))*factor,
                         180+(step_y(i)-195)*factor,depth,7.4*factor))
        def rail(p,n):
            t = min(1,max(0,-p.z*unit/315))
            return tint((38+125*t,30+100*t,31+89*t),.91-.39*n.y)
        tube(path,rail,1,12)
        for j in (3,7,11):
            collar = []
            for t,w in [(-.31,1),(-.22,1.23),(.18,1.23),(.27,1)]:
                a,b = path[j],path[j+1]
                collar.append((*[a[i]+t*(b[i]-a[i]) for i in range(3)],a[3]*w))
            tube(collar,rail,1,12)
    layer(-84)
    for x in [272,358]:
        block(x, 293, 5, 13, 32, 14, (70,52,44))
        block(x, 275, 6, 16, 6, 16, (52,39,34))
        oval((x,267,3), (7.4,8.6,7.4), (79,66,63))
        oval((x,261,3), (4.6,4.4,4.6), (88,68,64))
        tube([(x,267,9,2.2),(x,272,9,3.6),(x,275,9,4.6)],(90,64,55),.61,9)
        for y in (281,300):
            block(x,y,7,15,4,17,(65,47,38),1.3)


def architecture(side):
    layer(-220, 'stone', side)
    block(136, 228, 0, 285, 168, 68, (26,17,14))
    # Recessed joints in staggered courses. A worn projecting sill casts
    # shade onto the blocks below, with light reflected from the paving.
    for row,(y,h,z,col) in enumerate([
            (231,15,6,(88,60,41)),(217,14,8,(110,83,54)),
            (202,15,5,(68,45,30)),(188,13,13,(108,83,54)),
            (174,15,5,(65,44,30)),(163,7,10,(51,31,22)),
            (154,11,14,(68,44,29))]):
        x = 82 if row%2 else 102
        while x < 269:
            w = min(270-x,rand(13,22) if row in (2,4) else rand(27,45))
            if 270-x-w < 12:
                w = 270-x
            tone = rand(.84,1.06)
            def masonry(p,n):
                wash = (.39+.77*exp(-((p[0]-209)/44)**2))*(.91 if side else 1)
                shade = 1-.28*exp(-((p[1]-196)/6)**2)
                return tint(col,tone*wash*shade)
            block(x+w/2,y,z+rand(-.55,.55),w-1.46,h-.84,20,
                  masonry,1.93,rand(-.024,.024),.3,contrast=.69,spacing=11)
            if row in (2,4) and w>16:
                # Shallow lozenge carved across the broad recessed faces.
                for sign in (-1,1):
                    tube([(x+3,y,7,.4),(x+w*.31,y+sign*3,7,1.8),
                          (x+w*.5,y+sign*4,7,2),(x+w*.69,y+sign*3,7,1.8),
                          (x+w-3,y,7,.4)],masonry,.85,7)
            x += w
    block(180,148,15,169,5,31,(50,32,23),1.5,.006,.32)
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
    layer(138 if side else 269,'stone',side,-10 if side else 1)
    for i in range(10):
        col = (35,22,19) if i<3 else (49,29,23)
        if side:
            col = tint(col,1.22)
        course = tint(col,rand(.76,1.02))
        def reflected(p,n):
            glow = exp(-((p[1]-208)/93)**2-((p[0]-16)/31)**2)
            return tuple((t+glow*b)*(.77 if side else .36+.26*max(0,n.x))
                         for t,b in zip(course,(76,56,32)))
        block(-20 if side else (-28 if i<4 else -25),-4+i*42,rand(0,4),78+rand(-3,3),41.8,24 if not side and i<3 else 41,
              reflected, 2.8, rand(-.04,.04),.36,spacing=13)


def pavement():
    layer(0,'floor')
    # Dark bedding is visible through the joints and below the projecting curb.
    block(313,351,81,680,34,240,(39,25,17))
    block(313,344,80,680,5,84,(104,71,45),1.1)
    # The projecting nosing catches the sun just below the worn tile faces.
    for j in range(12):
        block(-9+j*59,343,84,58.6,3.6,17,(103,73,48),1.1,rand(-.009,.009),.22)
    for near, depth in [(-48,87),(11,59),(85,74)]:
        x = -36+rand(-12,12)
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
            k *= 1-.23*exp(-((abs(abs(px-313)-163)-32)/19)**2-((z+27)/26)**2)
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
            dz = rand(-3.6,3.6) if near>80 else rand(-1.1,1.1)
            block(x+w/2,336+rand(-.95,.95),near+dz,w-.94,14,depth+dz-3.5,
                  sunlight,2.18,rand(-.024,.024),.44,contrast=.94,spacing=7)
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
        px = 313+side*84
        for i in range(26):
            scatter = i >= 17
            x = px+rand(-41,41) if scatter else px+rand(-26,26)
            z = rand(-34,6) if scatter else rand(-63,-37)
            h = rand(2.1,4.5) if scatter else rand(3.9,8.4)
            width = h*rand(1.05,1.88)
            tilt = rand(-.55,.55)
            chip = tint((114,84,57),rand(.77,1.01))
            oval((x,328.5,z-2),(width*.72,.55,h*1.3),(60,40,27),0,7,3)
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
        u = min(1,max(0,(p[1]-210)/65))
        light = .3+.59*u*u*(3-2*u)
        light *= 1-.33*min(1,max(0,(p[1]-284)/35))
        light *= 1-.19*max(0,(p[0]-x)/17)
        return tint((111,83,58),light*(.89 if side else .96))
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
    lean = -.224 if side else -.018
    courses = ([(170,22,43),(148,23,43),(130,13,45)] if side
               else [(169,21,42),(145,27,42),(124,16,45)])
    for y,h,w in courses:
        block(241+(145-y)*lean,y,0,w,h,40,tint((117,83,53),.61 if side else .76),
              2.8,lean,.32,spacing=8)
    top = 126 if side else 117
    for y,h,w in [(top,5,50),(top+5,6,48),(top+12,4,46)]:
        block(241+(145-y)*lean,y,3,w-(5 if side else 0),h,45,tint((116,83,51),.59 if side else .85),
              1.25,lean,.23,spacing=6)
    relief(241,148 if side else 145,1.3,.68 if side else .95,lean=lean)


def relief(x,y,z,k,worn=False,lean=0):
    # Branching scroll, flame and pearl on alternate courses. Narrow cuts
    # stay dark under the gilded upper edge even in the worn lower panels.
    def carved(p,n):
        tooling = .24*n[2]-.33*n[1]+.17*sin(p[0]*2+p[1])
        fade = 1-.32*min(1,abs(p[0]-x)/14)
        return tint((138,109,70),fade*k*(.96+tooling*(.73 if worn else 1)))

    if y == 264:
        paths = [[(2,5),(6,4),(10,1),(12,-4),(9,-6),(6,-4),(8,-2)],
                 [(7,3),(12,4),(15,1),(14,-1)],[(3,1),(4,-2),(2,-6)]]
        paths += [[(-u,v) for u,v in path] for path in paths]
    else:
        paths = [[(-15,-7),(-9,-4),(-4,-1),(3,2),(7,5),(11,7),(15,6)],
                 [(-11,-5),(-7,-7),(-4,-6),(-5,-4)],
                 [(-4,0),(-1,-4),(2,-7),(5,-6),(4,-3),(1,-1)],
                 [(2,1),(7,-1),(9,-4),(14,-5),(12,-2),(9,0)],
                 [(7,4),(10,2),(14,1),(15,3),(12,4)],
                 [(-2,1),(-5,5),(-10,6),(-13,3),(-11,1),(-8,2),(-9,4)],
                 [(1,3),(2,6),(5,8)]]
    for path in paths:
        line = []
        for i,(u,v) in enumerate(path):
            r = .43+.95*sin(pi*i/(len(path)-1))
            line.append((x+u-lean*v,y+v+lean*u,z+.32*sin(u+v),r))
        tube(line,carved,.79 if worn else .96,7)


def platforms():
    layer(0, 'deck')
    # L4 standing lines mapped to L1, all intersecting the Z=0 lane.
    block(313,181,22,175,5,90,(43,30,23))
    joints = [225,263,315,352,401]
    for x0,x1 in zip(joints, joints[1:]):
        block((x0+x1)/2,180.1,rand(27,30),x1-x0-.7,rand(9.7,10.6),94,
              tint((101,81,55),rand(.95,1.04)),1.55,rand(-.013,.013),.22,spacing=6)
    for x in [233,391]:
        block(x,174.4,42,20,5,69,(108,83,53),1.0)
        block(x,170,33,14,5,50,(102,80,48),.7)
    # Stepped stone returns, with a broad haunch at the bearing.
    for s in (-1,1):
        for j,(dx,w) in enumerate([(64,27),(68,19),(71,14)]):
            block(313+s*dx,186.5+j*4,2-j*3,w,6,45,
                  (44-j*5,30-j*3,21-j*2),1.4,.04*s,.21)
        # Quarter-round corbels sweep from the soffit down to the pier.
        for rise,tone in [(0,(38,26,18)),(3,(30,21,16)),(6,(49,35,26))]:
            path = []
            for i in range(10):
                t = pi*.5*i/9
                path.append((313+s*(39+25*sin(t)),185+rise+19*(1-cos(t)),
                             -29+rise,2.4+2.8*i/9))
            tube(path,tone,2.3,10)
    layer(-64, 'stone')
    for a,b,h in [(265,288,17),(288,311,19),(311,335,19),(335,360,17)]:
        block((a+b)/2,175-h/2,0,b-a-.7,h,14,tint((97,74,48),rand(.75,1.06)),2,rand(-.06,.06))
    # A fixed cast half-round socket hangs flush against the deck soffit.
    layer(0, 'stone')
    for r,z,t in [(17,7,(36,26,20)),(12,8,(47,33,24)),(8,10,(36,26,21))]:
        grid([[((301+d*r*cos(a),185+d*r*sin(a)*.56,z),(cos(a)*.2,d*.2),t)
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
        tone = rand(.89,1.03)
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
                y = top+drop+rand(-.54,.54)
                if not right:
                    y += .9+.5*sin(x*.09)
                    k *= .81+.16*exp(-((x-150)/27)**2)
                else:
                    y += .3*(j/12)**2
                    k *= .95
                if end_piece:
                    y += max(0, (j-6)*.69)*corner**3
                    if not right:
                        k *= 1-.56*corner**1.25
                        x -= 6*corner**1.2*(j/12)**2
                k *= 1-.32*(1-abs(u*2-1))**9*max(0,(j-10)/2)
                row.append(((x,y,z),(x/98,z/98),tint((105,84,61),k*rand(.77,1.23))))
            rows.append(row)
        for drop,inset,lit in [(1.2,1,1.08),(3,1.5,.83),(6,1,.56),(7,-1,.29)]:
            lip = []
            for corner,((x,y,z),uv,c) in enumerate(rows[12]):
                # Terminate the side returns at the same depth as the lip.
                fall = (.08 if corner in (0,9) else 1)*drop + rand(-.94,.94)
                lip.append(((x,y+fall,z+inset), (uv[0],uv[1]+drop/98), tint(c,lit)))
            rows.append(lip)
        grid(rows)
    layer(0)
    # Cantilever from a deep wall pocket. Keep the space below the lip open.
    center = 477 if right else 147
    block(center,256,front-12,103,5,90,(26,17,14))
    # Rectangular drums support the two shelves. Bake the light reflected
    # from the lane on the bottom steps of the plinths.
    for x in ((442,508) if right else (109,173)):
        for y,w,h,z in [(261,27,8,-20),(267,21,5,-21),(274,19,10,-24),
                        (285,18,12,-23),(296,19,10,-22),(304,23,6,-20),
                        (312,28,9,-17)]:
            def bounce(p,n):
                light = .34+.7*exp(-((p[1]-309)/19)**2)
                light *= 1+.35*sin(p[0]*.21)+.19*n.x
                return tint((42,31,23),light)
            block(x,y,z,w,h,32,bounce,1.65,rand(-.029,.029),.33,spacing=11)
    for j in range(3):
        for i in range(4):
            block(center-51+i*34,281+j*19,-115,34,19,26,
                  tint((16,12,10),rand(.71,1.1)+j*.22),2,rand(-.03,.03))
    block(center,318,-48,111,6,54,(35,26,21),1.1,-.01,.23)
    for i in range(15):
        h = rand(4,10)
        block(center+rand(-47,47),314-.4*h,rand(-84,-42),rand(6,13),h,11,
              tint((51,37,27),rand(.46,.91)),1.25,rand(-.43,.43),.47)


def lion(east):
    # The trailer and the moving hill camera show different carvings. Plot
    # both on the west side, then reflect the eastern profile at export.
    # +Z here is depth towards the lens, measured in L1 drawing units.
    layer(-331, 'lions')
    step = 1.52
    origin = np.array([74, -119, -116])
    shape = (170, 216, 172)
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
        # Snarling crease below the jowl, no separate enamel or teeth.
        sculpt((239,71,16),(39,14,28),.52,4)
        sculpt((254,67,22),(23,19,25),.34,6)
        sculpt((243,64,48),(36,3.7,15),.51,2,True)
        sculpt((264,76,39),(15,10,10),.5,3)
        stroke([(211,65,49,5),(227,74,47,4),(245,79,44,3),
                (262,79,47,2)],2)
        stroke([(211,48,47,3),(220,64,48,5),(240,77,40,6),
                (261,88,27,6),(276,84,19,3)],3)
        sculpt((229,96,4),(30,17,36),.37,7)
        sculpt((208,120,-26),(60,33,42),-.19,9)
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
        sculpt((227,69,58),(35,13,28),.24,6)
        sculpt((227,82,45),(32,15,27),.13,5)
        sculpt((232,75,79),(26,3.1,17),.16,2,True)
        stroke([(190,46,57,4),(199,67,64,6),(217,83,61,5),
                (232,88,57,4),(252,82,54,5),(269,64,48,4)],3)
        stroke([(242,100,39,5),(258,90,43,7),(275,65,38,5),
                (286,45,28,3)],4)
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
        light += .44*pool(267,55,18,49)+.61*pool(168,17,21,33)
        light += .28*pool(238,21,25,34)+.18*pool(242,102,22,13)
        diffuse *= 1-.16*pool(202,60,32,42)
        light += .65*pool(175,13,14,28)+.21*pool(253,76,24,12)
        diffuse *= 1-.28*pool(208,55,33,45)
        light *= 1-.45*pool(239,60,35,48)
        light += .12*pool(203,37,7,38)
        light += .23*pool(239,44,19,10)
    else:
        light += .79*pool(269,54,16,27)+.53*pool(237,1,32,29)
        light += .32*pool(228,2,7,15)+.42*pool(211,51,13,9)
        diffuse *= 1-.27*pool(189,43,17,57)
        light += .38*pool(155,1,16,40)+.33*pool(198,46,17,14)
        light += .63*pool(224,45,9,7)
        light += .16*pool(212,75,21,18)+.21*pool(234,97,27,15)
        light += .46*pool(291,37,10,39)
    color = diffuse[:,None]*[39,32,26]+light[:,None]*[65,49,36]
    color *= (1+.1*pool(160,112,55,35))[:,None]
    if east:
        x = 640-x
    else:
        # Bring the bowed muzzle around toward the stairs. The near mane
        # stays on the neck while the nose projects over the breast.
        x += .12*np.maximum(0,z-34)+.065*(y-41)*np.clip(z/47,0,1)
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
        k += .32*inward*exp(-((py-193)/18)**2)
        k += .33*exp(-((px-78)/11)**2-((py-52)/10)**2)
        k += .3*exp(-((py-185)/19)**2-((px-86)/24)**2)
        k *= .90+.10*min(1,(py-35)/100)
        k += .17*exp(-((px-69)/21)**2-((py-111)/24)**2)
        rim = max(0,-.83*x-.51*y+.22*z)**8*(.28+1.36*upper)
        rim += max(0,.90*x-.39*y+.18*z)**7*(.32+.38*inward)
        glint = max(0,-.36*x-.55*y+.752*z)**24
        glint *= .35+1.08*upper+1.38*medallion+.25*inward
        k *= 1+.31*exp(-((px-97)/22)**2-((py-230)/28)**2)
        k *= 1-.2*exp(-((py-92)/28)**2)
        k *= 1-.13*exp(-((px-89)/17)**2-((py-139)/18)**2)
        return tuple(a*k+b*(glint+rim) for a,b in zip((35,26,22),(56,44,35)))

    def gilt(p,n):
        return tint(bronze(p,n),1.19+.22*max(0,-n[1]))

    def shade(p,n):
        return tint(bronze(p,n),.64)

    # Broad boots with upturned toes, on a projecting two-step plinth.
    for s in (-1,1):
        x = cx+29*s
        tube([(x,224,-3,19),(x,251,0,16),(x,261,1,13),(x,281,6,11),
              (x+5*s,290,10,14),(x+15*s,292,16,10),(x+24*s,289,17,4)],bronze,1.2,15)
        for y,w in [(265,14),(279,13)]:
            tube([(x,y-4,4,w-2),(x,y,4,w+1),(x,y+3,4,w-1)],gilt,1.15,12)
        block(x+s*10,300,24,39,6,41,(39,27,19),2.2)
    for y,h,w,z in [(305,7,122,28),(317,17,116,22)]:
        block(cx,y,z,w,h,72,(32,21,15),2,0,.42)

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
    shell([(152,35,1,.7),(192,45,2,.8),(230,54,3,.93),(248,58,4,1),
           (254,59,4,1.27),(257,58,3,.68),(257,51,3,.41)],bronze,.57,12)
    for s in (-1,1):
        for r,h in [(20,254),(13,246)]:
            tube([(cx+s*d,y,40-.011*d*d,w) for d,y,w in [
                (r-6,194,1.4),(r,221,2.4),(r,235,2.8),(r-3,h-5,2.6),
                (r-7,h-1,2.1),(0,h,2.5)]],gilt,1,9)
        tube([(cx+s*d,y,41-.009*d*d,r) for d,y,r in [
            (22,177,11),(27,199,12),(35,215,11),(47,226,9),(56,230,5)]],bronze,.74,16)
        for offset,m in [(0,shade),(-4,gilt)]:
            tube([(cx+s*d,y+offset,45-.008*d*d,r) for d,y,r in [
                (14,195,1.4),(21,215,1.8),(30,227,2.4),(42,234,2.6),(55,237,1.4)]],m,1,9)
    shell([(154,36,8,.62),(166,39,9,.84),(189,46,9,.97),(195,47,9,.85),
           (198,48,9,1.31),(201,47,9,.55),(202,43,9,.47)],bronze,.91,10)
    for d in (-37,-17,17,37):
        tube([(cx+d*t,y,depth-.013*d*d*t,r) for t,y,depth,r in [
            (.76,162,47,1),(.9,177,49,1.6),(1,197,53,1.5)]],shade,1,7)
    # Bulging cuirass, flared collar and overlapping lamellar waist plates.
    shell([(80,18,1,.63),(92,38,2,.71),(109,42,2,1.18),(121,37,3,1.13),
           (139,35,4,.85),(162,37,4,1)],bronze,.98)
    for j,y in enumerate((129,140,151,164)):
        w = 37+abs(1-j)
        shell([(y-12,w-3,7+j,.55),(y-5,w,7+j,1),(y-2,w,7+j,1.06),
               (y,w+1,7+j,1.27 if j==0 else .93),(y+2,w-1,7+j,.44)],bronze,.96)
    for s in (-1,1):
        tube([(cx+s*11,85,26,3),(cx+s*5,94,36,4),(cx+s*2,108,43,3),
              (cx+s*1,128,45,2.3)],gilt,.68,10)
        for d in (9,23):
            tube([(cx+s*d,146,46-.012*d*d,1.9),(cx+s*d,162,49-.012*d*d,2.7)],bronze,.81,8)

    # High relief taotie on a round boss. Raised brows frame a recessed
    # pair of eyes. The muzzle, nostrils and jaw project beyond the ring.
    oval((cx,138,48),(20,17,9),shade,0,24,12)
    oval((cx,136,51),(17,14,11),gilt,0,22,12)
    for s in (-1,1):
        tube([(cx+s*18*sin(i*pi/12),137-15*cos(i*pi/12),54,1.65)
              for i in range(13)],bronze,.95,8)
        for j in range(3):
            tube([(cx+s*11,132+4*j,58,2),(cx+s*16,130+5*j,56,2.7),
                  (cx+s*20,127+6*j,52,1)],gilt,1,7)
        oval((cx+s*7,137,61),(4,2.7,2.1),shade,.23*s,10,5)
        tube([(cx+s,136,62,2),(cx+s*7,132,62,3.5),(cx+s*13,132,58,2.5),
              (cx+s*15,128,55,1)],gilt,1,9)
        oval((cx+s*5,141,63),(6,4,3.6),bronze,-.37*s,12,6)
        tube([(cx,148,60,2.5),(cx+s*7,146,61,2),(cx+s*12,142,58,1)],gilt,.96,8)
    oval((cx,139,66),(4,3.6,3.3),gilt,0,12,7)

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
        oval((cx+s*49,192,24),(10,11,9),bronze,.18*s,14,8)
        for j in range(4):
            d = 56-4*j
            arm([(d,191,27,2.5),(d,196,30,2.6),(d-2,201+j%2,30,2.5),
                 (d-4,202,27,2),(d-4,199,24,1.8)],bronze,1.28,8)
        arm([(46,186,28,4),(42,191,31,3.7),(43,195,33,3.1),(46,197,32,2)],gilt,1,9)

        # Domed pauldron with a flared pointed end and a rolled underside.
        rows = []
        for i in range(13):
            v = i/12
            row = []
            for j in range(23):
                u = j/22
                d = 7+51*u+5*v
                y = 84+11*(1-(1-u)**3)+.7*u**5+v*(16-7*u)
                z = 24+13*sin(pi*u)-17*u*u+9*sin(v*pi)
                p = (cx+s*d,y,z)
                n = (s*(u-.4),-cos(pi*v),.78*sin(pi*v))
                k = .41 if i==12 else 1.52 if i in (2,10) else .91
                row.append((p,(u,v),tint(bronze(p,n),k)))
            rows.append(row)
        grid(rows)
        arm([(12,86,27,2),(24,93,38,2.3),(37,96,40,2.1),(51,96,32,1.7),
             (61,97,20,1)],gilt,1,10)
        for j in range(3):
            oval((cx+s*(37+8*j),104,46-3*j),(1.9,2,1.6),gilt,0,8,5)

    # Recessed face and cheek guards inside the shadow of a domed helmet.
    oval((cx,73,11),(22,26,19),shade,0,22,12)
    oval((cx,76,23),(15,17,12),shade,0,18,10)
    for s in (-1,1):
        oval((cx+s*9,76,30),(5,6,5),shade,.4*s,10,6)
        tube([(cx+s*2,71,33,1.5),(cx+s*6,69,34,2.8),
              (cx+s*12,67,30,1.2)],shade,1,9)
        tube([(cx+s*2,81,35,2.7),(cx+s*8,83,32,2.8),
              (cx+s*12,87,29,1)],shade,1,8)
        tube([(cx+s*16,58,16,4),(cx+s*18,71,19,5),
              (cx+s*20,85,14,6),(cx+s*24,91,8,2)],bronze,1.31,10)
    tube([(cx,68,32,1.4),(cx,75,35,2.4),(cx,78,35,3.2),
          (cx,80,32,1.7)],bronze,1.18,10)
    oval((cx,88,26),(10,10,8),shade,0,13,7)
    oval((cx,57,10),(21,16,22),bronze,0,26,14)
    oval((cx,41,8),(6,5,6),bronze,-.3,12,6)
    shell([(54,19,13,.95),(59,21,14,.92),(62,24,14,1.1),(66,24,15,.54),
           (69,19,13,.34)],bronze,1.06)
    for s in (-1,1):
        tube([(cx,43,22,1.5),(cx+s*9,48,29,1.6),(cx+s*16,57,27,1.5),
              (cx+s*20,61,24,1)],bronze,1,8)
        tube([(cx,61,40,2),(cx+s*9,62,38,2.3),(cx+s*19,66,30,2.8),
              (cx+s*24,66,14,1.6)],bronze,1,9)


def blossoms():
    layer(0,'flowers')
    # Foreground flower head sits in front of the near jamb. The other
    # clusters grow from the footings, partially enclosing the stem.
    for u,v,size,aspect,z in [(180,310,10.9,1,-12),(265,304,9.6,.55,-59),
                              (414,288,10.6,.89,-81),(421,313,7.3,.93,-36),
                              (568,317,10.1,1,-9),(2,329,4.8,1,298)]:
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
        for count,scale,depth in [(19,1,0),(14,.71,.073)]:
            for j in range(count):
                a = (j+rand(-.16,.16))*tau/count+depth*25
                length = scale*size*rand(.91,1.11)
                tone = rand(.82,1.04)*(.72 if u>500 or u<10 else .9)
                rows = []
                for r,w,k in [(.09,.04,.68),(.38,.103,.87),(.68,.121,.98),
                              (.89,.098,1.03),(.98,.065,.94),(1,.018,.86)]:
                    row = []
                    for f in (-1,0,1):
                        dx = length*(r*cos(a)-w*f*sin(a))
                        dy = length*(r*sin(a)+w*f*cos(a))
                        p = (x+dx*aspect,y+dy,z+size*(depth+.026*f*f+.055*sin(4*r)))
                        c = tint((195,127,144),tone*k*(.94 if f else 1.08))
                        row.append((p,(.5+.05*f,r*.2),c))
                    rows.append(row)
                grid(rows)
        oval((x,y,z+.16*size),(size*.28*aspect,size*.28,size*.108),(220,146,55))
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
            size = rand(1.63,3.32) if z<110 else rand(3.9,6.5)
            aspect = rand(.42,.78)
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
    block(301,244,2.6,7.1,111,5.2,(57,39,28),1.33)
    block(298.6,244,2.8,1.2,106,2,(86,63,47),.35)
    block(301,289,5,11,12,10,(60,42,30),1.8)
    oval((301,287,6),(2.1,2.1,1.6),(43,30,21),0,10,5)
    for y in (284,290):
        block(301,y,6,12.3,2.8,11,(78,54,37),1)
    # Lathed drum, turned lip, dark studs and rounded cap.
    y = 311
    rows = []
    for radius,z,tone in [(0,-16,.42),(18,-16,.41),(21,-13,.49),(21,9,.52),
                          (20.6,12,.8),(19.9,13,.95),(19.3,13,.83),
                          (18.8,11,.55),(18.4,12,.84),(17.7,12,1),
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
    weight = .027 if batch_name == "lions" else .039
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
            simplify.ratio = min(1, 20700 / len(points))
            bpy.ops.object.modifier_apply(modifier=simplify.name)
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
