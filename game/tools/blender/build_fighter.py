"""Build the four selector outfits. Run in Blender 4.3 with Pillow.

Coordinates are in the left selector panel's 335-pixel ruler, centred at
x=160. y goes down, depth goes towards the viewer. No reference image I/O.
"""
import math
from math import sin, cos, pi, exp
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[2] / 'assets/characters'
TEX = OUT / 'textures'
TEX.mkdir(parents=True, exist_ok=True)
SCALE = 1.70 / 335


def paint(slot, skin_rgb, filename):
    # Longitude about the back seam, height in selector pixels. Blend warm
    # translucent paint over the sculpt, including the dark line under each lid.
    w, h = 2048, 1024
    angle = np.linspace(-pi, pi, w, dtype=np.float32)[None, :]
    x = np.abs(np.sin(angle)) * 28
    y = np.linspace(85, 157, h, dtype=np.float32)[:, None]
    front = np.clip(np.cos(angle) * 4, 0, 1)
    rng = np.random.default_rng(453)
    rgb = np.full((h, w, 3), skin_rgb, np.float32)

    def tint(color, amount):
        rgb[:] += (color - rgb) * (front * amount)[:, :, None]

    def spot(cx, cy, a, b):
        return np.exp(-((x-cx)/a)**2 - ((y-cy)/b)**2)

    if slot in (3, 4):
        tint([152, 79, 65], .42*spot(18, 145, 12, 9))
        tint([255, 230, 213], .6*spot(1, 112, 11, 11))
        tint([155, 65, 59], .54*spot(7, 133, 2.6, 4))
        tint([114, 36, 43], .47*spot(0, 145, 11, 4))
        tint([119, 45, 51], .64*spot(13, 120, 12, 5))
        tint([217, 98, 102], .57*spot(19, 133, 8, 5))
        tint([255, 221, 206], .65*spot(2, 127, 4, 8))
        tint([136, 64, 54], .38*spot(4, 133, 4, 2))
        tint([145, 63, 61], .42*spot(0, 147, 7, 2))
    elif slot == 2:
        tint([26, 10, 8], .82*spot(13, 120, 34, 16))
    else:
        tint([48, 23, 15], .62*spot(11, 118, 22, 8))
        tint([149, 71, 47], .38*spot(20, 130, 8, 6))
        tint([237, 159, 105], .46*spot(12, 126, 9, 2))
        tint([79, 34, 20], .42*spot(7, 133, 2, 4))
        tint([238, 166, 106], .58*spot(0, 129, 3, 7))
        tint([63, 30, 19], .29*spot(3, 138, 9, 1.4))
        tint([57, 25, 16], .24*spot(10+.42*(y-137), 139, 1.7, 4.8))
        tint([72, 37, 24], .32*spot(0, 146, 8, 2))
        tint([169, 99, 60], .27*spot(0, 150, 7, 2))
        tint([85, 42, 30], .34*spot(12, 145, 16, 6))
        tint([51, 22, 12], .88*spot(0, 154, 18, 3.5))
        tint([68, 32, 18], .63*spot(21, 147, 4.5, 6))
        tint([241, 168, 120], .34*spot(5, 143, 5, 1.5))
        tint([77, 35, 19], .46*spot(12, 141, 2, 2.2))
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

        if slot in (3, 4):
            patch('#88535a' if slot == 3 else '#7b432d', (5,116),(13,113),(19,114),(22,116),(16,114),(7,117))
            dot(4,133,1.6,.68,'#7b433b')
            if slot == 3:
                # Closed crescent eyes and the broad upturned smile, G 34.
                patch('#511e2b',(4,125),(9,121),(14,120),(21,122),(15,122),(10,123))
                patch('#cc3e62',(0,139),(4,138),(10,138),(17,135),(12,143),(6,146),(0,147))
                patch('#6c2133',(0,141),(8,140),(14,137),(8,143),(0,144))
                patch('#ebc5be',(0,140),(7,140),(12,138),(7,142),(0,142.6))
            else:
                patch('#f4d6c0',(5,124),(11,121),(19,121),(14,124))
                dot(11,122.5,2,1.7,'#401f17')
                dot(10.5,122,.4,.4,'#fff6ec')
                patch('#451b14',(5,124),(10,120),(17,119),(21,120),(16,121),(10,122))
                patch('#b1504a',(0,141),(4,140),(12,142),(5,146),(0,146))
                dot(2,144.5,3,.8,'#e7957f')
                patch('#542021',(0,142),(5,141.5),(9,142),(3,143),(0,143))
            continue
        if slot == 2:
            patch('#1b0a07',(1,119),(8,115),(23,111),(17,115),(3,121))
            patch('#834621',(6,124),(16,119),(19,119),(13,123))
            dot(12,122,1.9,1.8,'#130904')
            continue
        # One narrow visible strip under each heavy lid.
        patch('#462317', (5,122), (10,119), (16,118), (21,120), (15,124), (8,124))
        patch('#d5a37b', (7.5,122), (11,120.8), (16,120.4), (15,121.9), (11,122.5))
        dot(12,121.5,1.5,1.12,'#1d0e0b')
        dot(11.6,121.5,.56,.48,'#f5d9b1')
        patch('#210f0a', (6,122), (10,120.1), (16,119), (19.5,119.6),
              (16,120.6), (11,121.3))
        patch('#552918', (7,124), (14,123.6), (19,122), (15,124.1), (10,124.5))
        patch('#26130d', (2,116.7), (8,115.9), (17,114.5), (22,115),
              (24,116.4), (18,116), (12,117), (5,118.6), (3,118.3))
        for i in range(9):
            a = 3+i*1.85
            b = 117-(a-3)*.14
            patch('#23100a', (a,b+.48), (a-.45,b-.91), (a+2,b+.1))
        dot(6,133.6,1.38,.51,'#35190e')
        # Closed lips with a shallow crease and no pale oral highlight.
        patch('#633020', (0,139.8), (4,139.4), (9,140), (13,142), (0,142.3))
        patch('#bd7956', (0,141.7), (11,142), (6,144.1), (0,144.2))
        patch('#3c180e', (0,141), (5,140.9), (10,141.3), (13,142.3),
              (6,141.95), (0,142))
        patch('#412216', (0,153.8), (13,152.8), (8,156), (0,157))
    img.filter(ImageFilter.GaussianBlur(.83)).resize((512,512), Image.Resampling.LANCZOS).save(TEX / filename)
    if slot != 1:
        return

    # Micrograin only in roughness. The capture shows smooth molded cloth.
    n = 512
    grain = rng.normal(127, 5, (n,n))
    rough = Image.fromarray(grain.clip(0,255).astype('uint8'))
    rough.save(TEX / 'grain.png')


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


def xyz(p):
    return Vector((p[0], -p[2], 420-p[1])) * SCALE


def part(name, parent, p):
    node = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(node)
    node.parent = parent
    centers[node] = xyz(p)
    node.location = centers[node]-centers[parent]
    return node


def grid(parent, name, mat, rows, closed=True, reverse=False, uv_y=None, uv_x=None):
    """Shared ring topology with a per-loop UV split. Caps use planar UVs."""
    n, m = len(rows[0]), len(rows)
    verts = [xyz(p)-centers[parent] for row in rows for p in row]
    faces, maps = [], []
    width = n if closed else n-1
    us = uv_x if uv_x is not None else [i/width for i in range(width+1)]
    vs = uv_y if uv_y is not None else [i/(m-1) for i in range(m)]
    for j in range(m-1):
        for i in range(width):
            a, b = j*n+i, j*n+(i+1)%n
            faces.append([a,a+n,b+n,b])
            maps.append([(us[i],1-vs[j]),(us[i],1-vs[j+1]),
                         (us[i+1],1-vs[j+1]),(us[i+1],1-vs[j])])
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


def loft(parent,name,mat,keys,steps=2,n=16,warp=None):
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


def ball(parent,name,mat,p,r,n=10):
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
    ball(driver, name+'Ball'+side, mat, pivot, radius, 8)
    radii = Vector(radius if isinstance(radius, tuple) else (radius,)*3)
    t = Vector(axis).normalized()
    u = t.orthogonal().normalized()
    v = t.cross(u)
    rim = math.radians(opening)
    profile = [(a, wall) for a in np.linspace(.025,rim-.035,3)]
    profile += [(rim,wall-.21),(rim,.46)]
    profile += [(a,.25) for a in np.linspace(rim-.035,.025,3)]
    rows = []
    for a,offset in profile:
        row = []
        for i in range(8):
            b = i*pi/4
            radial = u*cos(b) + v*sin(b)
            unit = radial*sin(a) - t*cos(a)
            row.append(pivot + radii*unit + unit*offset)
        rows.append(row)
    lining = mat if name in ('Knee','Shoulder','Hip','Wrist','Elbow') else ink
    grid(driver.parent, name+'Socket'+side, lining, rows)


def sweep(parent,name,mat,keys,axis=(1,0,0),steps=2,n=6,flute=0):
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

def sculpt_head():
    profile = [(85,1,1,0),(87,13,14,0),(94,22,22,0),(102,27.2,26,-1),
               (111,28.6,27,-1),(120,28,26.5,0),(126,27,25.4,.8),
               (132,26.5,23,1),(140,22.8,20,3),(147,18.6,16,6),
               (153,14.3,10,10),(156,6,6,13),(157,1,1,14)]
    rows,vs = [],[]
    # Concentrate rings around the eyes and lips. The red mask covers
    # the nose and jaw so it needs less underlying relief.
    for y,rx,rz,cz in spline(profile,2 if slot==2 else 3):
        row = []
        for i in range(48):
            a = (i/24-1)*pi
            a -= .45*sin(a)
            x = rx*sin(a)
            z = cz + rz*cos(a)
            if cos(a)>0:
                q = abs(28*sin(a))

                def g(u,v,b,c):
                    return exp(-((q-u)/b)**2-((y-v)/c)**2)

                # Brow ridge, orbit, lower lid, cheek, bridge and alae.
                z += (.82 if slot >= 3 else 1)*(cos(a)**.6)*(2.65*g(15,116-.18*(q-6),14,3.1)
                      - 2.6*g(13,121,9,3.6) + .8*g(12,121.5,6,1.4)
                      + 1.85*g(13,125-.12*(q-8),9,1.6) + 2.8*g(18,129,9,6)
                      + 4.9*g(0,125,4.5,8) + 5*g(0,131.5,6.2,3.3)
                      + 3.7*g(6.6,132,3.35,2.6) - 1.3*g(5.5,134,1.65,1)
                      + 2.5*g(0,140,15,5) - .58*g(10+.42*(y-137),138,1.7,4)
                      + .99*g(3,139.8,8,1.25) + 1.15*g(0,143.3,10,1.53)
                      - .46*g(2,141.4+.003*q*q,10,.61) + 2.75*g(0,150,12,4.2) - .59*g(0,149,2,2))
            # Tighten the head in plan while preserving the 72 px skull ruler.
            width = .94 - max(0,y-129)*.005 if slot >= 3 else .95 + .115*max(0,min(1,(y-121)/19))
            row.append((width*x,y,.95*z))
        rows.append(row)
        vs.append(min(1, (y-85 + 2.25*sin(pi*(y-85)/72))/72))
    grid(head,'PaintedFace',face,rows,uv_y=vs,uv_x=[
        i/48-.45*sin((i/24-1)*pi)/(2*pi) for i in range(49)])
    for s in (-1,1):
        ball(head,'Ear',skin,(26.6*s,126,0),(5.25,8,4))
        ball(head,'Concha',skin_shadow,(27.6*s,125,2.35),(3.2,5.5,2))
        sweep(head,'Helix',skin,[(28*s,122,4,1),(31*s,122,4,1.2),
              (31*s,126,4,1),(29*s,130,4,.55)])
    joint(head,'Neck',skin,(13,12,13),85,1.1,axis=(0,-1,0))
    loft(torso,'NeckStem',skin,[(159,14,14),(160,14,14),
          (165,15,15),(171,20,17)],1)


def hair():
    def hairline(x,y,z,a):
        return x*1.07,y+max(0,y-90)*(1.05-1.06*cos(a)),z
    loft(head,'Crown',raven,[(79,3,4,-2,-4),(81,17,19,0,-4),(85,28,27,0,-4),
        (94,34,32,-1,-5),(103,35,33,-1,-5),(110,34,31,0,-5),
        (114,31,29,0,-5)],3,32,hairline)
    # The parting is well off centre. The swept ridge rises above it.
    locks = [
        [(-17,86,14,2,3),(-11,79,10,6,6),(3,78,5,6,7),(22,85,6,7,9),
         (34,100,5,5,6),(42,107,2,.2,.2)],
        [(-14,81,8,1),(-7,73,2,3,4),(7,72,-1,1.8,3),(19,75,-3,.1)],
        [(-18,88,15,2),(-12,87,24,8,6),(-6,99,29,8,4),
         (3,111,31,6,3.5),(9,123,29,.15)],
        [(-15,86,18,1),(-6,83,22,6,6),(5,94,29,10,4.5),(13,107,28,8,4),
         (23,120,23,.2)],
        [(-10,82,12,2),(3,83,20,9,6),(17,94,24,10,6),
         (28,108,19,7,5),(36,121,10,.12)],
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
        if i in (2,3,6):
            points = [(x+.36*max(0,y-96),y-max(0,y-100)*.21,z,*r) for x,y,z,*r in points]
        sweep(head,'Fringe',lock if i in (0,2,4,8) else raven,points,
              axis=(0,1,0) if i<2 else (1,0,0),steps=2,n=9,flute=.014)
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
        sweep(head,'Flyaway',raven,[(x,y-3.3 if abs(x)<22 else y,z,r) for x,y,z,r in path])
    for i in range(5):
        sweep(head,'Tip',lock,[(-12,79,4,1),(2,72+i*.56,5+i,.85),
              (11+i,72+1.25*i,4+i,.58),(16+i*3,73+2*i,4,.08)],steps=3)
        sweep(head,'Tip',raven,[(24,94+i*2,14,1),(33,101+i*3,12,1.3),
              (37,105+i*3,11,.9),(43+i%2,109+i*3,11,.06)])
    for s in (-1,1):
        # Stagger the tips over the ears and along the back of the collar.
        for i,tip in enumerate((153,164,159,169,164,170,167)):
            x = (33-i*2)*s
            z = 4-i*5
            sweep(head,'Nape',lock if i == 1 else raven,
                  [(x*.9,98,z,3),(x,114,z,5,7),(x*.94,133,z,4,6),
                   (x*.87,tip-9,z-2,3,3.8),(x*.93+s*sin(i*4)*4,tip+s*2,z-4,.1)],n=8)
        for i in range(3):
            x = s*(25+3*i)
            sweep(head,'SideLock',raven,[(x,107,14,3),(x+s,126,12,4),
                  (x-3*s,140+i*3,11,2.3),(x-s*(6-i),161-i*4,9,.13)])
    sweep(head,'Tail',raven,[(0,118,-26,12,8),(0,142,-25,11,9),
          (5,159,-24,8,7),(22,166,-28,4,5),(30,172,-29,.22)],n=10,flute=.015)


def jacket():
    # The waist ball is flattened, with only its equatorial band exposed.
    joint(torso,'Waist',sash,(24.5,15,18),82,1.6,axis=(0,-1,0))
    loft(torso,'Insert',cream,[(164,14,13),(172,23,19),(186,30,22,0,1),
         (199,28,22,0,1),(206,26,19),(210,26,20),(214,25,19),
         (221,24,18),(227,25,19),(230,24,18),(230.5,19,15)],3,48,
         lambda x,y,z,a:(x,y,z+.5*cos(a*27)*exp(-((y-188)/25)**2)))
    loft(torso,'Belt',sash,[(212,24,18),(214,26,20),(218,26,20),
                           (219,25,18.8)],2)
    # The two front edges diverge above the throat and below the fasteners.
    # Rows: height, half span, depth, angle from centre, centre offset.
    profile = [(149,21,21,.72,-1),(150,21,21,.71,-1),(157,20,20,.51,0),
        (163,21,20,.37,0),(168,32,22,.283,0),(173,38,23,.232,0),
        (182,37,25,.243,0),(192,36,26,.255,0),(200,33,24,.324,0),
        (208,31,22,.38,0),(217,30,21,.46,0),(225,30,20,.55,0),
        (233,31,21,.64,0),(242,33,23,.739,0),(243,32.8,22.9,.75,0)]
    rows = []
    for y,w,d,opening,dz in spline(profile,1):
        row = []
        opening *= .96+.02*max(0,y-200)/43
        for i in range(33):
            a = opening+(2*pi-2*opening)*i/32
            fold = (1.4*sin(a*8+.08*y)*exp(-((y-176)/9)**2)
                    + .58*sin(a*9-.071*y)*exp(-((y-229)/20)**2))
            row.append(((w+fold)*sin(a), y, (d+fold)*cos(a)+dz))
        rows.append(row)
    # From the right lapel, around the back and up the opposite edge.
    shell = grid(torso,'SplitCollar',coat,rows,False)
    solid = shell.modifiers.new('Turned lining','SOLIDIFY')
    solid.thickness = SCALE*1.25
    binding = material('Lapel','#bab1a7',.57)
    for i in (0,-1):
        path = [(*r[i],1.04) for r in rows]
        sweep(torso,'LapelBinding',binding,path,steps=1,n=6)
        for y in (205,219):
            x,_,z = min(path,key=lambda p:abs(p[1]-y))[:3]
            s = 1 if x>0 else -1
            sweep(torso,'Frog',trim,[(x-2*s,y,z+.5,.44),(x,y,z+.7,.84),
                (x+3*s,y-.2,z-1,.52),(x+5*s,y-.4,z-2,.24)],axis=(0,1,0))
            ball(torso,'Toggle',trim,(x-s,y,z+.85),(.94,1.1,.8),6)
    for row in (rows[0],rows[-1]):
        sweep(torso,'HemBinding',trim,[(*p,.49) for p in row],axis=(0,1,0),steps=1,n=6)

    # Brush strokes on the viewer's left lapel, U 43.8.
    for stroke in [[(4,0),(3,3),(0,6)],[(2,4),(6,2),(8,3),(4,8)],
                   [(4,4),(6,6)],[(1,8),(5,6),(7,7),(1,11)],[(3,10),(8,11)],
                   [(5,9),(4,13),(0,17)],[(2,12),(6,14),(10,17)]]:
        path = []
        for i,(u,v) in enumerate(stroke):
            y = 170+.98*v
            row = min(rows,key=lambda r:abs(r[0][1]-y))
            x = .90*u-24
            left,right = sorted((p for p in row if p[2]>0),key=lambda p:abs(x-p[0]))[:2]
            z = left[2]+(x-left[0])*(right[2]-left[2])/(right[0]-left[0])
            path.append((x,y,z+1.03,1.38 if i<len(stroke)-1 else .74))
        sweep(torso,'Brush',trim,path,axis=(0,0,1),steps=2,n=6)


def make_fist(hand,s,x,y):
    # The four folded fingers overlap the broad lower palm. Only the index
    # curl and a short recessed pocket beneath the tucked thumb face camera.
    def at(u,v,z):
        return x+s*u,y+v,z

    def curve(label,points):
        finger = skin if (slot == 4 or (slot == 2 and label == 'Knuckle')) else mitt
        sweep(hand,label,finger,[(*at(u,v,z),r) for u,v,z,r in points])

    loft(hand,'Palm',mitt,[(y+2,6,6,x),(y+8,8,8,x),
        (y+18,12,11,x+s),(y+31,17.5,15,x+1.5*s),
        (y+40,17.6,16,x+1.7*s),(y+46,14,13,x+2*s),
        (y+47,9,9,x+2*s)],3)
    for j in range(4):
        z = 8-5.4*j
        h = 41.5-.58*(j-1)**2
        curve('Finger',[(11,31,z,4.2),(11,h-3,z,5),(6,h,z,5.3),
              (-5,h,z,5.2),(-10,h-3,z,4.8),(-9,h-8,z,4),(-5,h-8,z,2.5)])
    ball(hand,'GripShadow',skin_shadow,at(-7,36,14.5),(6.5,3.7,2.5))
    curve('Knuckle',[(-1,41,11,3.5),(-4,39,14,3.2),
          (-7,38,16,3.7),(-9,36,16,3.1),(-8,35,12,1.8)])
    curve('Thumb',[(1,20,4,4),(-4,26,9,7.5),(-10,29,11,6.4),
          (-14,33,12,5),(-14,36,13,3.3),(-10,37,12,1.7)])
    if slot == 4:
        ball(hand,'GlovePalm',skin,at(-4,34,10),(10,11,6),14)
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
    loft(upper,'SleeveCap',coat,[(174,2,2,42*s),(176,7,7,43*s),(183,10.4,10.4,44*s),(189,10,10,44*s),
        (196,10,10,45*s),(201,11.2,11.2,46*s),(202,10.5,11,46*s),
        (202,7.7,8,46*s)],2,warp=lambda x,y,z,a:(x,y-.128*s*x,z))
    loft(upper,'CapCut',ink,[(201,9,9,46*s),(203.5,9,9,46*s)],1)
    loft(upper,'UpperSleeve',coat,[(203,9,9,46*s),(204,11.3,11.3,47*s),
        (216,12,12,49*s),(221,11.2,11,51*s),(221.5,8.9,9,51*s),
        (218,8,8,50*s)],1)
    joint(lower,'Elbow',hinge,8.55,83,1.25,side,(7*s,37,0))

    def sleeve_cut(x,y,z,a):
        return x-2*(y-222)/36,y-.18*s*x-1.6*s*(y-222)/36,z+.52*sin(a*6+.086*s*y)

    loft(lower,'BellSleeve',coat,[(225,8,8,51*s),(222.5,9,9,51*s),
        (222.5,11.5,11.5,51*s),(225,12.5,12.5,52*s),(239,16,16,55*s),
        (247,18.7,18.7,57*s),(249,18.9,18.9,57*s),(249,16,16,57*s)],
        2,warp=sleeve_cut)
    loft(lower,'CuffLining',edge,[(246,15.4,15.4,57*s),(249,16.3,16.3,57*s),
        (250,16.8,16.8,57*s),(254,16.5,16.5,57*s),(255,15,15,57*s),
        (255,10,10,57*s),(251,9,9,57*s)],1,warp=sleeve_cut)
    joint(hand,'Wrist',mitt,8.25,66,2.4,side,(wrist_x-51*s,wrist_y-222,0))
    make_fist(hand,s,wrist_x,wrist_y)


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
        return x+f*sin(a),y-t*(1.4*s-.085*s*x+1.15*sin(a*3)),z+f*cos(a)

    loft(thigh,'Breeches',cloth,[(HIP-4,11,14,16*s),(HIP+5,14.5,19,16*s),
         (265,16.5,19,17*s,1),(278,15.8,18,18*s,2),(294,15,16,19*s,3),
         (KNEE-2,15.45,15,19*s,4),(KNEE,15.45,14.5,19*s,4)],2,20,crease)
    loft(shin,'Flare',cloth,[(KNEE,15.45,14.5,19*s,4),(KNEE+2,15.5,15,19*s,4),
         (324,16.1,17,20*s,3),(340,19,19,22*s,2),(354,21.6,22,25*s,1),
         (357,21.7,22,25*s,1),(358,20,20,25*s,1),(358,17,18,25*s,1)],2,20,crease)
    loft(shin,'TrouserLining',edge,[(356,18,19,25*s),(363,18,18,25*s),
         (366,16,16,25*s),(366,10,10,25*s),(365,9,9,25*s)],1,warp=crease)
    loft(shin,'AnkleStem',material('Peg','#946436',.56),[(365,9,9,25*s),(372,6,6,26*s),
         (374,5,5,26*s),(375,4,4,26*s),(378,4,4,26*s)],2)
    joint(foot,'Ankle',skin,7.45,44,1.2,side,(7*s,383-KNEE,-4))

    def turnout(x,y,z,a):
        # A broad, slightly squared toe projects out from a narrow heel.
        return (x*(1+.21*cos(a))+(.32*s-.08)*z,
                y+5*max(0,cos(a))**2*exp(-((y-393)/4)**2),z*(1+.29*sin(a)**2))

    loft(foot,'Instep',skin,[(386,6,7,26*s),(391,7.7,9,26*s),
         (395,8,10,26*s),(401,9,12,27*s,2)],1,16,turnout)
    loft(foot,'Slipper',shoe,[(391,8.2,10,26*s),(395,10.2,12,26*s),
         (400,10,15,27*s,3),(405,12.5,20,30*s-1,8),(412,15,24,31*s-2,11),
         (415,15,24,31*s-2,11),(417,14.7,24,31*s-2,11)],1,16,turnout)
    loft(foot,'Outsole',sole,[(416,14.8,24,31*s-2,11),(417,15.4,24.5,31*s-2,11),
         (419,15.1,24,31*s-2,11),(420,14,23,31*s-2,11)],1,16,turnout)


def masked():
    # G 41.25. The 163 px brim is tilted across the eye slit. The inner
    # return of the cone leaves a dark recess visible from below.
    straw = material('Straw','#955525',.57)
    binding = material('Brim','#683817',.49)

    def brim(x,y,z,a):
        rib = (.19*cos(39*a)+.095*sin(26*a))*min(1,abs(y-64)/19)
        return x-2,y+.048*x-.109*z+rib,z

    loft(head,'ConicalHat',straw,[(64,.7,.7),(68,6,6),(74,15,15),(76,18,18),
         (82,28,28),(96,53,53),(105,73,73),(108,81,81),(110,81,81),
         (109,75,75),(103,59,59),(92,35,35),(89,26,26)],1,128,brim)
    loft(head,'BrimBinding',binding,[(107.7,80,80),(108.5,82,82),
         (111,81,81),(111.5,78,78),(109,77,77)],1,128,brim)
    loft(head,'HatBand',binding,[(73.5,15,15),(74.6,16.7,16.7),(75,16.85,16.85)],1,48,brim)
    mask = material('RedSilk','#ab1c0a',.40)
    loft(head,'Mask',mask,[(126,26,27,0,2),(128,28,28,0,2),(136,26,26,0,3),
         (147,20,21,0,4),(154,17,18,0,5),(157,15,16,0,6)],2,24,
         lambda x,y,z,a:(x,y+min(1,abs(x)/23)*max(0,137-y)*.78,z+3.1*exp(-(x/8)**2-((y-130)/12)**2)))
    sweep(head,'MaskEdge',cloth,[(x,126+abs(x)*.36,2+27*math.sqrt(1-(x/27)**2),.67)
          for x in range(-26,27,2)],axis=(0,1,0),steps=1)
    loft(torso,'Vest',coat,[(154,15,14),(159,22,18),(171,40,23),(179,40,24),
         (195,37,26),(208,33,22),(222,32,21),(225,31,20)],2,24,
         lambda x,y,z,a:(x,y,z+1.25*sin(a*6+y*.058)+.65*cos(a*11-y*.046)))
    joint(torso,'Waist',sash,(26,12,18),81,1.25,axis=(0,-1,0))
    loft(torso,'Belt',sash,[(223,31,20),(225,32,21),(229,31,21),(231,28,20)])
    loft(pelvis,'WaistRoll',coat,[(231,26,19),(235,31,21),(243,33,23),
         (246,32,22),(246,28,19)])
    loft(pelvis,'Seat',cloth,[(244,31,19),(251,34,19),(259,30,16),(268,12,10)])


def pinned_hair():
    # G 34. Two side lobes, high roll, exposed pins and short temple wisps.
    brass = material('Pins','#d9a04d',.38)
    loft(head,'Roll',raven,[(60,4,5),(63,16,17),(71,24,22),(80,26,24),
         (90,24,20)],2,32)
    loft(head,'Coil',lock,[(71,20,18),(75,26,24),(86,31,29),(99,34,31),
         (106,34,29)],3,64,lambda x,y,z,a:(x,y+max(0,y-86)*(.87-1.57*cos(a)+.57*abs(sin(a))),
         z+.57*cos(19*a)))
    for s in (-1,1):
        sweep(head,'SideRoll',raven,[(s*9,92,13,11),(s*24,96,9,15),
              (s*33,105,4,12.5),(s*31,116,3,10),(s*26,128,1,6),
              (s*23,134,1,2)],steps=3,n=14,flute=.036)
        sweep(head,'Wisp',lock,[(s*29,106,15,3),(s*26,124,13,2),
              (s*26,138,12,1.5),(s*22,153,13,.12)])
    for x,y in [(-72,87),(-55,139),(64,77),(66,104)]:
        sweep(head,'Hairpin',brass,[(0,100,-8,1),(x,y,-8,1.6)],axis=(0,0,1))
        ball(head,'PinTip',brass,(x,y,-8),3,8)


def blonde_hair():
    # G 43. The bun loops up behind the high part and long swept fringe.
    gold = material('Blonde','#b87f3a',.51)
    light = material('BlondeHigh','#deb36b',.47)
    sweep(head,'Bun',gold,[(-18,86,-13,6),(-16,74,-12,7),(-4,69,-12,6),
          (9,71,-11,6),(16,84,-11,7)],axis=(0,0,1),n=14,steps=4,flute=.035)
    loft(head,'Crown',gold,[(72,7,7),(75,20,22),(83,30,27),(98,35,32),
         (110,33,30)],3,32,lambda x,y,z,a:(x,y+max(0,y-87)*(.64-1.14*cos(a)),z))
    for i in range(2):
        sweep(head,'Fringe',gold if i == 0 else light,[
            (22-i*2,87-i*4,16,4),(7-i*4,89-i*4,24,11,7),
            (-10-i*4,102-i*6,26-i*4,12,8),(-27-i*2,110-i*4,15,7,5),
            (-35,111-i*3,5,.3)],steps=4,n=22,flute=.016)
    for s in (-1,1):
        sweep(head,'Temple',light,[(18*s,86,15,4),(28*s,99,13,6),
              (30*s,119,9,4),(24*s,140,12,.3)],steps=3)


def wrap_outfit():
    pink = slot == 3
    if pink:
        pinned_hair()
    else:
        blonde_hair()
    piping = material('WrapEdge','#c8ab92' if pink else '#ac9bbe',.49)
    loft(torso,'Wrap',coat,[(158,14,14),(162,22,18),(174,36,21),(185,36,24,0,2),
         (194,32,22,0,2),(202,28,19),(214,26,17),(223,22,16)],4,32,
         lambda x,y,z,a:(x,y,z+cos(a)*(1.7*sin(a*10+.11*y)*exp(-((y-207)/19)**2)
             + 1.42*sin(a*8-.09*y)*exp(-((y-177)/16)**2) - 2.2*exp(-(x/4)**2-((y-190)/9)**2))))
    # Inset follows the rounded front of the wrap. The pink neck is shallow.
    bottom = 164 if pink else 181
    rows = []
    for i in range(7):
        t = i/6
        y = 160 + (bottom-160)*t
        w = 16*(1-.98*t)
        d = 18+(10 if not pink else 2)*t + 1.45*sin(pi*t)
        rows.append([(w*u,y,d-3*u*u*(1-t)**2) for u in (-1,-.5,0,.5,1)])
    inset = material('Inset','#bc8782' if pink else '#d9b8ac',.61)
    grid(torso,'Inset',inset,rows,False)
    for i in (0,-1):
        sweep(torso,'CrossBinding',piping,[(*r[i],.56) for r in rows],steps=1)
    joint(torso,'Waist',sash,(20,10,15),80,1,axis=(0,-1,0))
    start = 199 if pink else 219
    loft(torso,'WrapBelt',sash,[(start-2,25,21),(start+3,26,21),(225,24,18),
         (229,23,18),(231,20,16)])
    if pink:
        for y in (201,208,214,228):
            loft(torso,'BandEdge',piping if y==208 else sash,[(y-2,24,21),
                 (y,26,22),(y+2,25,21)],1)
    loft(pelvis,'Seat',coat if pink else cloth,[(232,21,16),(240,27,20),
         (251,30,20),(266,24,17),(269,16,12)])
    loft(pelvis,'WaistTrim',piping if pink else sash,[(233,24,18),(235,26,19),
         (238,26,19),(239,24,18)])
    if pink:
        # The rose skirt is a continuous pleated shell between two short tabs.
        def pleats(x,y,z,a):
            t = (y-235)/59
            crease = a+.42-1.14*t**3
            fold = 2.25*sin(9*a-4*t) + 1.3*cos(12*a+3*t)
            fold -= 6*exp(-(crease/.115)**2)
            fold += 3*exp(-((crease-.21)/.22)**2)
            return x,y+t*(2.2*sin(4*a)-4*cos(a)**10),z+fold*cos(a)
        loft(pelvis,'Pleats',coat,[(235,23,20),(240,26,23),(263,34,27),
             (279,37,28),(289,37,28),(292,34,25),(292,29,23)],5,56,pleats)
    for s in (-1,1):
        rows = []
        for t in np.linspace(0,1,11):
            row = []
            for i in range(25):
                angle = pi*i/24
                if pink:
                    a = .73+.27*t+(pi-.73-.27*t)*i/24
                    r = 26+14*t
                    row.append((s*r*sin(a),234+30*t,(24+9*t)*cos(a)))
                else:
                    a = angle-.24*(1-t)
                    r = 26+11*t
                    hem = 30+6*s-17*cos(a)**4
                    depth = (23+11*t+2.1*sin(3*a+8*t))*cos(a)
                    row.append((s*r*sin(a),231+t*hem,depth+s))
            rows.append(row)
        panel = grid(pelvis,'SkirtPanel',coat if pink else sash,rows,False,s<0)
        panel.modifiers.new('Fabric','SOLIDIFY').thickness = SCALE
        if pink:
            sweep(pelvis,'PanelHem',piping,[(*r[0],.85) for r in rows],steps=1)


def alternate_arm(s,side):
    bare = slot == 2
    shell = skin if bare else coat
    upper = part('UpperArm'+side,torso,(44*s,185,0))
    lower = part('LowerArm'+side,upper,(51*s,222,0))
    x,y = 57*s-2,258-1.6*s
    hand = part('Hand'+side,lower,(x,y,0))
    joint(upper,'Shoulder',shell,8.7,67,1.25,side,(s,0,0))
    loft(upper,'ShoulderCap',shell,[(175,2,2,42*s),(177,6,6,43*s),(183,9,9,43*s),(190,8,8,44*s),
         (201,9,9,46*s),(203,10,10,46*s),(204,7,7,46*s)],2,
         warp=lambda x,y,z,a:(x,y+.19*s*x,z))
    loft(upper,'Biceps',shell,[(198,6,6,46*s),(207,8,8,48*s),
         (218,8,8,50*s),(221,6,6,51*s)])
    joint(lower,'Elbow',shell,7,81,1.2,side,(7*s,37,0))
    if bare:
        loft(lower,'Forearm',skin,[(222,6,6,51*s),(228,7.7,8,52*s),
             (245,7,7,x),(251,7,7,x),(252,5,5,x)])
    else:
        def bias(u,v,z,a):
            return u,v+.26*s*u,z+cos(a)*1.03*sin(5*a+.096*v*s)
        loft(lower,'Bell',coat,[(218,8,8,50*s),(222,10,10,51*s),
             (233,11,11,54*s),(246,15,15,x),(249,15,15,x),
             (249,10,10,x)],2,warp=bias)
        loft(lower,'Lining',edge if slot==4 else sash,[(247,14,14,x),
             (251,14,14,x),(251,9,9,x),(248,9,9,x)],1,warp=bias)
    joint(hand,'Wrist',skin if slot != 4 else mitt,7.8,68,1.7,side,(x-51*s,y-222,0))
    make_fist(hand,s,x,y)


def alternate_leg(s,side):
    thigh = part('Thigh'+side,pelvis,(16*s,HIP,0))
    shin = part('Shin'+side,thigh,(19*s,KNEE,4))
    foot = part('Foot'+side,shin,(26*s,383,0))
    pink = slot == 3
    joint(thigh,'Hip',cloth,13 if slot==2 else 11,80,1.1,side)
    joint(shin,'Knee',cloth,9 if pink else 11.5,84,.95,side,(3*s,KNEE-HIP,4))
    joint(foot,'Ankle',skin if slot != 4 else shoe,7.3,44,1.2,side,(7*s,383-KNEE,-4))

    def folds(x,y,z,a):
        if slot == 2:
            ripple = 1.95*sin(.45*y+.19*s*x)*exp(-((y-273)/22)**2)
            ridge = .65*sin(a*6+.052*y*s)+ripple*max(0,cos(a))
        else:
            ridge = 1.31*sin(a*6+.104*y*s)+.75*cos(a*4-.081*y*s)
            ridge += .86*sin(a*9+.085*y*s)*exp(-((y-265)/31)**2)
        return x+ridge*sin(a),y,z+ridge*cos(a)

    if slot == 2:
        loft(thigh,'PuffedLeg',cloth,[(242,15,18,15*s),(260,19,22,16*s),
             (273,18,19,18*s),(284,16,17,19*s,2),(291,18,18,20*s,3),
             (302,18,18,21*s,4),(307,15,15,21*s,4)],5,24,folds)
        loft(shin,'KneeCuff',cloth,[(305,14,14,21*s,4),(313,17,18,23*s,3),
             (326,18,18,25*s,3),(334,15,15,25*s,2),(336,12,12,25*s,2)],2,16,folds)
        for i,(y,r,end,r2) in enumerate([(333,14,348,12),(348,11,355,10),
                                         (355,11,367,10),(367,8,377,7)]):
            loft(shin,'ShinBand',hinge if i%2==0 else edge,[(y,r-1,r-1,26*s),
                 (y+1,r,r,26*s),(end-1,r2,r2,26*s),(end,r2-1,r2-1,26*s)],1)
    elif pink:
        loft(thigh,'Shorts',coat,[(247,13,15,14*s),(264,14,17,16*s),
             (284,16,18,18*s),(292,17,17,18*s),(294,15,16,18*s)],4,24,folds)
        loft(thigh,'Tights',cloth,[(284,13,14,18*s),(305,11,12,19*s,4)])
        loft(shin,'Leggings',cloth,[(307,10,11,19*s,4),(320,11,12,21*s,3),
             (348,9,10,23*s),(355,9,10,24*s),(357,7,8,24*s)])
        loft(shin,'Calf',skin,[(354,6,6,24*s),(362,5,5,25*s),(378,4,4,26*s)])
    else:
        loft(thigh,'Breeches',cloth,[(245,13,15,15*s),(265,17,19,17*s),
             (286,16,18,19*s,3),(307,14,14,20*s,4)],5,24,folds)
        loft(shin,'Gather',cloth,[(307,14,14,20*s,4),(332,11,13,23*s,2),
             (357,14,15,25*s),(369,12,12,26*s),(374,8,8,26*s)],5,24,folds)
        loft(shin,'AnkleTrim',edge,[(372,9,9,26*s),(376,8,8,26*s),(379,6,6,26*s)])

    def turnout(x,y,z,a):
        return x+(.32*s-.09)*z,y,z

    top = material('Tabi','#cf9976',.55) if slot == 2 else (
        material('BareFeet','#d3a075',.5) if pink else shoe)
    loft(foot,'Instep',top,[(383,6,6,26*s),(391,7,7,26*s),
         (400,9,14,27*s,3),(410,14,21,29*s,9),(415,14,22,29*s,10),
         (420 if slot==2 else 417,13,21,29*s,10)],1,16,turnout)
    if slot == 2:
        for x,r in [(-7,5.5),(5,8.6)]:
            ball(foot,'SplitToe',top,((36+x)*s-3,415,27),(r,5,7),16)
    else:
        loft(foot,'Sole',sole if pink else trim,[(416,14,23,29*s,10),
             (418,15,24,29*s,10),(420,14,23,29*s,10)],1,20,turnout)
        if pink:
            for i in range(5):
                ball(foot,'Toe',top,((26+5*i)*s,413,32-i),(3.5-.23*i,4,6),8)
            loft(foot,'Strap',shoe,[(402,12,17,28*s,4),(406,14,22,29*s,7),
                 (408,14,23,29*s,8)],1,16,turnout)


def bake_recesses():
    """Short-range cosine-weighted visibility for the seams in the molded parts."""
    bpy.context.view_layer.update()
    meshes = [ob for ob in bpy.context.scene.objects if ob.type == 'MESH']
    points, triangles = [], []
    for ob in meshes:
        mesh = ob.data
        start = len(points)
        points.extend(ob.matrix_world @ v.co for v in mesh.vertices)
        triangles.extend(tuple(start+i for i in t.vertices) for t in mesh.loop_triangles)
    tree = BVHTree.FromPolygons(points, triangles, all_triangles=True)
    # A fixed Fibonacci sphere avoids random speckle between adjacent vertices.
    rays = []
    for k in range(48):
        z = (k+.5)/24-1
        r = math.sqrt(1-z*z)
        rays.append(Vector((r*cos(2.39996*k),r*sin(2.39996*k),z)))
    for ob in meshes:
        mesh = ob.data
        attribute = mesh.color_attributes.new(name='Cavity', type='BYTE_COLOR', domain='POINT')
        mesh.color_attributes.active_color = attribute
        reach = SCALE * (16 if ob.parent == head else 10)
        for v in mesh.vertices:
            normal = ob.matrix_world.to_3x3() @ v.normal
            origin = ob.matrix_world @ v.co + normal * (.26*SCALE)
            shadow = 0
            for ray in rays:
                weight = normal.dot(ray)
                if weight <= 0:
                    continue
                dist = tree.ray_cast(origin, ray, reach)[3]
                if dist is not None:
                    shadow += weight*(1-dist/reach)
            light = max(0, 1-shadow/10)
            attribute.data[v.index].color = (light, light, light, 1)


def export(slot):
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

    bake_recesses()
    bpy.ops.export_scene.gltf(export_vertex_color="ACTIVE", filepath=str(OUT/f'fighter_p{slot}.glb'), export_format='GLB',
        export_apply=True, export_yup=True, export_animations=False, export_cameras=False,
        export_lights=False, export_tangents=False, export_texcoords=True)


# Reuse the same neutral rig for all four exports. Every build starts empty.
for slot in range(1, 5):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    centers = {None: Vector()}
    filename = 'face.png' if slot == 1 else f'face_p{slot}.png'
    tone = ('#c37d4f','#c68b58','#e5c2c1','#efc5a6')[slot-1]
    paint(slot, [int(tone[i:i+2],16) for i in (1,3,5)], filename)
    face = material('Expression', filename, .51)
    skin = material('Vinyl', tone, .48)
    skin_shadow = material('SkinShadow', '#512c20', .66)
    mitt = material('Mitt', ('#cc935e','#261710','#ebd6c6','#291b14')[slot-1], .46)
    raven = material('Hair', '#190e09', .64 if slot == 1 else .51)
    lock = material('HairHigh', '#221510', .61 if slot == 1 else .49)
    coat = material('Jacket', ('#120b09','#b31513','#a44759','#1b3d9f')[slot-1], .415)
    cloth = material('Trousers', ('#130d0b','#ae2118','#692d22','#1d3884')[slot-1], .425)
    hinge = material('Joint', '#110b09', .50)
    edge = material('Piping', '#fde1bf', .48)
    ink = material('Recess', '#0d0808', .65)
    cream = material('Linen', '#d9c9bc', .52)
    trim = material('Fold', '#b7aaa4', .51)
    sash = material('Band', ('#3b302b','#500807','#9c8066','#9183ad')[slot-1], .445)
    shoe = material('Shoe', '#473419', .66)
    sole = material('Sole', '#30200e', .69)

    pelvis = part('Pelvis',None,(0,HIP,0))
    torso = part('Torso',pelvis,(0,230,0))
    head = part('Head',torso,(0,157,0))

    sculpt_head()
    if slot == 1:
        hair()
        jacket()
        loft(pelvis,'Yoke',cloth,[(233,24,18),(236,27,20),(244,30,21),
             (253,31,22),(262,24,17),(267,14,13),(268,6,8)],3)
        loft(pelvis,'Waistband',coat,[(233,26,20),(234,27,20),(238,27,20),
             (240,27.5,21),(242,27,20)],2)
    elif slot == 2:
        masked()
    else:
        wrap_outfit()
    for sign, label in [(1,'L'),(-1,'R')]:
        if slot == 1:
            arm(sign,label)
            leg(sign,label)
        else:
            alternate_arm(sign,label)
            alternate_leg(sign,label)
    export(slot)
