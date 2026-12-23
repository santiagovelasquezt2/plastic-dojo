"""Build the black jacket selector fighter. Run in Blender 4.3 with Pillow.

Coordinates are in the left selector panel's 335-pixel ruler, centred at
x=160. y goes down, depth goes towards the viewer. No reference image I/O.
"""
import math
from math import sin, cos, pi, exp
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector
from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[2] / 'assets/characters'
TEX = OUT / 'textures'
TEX.mkdir(parents=True, exist_ok=True)
SCALE = 1.70 / 335
bpy.ops.wm.read_factory_settings(use_empty=True)


def paint():
    # Longitude about the back seam, height in selector pixels. Blend warm
    # translucent paint over the sculpt, including the dark line under each lid.
    w, h = 2048, 1024
    angle = np.linspace(-pi, pi, w, dtype=np.float32)[None, :]
    x = np.abs(np.sin(angle)) * 28
    y = np.linspace(85, 157, h, dtype=np.float32)[:, None]
    front = np.clip(np.cos(angle) * 4, 0, 1)
    rng = np.random.default_rng(453)
    rgb = np.full((h, w, 3), [185, 115, 76], np.float32)

    def tint(color, amount):
        rgb[:] += (color - rgb) * (front * amount)[:, :, None]

    def spot(cx, cy, a, b):
        return np.exp(-((x-cx)/a)**2 - ((y-cy)/b)**2)

    tint([76, 34, 24], .73*spot(11, 118, 22, 8))
    tint([185, 77, 53], .42*spot(20, 130, 8, 6))
    tint([245, 172, 111], .33*spot(12, 126, 9, 2))
    tint([110, 42, 22], .4*spot(6, 133, 2, 4))
    tint([246, 173, 115], .38*spot(0, 129, 2, 7))
    tint([101, 45, 30], .46*spot(0, 147, 7, 2))
    tint([95, 50, 36], .4*spot(12, 145, 16, 6))
    tint([35, 15, 12], .94*spot(0, 155, 9, 3))
    rgb += rng.normal(0, 1.4, (h, w, 1))
    img = Image.fromarray(rgb.clip(0, 255).astype('uint8'))
    d = ImageDraw.Draw(img)

    for side in (-1, 1):
        def uv(a, b):
            return (round(w*(.5 + side*math.asin(a/28)/(2*pi))), round((b-85)*h/72))

        def patch(color, *points):
            d.polygon([uv(*p) for p in points], fill=color)

        def dot(cx, cy, rx, ry, color):
            patch(color, *((cx+rx*cos(i*pi/18), cy+ry*sin(i*pi/18)) for i in range(36)))

        patch('#6e3828', (4,122), (10,119), (16,118), (21,120), (15,124), (8,124))
        patch('#b48a65', (6.6,122.6), (10,120.4), (16,119.7), (17.5,120),
              (15,122.4), (11,123.1))
        dot(12, 121.2, 2.08, 1.68, '#532817')
        dot(12, 121.3, 1.5, 1.55, '#1d0e0b')
        dot(11.25,120.8, .48, .44, '#ffedcf')
        patch('#2b120c', (4.7,122.4), (9,119.9), (16,118.65), (22,118.9),
              (18,120.25), (14,120.24), (10,121.1))
        patch('#6c3524', (6,124.5), (14,124.1), (20,122), (15,124.6), (10,125.1))
        patch('#361b14', (1.9,117), (7,115.65), (17,111.8), (22,112),
              (25,114.4), (20,113.9), (14,115.6), (6,118.9), (3.5,118.7))
        for i in range(9):
            a = 3+i*1.85
            b = 117-(a-3)*.29
            patch('#23100a', (a,b+.48), (a-.45,b-.91), (a+2,b+.1))
        dot(5.15,133.6,1.54,.62,'#512213')
        patch('#803f2f', (0,139.2), (3.5,139), (8,140), (11.4,143),
              (6,143.4), (0,143.8))
        patch('#be7553', (0,141.5), (7,142), (8,142.9), (3,144.8), (0,144.5))
        patch('#421b12', (0,141), (4,140.6), (9.1,141.4), (11.4,143.6),
              (6,142.1), (0,141.95))
        patch('#632f1e', (0,137.9), (4.5,137.2), (9,138), (12.3,139.7),
              (13.9,144.3), (10.8,140.9), (4,138.6), (0,139.2))
        for i in range(45):
            a = rng.uniform(.35,11)
            b = 137.8 + .025*a*a + rng.uniform(-.65,.68)
            d.line([uv(a,b),uv(a+.65,b+.91)], fill='#36160f',width=1)
        patch('#29120d', (0,152.8), (2,153.6), (12,152.1), (6,156), (0,157))
    img.filter(ImageFilter.GaussianBlur(.83)).save(TEX / 'face.png')

    # Micrograin only in roughness. The capture shows smooth molded cloth.
    n = 512
    v, u = np.indices((n,n))
    grain = rng.normal(127, 8, (n,n))
    grain += 4*np.sin(u*pi/2)*np.cos(v*pi/2)
    rough = Image.fromarray(grain.clip(0,255).astype('uint8'))
    pen = ImageDraw.Draw(rough)
    for i in range(145):
        a,b = rng.integers(0,n,2)
        pen.line((a,b,a+rng.integers(-12,13),b+rng.integers(-4,5)), fill=161)
    rough.save(TEX / 'grain.png')


paint()


def material(name, color, roughness):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Roughness'].default_value = roughness
    if color.startswith('#'):
        rgb = [int(color[i:i+2],16)/255 for i in (1,3,5)]
        shader.inputs['Base Color'].default_value = [((c+.055)/1.055)**2.4 for c in rgb]+[1]
    else:
        tex = mat.node_tree.nodes.new('ShaderNodeTexImage')
        tex.image = bpy.data.images.load(str(TEX/color))
        mat.node_tree.links.new(tex.outputs[0],shader.inputs['Base Color'])
    return mat


face = material('Expression', 'face.png', .46)
skin = material('Amber', '#bb7747', .325)
skin_shadow = material('EarShadow', '#87472f', .44)
raven = material('Hair', '#110d0e', .325)
lock = material('HairHigh', '#1a1516', .33)
coat = material('Lacquer', '#130e0f', .315)
cloth = material('Trousers', '#110e0e', .30)
edge = material('Piping', '#766866', .345)
ink = material('Recess', '#0d0808', .48)
cream = material('Linen', '#ead4bd', .385)
trim = material('Fold', '#bb9d88', .41)
sash = material('Band', '#47332a', .355)
shoe = material('Shoe', '#503721', .38)
sole = material('Sole', '#271b14', .40)


def xyz(p):
    return Vector((p[0], -p[2], 420-p[1])) * SCALE


centers = {None: Vector()}


def part(name, parent, p):
    node = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(node)
    node.parent = parent
    centers[node] = xyz(p)
    node.location = centers[node]-centers[parent]
    return node


def grid(parent, name, mat, rows, closed=True, reverse=False, uv_y=None):
    """Shared ring topology with a per-loop UV split. Caps use planar UVs."""
    n, m = len(rows[0]), len(rows)
    verts = [xyz(p)-centers[parent] for row in rows for p in row]
    faces, maps = [], []
    width = n if closed else n-1
    vs = uv_y if uv_y is not None else [i/(m-1) for i in range(m)]
    for j in range(m-1):
        for i in range(width):
            a, b = j*n+i, j*n+(i+1)%n
            faces.append([a,a+n,b+n,b])
            maps.append([(i/width,1-vs[j]),(i/width,1-vs[j+1]),
                         ((i+1)/width,1-vs[j+1]),((i+1)/width,1-vs[j])])
    if closed:
        for j in (0,m-1):
            order = range(n) if j == 0 else reversed(range(n))
            faces.append([n*j+i for i in order])
            maps.append([(.5+.48*sin(2*pi*k/n),.5+.48*cos(2*pi*k/n)) for k in faces[-1]])
    if reverse:
        faces = [f[::-1] for f in faces]
        maps = [uv[::-1] for uv in maps]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.materials.append(mat)
    uv = mesh.uv_layers.new()
    uv.data.foreach_set('uv', np.array([p for row in maps for p in row],np.float32).ravel())
    for f in mesh.polygons:
        f.use_smooth = len(f.vertices) == 4
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(ob)
    ob.parent = parent
    return ob


def spline(keys, steps):
    pts = [np.asarray(k, dtype=float) for k in keys]
    out = []
    for i,(a,b) in enumerate(zip(pts,pts[1:])):
        da = (b-pts[max(0,i-1)])*.5
        db = (pts[min(i+2,len(pts)-1)]-a)*.5
        for k in range(steps):
            t = k/steps
            out.append(a+(b-a)*t*t*(3-2*t)+t*(1-t)*(da*(1-t)-db*t))
    return out+[pts[-1]]


def loft(parent,name,mat,keys,steps=3,n=32,warp=None):
    # Each section is (height, lateral radius, depth radius, x, depth).
    rows = []
    for y,rx,rz,cx,cz in spline([(*p,*([0]*(5-len(p)))) for p in keys],steps):
        row = []
        for i in range(n):
            a = (i*2/n-1)*pi
            x,z = rx*sin(a),rz*cos(a)
            p = (x,y,z) if warp is None else warp(x,y,z,a)
            row.append((cx+p[0],p[1],cz+p[2]))
        rows.append(row)
    return grid(parent,name,mat,rows)


def ball(parent,name,mat,p,r,n=24):
    x,y,z = p
    a,b,c = r if isinstance(r,tuple) else (r,r,r)
    return loft(parent,name,mat,[(y+b*sin(t),a*cos(t),c*cos(t),x,z)
                for t in np.linspace(-1.55,1.55,n//2+1)],1,n)


def joint(driver, name, mat, radius, opening, wall, side='', axis=(0,1,0)):
    """Seat a ball on the moving pivot, its recessed cup on the parent.

    Inferred internal construction. Leave a quarter selector pixel between
    the nominal surfaces. The socket turns back on itself at a bevelled lip.
    """
    center = centers[driver] / SCALE
    pivot = Vector((center.x, 420-center.z, -center.y))
    ball(driver, name+'Ball'+side, mat, pivot, radius)
    radii = Vector(radius if isinstance(radius, tuple) else (radius,)*3)
    t = Vector(axis).normalized()
    u = t.orthogonal().normalized()
    v = t.cross(u)
    rim = math.radians(opening)
    profile = [(a, wall) for a in np.linspace(.025,rim-.035,7)]
    profile += [(rim,wall-.21),(rim,.46)]
    profile += [(a,.25) for a in np.linspace(rim-.035,.025,7)]
    rows = []
    for a,offset in profile:
        row = []
        for i in range(24):
            b = i*pi/12
            radial = u*cos(b) + v*sin(b)
            unit = radial*sin(a) - t*cos(a)
            row.append(pivot + radii*unit + unit*offset)
        rows.append(row)
    grid(driver.parent, name+'Socket'+side, ink, rows)


def sweep(parent,name,mat,keys,axis=(1,0,0),steps=4,n=12,flute=0):
    # Transport a section frame along a curved lock, finger or welt.
    pts = spline([(*p,p[3]) if len(p)==4 else p for p in keys],steps)
    rows = []
    u = Vector(axis)
    for j,(x,y,z,w,h) in enumerate(pts):
        t = Vector((pts[min(j+1,len(pts)-1)]-pts[max(0,j-1)])[:3]).normalized()
        if abs(u.dot(t))>.99:
            u = t.orthogonal()
        v = t.cross(u).normalized()
        u = v.cross(t).normalized()
        row = []
        for i in range(n):
            a = 2*pi*i/n
            r = 1 + flute*cos(7*a+.17*j)
            row.append(Vector((x,y,z))+r*(u*float(w*cos(a))+v*float(h*sin(a))))
        rows.append(row)
    # The coordinate transform has negative determinant.
    return grid(parent,name,mat,rows)


pelvis = part('Pelvis',None,(0,253,0))
torso = part('Torso',pelvis,(0,230,0))
head = part('Head',torso,(0,157,0))


def sculpt_head():
    profile = [(85,1,1,0),(87,13,14,0),(94,22,22,0),(102,27.2,26,-1),
               (111,28.6,27,-1),(120,28,26.5,0),(126,27,25.4,.8),
               (132,25,23,1),(140,20,20,3),(147,17.6,16,6),
               (153,12.9,10,10),(156,6,6,13),(157,1,1,14)]
    rows,vs = [],[]
    for y,rx,rz,cz in spline(profile,6):
        row = []
        for i in range(128):
            a = (i/64-1)*pi
            x = rx*sin(a)
            z = cz + rz*cos(a)
            if cos(a)>0:
                q = abs(28*sin(a))

                def g(u,v,b,c):
                    return exp(-((q-u)/b)**2-((y-v)/c)**2)

                # Brow ridge, orbit, lower lid, cheek, bridge and alae.
                z += (cos(a)**.6)*(4.0*g(15,116-.29*(q-6),14,3.1)
                      - 2.4*g(13,121,9,3.6) + 1.25*g(12,121.5,6,1.55)
                      + 2.15*g(13,125-.15*(q-8),9,1.28) + 3.3*g(18,129,9,5)
                      + 4.3*g(0,125,3.65,8)+5.4*g(0,131.5,5.1,2.9)
                      + 4.09*g(5.9,132,2.7,2.4)-1.75*g(4.5,134,1.55,1)
                      + 2.6*g(0,140,15,5) - 1.1*g(10+.42*(y-137),138,1.5,4)
                      + 1.4*g(3,139.8,6,1.25) + 1.95*g(0,143.3,8.2,1.53)
                      - .9*g(2,141.3+.008*q*q,10,.61) + 2.85*g(0,150,12,4.2))
            row.append((x,y,z))
        rows.append(row)
        vs.append((y-85)/72)
    grid(head,'PaintedFace',face,rows,uv_y=vs)
    for s in (-1,1):
        ball(head,'Ear',skin,(28*s,126,0),(5.25,8,4))
        ball(head,'Concha',skin_shadow,(29*s,125,2.35),(3.2,5.5,2))
        sweep(head,'Helix',skin,[(28*s,122,4,1),(31*s,122,4,1.2),
              (31*s,126,4,1),(29*s,130,4,.55)])
    joint(head,'Neck',skin,(13,12,13),85,1.1,axis=(0,-1,0))
    loft(torso,'NeckStem',skin,[(159,14,14),(160,14,14),
          (165,15,15),(171,20,17)],1)


sculpt_head()


def hair():
    def hairline(x,y,z,a):
        return x*1.045,y+max(0,y-90)*(.94-1.08*cos(a)),z
    loft(head,'Crown',raven,[(77,3,4,-2,-4),(79,17,19,0,-4),(85,28,27,0,-4),
        (94,34,32,-1,-5),(103,35,33,-1,-5),(110,34,31,0,-5),
        (114,31,29,0,-5)],5,64,hairline)
    # The parting is well off centre. The swept ridge rises above it.
    locks = [
        [(-17,86,14,2,3),(-11,77,10,6,6),(3,76,5,6,7),(22,85,6,7,9),
         (34,100,5,5,6),(42,107,2,.2,.2)],
        [(-14,81,8,1),(-7,73,2,3,4),(7,72,-1,1.8,3),(19,75,-3,.1)],
        [(-18,88,15,2),(-12,87,24,8,6),(-6,99,29,8,4),
         (5,112,31,4.75,2.9),(14,121,30,.15)],
        [(-15,86,18,1),(-6,83,22,6,6),(5,94,29,10,4.5),(13,106,28,7,3.3),
         (21,118,24,.2)],
        [(-10,82,12,2),(3,83,20,9,6),(17,94,24,10,6),
         (28,108,19,6,4),(36,121,10,.12)],
        [(-8,79,10,2),(7,80,16,7,5),(23,90,19,7,6),(31,103,15,6,5),
         (40,118,12,.12)],
        [(-16,88,20,1),(-17,96,25,4,3),(-13,105,27,3,2),(-6,112,29,.15)],
        [(-15,86,18,1),(-22,94,22,6,6),(-24,109,22,5,5),(-20,126,20,.18)],
        [(-16,85,15,2),(-27,90,15,7,8),(-32,103,11,8,7),
         (-31,118,10,6,6),(-25,137,13,.1)],
        [(-21,92,20,1),(-28,102,19,4,5),(-27,116,18,3,4),(-22,132,18,.1)],
        [(22,89,11,1),(29,105,13,6,6),(30,121,10,5,5),(21,153,9,.13)],
        [(29,100,9,2),(34,111,3,4,5),(32,128,2,3,4),(23,161,2,.15)]]
    for i,points in enumerate(locks):
        sweep(head,'Fringe',lock if i in (0,2,4,8) else raven,points,
              axis=(0,1,0) if i<2 else (1,0,0),steps=5,n=42,flute=.054)
    # Fine descending tips break up the broader overlapping sweeps.
    for path in [
        [(-14,93,26,1),(-9,104,30,2.8),(-1,113,31,1.8),(8,119,31,.08)],
        [(-12,88,23,1),(-5,101,30,3),(5,111,33,2),(9,121,31,.09)],
        [(4,90,27,1),(9,102,30,3),(15,114,29,1.5),(18,117,28,.12)],
        [(12,90,23,1),(19,101,25,3.4),(23,111,23,2),(29,118,19,.14)],
        [(-25,96,16,1),(-29,109,18,2),(-30,121,14,1.4),(-24,142,13,.06)],
        [(31,109,12,1),(32,122,10,2),(28,139,8,1.5),(24,153,6,.1)]]:
        sweep(head,'Flyaway',raven,path)
    for s in (-1,1):
        for i in range(5):
            x = (33-i*2)*s
            z = -6-i*5
            sweep(head,'Nape',raven,[(x*.9,98,z,3),(x,114,z,5,7),
                  (x*.96,133,z,5,6),(x*.91,149+i*2,z-4,.1)],n=16)
    sweep(head,'Tail',raven,[(0,118,-26,12,8),(0,142,-25,11,9),
          (5,159,-24,8,7),(22,166,-28,4,5),(30,172,-29,.22)],n=22,flute=.05)


hair()


def jacket():
    # The waist ball is flattened, with only its equatorial band exposed.
    joint(torso,'Waist',sash,(24.5,15,18),82,1.6,axis=(0,-1,0))
    loft(torso,'Insert',cream,[(164,14,13),(172,23,19),(186,30,22,0,1),
         (199,28,22,0,1),(206,26,19),(210,26,20),(214,25,19),
         (221,24,18),(227,25,19),(230,24,18),(230.5,19,15)],3)
    loft(torso,'Belt',sash,[(213,24,18),(214,26,19.8),(218,26,19.8),
                           (219,25,18.8)],2)
    for i in range(6):
        ball(torso,'ShirtButton',cream,(1,175+3.8*i,20.2+3.10*sin(.42+i*.42)),
             (.88,1.1,.69),12)
    # The two front edges diverge above the throat and below the fasteners.
    # Rows: height, half span, depth, angle from centre, centre offset.
    profile = [(149,20,20,.43,-1),(150,20,20,.43,-1),(157,19,19,.38,0),
        (163,21,20,.37,0),(168,32,22,.283,0),(173,38,23,.232,0),
        (182,37,25,.243,0),(192,36,26,.255,0),(200,33,24,.324,0),
        (208,31,22,.38,0),(217,30,21,.46,0),(225,30,20,.55,0),
        (233,31,21,.64,0),(242,33,23,.739,0),(243,32.8,22.9,.75,0)]
    rows = []
    for y,w,d,opening,dz in spline(profile,3):
        row = []
        for i in range(65):
            a = opening+(2*pi-2*opening)*i/64
            fold = (1.4*sin(a*8+.08*y)*exp(-((y-176)/9)**2)
                    + .58*sin(a*9-.071*y)*exp(-((y-229)/20)**2))
            row.append(((w+fold)*sin(a), y, (d+fold)*cos(a)+dz))
        rows.append(row)
    # From the right lapel, around the back and up the opposite edge.
    shell = grid(torso,'SplitCollar',coat,rows,False)
    solid = shell.modifiers.new('Turned lining','SOLIDIFY')
    solid.thickness = SCALE*1.25
    for i in (0,-1):
        path = [(*r[i],.72) for r in rows]
        sweep(torso,'LapelBinding',edge,path,steps=1,n=8)
        for y in (205,219):
            x,_,z = min(path,key=lambda p:abs(p[1]-y))[:3]
            s = 1 if x>0 else -1
            sweep(torso,'Frog',edge,[(x-2*s,y,z+.5,.6),(x,y,z+.9,1.22),
                (x+4*s,y-.2,z-1,.7),(x+6*s,y-.4,z-2,.28)],axis=(0,1,0))
            ball(torso,'Toggle',trim,(x-s,y,z+.85),(1.25,1.45,1),12)
    for row in (rows[0],rows[-1]):
        sweep(torso,'HemBinding',edge,[(*p,.49) for p in row],axis=(0,1,0),steps=1,n=8)

    # Brush strokes on the viewer's left lapel, U 43.8.
    for stroke in [[(4,0),(3,3),(0,6)],[(2,4),(6,2),(8,3),(4,8)],
                   [(4,4),(6,6)],[(1,8),(5,6),(7,7),(1,11)],[(3,10),(8,11)],
                   [(5,9),(4,13),(0,17)],[(2,12),(6,14),(10,17)]]:
        path = []
        for i,(u,v) in enumerate(stroke):
            row = min(rows,key=lambda r:abs(r[0][1]-175-v))
            x = u-23
            left,right = sorted((p for p in row if p[2]>0),key=lambda p:abs(x-p[0]))[:2]
            z = left[2]+(x-left[0])*(right[2]-left[2])/(right[0]-left[0])
            path.append((x,171+v,z+.15,.94 if i<len(stroke)-1 else .47))
        sweep(torso,'Brush',cream,path,axis=(0,0,1),steps=4,n=8)


jacket()


def make_fist(hand,s):
    x = 58*s

    def curve(label,points):
        sweep(hand,label,skin,[(x+s*u,y,z,r) for u,y,z,r in points],axis=(1,0,0))

    loft(hand,'Palm',skin,[(260,5,6,x),(266,8,8,x),(274,11,10,x+s,1),
        (285,16,13,x+2*s,2),(294,15,11,x+2*s,1),(298,10,8,x+s)],4)
    ball(hand,'GripShadow',skin_shadow,(x-10*s,294,7),(4,4.8,5.7))
    for j in range(4):
        u = -9+j*7.1
        b = 302-(j-1)**2*.84
        r = 4.45-.21*j
        curve('Finger',[(u*.82,282,-4,3.1),(u,290,-8,r),(u,b-3,-10,r+.4),
             (u,b,-4,r+.4),(u,b-.6,5,r),(u-1,b-3,9,r-.2),
             (u-1.8,b-6,9,r-.63),(u-1.9,b-7,7,1.8)])
    curve('Thumb',[(-3,273,3,5),(-9,280,7,6.9),(-14,286,10,6),
          (-14,290,15,5.4),(-11,293,16,4.45),(-9,294,15,2)])
    ball(hand,'Thenar',skin,(x-6*s,284,8),(7,7,5.2))


def arm(s,side):
    upper = part('UpperArm'+side,torso,(44*s,185,0))
    lower = part('LowerArm'+side,upper,(50*s,222,0))
    hand = part('Hand'+side,lower,(58*s,258,0))
    joint(upper,'Shoulder',coat,10,67,2.1,side,(s,0,0))
    loft(upper,'SleeveCap',coat,[(183,9.7,9.7,44*s),(189,10,10,44*s),
        (196,10,10,45*s),(201,11.2,11.2,46*s),(202,10.5,11,46*s),
        (202,7.7,8,46*s)],2,warp=lambda x,y,z,a:(x,y-.128*s*x,z))
    loft(upper,'CapCut',ink,[(201,9,9,46*s),(203.5,9,9,46*s)],1)
    loft(upper,'UpperSleeve',coat,[(203,8,8,46*s),(204,10,10,47*s),
        (216,10.8,10.8,49*s),(220,11.2,11,50*s),(220.5,8.9,9,50*s),
        (218,8,8,50*s)],1)
    joint(lower,'Elbow',ink,8.55,83,1.25,side,(6*s,37,0))
    loft(lower,'BellSleeve',coat,[(226,8,8,51*s),(223,9,9,51*s),
        (223,11.5,11.5,51*s),(226,12.5,12.5,52*s),(239,15.5,15.5,55*s),
        (248,18.7,18.7,57*s),(249.6,18.8,18.8,57*s),(250,14.8,14.8,57*s)],
        2,warp=lambda x,y,z,a:(x,y-.174*s*x,z))
    loft(lower,'CuffLining',cream,[(248,15,15,57*s),(253,15.2,15.2,57*s),
        (254.4,14,14,57*s),(254.4,10,10,57*s),(251,9,9,57*s)],1,
        warp=lambda x,y,z,a:(x,y-.174*s*x,z))
    joint(hand,'Wrist',skin,8.25,66,2.4,side,(8*s,36,0))
    make_fist(hand,s)
    # The selector shows the index side of the curled hand, thumbs inward.
    # Bake the handedness into the vertices so the driver stays right-handed.
    for piece in hand.children:
        if piece.name.startswith('WristBall'):
            continue
        piece.data.transform(Matrix.Rotation(1.62*s, 4, 'Z') @
                             Matrix.Diagonal((1, -1.065, 1, 1)))
        piece.data.flip_normals()


loft(pelvis,'Yoke',cloth,[(233,24,18),(236,27,20),(245,29,21),
     (255,31,22),(265,25,17),(269,14,13),(270,6,8)],3)
loft(pelvis,'Waistband',coat,[(233,26,20),(234,27,20),(238,27,20),
     (240,27.5,21),(242,27,20)],2)


def leg(s,side):
    thigh = part('Thigh'+side,pelvis,(16*s,253,0))
    shin = part('Shin'+side,thigh,(21*s,313,0))
    foot = part('Foot'+side,shin,(26*s,383,0))
    joint(thigh,'Hip',cloth,14.8,80,1.1,side)
    joint(shin,'Knee',cloth,14.65,84,.95,side,(5*s,60,0))

    def crease(x,y,z,a):
        d = y - 262 - .38*s*x
        e = y - 297 + .78*s*x
        f = (1.1*exp(-((d-3)/3)**2)-.83*exp(-(d/3)**2)
             + 1.00*exp(-(e/4)**2)-.78*exp(-((e-4)/3.5)**2))
        f = f*max(0,cos(a))+.55*sin(6*a+y*.056*s)
        return x+f*sin(a),y,z+f*cos(a)

    loft(thigh,'Breeches',cloth,[(247,10,15,15*s),(254,15,20,16*s),
         (265,16.5,20,17*s),(278,16,19,18*s),(294,14.6,17,20*s),
         (307,14.5,16,21*s),(312,14.7,15.4,21*s),(313,13,14,21*s)],4,32,crease)
    loft(shin,'Flare',cloth,[(313,13.2,14,21*s),(314,14.7,15.5,21*s),
         (323,15.3,17,22*s),(337,18,19,23*s),(353,22,22,25*s),
         (359,23,23,25*s),(361,21,22,25*s),(361,17,18,25*s)],3,32,crease)
    loft(shin,'TrouserLining',cream,[(359,18,19,25*s),(365,18,18,25*s),
         (368,16,16,25*s),(368,10,10,25*s),(365,9,9,25*s)],1)
    loft(shin,'AnkleStem',shoe,[(366,10,10,25*s),(372,8,8,26*s),
         (374,7,7,26*s),(375,5,5,26*s),(376,4,4,26*s)],2)
    joint(foot,'Ankle',skin,7.45,44,1.2,side,(5*s,70,0))

    def turnout(x,y,z,a):
        return x+.22*s*z,y,z
    loft(foot,'Instep',skin,[(386,6,7,26*s),(391,8,11,26*s),
         (399,10,19,26*s,6),(408,13,24,28*s,11)],3,32,turnout)
    loft(foot,'Slipper',shoe,[(390,9,12,26*s,0),(392,10.5,14.5,26*s,1),
         (397,13,23,27*s,6),(401,15,28,28*s,11),(407,17,32,29*s,14),
         (412,18,33,29*s,15),(416,17.5,33,29*s,15)],3,40,turnout)
    loft(foot,'Outsole',sole,[(415,17,32,29*s,15),(416,18,33,29*s,15),
         (419,17.65,32.6,29*s,15),(420,16,31,29*s,15)],2,40,turnout)


for sign, label in [(1,'L'),(-1,'R')]:
    arm(sign,label)
    leg(sign,label)

# Batch repeated details of one finish under their rigid driver.
for node in centers:
    if node is None:
        continue
    groups = {}
    for obj in node.children:
        if (obj.type == 'MESH' and not obj.modifiers and
                not any(k in obj.name for k in ('Ball', 'Socket', 'PaintedFace'))):
            groups.setdefault(obj.active_material, []).append(obj)
    for group in groups.values():
        if len(group) > 1:
            bpy.ops.object.select_all(action='DESELECT')
            for obj in group:
                obj.select_set(True)
            bpy.context.view_layer.objects.active = max(group,key=lambda ob:len(ob.data.vertices))
            bpy.ops.object.join()

bpy.ops.export_scene.gltf(filepath=str(OUT/'fighter_p1.glb'), export_format='GLB',
    export_apply=True, export_yup=True, export_animations=False, export_cameras=False,
    export_lights=False, export_tangents=False, export_texcoords=True)
