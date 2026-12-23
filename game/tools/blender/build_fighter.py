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
    rgb = np.full((h, w, 3), [122, 74, 53], np.float32)

    def tint(color, amount):
        rgb[:] += (color - rgb) * (front * amount)[:, :, None]

    def spot(cx, cy, a, b):
        return np.exp(-((x-cx)/a)**2 - ((y-cy)/b)**2)

    tint([48, 23, 15], .78*spot(11, 118, 22, 8))
    tint([149, 71, 47], .38*spot(20, 130, 8, 6))
    tint([180, 111, 70], .28*spot(12, 126, 9, 2))
    tint([79, 34, 20], .42*spot(7, 133, 2, 4))
    tint([184, 114, 69], .32*spot(0, 129, 3, 7))
    tint([63, 30, 19], .48*spot(3, 138, 9, 1.4))
    tint([57, 25, 16], .54*spot(10+.42*(y-137), 139, 1.7, 4.8))
    tint([72, 37, 24], .53*spot(0, 146, 8, 2))
    tint([169, 99, 60], .27*spot(0, 150, 7, 2))
    tint([85, 42, 30], .34*spot(12, 145, 16, 6))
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

        # One narrow visible strip under each heavy lid.
        patch('#462317', (5,122), (10,119), (16,118), (21,120), (15,124), (8,124))
        patch('#987051', (7.5,122), (11,120.8), (16,120.4), (15,121.9), (11,122.5))
        dot(12,121.5,1.5,1.12,'#1d0e0b')
        dot(11.6,121.5,.29,.25,'#d2a57b')
        patch('#210f0a', (6,122), (10,120.1), (16,119), (19.5,119.6),
              (16,120.6), (11,121.3))
        patch('#552918', (7,124), (14,123.6), (19,122), (15,124.1), (10,124.5))
        patch('#26130d', (2,116.7), (8,115.9), (17,114.5), (22,115),
              (24,116.4), (18,116), (12,117), (5,118.6), (3,118.3))
        for i in range(9):
            a = 3+i*1.85
            b = 117-(a-3)*.14
            patch('#23100a', (a,b+.48), (a-.45,b-.91), (a+2,b+.1))
        dot(6,133.6,1.68,.61,'#35190e')
        # Closed lips with a shallow crease and no pale oral highlight.
        patch('#633020', (0,139.8), (4,139.4), (8,140), (10,142), (0,142.3))
        patch('#8f5035', (0,141.7), (8,142), (5,144.1), (0,144.2))
        patch('#361711', (0,141), (5,140.9), (9,141.3), (10,142.3),
              (6,141.95), (0,142))
        patch('#29120d', (0,152.8), (2,153.6), (12,152.1), (6,156), (0,157))
    img.filter(ImageFilter.GaussianBlur(.83)).save(TEX / 'face.png')

    # Micrograin only in roughness. The capture shows smooth molded cloth.
    n = 512
    grain = rng.normal(127, 5, (n,n))
    rough = Image.fromarray(grain.clip(0,255).astype('uint8'))
    rough.save(TEX / 'grain.png')


paint()


def material(name, color, roughness):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Roughness'].default_value = roughness
    if color.startswith('#'):
        rgb = [int(color[i:i+2],16)/255 for i in (1,3,5)]
        linear = [c/12.92 if c <= .04045 else ((c+.055)/1.055)**2.4 for c in rgb]
        shader.inputs['Base Color'].default_value = linear+[1]
    else:
        tex = mat.node_tree.nodes.new('ShaderNodeTexImage')
        tex.image = bpy.data.images.load(str(TEX/color))
        mat.node_tree.links.new(tex.outputs[0],shader.inputs['Base Color'])
    return mat


face = material('Expression', 'face.png', .64)
skin = material('Vinyl', '#7a4a35', .62)
skin_shadow = material('SkinShadow', '#512c20', .66)
mitt = material('Mitt', '#d9c3a0', .61)
raven = material('Hair', '#170e09', .75)
lock = material('HairHigh', '#20150e', .72)
coat = material('Jacket', '#120b09', .415)
cloth = material('Trousers', '#130d0b', .425)
hinge = material('Joint', '#110b09', .50)
edge = material('Piping', '#efe5d7', .48)
ink = material('Recess', '#0d0808', .65)
cream = material('Linen', '#c8b8aa', .52)
trim = material('Fold', '#998981', .51)
sash = material('Band', '#3b302b', .445)
shoe = material('Shoe', '#3a2e26', .66)
sole = material('Sole', '#251c17', .69)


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


# Extend both links by 8% above the fixed ankle plane. The top of the
# thigh nests behind the waist band, with the knee slightly inboard.
HIP = 383 - 130*1.08
KNEE = 383 - 70*1.08
pelvis = part('Pelvis',None,(0,HIP,0))
torso = part('Torso',pelvis,(0,230,0))
head = part('Head',torso,(0,157,0))


def sculpt_head():
    profile = [(85,1,1,0),(87,13,14,0),(94,22,22,0),(102,27.2,26,-1),
               (111,28.6,27,-1),(120,28,26.5,0),(126,27,25.4,.8),
               (132,26.5,23,1),(140,22.8,20,3),(147,18.6,16,6),
               (153,14.3,10,10),(156,6,6,13),(157,1,1,14)]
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
                z += (cos(a)**.6)*(2.0*g(15,116-.14*(q-6),14,3.1)
                      - 2.2*g(13,121,9,3.6) + .8*g(12,121.5,6,1.4)
                      + 1.4*g(13,125-.12*(q-8),9,1.6) + 2.8*g(18,129,9,6)
                      + 4*g(0,125,4.5,8) + 5*g(0,131.5,6.2,3.3)
                      + 3.7*g(6.6,132,3.35,2.6) - 1.3*g(5.5,134,1.65,1)
                      + 2.5*g(0,140,15,5) - .6*g(10+.42*(y-137),138,1.7,4)
                      + .65*g(3,139.8,6,1.25) + .75*g(0,143.3,8,1.53)
                      - .6*g(2,141.4+.003*q*q,10,.61) + 2.65*g(0,150,12,4.2))
            # Tighten the head in plan while preserving the 72 px skull ruler.
            row.append((.95*x,y,.95*z))
        rows.append(row)
        vs.append((y-85)/72)
    grid(head,'PaintedFace',face,rows,uv_y=vs)
    for s in (-1,1):
        ball(head,'Ear',skin,(26.6*s,126,0),(5.25,8,4))
        ball(head,'Concha',skin_shadow,(27.6*s,125,2.35),(3.2,5.5,2))
        sweep(head,'Helix',skin,[(28*s,122,4,1),(31*s,122,4,1.2),
              (31*s,126,4,1),(29*s,130,4,.55)])
    joint(head,'Neck',skin,(13,12,13),85,1.1,axis=(0,-1,0))
    loft(torso,'NeckStem',skin,[(159,14,14),(160,14,14),
          (165,15,15),(171,20,17)],1)


sculpt_head()


def hair():
    def hairline(x,y,z,a):
        return x*1.07,y+max(0,y-90)*(1.05-1.06*cos(a)),z
    loft(head,'Crown',raven,[(79,3,4,-2,-4),(81,17,19,0,-4),(85,28,27,0,-4),
        (94,34,32,-1,-5),(103,35,33,-1,-5),(110,34,31,0,-5),
        (114,31,29,0,-5)],5,64,hairline)
    # The parting is well off centre. The swept ridge rises above it.
    locks = [
        [(-17,86,14,2,3),(-11,77,10,6,6),(3,76,5,6,7),(22,85,6,7,9),
         (34,100,5,5,6),(42,107,2,.2,.2)],
        [(-14,81,8,1),(-7,73,2,3,4),(7,72,-1,1.8,3),(19,75,-3,.1)],
        [(-18,88,15,2),(-12,87,24,8,6),(-6,99,29,8,4),
         (3,111,31,6,3.5),(9,123,29,.15)],
        [(-15,86,18,1),(-6,83,22,6,6),(5,94,29,10,4.5),(13,107,28,8,4),
         (23,120,23,.2)],
        [(-10,82,12,2),(3,83,20,9,6),(17,94,24,10,6),
         (28,108,19,6,4),(36,121,10,.12)],
        [(-8,79,10,2),(7,80,16,7,5),(23,90,19,7,6),(31,103,15,6,5),
         (40,118,12,.12)],
        [(-16,88,20,1),(-17,96,25,4,3),(-13,107,27,5,3),(-5,119,28,.15)],
        [(-15,86,18,1),(-22,94,22,6,6),(-24,110,22,6,5),(-21,131,20,.18)],
        [(-16,85,15,2),(-27,90,15,7,8),(-32,103,11,8,7),
         (-31,118,10,6,6),(-25,137,13,.1)],
        [(-21,92,20,1),(-28,102,19,4,5),(-27,116,18,3,4),(-22,132,18,.1)],
        [(22,89,11,1),(29,105,13,6,6),(30,121,10,5,5),(21,153,9,.13)],
        [(29,100,9,2),(34,111,3,4,5),(32,128,2,3,4),(23,161,2,.15)]]
    for i,points in enumerate(locks):
        sweep(head,'Fringe',lock if i in (0,2,4,8) else raven,points,
              axis=(0,1,0) if i<2 else (1,0,0),steps=5,n=24,flute=.014)
    # Fine descending tips break up the broader overlapping sweeps.
    for path in [
        [(-17,95,26,1),(-14,108,29,4),(-9,117,28,2.5),(-2,123,27,.1)],
        [(-21,96,23,1),(-21,110,24,3),(-18,115,24,2),(-13,119,24,.1)],
        [(-35,107,7,1),(-36,122,8,3),(-32,138,7,2),(-37,148,6,.1)],
        [(-31,117,10,1),(-30,132,8,2.6),(-30,143,11,1.8),(-33,156,9,.1)],
        [(-33,107,5,1),(-35,122,5,2.8),(-33,131,3,1.65),(-39,142,4,.1)],
        [(28,98,16,1),(34,110,14,3.5),(37,118,11,2.3),(44,123,8,.1)],
        [(-14,93,26,1),(-9,104,30,2.8),(-1,113,31,1.8),(8,119,31,.08)],
        [(-12,88,23,1),(-5,101,30,3),(5,111,33,2),(9,121,31,.09)],
        [(4,90,27,1),(9,102,30,3),(15,114,29,1.5),(18,117,28,.12)],
        [(12,90,23,1),(19,101,25,3.4),(23,111,23,2),(29,118,19,.14)],
        [(-25,96,16,1),(-29,109,18,2),(-30,121,14,1.4),(-24,142,13,.06)],
        [(31,109,12,1),(32,122,10,2),(28,139,8,1.5),(24,153,6,.1)]]:
        sweep(head,'Flyaway',raven,path)
    for s in (-1,1):
        # Stagger the tips over the ears and along the back of the collar.
        for i,tip in enumerate((153,164,159,169,164,170,167)):
            x = (33-i*2)*s
            z = 4-i*5
            sweep(head,'Nape',lock if i == 1 else raven,
                  [(x*.9,98,z,3),(x,114,z,6,7),(x*.98,133,z,5,6),
                   (x*.87,tip-9,z-2,3,3.8),(x*.93+s*sin(i*4)*4,tip+s*2,z-4,.1)],n=16)
        for i in range(3):
            x = s*(25+3*i)
            sweep(head,'SideLock',raven,[(x,107,14,3),(x+s,126,12,4),
                  (x-3*s,140+i*3,11,2.3),(x-s*(6-i),161-i*4,9,.13)])
    sweep(head,'Tail',raven,[(0,118,-26,12,8),(0,142,-25,11,9),
          (5,159,-24,8,7),(22,166,-28,4,5),(30,172,-29,.22)],n=22,flute=.015)


hair()


def jacket():
    # The waist ball is flattened, with only its equatorial band exposed.
    joint(torso,'Waist',sash,(24.5,15,18),82,1.6,axis=(0,-1,0))
    loft(torso,'Insert',cream,[(164,14,13),(172,23,19),(186,30,22,0,1),
         (199,28,22,0,1),(206,26,19),(210,26,20),(214,25,19),
         (221,24,18),(227,25,19),(230,24,18),(230.5,19,15)],3)
    loft(torso,'Belt',sash,[(213,24,18),(215,26,19.5),(218,26,19.5),
                           (219,25,18.8)],2)
    for i in range(6):
        ball(torso,'ShirtButton',cream,(1,175+3.8*i,20.2+3.10*sin(.42+i*.42)),
             (.65,.9,.45),12)
    # The two front edges diverge above the throat and below the fasteners.
    # Rows: height, half span, depth, angle from centre, centre offset.
    profile = [(149,21,21,.72,-1),(150,21,21,.71,-1),(157,20,20,.51,0),
        (163,21,20,.37,0),(168,32,22,.283,0),(173,38,23,.232,0),
        (182,37,25,.243,0),(192,36,26,.255,0),(200,33,24,.324,0),
        (208,31,22,.38,0),(217,30,21,.46,0),(225,30,20,.55,0),
        (233,31,21,.64,0),(242,33,23,.739,0),(243,32.8,22.9,.75,0)]
    rows = []
    for y,w,d,opening,dz in spline(profile,3):
        row = []
        opening *= .86+.12*max(0,y-200)/43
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
        path = [(*r[i],.68) for r in rows]
        sweep(torso,'LapelBinding',edge,path,steps=1,n=8)
        for y in (205,219):
            x,_,z = min(path,key=lambda p:abs(p[1]-y))[:3]
            s = 1 if x>0 else -1
            sweep(torso,'Frog',trim,[(x-2*s,y,z+.5,.44),(x,y,z+.7,.84),
                (x+3*s,y-.2,z-1,.52),(x+5*s,y-.4,z-2,.24)],axis=(0,1,0))
            ball(torso,'Toggle',trim,(x-s,y,z+.85),(.94,1.1,.8),12)
    for row in (rows[0],rows[-1]):
        sweep(torso,'HemBinding',trim,[(*p,.49) for p in row],axis=(0,1,0),steps=1,n=8)

    # Brush strokes on the viewer's left lapel, U 43.8.
    for stroke in [[(4,0),(3,3),(0,6)],[(2,4),(6,2),(8,3),(4,8)],
                   [(4,4),(6,6)],[(1,8),(5,6),(7,7),(1,11)],[(3,10),(8,11)],
                   [(5,9),(4,13),(0,17)],[(2,12),(6,14),(10,17)]]:
        path = []
        for i,(u,v) in enumerate(stroke):
            y = 173+.82*v
            row = min(rows,key=lambda r:abs(r[0][1]-y))
            x = .81*u-23
            left,right = sorted((p for p in row if p[2]>0),key=lambda p:abs(x-p[0]))[:2]
            z = left[2]+(x-left[0])*(right[2]-left[2])/(right[0]-left[0])
            path.append((x,y,z+.23,.73 if i<len(stroke)-1 else .34))
        sweep(torso,'Brush',trim,path,axis=(0,0,1),steps=4,n=8)


jacket()


def make_fist(hand,s,x,y):
    # The four folded fingers overlap the broad lower palm. Only the index
    # curl and a short recessed pocket beneath the tucked thumb face camera.
    def at(u,v,z):
        return x+s*u,y+v,z

    def curve(label,points):
        sweep(hand,label,mitt,[(*at(u,v,z),r) for u,v,z,r in points])

    loft(hand,'Palm',mitt,[(y+2,6,6,x),(y+8,8,8,x),
        (y+18,12,11,x+s),(y+31,17.5,15,x+1.5*s),
        (y+40,17.6,15,x+1.7*s),(y+46,14,12,x+2*s),
        (y+47,9,9,x+2*s)],3)
    for j in range(4):
        z = 10-6.5*j
        h = 43-.58*(j-1)**2
        curve('Finger',[(11,31,z,4.2),(11,h-3,z,5),(6,h,z,5.3),
              (-5,h,z,5.2),(-10,h-3,z,4.8),(-9,h-8,z,4),(-5,h-8,z,2.5)])
    ball(hand,'GripShadow',skin_shadow,at(-7,37,13),(6.5,3,2.5))
    curve('Knuckle',[(-1,41,11,3.5),(-4,40,14,3.2),
          (-7,39,14.5,3.1),(-9,37,13,2.6),(-8,35,12,1.8)])
    curve('Thumb',[(0,17,5,5),(-6,24,9,6.6),(-12,30,13,5.8),
          (-14,34,14,4.5),(-12,36,14,3.3),(-10,36,12,1.7)])
    for piece in hand.children:
        if not piece.name.startswith('WristBall'):
            piece.data.transform(Matrix.Rotation(-.24*s, 4, 'Z'))


def arm(s,side):
    upper = part('UpperArm'+side,torso,(44*s,185,0))
    lower = part('LowerArm'+side,upper,(51*s,222,0))
    wrist_x = 57*s-2
    wrist_y = 258-1.6*s
    hand = part('Hand'+side,lower,(wrist_x,wrist_y,0))
    joint(upper,'Shoulder',hinge,9.5,67,1.4,side,(s,0,0))
    loft(upper,'SleeveCap',coat,[(183,9.7,9.7,44*s),(189,10,10,44*s),
        (196,10,10,45*s),(201,11.2,11.2,46*s),(202,10.5,11,46*s),
        (202,7.7,8,46*s)],2,warp=lambda x,y,z,a:(x,y-.128*s*x,z))
    loft(upper,'CapCut',ink,[(201,9,9,46*s),(203.5,9,9,46*s)],1)
    loft(upper,'UpperSleeve',coat,[(203,8,8,46*s),(204,10,10,47*s),
        (216,10.8,10.8,49*s),(221,11.2,11,51*s),(221.5,8.9,9,51*s),
        (218,8,8,50*s)],1)
    joint(lower,'Elbow',hinge,8.55,83,1.25,side,(7*s,37,0))

    def sleeve_cut(x,y,z,a):
        return x-2*(y-222)/36,y-.18*s*x-1.6*s*(y-222)/36,z

    loft(lower,'BellSleeve',coat,[(225,8,8,51*s),(222.5,9,9,51*s),
        (222.5,11.5,11.5,51*s),(225,12.5,12.5,52*s),(239,16,16,55*s),
        (247,19.7,19.7,57*s),(249,19.8,19.8,57*s),(249,16,16,57*s)],
        2,warp=sleeve_cut)
    loft(lower,'CuffLining',edge,[(246,15.4,15.4,57*s),(249,16.3,16.3,57*s),
        (250,16.8,16.8,57*s),(254,16.5,16.5,57*s),(255,15,15,57*s),
        (255,10,10,57*s),(251,9,9,57*s)],1,warp=sleeve_cut)
    joint(hand,'Wrist',mitt,8.25,66,2.4,side,(wrist_x-51*s,wrist_y-222,0))
    make_fist(hand,s,wrist_x,wrist_y)


loft(pelvis,'Yoke',cloth,[(233,24,18),(236,27,20),(244,30,21),
     (253,31,22),(262,24,17),(267,14,13),(268,6,8)],3)
loft(pelvis,'Waistband',coat,[(233,26,20),(234,27,20),(238,27,20),
     (240,27.5,21),(242,27,20)],2)


def leg(s,side):
    thigh = part('Thigh'+side,pelvis,(16*s,HIP,0))
    shin = part('Shin'+side,thigh,(19*s,KNEE,4))
    foot = part('Foot'+side,shin,(26*s,383,0))
    joint(thigh,'Hip',cloth,14,80,1.1,side)
    joint(shin,'Knee',cloth,13.75,84,.95,side,(3*s,KNEE-HIP,4))

    def crease(x,y,z,a):
        d = y - 262 - .38*s*x
        e = y - 297 + .78*s*x
        f = (1.1*exp(-((d-3)/3)**2)-.83*exp(-(d/3)**2)
             + 1.00*exp(-(e/4)**2)-.78*exp(-((e-4)/3.5)**2))
        f = f*max(0,cos(a))+.55*sin(6*a+y*.056*s)
        # Carry a shallow off-axis fold from knee to the bias-cut hem.
        t = max(0,min(1,(y-KNEE)/52))
        f += t*(.86*sin(4*a+.032*y+s)+.55*cos(3*a-.04*y))
        return x+f*sin(a),y-t*(1.25*s+.082*s*x),z+f*cos(a)

    loft(thigh,'Breeches',cloth,[(HIP-4,11,14,16*s),(HIP+5,14.5,19,16*s),
         (265,15.5,19,17*s,1),(278,14.75,18,18*s,2),(294,13.9,16,19*s,3),
         (KNEE-2,13.7,15,19*s,4),(KNEE,13.7,14.5,19*s,4)],4,32,crease)
    loft(shin,'Flare',cloth,[(KNEE,13.7,14.5,19*s,4),(KNEE+2,14,15,19*s,4),
         (324,16.1,17,20*s,3),(340,19,19,22*s,2),(356,22.5,22,25*s,1),
         (359,22.8,22,25*s,1),(361,20,20,25*s,1),(361,17,18,25*s,1)],3,32,crease)
    loft(shin,'TrouserLining',edge,[(359,18,19,25*s),(365,18,18,25*s),
         (368,16,16,25*s),(368,10,10,25*s),(365,9,9,25*s)],1,warp=crease)
    loft(shin,'AnkleStem',shoe,[(365,10,10,25*s),(372,8,8,26*s),
         (374,7,7,26*s),(375,5,5,26*s),(376,4,4,26*s)],2)
    joint(foot,'Ankle',skin,7.45,44,1.2,side,(7*s,383-KNEE,-4))

    def turnout(x,y,z,a):
        # A broad, slightly squared toe projects out from a narrow heel.
        return x*(1+.21*cos(a))+(.39*s-.08)*z,y,z*(1+.29*sin(a)**2)

    loft(foot,'Instep',skin,[(386,6,7,26*s),(391,7.7,9,26*s),
         (395,8,10,26*s),(401,9,12,27*s,2)],3,32,turnout)
    loft(foot,'Slipper',shoe,[(393,8.2,10,26*s),(395,9.2,12,26*s),
         (400,10,15,27*s,3),(405,12.5,20,30*s-1,8),(412,15,24,31*s-1,11),
         (415,15,24,31*s-1,11),(417,14.7,24,31*s-1,11)],2,40,turnout)
    loft(foot,'Outsole',sole,[(416,14.8,24,31*s-1,11),(417,15.4,24.5,31*s-1,11),
         (419,15.1,24,31*s-1,11),(420,14,23,31*s-1,11)],2,40,turnout)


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
