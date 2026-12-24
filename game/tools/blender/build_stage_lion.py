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
    # R/G store signed tangent slopes, B stores weathering and cavity.
    # The deep pits break up specular reflections in the same places
    # they darken the diffuse return. Preserve this as linear data.
    patina = .98*stain+10*noise(18,49)-65*pits-53*cuts
    height = .54*patina+.36*stone
    slopes = [(np.roll(height,2,i)-np.roll(height,-2,i)) for i in (1,0)]
    save('carving', np.stack((128+slopes[0],128+slopes[1],128+patina),2))
    # Dented bronze. The cracks in the weight radiate from a particularly
    # deep break near the top, visible during the trailer's low tracking shot.
    metal = 128+8*noise(8)+14*noise(65,57)+10*noise(425)-47*pits+34*np.roll(pits,3,axis=0)
    fracture = np.zeros_like(x)
    for path in [
            [(.11,.24),(.32,.26),(.36,.31),(.52,.29),(.57,.23),(.61,.29),(.7,.33)],
            [(.38,.3),(.35,.44),(.29,.52)],[(.22,.65),(.49,.56),(.6,.44),(.63,.41)],
            [(.49,.56),(.58,.71),(.73,.74),(.78,.81)],[(.63,.73),(.59,.84),(.54,.97)]]:
        for (x0,y0),(x1,y1) in zip(path,path[1:]):
            dx,dy = x1-x0,y1-y0
            t = np.clip(((x-x0)*dx+(y-y0)*dy)/(dx*dx+dy*dy),0,1)
            d2 = (x-x0-t*dx+.0025*rock)**2+(y-y0-t*dy+.0021*dust)**2
            fracture = np.maximum(fracture,np.exp(-d2/.000016))
    save('metal', metal-112*fracture+64*np.roll(fracture,3,axis=0))
    # Amber sky and centre light behind the pagoda. UV range extends well
    # beyond L1 for the lateral camera positions.
    u, v = x*1240-300, y*760-250
    clouds = 3*noise(13, 6)+1.4*noise(38, 15)+noise(90, 60)
    glow = np.exp(-((u-325)/114)**2-((v-121)/80)**2)
    gradient = [np.interp(v, [-250, 0, 92, 205, 510], channel)
                for channel in ((173,251,241,172,98), (87,191,160,110,68), (48,134,107,69,58))]
    # Scattered light on the open eastern horizon.
    amber = np.exp(-((u-520)/102)**2-((v-21)/96)**2)
    glow += .81*np.exp(-((u-352)/73)**2-((v-111)/47)**2)
    glow += .33*np.exp(-((u-322)/68)**2-((v-32)/69)**2)
    save('sky', np.stack([a+clouds+b*glow+c*amber
                          for a,b,c in zip(gradient, (38,55,43), (0,35,36))], 2))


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
            if batch == 'guards':
                turn = .19*max(0,min(1,(99-y)/15))
                x -= (z-12)*turn
                z += (x-83)*turn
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


def block(x, y, z, w, h, d, color, bevel=1.4, tilt=0, wear=.18, contrast=1, spacing=0, yaw=0, pitch=None):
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
                if batch == 'stone' and normal != 2:
                    step = max(30,step)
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
                    if batch == 'floor' and h > 10 and w < 90:
                        # Recess individual corners in the bedding, strongest
                        # towards the edges. Use block coordinates on all faces.
                        fx,fz = raw[0]/half[0],raw[2]/half[2]
                        bow = .81*(fx**4+fz**4)+.63*fx*fz*sin(x)
                        dy += bow+.26*sin(x+raw[2]*.28)
                        dx -= fx*(.25*sin(raw[2]*.32+x)+.41*fz**4)
                        dz -= fz*(.38*cos(raw[0]*.31+x)+.52*fx**4)
                    dz -= half[2]
                    rx = cos(yaw)*dx-sin(yaw)*dz
                    # A pitched course slopes away from its front corner
                    # along both top edges. The bearing faces stay vertical.
                    slope = tilt*rx if pitch is None else pitch[0]*rx-pitch[1]*dz
                    p = (x+rx-tilt*dy, y+dy+slope, z+sin(yaw)*dx+cos(yaw)*dz)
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
                    if yaw and normal == 0 and sign>0:
                        k *= 2.16
                    grain = 77 if batch == 'floor' else 92
                    row.append((p, (u0+u/grain, v0+v/grain), tint(c, k)))
                rows.append(row)
            # Outward-facing normals after the conversion from image axes.
            grid(rows if (normal != 2) == (sign > 0) else rows[::-1])


def vista():
    layer(-1250, 'sky')
    grid([[((1240*u-300,760*v-250,0), (u,v), (128,128,128))
           for u in (0, 1)] for v in (0, 1)])
    layer(-770, 'pagoda', shift=5)
    # Eaves flare upward at the tips. Distant surfaces pick up amber mist.
    def haze(pos, n):
        t = max(0,min(1,(pos[1]-42)/118))
        edge = max(0, (abs(pos[0]-318)-13)/28)
        h = max(0,min(1,(pos[1]-103)/53))
        return (94+6*t+6*edge+27*h,65+7*t+6*edge+23*h,46+7*t+5*edge+18*h)
    # The deepest overhang breaks up the glare beneath the lowest eave.
    block(318, 48, 0, 44, 192, 43, haze, contrast=.09)
    # One shallow recess in the haze. The lower edge is lost in light.
    grid([[((318+u,y,8),(u/40,y/100),tint(haze((318+u,y,8),None),k))
           for u in (-19,19)] for y,k in [(109,.93),(115,.84),(126,1.03),(132,1.08)]])
    for j, y in enumerate((-2,16,36,56,79,101)):
        w = (20,23,28,36,43,49)[j]
        rows = []
        for f,width,k in [(-15,.44,1.02),(-7,.67,1.01),(-3,.90,1),(-1,1,1),
                          (4,1,.96),(8,.91,.93),(11,.75,.97)]:
            row = []
            for i in range(-16,17):
                t = i/16
                p = (318+t*w*width,y+f*.97-5.7*(abs(t)*width)**5+.22*cos(t*23),7+width*6)
                row.append((p,(t,f/81),tint(haze(p,None),k)))
            rows.append(row)
        grid(rows)
        for side in (-1,1):
            tube([(318+side*w*.88,y-5,14,1.1),(318+side*w*.98,y-6,14,1.6),
                  (318+side*w,y-8,14,.81)],haze,sides=5)
    for x in [297,339]:
        block(x,120,6,7,34,7,haze,contrast=.1)
    # Outline of the terrace outside the shrine.
    for x in (282,356):
        tube([(x,136,9,3.8),(x,126,9,2.5),(x-2,116,9,.94)],haze,sides=7)
    layer(-520, 'pagoda')
    def landing(p,n):
        k = .96+.15*exp(-((p[0]-321)/31)**2-((p[1]-143)/22)**2)
        return tint((115,85,71),k)
    block(319,179,0,215,94,65,landing,contrast=.08,spacing=11)
    # Low terrace railing with open bays against the brightest sky.
    for side in (-1,1):
        for dx in (24,37,50):
            block(319+side*dx,131,3,4,14,5,(134,102,77),contrast=.16)
        block(319+side*37,126,5,30,3,5,(152,118,86),contrast=.09)
    for x in (282,355):
        block(x,142,4,17,24,15,(91,64,51))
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
        fog = min(1,(i/13.15)**1.95)
        shade = (25+108*fog,19+86*fog,19+73*fog)
        def riser(p,n):
            pool = exp(-((p[0]-315)/28)**2)
            return tint(shade,.94+.11*pool+.06*cos(p[0]*.24+i)+.045*sin(i*1.87))
        visibility = 1-.92*min(1,i/12)**1.57
        block(315, top+7, 0, width+5, 14, 24/unit, riser, .75, contrast=.53*visibility)
        block(315, top, .8, width+5, 3.6, 22/unit,
              lambda p,n: tint(riser(p,n),1+(.63-.55*fog)*visibility),
              .93, wear=.22, contrast=.53*visibility,spacing=12)
        for side in (-1,1):
            block(315+side*(width/2+5), top+2, 0, 10, 24, 24/unit,
                  tint(shade,.79),contrast=.38)
    layer(-79)
    for x in [294,336]:
        block(x,307,4,41.6,7,19,(72,51,39),1.1,0,.19,spacing=9)
        block(x,305.5,5,41.8,2.4,15,(92,73,58),.8,0,.21,spacing=8)
    # Square stringers. Only the narrow top catches the reflected sky,
    # interrupted twice by short posts before it enters the sun.
    for side in (-1,1):
        layer(-85)
        rows = []
        for i in range(17):
            depth = -i*21/unit
            f = 1-depth/FOCAL
            x = 315+side*(42-1.19*i+1.52*sin(.63*i))
            y = step_y(i)-13
            light = min(1,i/9)**1.72
            tone = (34+118*light,25+96*light,26+85*light)
            row = []
            for u,v,k in [(-5,16,.33),(-5,2,.54),(-4,0,.92),
                          (3,0,1.03),(5,2,.72),(5,16,.43)]:
                pt = (320+(x-320+u*side)*f,180+(y+v-180)*f,depth)
                row.append((pt, (u/29,i/7), tint(tone,k)))
            rows.append(row)
        grid(rows)
        for i in (2,5,11,15):
            layer(-85-i*21)
            x = 315+side*(42-1.19*i+1.52*sin(.63*i))
            y = step_y(i)-13
            tone = (min(131,26+6*i),min(112,16+5*i),min(98,19+4*i))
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
    block(186,193,1,141,54,6,(40,26,19),contrast=.12)
    # Alternating projecting bands and recessed square dentils, lit by
    # broad pools of light under the statue plinths.
    for row,(y,h,z,col) in enumerate([
            (231,15,6,(86,63,44)),(218,14,8,(109,80,54)),
            (203,15,5,(62,42,30)),(189,13,13,(108,77,51)),
            (174,16,5,(54,38,27)),(163,8,10,(42,28,21)),
            (154,11,14,(55,39,24))]):
        x = 82 if row%2 else 102
        while x < 269:
            recess = row in (2,4)
            w = min(270-x,rand(19,26) if recess else rand(42,73))
            if 270-x-w < 12:
                w = 270-x
            tone = rand(.72,1.13)
            def masonry(p,n):
                wash = .18+.88*exp(-((p[0]-(169 if side else 203))/(60 if side else 44))**2)
                if side:
                    wash *= .97
                elif not recess:
                    wash *= 1.11
                if not side and row < 4:
                    wash *= 1+.14*exp(-((p[0]-207)/16)**2)
                wash *= 1+.13*sin(.082*p[0])+.09*cos(.17*p[1])
                if recess:
                    wash *= .85+.31*sin(.29*p[0])
                shade = 1-.28*exp(-((p[1]-196)/7)**2)
                color = col if side else (col[0]*.96,col[1]*1.01,col[2])
                seam = min(abs(p[0]-x),abs(x+w-p[0]))
                wash *= 1-.27*exp(-(seam/3)**2)
                return tint(color,tone*wash*shade*(1.13 if row > 2 else 1.08))
            block(x+w/2,y+.63*cos(x),z+rand(-1.5,1.5),w-(4.5 if recess else .78),h-.22,20,
                  masonry,1.33,rand(-.029,.029),.41,contrast=.68,spacing=9)
            x += w
    block(180,148,15,169,6,31,(70,47,28),1.5,.006,.32)
    block(184,159,15,165,3,22,(37,21,15),.8)
    block(31, 191, 3, 59, 165, 44, (28,21,21))
    if not side:
        block(36,105,4,28,20,33,(30,21,18))
    if side:
        block(31, 69, 15, 72, 162, 44, (40,29,26))
        block(31, 12, 16, 71, 28, 48, (50,35,30))
    # Leave daylight outside the helmets and over the two cornices.
    lift = 3 if side else -5
    def sandstone(p,n):
        mottled = .76+.26*sin(p[1]*.08+p[0]*.019)
        glow = exp(-((p[0]-61)/31)**2-((p[1]-102)/84)**2)
        return tint((51,34,25),mottled+.47*glow)
    # Recess the west gateway behind its cornice. The upper opening
    # remains visible between this upright and the near jamb in L4.
    block(97 if not side else 93, 141-lift, 17, 60 if not side else 84, 184, 43, sandstone, 3,spacing=16)
    for j in range(5):
        block(130 if side else 124,88+j*32-lift,18,21,31,45,sandstone,2.3,.02,.33)
    for y,w,h,z in [(47,93,14,20),(36,85,16,22),(30,76,7,24)]:
        block(94 if side else 93,y-lift,z,w-6,h,54,(44,29,23),2.4,-.04 if side else .05)
    # Deep foreground jambs give the opening its parallax in L4.
    layer(183 if side else 236,'stone',side,3 if side else 1)
    for i in range(10):
        col = (38,21,18) if i<3 else (51,26,21)
        if side:
            col = tint(col,1.22)
        course = tint(col,rand(.76,1.02))
        def reflected(p,n):
            glow = exp(-((p[1]-208)/93)**2-((p[0]-16)/31)**2)
            return tuple((t+glow*b)*(.77 if side else .42+.23*max(0,n.x))
                         for t,b in zip(course,(91,56,34)))
        # Staggered jamb with the larger blocks projecting towards the lane.
        x = -16 if side else (-18 if i<3 else -31)
        y,z = -4+i*42,rand(0,4)
        block(x,y,z,78+rand(-3,3),41.1,24 if not side and i<3 else 40,
              reflected,2.1,rand(-.038,.038),.27,spacing=13)
        if 3 <= i <= 8:
            for k,d in [(.82,0),(1.1,1.8)]:
                path = [(x+u,y+v+d,z+.18,.71) for u,v in
                        [(10,9),(20,-2),(25,3),(20,8),(11,-1),(21,-11),(33,1)]]
                tube(path,lambda p,n:tint(reflected(p,n),k),.8,5)


def pavement():
    rng.seed(284)
    layer(0,'floor')
    # Dark bedding is visible through the joints and below the projecting curb.
    block(313,351,81,680,34,240,(51,33,23))
    block(313,342,88,680,5,84,(104,71,45),1.1)
    # The projecting nosing catches the sun just below the worn tile faces.
    for j in range(12):
        block(-9+j*59,342+.8*sin(j*4),90,58.6,3.6,17,(96,68,45),1.1,rand(-.009,.009),.22)
    for near, depth in [(-39,96),(23,62),(88,65)]:
        def sunlight(p,n):
            px, _, z = p
            k = 1.005-.09*exp(-((px-320)/177)**4)
            k *= 1-.20*exp(-((px-307)/58)**2-((z-18)/74)**2)
            k *= 1+.15*exp(-((abs(px-320)-153)/72)**2-((z-65)/45)**2)
            k *= 1-.025*exp(-((px-335)/122)**2-((z-83)/37)**2)
            k *= 1-.36*exp(-((px-78)/91)**2-((z+13)/76)**2)
            k *= 1-.17*exp(-((px-561)/86)**2-((z-7)/58)**2)
            k *= .56+.44*min(1,max(0,(z+84)/61))
            k *= 1-.44*exp(-((abs(px-313)-244)/71)**2-((z+35)/42)**2)
            # Ground the arch and its rubble against the stair threshold.
            k *= 1-.39*exp(-((px-313)/60)**2-((z+78)/24)**2)
            k *= .98+.02*sin(px*.039+z*.02)
            k *= 1-.47*exp(-((abs(px-313)-245)/90)**2-((z+51)/43)**2)
            k *= 1-.48*exp(-((abs(px-313)-77)/27)**2-((z+32)/31)**2)
            k *= 1-.47*exp(-((px-172)/40)**2-((z+9)/42)**2)
            for fx, fz in [(176,1),(418,-49),(572,4)]:
                k *= 1-.50*exp(-((px-fx)/14)**2-((z-fz)/12)**2)
            k *= 1-.11*exp(-((abs(px-313)-220)/63)**2-((z-20)/73)**2)
            k *= 1-.29*exp(-((abs(px-313)-181)/96)**2-((z+32)/67)**2)
            k *= 1-.23*exp(-((abs(abs(px-313)-163)-32)/19)**2-((z+27)/26)**2)
            # The near step has a continuous dark edge across the lane.
            k *= 1-.26*exp(-((z-23)/5)**2)
            if z>82 and n.z>.25:
                # Raking light across uneven courses of the front step.
                wash = .86+.12*sin(px*.065)+.33*exp(-((p[1]-342)/2.8)**2)
                return tint((61,40,30),k*wash*tone)
            # Broad reflection across the honed flat, broken at the tile bevels.
            sheen = exp(-((px-312+.54*z)/114)**2-((z-52)/52)**2)
            edge = min(1,abs(px-313)/170)
            return tint((122+4*sheen,98+5*sheen-8*edge,50+3*sheen+7*edge),k*tone)
        # The two visible courses have offset seams. The middle tile
        # just behind the nosing spans roughly x290–345 on the L1 lens.
        joints = ([-42,15,66,121,183,237,289,344,394,447,501,551,606,663,714]
                  if near==23 else [-43,11,70,120,173,226,277,335,390,450,506,564,625,680])
        for x,end in zip(joints,joints[1:]):
            w = end-x
            tone = rand(.94,1.04)
            dz = rand(-1.7,1.7) if near>80 else rand(-1.1,1.1)
            level = 336.7 if near > 80 else 334.9
            block(x+w/2,level+rand(-1.3,1.3),near+dz,w-.32,14,depth+dz-.85,
                  sunlight,2.13,rand(-.026,.026),.41,contrast=.63,spacing=7)
    layer(0)
    # Narrow chips crossing the courses with a sunlit edge on one side.
    for x,z,dx in [(117,2,16),(204,35,-12),(230,39,-9),(283,-18,10),
                   (337,20,7),(393,54,15),(464,9,-8),(542,65,17)]:
        path = [(x+dx*t+sin(17*t+x)*2,328.15+(2.1 if z+t*31>24 else 0),z+t*31,.12+.34*sin(pi*t))
                for t in (j/8 for j in range(9))]
        tube(path,(81,59,35),.77,6)
        tube([(a+1.1,b,c,r*.6) for a,b,c,r in path],(148,110,63),.72,6)

    # Stacked fragments, with dark contact patches on the paving. A broad
    # base sits under the columns, with a looser scatter toward the lane.
    def rubble_light(p,n):
        return tint(chip,.78+.23*max(0,-n[1]))
    for side in (-1,1):
        px = 313+side*80
        for i in range(28 if side<0 else 33):
            scatter = i >= 17
            x = px+rand(-32,36) if scatter else px+rand(-21,23)
            z = rand(-27,12) if scatter else rand(-35,-17)
            h = rand(2.1,4.8) if scatter else rand(4.2,7.2)
            width = h*rand(1.05,1.88)
            tilt = rand(-.37,.37)
            chip = tint((111,83,56),rand(.77,1.03))
            oval((x,328.5,z-2),(width*.72,.55,h*1.3),(60,40,27),0,7,3)
            if i%3==0:
                oval((x,329-h*.27,z),(width*.65,h*.63,h*.93),
                     rubble_light,tilt,7,5,.19)
            else:
                block(x,328.1-h*.47,z,width,h,h*1.3,rubble_light,.93,tilt,.66)


def pier(side):
    # The columns sit behind the lane and leave the whole sweep unobstructed.
    layer(-28, 'stone', side, -19 if side else -2)
    x = 237
    block(x,257,-7,36,156,70,(26,17,16))
    courses = [178,205,232,253,274,295,316,329]
    def under_bridge(p,n):
        # Continuous penumbra across courses, with a second shadow
        # along the inside return and bounce at the base.
        u = min(1,max(0,(p[1]-208)/64))
        light = .195+.70*u*u*(3-2*u)
        light += .30*exp(-((p[0]-x+14)/6)**2-((p[1]-209)/32)**2)
        light += .19*exp(-((p[0]-x-5)/9)**2-((p[1]-283)/17)**2)
        # Keep the joint in shadow even on courses catching the bounce.
        joint = min(abs(p[1]-y) for y in courses)
        light *= 1-.46*exp(-(joint/1.8)**2)
        light *= 1-.29*min(1,max(0,(p[1]-284)/35))
        light *= 1-.28*max(0,(p[0]-x)/17)
        light *= 1-.22*min(1,((p[0]-x)/17)**2)+.125*exp(-((p[1]-284)/18)**2)
        light *= 1+.071*cos(.29*p[0]+.18*p[1])+.047*sin(.33*p[1])
        return tint((120,89,60),light*(.89 if side else 1.04))
    for j, (a,b) in enumerate(zip(courses,courses[1:])):
        block(x, (a+b)/2, rand(-.4,.8), 35+rand(-1.5,1.6), b-a-.75, 50,
              under_bridge,1.35 if j>=2 else 1.6,rand(-.036,.036),.35,
              contrast=.76 if j<2 else .92,spacing=5)
    # The course joints have chipped horizontal trim. Leave the broad
    # faces unpainted so that the grain runs through the penumbra.
    for j,y in enumerate((205,253,274,314)):
        block(x,y-.6,1.05,36.7,3.2 if j%2 else 2.6,22,under_bridge,
              .69,.018*cos(y),.21,contrast=.9,spacing=6)
    # A projecting plinth catches reflected light at the stair threshold.
    block(x,319,3,37,10,43,under_bridge,1.8,0,.44)
    layer(-111 if side else -78, 'stone', side, -17 if side else -2)
    # A single upright stack carries each cap. On the east pier the
    # corner points towards the camera, exposing the illuminated return.
    # Continue each course around the corner, right down to the slab.
    cx = 241 if not side else 229
    def crest(p,n):
        u = (p[0]-cx)/21
        k = (.48+.24*max(0,n.x)) if side else (.91-.19*u*u)
        k *= 1-.32*exp(-((p[1]-(140 if side else 132))/4.2)**2)
        k *= .97+.067*sin(p[0]*.32+p[1]*.19)
        if not side:
            k *= 1+.23*exp(-((p[0]-242)/13)**2-((p[1]-146)/9)**2)
        return tint((118,86,53),k)
    if side:
        # Project the near corner at x381. The return recedes towards
        # the stairwell and shares the cap's footprint with the post.
        for y,h,w,d in [(168,20,37,27),(148,21,37,27),(137,5,41,30),
                        (130,10,42,31),(124,4,42,31)]:
            block(cx,y+2,0,w,h,d,crest,1.8,wear=.29,spacing=6,yaw=.81,pitch=(-.15,.35))
    else:
        for y,h,w,z in [(169,21,42,0),(145,27,42,0),(124,16,45,0),
                        (118,5,49,3),(123,6,47,3),(130,4,45,3)]:
            block(cx,y,z,w,h,36,crest,1.52,-.012,.21,spacing=6,yaw=-.19)


def parapet_returns():
    # At the summit of the stair, the parapet descends into the rear
    # of the east post. The west post shades the two low blossoms.
    layer(-138)
    block(264,150,-2,15,51,38,(34,22,17),2.6,.016,.29)
    block(264,125,0,17,15,39,(40,27,18),2.4,-.04,.35)
    rows = []
    for x,y,z in [(346,157,-27),(352,151,-20),(362,142,-11),
                  (374,134,1),(382,130,4)]:
        row = []
        for dy,dz,k in [(-2,-19,.99),(-3,3,1.13),(0,4,.94),(7,4,.85),
                        (9,2,.38),(10,0,.63),(35,0,.52)]:
            row.append(((x,y+dy,z+dz),(x/65,(dy-dz)/72),tint((115,83,57),k)))
        rows.append(row)
    grid(rows)


def platforms():
    rng.seed(615)
    layer(0, 'deck')
    # L4 standing lines mapped to L1, all intersecting the Z=0 lane.
    block(313,184,22,175,8,90,(49,34,25))
    joints = [221,247,292,313,359,380,405]
    for x0,x1 in zip(joints, joints[1:]):
        block((x0+x1)/2,181.4,rand(27,30),x1-x0-.52,rand(11.4,12.3),94,
              tint((101,83,56),rand(.84,1.13)),1.14,rand(-.031,.031),.43,spacing=5)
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
        def bearing(p,n):
            # Bounce from the ledges catches the outboard edges.
            k = .85+.9*exp(-((abs(p[0]-313)-88)/7)**2)
            return tint((31,23,17),k)
        block(313+s*72,190,-9,40,10,45,bearing,1.1,.024*s,.3)
        block(313+s*72,198,-13,35,8,43,bearing,1.4,-.02*s,.31)
    layer(-64,'stone')
    for a,b,h in [(290,306,16),(306,322,18),(322,339,18),(339,355,16)]:
        tone = rand(.91,1.09)
        def coping(p,n):
            edge = min(p[0]-a,b-p[0])
            return tint((105,80,51),tone*(1-.43*exp(-(edge/2.4)**2)))
        block((a+b)/2,175-h/2,0,b-a-1.12,h+1,14,coping,
              1.28,rand(-.046,.046),.31,spacing=3)
    # Low return on the west end behind the two blossoms.
    block(277,173,-1,22,5,12,(48,38,23),1.1)
    for i in range(20):
        x = rand(223,266) if i<12 else rand(361,398)
        h = rand(2,5.3)
        block(x,174-h*.34,rand(-37,20),rand(3.4,9.2),h,7,
              tint((98,74,50),rand(.68,1.04)),.64,rand(-.095,.095),.38)
    # Fixed iron saddle tucked behind the lip of the lintel.
    layer(0,'stone')
    block(301,187,7,49,8,18,(31,21,17),1.2)
    block(301,191,9,25,8,17,(31,20,16),1)
    tube([(284,187,8,3),(290,192,10,4),(301,195,10,4),(312,192,10,4),
          (318,187,8,3)],(46,32,22),1.1,8)
    oval((301,189,11),(9,5,3),(36,25,19),0,12,5)
    ledge(False, [96,125,156,177,213], 51)
    ledge(True, [413,445,470,510,541], 43)


def ledge(right, edges, front):
    # Shared fracture paths run across the whole depth of each slab.
    # Profiles stay aligned across the gap, even where a corner has spalled.
    layer(0, 'deck')
    fractures = []
    for edge in edges:
        lean = rand(-9,9)
        fractures.append([edge+lean*(j/12-.5)+rand(-1.25,1.25) for j in range(13)])
    for i,(left,right_edge) in enumerate(zip(fractures, fractures[1:])):
        z0 = front+rand(-2.6,2.6)
        top = 245+rand(-.37,.37)
        tone = rand(.88,.99)
        rows = []
        for j in range(13):
            row = []
            for u,drop,lit in [(0,7,.2),(0,2,.34),(.04,.24,1.05),(.2,0,1),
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
                    y += 2.35+.5*sin(x*.09)
                    k *= .82+.15*exp(-((x-150)/27)**2)
                else:
                    y += 1.45+.3*(j/12)**2
                    k *= .90
                if end_piece:
                    y += max(0, (j-6)*.69)*corner**3
                    if not right:
                        k *= 1-.56*corner**1.25
                        x -= 6*corner**1.2*(j/12)**2
                # Separate the small rear pavers from the projecting slab.
                if j == 4+i%2 or (i%3 and j == 8+i%3):
                    k *= .61+.1*sin(i*3+j)
                    y += .63
                if j == 11:
                    k *= .92
                if j == 12 and abs(sin(.97*x+.3*z)) > .86:
                    y += .65
                    k *= 1.21
                row.append(((x,y,z),(x/98,z/98),tint((112,89,61),k*rand(.80,1.18))))
            rows.append(row)
        for drop,inset,lit in [(.55,.6,1.18),(1.6,1,.99),(7.1,.88,.71),(8.3,-1,.27)]:
            lip = []
            for corner,((x,y,z),uv,c) in enumerate(rows[12]):
                # Terminate the side returns at the same depth as the lip.
                fall = (.08 if corner in (0,9) else 1)*drop + rand(-.66,.66)
                spall = .95*max(0,sin(1.5*x)-.53)
                lip.append(((x,y+fall,z+inset-spall), (uv[0],uv[1]+drop/98), tint(c,lit)))
            rows.append(lip)
        grid(rows)
    # The shelf curbs make a shallow turn from the rear wall to
    # the outside edge, ending several stones short of the front lip.
    for j in range(8):
        t = j/7
        x = 112+34*(1-t)**1.8
        block(628-x if right else x,242.4+.54*sin(2*j),-44+j*11,6.1,3.8,10.8,
              tint((87,63,41),.75+.25*cos(j*.55)),1.08,.02,.31,
              yaw=(-1 if right else 1)*.57*(1-t))
    layer(0)
    # Cantilever from a deep wall pocket. Keep the space below the lip open.
    center = 477 if right else 147
    block(center,258,front-12,103,6,90,(17,11,10))
    # Rectangular drums support the two shelves. Bake the light reflected
    # from the lane on the bottom steps of the plinths.
    for x in ((440,506) if right else (111,170)):
        for y,w,h,z in [(261,27,8,-20),(267,21,5,-21),(274,19,10,-24),
                        (285,18,12,-23),(296,19,10,-22),(304,23,6,-20),
                        (312,28,9,-17)]:
            def bounce(p,n):
                light = .29+.72*exp(-((p[1]-309)/19)**2)
                light *= 1+.35*sin(p[0]*.21)+.19*n.x
                return tint((42,31,23),light)
            block(x,y,z,w*(.75 if x < 200 else .83),h,32,bounce,1.1,rand(-.029,.029),.33,spacing=11)
        for dx in (-5,5):
            tube([(x+dx,268,-21,2.5),(x+dx,278,-22,1.4),(x+dx,295,-20,2.2),
                  (x+dx,302,-19,2.6)],bounce,1,6)
        for y in (270,293,301):
            block(x,y,-19,17,2.6,24,bounce,.61,.01,.18)
    for j in range(3):
        for i in range(4):
            block(center-51+i*34,281+j*19,-194,34,19,26,
                  tint((16,12,10),rand(.71,1.1)+j*.22),2,rand(-.03,.03))
    block(center,318,-48,111,6,54,(27,19,16),1.1,-.01,.23)
    for i in range(15):
        h = rand(4,10)
        block(center+rand(-47,47),314-.4*h,rand(-77,-40),rand(6,13),h,11,
              tint((48,34,27),rand(.53,.9)),1.25,rand(-.43,.43),.47)


def west_lion(mass, ridge, coil):
    # UMZ 52.0, 64.5. The forehead rolls over the nose, the cheek on the
    # stair side runs diagonally all the way from the temple to the chin.
    mass((172,128,-27),(82,46,54),.37,11)
    mass((193,80,-27),(49,75,46),.09,10)
    mass((148,105,1),(48,29,36),.69,8, power=2.6)
    ridge([(109,80,22,6),(136,98,36,8),(157,115,36,9),(181,131,32,8),
           (204,139,27,5),(226,140,18,4)],4)
    ridge([(123,101,22,3),(162,130,30,4),(191,142,25,3),(219,145,17,2)],2)
    # Worn pendant on the gorget. The scalloped bell is partly
    # covered by the jaw, with a narrow lip below the raised boss.
    mass((196,122,33),(19,15,16),.31,3, power=2.5)
    ridge([(181,115,40,3),(183,123,44,4),(190,130,47,4),
           (201,133,45,4),(211,130,42,3)],1.8)
    ridge([(184,113,42,2),(190,120,49,3),(198,123,49,3),(205,122,48,1.5)],1.4)
    mass((223,13,-9),(71,86,65),.22,9)
    mass((222,59,9),(50,49,49),.3,9)
    # The locks in the outer two ranks wrap around the cranium at
    # different depths. The innermost row falls forward of the ear.
    for i,(x,y,z,r) in enumerate([
            (165,-9,8,22),(161,20,10,18),(160,43,10,16),(175,66,17,17),
            (184,86,10,14),(291,-11,7,18),(294,12,9,15),(290,35,9,17),
            (282,58,12,15),(271,79,16,16),(258,96,17,13),(240,107,8,11),(254,110,3,15),
            (182,0,37,19),(176,29,37,15),(184,54,24,16),(197,79,20,15),
            (284,2,35,16),(281,26,30,14),(277,48,19,14),(267,72,14,14)]):
        coil(x,y,z,r,.93*i,-1 if x>220 else 1)
    mass((230,12,32),(53,55,40),.17,7, power=2.5)
    mass((236,-3,57),(49,46,36),.25,8, power=2.8)
    # Angular forehead with a split crest and the heavy paired folds
    # over the orbits. The near fold has a narrow burnished edge.
    mass((225,1,73),(35,32,20),.28,6)
    ridge([(220,-41,73,4),(215,-16,86,8),(216,6,88,8),(226,18,87,7),
           (239,23,82,4)],3)
    ridge([(228,-23,90,4),(225,-4,94,2.5),(226,9,92,2),(235,17,91,1)],1,True)
    ridge([(191,-14,58,5),(188,18,59,7),(181,38,49,5),(179,57,42,4),
           (191,77,42,4)],2)
    mass((206,34,59),(23,24,25),.4,5)
    mass((261,35,49),(22,23,22),-.52,4)
    mass((206,51,68),(24,16,23),.48,5, power=2.65)
    mass((254,54,57),(32,15,18),-.56,4)
    mass((257,69,44),(39,13,15),-.88,4,power=2.45)
    ridge([(230,98,45,5),(248,85,58,6),(264,65,61,6),
           (281,42,52,5),(292,22,37,2.5)],2.6)
    for x,y,z,s in [(207,35,85,-1),(259,41,72,1)]:
        mass((x,y,z),(18,10,20),-.44*s,2,True)
        mass((x,y+1,z-14),(10,9,11),-.41*s,1.4)
        ridge([(x-15*s,y+6,z-4,5),(x-9*s,y+2,z,7),(x+4*s,y-5,z,8),
               (x+15*s,y-15,z-8,8),(x+19*s,y-26,z-15,5)],4.2)
        ridge([(x-9*s,y+6,z-4,1.6),(x,y+9,z-3,3),(x+9*s,y+6,z-6,2.8),
               (x+17*s,y-3,z-13,1.6)],1.35)
    ridge([(239,52,78,3),(250,57,74,5),(262,55,71,5.2),(278,44,57,5),
           (288,24,39,2.4)],2)
    ridge([(262,60,62,5),(248,77,60,6),(230,92,57,6),(216,91,54,5),
           (197,76,57,3)],2.3)
    mass((222,93,32),(33,15,27),.09,3, power=2.6)
    # Two halves of the upper lip, a deep arcade following the bowed
    # snout, then a return at the chin. Carve before adding the teeth.
    mass((209,62,67),(23,13,20),.38,4)
    mass((239,65,63),(22,13,19),-.35,4)
    mass((219,79,66),(35,15,38),.18,1.6,True,2.6)
    ridge([(190,52,65,3),(195,62,75,5),(206,68,78,4.2),(217,70,82,4),
           (224,68,83,4),(235,72,79,4),(245,70,71,4),(256,63,65,3)],1.7)
    ridge([(190,58,58,3),(197,77,56,4),(208,90,59,5),(221,95,61,6),
           (230,95,62,5),(245,85,60,4),(257,63,54,3)],1.8)
    for x,y,z,r in [(199,67,73,4.7),(210,70,76,2.4),(217,71,77,2.3),
                    (225,71,77,2.7),(234,72,75,2.5),(243,70,69,4.5)]:
        ridge([(x,y,z,r),(x+1,y+r,z-1,r*.91),(x+3,y+2.8*r,z-4,1.2)],1.1)
    for x,y in [(206,88),(229,93),(237,89)]:
        ridge([(x,y,61,3.7),(x+2,y-5,65,2.5),(x+1,y-10,66,1.2)],1.3)
    mass((225,46,78),(17,18,16),.12,4, power=2.45)
    mass((221,55,87),(18,13,15),.18,3, power=2.5)
    for x,y,z,s in [(214,56,100,-1),(235,58,96,1)]:
        mass((x,y,z),(6,9,13),.29*s,1.4,True)
        ridge([(x-5*s,y+3,z-1,1.2),(x-6*s,y-3,z-1,2.3),(x-3*s,y-8,z-1,2.7),
               (x+4*s,y-8,z-2,2.4),(x+9*s,y-3,z-6,2.9),(x+8*s,y+4,z-7,2)],1.2)


def east_lion(mass, ridge, coil):
    # Q6n 298.5. Profile has three breaks against the light, above the
    # nostril, under the projecting lip and at the square lower jaw.
    mass((452,144,-20),(81,44,56),-.32,10)
    mass((442,73,-30),(59,80,56),-.34,10)
    # The neck recedes into the chest behind the chin. A broad stone
    # return rises towards the ear, interrupted by the lower mane.
    mass((438,126,4),(66,25,33),-.37,8,power=2.7)
    ridge([(388,130,22,4),(411,126,33,6),(443,111,35,7),
           (467,96,32,6),(485,80,25,4)],5)
    ridge([(400,115,28,3),(425,112,32,4),(449,98,34,4),(471,84,33,3)],3,True)
    mass((468,116,30),(17,14,12),-.4,4, power=2.75)
    for j in range(3):
        ridge([(457+j*7,111,39,1.6),(461+j*7,119,42,2.7),
               (464+j*7,126,37,1.3)],1.4)
    ridge([(445,121,40,3),(449,134,39,3.5),(456,144,31,2)],1.6)
    mass((425,30,-4),(57,68,59),-.21,8)
    for i,(x,y,z,r) in enumerate([
            (418,-22,3,21),(442,-11,16,20),(456,4,17,19),(467,21,16,20),
            (468,44,11,18),(463,63,16,18),(452,81,20,15),(433,93,25,15),
            (454,18,36,19),(454,41,33,16),(451,62,27,15),(434,76,24,15),
            (431,2,43,17),(428,25,47,13),(423,50,48,14)]):
        coil(x,y,z,r,1.31*i,1)
    mass((404,24,32),(35,55,30),.31,6,power=2.4)
    mass((402,2,37),(28,35,27),.42,6)
    ridge([(427,-5,51,4),(424,16,59,7),(427,35,61,6),(424,53,60,5),
           (413,70,53,4),(405,77,46,3)],2.6)
    # Rounded crest overhanging the recessed eye. The leading edge
    # turns inwards before the projecting muzzle rather than tapering.
    mass((393,20,42),(24,35,22),.49,4,power=2.45)
    mass((382,36,36),(20,31,20),.72,4,power=2.4)
    mass((372,49,27),(16,16,21),.29,3)
    mass((399,47,61),(22,14,18),-.53,2,True)
    mass((397,48,48),(12,10,11),-.37,1.7)
    ridge([(361,54,38,5),(366,45,46,9),(385,32,60,13),
           (399,23,64,13),(412,13,60,9),(418,1,53,6)],4)
    ridge([(365,40,40,2),(379,27,52,4),(394,20,61,4),(407,12,62,3)],1.7)
    ridge([(379,51,51,2),(387,54,54,3.5),(401,52,57,4),
           (412,43,57,5),(415,32,60,2)],1.5)
    mass((397,62,40),(31,13,17),-.59,4)
    ridge([(374,72,41,3),(389,65,53,5),(407,59,55,5),
           (420,46,56,4),(423,33,56,2)],2)
    mass((406,95,7),(26,17,29),-.24,4,power=2.65)
    mass((408,81,19),(28,23,23),-.42,4)
    mass((387,74,26),(20,18,20),-.42,3,power=2.55)
    mass((397,84,38),(33,10,29),-.31,1.5,True,2.7)
    ridge([(365,84,28,4),(373,85,35,7),(383,78,42,7),
           (401,70,48,6),(417,63,51,4),(424,52,48,2)],2.5)
    ridge([(385,98,13,3),(392,102,27,6),(404,98,36,8),(416,88,40,6),
           (426,69,38,4)],3)
    for x,y,z,r in [(383,77,39,4),(393,73,43,2.7),(401,69,45,2.5),(408,67,47,3.1)]:
        ridge([(x,y,z,r),(x+1,y+4,z-1,r*.85),(x+4,y+r*2.85,z-3,1.2)],1)
    ridge([(400,96,35,4),(398,91,37,3),(395,85,38,1.3)],1)
    mass((381,64,31),(13,17,15),.47,3,power=2.55)
    mass((376,67,45),(6,8,11),.61,1.4,True)
    ridge([(369,74,32,2),(370,65,39,3),(377,60,44,3),(384,62,44,3.2),
           (385,68,43,3),(380,71,44,1.7)],1.35)


def lion(east):
    layer(-331,'lions')
    step = 1.25
    origin = np.array([320 if east else 67,-103,-115])
    shape = (205,249,190)
    field = np.full(shape, 100., 'f')

    def combine(box, distance, blend, cut):
        old = -field[box] if cut else field[box]
        new = np.minimum(old,distance)-np.maximum(0,blend-abs(old-distance))**2/(4*blend)
        field[box] = -new if cut else new

    def region(center, reach):
        lo = np.maximum(0, ((center-origin-reach)/step).astype(int))
        hi = np.minimum(shape, ((center-origin+reach)/step).astype(int)+2)
        box = tuple(slice(a,b) for a,b in zip(lo,hi))
        axes = [(g*step+o-c).astype('f') for g,o,c in zip(np.ogrid[box],origin,center)]
        return box, axes

    def mass(center, radii, angle=0, blend=5, cut=False, power=2):
        a,b = cos(angle),sin(angle)
        rx,ry,rz = radii
        reach = np.array([abs(a*rx)+abs(b*ry),abs(b*rx)+abs(a*ry),rz])
        box,(x,y,z) = region(center,reach+blend*1.6+7)
        d = abs((x*a+y*b)/rx)**power+abs((y*a-x*b)/ry)**power+abs(z/rz)**power
        combine(box,(d**(1/power)-1)*min(radii),blend,cut)

    def ridge(points, blend=2.3, cut=False):
        # Sweep a tapered tool as a continuous stroke. The nearest point
        # on a segment controls the radius, including on tight curls.
        for p,q in zip(points,points[1:]):
            v = np.subtract(q[:3],p[:3])
            box,xyz = region(p[:3],abs(v)+max(p[3],q[3])+blend+4)
            t = np.clip(sum(a*b for a,b in zip(xyz,v))/np.dot(v,v),0,1)
            dist = np.sqrt(sum((a-b*t)**2 for a,b in zip(xyz,v)))
            combine(box,dist-p[3]-(q[3]-p[3])*t,blend,cut)

    def coil(x,y,z,r,phase,s):
        # Broad overlapping locks. A shallow curved tool mark follows
        # only the outer third of a turn and fades into the next lobe.
        mass((x,y,z-3),(r*1.04,r*1.10,r*1.13),phase,3.9,power=2.23)
        path = []
        for t in np.linspace(0,1,10):
            a = phase+s*2.55*t
            d = r*(.81-.30*t)
            path.append((x+d*cos(a),y+d*sin(a),z-3+r*(.68+.34*t),
                         r*(.06+.105*sin(pi*t))))
        ridge(path,1.8,True)

    (east_lion if east else west_lion)(mass,ridge,coil)
    # Expose broken planes under the light. Lower-frequency weathering is
    # in the silhouette, small pits and hairline cracks in the material.
    near = np.nonzero(abs(field)<3)
    u,v,w = [a.astype('f')*step for a in near]
    field[near] += (.28*np.sin(u*.42+v*.23)*np.cos(w*.32-v*.34)
                    +.15*np.sin(w*.67+u*.78-v*.64)+.1*np.cos(w*1.3-u*.94+v*1.63))
    # Smooth sub-voxel seams between chisel strokes before extracting
    # the surface. This removes pinholes at the edges of the undercuts.
    for axis in range(3):
        field = .68*field+.16*(np.roll(field,1,axis)+np.roll(field,-1,axis))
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
        # Opposite corners of a cube can still touch at a single
        # vertex. Open the shallower corner before making the net.
        solid = field < 0
        corners = [solid[a:a+shape[0]-1,b:b+shape[1]-1,c:c+shape[2]-1]
                   for a in range(2) for b in range(2) for c in range(2)]
        count = sum(corners, np.zeros_like(corners[0],dtype='uint8'))
        for index in range(4):
            a,b = corners[index],corners[7-index]
            pos = np.array(np.nonzero(((count==2) & a & b) | ((count==6) & ~a & ~b))).T
            if len(pos):
                changed = True
                delta = np.array([0,index//2,index%2])
                first,second = pos+delta,pos+1-delta
                keep = abs(field[tuple(first.T)]) > abs(field[tuple(second.T)])
                pick = np.where(keep[:,None],second,first)
                field[tuple(pick.T)] = np.where(a[tuple(pos.T)],.12,-.12)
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
        faces.extend(q[:,::-1].tolist())

    normals = np.stack([g[mask] for g in np.gradient(field)],axis=1)
    normals /= np.maximum(.001,np.linalg.norm(normals,axis=1,keepdims=True))
    x,y,z = coords.T
    nx,ny,nz = normals.T
    if east:
        # Step back at the nostril between the hooked brow and the lip.
        x = x+3.7*np.exp(-((x-363)/11)**2-((y-71)/8)**2)
    else:
        # Roll the crown down and in over the near eye. The stone at
        # the neck and the rear row of curls remain on the plinth.
        turn = np.clip((z-24)/72,0,1)*np.clip((116-y)/41,0,1)
        x = x+6.4*turn
        y = y+turn*(3.5+.085*(x-222))
        z = z-.09*turn*(x-222)

    def pool(cx,cy,rx,ry):
        return np.exp(-((x-cx)/rx)**2-((y-cy)/ry)**2)

    # Directional skylight and an amber return off the stone terrace.
    # Retain a narrow highlight on humps, darken the depths of cuts.
    def lobe(direction, exponent):
        d = np.asarray(direction,'f')
        return np.maximum(0,normals @ (d/np.linalg.norm(d)))**exponent

    sun = lobe((-.69,-.57,.32) if east else (.72,-.45,.39),2)
    polish = lobe((-.32,-.55,.81),14)
    bounce = lobe((-.88,.42,.41) if east else (.86,.45,.43),4)
    light = .49+.39*nz-.22*ny+.51*sun+.46*polish+.35*bounce
    # A relief catches a strip of light along the near lip of a tool cut.
    curve = np.zeros(len(coords),'f')
    for axis in range(3):
        mean = (np.roll(field,1,axis)[mask]+np.roll(field,-1,axis)[mask])*.5
        curve += mean-field[mask]
    light *= np.clip(1+.56*curve,.52,1.38)
    if east:
        light *= (1.12-.64*pool(425,62,21,49)-.44*pool(393,83,29,12)
                  -.47*pool(399,47,15,9)+.29*pool(463,12,20,23))
        light *= 1-.32*pool(438,54,20,49)-.22*pool(408,114,43,14)
        light += .49*pool(468,14,21,16)+.50*pool(393,37,14,13)+1.58*pool(393,28,3,6)
        light += .44*pool(404,27,20,12)+.18*pool(417,49,6,20)
        light *= 1-.29*pool(384,69,18,11)-.23*pool(396,82,24,15)
        light *= 1-.25*pool(401,44,19,7)-.28*pool(425,110,37,16)
        light += .25*pool(436,126,51,18)
        light += .35*pool(385,100,10,9)+.29*pool(381,62,17,13)
        light += .16*pool(439,120,38,18)
        light += .46*pool(402,74,14,8)*np.clip((z-33)/8,0,1)
        light *= 1-.38*pool(435,62,35,53)-.18*pool(404,86,26,9)
        light += .24*pool(384,44,22,15)+.58*pool(377,80,13,10)
        light *= 1-.44*pool(383,21,27,19)-.21*pool(441,116,61,32)
        light += .43*pool(424,44,15,44)+.52*pool(461,22,13,17)
        light += 1.46*pool(393,34,2.4,4.1)+.45*pool(411,57,6,10)
        light *= 1-.31*pool(394,53,26,12)-.17*pool(380,80,16,8)
        light += .49*pool(469,15,9,5)+.6*pool(456,27,11,4)
        light *= 1-.19*pool(428,112,52,13)
    else:
        light *= (1-.51*pool(174,45,18,65)-.46*pool(223,78,40,16)
                  -.37*pool(259,36,21,13)-.24*pool(209,34,17,11))
        light += .70*pool(240,4,36,21)+1.31*pool(219,4,3,11)
        light += .61*pool(199,14,13,29)+.27*pool(251,12,16,9)
        light += .67*pool(194,44,13,11)+.52*pool(205,54,13,10)
        light += .45*pool(218,56,5,9)+1.22*pool(216,47,8,2)
        light *= 1-.22*pool(234,50,40,23)-.36*pool(168,44,20,57)
        light += .76*pool(228,52,2,6)
        light *= 1-.51*pool(214,85,30,19)
        light += .68*pool(271,51,15,6)+.58*pool(248,88,13,15)
        light += .47*pool(277,46,6,18)+.66*pool(237,102,21,8)
        light += .58*np.exp(-((x+.68*y-310)/4)**2)*pool(272,55,24,38)
        light += .58*pool(218,47,8,5)+1.6*pool(154,1,15,29)
        light += .55*pool(224,78,32,8)*np.clip((z-56)/10,0,1)
        light *= 1-.29*pool(176,111,49,21)-.24*pool(227,85,37,22)
        light += .44*pool(250,86,10,17)+.49*pool(265,104,8,14)
        light += .42*pool(206,56,10,5)+.29*pool(151,39,12,36)
        light += .36*pool(206,74,9,4)+.29*pool(242,84,4,9)
        light *= 1-.32*pool(221,39,12,10)-.21*pool(268,36,17,12)
        light *= 1-.31*pool(219,67,39,21)-.34*pool(265,40,18,18)
        light += .25*pool(232,18,28,20)+.48*pool(267,56,11,4)
        light *= 1-.33*pool(283,12,20,36)-.41*pool(231,110,48,18)
        light += .39*pool(177,49,19,42)+.29*pool(212,61,25,13)
        light += 1.1*pool(224,4,2.3,13)+1.22*pool(221,51,6,2)
        light += .34*pool(262,35,23,12)
        light *= 1-.23*pool(233,13,35,37)-.21*pool(228,57,23,16)
        light += 1.23*pool(224,4,1.3,9)+1.62*pool(219,50,5,1.4)
        light += .93*pool(274,48,4,3)+.39*pool(284,65,6,10)
    mineral = [47,35,27] if east else [46,36,29]
    color = light[:,None]*mineral+[2,2,2]
    # Grazing light hits the broken edges facing the pagoda.
    edge = lobe((-.94,-.22,.22) if east else (.92,-.28,.21),6)
    color += (edge*np.clip((y+60)/50,0,1))[:,None]*[36,23,9]
    color += (polish*sun)[:,None]*[39,33,25]
    depth = unit*(1-z/FOCAL)
    verts.extend(np.stack((7+(x-320)*depth,-base-z*unit,149+(180-y)*depth),axis=1)/H)
    uvs.extend(np.stack(((x-.33*z)/112,1-(y+.24*z)/112),axis=1))
    colors.extend(np.column_stack((color.clip(0,255),np.full(len(x),255))))


def guardian():
    # Q6n 312 s. The straps and shoulder edges sit clear of the breast.
    # The castings share a mould. Their light on the stair side differs.
    layer(-157, 'guards')
    cx = 87

    def bronze(p,n):
        x,y,z = n
        u,v = p[0]-cx,p[1]
        sky = max(0,-.48*x-.74*y+.47*z)
        glint = max(0,-.33*x-.56*y+.75*z)**17
        rim = max(0,.82*x-.49*y+.27*z)**9
        inward = exp(-((u-49)/18)**2)
        cloth = exp(-((v-230)/32)**2)
        k = (.51+.38*z-.21*y+.13*sky+.16*x)
        k *= .72+.02*inward+.58*cloth+.38*exp(-((v-53)/19)**2)
        k += .44*exp(-((v-74)/10)**2-((u+4)/13)**2)
        k += .38*exp(-((v-61)/5)**2-((u+10)/7)**2)
        k += .22*exp(-((v-102)/8)**2-((u-32)/13)**2)
        k += .38*exp(-((v-80)/9)**2-((u+11)/4)**2)
        k += .27*exp(-((v-133)/13)**2-(u/16)**2)
        k += .22*exp(-((v-114)/13)**2-(u/23)**2)
        k += .23*exp(-((v-232)/21)**2-(u/26)**2)
        k *= 1-.27*exp(-((v-143)/69)**2-((u-51)/16)**2)
        k *= 1-.36*exp(-((v-91)/20)**2-(u/31)**2)
        k += .29*exp(-((v-115)/11)**2-((u+18)/11)**2)
        k += .32*exp(-((v-190)/33)**2-((u-30)/9)**2)
        k *= 1-.22*exp(-((v-184)/51)**2-((u-42)/6)**2)
        k *= 1-.27*exp(-((v-120)/34)**2-((u-35)/13)**2)
        k *= 1-.46*min(1,max(0,(v-249)/28))
        k += .41*exp(-((v-52)/12)**2-((u+8)/11)**2)
        k += .13*exp(-((v-193)/18)**2-((u-46)/11)**2)
        # Dark oxide in lap joints. A slightly redder recessed apron
        # contrasts with the thin bronze binding on the tassets.
        k *= 1-.36*exp(-((v-71)/13)**2-(u/16)**2)
        k += .22*exp(-((v-103)/13)**2-(u/47)**2)
        k += .12*exp(-((v-233)/22)**2-(u/19)**2)
        k += .32*exp(-((v-76)/5)**2-((u+9)/7)**2)
        k *= 1-.29*exp(-((v-193)/22)**2-((abs(u)-48)/14)**2)
        rust = cloth*exp(-(u/18)**2)
        return tuple(a*k+b*(.96*glint+.82*rim)
                     for a,b in zip((33+3*rust,23.8-1.5*rust,20),(44,32,25)))

    def edge(p,n):
        return tint(bronze(p,n),1.46)
    def dark(p,n):
        return tint(bronze(p,n),.49)

    def cast(profile, mat=bronze, sides=24, flutes=0, offset=0, arch=0):
        # Elliptic sections through the casting, with an independent
        # depth on each section. Derive normals from the sloping wall.
        rows = []
        for j,(y,w,r,z,k) in enumerate(profile):
            row = []
            before,after = profile[max(0,j-1)],profile[min(len(profile)-1,j+1)]
            slope = (after[2]-before[2])/max(.55,after[0]-before[0])
            for i in range(sides+1):
                a = tau*i/sides
                rib = .5-.5*cos(a*flutes)
                f = 1+.048*rib
                p = (cx+offset+w*sin(a)*f,y+arch*sin(a)**2,z+r*cos(a)*f)
                n = Vector((sin(a),-slope,cos(a))).normalized()
                row.append((p,(0,0),tint(mat(p,n),k*(1-.20*rib))))
            rows.append(row)
        grid(rows)

    def strip(side, path, mat=bronze, depth=1, sides=8):
        tube([(cx+side*u,y,z,w) for u,y,z,w in path],mat,depth,sides)

    for s in (-1,1):
        # Slender greaves set back from the hem. The sole is flattened
        # against the dais and extends outward from the heel.
        cast([(237,16,14,1,.63),(255,13,13,1,.82),(268,10,10,4,.86),
              (277,10,10,8,1),(287,11,12,9,.69)],bronze,14,0,s*28)
        strip(s,[(27,278,6,8),(30,285,16,10),(39,287,22,8),(44,286,25,3)],
              bronze,1.24,12)
        cast([(283,10,10,16,.69),(287,16,16,17,1),(292,17,17,17,.84),
              (293,17,17,17,1.33),(295,16,16,17,.61)],bronze,16,0,34*s)
    block(cx,299,39,125,6,68,(27,19,15),1.5,.01,.29)
    block(cx,309,37,122,15,68,(20,14,11),1.4,.01,.29)

    cast([(164,33,24,2,.5),(200,40,26,4,.78),(224,47,28,5,1.1),
          (251,51,29,5,1.09),(258,53,30,5,.97),(260,53,30,5,.43)],
         bronze,40,10)
    for s in (-1,1):
        # The moulding on the centre apron is stepped, with a deep
        # U-shaped channel returning below the flared hip plates.
        for w,h,d,r,m in [(20,257,36,2.6,dark),(17,254,38,2.2,edge),
                          (13,249,38,2,dark),(10,245,38,1.1,bronze)]:
            strip(s,[(u,y,d-.012*u*u,r) for u,y in [
                (.69*w,194),(w,218),(.97*w,h-11),(.83*w,h-5),
                (.57*w,h-1.4),(0,h)]],m,.82)
        rows = []
        for u,v,d in [(12,188,38),(14,201,39),(19,213,39),(28,224,36),
                      (40,233,29),(51,238,18)]:
            row = []
            for shift,dz,k in [(-2,-2,.31),(0,1,1.36),(2,2,1.19),(4,1,.7),
                               (6,2,1.03),(9,2,1.11),(11,1,.65),
                               (12,1.6,1.27),(14,0,.77),(15,-2,.37)]:
                t = (v-188)/50
                p = (cx+s*(u+shift*(1-t)),v-shift*t,d+dz-.35*shift)
                row.append((p,(0,0),tint(bronze(p,(s*.46,.15,.87)),k)))
            rows.append(row)
        grid(rows)
    # Lap the upper plates over the apron, separating the panels with
    # two grooves and a narrow burnished strip at the turned edge.
    cast([(155,33,29,7,.55),(165,36,31,7,.85),(171,38,32,7,.95),
          (185,42,34,7,1.2),(188,42,34,7,.88),(189,43,35,7,1.12),
          (196,44,36,7,1.07),(197,44,36,7,1.37),(199,43,34,7,.41)],
         bronze,40,7,arch=-5)
    for s in (-1,1):
        for u in (15,31):
            for i,m in [(-1,edge),(1,dark)]:
                strip(s,[(u*t+i,y,z-.012*(u*t)**2,r) for t,y,z,r in
                         [(.67,163,39,.75),(.84,181,42,.9),(1,197,44,1.24)]],m,.86)
    # Cuirass, rolled upper edge, three lapped waist plates and belt.
    cast([(81,17,18,2,.32),(92,35,30,4,.46),(101,42,37,5,.52),
          (108,42,39,6,.94),(117,41,39,7,1.18),(130,39,37,8,1.09)])
    for i in range(3):
        y,w,r = 126+8*i,40-i,38-i
        cast([(y,w,r,9,.8),(y+1,w,r+1,9,1.03+.32*(i==0)),(y+4,w,r,9,1.02),
              (y+9,w-1,r-1,9,.9)],arch=2+i)
    cast([(151,36,34,9,.54),(153,38,37,9,.96),(161,38,37,9,.85),
          (164,37,34,9,.44)],arch=1)
    block(cx,157,49,13,12,6,edge,1.07)
    block(cx,157,50,9.2,8.6,3,dark,.73)
    block(cx,157,51,5.9,6,2,bronze,.53)
    for s in (-1,1):
        strip(s,[(1,84,33,1.4),(1,96,44,1.8),(1.2,110,47,1.92),(1,119,48,1.55),
                 (1,125,49,.91)],bronze,.72)
        strip(s,[(4,102,47,1.2),(9,109,46,2),(10,119,46,1.3),
                 (14,125,45,.8)],dark)
        strip(s,[(6,128,48,.7),(16,129,45,1),(26,131,38,1),
                 (35,133,29,.7)],edge)
    for s in (-1,1):
        strip(s,[(19,60,18,1),(22,56,16,2.8),(23,64,16,3),
                 (23,76,15,2),(26,84,11,1)],bronze)
    # Round boss with a shallow raised lip below the breast strap.
    cast([(122,2,2,47,.66),(124,8,5,48,1.17),(128,13,8,48,1.2),
          (135,15,10,48,1.28),(141,14,9,48,1.12),(146,9,6,48,.91),
          (148,1,1,48,.48)],bronze,22)
    for s in (-1,1):
        strip(s,[(0,146,54,1),(7,145,55,1.3),(12,141,54,1.4),
                 (15,135,51,1),(14,131,50,.7)],edge)
        strip(s,[(1,137,58,1.4),(7,136,57,1.6),(12,131,54,.7)],edge)
        strip(s,[(3,142,58,.9),(6,144,57,1.1),(12,141,54,.84)],edge)
        strip(s,[(7,157,49,.65),(21,156,42,.8),(32,158,33,.86)],dark)
        oval((cx+s*6,140,56),(1.72,1.39,1.45),dark,.2*s,8,4)
    oval((cx,140,58),(2.3,2.1,2.4),edge,0,8,5)
    for s in (-1,1):
        # The arm hangs inside the edge of the pauldron. Separate the
        # cuff and thumb from the curved fingers, leaving a hollow fist.
        strip(s,[(43,108,4,11),(48,117,6,12),(51,130,5,12.3),(53,143,4,11),
                 (54,155,3,10)],bronze,1.27,14)
        strip(s,[(54,150,5,10),(54,155,6,11.5),(54,158,8,10),
                 (53,163,10,11.6),(51,176,18,9.6),(49,186,22,7.6)],bronze,1.19,14)
        for u,y,z,w in [(54,156,7,11.5),(50,183,21,8.5)]:
            strip(s,[(u,y-2,z,w-1),(u,y,z,w+1),(u,y+1,z,w),
                     (u,y+2.5,z,w-1)],edge,1.12,12)
        strip(s,[(57,159,19,1.1),(55,170,27,1),(53,183,30,1)],dark)
        strip(s,[(49,181,21,6),(49,187,24,8),(50,193,25,9),
                 (50,196,27,7)],bronze,.92,13)
        for j in range(4):
            u,y,z = 55-3.05*j,[198,201,203,202][j],28+j*1.3
            strip(s,[(u,192,26,2.2),(u+1,y-5,z,2.3),(u,y,z+1,2.1),
                     (u-3,y+3,z+1,1.8),(u-6,y+2,z-1,1.4),
                     (u-7,y,z-3,.7)],bronze,1.13,8)
        strip(s,[(46,185,26,3),(42,190,31,3.6),(41,195,34,3.4),
                 (43,199,34,2.6),(46,199,32,1.3)],edge)
        # Wide shoulder shelves, drooping at the very end. Each tier
        # curls underneath, leaving a short occluded band over the arm.
        for j in (1,0):
            rows = []
            for u,y,z,h in [(3,89,34,15),(12,88,36,16),(19,91,38,14),
                            (28,96,37,11),(39,97,34,10),(51,98,28,10),
                            (59,99,20,9),(64,101,10,6)]:
                row = []
                for t,d,k in [(0,-4,.46),(.1,0,1.24),(.42,3,.84),(.77,5,.94),
                              (.83,6,1.53),(.97,6,.77),(1,2,.41)]:
                    p = (cx+s*(u-2*j),y+t*h+5*j,z+d-4*j)
                    n = Vector((s*u/90,-.85+t,.78)).normalized()
                    row.append((p,(0,0),tint(bronze(p,n),k*(1-.21*j)*.78)))
                rows.append(row)
            grid(rows)
        strip(s,[(14,83,31,2),(22,91,39,2.6),(32,96,40,2.7),
                 (41,97,36,2.2),(44,100,33,1.1)],bronze)

        for d,y,z in [(28,97,39),(41,99,36),(54,103,28)]:
            oval((cx+s*d,y,z),(1.5,1.4,1.6),edge,.1,8,4)
    # In the 52 s trailer shot the shadow of the visor crosses the eyes.
    # The face is a tapered casting underneath it, framed by flared fins.
    cast([(53,12,14,10,.54),(66,18,16,11,.72),(72,17,17,11,.89),
          (80,16,16,12,1.15),(86,13,15,11,1),(92,7,13,10,.48),
          (93,4,7,10,.47)],bronze,18)
    for s in (-1,1):
        strip(s,[(1,71,30,1.6),(7,68,30,2.1),(13,68,25,.8)],bronze)
        oval((cx+s*9,76,25),(6.6,6.3,4.5),bronze,-s*.3,10,6,.035)
        oval((cx+s*6,72,29),(3.4,1.8,1.5),dark,-s*.25,9,5)
        strip(s,[(3,75,29,.8),(8,74,29,1.6),(13,72,24,.7)],bronze)
        strip(s,[(13,77,26,1),(11,81,26,2.7),(7,87,25,2.5),(3,88,24,1)],dark)
        strip(s,[(0,80,31,2),(5,81,30,2.2),(10,85,25,.72)],dark)
        rows = []
        for u,y,z,w in [(19,56,11,3),(18,64,18,5),(17,76,20,6),
                        (19,83,19,7),(24,88,15,6),(28,89,10,2)]:
            row = []
            for t,d,k in [(-1,-1,.5),(-.71,3,1.32),(0,4,1.06),(.67,1,.74),(1,-6,.43)]:
                p = (cx+s*(u+w*t),y-2*t,z+d)
                row.append((p,(0,0),tint(bronze(p,(s*t,-.3,.78)),k)))
            rows.append(row)
        grid(rows)
    oval((cx,85,24),(7,6,5),bronze,-.1,12,6,.07)
    strip(1,[(-5,83,29,.7),(0,83,30,1.2),(5,83,29,.7)],dark)
    strip(1,[(0,69,29,1.3),(0,74,32,2.1),(0,77,34,3.2),(0,79,31,1.5)],edge)
    cast([(35,1,1,7,.83),(38,4,4,7,1.33),(42,8,8,8,.94),
          (45,9,9,9,.57),(46,8,7,10,.29)],bronze,14)
    cast([(43,3,4,11,.72),(46,11,12,11,1.05),(49,15,16,11,1.18),(54,18,20,11,1.15),
          (60,19,22,12,1.15),(62,20,23,12,1),(63,20,24,12,.56),
          (65,17,20,11,.35)],bronze,28,0,arch=4)
    strip(1,[(0,35,9,.9),(-2,41,17,1.8),(-1,46,21,1.3),
             (0,53,30,.9),(0,61,36,.98)],bronze)


def blossoms():
    rng.seed(78)
    layer(0,'flowers')
    # Foreground flower head sits in front of the near jamb. The other
    # clusters grow from the footings, partially enclosing the stem.
    for u,v,size,aspect,z in [(179,313,10.52,.94,1),(265,304,9.6,.55,-59),
                              (417,290,9.35,.81,-55),(421,315,6.4,.92,-36),
                              (574,319,8.7,.88,4),(2,341,5.2,1,262),
                              (271,165,5.9,.72,-61),(285,159,6.7,.86,-59)]:
        x = 320+(u-320)*(1-z/FOCAL)
        y = 180+(v-180)*(1-z/FOCAL)
        if v > 200 and z < 100:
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
                tone = rand(.86,1.07)*(.62 if v<200 else .61 if u>500 or u<10 else 1.05 if u==179 else .83)
                rows = []
                for r,w,k in [(.09,.04,.68),(.38,.11,.84),(.68,.121,.99),
                              (.88,.116,1.03),(.97,.078,.87),(1,.029,.54)]:
                    row = []
                    for f in (-1,0,1):
                        dx = length*(r*cos(a)-w*f*sin(a))
                        dy = length*(r*sin(a)+w*f*cos(a))
                        turn = -.26 if u in (179,265) else .34
                        p = (x+dx*aspect+turn*dy,y+dy-.45*turn*dx,
                             z+size*(depth+.061*f*f+.081*sin(4*r))+.21*dy+turn*dx)
                        c = tint((200,132,143),tone*k*(.78 if f else 1.07)*(1+.11*cos(a)-.09*sin(a)))
                        row.append((p,(.5+.05*f,r*.2),c))
                    rows.append(row)
                grid(rows)
        oval((x,y,z+.16*size),(size*.30*aspect,size*.30,size*.14),tint((191,141,68),.62 if v<200 else .95))
    layer(0,'petals')
    # Cupped petals and much smaller suspended dust share a draw call.
    # UV.x stores the radial mask. Use the upper range for the motes.
    for i in range(409):
        dust = i>=153
        x,y = rand(-22,658),rand(-10,349)
        z = rand(-212,109) if dust or i%9 else rand(150,279)
        a = rand(-pi,pi)
        if dust:
            size,aspect = rand(.82,1.65),rand(.74,1)
            color = tint((255,215,164),rand(.85,1))
        else:
            size = rand(1.65,3.58) if z<110 else rand(3.1,5.6)
            aspect = rand(.54,.89)
            color = tint((249,178,191),rand(.67,1.04))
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
    # Lathed drum, turned lip and rounded cap.
    y = 311
    rows = []
    for radius,z,tone in [(0,-16,.42),(18,-16,.41),(21,-14,.67),(21,-10,.94),
                          (20,-9,.38),(20,-4,.45),(21,-3,.82),(21,1,.66),
                          (20,2,.31),(20,7,.56),(21,8,.79),(21,11,.74),
                          (20.1,13,1.08),(19.35,12,.51),(18.9,11,.63),
                          (18.5,12.5,1.08),(17.7,12,.91),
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
            color = tint((73,49,37),finish*(1-.09*sin(a)))
            row.append(((301+dx,y+dy,z_face-9), (.5+dx/44,.5+dy/44),color))
        rows.append(row)
    grid(rows)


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
            simplify.ratio = min(1, 34900 / len(points))
            bpy.ops.object.modifier_apply(modifier=simplify.name)
            # Small trapped air pockets can collapse to loose faces during
            # simplification. Retain the two complete connected carvings.
            obj.data.validate()
            carved = bmesh.new()
            carved.from_mesh(obj.data)
            bmesh.ops.triangulate(carved, faces=[f for f in carved.faces if len(f.verts) > 3])
            while True:
                spurs = [v for v in carved.verts if len(v.link_faces) < 2]
                if not spurs:
                    break
                bmesh.ops.delete(carved, geom=spurs, context='VERTS')
            unseen = set(carved.verts)
            shells = []
            while unseen:
                shell = [unseen.pop()]
                for v in shell:
                    for edge in v.link_edges:
                        other = edge.other_vert(v)
                        if other in unseen:
                            unseen.remove(other)
                            shell.append(other)
                shells.append(shell)
            shells.sort(key=len, reverse=True)
            assert len(shells) >= 2 and len(shells[1]) > 10000
            loose = [v for shell in shells[2:] for v in shell]
            if loose:
                bmesh.ops.delete(carved, geom=loose, context='VERTS')
            # At a thin undercut the decimator can collapse a bridge to
            # a single edge. Re-triangulate only the affected vertex fans.
            pinches = [v for v in carved.verts if not v.is_manifold]
            if pinches:
                print('Rebuilding',len(pinches),'pinched fans')
                bmesh.ops.delete(carved,geom=pinches,context='VERTS')
                border = [e for e in carved.edges if e.is_boundary]
                bmesh.ops.holes_fill(carved,edges=border,sides=0)
                bmesh.ops.triangulate(carved,faces=[f for f in carved.faces if len(f.verts)>3])
            assert all(e.is_manifold for e in carved.edges), "Open lion carving"
            carved.to_mesh(obj.data)
            carved.free()
            obj.data.validate()
            obj.data.update()
        if name == 'guards':
            # Instance the same mesh across the stair axis, including bevels,
            # AO and the UV map. The columns are closer than the lions.
            twin = bpy.data.objects.new(name+'_east', obj.data)
            twin.scale.x = -1
            gap, depth = 9,157
            twin.location.x = (14+gap*(1+depth/FOCAL))/H
            bpy.context.collection.objects.link(twin)
    bpy.ops.export_scene.gltf(filepath=str(OUT/'lion_temple.glb'),export_format='GLB',
        export_normals=True,export_materials='NONE',export_vertex_color='ACTIVE',export_animations=False,
        export_cameras=False,export_lights=False,export_yup=True)
    assert (OUT/'lion_temple.glb').stat().st_size <= 5_800_000, "Lion Temple GLB budget"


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
parapet_returns()
export()
