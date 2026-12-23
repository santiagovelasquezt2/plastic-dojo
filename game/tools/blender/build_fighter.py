"""Build the four selector outfits. Run in Blender 4.3 with Pillow.

Coordinates are in the left selector panel's 335-pixel ruler, centred at
x=160. y goes down, depth goes towards the viewer. No reference image I/O.
"""
import argparse
import math
import sys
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

    # At the jaw, a degree of longitude covers less surface than at the
    # temples. Paint in UV space and let the shading follow the sculpt.
    if slot in (3, 4):
        ling = slot == 3
        side = np.sign(angle)
        # Ling's chalky white base keeps only cool, localized blush.
        warm = .39 if ling else 1
        tint([142, 70, 49], .25*warm*spot(19, 145, 12, 10))
        if ling:
            tint([198, 115, 130], .13*spot(11, 112, 21, 10))
            tint([255, 231, 227], .5*spot(4, 107, 5, 6))
        else:
            tint([255, 240, 215], 1.0*spot(3, 111, 9, 7.46))
            tint([184, 102, 78], .37*spot(20, 116, 8, 16))
            tint([196, 120, 96], .3*spot(19, 130, 10, 20)*(1-side)*.5)
        tint([151, 68, 54], .48*spot(6, 133, 2.7, 4))
        tint([112, 39, 35], (.17 if ling else .31)*spot(0, 147, 10, 1.55))
        tint([164, 63, 63], (.2 if ling else .47)*spot(14, 120, 10, 4.25))
        tint([232, 118, 142] if ling else [214, 84, 97], (.5 if ling else .16)*spot(19, 131, 8, 5))
        tint([255, 233, 216], (.31+.18*side)*spot(14, 133, 11, 7.3))
        tint([255, 230, 206], (.29+.18*side)*spot(14, 142, 9, 6))
        tint([141, 66, 46], .45*warm*spot(2, 121, 7, 6))
        tint([255, 226, 212], .5*spot(1, 129, 3, 6))
        tint([171, 91, 71], .41*warm*spot(5, 130, 2.6, 5.8))
        if ling:
            tint([97, 43, 46], .83*spot(2,134.5,5.96,1.25))
            tint([82, 32, 26], .86*spot(4, 133.6, 1.55, .64))
            tint([255, 237, 238], .68*spot(3, 109, 4.6, 6.1))
            above_smile = np.clip((135-y)/3, 0, 1)
            tint([255, 220, 225], (.49-.19*side)*spot(14, 130, 8, 4)*above_smile)
        else:
            # Narrow bridge, soft wing shadows and a short underside.
            tint([151, 72, 46], (.34-.17*side)*spot(3.4, 127, 2, 6))
            tint([255, 213, 170], .67*spot(0, 129, 1.5, 5.3))
            tint([124, 53, 31], .61*spot(1, 135.5, 4.6, 1.16))
            tint([102, 45, 29], .57*spot(3.65, 134.9, 1.41, .61))
            tint([255, 214, 186], (.42+.29*side)*spot(15, 136, 11, 11))
            tint([255, 205, 174], .36*spot(3, 141, 10, 8))
            tint([243, 139, 116], .28*spot(17, 137, 9, 6))
            tint([255, 234, 209], .34*(1+side)*spot(12, 131, 7, 4))
            tint([134, 54, 33], .39*spot(2,135.4,5,.83))
            tint([146, 63, 42], .23*(1-side)*spot(4, 132, 2.24, 4.1))
            tint([255, 221, 188], .37*spot(1, 133, 2.15, 1.07))
        tint([119, 53, 43], (.65 if ling else .29)*spot(0, 155, 14, 3.8))
        tint([255, 213, 191], .8*spot(1, 150, 4, 2))
        brow = 114 + (.03 if ling else .047)*(x-14)**2 + .22*side
        # Soft, faint painted brows rather than graphic arches.
        tint([99, 56, 58] if ling else [129, 74, 48], (.72 if ling else .44)*spot(12,brow+(1.36 if ling else 2.4),7.2,.78))
        if ling:
            tint([246, 231, 232], .32*spot(10,133,12,6))
            tint([105, 51, 54], .51*spot(4,134,2.25,1.16))
            tint([185, 111, 129], .25*spot(16,129,8,3.9))
            tint([103, 40, 48], .4*spot(14,118,10,4.25))
            tint([222, 88, 113], .33*spot(23,127,6.7,5.9))
            tint([200, 92, 112], .2*spot(18,121,7.3,2.7))
            tint([95, 36, 32], .71*spot(24,125,7,26)*(1-side)*.5)
            # The shut lid bows up most of the way to the outside corner.
            lid = 122.58 + .042*(x-14)**2 - .28*side
            tint([214, 120, 138], .56*spot(15,lid-1.1,6.4,1.7))
            tint([74, 26, 36], np.minimum(1,1.59*spot(14,lid,5.76,.76)))
            tint([255, 222, 226], .45*spot(14,lid+1.4,6,.8))
            # Raised apples squeeze the outer eyes. The crease runs from
            # the nose wing to a dimple just beyond each corner of the grin.
            fold = 9+.83*(y-134)
            tint([120, 48, 57], .32*spot(fold,136.4,1.25,4.2))
            tint([255, 226, 221], .61*spot(fold+2.4,134,2.3,3.8))
            tint([113, 39, 43], .65*spot(11.3,139.9,1.19,1.5))
            seam = 141.67 - .009*x*x - .24*side*x/14
            tint([173, 18, 43], np.minimum(1,3.12*spot(0,seam+.88,8.03,3.48)))
            tint([98, 27, 42], np.minimum(1,2.52*spot(0,seam+.35,7.39,1.81)))
            tint([241, 216, 210], np.minimum(1,2.39*spot(0,seam-.31,7.47,1.29)))
            tint([235, 80, 101], .74*spot(2,seam-2.34,6.8,.86))
            for gap in (2.45, 5.5, 8.1):
                tint([118, 53, 51], .71*spot(gap,seam-.14,.45,1.14))
            tint([255, 152, 155], .88*spot(2,seam+3.57,5.5,.85))
        else:
            # Taper both canthi around a rising axis. Keep the catchlights
            # inside the openings even where the upper lid clips the iris.
            u = (x-14.3)/5.96
            edge = np.maximum(0,1-u*u)
            axis = 123.77 - 1.08*u + .37*side
            top = axis - 1.34*edge
            bottom = axis + 1.13*edge
            aperture = np.clip(np.minimum(y-top,bottom-y)*4,0,1)
            tint([115, 57, 42], .46*spot(16,top-1.4,7,2.26))
            tint([78, 28, 20], .78*spot(19.1,top+.4,2.85,2.58))
            tint([139, 65, 53], .52*spot(14,bottom+.35,6,.86))
            tint([235, 182, 145], aperture)
            iris = ((x-13.55)/2.25)**2+((y-123.65)/2.05)**2
            tint([167, 95, 69], aperture*np.clip((1.12-iris)*6,0,1))
            tint([255, 237, 203], aperture*np.clip((.86-iris)*6,0,1))
            tint([113, 57, 34], aperture*np.minimum(1,1.14*spot(13.55,123.25,.87,1.23)))
            tint([72, 23, 16], np.minimum(1,1.36*spot(15.3,top-.46,5.71,.91)))
            tint([255, 253, 236], aperture*np.minimum(1,2*spot(13.55-.65*side,123.73,.86,.76)))
            # Cupid's bow, tucked corners and the rolled edge of the bottom lip.
            seam = 144.45 - .47*np.exp(-((x-3)/2.2)**2) + .003*x*x
            tint([157, 62, 64], np.minimum(1,2.17*spot(0,seam+.06,8.43,2.83)))
            tint([92, 28, 29], .9*spot(9,seam,1.82,1.32))
            tint([206, 109, 101], .96*spot(3,seam-1.43,4.5,1.19))
            tint([232, 147, 136], np.minimum(1,1.65*spot(0,seam+1.72,5.4,1.27)))
            tint([82, 23, 22], np.minimum(1,1.26*spot(0,seam,8.3,.57)))
            tint([255, 220, 196], .64*spot(2,seam+1.5,2.85,.72))
            tint([123, 53, 32], .5*spot(0,148,5,1))
    elif slot == 2:
        tint([104, 37, 12], .47*spot(13, 118, 36, 16))
        tint([72, 20, 9], .53*spot(13, 122, 12, 4))
        tint([194, 117, 70], .52*spot(14,126,6,1.48))
        tint([30, 12, 7], np.minimum(1,1.62*spot(12,117-.285*(x-12),8.4,2.1)))
        # Soft specular on the nose bridge between the brows.
        tint([214, 146, 102], .38*spot(0,121.5,2.4,3.2))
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
        # The set mouth dips only at its corners. F 79 also resolves two
        # small raised highlights in the centre of the compressed lip.
        seam = 140.91 + .006*x*x + .62*np.exp(-((x-11)/2.6)**2) + .012*x*np.sign(angle)
        tint([78, 26, 13], np.minimum(1,.63*spot(0,seam-.84,9,.94)))
        tint([210, 130, 86], .97*spot(0,seam+1.62,9,1.49))
        tint([53, 17, 11], np.minimum(1,1.46*spot(0,seam,11.1,.63)))
        tint([68, 18, 12], .45*spot(12,142.5,1.58,1.32))
        tint([250, 173, 116], .72*spot(2.1,seam-.83,2.35,.76))
        tint([255, 188, 146], .86*spot(2.5,seam+1.12,2.16,.69))
        tint([247, 174, 125], .81*spot(1.5,149,3,2.3))
        tint([85, 33, 18], .34*spot(11+.34*(y-138),139,1.12,3.62))
        tint([241, 184, 143], .24*spot(15,129,7.24,3.71))
        tint([145, 46, 19], .48*spot(17,137,10,12)*np.clip(-angle*2,0,1))
        tint([44, 14, 7], .94*spot(0,153.5,20,2.95))
        tint([126, 48, 26], .63*spot(22,136,7,11))
        tint([75, 23, 10], .71*spot(5,133.8,3,.89))
        tint([208, 124, 82], .56*spot(6,131.6,4,1.5))
    # Keep a trace of pigment variation beneath the clear plastic.
    detail = np.random.default_rng(713)
    def mottling(width, height):
        noise = detail.standard_normal((height, width), dtype=np.float32)
        return np.asarray(Image.fromarray(noise).resize((w,h), Image.Resampling.BICUBIC))

    if slot == 1:
        jaw = spot(18,148,12,8) + .74*spot(0,151,15,5)
        shadow = jaw + .78*spot(6,137.6,6,1.85) + .4*spot(18,140,7,6)
        flecks = np.maximum(0, mottling(241,82) - .45)
        tint([41, 25, 21], np.minimum(.7, shadow*(.12+.09*flecks)))
        # Deeper brow-ridge shadow in place of a heavy painted eye outline.
        tint([65, 20, 10], .48*spot(11,119.15-.2*(x-12),12,4.2))
        # Crisp chin goatee below the compressed lip.
        tint([36, 15, 8], .57*spot(0,152.2,5.5,2.73))
    clean = .18 if slot <= 2 else .11
    rgb += (clean * front * (3.6*mottling(82,34) + (5 if slot >= 3 else 6.8)*mottling(181,83)))[:,:,None]
    rgb += rng.normal(0, 1.4*clean, (h, w, 1))
    img = Image.fromarray(rgb.clip(0, 255).astype('uint8'))
    d = ImageDraw.Draw(img)

    for side in ((-1, 1) if slot <= 2 else ()):
        def uv(a, b):
            return (round(w*(.5 + side*math.asin(a/28)/(2*pi))), round((b-85)*h/72))

        def patch(color, *points):
            d.polygon([uv(*p) for p in points], fill=color)

        def dot(cx, cy, rx, ry, color):
            patch(color, *((cx+rx*cos(i*pi/18), cy+ry*sin(i*pi/18)) for i in range(36)))

        if slot == 2:
            patch('#642815',(7,124),(14,122),(18,121),(14,123.6),(10,124.5))
            patch('#dca887',(8.5,123.6),(12,122.7),(16.5,122.1),(13.5,123.3),(10.5,123.9))
            dot(12,123,1.17,.87,'#2e0f09')
            dot(11.6,122.75,.61,.48,'#f7e2cc')
            continue
        # One narrow visible strip under each heavy lid.
        patch('#5a3222', (5,122), (10,119), (16,118), (21,120), (15,124), (8,124))
        patch('#c6976b', (7,122.7), (12,120.86), (18.5,120.1), (16,122.4), (12,123.2))
        dot(12.9,121.95,1.83,1.37,'#1d0e0b')
        dot(12.5,121.86,.85,.68,'#fff1dc')
        patch('#3a1d13', (6,122), (10,120.3), (16,119.3), (19.5,119.8),
              (16,120.75), (11,121.5))
        patch('#6a3a26', (7,124), (14,123.6), (19,122), (15,124.1), (10,124.5))
        patch('#26130d', (2,119), (8,116.4), (17,114.5), (22,115),
              (24,116.4), (18,116), (12,117), (5,120), (3,120.4))
        for i in range(9):
            a = 3+i*1.85
            b = 117-(a-3)*.14
            patch('#23100a', (a,b+.48), (a-.45,b-.91), (a+2,b+.1))
        dot(5,133.6,1.32,.51,'#35190e')
    img.filter(ImageFilter.GaussianBlur(2.9 if slot <= 2 else 1.45)).resize((512,512), Image.Resampling.LANCZOS).save(TEX / filename)
    if slot != 1:
        return

    # Shared micrograin breaks up the vinyl reflections.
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
    if name == 'Neck' and slot <= 2:
        lining = skin_shadow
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
    if slot >= 3:
        # The underside tucks back behind the chin into the neck. Close the
        # final rings inside the stem, retaining the full 72 px cranial span.
        profile[-3:] = [(151,14,12,9),(153,10,9,9),(155,8,7,4),(157,1,1,1)]
    lower_lid = (1.8, 1.85, 1.05, .76)[slot-1]
    rows,vs = [],[]
    # Concentrate rings around the eyes and lips. The red mask covers
    # the nose and jaw so it needs less underlying relief.
    for y,rx,rz,cz in spline(profile,2 if slot==2 else 5):
        row = []
        # Roll the underside up to the peg, leaving both end rings fixed.
        chin = 0
        if slot == 3:
            chin = -1.98*exp(-((y-151)/9.3)**2)*min(1,(157-y)/3)
        elif slot == 4:
            chin = 1.85*exp(-((y-153)/7)**2)
        elif slot == 1:
            chin = -.87*exp(-((y-144)/10.5)**2)*min(1,(157-y)/5)
        for i in range(72):
            a = (i/36-1)*pi
            a -= .45*sin(a)
            x = rx*sin(a)
            z = cz + rz*cos(a)
            if cos(a)>0:
                q = abs(28*sin(a))

                def g(u,v,b,c):
                    return exp(-((q-u)/b)**2-((y-v)/c)**2)

                lips = 1.04*g(1,139.5,7.6,1.65) + .59*g(2,135.3,7.8,1.3) if slot == 3 else 0
                # Brow ridge, orbit, lower lid, cheek, bridge and alae.
                z += (.92 if slot >= 3 else 1)*(cos(a)**.6)*(2.4*g(15,116-.1*(q-6),14,3.8)
                      - (1.4 if slot>=3 else 2.6)*g(13,121,9,3.6) + .8*g(12,121.5,6,1.4)
                      + lower_lid*g(13,125-.12*(q-8),9,1.8) + 3.35*g(18,129,9,6)
                      + 4.9*g(0,125,4.5,8) + 5*g(0,131.5,6.2,3.3)
                      + 3.7*g(6.6,132,3.35,2.6) - 1.3*g(5.5,134,1.65,1)
                      + 2.5*g(0,140,15,5) - .58*g(10+.42*(y-137),138,1.7,4)
                      + lips + 2.75*g(0,150,12,4.2) - .59*g(0,149,2,2))
                if slot == 3:
                    # Fuller, rounder apple cheeks and a tighter grin groove.
                    z += 2.48*g(18,131,9,6) - .97*g(11,136,2,2) - 1.5*g(0,124,4.5,7)
                    z -= .51*g(0,137-.012*q*q,8.7,1.36) + .73*g(9+.83*(y-133),135,1.6,3.9)
                elif slot == 4:
                    z -= 2.81*g(6.6,132,3.35,2.6) + 2.86*g(0,131,7,3.5)
                    z += 1.1*g(5.5,134,1.65,1) + .96*g(0,125,2.55,7)
                    z += 2.48*g(0,133.5,4.35,3.1) - 1.49*g(15,116,11,4) - .45*g(0,125,2.55,7)
                    z += 2.1*g(16,134,9,7) + 1.48*g(20,141,10,9)
                    z += .88*g(2.5,141.35,7,1.32) + 1.04*g(0,144.7,7,1.5)
                    z += .9*g(0,151,8,3) - .59*g(13,125,9,2)
                    z += .88*g(14,122.4,7,2.1) - .48*g(15,120,9,1.8)
                elif slot == 1:
                    z += .55*g(1,139.5,7,1.34) + .78*g(0,142.1,8,1.32)
                    z += 1.7*g(11,118-.28*(q-9),10,2.5) - .48*g(12,121,7,2.2) - .89*g(1,116,2,5)
                    z += .63*g(4,131,3,2.4) - .38*g(12,142,2,2)
                    z += -.85*g(6.4,132,2.6,2.4) + .55*g(0,131.3,2.6,2.6)
                    z += 1.12*g(0,148,8,2.8) + 1.18*g(0,126,3.45,7)
                    z += 1.21*g(0,132,4.73,2.43) - .49*g(5,133,3,2)
            # Tighten the head in plan while preserving the 72 px skull ruler.
            width = .97 + .043*max(0,min(1,(y-121)/19))
            if slot >= 3:
                width = (1.03 if slot == 3 else .985) - max(0,y-131)*(.0062 if slot == 3 else .008)
                if slot == 3:
                    width -= .04*exp(-((y-143)/7)**2) + .06*exp(-((y-150)/5)**2)
                    width -= .043*exp(-((y-137)/7)**2)
                else:
                    width += .032*exp(-((y-142)/8)**2) - .066*exp(-((y-151)/4)**2)
            if slot == 1:
                width -= .063*exp(-((y-137)/10)**2) + .105*max(0,min(1,(y-140)/10))
            # Place the moulding on the fixed neck peg with a slight yaw.
            turn = (1.56, 1.48, 1.66, .46)[slot-1] * max(0,cos(a))
            row.append((width*x+turn, y+chin, .95*z))
        rows.append(row)
        paint_y = y+2.25*sin(pi*(y-85)/72)
        if slot == 3:
            paint_y += 3.23*exp(-((y-140)/8.1)**2)
        vs.append(min(1,(paint_y-85)/72))
    grid(head,'PaintedFace',face,rows,uv_y=vs,uv_x=[
        i/72-.45*sin((i/36-1)*pi)/(2*pi) for i in range(73)])
    for s in (-1,1):
        if slot == 2:
            sweep(head,'Ear',skin,[(26*s,132,0,1),(28*s,126,1,3),
                  (30*s,119,1,2.85),(31*s,116.6,0,1.62),(31*s,116,0,.5)])
            continue
        ball(head,'Ear',skin,(26.6*s,126,0),(5.25,8,4))
        ball(head,'Concha',skin if slot >= 3 else skin_shadow,(27.6*s,125,2.35),(3.2,5.5,2))
        sweep(head,'Helix',skin,[(28*s,122,4,1),(31*s,122,4,1.2),
              (31*s,126,4,1),(29*s,130,4,.55)])
    neck = (10,11,11) if slot >= 3 else (13,12,13)
    joint(head,'Neck',skin,neck,85,1.1,axis=(0,-1,0))
    if slot == 3:
        loft(torso,'NeckRing',ink,[(158,11,16),(158.7,12,17),(159.15,11,17)],2,28)
    stem = 11 if slot >= 3 else 13
    loft(torso,'NeckStem',skin,[(158,stem,14),(160,stem+1,14),
          (165,15,15),(171,20,17)],1)


def hair():
    # A swept hairline with a part above the left eyebrow. Rotate the
    # comb ridges as they approach the hem, then bury the return in the head.
    def fringe(x,y,z,a):
        t = y/100
        flow = a-1.03*t
        lift = 11.6*exp(-((a+.49)/.27)**2)
        hem = 111.7 + 9*(1-cos(a)) - lift + 1.81*sin(5*a) - 2.1*exp(-((a-.53)/.3)**2)
        hem += 2.16*exp(-((a-.23)/.32)**2)
        hem += .95*sin(17*a)+.67*sin(26*a+.8)
        ridge = (.58*sin(13*flow)+.31*cos(23*flow)+.17*sin(41*flow))*abs(sin(pi*t))**.5
        return (x-2.5+ridge*sin(a),
                82+33*t+(hem-115)*t**2+(-2.1+3.1*sin(a)+1.6*sin(a)**2)*sin(pi*t),
                z+ridge*cos(a)+.44*sin(pi*t)+1.25*exp(-((flow+.63)/.23)**2)*sin(pi*t))

    loft(head,'Crown',raven,[(75,3,4,-3,-4),(77,14,12,0,-4),(84,23,23,2,-4),
         (95,32,32,2,-5),(105,34,30,2,-5),(113,30,26,1,-5)],4,48,
         lambda x,y,z,a:(x,y+max(0,y-90)*(.85-.68*cos(a))+.68*sin(16*a-.31*y),
                         z+.62*cos(19*a-.31*y)-6*exp(-((a+.49)/.31)**2-((y-108)/9)**2)))
    loft(head,'Fringe',lock,[(0,3,3),(6,17,15),(23,29,25),(51,36,30),
         (73,38,31),(89,37,29),(98,35,27),(100,31,26),(97,26,21)],4,112,fringe)
    # Overlapping, flattened locks fan out from the part. The turning
    # leading edge is thicker than the fine, uneven points over the eyes.
    for j,(x,end,w) in enumerate([(-8,108,.81),(-4,113,1.82),(1,117,3.4),
            (6,118,6.2),(10,117,2.1),(15,116.4,5.55),(19,114,2.2),
            (23,116,2.1),(28,116,2.4),(32,118,2.5),(38,120,2.3)]):
        start = x*.6-13.5
        depth = 32.1-.014*(x-4)**2+.8*sin(4*j)
        sweep(head,'Feather',lock if j%3 else raven,[
              (start-3,87,17,.6,.4),(start,94,26-.013*start**2,w*.87,.94),
              (x-10,104,32.4-.013*(x-10)**2+1.28*sin(4*j),w,1.35),
              (x-4,end-4,depth+.78,.56*w,1.14),
              (x,end,depth-.64,.035,.035)],steps=3,n=10,flute=.055)
        for k in (-1,1):
            sweep(head,'Filament',lock,[(x-15,98,depth-3,.7),
                  (x-10+k,106,depth+.1,.42),(x-4+k,end-3,depth+.9,.46),
                  (x+2+2*k,end+1.4*sin(5*j+k),depth,.035)],steps=2,n=5)
    # A short second tier breaks the straight diagonal over the right brow.
    for j in range(6):
        x = 10+j*4
        z = 32-.014*(x-4)**2
        sweep(head,'Point',lock,[(x-14,95,z-4,1),(x-10,104,z+1.5,1.85),
              (x-4,111+sin(j),z+1.1,1),(x+2,115+1.43*sin(j*4),z+.26,.045)],n=7)
    for j in range(7):
        sweep(head,'Spur',raven,[(-12+j*2,79+j,7,1),(2+3*j,74+j,8,1.24),
              (12+2*j,75+j*1.2,8,.83),(17+2*j,74+j*1.93+sin(5*j),6,.05)])
    # UV island left of the main tile carries the tapered strand cutout.
    # Keep these wisps in Fringe so they leave with the rest of the hair.
    for start,mid,end in [
            ((-29,123,11),(-32,137,9),(-36,155,7)),
            ((-27,132,11),(-29,146,8),(-28,161,5)),
            ((28,97,19),(35,108,14),(43,117,10)),
            ((29,106,20),(35,117,16),(42,124,9)),
            ((-6,100,32),(0,111,32),(10,120.5,30)),
            ((3,98,31),(11,110,30),(18,119,27)),
            ((30,107,16),(36,115,14),(42,126,10))]:
        rows = []
        for t in np.linspace(0,1,9):
            x,y,z = (1-t)**2*np.array(start)+2*t*(1-t)*np.array(mid)+t*t*np.array(end)
            width = 3.1-.9*t
            rows.append([(x-width,y,z),(x+width,y,z)])
        grid(head,'Strands',lock,rows,False,uv_x=[-2,-1])
    # Fine descending tips break up the broader overlapping sweeps.
    for path in [
        [(-17,93,26,1),(-15,102,29,2),(-12,107,28,1),(-9,110,27,.08)],
        [(-21,94,23,1),(-23,104,24,1.6),(-23,109,24,.9),(-21,112,24,.08)],
        [(-35,107,7,1),(-36,122,8,3),(-32,138,7,2),(-37,148,6,.1)],
        [(-31,117,10,1),(-30,132,8,2.6),(-30,143,11,1.8),(-33,156,9,.1)],
        [(-33,107,5,1),(-35,122,5,2.8),(-33,131,3,1.65),(-39,142,4,.1)],
        [(28,98,16,1),(34,110,14,3.5),(37,118,11,2.3),(44,123,8,.1)],
        [(-25,96,16,1),(-29,109,18,2),(-30,121,14,1.4),(-24,142,13,.06)],
        [(31,109,12,1),(32,122,10,2),(28,139,8,1.5),(24,153,6,.1)]]:
        sweep(head,'Flyaway',raven,[(x,y-2.4 if abs(x)<22 else y,
              z+(3.55 if abs(x)<22 else 1.5),r*(.6 if abs(x)<22 else .69)) for x,y,z,r in path])
    for i in range(6):
        sweep(head,'Tip',lock,[(-12,79,4,1),(2,71.5+i*.81,5+i,.38),
              (8+i,71.26+1.02*i+sin(i*4),4+i,.41),(12+i*2.25,71.85+1.63*i,4,.08)],steps=3)
        sweep(head,'Tip',raven,[(24,94+i*2,14,1),(34,101+i*2.7,12,1.25),
              (38,107+i*2.48,11,.47),(42+2*sin(i*4),112+i*2.7,10,.04)])
    for k in range(13):
        x = -33+.83*k
        sweep(head,'Wisp',lock,[(x,113,10,1.4),(x-1,131,9,1.08),
              (x-2,135+k,9,.66),(x-3+3*sin(k),142+1.29*k+6*sin(3*k),7,.1)])
    for s in (-1,1):
        # Stagger the tips over the ears and along the back of the collar.
        for i,tip in enumerate((153,164,159,169,164,170,167)):
            tip -= 12 if s < 0 else 4
            x = (32-i*2)*s
            z = 4-i*5
            sweep(head,'Nape',lock if i == 1 else raven,
                  [(x*.9,98,z,3),(x,114,z,5,7),(x*.94,133,z,4,6),
                   (x*.87,tip-9,z-2,3,3.8),(x*.93+s*sin(i*4)*4,tip+s*2,z-4,.1)],n=8)
        for i in range(3):
            x = s*(25+3*i)
            sweep(head,'SideLock',raven,[(x,107,14,3),(x+2*s,126,12,3),
                  (x-s,138+i*3,11,1.95),(x-s*(6-i),155-i*4+5*s,9,.13)])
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
    profile = [(150,22,21,.72,-1),(151,22,21,.71,-1),(157,21,20,.51,0),
        (163,21,20,.37,0),(168,32,22,.283,0),(173,38,23,.232,0),
        (182,37,25,.243,0),(192,36,26,.255,0),(200,33,24,.324,0),
        (208,31,22,.38,0),(217,30,21,.46,0),(225,30,20,.55,0),
        (233,31,21,.64,0),(242,33,23,.739,0),(243,32.8,22.9,.75,0)]
    rows = []
    for y,w,d,opening,dz in spline(profile,2):
        row = []
        opening *= .96+.02*max(0,y-200)/43+.21*exp(-((y-163)/7)**2)
        for i in range(33):
            a = opening+(2*pi-2*opening)*i/32
            fold = (1.8*sin(a*8+.08*y)*exp(-((y-176)/9)**2)
                    + 1.49*sin(a*9-.071*y)*exp(-((y-229)/20)**2))
            row.append(((w+fold)*sin(a), y, (d+fold)*cos(a)+dz))
        rows.append(row)
    # From the right lapel, around the back and up the opposite edge.
    shell = grid(torso,'SplitCollar',coat,rows,False)
    solid = shell.modifiers.new('Turned lining','SOLIDIFY')
    solid.thickness = SCALE*1.25
    binding = material('Lapel','#998679',.58)
    for i in (0,-1):
        path = [(*r[i],1.05+.12*sin(r[i][1]*.61)) for r in rows]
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
    ink_white = material('BrushInk','#a89e9d',.68)
    for stroke in [[(5,0),(3,3),(0,5)],[(3,3),(8,1),(7,4),(2,8)],
                   [(1,5),(4,4),(7,7)],[(1,9),(5,7),(9,7)],[(1,12),(5,10),(9,10)],
                   [(5,8),(4,13),(0,17)],[(4,12),(7,15),(10,16)]]:
        path = []
        for i,(u,v) in enumerate(stroke):
            y = 170+.89*v
            row = min(rows,key=lambda r:abs(r[0][1]-y))
            x = .93*u-24
            left,right = sorted((p for p in row if p[2]>0),key=lambda p:abs(x-p[0]))[:2]
            z = left[2]+(x-left[0])*(right[2]-left[2])/(right[0]-left[0])
            path.append((x,y,z+.95,1.25 if i<len(stroke)-1 else .6))
        sweep(torso,'Brush',ink_white,path,axis=(0,0,1),steps=2,n=6)


def make_fist(hand,s,x,y):
    # The four folded fingers overlap the broad lower palm. Only the index
    # curl and a short recessed pocket beneath the tucked thumb face camera.
    def at(u,v,z):
        return x+s*u,y+v,z

    def curve(label,points):
        finger = skin if (slot == 4 or (slot == 2 and label == 'Knuckle')) else mitt
        sweep(hand,label,finger,[(*at(u,v,z),r) for u,v,z,r in points])

    palm = [(y+2,6,6,x),(y+8,8,8,x),(y+18,12,11,x+s),
            (y+31,17.5,15,x+1.5*s),(y+40,17.6,16,x+1.7*s),
            (y+46,14,13,x+2*s),(y+47,9,9,x+2*s)]
    if slot == 4:
        # Kaito's fingerless glove runs diagonally down the outside of the fist.
        loft(hand,'Palm',skin,palm,3)
        # Follow the palm all the way round, then turn the hem inwards.
        profile = np.array(spline(palm,3)).T
        def cuff(u,v,z,a):
            outside = max(0,s*sin(a))
            end = 22 + 11*outside**2 + 3*max(0,-cos(a))
            height = y+2+(end-2)*v
            rx,rz,cx = [np.interp(height,profile[0],p) for p in profile[1:]]
            roll = 1.06 + .57*sin(12*v+.5*sin(a))
            return cx+u*(rx+roll),height,z*(rz+roll)
        loft(hand,'Mitt',mitt,[(0,1.12,1.12),(.16,1.03,1.03),(.5,1,1),(.89,1,1),
             (.99,1,1),(1,.87,.87)],3,32,cuff)
    else:
        if slot == 2:
            # Gathered leather just below the wrist, with the palm turned
            # back to expose the knuckle and separate folded fingers.
            palm = [(y+2,7,6,x),(y+8,9,8,x),(y+12,8,7,x),
                    (y+22,14,12,x+s),(y+31,17,12,x+2*s),
                    (y+38,16,11,x+3*s),(y+42,13,9,x+3*s)]
        loft(hand,'Palm',mitt,palm,3)
    for j in range(4):
        z = (6.7 if slot == 4 else 8)-5.4*j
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
            rotation = Matrix.Rotation((.39,.24,.39,.35)[slot-1]*s, 4, 'Z')
            scale = (.99, .957, .95, .975)[slot-1]
            piece.data.transform(rotation @ Matrix.Diagonal((scale,scale,1,1)))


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
        return x-2*(y-222)/36,y-.18*s*x-1.6*s*(y-222)/36,z+1.13*sin(a*6+.11*s*y)+.58*cos(a*9-.067*y)

    loft(lower,'BellSleeve',coat,[(225,8,8,51*s),(222.5,9,9,51*s),
        (222.5,11.5,11.5,51*s),(225,12.5,12.5,52*s),(239,16,16,55*s),
        (247,18.7,18.7,57*s),(249,18.9,18.9,57*s),(249,16,16,57*s)],
        3,24,sleeve_cut)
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
        f = 1.58*f*max(0,cos(a))+1.03*sin(6*a+y*.056*s)+.48*sin(9*a-.042*y*s)
        # Carry a shallow off-axis fold from knee to the bias-cut hem.
        t = max(0,min(1,(y-KNEE)/52))
        f += t*(1.1*sin(4*a+.042*y+s)+.55*cos(3*a-.04*y))
        return x+f*sin(a),y-t*(1.4*s-.085*s*x+1.15*sin(a*3)),z+f*cos(a)

    loft(thigh,'Breeches',cloth,[(HIP-4,11,14,16*s),(HIP+5,14.5,19,16*s),
         (265,16.5,19,17*s,1),(278,15.8,18,18*s,2),(294,15,16,19*s,3),
         (KNEE-2,15.45,15,19*s,4),(KNEE,15.45,14.5,19*s,4)],4,24,crease)
    loft(shin,'Flare',cloth,[(KNEE,15.45,14.5,19*s,4),(KNEE+2,15.5,15,19*s,4),
         (324,16.1,17,20*s,3),(340,19,19,22*s,2),(354,21.6,22,25*s,1),
         (357,21.7,22,25*s,1),(358,20,20,25*s,1),(358,17,18,25*s,1)],4,24,crease)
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
    binding = material('Brim','#a56335',.413)
    # Stagger the weave across alternating rows, with variation in both dyes.
    rng = np.random.default_rng(176)
    v,u = np.indices((256,512))
    warp = np.sin(.74*u+.51*np.sin(.18*v))
    weft = np.sin(1.85*v+.32*np.sin(.17*u))
    weave = 5*warp*weft + 3*weft + rng.normal(0,4,u.shape)
    weave += np.asarray(Image.fromarray(rng.normal(0,3.5,(35,84)).astype('float32')).resize((512,256)))
    dye = [114,56,18] + weave[:,:,None] + (27*np.clip((47-v)/4,0,1)
           - 10*np.exp(-((v-47)/2.3)**2) - 6*np.exp(-((v-126)/3)**2))[:,:,None]
    Image.fromarray(dye.clip(0,255).astype('uint8')).save(TEX/'weave.png')
    straw = material('Straw','weave.png',.586)

    def brim(x,y,z,a):
        ripple = .08*sin(17*a+.41*y)+.08*cos(29*a-.19*y)
        return .993*x-1,y+.051*x-.089*z+.64+ripple*2.21,z

    loft(head,'ConicalHat',straw,[(63.4,.22,.22),(68,5.61,5.61),(75,15.2,15.2),
         (83,28,28),(94,49,49),(101.4,65,65),(105.4,74,74),(107.6,81,81),
         (109,81,81),(109,75,75),(103,59,59),(92,35,35),(89,26,26)],2,96,brim)
    # A lacquered tip and rolled lower lip share the binding finish.
    loft(head,'Finial',binding,[(63.2,.21,.21),(66.7,4.6,4.6),(72,11.85,11.85),
         (74,14.72,14.72),(74.5,14.72,14.72),(75,13,13)],1,64,brim)
    loft(head,'BrimBinding',binding,[(106.68,77.4,77.4),(107.32,81.6,81.6),
         (108.45,82.24,82.24),(109.66,82.35,82.35),(110.68,81.3,81.3),
         (110.8,79,79),(109,77,77)],1,96,brim)
    loft(head,'Lip',binding,
         [(108.8,82.2,82.2),(109.6,82.46,82.46),(110.42,81.94,81.94)],1,96,brim)
    mask = material('RedSilk','#db2017',.436)
    def drape(x,y,z,a):
        edge = (1-exp(-(x/14)**2))*max(0,139-y)*.64
        ridge = 3.78*exp(-(x/10)**2-((y-133)/16)**2)
        gather = sin(7*a+.11*y)*.61+.51*cos(4*a-.24*y)
        return x*.962+.74,y+edge+.39*sin(3*a)+.76*exp(-((y-124)/5)**2),z+(ridge+.35*gather)*cos(a)
    loft(head,'Mask',mask,[(123.6,24.6,24.8,0,2),(125.6,26.9,27.4,0,2),(132,27.5,27.8,0,3),
         (140,25,25,0,4),(148,20.3,21,0,5),(153,16,18,0,5),(155,14,16,0,6)],3,36,drape)

    def vest(x,y,z,a):
        crease = y-202-.42*abs(x)+1.3*sin(a*4)
        tuck = 1.54*exp(-(crease/4.2)**2)-1.31*exp(-((crease+4)/3.4)**2)
        billow = 1.6*sin(a*6+y*.058)+1.11*cos(a*11-y*.046)
        chest = 2.7*exp(-((abs(x)-16)/12)**2-((y-188)/11)**2)
        return x,y,z+cos(a)*(billow+chest+tuck)
    loft(torso,'Vest',coat,[(159,16,15),(162,22,18),(169,34,22),(174,39,24),(182,39,25),
         (195,37,26),(208,33,22),(222,32,21),(225,31,20)],4,36,vest)
    joint(torso,'Waist',sash,(26,12,18),81,1.25,axis=(0,-1,0))
    loft(torso,'Belt',sash,[(223,31,20),(225,32,21),(229,31,21),(231,28,20)])
    loft(pelvis,'WaistRoll',coat,[(231,26,19),(235,31,21),(243,33,23),
         (246,32,22),(246,28,19)])
    loft(pelvis,'Seat',cloth,[(244,31,19),(251,34,19),(259,30,16),(268,12,10)])


def pinned_hair():
    # G 34. Two side lobes, high roll, exposed pins and short temple wisps.
    brass = material('Pins','#d9a04d',.38)
    bevel = material('Antique brass','#b57829',.397)
    bone = material('CarvedIvory','#f6d999',.39)
    # A broad combed front roll down to the scalloped hairline. A smaller
    # knot sits on top of it, set back from the roll.
    def roll(x,y,z,a):
        t = min(1,max(0,(y-75)/33))
        base = min(131, 95.2 + 59*(1-cos(a)) + 3.25*exp(-(x/4)**2) + .57*sin(17*a))
        billow = .4*sin(9*a+.11*y) + .26*sin(16*a-.07*y)
        # Combed vertical strand ridges catch the strip light down the dome.
        billow += .76*cos(31*a+.3*sin(y*.12)) + .3*cos(47*a)
        return (x, y+(base-108)*t*t,
                z+billow*sin(pi*t)+1.5*exp(-((y-86)/4.35)**2))
    # The tall front dome tapers up into a second, narrower crown dome.
    loft(head,'Coil',lock,[(68,4,4),(70,14,12),(74,23,21),(81,30.5,28),
         (92,35.5,32),(101,36,33),(106,34,29),(108,32,25),(106,28,19)],3,88,roll)
    def knot(x,y,z,a):
        return x, y, z+.72*cos(23*a+.2*y)
    loft(head,'Topknot',lock,[(61.5,2,2,0,-4),(62.6,10,7,0,-4),(65,16.5,11.5,0,-4),
         (70,21.2,15,0,-3),(76,25,18,0,-2),(81,25,18,0,-2)],3,44,knot)
    for s in (-1,1):
        # Wide side puffs flare out horizontally beneath the front roll.
        # Tucked high and tight against the temples, no droop below the ear.
        sweep(head,'SideRoll',raven,[(s*10,88,10,10),(s*25,96+s,9,11.7),
              (s*34.6,102+2*s,4,10.89),(s*36,110+2*s,3,9.24),(s*32,118+s,2,7.55),
              (s*30,125,1,6.1),(s*24,136,1,1.6)],steps=3,n=23,flute=.044)
        sweep(head,'Twist',lock,[(s*22,91,17,3),(s*34,99,14,3.6),
              (s*38,106,10,3.6),(s*33,112,11,1.8),(s*28,117,12,.3)],n=10)
        sweep(head,'Wisp',lock,[(s*30,106,15,3),(s*28,120,14,1.83),
              (s*26,136,11,1.05),(s*24,150+s,11,.31)],n=9)
        sweep(head,'Curl',raven,[(s*35,113,10,1.9),(s*32,125,11,1.55),
              (s*29,132,12,1.14),(s*25,136,12,.1)],n=8)
        # Tiny linked drops catch light against the temple wisps.
        ball(head,'Stud',bone,(s*26.5,132,13),(1.27,1.47,1.1))
        sweep(head,'Earring',brass,[(s*26.5,132,13,.49),(s*26,140,13,.39),
              (s*25,148+s,13,.43)],n=8)
        ball(head,'Drop',brass,(s*25,148+s,13),(.85,1.88,.85))
    # Two skew pairs, measured at the outer ferrules in G 34. The shafts
    # run behind the rolls. Only the exposed ends have the wider gold cap.
    for x,y,dy in [(-71,89,-.06),(-55,140,.65),(62,79,-.425),(65,105,-.075)]:
        step = 1 if x > 0 else -1
        sweep(head,'Hairpin',brass,[(x-step*d,y-d*dy,-8,r) for d,r in
              [(43,1.4),(13,1.76),(4,2.01),(0,2.2)]],axis=(0,0,1),n=10)
        # Flattened paddle and an inset ivory facet with a short bevel.
        sweep(head,'PinTip',bevel,[(x-step*d,y-d*dy,-8,w,h) for d,w,h in
              [(7,1.6,2),(5,2,2.91),(-2,2,3.23),(-3.4,1.44,2.6)]],axis=(0,0,1),steps=1,n=8)
        sweep(head,'Inlay',bone,[(x-step*d,y-d*dy,-6,.62,r) for d,r in
              [(4.6,.92),(3.4,1.41),(-1.3,1.63),(-2,1.04)]],axis=(0,0,1),steps=1,n=6)


def blonde_hair():
    # G 43. The bun loops up behind the high part and long swept fringe.
    gold = material('Blonde','#d39a50',.485)
    # The knot and swept fringe are continuous surfaces. Flow the comb
    # lines down to the temple without casting shadows between thin shells.
    loft(head,'Bun',gold,[(64,2,2,-6,-10),(65.7,8,7,-6,-10),(69,14,13,-6,-10),
         (75,18,15,-6,-10),(81,17,13,-6,-10),(85,12,10,-6,-10)],3,52,
         lambda x,y,z,a:(x,y,z+.56*sin(14*a+.32*y)))

    def parting(x,y,z,a):
        t = y/100
        flow = a+1.53*t
        # The part peaks above the right brow, with the heavier sweep
        # dropping to the left. Roll the hem in towards the skull.
        hem = 118 - 27*exp(-((a-.36)/.63)**2) - 4.85*exp(-((a+.92)/.61)**2)
        hem += 1.5*sin(a*3) + .44*sin(17*a)
        bend = (hem-105)*t*t
        comb = (.39*sin(29*flow)+.56*sin(16*flow+.8)+.2*cos(41*flow))*sin(pi*t)
        comb += 4.43*sin(pi*t)*exp(-((flow-.14)/.16)**2) - 1.26*sin(pi*t)*exp(-((flow-.42)/.19)**2)
        return (x-1.4+comb*sin(a), 73.3+31.7*t+bend+5.42*exp(-((a+.45)/.36)**2)*t,
                z+comb*cos(a)+3.3*exp(-((a+.35)/.63)**2)*sin(pi*t))

    loft(head,'Fringe',gold,[(0,2,2),(8,17,16),(24,27,25),(50,34,31),
         (74,36,32),(90,35,30),(99,32,28),(100,29,25),(98,25,20)],
         5,128,parting)
    for s in (-1,1):
        sweep(head,'Temple',gold,[(s*30,103,9,3),(s*31,116,5,2.85),
              (s*30,127,2,1.55),(s*29,135-3*s,0,.25)],steps=4,n=16)


def wrap_outfit():
    pink = slot == 3
    if pink:
        pinned_hair()
        piping = material('WrapEdge','#c8ab92',.49)
        binding = material('Collar','#a65162',.46)
    else:
        blonde_hair()
    loft(torso,'Wrap',coat,[(160,13,13),(164,22,18),(174,36,21),(185,36,24,0,2),
         (194,32,22,0,2),(202,28,19),(214,26,17),(223,22,16)],6,56,
         lambda x,y,z,a:(x,y,z+cos(a)*(2.83*sin(a*10+.19*y)*exp(-((y-207)/19)**2)
             + 2.16*sin(a*8-.13*y)*exp(-((y-177)/16)**2) - 2.2*exp(-(x/4)**2-((y-190)/9)**2))))
    # Inset follows the rounded front of the wrap. The pink neck is shallow.
    bottom = 164 if pink else 180
    def depth(y):
        t = (y-158)/(bottom-158)
        return 18+(8 if not pink else 2)*min(1,t) + 1.45*sin(pi*min(1,t))
    # The opening follows the stem of the neck between the two lapels.
    top = 158
    rows = []
    for i in range(7):
        t = i/6
        y = top + (bottom-top)*t
        w = 16*(1-.98*t)
        rows.append([(w*u,y,depth(y)+(0 if pink else .35)-3*u*u*(1-t)**2) for u in (-1,-.5,0,.5,1)])
    inset = material('Inset','#c49a99' if pink else '#cda998',.6)
    grid(torso,'Inset',inset,rows,False)
    if pink:
        for i in (0,-1):
            sweep(torso,'CrossBinding',binding,[(*r[i],.92) for r in rows],steps=1)
    else:
        lining = material('Inner collar','#a1aed7',.565)
        for side in (-1,1):
            # Rounded lapels turn in at the throat and cross at the sternum.
            rows = []
            for i in range(17):
                t = i/16
                y = 158+23*t
                x = side*(17-19*t+2.2*sin(pi*t))
                z = depth(y) - 3*(1-t)**2 + side*.62 + 1.86
                rows.append([(x+side*u, y+.57*u, z+.83*sin(pi*u/6)-.29*u)
                             for u in (-2,0,1.5,2.5,3.6)])
            grid(torso,'Lapels',lining,rows,False,side<0)
    joint(torso,'Waist',sash,(20,10,15),80,1,axis=(0,-1,0))
    if pink:
        def silk(x,y,z,a):
            # Stacked horizontal pleats with two pressed grooves.
            fold = .55*cos((y-198)*2*pi/6.5) + .18*sin(2*a+.3*y)
            fold -= 1.0*exp(-((y-204.5)/1.1)**2) + .9*exp(-((y-216)/1.1)**2)
            return x+fold*sin(a),y,z+fold*cos(a)
        loft(torso,'WrapBelt',sash,[(198,29,25),(202,29,26),(211,27.5,23),
             (222,25,21),(228,24,20),(230,22,18)],5,36,silk)
    else:
        loft(torso,'WrapBelt',sash,[(217,25,21),(222,26,21),(225,24,18),
             (229,23,18),(231,20,16)])
    loft(pelvis,'Seat',coat if pink else cloth,[(232,21,16),(240,27,20),
         (251,30,20),(266,24,17),(269,16,12)])
    if pink:
        loft(pelvis,'WaistTrim',material('WaistStrip','#c9b6a6',.56),[(229.5,22,17),
             (230.5,27,22.5),(233.5,28,23.5),(235,25,20)],2,24,
             lambda x,y,z,a:(x,y+.5*sin(5*a),z+.35*sin(9*a+.4*y)*cos(a)))
    else:
        # Recess the waistband under the overlapping hip panels.
        loft(pelvis,'WaistTrim',sash,[(227,21,15),(229,23,18),
             (232,23,18),(236,21,16)])
    if pink:
        # The rose skirt is a continuous pleated shell between two short tabs.
        def pleats(x,y,z,a):
            t = (y-235)/59
            crease = a+.42-1.14*t**3
            fold = 2.6*sin(9*a-4*t) + 1.65*cos(12*a+3*t)
            fold -= 6*exp(-(crease/.115)**2)
            fold += 3*exp(-((crease-.21)/.22)**2)
            return x,y+t*(2.2*sin(4*a)-6.5*cos(a)**8),z+fold*cos(a)
        loft(pelvis,'Pleats',coat,[(235,23,20),(240,26,23),(263,34,27),
             (279,37,28),(286,36,28),(290,34,25),(291,29,23)],5,56,pleats)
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
                    # The two skirt tails part beneath the wrap knot.
                    overlap = .21 if s > 0 else .07
                    a = angle-overlap*(1-t)+.108*t*t
                    r = 24+12*t
                    hem = 31+4*s-17*cos(a+.12)**4+2*sin(4*a+s)
                    depth = (25+11*t+2.05*sin(3*a+8*t)+1.24*sin(7*a+11*t)
                             + 1.1*t*t*sin(6*a+2*s))*cos(a)
                    # Two soft overlapping flaps hang lower at the front.
                    hem += 3.5*exp(-((a-.25*s)/.5)**2) + 1.12*sin(9*a+3*s)
                    # The shorter left flap ends sooner, where the outer panel
                    # is still near the waist. Tuck its leading edge under.
                    if s < 0:
                        depth -= (1+2*t)*exp(-(a/.52)**2)
                    row.append((s*r*sin(a),230+t*hem,depth+2+1.1*s))
            rows.append(row)
        if not pink:
            # Short, rolled outer layer draped across the longer split tails.
            fold = []
            for j,row in enumerate(rows[:8]):
                t = j/7
                fold.append([(x*(1+.061*t), y+t*(1.6*sin(.15*x)-.9),
                              z*1.045+cos(pi*i/24)*1.66*sin(pi*t))
                             for i,(x,y,z) in enumerate(row)])
            flap = grid(pelvis,'SashFold',sash,fold,False,s<0)
            flap.modifiers.new('Rolled edge','SOLIDIFY').thickness = SCALE*.86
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
         warp=lambda x,y,z,a:(x*(1.09 if bare else 1),y+.19*s*x,z))
    radius = 8.95 if bare else 8
    loft(upper,'Biceps',shell,[(198,6,6,46*s),(207,radius,radius,48*s),
         (218,radius,radius,50*s),(221,6,6,51*s)])
    joint(lower,'Elbow',shell,7,81,1.2,side,(7*s,37,0))
    if bare:
        loft(lower,'Forearm',skin,[(221,7.5,7,51*s),(228,8.6,8.5,52*s),
             (245,7.8,7.8,x),(251,7.6,7.6,x),(252,5,5,x)])
    else:
        def bias(u,v,z,a):
            return u,v+.26*s*u,z+cos(a)*1.46*sin(5*a+.134*v*s)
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
    ankle = skin if slot == 2 else shoe
    if pink:
        ankle = material('Sandal strap','#75411e',.45)
    joint(foot,'Ankle',ankle,7.3,44,1.2,side,(7*s,383-KNEE,-4))

    def folds(x,y,z,a):
        if slot == 2:
            ripple = 2.3*sin(.45*y+.22*s*x)*exp(-((y-273)/22)**2)
            ridge = 1.14*sin(a*6+.086*y*s)+ripple*max(0,cos(a))
        else:
            ridge = 1.31*sin(a*6+.104*y*s)+.75*cos(a*4-.081*y*s)
            ridge += 1.39*sin(.36*y+.14*s*x)*exp(-((y-290)/19)**2)
            ridge += 1.33*sin(a*9+.085*y*s)*exp(-((y-265)/31)**2)
            if slot == 4:
                # Kaito's trousers hang in long, shallow vertical creases.
                ridge = .49*ridge + 1.14*sin(9*a+1.7*s+.036*y)*max(0,cos(a))**.5 + .53*sin(14*a-.9*s)
                ridge *= 1-.88*exp(-((y-307)/7)**2)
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
             (284,16,18,18*s),(290,16,17,18*s),(292,14,16,18*s)],4,24,folds)
        loft(thigh,'Tights',cloth,[(284,13,14,18*s),(305,11,12,19*s,4)])
        loft(shin,'Leggings',cloth,[(307,10,11,19*s,4),(320,11,12,21*s,3),
             (348,9,10,23*s),(355,9,10,24*s),(357,7,8,24*s)])
        loft(shin,'Calf',material('Ankle bronze','#bd8850',.43),[(354,6,6,24*s),(362,5,5,25*s),(378,4,4,26*s)])
    else:
        k = 1.2*s if slot == 4 else 0
        loft(thigh,'Breeches',cloth,[(245,13,15,15*s),(265,16,19,18*s-k),
             (286,15.5,18,20*s-k,3),(307,14,14,20*s-k,4)],6,44,folds)
        loft(shin,'Gather',cloth,[(307,14,14,20*s-k,4),(332,10.7,12,23*s-k,2),
             (357,11.6,13,24*s),(369,11,11,25*s),(374,8,8,26*s)],5,36,folds)
        loft(shin,'AnkleTrim',edge,[(372,9,9,26*s),(376,8,8,26*s),(379,6,6,26*s)])

    def turnout(x,y,z,a):
        return x+(.32*s-.09)*z,y,z

    if slot == 4:
        for y, radius in [(393,8),(401,10)]:
            loft(foot,'BootFold',shoe,[(y-2,radius-1,radius,27*s,3),
                 (y,radius+1,radius+5,27*s,3),(y+2,radius,radius+4,27*s,3)],
                 2,20,lambda x,y,z,a:(x+.18*s*z,y+1.2*sin(a*3),z))
    top = material('Tabi','#cf9976',.55) if slot == 2 else (
        material('BareFeet','#d3a075',.5) if pink else shoe)
    if pink:
        # Compact sandal around the ankle, with exposed stem and toe joints.
        loft(foot,'Instep',top,[(384,4,5,26*s),(397,6,7,26*s),
             (406,8,12,27*s,2),(411,11,17,28*s,6),(415,10,16,28*s,6)],2,20,turnout)
        loft(foot,'Sole',sole,[(414,11,18,28*s,7),(416,12,19,28*s,7),
             (419,11,18,28*s,7),(420,9,15,28*s,7)],1,24,turnout)
        for i in range(5):
            ball(foot,'Toe',top,((25+4*i)*s,413.3,26-i),(2.75-.19*i,3,4),8)
        loft(foot,'Strap',ankle,[(404,8,12,27*s,3),(407,10,16,28*s,5),
             (409,11,17,28*s,6)],2,20,turnout)
        return
    loft(foot,'Instep',top,[(383,6,6,26*s),(391,7,7,26*s),
         (400,9,14,27*s,3),(410,14,21,29*s,9),(415,14,22,29*s,10),
         (420 if slot==2 else 417,13,21,29*s,10)],1,16,turnout)
    if slot == 2:
        for x,r in [(-7,5.5),(5,8.6)]:
            ball(foot,'SplitToe',top,((36+x)*s-3,415,27),(r,5,7),16)
    else:
        loft(foot,'Sole',sole,[(416,14,23,29*s,10),
             (418,15,24,29*s,10),(420,14,23,29*s,10)],1,20,turnout)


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
    # Trace the selector softbox from the assembled figure. Keep directional
    # visibility separate from cavity so moving fighters can ignore this bake.
    key = Vector((.54,-.7,.51)).normalized()
    across = key.orthogonal().normalized()
    up = key.cross(across)
    samples = [(key+.19*(across*cos(k*2.4)+up*sin(k*2.4))*math.sqrt((k+.5)/9)).normalized()
               for k in range(9)]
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
            if slot == 2 and ob.name == 'BrimBinding':
                # The apex catches the full key. The rolled edge darkens
                # where it curves under the woven cone.
                light = 1 if v.co.z > 80*SCALE else .57*light
            # Deep folds either side of the central red mask ridge.
            if ob.name == 'Mask':
                light *= .36+.64*exp(-((v.co.x/SCALE-1)/10)**2)
            visible = sum(tree.ray_cast(origin, ray, 106*SCALE)[3] is None for ray in samples)
            if ob.active_material == face and slot <= 2:
                # Soft return along the recessed eyelid beneath the bangs.
                socket = exp(-((v.co.z/SCALE-36)/4.25)**2)
                light += .62*socket*(1-light)
                visible += (len(samples)-visible)*socket*(.31 if slot == 2 else .64)
            if slot == 2 and ob.active_material == face:
                # The brim masks the top of the softbox. Fade the occlusion
                # below the brow so the light returns across the lower lids.
                y = 157-v.co.z/SCALE
                shade = .5+.5*math.tanh((119.5-y)/2.3)
                light *= 1-.29*shade
                visible *= 1-.61*shade
            if slot == 2 and ob.active_material == skin and ob.parent != head:
                light += .45*(1-light)
            if slot == 1 and ob.active_material == skin and ob.name.startswith('Neck'):
                # Soft contact shadow from the jaw on the neck peg.
                light *= .71
                visible *= .57
            if slot == 1 and ob.active_material in (raven,lock):
                light += .42*(1-light)
                visible += .16*(len(samples)-visible)
            if slot == 4 and ob.name.startswith(('Inset','Lapels','Fringe')):
                light = .75+.25*light
                visible += .52*(len(samples)-visible)
            if slot == 4 and ob.name.startswith('Fringe'):
                # A honey shadow beneath the knot and the low temple turn.
                y = 157-v.co.z/SCALE
                x = v.co.x/SCALE
                light *= 1-.64*exp(-((y-72)/2.4)**2)-.53*exp(-((x+27)/15)**2-((y-110)/10)**2)
                # The underturn at the hairline picks up less studio light.
                light *= 1-.33*exp(-((y-101+.81*x)/3)**2-((x+8)/19)**2)
                visible *= 1-.58*exp(-((x+30)/13)**2-((y-94)/11)**2)
            porcelain = float(slot >= 3 and ob.active_material == face)
            attribute.data[v.index].color = (light, visible/len(samples), porcelain, 1)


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
        for mat, group in groups.items():
            if len(group) > 1:
                bpy.ops.object.select_all(action='DESELECT')
                for obj in group:
                    obj.select_set(True)
                active = max(group,key=lambda ob:len(ob.data.vertices))
                bpy.context.view_layer.objects.active = active
                bpy.ops.object.join()
                # The editor mounts P1 hair by name, regardless of which lock is largest.
                if slot == 1 and node == head and mat in (raven, lock):
                    active.name = 'Crown' if mat == raven else 'Fringe'
                    active.data.rename(active.name, mode='ALWAYS')

    bake_recesses()
    bpy.ops.export_scene.gltf(export_vertex_color="ACTIVE", filepath=str(OUT/f'fighter_p{slot}.glb'), export_format='GLB',
        export_apply=True, export_yup=True, export_animations=False, export_cameras=False,
        export_lights=False, export_tangents=False, export_texcoords=True)


# Reuse the same neutral rig for all four exports. Every build starts empty.
parser = argparse.ArgumentParser()
parser.add_argument('--slots', nargs='+', type=int, choices=range(1,5), default=range(1,5))
args = parser.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else [])
for slot in args.slots:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    centers = {None: Vector()}
    filename = 'face.png' if slot == 1 else f'face_p{slot}.png'
    tone = ('#cc8656','#d28a53','#dfc9d4','#ffbe9a')[slot-1]
    paint(slot, [int(tone[i:i+2],16) for i in (1,3,5)], filename)
    face = material('Expression', filename, (.5, .51, .506, .485)[slot-1])
    skin = material('Vinyl', tone, .454)
    skin_shadow = material('SkinShadow', '#512c20', .66)
    mitt = material('Mitt', ('#cc935e','#211714','#d6b79b','#352017')[slot-1], .355)
    raven = material('Hair', '#110a08' if slot == 1 else '#200c06', .562 if slot == 1 else .544)
    lock = material('HairHigh', '#180d09' if slot == 1 else '#190d07', .524 if slot == 1 else .518)
    coat = material('Jacket', ('#120b09','#b31513','#a04155','#2144a6')[slot-1], (.424,.481,.468,.391)[slot-1])
    cloth = material('Trousers', ('#130d0b','#ae2118','#692d22','#2546a3')[slot-1], (.418,.396,.48,.38)[slot-1])
    hinge = material('Joint', '#110b09', .50)
    edge = material('Piping', '#fde1bf', .48)
    ink = material('Recess', '#0d0808', .65)
    cream = material('Linen', '#d9c9bc', .52)
    trim = material('Fold', '#95837c', .585)
    sash = material('Band', ('#3b302b','#500807','#a48a74','#8a80a2')[slot-1], (.425,.445,.384,.472)[slot-1])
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
