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
from PIL import Image, ImageFilter

OUT = Path(__file__).resolve().parents[2] / 'assets/characters'
TEX = OUT / 'textures'
TEX.mkdir(parents=True, exist_ok=True)
SCALE = 1.70 / 335


def paint(slot, skin_rgb, filename):
    # The paint and the mould share a longitude and a true latitude. Features
    # wrap around each cheek and taper with the jaw in three-quarter view.
    w,h = 1536,768
    angle = np.linspace(-pi,pi,w,dtype=np.float32)[None,:]
    side = np.sign(angle)
    x = np.abs(np.sin(angle))*28
    y = np.linspace(85,157,h,dtype=np.float32)[:,None]
    front = np.clip(np.cos(angle)*4,0,1)
    rgb = np.full((h,w,3),skin_rgb,np.float32)

    def tint(color, amount):
        rgb[:] += (color-rgb)*(front*np.clip(amount,0,1))[:,:,None]

    def spot(cx, cy, a, b):
        return np.exp(-((x-cx)/a)**2-((y-cy)/b)**2)

    detail = np.random.default_rng(713)
    def mottling(width, height):
        noise = detail.standard_normal((height,width),dtype=np.float32)
        return np.asarray(Image.fromarray(noise).resize((w,h),Image.Resampling.BICUBIC))

    fleck = mottling(268,103)
    if slot == 1:
        # F 79. Most of the eye is in the shade of the shelf. A short warm
        # catchlight on the iris sits inside the narrow opening.
        brow = 117.8-.37*(x-7)+.018*(x-13)**2
        lid = 120.85-.16*(x-12)
        tint([108,47,25], .6*spot(12,118,22,6))
        tint([38,13,9], (.94+.1*fleck)*spot(12,brow,10,1.65))
        tint([67,25,13], .8*spot(13,lid,9,2.8))
        tint([201,133,90], .89*spot(13,lid+.34,5.7,1.05))
        tint([35,13,8], 1.3*spot(12.4,lid,1.9,1.45))
        tint([220,166,116], .58*spot(12.4-.5*side,lid-.12,.63,.52))
        tint([66,24,13], .7*spot(13,lid+1.92,5.5,.85))
        tint([255,188,133], .39*spot(15,126.4,9,3.2))
        tint([196,122,82], .5*spot(1,130,4.4,5))
        tint([111,42,16], .58*spot(2,132.41,5.48,.91))
        tint([38,15,8], .93*spot(5.1,131.7,1.73,.8))
        tint([113,39,19], .57*spot(22,138,6,11))
        tint([119,43,22], .37*(1-side)*spot(17,137,9,11))
        tint([72,32,18], (.26+.12*fleck)*spot(19,147,9,9))
        # The moustache leaves a clean arc of bare upper lip and then turns
        # down at the corners. The goatee follows the underside of the chin.
        arch = 136.83+.021*x*x+.24*np.cos(x*.69)
        tint([55,20,11], (.99+.1*fleck)*spot(6.5,arch,6.8,.88))
        tint([65,21,10], .83*spot(12.71+.27*(y-140),140,1.44,2.83))
        seam = 139.06+.009*x*x+.018*x*side
        tint([219,128,85], .71*spot(0,seam,9,2.28))
        tint([73,25,15], 1.21*spot(0,seam,10.8,.58))
        tint([255,198,149], .82*spot(2.3,seam-1.14,2.27,.75))
        tint([252,187,137], .81*spot(2,seam+1.28,3.08,.81))
        tint([87,33,17], .54*spot(2,144,9,1.12))
        tint([241,162,111], .7*spot(1,147.6,3.43,2.28))
        tint([83,31,14], (.38+.1*fleck)*spot(10,145,12,2.92))
        tint([123,55,29], .56*spot(6,130.8,2.29,3.1)*(1-side)*.5)
        tint([41,12,6], 1.25*spot(0,152,22,2.18))
        tint([14,7,5], np.clip((y-149.23-.003*x*x)*2,0,1)*np.exp(-(x/16)**4))
    elif slot == 2:
        tint([109,39,15], .55*spot(13,118,36,16))
        tint([80,22,11], .62*spot(13,122,12,4))
        tint([228,150,102], .52*spot(16,126,8,1.63))
        tint([68,20,10], .72*spot(1.6,115,1.1,5))
        tint([239,166,105], .68*spot(0,116,2.55,4.12))
        brow = 115.4-.32*(x-12)+.016*(x-12)**2
        tint([46,13,6], (1.35+.15*fleck)*spot(12,brow,9,2.74))
        lid = 120.72-.15*(x-12)
        tint([160,91,63], .86*spot(14,lid,5,.87))
        tint([58,19,9], 1.1*spot(12,lid,1.43,1.1))
        tint([240,170,107], .62*spot(11.5,lid-.2,.57,.48))
    elif slot == 3:
        # Powder stops at the jaw. A fine line near the outer corner is
        # compressed between the two fleshy pads of each closed eyelid.
        lid = 120.43+.034*(x-14)**2+.3*side
        tint([239,220,226], .64*spot(6,108,10,9))
        tint([117,44,44], .63*spot(23,125,6,28))
        tint([88,38,43], .82*spot(12,114.1+.048*(x-15)**2,7.45,1.04))
        tint([122,55,63], .54*spot(14,118.7,11,5.46))
        tint([104,44,45], (.39-.12*side)*spot(6,118.31,7,6.1))
        tint([236,108,140], .55*spot(21,122,6.8,4.68))
        tint([249,186,193], .71*spot(14,lid-1.55,6,1.08))
        tint([74,22,31], (1.29+.16*fleck)*spot(14,lid,7.1,1.01))
        tint([255,225,230], .59*spot(14,lid+1.45,6,.97))
        tint([250,226,231], .81*spot(12,127.2,10,4.24))
        tint([255,171,187], .24*spot(22,131,6,5))
        tint([118,50,51], .81*spot(3.8,131.45,2.15,.82))
        tint([135,66,65], .46*spot(1,132.4,4.87,1.04))
        fold = 9+.83*(y-133)
        tint([116,48,55], .54*spot(fold,134,1.32,4.33))
        tint([255,231,237], .57*spot(fold+2.76,133,1.91,4.08))
        tint([120,39,44], .83*spot(13,136.4,1.65,1.72))
        seam = 139.36-.009*x*x+.01*side*x
        span = np.clip(1-(x/13.85)**2,0,1)**.62
        def smile(offset,width):
            return np.clip((width*span-np.abs(y-seam-offset*span)+.4)*1.28,0,1)*np.clip(13.9-x,0,1)
        tint([172,29,55], smile(.22,3.95))
        tint([129,34,51], smile(-.19,2.25))
        tint([250,214,215], smile(-.46,1.43))
        for gap in (2.2,5.4,8.1):
            tint([146,58,62], .91*spot(gap,seam-.72,.51,1.24))
        tint([255,87,115], .81*spot(2,seam-3.12,6,.67))
        tint([255,119,136], .78*spot(2,seam+3.35,6.6,.82))
        tint([131,53,59], .36*spot(1,144,8.4,1.12))
        tint([255,230,233], .9*spot(0,146.3,9.1,2.2))
        tint([97,39,41], .86*spot(8,152,12,3.48))
    else:
        # G 43 / C 52. Keep the forehead a broad unbroken plane. The eye
        # opening has a rounded outer corner and a low-contrast pearl iris.
        tint([255,232,208], .97*spot(4,110,10.8,9))
        tint([187,99,69], .53*spot(23,127,8,22))
        tint([118,56,44], .43*spot(11,116.56+.055*(x-14)**2,7,.9))
        tint([158,71,52], .49*spot(14,120.6,10,4.48))
        tint([100,41,31], .51*spot(6,119.4,5.43,4.45))
        u = (x-14.28)/5.36
        axis = 121.67-.41*u+.27*side
        aperture = np.clip((1-u*u-((y-axis)/1.94)**2)*2.16,0,1)
        lid = axis-1.75*np.sqrt(np.maximum(0,1-u*u))
        tint([58,21,14], 1.11*spot(18.6,lid+1.37,3.58,2.56))
        tint([70,26,19], 1.32*spot(15,lid+.15,6.1,1.38))
        tint([212,147,107], aperture)
        tint([156,95,65], aperture*1.3*spot(14,axis,2.89,2.07))
        tint([255,243,216], aperture*1.17*spot(14,axis+.32,2.04,1.57))
        tint([166,106,66], .78*aperture*spot(14,axis-.29,.97,1.13))
        tint([255,251,238], aperture*1.5*spot(14-.6*side,axis+.04,.83,.83))
        tint([255,226,193], .75*spot(12,128,8.1,4.42))
        tint([146,55,39], (.48-.24*side)*spot(4,130,2.39,4.82))
        tint([255,219,181], (.43+.36*side)*spot(12,138,10,8))
        tint([119,50,28], .59*spot(1,133.88,4.92,.88))
        tint([104,41,27], .57*spot(4,133.45,1.37,.68))
        tint([255,217,183], .46*spot(3,136,8,3.52))
        tint([198,111,79], .28*spot(16,143,9,11))
        seam = 141.69-.49*np.exp(-((x-3)/2.44)**2)+.007*x*x
        tint([198,91,90], 1.69*spot(0,seam,9.32,3.64))
        tint([135,48,40], .94*spot(9,seam,2.16,1.62))
        tint([214,120,108], .95*spot(3,seam-1.28,4.99,1.13))
        tint([250,177,157], 1.5*spot(0,seam+1.72,5.66,1.41))
        tint([111,42,32], .97*spot(0,seam,8.57,.61))
        tint([255,223,196], .68*spot(2,seam+1.64,3.42,.79))
        tint([102,41,31], .92*spot(1,145.62,7.52,1.27))
        tint([255,213,185], .56*spot(1,149,7,3.22))
        tint([122,45,26], .68*spot(0,154.5,18,3.7))

    # Two scales of pigment noise remain visible in the selector mip.
    rgb += (front*(2.7*mottling(82,34)+4.7*fleck+4.3*mottling(458,198)))[:,:,None]
    img = Image.fromarray(rgb.clip(0,255).astype('uint8'))
    img.filter(ImageFilter.GaussianBlur(1.87)).resize((512,512),Image.Resampling.LANCZOS).save(TEX/filename)
    if slot == 1:
        rng = np.random.default_rng(453)
        grain = rng.normal(127, 5, (512,512))
        Image.fromarray(grain.clip(0,255).astype('uint8')).save(TEX/'grain.png')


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
    # Separate cross-sections at the zygoma, jaw angle and chin. The rear
    # half of the final rings returns into the articulated neck peg.
    profiles = {
        1: [(85,1,1,0),(88,13,14,0),(99,26,25,-1),(111,28,27,-1),
            (120,27,26,0),(127,26,24,1),(132,24.5,22,2),(139,21.8,20,3),
            (146,18.5,17,5),(150,15.6,14,7),(153,10.7,10,9),(155,6,7,8),(157,1,1,3)],
        2: [(85,1,1,0),(94,22,22,0),(104,27,26,-1),(112,28,27,-1),
            (120,27.8,26.5,0),(126,27,25.4,.8),(132,26.5,23,1),
            (140,22.8,20,3),(147,18.6,16,6),(153,14.3,10,10),(157,1,1,14)],
        3: [(85,1,1,0),(95,24,23,0),(104,28,26,-1),(112,29.3,27,-1),
            (121,28.5,26.5,0),(128,27,25,1),(133,25.2,23,2),(138,21.7,20,4),
            (144,17.4,17,6),(149,12.6,12,9),(152,9.4,10,8),(157,1,1,1)],
        4: [(85,1,1,0),(89,16,15,0),(99,25,24,-1),(110,28.4,27,-1),
            (119,28,26,0),(125,27.6,25,1),(131,25.6,23,2),(137,22,21,3),
            (145,19.3,17,6),(151,13.6,13,8),(154,10.4,11,8),(156,6,6,5),(157,1,1,2)]
    }
    rows,vs = [],[]
    count = 92
    for y,rx,rz,cz in spline(profiles[slot],4 if slot==2 else 6):
        row = []
        for i in range(count):
            a = (2*i/count-1)*pi
            a -= .5*sin(a)
            x = rx*sin(a)
            z = cz + rz*cos(a)
            if cos(a)>0:
                q = abs(28*sin(a))
                def g(u,v,b,c):
                    return exp(-((q-u)/b)**2-((y-v)/c)**2)

                if slot == 1:
                    # Under the overhang the upper orbital plane goes back
                    # sharply. The cheekbone falls away below the outer lid.
                    lid = 120.85-.16*(q-12)
                    relief = (3.6*g(12,116.8-.34*(q-8),12,3)
                        - 3.45*g(13,lid,9,3.1) + 1.3*g(13,lid+.36,5.8,1.45)
                        - .74*g(13,lid+2.1,7,1.07) - 1.22*g(1,116,2,5)
                        + 4.01*g(18,127.08-.26*(q-15),9,5)
                        - 1.45*g(21,135,6,5.6) + 1.7*g(23,142,6,6)
                        + 5.41*g(0,125,4.24,8) + 5.67*g(0,130.8,5.5,3.56)
                        + 2.64*g(5.8,131.57,3.19,2.32) - 1.17*g(5.3,132.1,2,1)
                        + 3.26*g(1,139,13,5.5) - 1.16*g(11+.59*(y-137),138,1.9,4.43)
                        + 1.02*g(2,138.15,8,1.24) + .97*g(1,140.46,8,1.28)
                        + 3.66*g(0,147,12,4.13) - .39*g(0,147,2,2))
                elif slot == 2:
                    relief = (3.1*g(13,115.3-.32*(q-12),11,2.93)
                        - 3.2*g(14,120.1,10,3.52) + 1.3*g(13,121,6,1.54)
                        - .76*g(1.55,114.5,1,4.33) + .76*g(4,115,1.56,4.21)
                        + 1.36*g(13,124-.16*(q-8),9,2.11) + 3.75*g(18,129,9,6)
                        + 5.55*g(0,125,4.65,8) + 4.1*g(0,131.5,6.2,3.3))
                elif slot == 3:
                    lid = 120.43+.034*(q-14)**2
                    smile = 139.36-.009*q*q
                    relief = (2.06*g(15,114,11,3.46) - 2.36*g(13,119,9,3.91)
                        + 1.54*g(14,lid-1.48,6.61,2.06) - .98*g(14,lid,7,1.06)
                        + 2.05*g(14,lid+1.73,9,2.42) + 5.41*g(17,128,8.2,5.8)
                        - 1.44*g(22,135,5,4) + 3.46*g(0,124,4.3,7.94)
                        + 4.23*g(0,130,5.39,3.81) + 2.01*g(5,130.75,2.78,2.18)
                        - .97*g(4,132.4,2.34,1.03) + 2.72*g(0,138,15,6)
                        - 2.02*g(13,136,2.32,2.18) - 1.07*g(9+.83*(y-133),134,1.51,4.62)
                        + 1.05*g(2,smile-2.8,9,1.55) - .68*g(0,smile,11,1.77)
                        + .97*g(1,smile+2.8,8,1.37) + 3.14*g(0,146.56,10,3.9))
                else:
                    # Soft high forehead, rounded lid volume, short nose
                    # projecting from the cheek plane and a small rolled lip.
                    relief = (1.08*g(5,108,16,8.48) + 1.56*g(15,115.4,10,3.96)
                        - 2.12*g(13,120,9.3,3.61) + 1.51*g(14,121.54,6.44,2.51)
                        + .62*g(15,124.2,7.4,1.5) + 4.18*g(18,129,8.5,6.1)
                        + 5.28*g(0,125,3.86,7.73) + 5.31*g(0,132.28,4.45,3.2)
                        + 1.43*g(5,132.85,3.11,2.36) - .6*g(4,133.4,2,1.16)
                        + 3.17*g(17,136,9,7) + 3.01*g(0,140,14,5.3)
                        + .74*g(2.55,140.5,6,1.23) + .88*g(0,143.52,6,1.55)
                        - .84*g(9,142,1.83,1.68) + 3.89*g(0,150.18,9,4.15))
                grain = .035*sin(.82*x+.62*y)*cos(1.27*y-.63*x) + .025*sin(1.63*x-.82*y)
                z += (relief+grain)*cos(a)**.6
            turn = (.65, 1.48, 1.18, .54)[slot-1]*max(0,cos(a))
            row.append((x+turn,y,.95*z))
        rows.append(row)
        vs.append((y-85)/72)
    grid(head,'PaintedFace',face,rows,uv_y=vs,uv_x=[
        i/count-.5*sin((2*i/count-1)*pi)/(2*pi) for i in range(count+1)])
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
        loft(torso,'NeckRing',ink,[(159.1,11,16),(159.9,12,17),(160.37,11,17)],2,28)
    stem = 11 if slot >= 3 else 13
    loft(torso,'NeckStem',skin,[(158,stem,14),(160,stem+1,14),
          (165,15,15),(171,20,17)],1)


def hair():
    # F 79 and C 52 show three overlapping masses. The high crown rolls
    # back from the part, leaving a single continuous sweep over the brow.
    def crest(x,y,z,a):
        t = max(0,(y-89)/26)
        return (x+.36*sin(10*a-.16*y), y+1.76+t*(17-24*cos(a)),
                z+.33*sin(16*a-.21*y)-t*5.7*max(0,cos(a)))
    loft(head,'Crown',raven,[(73.5,2,2,-1,-4),(74.8,10,11,-1,-4),
         (78,17,19,0,-4),(84,24,25,2,-4),(95,32,31,3,-4),
         (105,35,31,3,-4),(115,32,28,3,-5)],4,64,crest)
    loft(head,'Part',raven,[(84,1,1,-21,4),(86,8,11,-21,5),
         (93,15,19,-21,5),(102,19,22,-21.6,5),(111,16,20,-24,4),
         (118,12,15,-26,4),(129,10,13,-26,4),(141,4,8,-25,5)],
         4,48,lambda x,y,z,a:(x,y+.35*sin(6*a),z-6*max(0,sin(a))**2))
    # The cross sections run from the part to the temple. Offset the
    # lower latitude along the comb so the seam rises diagonally at left.
    sections = [(-19,92,18,97,21),(-17,87,21,102,24),
        (-14.5,85,23,107,27),(-9,82,20,112,29),(-3,81.5,19,115,30),
        (4,82,17,117,30),(11,85,17,116,29),(18,89,16,115,27),
        (25,94,14,115,23),(31,101,11,118,18),(36,106,9,121,13),
        (41,116,7,124.5,9),(43,121,5,122.5,6)]
    arcs = spline(sections,6)
    rows = []
    for t in np.linspace(0,1,29):
        row = []
        for x,top,z0,hem,z1 in arcs:
            width = max(.06,min(1,(x+21)/12,(44-x)/16))
            flow = x-13*t*t
            flutes = .115*sin(1.3*flow)+.085*sin(2.34*flow)+.19*sin(.65*flow)
            tips = (1.07*sin(.83*flow)+.36*sin(1.67*flow)+.8*sin(1.4*flow))*t**7
            row.append((x-width*6*(1-t), top+(hem-top)*t+tips*width,
                        z0+(z1-z0)*t+width*(9.83+flutes)*sin(pi*t)**.61))
        rows.append(row)
    # Roll the lower lip of the fringe back into the scalp.
    for k in (1,2,4,7):
        rows.append([(x-.34*k,y-.67*k,z-1.22*k) for x,y,z in rows[28]])
    grid(head,'Fringe',lock,rows,False,uv_x=np.linspace(4,5,len(arcs)))
    for x,y,z in [(6,119,30),(10,117.6,29),(17,116,27),(22,114.5,25),(40,122,9)]:
        sweep(head,'Tip',lock,[(x-12,y-11,z-1,1),(x-7,y-6,z+1,2.4),
              (x-3,y-2,z,1.7),(x+1,y,z-.7,.06)],steps=3,n=8)
    for i in range(5):
        sweep(head,'CrestTip',raven,[(-11,77,4,1),(-3,72.2+i*1.3,5+i,.67),
              (6+3.4*i,71.23+1.82*i+sin(i*4),4+i,.49),(9+i*4.45,71.4+2.1*i,4,.08)],steps=3)
        sweep(head,'Tip',raven,[(22,89+i*3,9,1),(31,93+i*4,12,.93),
              (36,99+i*4,11,.54),(41+2*sin(i*4),104+i*4,10,.04)])
    # Fine ends catch the kicker just above the right eye.
    for x,z in [(0,29),(7,30),(11,29),(16,28),(22,24)]:
        sweep(head,'EdgeTip',lock,[(x-8,105,z,1),(x-4,111,z+3.2,1.34),
              (x,115,z+2,1.05),(x+3,117.43+1.61*cos(x),z,.06)],steps=3,n=7)
    # The ear curtains and nape remain part of Crown for editor swaps.
    for i in range(6):
        sweep(head,'Wisp',raven,[(-30,117,9,2),(-33,129,8,1.46),
              (-33+i,141+i,7,.74),(-35+i,149+2*i+sin(i*5)*3,6,.04)],steps=2,n=6)
    for k in range(13):
        x = -34+.81*k
        sweep(head,'Wisp',lock,[(x,113,10,1.4),(x-1,131,9,1.08),
              (x-2,135+k,9,.66),(x-5+4*sin(k),144+1.18*k+5*sin(3*k),7,.1)])
    for s in (-1,1):
        # Stagger the tips over the ears and along the back of the collar.
        for i,tip in enumerate((153,164,159,169,164,170,167)):
            tip -= 9 if s < 0 else 4
            x = (32-i*2)*s+(2.27 if s>0 else .36)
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
    loft(torso,'Insert',cream,[(165.1,14,13),(172,23,19),(186,30,22,0,1),
         (199,28,22,0,1),(206,26,19),(210,26,20),(214,25,19),
         (221,24,18),(227,25,19),(230,24,18),(230.5,19,15)],3,48,
         lambda x,y,z,a:(x,y,z+.5*cos(a*27)*exp(-((y-188)/25)**2)))
    loft(torso,'Belt',sash,[(212,24,18),(214,26,20),(218,26,20),
                           (219,25,18.8)],2)
    # The two front edges diverge above the throat and below the fasteners.
    # Rows: height, half span, depth, angle from centre, centre offset.
    profile = [(150,21,21,.68,-1),(151,21,21,.67,-1),(157,21,20,.48,0),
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
        path = [(*r[i],.71+.09*sin(r[i][1]*.61)) for r in rows]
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
    ink_white = material('BrushInk','#847471',.68)
    for stroke in [[(5,1),(3,3),(.7,5)],[(3,3),(7,1),(7.8,3),(3,8)],
                   [(1,4),(3,5),(8,8)],[(1,10),(5,8),(9,8)],
                   [(5,8),(4.5,12),(1,16)],[(2,12),(6,12),(10,15)]]:
        path = []
        for i,(u,v) in enumerate(stroke):
            y = 170+.89*v
            row = min(rows,key=lambda r:abs(r[0][1]-y))
            x = .89*u-24
            left,right = sorted((p for p in row if p[2]>0),key=lambda p:abs(x-p[0]))[:2]
            z = left[2]+(x-left[0])*(right[2]-left[2])/(right[0]-left[0])
            path.append((x,y,z+.95,1.48 if i<len(stroke)-1 else .93))
        sweep(torso,'Brush',ink_white,path,axis=(0,0,1),steps=2,n=6)


def make_fist(hand,s,x,y):
    # The four folded fingers overlap the broad lower palm. Only the index
    # curl and a short recessed pocket beneath the tucked thumb face camera.
    def at(u,v,z):
        return x+s*u,y+v,z

    def curve(label,points):
        finger = skin if (slot == 4 or (slot == 2 and label == 'Knuckle')) else mitt
        sweep(hand,label,finger,[(*at(u,v,z),r) for u,v,z,r in points])

    palm = [(y+2,6,6,x),(y+9,8.6,8,x),(y+18,14.4,12,x+s),
            (y+27,17.6,15,x+s),(y+39,18,15.7,x+s),
            (y+45,15,13,x+s),(y+46,9,9,x+s)]
    if slot == 4:
        # Kaito's fingerless glove runs diagonally down the outside of the fist.
        loft(hand,'Palm',skin,palm,3)
        # Follow the palm all the way round, then turn the hem inwards.
        profile = np.array(spline(palm,3)).T
        def cuff(u,v,z,a):
            outside = max(0,s*sin(a))
            end = 18 + 14*outside**2 + 3*max(0,-cos(a))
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
                    (y+21,16,12,x+s),(y+30,17.6,13,x+s),
                    (y+38,16,11,x+3*s),(y+42,13,9,x+3*s)]
        loft(hand,'Palm',mitt,palm,3)
    for j in range(4):
        z = (6.7 if slot == 4 else 8)-5.4*j
        h = 41.5-.58*(j-1)**2
        curve('Finger',[(11,31,z,4.2),(11,h-3,z,5),(6,h,z,5.3),
              (-5,h,z,5.2),(-10,h-3,z,4.8),(-9,h-8,z,4),(-5,h-8,z,2.5)])
    ball(hand,'GripShadow',skin_shadow,at(-7,36,13.7),(5.4,3.24,2.2))
    curve('Knuckle',[(-1,41,11,3.5),(-4,39,14,3.9),
          (-7,38,16,3.7),(-9,36,16,3.1),(-8,35,12,1.8)])
    curve('Thumb',[(1,20,4,4),(-4,27,9,7.86),(-10,30,11,6.71),
          (-14,33,12,5),(-14,36,13,3.3),(-10,37,12,1.7)])
    if slot == 4:
        ball(hand,'GlovePalm',skin,at(-4,34,10),(10,11,5),14)
    for piece in hand.children:
        if not piece.name.startswith('WristBall'):
            rotation = Matrix.Rotation((.34,.28,.31,.34)[slot-1]*s, 4, 'Z')
            scale = (1.048, 1.045, 1.026, 1.03)[slot-1]
            piece.data.transform(rotation @ Matrix.Diagonal((scale,1,(.993,1.01,.966,1.0)[slot-1],1)))


def arm(s,side):
    upper = part('UpperArm'+side,torso,(44*s,185,0))
    lower = part('LowerArm'+side,upper,(51*s,222,0))
    wrist_x = 55.6*s-1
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
    binding = material('Brim','#904f24',.499)
    # Stagger the weave across alternating rows, with variation in both dyes.
    rng = np.random.default_rng(176)
    v,u = np.indices((256,512))
    warp = np.sin(.74*u+.52*np.sin(.18*v))
    weft = np.sin(1.85*v+.32*np.sin(.17*u))
    weave = 3*warp*weft + 4*weft + 2.92*np.sin(.47*v+.37*np.sin(.07*u)) + rng.normal(0,6,u.shape)
    weave += np.asarray(Image.fromarray(rng.normal(0,4.2,(93,42)).astype('float32')).resize((512,256)))
    # Dyed bands follow the loft rings, from sun-bleached straw near
    # the tip to the darker woven return over the binding.
    grade = np.interp(v,[0,42,48,66,86,108,128,151,180,255],
                         [25,21,13,9,0,-8,-13,-18,-16,-9])
    grade -= 9*np.exp(-((v-47)/2.3)**2) + 6*np.exp(-((v-126)/3)**2)
    dye = [112,53,14] + weave[:,:,None] + grade[:,:,None]*[1,.96,.55]
    Image.fromarray(dye.clip(0,255).astype('uint8')).save(TEX/'weave.png')
    straw = material('Straw','weave.png',.586)

    def brim(x,y,z,a):
        ripple = .09*sin(17*a+.09*y)+.07*cos(29*a-.06*y)+.09*sin(5*a+.61)
        return .992*x-.76,y+.053*x-.092*z+1.18+ripple*1.88,z

    loft(head,'ConicalHat',straw,[(63.4,.22,.22),(68,5.61,5.61),(75,15.2,15.2),
         (83,28,28),(94,49,49),(101.4,65,65),(105.4,74,74),(107.6,81,81),
         (109,81,81),(109,75,75),(103,59,59),(92,35,35),(89,26,26)],2,96,brim)
    # The soft cap and the flattened rolled rim have separate finishes.
    loft(head,'Finial',binding,[(63.28,.2,.2),(66.7,4.71,4.71),(72,11.86,11.86),
         (74,14.54,14.54),(74.27,14.63,14.63),(75,13,13)],2,64,brim)
    loft(head,'BrimBinding',binding,[(107,78,78),(107.58,81.6,81.6),
         (108.28,82.33,82.33),(109.1,82.33,82.33),(109.46,81.3,81.3),
         (109.74,79,79),(109,77,77)],1,128,brim)
    # Both surfaces leave with BrimBinding when the hat is unequipped.
    # The polished lip occupies its own UV island to take a narrower glint.
    lip = loft(head,'Lip',binding,[(107.92,82.24,82.24),(108.24,82.64,82.64),
         (108.84,82.66,82.66),(109.34,82.15,82.15)],1,128,brim)
    for loop in lip.data.uv_layers.active.data:
        loop.uv.x += 2
    mask = material('RedSilk','#d51a17',.456)
    def drape(x,y,z,a):
        edge = (1-exp(-(x/14)**2))*max(0,139-y)*.64
        ridge = 3.61*exp(-(x/10.6)**2-((y-133)/16)**2)
        gather = sin(7*a+.11*y)*.61+.51*cos(4*a-.24*y)
        return x*.975+.49,y+edge+.39*sin(3*a)+.76*exp(-((y-124)/5)**2),z+(ridge+.35*gather)*cos(a)
    loft(head,'Mask',mask,[(124.48,24.6,24.8,0,2),(125.6,26.9,27.4,0,2),(132,27.5,27.8,0,3),
         (140,25,25,0,4),(148,20.3,21,0,5),(153,16,18,0,5),(155,14,16,0,6)],3,36,drape)

    def vest(x,y,z,a):
        crease = y-202-.42*abs(x)+1.3*sin(a*4)
        tuck = 1.54*exp(-(crease/4.2)**2)-1.31*exp(-((crease+4)/3.4)**2)
        billow = 1.6*sin(a*6+y*.058)+1.11*cos(a*11-y*.046)
        chest = 2.7*exp(-((abs(x)-16)/12)**2-((y-188)/11)**2)
        notch = 3.96*max(0,cos(a))**6*exp(-abs(x)/2.4-((y-162)/7)**2)
        return x,y+notch,z+cos(a)*(.68*billow+chest+tuck)-notch*.56
    loft(torso,'Vest',coat,[(159.5,17,16),(161,21,18),(168,33,22),(174,37,24),(182,38,25),
         (195,37,26),(208,33,22),(222,32,21),(225,31,20)],4,52,vest)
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
        base = min(131, 95.2 + 51*(1-cos(a)) + 2.11*exp(-(x/5)**2) + .41*sin(14*a))
        billow = .4*sin(9*a+.11*y) + .26*sin(16*a-.07*y)
        # Combed vertical strand ridges catch the strip light down the dome.
        billow += .65*cos(31*a+.44*sin(y*.12)+.2*sin(a*4)) + .25*cos(47*a+.08*y)
        return (x, y+(base-108)*t*t,
                z+billow*sin(pi*t)+1.25*exp(-((y-84)/3.68)**2)+1.39*exp(-((y-74)/2.1)**2))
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
        sweep(head,'SideRoll',raven,[(s*10,88,10,10),(s*25,99+s,9,11.1),
              (s*35.5,103.2+2*s,4,10.47),(s*35.6,111+2*s,3,8.34),(s*32.7,118+s,2,6.47),
              (s*33,125,1,4.57),(s*27,136,1,1.91)],steps=3,n=23,flute=.044)
        sweep(head,'Twist',lock,[(s*22,91,17,3),(s*34,99,14,3.6),
              (s*38,106,10,3.6),(s*33,112,11,1.8),(s*28,117,12,.3)],n=10)
        sweep(head,'Wisp',lock,[(s*30,106,15,3),(s*28,120,14,1.83),
              (s*26,136,11,.95),(s*24,149+s,11,.33)],n=9)
        sweep(head,'Curl',raven,[(s*35,113,10,1.9),(s*32,125,11,1.55),
              (s*29,132,12,1.14),(s*25,136,12,.1)],n=8)
        # Tiny linked drops catch light against the temple wisps.
        ball(head,'Stud',bone,(s*26.5,132,13),(.78,.87,.71))
        sweep(head,'Earring',brass,[(s*26.5,132,13,.43),(s*25,140,13,.34),
              (s*24,148+s,13,.41)],n=8)
        ball(head,'Drop',brass,(s*24,148+s,13),(.57,1.34,.61))
    # Two skew pairs, measured at the outer ferrules in G 34. The shafts
    # run behind the rolls. Only the exposed ends have the wider gold cap.
    for x,y,dy in [(-70.26,88.66,-.092),(-55,141,.65),(62,79,-.425),(65,106,-.075)]:
        step = 1 if x > 0 else -1
        sweep(head,'Hairpin',brass,[(x-step*d,y-d*dy,-8,r) for d,r in
              [(43,1.1),(13,1.32),(4,1.63),(0,1.85)]],axis=(0,0,1),n=10)
        # Flattened paddle and an inset ivory facet with a short bevel.
        sweep(head,'PinTip',bevel,[(x-step*d,y-d*dy,-8,w,.84*h) for d,w,h in
              [(7,1.6,2),(5,2,2.91),(-2,2,3.23),(-3.4,1.44,2.6)]],axis=(0,0,1),steps=1,n=8)
        sweep(head,'Inlay',bone,[(x-step*d,y-d*dy,-6,.62,.85*r) for d,r in
              [(4.6,.92),(3.4,1.41),(-1.3,1.63),(-2,1.04)]],axis=(0,0,1),steps=1,n=6)


def blonde_hair():
    # C 52. The knot is a smooth folded loop, with a dark undercut where
    # it meets the lighter crown. The front panel bends across the part.
    gold = material('Blonde','#daa667',.577)
    loft(head,'Bun',gold,[(64.8,2,2,-5,-10),(66,10,8,-5,-10),
         (69,16,12,-5,-10),(74,20,16,-5,-10),(79,20,15,-5,-10),
         (84,14,10,-5,-10)],4,56,
         lambda x,y,z,a:(x,y+.68*sin(2*a),z+.21*sin(11*a+.21*y)))
    def parting(x,y,z,a):
        t = y/100
        # Shape the exposed forehead independently of the crown radius.
        hem = 117.5-26.32*exp(-((a-.337)/.628)**2)-3*exp(-((a+1.45)/.51)**2)
        hem += 1.25*sin(3*a)+.27*sin(13*a)
        flow = a+1.41*t
        comb = (.12*sin(27*flow)+.16*cos(17*flow+.31)+.1*cos(41*flow))*sin(pi*t)
        comb += sin(pi*t)*(3.31*exp(-((flow-.23)/.34)**2)-2.61*exp(-((flow+.21)/.14)**2))
        comb -= 2.41*exp(-((a-.46)/.095)**2)*sin(pi*t)
        comb += 1.84*exp(-((flow-.83)/.094)**2)*sin(pi*t)
        return (x-1.77+comb*sin(a),73.4+31.6*t+(hem-105)*t**2,
                z+comb*cos(a)+4.75*exp(-((a+.38)/.68)**2)*sin(pi*t))
    loft(head,'Fringe',gold,[(0,2,2),(6,12,11),(21,23,21),(46,33,29),
         (73,36,32),(88,36,31),(97,34,28),(100,31,25),(98,26,20)],
         5,120,parting)
    for s in (-1,1):
        sweep(head,'Temple',gold,[(s*30,103,9,3.82),(s*31,116,7,3.45),
              (s*31,125,3,2.54),(s*29,138-2*s,0,.32)],steps=4,n=16)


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
         lambda x,y,z,a:(x,y,z+cos(a)*(.41 if pink else .62)*(2.83*sin(a*10+.19*y)*exp(-((y-207)/19)**2)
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
        lining = material('Inner collar','#aba7c9',.565)
        for side in (-1,1):
            # Rounded lapels turn in at the throat and cross at the sternum.
            rows = []
            for i in range(17):
                t = i/16
                y = 158+23*t
                x = side*(17-19*t+2.2*sin(pi*t))
                z = depth(y) - 3*(1-t)**2 + side*.62 + 1.86
                rows.append([(x+side*u, y+.57*u, z+.83*sin(pi*u/6)-.29*u)
                             for u in (-1.23,0,.86,1.52,2.12)])
            grid(torso,'Lapels',lining,rows,False,side<0)
    joint(torso,'Waist',sash,(20,10,15),80,1,axis=(0,-1,0))
    if pink:
        def silk(x,y,z,a):
            # Stacked horizontal pleats with two pressed grooves.
            fold = .39*cos((y-198)*2*pi/7.5) + .14*sin(2*a+.3*y)
            fold -= 1.0*exp(-((y-204.5)/1.1)**2) + .9*exp(-((y-216)/1.1)**2)
            return x+fold*sin(a),y,z+fold*cos(a)
        loft(torso,'WrapBelt',sash,[(198,28,24),(202,28,25),(211,26.6,23),
             (222,25,21),(226,24,20),(228,22,18)],5,36,silk)
    else:
        loft(torso,'WrapBelt',sash,[(217,25,21),(222,26,21),(225,24,18),
             (229,23,18),(231,20,16)])
    loft(pelvis,'Seat',coat if pink else cloth,[(232,21,16),(240,27,20),
         (251,30,20),(259,23,16),(264,11,12),(266,4,10)])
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
            return x,y+t*(2.2*sin(4*a)-2.2*cos(a)**8),z+.51*fold*cos(a)
        loft(pelvis,'Pleats',coat,[(236,23,20),(241,26,23),(264,34,27),
             (281,37,28),(288,36,28),(292,34,25),(293,29,23)],5,56,pleats)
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
                    hem = 32+3.6*s-16*cos(a+.12)**4+2*sin(4*a+s)
                    depth = (25+11*t+1.72*sin(3*a+8*t)+1.01*sin(7*a+11*t)
                             + 1.1*t*t*sin(6*a+2*s))*cos(a)
                    # Two soft overlapping flaps hang lower at the front.
                    hem += 3.5*exp(-((a-.25*s)/.5)**2) + 1.12*sin(9*a+3*s)
                    # The shorter left flap ends sooner, where the outer panel
                    # is still near the waist. Tuck its leading edge under.
                    if s < 0:
                        depth -= (1+2*t)*exp(-(a/.52)**2)
                    row.append((s*r*sin(a),230+t*hem,depth+2+1.1*s))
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
    x,y = 55.74*s-1.27,(260,257.7,259.3)[slot-2]-1.6*s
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
                ridge = .39*ridge + .65*sin(9*a+1.7*s+.036*y)*max(0,cos(a))**.5 + .31*sin(14*a-.9*s)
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
                 (y+1,r,r,26*s),(end-1,r2,r2,26*s),(end,r2-1,r2-1,26*s)],2,28,
                 lambda x,y,z,a:(x,y+.52*sin(3*a+.16*y)+.093*x*s,z))
    elif pink:
        loft(thigh,'Shorts',coat,[(247,13,15,14*s),(264,14,17,16*s),
             (284,16,18,18*s),(290,16,17,18*s),(292,14,16,18*s)],4,24,folds)
        loft(thigh,'Tights',cloth,[(284,13,14,18*s),(305,11,12,19*s,4)])
        loft(shin,'Leggings',cloth,[(307,10,11,19*s,4),(320,11,12,21*s,3),
             (348,9,10,23*s),(355,9,10,24*s),(357,7,8,24*s)])
        loft(shin,'Calf',material('Ankle bronze','#bd8850',.43),[(354,6,6,24*s),(362,5,5,25*s),(378,4,4,26*s)])
    else:
        k = 1.2*s if slot == 4 else 0
        loft(thigh,'Breeches',cloth,[(245,14,18,14*s),(257,17,22,15*s,2),(265,16.8,19,17*s-k,2),
             (286,15.5,18,20*s-k,3),(307,14,14,20*s-k,4)],6,44,folds)
        loft(shin,'Gather',cloth,[(307,14,14,20*s-k,4),(332,10.7,12,23*s-k,2),
             (357,11.6,13,24*s),(369,11,11,25*s),(374,8,8,26*s)],5,36,folds)
        loft(shin,'AnkleTrim',edge,[(372,9,9,26*s),(376,8,8,26*s),(379,6,6,26*s)])

    def turnout(x,y,z,a):
        return x+(.32*s-.09)*z,y,z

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
        loft(foot,'Strap',ankle,[(405,8,12,27*s,3),(406,10,16,28*s,5),
             (407.5,11,17,28*s,6)],2,20,turnout)
        return
    if slot == 4:
        loft(foot,'Instep',shoe,[(383,5,6,26*s),(393,6,7,26*s),
             (400,7,11,27*s,2),(407,10,18,28*s,7),(412,14,22,29*s,9),
             (416,14,22,29*s,10),(418,13,21,29*s,10)],3,28,turnout)
        loft(foot,'Sole',sole,[(416,14,22,29*s,10),(418.5,14.6,22.5,29*s,10),
             (420,13.7,22,29*s,10)],1,24,turnout)
        return
    loft(foot,'Instep',top,[(383,6,6,26*s),(391,7,7,26*s),
         (400,9,14,27*s,3),(410,14,21,29*s,9),(415,14,22,29*s,10),
         (420,13,21,29*s,10)],1,16,turnout)
    for x,r in [(-7,5.5),(5,8.6)]:
        ball(foot,'SplitToe',top,((36+x)*s-3,415,27),(r,5,7),16)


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
                if v.co.z > 80*SCALE:
                    light = 1
                elif math.hypot(v.co.x, v.co.y) > 81.97*SCALE:
                    light = .29+.71*light
                else:
                    light *= .53
            # Deep folds either side of the central red mask ridge.
            if ob.name == 'Mask':
                light *= .36+.64*exp(-((v.co.x/SCALE-1)/10)**2)
            visible = sum(tree.ray_cast(origin, ray, 106*SCALE)[3] is None for ray in samples)
            if ob.active_material == face and slot <= 2:
                # Soft return along the recessed eyelid beneath the bangs.
                socket = exp(-((v.co.z/SCALE-36)/4.25)**2)
                light += .62*socket*(1-light)
                visible += (len(samples)-visible)*socket*(.4 if slot == 2 else .58)
            if slot == 2 and ob.active_material == face:
                # The brim masks the top of the softbox. Fade the occlusion
                # below the brow so the light returns across the lower lids.
                y = 157-v.co.z/SCALE
                shade = .5+.5*math.tanh((119.5-y)/2.3)
                light *= 1-.29*shade
                visible *= 1-.61*shade
            if slot == 2 and ob.name == 'Vest':
                light *= .78+.22*min(1,abs(v.co.z/SCALE-70)/18)
            if ob.parent.name.startswith('Hand'):
                light += .25*(1-light)
                if slot == 4 and ob.active_material == skin:
                    light *= .79
            if slot == 2 and ob.active_material == skin and ob.parent != head:
                light += .45*(1-light)
                if ob.name.startswith('Neck'):
                    light *= .65
                    visible *= .71
            if slot == 1 and ob.active_material == skin and ob.name.startswith('Neck'):
                # Soft contact shadow from the jaw on the neck peg.
                light *= .82
                visible *= .62
            if slot == 1 and ob.active_material in (raven,lock):
                light += .42*(1-light)
                visible += .1*(len(samples)-visible)
            if slot == 4 and ob.active_material == face:
                x = v.co.x/SCALE
                light *= 1-.41*exp(-((x+23)/8)**2)
                visible *= 1-.42*exp(-((x+23)/8.7)**2)
            if slot == 4 and ob.name.startswith(('Inset','Lapels','Fringe')):
                light = .75+.25*light
                visible += .52*(len(samples)-visible)
            if slot == 4 and ob.name.startswith('Fringe'):
                # A honey shadow beneath the knot and the low temple turn.
                y = 157-v.co.z/SCALE
                x = v.co.x/SCALE
                light *= 1-.72*exp(-((y-74)/1.97)**2)-.49*exp(-((x+27)/15)**2-((y-110)/12)**2)
                light *= 1-.29*exp(-((x+25)/11)**2-((y-90)/13)**2)
                # The underturn at the hairline picks up less studio light.
                light *= 1-.46*exp(-((y-100+.81*x)/3)**2-((x+8)/19)**2)
                light *= 1-.47*exp(-((x-13)/3.03)**2-((y-90)/7)**2)
                light *= 1-.19*exp(-((x-1)/12)**2-((y-88)/8)**2)
                visible *= 1-.58*exp(-((x+27)/13)**2-((y-96)/15)**2)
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
    tone = ('#c98254','#cd955f','#dfc9d1','#ffc7a3')[slot-1]
    paint(slot, [int(tone[i:i+2],16) for i in (1,3,5)], filename)
    face = material('Expression', filename, (.566, .548, .544, .523)[slot-1])
    skin = material('Vinyl', tone, .454)
    skin_shadow = material('SkinShadow', '#512c20', .66)
    mitt = material('Mitt', ('#cb935e','#231817','#debba3','#362119')[slot-1], .502 if slot == 2 else .49)
    raven = material('Hair', '#110a08' if slot == 1 else '#200c06', .623 if slot == 1 else .566)
    lock = material('HairHigh', '#180d09' if slot == 1 else '#190d07', .552 if slot == 1 else .518)
    coat = material('Jacket', ('#120b09','#a80f0c','#9f415a','#224bc0')[slot-1], (.458,.579,.548,.47)[slot-1])
    cloth = material('Trousers', ('#130d0b','#af1e18','#6c3026','#244db8')[slot-1], (.41,.425,.49,.46)[slot-1])
    hinge = material('Joint', '#110b09', .50)
    edge = material('Piping', '#fde1bf', .48)
    ink = material('Recess', '#0d0808', .65)
    cream = material('Linen', '#d9c9bc', .52)
    trim = material('Fold', '#95837c', .585)
    sash = material('Band', ('#3b302b','#500807','#a48a74','#8a80a2')[slot-1], (.425,.472,.481,.537)[slot-1])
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
