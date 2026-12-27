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

sys.path.insert(0, str(Path(__file__).resolve().parent))
import cloth_fuse
import fist_fit

OUT = Path(__file__).resolve().parents[2] / 'assets/characters'
# These painted textures are embedded in the GLB during export.
TEX = Path(__file__).resolve().parents[3] / 'build/textures/fighter'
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
        lid = 121.18-.16*(x-12)
        tint([108,47,25], .6*spot(12,118,22,6))
        tint([38,13,9], (.94+.1*fleck)*spot(12,brow,10,1.65))
        tint([67,25,13], .8*spot(13,lid,9,2.8))
        tint([223,156,113], 1.13*spot(13,lid+.38,5.64,1.2))
        tint([35,13,8], 1.3*spot(12.4,lid,1.9,1.45))
        tint([235,190,143], .97*spot(12.4-.51*side,lid-.09,.71,.58))
        tint([66,24,13], .7*spot(13,lid+1.92,5.5,.85))
        tint([255,188,133], .34*spot(15,126.7,9,3.2))
        # A narrow, warm bridge remains visible between the two sockets.
        tint([241,170,112], .41*spot(1,122.7,2.17,3.57))
        tint([80,29,14], .21*spot(11,123.7,9.56,2.64)*np.maximum(side,0))
        tint([196,122,82], .5*spot(1,130,4.4,5))
        tint([111,42,16], .58*spot(2,132.41,5.48,.91))
        tint([38,15,8], .93*spot(5.1,131.7,1.73,.8))
        tint([113,39,19], .57*spot(22,138,6,11))
        tint([119,43,22], .32*(1-side)*spot(17,137,9,11))
        tint([226,138,79], .23*spot(11,133,6,5.4)*np.maximum(-side,0))
        tint([72,32,18], (.26+.12*fleck)*spot(19,147,9,9))
        # The moustache leaves a clean arc of bare upper lip and then turns
        # down at the corners. The goatee follows the underside of the chin.
        arch = 136.51+.023*x*x+.24*np.cos(x*.69)
        tint([55,20,11], (.97+.18*fleck)*spot(6.5,arch,6.8,.88))
        tint([65,21,10], (.75+.11*fleck)*spot(12.71+.27*(y-140),140,1.37,2.82))
        seam = 138.71+.011*x*x+.018*x*side
        tint([219,128,85], .71*spot(0,seam,9,2.28))
        tint([73,25,15], 1.32*spot(0,seam,10.67,.66))
        tint([234,172,125], .72*spot(2.3,seam-1.14,2.27,.75))
        tint([254,193,154], .88*spot(2,seam+1.34,2.84,.86))
        tint([87,33,17], .54*spot(2,144,9,1.12))
        tint([255,221,181], 1.37*spot(.54,147.45,2.53,1.89))
        tint([83,31,14], (.41+.19*fleck)*spot(11,145,10,2.91))
        tint([123,55,29], .56*spot(6,130.8,2.29,3.1)*(1-side)*.5)
        tint([96,33,14], (.14+.15*fleck)*spot(9,143,16,10))
        tint([255,207,164], .57*spot(14,lid+2.89,5.42,.77))
        tint([41,12,6], 1.25*spot(0,152,22,2.18))
        tint([25,10,6], np.clip((y-149.53-.003*x*x)*1.41,0,1)*np.exp(-(x/18)**4))
    elif slot == 2:
        tint([118,49,25], .54*spot(13,118,36,16))
        tint([80,22,11], .62*spot(13,122,12,4))
        tint([228,150,102], .52*spot(16,126,8,1.63))
        tint([68,20,10], .43*spot(1.5,115,1.31,4.81))
        tint([252,184,125], .76*spot(0,116,2.9,4.92))
        brow = 115.8-.225*(x-12)+.012*(x-12)**2
        tint([36,11,7], (1.24+.25*fleck)*spot(12.2,brow,9.63,2.56))
        lid = 120.72-.15*(x-12)
        tint([160,91,63], .86*spot(14,lid,5,.87))
        tint([58,19,9], 1.1*spot(12,lid,1.43,1.1))
        tint([240,170,107], .62*spot(11.5,lid-.2,.57,.48))
    elif slot == 3:
        # Powder stops at the jaw. A fine line near the outer corner is
        # compressed between the two fleshy pads of each closed eyelid.
        lid = 120.5+.038*(x-14)**2+.3*side
        tint([237,215,224], .86*spot(5,108,11,11))
        tint([137,51,49], .72*spot(23.6,125,6,28))
        tint([91,44,39], .76*spot(12,113.9+.059*(x-15)**2,6.9,.98))
        tint([136,53,63], .66*spot(14,118.4,8.41,4.79))
        tint([104,44,45], (.39-.12*side)*spot(6,118.31,7,6.1))
        tint([232,129,147], .32*spot(21,122,5.1,4.24))
        tint([249,186,193], .71*spot(14,lid-1.55,6,1.08))
        tint([63,18,25], (1.7+.21*fleck)*spot(14,lid,5.73,1.14))
        tint([255,225,230], .59*spot(14,lid+1.45,6,.97))
        tint([250,226,231], .81*spot(12,127.2,10,4.24))
        tint([255,238,233], .81*spot(12,125.1,4.5,1.36))
        tint([120,38,47], .55*spot(19,121.31,3.6,1.1))
        tint([255,246,242], .49*spot(10.4,126.4,4.03,2.94))
        tint([255,171,187], .24*spot(22,131,6,5))
        tint([118,50,51], .81*spot(3.8,131.45,2.15,.82))
        tint([135,66,65], .46*spot(1,132.4,4.87,1.04))
        fold = 9+.83*(y-133)
        tint([116,48,55], .54*spot(fold,134,1.32,4.33))
        tint([255,231,237], .57*spot(fold+2.76,133,1.91,4.08))
        tint([120,39,44], .83*spot(13,136.4,1.65,1.72))
        seam = 139.08-.011*x*x+.01*side*x
        span = np.clip(1-(x/11.91)**2,0,1)**.62
        def smile(offset,width):
            return np.clip((width*span-np.abs(y-seam-offset*span)+.4)*1.28,0,1)*np.clip(12.35-x,0,1)
        tint([181,49,75], smile(.51,4.14))
        tint([126,36,56], smile(.03,2.1))
        tint([235,189,192], smile(-.33,1.46))
        # The upper edge reflects as one strip. Enamel darkens under it.
        tint([145,62,67], (.75+.21*fleck)*spot(2.25-.24*side,seam+.14,.98,1.3))
        tint([150,63,69], (.58+.16*fleck)*spot(6.16+.31*side,seam-.19,1.13,1.19))
        tint([255,128,156], .85*spot(2,seam-3.11,6,.72))
        tint([255,145,157], .77*spot(1.4,seam+3.13,5.21,.94))
        tint([131,53,59], .36*spot(1,144,8.4,1.12))
        tint([255,237,239], 1.1*spot(0,146.91,10.6,3.49))
        tint([254,215,211], .6*spot(15,140,3.65,4.84))
        tint([185,100,91], .43*spot(5,130.8,2.87,1.96)*np.maximum(-side,0))
        tint([97,39,41], .86*spot(8,152.43,12,3.24))
    else:
        # The G 42.9 turn reveals very little white below the raised outer
        # corner. The warm pearl paint comes right up against the upper lash.
        tint([255,212,180], .81*spot(6,108,15,11))
        tint([255,240,217], .72*spot(4,110,6.8,6.2))
        tint([228,133,96], .48*spot(23,128,8,19))
        tint([151,69,55], .54*spot(12,115.7+.046*(x-14)**2,8,.83))
        tint([174,84,65], .6*spot(14,120.4,10,4.51))
        tint([146,68,49], .42*spot(6,119.4,5.43,4.45))
        u = (x-13.58)/5.08
        axis = 121.38-.54*u+.73*side
        arc = np.clip(1-u*u,0,1)**.77
        lid = axis-1.59*arc
        aperture = np.clip((1.64*arc-abs(y-axis)+.23)*1.73,0,1)*arc**.22
        tint([78,28,14], 1.31*spot(18.75,lid+1.77,2.76,2.28))
        tint([62,19,11], 1.57*spot(14.9,lid,5.12,1.24))
        tint([217,153,118], aperture)
        tint([146,87,48], aperture*1.21*spot(13.8,axis,2.36,2))
        tint([255,225,177], aperture*spot(13.8,axis+.42,1.84,1.58))
        tint([115,65,42], aperture*.91*spot(13.8,axis-.22,.88,1.26))
        tint([255,255,242], aperture*1.97*spot(13.8-.98*side,axis,.86,.85))
        tint([255,222,186], .78*spot(11.96,126.04,7.45,3.45))
        tint([158,59,31], (.48-.24*side)*spot(4,130,2.39,4.82))
        tint([255,219,193], (.51+.34*side)*spot(12,135,11,9))
        tint([137,54,30], .72*spot(1,133.88,4.92,.88))
        tint([103,35,18], .69*spot(4,133.45,1.37,.68))
        tint([255,204,165], .53*spot(3,136,8,3.52))
        tint([210,93,73], .32*spot(18,142,9,11))
        tint([255,221,203], .62*spot(11,131,5.23,2.27)*np.maximum(0,side))
        tint([250,181,142], .31*spot(13,132,6,4)*np.maximum(0,-side))
        # Bow above the seam, small teardrop below. Both taper into dimples.
        seam = 141.61-.39*np.exp(-((x-3)/2.6)**2)+.009*x*x-.028*side*x
        width = np.clip(1-(x/9.83)**2,0,1)
        bow = seam-(2.31+.89*np.exp(-((x-3)/2.2)**2))*width
        low = seam+4.09*width**1.16
        tint([205,89,91], np.clip((np.minimum(y-bow,low-y)+1.45)*.52,0,1)*width**.22)
        tint([254,147,135], .79*spot(3,seam-1.75,3.22,.98))
        tint([240,135,133], 1.4*spot(0,seam+1.96,5.39,1.59))
        tint([97,28,21], 1.21*spot(0,seam,8.44,.73))
        tint([137,42,31], .66*spot(8.88,seam+.55,1.9,1.55))
        tint([255,226,202], .96*spot(1,seam+1.76,3.51,1.07))
        tint([134,43,38], .66*spot(2,low,6.4,1.07))
        tint([255,217,184], .62*spot(1,150,7,3.12))
        tint([156,55,26], .77*spot(0,155,18,3.5))

    # Two scales of pigment noise remain visible in the selector mip.
    rgb += (front*(1.02,.98,.69,.72)[slot-1]*(3.4*mottling(82,34)+7.9*fleck+7.7*mottling(458,198)))[:,:,None]
    img = Image.fromarray(rgb.clip(0,255).astype('uint8'))
    img.filter(ImageFilter.GaussianBlur(1.87)).resize((512,512),Image.Resampling.LANCZOS).save(TEX/filename)
    if slot == 1:
        rng = np.random.default_rng(453)
        grain = rng.normal(127, 5, (512,512))
        Image.fromarray(grain.clip(0,255).astype('uint8')).save(OUT/'textures/grain.png')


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


def grid(parent, name, mat, rows, closed=True, reverse=False, uv_y=None, uv_x=None, caps=(0,-1)):
    """Shared ring topology with a per-loop UV split. Caps use planar UVs.

    caps lists the end rings to seal. Leave a sleeve or a cuff mouth open.
    """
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
        for j in [k % m for k in caps]:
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


def loft(parent,name,mat,keys,steps=2,n=16,warp=None,caps=(0,-1)):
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
    return grid(parent,name,mat,rows,caps=caps)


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
    ball(driver, name+'Ball'+side, mat, pivot, radius, 8 if name in ('Waist','Neck','Ankle') else 18)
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
    if name == 'Neck' and slot != 3:
        lining = skin_shadow
    if name == 'Ankle' and slot == 4:
        lining = mat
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


# The hip and knee of active_ragdoll_fighter.gd. Every shell is bound rigidly
# to its body, so a joint modelled anywhere else tears open when it folds.
HIP = 253
KNEE = 313
KNEE_X = 21


def cuff_mouth(lower, rim, x, y, outer, inner, warp, depth=13, hollow=None):
    """A thin rolled rim around a dark hollow, with the forearm peg inside.

    P4 cuff profile: rim 3-4 units, mouth 24 across, wrist 16.
    """
    loft(lower,'CuffRim',rim,[(y-3,outer-.9,outer-.9,x),(y-.6,outer,outer,x),(y+.6,outer-.1,outer-.1,x),
         (y+1.1,(outer+inner)/2,(outer+inner)/2,x),(y+.5,inner,inner,x),(y-1.6,inner-.2,inner-.2,x)],
         1,48 if kit else 24,warp,caps=())
    loft(lower,'CuffHollow',hollow or ink,[(y-1.2,inner-.1,inner-.1,x),(y-depth*.6,inner*.86,inner*.86,x),
         (y-depth,inner*.7,inner*.7,x)],1,48 if kit else 24,warp,caps=(-1,),)

def sculpt_head():
    # Separate cross-sections at the zygoma, jaw angle and chin. The rear
    # half of the final rings returns into the articulated neck peg.
    profiles = {
        1: [(85,1,1,0),(88,13,14,0),(99,26,25,-1),(111,28,27,-1),
            (120,27,26,0),(127,26,24,1),(132,24.5,22,2),(139,21.8,20,3),
            (145,18.7,17,5),(149,15.3,14,6),(152,10.7,10,8),(155,5.2,7,7),(157,1,1,3)],
        2: [(85,1,1,0),(94,22,22,0),(104,27,26,-1),(112,28,27,-1),
            (120,27.8,26.5,0),(126,27,25.4,.8),(132,26.5,23,1),
            (140,22,19,3),(147,16.8,15,5),(153,12.1,10,8),(157,1,1,14)],
        3: [(85,1,1,0),(95,24,23,0),(104,28,26,-1),(112,29.3,27,-1),
            (121,28.5,26.5,0),(128,27.45,25,1),(133,25.44,23,2),(138,22.54,20.5,4),
            (143,18.69,17,5),(147,14.37,13.9,7),(150,10.18,10,7),(153,5,6,3),(157,1,1,0)],
        4: [(85,1,1,0),(89,16,15,0),(99,25.8,24,-1),(110,28.6,27,-1),
            (119,28.1,26,0),(126,27.5,25,1),(132,25.4,23.7,2),
            (137,23.9,21.1,3.4),(142,21.14,18.8,5.1),(147,16.77,15.8,6.7),
            (151,11.6,12.5,10),(154,8.1,9.5,12),(156,5,6,12.5),(157,1,1,11)]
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
                    lid = 121.18-.16*(q-12)
                    relief = (3.6*g(12,116.8-.34*(q-8),12,3)
                        - 3.27*g(13,lid,9,3.32) + 1.3*g(13,lid+.36,5.8,1.45)
                        - .55*g(13,lid+2.25,7,1.07) - 1.22*g(1,116,2,5)
                        + 4.01*g(18,127.08-.26*(q-15),9,5)
                        - 1.45*g(21,135,6,5.6) + 1.7*g(23,142,6,6)
                        + 5.6*g(0,124.9,4.36,8.78) + 5.67*g(0,130.8,5.5,3.56)
                        + 2.64*g(5.8,131.57,3.19,2.32) - 1.17*g(5.3,132.1,2,1)
                        + 3.26*g(1,139,13,5.5) - 1.16*g(11+.59*(y-137),138,1.9,4.43)
                        + 1.08*g(2,137.83,8,1.24) + 1.01*g(1,140.19,8,1.28)
                        + 3.66*g(0,147,12,4.13) - .39*g(0,147,2,2))
                elif slot == 2:
                    relief = (3.14*g(13,115.65-.23*(q-12)+.009*(q-12)**2,11,3.08)
                        - 3.2*g(14,120.1,10,3.52) + 1.3*g(13,121,6,1.54)
                        - .41*g(1.55,114.5,1.27,4.33) + .39*g(4,115,1.81,4.21)
                        + 1.36*g(13,124-.16*(q-8),9,2.11) + 3.75*g(18,129,9,6)
                        + 5.55*g(0,125,4.65,8) + 4.1*g(0,131.5,6.2,3.3))
                elif slot == 3:
                    lid = 120.5+.038*(q-14)**2
                    smile = 139.08-.011*q*q
                    relief = (1.41*g(15,114,11,3.46) - 1.91*g(13,119,9,3.91)
                        + 1.57*g(14,lid-1.48,6.15,2) - .76*g(14,lid,5.78,1.07)
                        + 2.05*g(14,lid+1.73,9,2.42) + 5.28*g(17,128,8.56,5.93)
                        - 1.44*g(22,135,5,4) + 3.46*g(0,124,4.3,7.94)
                        + 4.23*g(0,130,5.39,3.81) + 2.01*g(5,130.75,2.78,2.18)
                        - .97*g(4,132.4,2.34,1.03) + 2.72*g(0,138,15,6)
                        - 2.02*g(13,136,2.32,2.18) - 1.07*g(9+.83*(y-133),134,1.51,4.62)
                        + 1.05*g(2,smile-2.8,9,1.55) - .68*g(0,smile,11,1.77)
                        + 1.22*g(1,smile+2.91,7.7,1.48) + 2.44*g(0,146.73,10,3.68))
                else:
                    # Round zygoma blending into a long oblique cheek plane.
                    # Carry the chin forward as the back of the jaw recedes.
                    lid = 121.5-.16*(q-13.8)
                    relief = (.82*g(4,108,17,10.5) + 1.2*g(15,115.3,10,4.35)
                        - 1.31*g(13,120,9.6,3.8) + 1.42*g(14,lid,5.87,2.14)
                        + .55*g(14,124.4,7.4,1.7) + 3.27*g(17,127.4,9.4,5.91)
                        + 4.63*g(0,125,4.31,8.18) + 5.16*g(0,132.41,4.51,3.25)
                        + 1.66*g(5,132.85,3.11,2.36) - .71*g(4,133.4,2,1.16)
                        + 2.15*g(17,136,10,7.8) + 3.21*g(0,140,15,6.6)
                        + .59*g(2.64,139.85,5.21,1.59) + .85*g(0,143.24,5.1,2.23)
                        - .52*g(9,141.8,2.16,1.69) + 3.36*g(0,151.7,8.4,5.15))
                grain = .035*sin(.82*x+.62*y)*cos(1.27*y-.63*x) + .025*sin(1.63*x-.82*y)
                z += (relief+grain*(1.12 if slot < 3 else .29))*cos(a)**.6
            turn = (1.10, 1.37, 1.44, .83)[slot-1]*max(0,cos(a))
            if slot == 3:
                # The upturned chin leans slightly to the right under the grin.
                turn += 1.17*max(0,min(1,(y-131)/14))
            if slot == 4:
                y_offset = 1.88*max(0,min(1,(y-138)/18))
            else:
                y_offset = 0
            row.append((x+turn,y+y_offset,.95*z))
        rows.append(row)
        vs.append((y-85)/72)
    grid(head,'PaintedFace',face,rows,uv_y=vs,uv_x=[
        i/count-.5*sin((2*i/count-1)*pi)/(2*pi) for i in range(count+1)])
    for s in (-1,1):
        if slot == 2:
            sweep(head,'Ear',skin,[(26*s,132,0,1),(28*s,126,1,3),
                  (29.96*s,119.7,1,2.52),(31.47*s,117.6,0,1.32),(32.61*s,116.42,0,.52)])
            continue
        ball(head,'Ear',skin,(26.6*s,126,0),(5.25,8,4))
        ball(head,'Concha',skin if slot >= 3 else skin_shadow,(27.6*s,125,2.35),(3.2,5.5,2))
        sweep(head,'Helix',skin,[(28*s,122,4,1),(31*s,122,4,1.2),
              (31*s,126,4,1),(29*s,130,4,.55)])
    neck = (10,11,11) if slot >= 3 else (13,12,13)
    joint(head,'Neck',skin,neck,85,1.1,axis=(0,-1,0))
    if slot == 3:
        loft(torso,'NeckRing',ink,[(159.13,10.5,13.6),(159.38,10.93,14.9),(159.86,10.93,14.9),(160.14,10.31,14)],2,32,
             lambda x,y,z,a:(x,y-.66*sin(a)**2,z))
        loft(torso,'PorcelainNeck',skin,[(150,9,11.4),(153,10,12.8),(156,10.27,14),(158.65,10.35,14.5)],3,32)
    stem = 10 if slot >= 3 else 13
    loft(torso,'NeckStem',skin,[(158,stem,14),(160,stem+1,14),
          (165,15,15),(171,20,17)],1)


def hair():
    # F 79 and C 52 show three overlapping masses. The high crown rolls
    # back from the part, leaving a single continuous sweep over the brow.
    def crest(x,y,z,a):
        t = max(0,(y-89)/26)
        return (x+.36*sin(10*a-.16*y), y+1.84+t*(17-24*cos(a)),
                z+.33*sin(16*a-.21*y)-t*5.7*max(0,cos(a)))
    crown = loft(head,'Crown',raven,[(73.5,2,2,-1,-4),(74.8,10,11,-1,-4),
         (78,17,19,0,-4),(84,24,25,2,-4),(95,32,31,3,-4),
         (105,35,31,3,-4),(115,32,28,3,-5)],4,64,crest)
    for loop in crown.data.uv_layers.active.data:
        loop.uv.x += 18
    loft(head,'Part',raven,[(84,1,1,-21,4),(86,8,11,-21,5),
         (93,15,19,-21,5),(102,17.8,22,-21.8,5),(111,17,20,-22,4),
         (118,12,15,-26,4),(129,10,13,-26,4),(141,4,8,-25,5)],
         4,48,lambda x,y,z,a:(x+.38*sin(14*a+.13*y),y+.39*sin(6*a),z+.49*cos(21*a+.13*y)-6*max(0,sin(a))**2))
    # The cross sections run from the part to the temple. Offset the
    # lower latitude along the comb so the seam rises diagonally at left.
    sections = [(-19,92,18,97,21),(-17,87,21,101.4,24),
        (-14.5,85,23,105.86,27),(-9,82.42,20,111.39,29),(-3,82.25,19,115,30),
        (4,82.36,17,117.28,30),(11,85,17,116.44,29),(18,89,16,115.77,27),
        (25,94,14,115,23),(31,101,11,118,18),(35,106,9,119,13),
        (39,114,7,122.45,9),(41.1,120,5,122.41,6)]
    arcs = spline(sections,6)
    rows = []
    for t in np.linspace(0,1,29):
        row = []
        for x,top,z0,hem,z1 in arcs:
            width = max(.06,min(1,(x+21)/12,(44-x)/16))
            flow = x-15.5*t**1.91
            flutes = .115*sin(1.3*flow)+.085*sin(2.34*flow)+.19*sin(.65*flow)
            tips = (1.74*sin(.83*flow)+.52*sin(1.67*flow)+1.17*sin(1.4*flow))*t**7
            row.append((x-width*6.11*(1-t), top+(hem-top)*t+tips*width,
                        z0+(z1-z0)*t+width*(9.83+1.16*flutes)*sin(pi*t)**.61))
        rows.append(row)
    # Roll the lower lip of the fringe back into the scalp.
    for k in (1,2,4,7):
        rows.append([(x-.34*k,y-.67*k,z-1.22*k) for x,y,z in rows[28]])
    grid(head,'Fringe',lock,rows,False,uv_x=np.linspace(4,5,len(arcs)))
    for x,y,z in [(6,119,30),(10,117.6,29),(17,116,27),(22,114.5,25),(40,122,9)]:
        sweep(head,'Tip',lock,[(x-12,y-11,z-1,1),(x-7,y-6,z+1,2.4),
              (x-3,y-2,z,1.7),(x+1,y,z-.7,.06)],steps=3,n=8)
    for i in range(5):
        sweep(head,'CrestTip',raven,[(-11,77,4,1),(-3,72.2+i*1.3,5+i,.58),
              (6+3.4*i,71.23+1.82*i+sin(i*4),4+i,.49),(9+i*4.45,71.4+2.1*i+.79*sin(3*i),4,.08)],steps=3)
        sweep(head,'Tip',raven,[(22,89+i*3,9,1),(31,93+i*4,12,.93),
              (36,99+i*4,11,.54),(41+2*sin(i*4),104+i*4,10,.04)])
    # Fine ends catch the kicker just above the right eye.
    for x,z in [(0,29),(7,30),(11,29),(16,28),(22,24)]:
        sweep(head,'EdgeTip',lock,[(x-8,105,z,1),(x-4,111,z+3.2,1.34),
              (x,115,z+2,1.05),(x+3,117.43+1.61*cos(x),z,.06)],steps=3,n=7)
    # The ear curtains and nape remain part of Crown for editor swaps.
    for i in range(6):
        sweep(head,'Wisp',raven,[(-30,117,9,2),(-33,129,8,1.46),
              (-34+i,141+i,7,.77),(-35+i,148+1.97*i+sin(i*5)*3,6,.04)],steps=2,n=6)
    # Small feather cards share the Fringe UV cutouts in both shaders.
    for x,y,z,dx,dy in [(-34,131,10,-3,15),(-32,136,12,-1,17),(-29,143,5,1,17),
                       (-26,138,5,1,22),(-33,121,7,-4,16),(31,101,10,11,13),
                       (30,108,16,14,13),(24,88,10,13,12),(32,119,10,1,16),
                       (-6,108,31,13,12),(7,109,30,12,10)]:
        rows = []
        for t in np.linspace(0,1,6):
            rows.append([(x+t*dx+u*dy*.24, y+t*dy-u*dx*.24-1.5*sin(t*pi),z+sin(t*pi)-3*t*t)
                         for u in (-.5,.5)])
        grid(head,'Feathers',lock,rows,False,uv_x=[-2,-1])
    for k in range(13):
        x = -33+.77*k
        sweep(head,'Wisp',lock,[(x,113,10,1.4),(x-1,131,9,1.08),
              (x-2,135+k,9,.66),(x-3+2.1*sin(k),142+1.16*k+5*sin(3*k),7,.07)])
    for s in (-1,1):
        # Stagger the tips over the ears and along the back of the collar.
        for i,tip in enumerate((153,164,159,169,164,170,167)):
            tip -= 6 if s < 0 else 3
            x = (32-i*2)*s+(2.27 if s>0 else .36)
            z = 4-i*5
            sweep(head,'Nape',lock if i == 1 else raven,
                  [(x*.9,98,z,3),(x,114,z,5,7),(x*.94,133,z,3.17,5.58),
                   (x*.87,tip-9,z-2,2.79,3.61),(x*.93+s*sin(i*4)*4,tip+s*2,z-4,.1)],n=8)
        for i in range(3):
            x = s*(25+3*i)
            sweep(head,'SideLock',raven,[(x,107,14,3),(x+2*s,126,12,3),
                  (x-s,138+i*3,11,1.36),(x-s*(6-i),151-i*4+3*s,9,.08)])
    # A long lock rolls toward the kicker alongside the right cheek.
    edge_lock = sweep(head,'TempleEdge',lock,[(31.6,115,16,.3),(31.93,124,17,.89),
                      (31.28,133,16,1.04),(28.48,143,15,.86),(26.7,150,14,.17)],steps=3,n=9)
    for loop in edge_lock.data.uv_layers.active.data:
        loop.uv.x += 20
    sweep(head,'Tail',raven,[(0,118,-26,12,8),(0,142,-25,11,9),
          (5,159,-24,8,7),(22,166,-28,4,5),(30,172,-29,.22)],n=10,flute=.015)


def jacket():
    # The waist ball is flattened, with only its equatorial band exposed.
    joint(torso,'Waist',sash,(24.5,15,18),82,1.6,axis=(0,-1,0))
    loft(torso,'Insert',cream,[(166.1,14,13),(172,23,19),(186,30,22,0,1),
         (199,28,22,0,1),(206,26,19),(210,26,20),(214,25,19),
         (221,24,18),(227,25,19),(230,24,18),(230.5,19,15)],3,48,
         lambda x,y,z,a:(x,y,z*(.92 if cos(a) < -.2 else 1)+(
             (.75*sin(.52*y+1.3*sin(2.2*a))+.4*sin(.93*y-2*a)) if kit else 1.22*cos(a*34+.043*y)+.63*cos(a*47))*exp(-((y-188)/20)**2)))
    loft(torso,'Belt',sash,[(212,24,18),(214,26,20),(218,26,20),
                           (219,25,18.8)],2)
    # The two front edges diverge above the throat and below the fasteners.
    # Rows: height, half span, depth, angle from centre, centre offset.
    profile = [(151.3,21,21,.72,-1),(152.7,21,21,.69,-1),(158,21,20,.53,0),
        (164,21,20,.425,0),(168,32,22,.31,0),(173,38,23,.25,0),
        (182,37,25,.258,0),(192,36,26,.31,0),(200,34,24,.39,0),
        (208,32,22,.43,0),(217,31,21,.49,0),(225,30,20,.55,0),
        (233,31,21,.64,0),(242,33,23,.739,0),(243,32.8,22.9,.75,0)]
    rows = []
    for y,w,d,opening,dz in spline(profile,2):
        row = []
        opening *= .96+.02*max(0,y-200)/43+.11*exp(-((y-163)/7)**2)
        for i in range(33):
            a = opening+(2*pi-2*opening)*i/32
            fold = (1.8*sin(a*8+.08*y)*exp(-((y-176)/9)**2)
                    + 1.49*sin(a*9-.071*y)*exp(-((y-229)/20)**2)
                    + .59*sin(a*13+.23*y)*exp(-((y-201)/25)**2)
                    - .95*exp(-((y-194+8*sin(a*5))/3.3)**2))
            row.append(((w+fold)*sin(a), y, (d+fold)*cos(a)+dz))
        rows.append(row)
    # From the right lapel, around the back and up the opposite edge.
    shell = grid(torso,'SplitCollar',coat,rows,False)
    solid = shell.modifiers.new('Turned lining','SOLIDIFY')
    solid.thickness = SCALE*1.25
    binding = material('Lapel','#9c8e88',.56)
    for i in (0,-1):
        path = [(*r[i],.84+.15*sin(r[i][1]*.61)) for r in rows]
        if kit:
            path = []
            for p in (r[i] for r in rows):
                turned = exp(-((p[1]-168.5)/8.5)**4)*(p[0] > 0)
                path.append((p[0]+2.6*turned,p[1],p[2]+.5*turned,.42+.2*sin(p[1]*.47)*(1-turned)+3.4*turned,.5+.25*turned))
        sweep(torso,'LapelBinding',binding,path,steps=1,n=6)
        for y in () if kit else (205,219):
            x,_,z = min(path,key=lambda p:abs(p[1]-y))[:3]
            s = 1 if x>0 else -1
            sweep(torso,'Frog',trim,[(x-2*s,y,z+.5,.44),(x,y,z+.7,.84),
                (x+3*s,y-.2,z-1,.52),(x+5*s,y-.4,z-2,.24)],axis=(0,1,0))
            ball(torso,'Toggle',trim,(x-s,y,z+.85),(.94,1.1,.8),6)
    for row in (rows[0],rows[-1]):
        sweep(torso,'HemBinding',trim,[(*p,.49) for p in row],axis=(0,1,0),steps=1,n=6)

    if kit:
        return
    # Brush strokes on the viewer's left lapel, U 43.8.
    ink_white = material('BrushInk','#aaa0a1',.58)
    # Contours of the individual strokes, in the 10 x 17 chest print.
    strokes = [
        [(3.6,.2,1),(3,2.4,1.15),(1.31,4.61,.24)],
        [(2.8,2.9,.33),(5.8,1.8,.76),(7.7,.69,.97),(9.3,2.14,1),(6.3,6.2,.94),(4.7,7.63,.25)],
        [(.4,7.35,.12),(3.7,5.38,.85),(7.1,2.37,.62)],
        [(4.24,5.34,.71),(5.32,7.44,1.33),(4.49,11,1.19),(3.65,14.61,.89),(.2,16.6,.13)],
        [(2.3,8.31,.43),(3.68,9.25,.92),(6.47,9.65,.45)],
        [(1.42,11.61,.85),(3.35,11.61,1.31),(6.95,10.87,.46)],
        [(2.4,12.6,.34),(5.32,13.61,1.05),(8.7,16.55,.67),(9.41,16.91,.21)]]
    for stroke in strokes:
        path = []
        pts = spline(stroke,4)
        for j,(u,v,r) in enumerate(pts):
            du,dv = (pts[min(j+1,len(pts)-1)]-pts[max(j-1,0)])[:2]
            scale = r/math.hypot(du,dv)
            cross = []
            for off in (-scale,0,scale):
                x,y = u-23.35+dv*off,171.4+.91*v-du*off
                row = min(rows,key=lambda row:abs(row[0][1]-y))
                side = sorted((p for p in row if p[2]>0),key=lambda p:p[0])
                z = np.interp(x,[p[0] for p in side],[p[2] for p in side])
                cross.append((x,y,z+1.42+.1*(off==0)))
            path.append(cross)
        grid(torso,'Brush',ink_white,path,False)


def make_fist(hand,s,x,y):
    """Sculpted fist with its own wrist ball. fist_fit places the mesh.

    The black jacket and Master Mei are bare-handed. The red mask wears a
    black glove over a bare ball, thumb and fingertips. Master Ren's fingerless
    glove also covers the ball.
    """
    cover = ('bare','full_glove','bare','fingerless')[slot-1]
    # Master Ren's knuckles are cooler than the face paint.
    bare = material('HandSkin','#b5886a',.427) if slot == 4 else skin if slot == 2 else mitt
    fist_fit.fit(hand,s,SCALE,bare,cover,mitt,mitt if slot == 4 else bare,
                 axis=centers[hand.parent]-centers[hand])


def arm(s,side):
    upper = part('UpperArm'+side,torso,(44*s,185,0))
    lower = part('LowerArm'+side,upper,(50*s,222,0))
    wrist_x = 55.6*s-1
    wrist_y = 258-1.6*s
    hand = part('Hand'+side,lower,(wrist_x,wrist_y,0))
    joint(upper,'Shoulder',coat if kit else hinge,9.5,67,1.4,side,(s,0,0))
    loft(upper,'SleeveCap',coat,[(174,2,2,42*s),(176,7,7,43*s),(183,10.4,10.4,44*s),(189,10,10,44*s),
        (196,10,10,45*s),(201,11.2,11.2,46*s),(202,10.5,11,46*s),
        (202,7.7,8,46*s)],2,warp=lambda x,y,z,a:(x-2.18*s,y-.128*s*x,z))
    loft(upper,'CapCut',coat if kit else ink,[(200,10.7,10.7,43.7*s),(204.5,11,11,44.3*s)] if kit else
         [(201,9,9,44*s),(203.5,9,9,44*s)],1)
    loft(upper,'UpperSleeve',coat,[(203,9,9,46*s),(203.2 if kit else 204,11.3,11.3,(46.4 if kit else 47)*s),
        (216,12,12,49*s),(221,11.2,11,51*s),(221.5,8.9,9,51*s),
        (218,8,8,50*s)],1,warp=lambda x,y,z,a:(x-2.18*s,y-(.128*s*x*max(0,1-(y-203)/13) if kit else 0),z))
    joint(lower,'Elbow',coat,10.2,76,.7,side,(7*s,37,0))

    def sleeve_cut(x,y,z,a):
        if kit:
            # The elbow rim is a clean ring. The ripples open towards the cuff.
            loose = min(1,max(0,(y-224)/12))
            return (x-2*(y-222)/36-2.18*s,y-.18*s*x*loose-1.6*s*(y-222)/36,
                    z+loose*(.34*sin(a*6+.11*s*y)+.17*cos(a*9-.067*y)))
        return x-2*(y-222)/36-2.18*s,y-.18*s*x-1.6*s*(y-222)/36,z+.38*sin(a*6+.11*s*y)+.2*cos(a*9-.067*y)

    loft(lower,'BellSleeve',coat,[(225,8,8,51*s),(222.5,9,9,51*s),
        (222.5,11.5,11.5,51*s),(225,12.5,12.5,52*s),(239,16,16,55*s),
        (247,18.5,18.5,57*s),(249,18.6,18.6,57*s),(249.6,17.4,17.4,57*s),
        (248.4,15.3,15.3,57*s)],
        3,48 if kit else 24,sleeve_cut,caps=(0,))
    loft(lower,'CuffLining',edge,[(246,15.4,15.4,57*s),(249,16.6,16.6,57*s),
        (252,16.8,16.8,57*s),(254.2,16.3,16.3,57*s)],1,48 if kit else 24,sleeve_cut,caps=())
    cuff_mouth(lower,edge,57*s,255,16.2,8.9 if kit else 9.4,sleeve_cut)
    loft(lower,'WristPeg',skin if kit else mitt,[(240,7.3,7.3,wrist_x-1.5*s),(251,7.3,7.3,wrist_x)],2)
    make_fist(hand,s,wrist_x,wrist_y)


def leg(s,side):
    thigh = part('Thigh'+side,pelvis,(16*s,HIP,0))
    shin = part('Shin'+side,thigh,(KNEE_X*s,KNEE,0))
    foot = part('Foot'+side,shin,(26*s,383,0))
    joint(thigh,'Hip',cloth,10,80,1.1,side)
    joint(shin,'Knee',cloth,10.4,78,.5,side,(5*s,KNEE-HIP,0))

    def crease(x,y,z,a):
        d = y - 262 - .38*s*x
        e = y - 297 + .78*s*x
        f = (1.1*exp(-((d-3)/3)**2)-.83*exp(-(d/3)**2)
             + 1.00*exp(-(e/4)**2)-.78*exp(-((e-4)/3.5)**2))
        f = 1.58*f*max(0,cos(a))+1.03*sin(6*a+y*.056*s)+.48*sin(9*a-.042*y*s)
        # Carry a shallow off-axis fold from knee to the bias-cut hem.
        t = max(0,min(1,(y-KNEE)/52))
        f += t*(1.1*sin(4*a+.042*y+s)+.55*cos(3*a-.04*y))
        if x*s < 0:
            # Both legs meet in one centre seam under the yoke.
            z *= max(.02,abs(cos(a)))**(-.8*(1-min(1,max(0,(y-258)/12))))
        # G 36: below the crotch a wide arch parts the legs.
        x += 1.5*s*min(1,max(0,(y-262)/12))*min(1,max(0,(352-y)/22))
        return x*(1.086-.022*t)-1.19+.39*f*sin(a),y-t*(1.3*s-.051*s*x+.32*sin(a*3)),z+.52*f*cos(a)

    loft(thigh,'Breeches',cloth,[(HIP-4,11,14,16*s),(HIP+5,13,19,15.6*s),
         (265,14.6,19,16.4*s,1),(278,14.8,18,17.6*s,2),(294,15,16,19*s,3),
         (KNEE-2,15.45,15,20.5*s,1.5),(KNEE,15.45,14.9,20.5*s,1)],4,32,crease,caps=(0,))
    loft(shin,'Flare',cloth,[(KNEE,15.45,14.9,20.5*s,1),(KNEE+2,15.6,15.1,20.5*s,1.2),
         (324,17,17,21*s,1.8),(340,20,19,22*s,2),(354,21.6,22,25*s,1),
         (357,21.7,22,25*s,1),(358,20,20,25*s,1),(358,17,18,25*s,1)],4,32,crease,caps=(-1,))
    loft(shin,'TrouserLining',edge,[(356,18,19,25*s),(363,18,18,25*s),
         (366,16,16,25*s),(366,10,10,25*s),(365,9,9,25*s)],1,warp=crease)
    loft(shin,'AnkleStem',material('Peg','#946436',.56),[(365,9,9,25*s),(372,6,6,26*s),
         (374,5,5,26*s),(375,4,4,26*s),(378,4,4,26*s)],2)
    joint(foot,'Ankle',mitt,7,44,1.2,side,(7*s,383-KNEE,-4))

    slip_on(foot,s)


def slip_on(foot,s):
    def turnout(x,y,z,a):
        # A broad, slightly squared toe projects out from a narrow heel.
        return (x*(1+.19*cos(a))+(.32*s-.08)*z-1.72*min(1,(y-386)/20),
                y+(5 if kit else 6.5)*max(0,cos(a))**2*exp(-((y-393)/4)**2),z*(1+.29*sin(a)**2))

    def low(x,y,z,a):
        # 5bf 61.5 shows the duel slip-on from the side: long, flat, low heel.
        x,y,z = turnout(x,y,z,a)
        if kit:
            # Toe 60 units ahead of the ankle, heel 12 behind.
            z *= 1+min(1,max(0,z/16))*min(1,max(0,(y-392)/16))
            y += .14*(420-y)*min(1,max(0,(y-386)/8))
        else:
            # 4FB 655: a low, slim slipper, its toe drawn out flat.
            z *= 1+.42*min(1,max(0,z/16))*min(1,max(0,(y-392)/16))
            y += (420-y)*min(.45,max(0,z-6)/48)
        return x,y,z

    loft(foot,'Instep',skin if kit else mitt,[(386,6,7,26*s),(391,7.8,9.6,26*s),
         (395,8.2,9.8,26*s),(401,8.4,9.4,27*s,1)],2,24,low)
    loft(foot,'Slipper',shoe,[(391,8.2,10,26*s),(395,10.2,12,26*s),
         (400,12,15.5,27*s,3),(405,15.2,20,30*s-1,8),(412,16.8,24,31*s-2,11),
         (415,16.5,24,31*s-2,11),(417,16.1,24,31*s-2,11)],2,28,low)
    k = .955 if kit else 1
    loft(foot,'Outsole',sole,[(416,16.2*k,24*k,31*s-2,11),(417,16.8*k,24.5*k,31*s-2,11),
         (419,16.5*k,24*k,31*s-2,11),(420,15.3*k,23*k,31*s-2,11)],1,28,low)


def seat_mask(mask):
    """Lay the mask's sides on the cheek. Its rim must not stand off the jaw."""
    skull = next(ob for ob in head.children if ob.name.startswith('PaintedFace'))
    tree = BVHTree.FromPolygons([v.co for v in skull.data.vertices],[p.vertices for p in skull.data.polygons])
    for v in mask.data.vertices:
        w = min(1,max(0,(abs(v.co.x)/SCALE-11)/8))
        near = tree.find_nearest(v.co)[0]
        out = Vector((v.co.x,v.co.y,0)).normalized()
        away = v.co-near
        gap = away.length*(1 if away.dot(out) > 0 else -1)/SCALE
        seated = near+(away.normalized() if gap > .1 else out)*SCALE*min(.9,max(.4,gap))
        v.co = v.co.lerp(seated,w)
    mask.data.update()


def masked():
    # G 41.25. The 163 px brim is tilted across the eye slit. The inner
    # return of the cone leaves a dark recess visible from below.
    binding = material('Brim','#86481e',.34)
    # Stagger the weave across alternating rows, with variation in both dyes.
    rng = np.random.default_rng(176)
    v,u = np.indices((256,512))
    # Each diagonal reed passes above its neighbour on alternate courses.
    # Both the spacing and the width vary along the cone.
    warp = (u + 1.4*np.sin(.12*v) + .43*v)/4
    weft = (v + .64*np.sin(.23*u) - .34*u)/5
    cross = np.cos(pi*warp)*np.cos(pi*weft)
    high = np.where(cross > 0,np.sin(pi*warp)**2,np.sin(pi*weft)**2)
    weave = 4.67*(high-.5) + 1.41*cross + rng.normal(0,2.82,u.shape)
    weave += np.asarray(Image.fromarray(rng.normal(0,2.65,(84,63)).astype('float32')).resize((512,256)))
    # Dyed bands follow the loft rings, from sun-bleached straw near
    # the tip to the darker woven return over the binding.
    grade = np.interp(v,[0,42,48,66,86,108,128,151,180,255],
                         [35,35,26,19,-2,-12,-19,-22,-19,-9])
    grade -= 2.1*np.exp(-((v-47)/2.3)**2) + 8*np.exp(-((v-126)/2)**2)
    dye = [101,45,10] + weave[:,:,None] + grade[:,:,None]*[1,.96,.55]
    Image.fromarray(dye.clip(0,255).astype('uint8')).save(TEX/'weave.png')
    straw = material('Straw','weave.png',.406)

    def brim(x,y,z,a):
        ripple = .09*sin(17*a+.09*y)+.07*cos(29*a-.06*y)+.09*sin(5*a+.61)
        return (.99*x-.74+.52*exp(-((y-77)/19)**2),
                y+.053*x-.094*z+.993+ripple*1.35+.09*sin(47*a)*min(1,abs(x)/48),z)

    cone = loft(head,'ConicalHat',straw,[(63.4,.22,.22),(68,5.61,5.61),(75,15.1,15.1),
         (83,28,28),(94,49,49),(101.4,65,65),(105.4,74,74),(107.6,81,81),
         (109.43,81,81),(109,75,75),(103,59,59),(92,35,35),(89,26,26)],2,96,brim)
    for loop in cone.data.uv_layers.active.data:
        loop.uv.x += 14
    # The soft cap and the flattened rolled rim have separate finishes.
    finial = loft(head,'Finial',binding,[(63.1,.43,.43),(65.1,2.81,2.81),(69.8,8.42,8.42),
         (72.45,12.04,12.04),(73.36,13.39,13.39),(74.12,13.53,13.53),(74.46,11.8,11.8)],2,64,brim)
    for loop in finial.data.uv_layers.active.data:
        loop.uv.x += 10
    loft(head,'BrimBinding',binding,[(106.4,78,78),(106.96,81.6,81.6),
         (108.28,82.33,82.33),(109.34,82.33,82.33),(109.84,81.3,81.3),
         (109.74,79,79),(109,77,77)],1,128,brim)
    # Both surfaces leave with BrimBinding when the hat is unequipped.
    # The polished lip occupies its own UV island to take a narrower glint.
    lip = loft(head,'Lip',binding,[(107.89,82.28,82.28),(108.26,82.64,82.64),
         (109.22,82.66,82.66),(109.47,82.15,82.15)],1,128,brim)
    for loop in lip.data.uv_layers.active.data:
        loop.uv.x += 2
    mask = material('RedSilk','#dd1e15',.365)
    def drape(x,y,z,a):
        # The rim peaks on the nose and falls to the jaw, drawn in to stay
        # on the narrowing cheek, then runs level round the back.
        side = 1-exp(-(x/15)**2) if cos(a) > 0 else 1
        edge = side*max(0,140-y)*.45
        behind = .15*max(0,-cos(a))*min(1,edge/5)
        x,z = x*(1-.012*edge-behind),z*(1-.0135*edge-1.6*behind)
        ridge = 4.11*exp(-(x/9.3)**2-((y-133)/16)**2) + .84*exp(-(x/3.4)**2-((y-127)/4.7)**2)
        gather = sin(7*a+.11*y)*.61+.51*cos(4*a-.24*y)
        return (x*(.99-.038*exp(-((y-151)/7.5)**2))+.7,
                y+edge+.39*sin(3*a)+.31*exp(-((y-124)/5)**2),z+(ridge+.35*gather)*cos(a))
    loft(head,'Mask',mask,[(124.48,24.6,24.8,0,2),(125.6,26.9,27.4,0,2),(132,27.5,27.8,0,3),
         (140,25,25,0,4),(148,20.3,21,0,5),(153,16,18,0,5),(155,14.46,16,0,6)],3,36,drape)
    seat_mask(head.children[-1])

    if kit:
        return

    def vest(x,y,z,a):
        crease = y-202-.42*abs(x)+1.3*sin(a*4)
        tuck = 1.87*exp(-(crease/3.7)**2)-1.72*exp(-((crease+4)/2.7)**2)
        billow = 1.6*sin(a*6+y*.058)+1.11*cos(a*11-y*.046)
        chest = 2.7*exp(-((abs(x)-16)/12)**2-((y-188)/11)**2)
        notch = 2.7*max(0,cos(a))**4*max(0,1-abs(x)/3.4)*exp(-((y-158.5)/4)**2)

        pucker = (.9*sin(12*a+.18*y)+.5*sin(19*a+.28*y))*exp(-((y-186)/17)**2)
        return x,y+notch,z+cos(a)*(.24*billow+.68*chest+.48*tuck+.08*pucker)-notch*.28
    loft(torso,'Vest',coat,[(157.18,18.31,16),(160.45,23.6,18),(164.5,32.6,21.2),(168.5,37.6,22.8),(171.5,40.4,23.8),(174,40.6,24.3),(178,39.2,24.7),(184,37.8,25),
         (195,37.4,26),(206,33.6,22.8),(219,32.5,21.6),(223.6,32.6,21.8),(225,31,20)],5,66,vest)
    # A shallow triangle of the peg remains above the V of the vest.
    grid(torso,'Throat',skin,[[(-w,y,z),(0,y,z+.38),(w,y,z)]
         for y,w,z in [(154,6,14),(158,4.4,15.4),(161,2.6,16.6),(163.6,.26,18)]],False)
    joint(torso,'Waist',sash,(26,12,18),81,1.25,axis=(0,-1,0))
    loft(torso,'Belt',sash,[(223,29.5,19),(225,30.4,20),(229,30,21),(231,28,20)])
    loft(pelvis,'WaistRoll',coat,[(230,27,19),(232.4,32,21),(240,33.6,22.6),
         (242.2,33,22),(242.2,29,19)])
    loft(pelvis,'Seat',cloth,[(240,31,17),(249,32.5,16),(257,28,13),(264,12,8)])


def pinned_hair():
    # G 34. Two side lobes, high roll, exposed pins and short temple wisps.
    brass = material('Pins','#d9a04d',.38)
    bevel = material('Antique brass','#b57829',.397)
    bone = material('CarvedIvory','#f6d999',.39)
    # A broad combed front roll down to the scalloped hairline. A smaller
    # knot sits on top of it, set back from the roll.
    def roll(x,y,z,a):
        t = min(1,max(0,(y-75)/33))
        # Swept up off the ear on each side, down again at the nape (4FB 1064).
        low = 131-12.5*exp(-((abs(math.atan2(sin(a),cos(a)))-1.3)/.42)**4)
        base = min(low, 94.93 + 68*(1-cos(a)) + 2.29*exp(-(x/5)**2) + .67*sin(15*a)+.26*cos(25*a))
        billow = .4*sin(9*a+.11*y) + .26*sin(16*a-.07*y)
        # Combed vertical strand ridges catch the strip light down the dome.
        billow += .13*cos(31*a+.44*sin(y*.12)+.2*sin(a*4)) + .07*cos(47*a+.08*y)
        # G 34: the sides swell straight into the puffs, one mass from the crown.
        x *= 1+.21*abs(sin(a))**5*exp(-((y-104)/11.5)**2)
        return (x+.64, y+(base-108)*t*t-.39*t,
                z+billow*sin(pi*t)+.71*exp(-((y-84)/4.42)**2)+1.09*exp(-((y-74)/2.1)**2))
    # The tall front dome tapers up into a second, narrower crown dome.
    coil = loft(head,'Coil',lock,[(68,4,4),(70,14,12),(74,22,21),(81,30.3,28),
         (92,35.87,32),(101,37.18,33),(106,34.2,29),(108,32,25),(106,28,19)],3,88,roll)
    for loop in coil.data.uv_layers.active.data:
        loop.uv.x += 6
    def knot(x,y,z,a):
        return x-.57, y, z+.27*cos(23*a+.2*y)
    bun = loft(head,'Topknot',lock,[(61.6,2,2,0,-4),(62.9,10,8,0,-4),(66,17.2,14.1,0,-4),
         (71,21.4,18,0,-3),(76,24.4,19,0,-2),(81,25,18,0,-2)],3,44,knot)
    for loop in bun.data.uv_layers.active.data:
        loop.uv.x += 16
    for s in (-1,1):
        # Wide side puffs flare out horizontally beneath the front roll.
        # Tucked high and tight against the temples, no droop below the ear.
        # They grow out of the roll, so no second lump shows from the side.
        sweep(head,'Roll',raven,[(s*8,93,3,9),(s*22,100+s,2,11),
              (s*33.4+.35,103.9+1.56*s,0,10),(s*34.7+.13,109.6+1.51*s,-1,9.5),
              (s*33.6+.07,116+1.14*s,-1,7.9),(s*31.9+.39,125,-2,5.4),
              (s*28.4+.68,135.41,-3,2.4)],steps=5,n=40,flute=.022)
        sweep(head,'Wisp',lock,[(s*29,111,11,.4),(s*28.3,119,12,1.5),(s*27,128,12.4,1.3),
              (s*25.6,138,11.4,.9),(s*24,149+s,11,.33)],n=9)
        # Tiny linked drops catch light against the temple wisps.
        ball(head,'Stud',bone,(s*26.5,132,13),(1.16,1.42,.94))
        sweep(head,'Earring',brass,[(s*26.5,132,13,.43),(s*25,140,13,.34),
              (s*24,148+s,13,.41)],n=8)
        ball(head,'Drop',brass,(s*24,149+s,13),(.76,1.33,.74))
    # G 34 and 4FB 1064: an ivory collar round the root of the level pin.
    sweep(head,'Clasp',bone,[(-39,91.2,-7,1.9),(-38.5,91.2,-7,2.9),(-34.5,91.45,-6.6,3),(-31,91.7,-6.4,2.6)],
          axis=(0,0,1),n=14)
    # Two skew pairs, measured at the outer ferrules in G 34. The shafts
    # run behind the rolls. Only the exposed ends have the wider gold cap.
    for x,y,dy in [(-70.45,89.23,-.063),(-54.94,140.82,.63),(61.43,79.36,-.435),(64.65,105.75,-.074)]:
        step = 1 if x > 0 else -1
        sweep(head,'Hairpin',brass,[(x-step*d,y-d*dy,-8,r) for d,r in
              [(43,1.33),(14,1.61),(10,1.52),(6,1.81),(0,1.81)]],axis=(0,0,1),n=10)
        # A solid ferrule widens briefly at the end. A narrow stripe of
        # polished metal catches on the upper facet, leaving no slot.
        sweep(head,'PinTip',bevel,[(x-step*d,y-d*dy,-8,w,h) for d,w,h in
              [(7,1.52,1.71),(4,1.96,2.23),(1.5,2.43,3.22),
               (-.6,2.39,3.27),(-2.28,2.01,2.76),(-3.12,.92,1.75)]],
              axis=(0,0,1),steps=1,n=9)
        if dy < 0:
            sweep(head,'Inlay',bone,[(x-step*d,y-d*dy-.36,-5.94,.54,h) for d,h in
                  [(3.61,.84),(.64,1.32),(-1.46,1.63),(-2.33,.68)]],
                  axis=(0,0,1),steps=1,n=7)


def blonde_hair():
    # Raised loop with a scalloped outer edge. Leave daylight between
    # the ridge of the crown and the underside of the rolled knot.
    gold = material('Blonde','#dfaa5a',.368)
    def ruffle(x,y,z,a):
        flute = .52*sin(12*a+.12*y)+.29*sin(21*a-.28*y)
        arch = 5.04*max(0,cos(a))**2*min(1,max(0,(y-66)/8))
        return x+flute*sin(a)+.6,y+.44*sin(3*a)+.24*flute-arch,z+flute*cos(a)
    bun = loft(head,'Bun',gold,[(66,2,2,-6,-20),(67.3,8.87,8,-6,-20),
         (71.5,15.34,14,-6,-21),(75.4,18.62,17,-6,-21.5),(80,20.2,18,-6,-21),
         (86,18.4,16,-5.5,-19),(91,13,11,-5,-16)],4,76,ruffle)
    for loop in bun.data.uv_layers.active.data:
        loop.uv.x += 8
    def parting(x,y,z,a):
        t = y/100
        # Shape the exposed forehead independently of the crown radius.
        hem = 116.91-26.81*exp(-((a-.403)/.619)**2)-3*exp(-((a+1.45)/.51)**2)
        hem += 1.21*sin(3*a)+.35*sin(13*a)
        # cOZ 39.62: behind the ears the hair is swept up from the nape.
        nape = .5-.5*math.tanh((cos(a)+.42)/.2)
        hem += 21*nape
        x,z = x*(1-.13*nape*t**4),z*(1-.13*nape*t**4)
        flow = a+1.41*t
        comb = (.37*sin(27*flow)+.23*cos(17*flow+.31)+.21*cos(41*flow))*sin(pi*t)
        comb += sin(pi*t)*(4.29*exp(-((flow-.27)/.36)**2)-4.1*exp(-((flow+.159)/.104)**2))
        comb -= 2.85*exp(-((a-.46)/.089)**2)*sin(pi*t)
        comb += 2.19*exp(-((flow-.83)/.109)**2)*sin(pi*t)
        return (x-1.68+comb*sin(a),72.51+32.49*t-1.94*exp(-((a+.82)/.48)**2)*sin(pi*t)+(hem-105)*t**2,
                z+comb*cos(a)+5.26*exp(-((a+.45)/.68)**2)*sin(pi*t))
    fringe = loft(head,'Fringe',gold,[(0,2,2),(6,12,11),(21,23,21),(46,33,29),
         (73,36,32),(88,36,31),(97,34,28),(100,31,25),(98,26,20)],
         5,152,parting)
    for loop in fringe.data.uv_layers.active.data:
        loop.uv.x += 12
    for s in (-1,1):
        # The front wisp curls behind the ear instead of hanging straight.
        sweep(head,'Temple',gold,[(s*31,104,8,4.12),(s*32,116,4,3.61),
              (s*30.8+1.42,124,2,3.28),(s*28.75+1.43,132-2*s,3,2.98),(s*25.5+.5,140-2*s,4,.61)],
              steps=4,n=20,flute=.064)
        sweep(head,'Wisp',gold,[(s*33,110,6,1.6),(s*32.4+.6,121,5,1.42),
              (s*32.33+1.46,130,4,.79),(s*30.2+.69,139-2*s,6,.19)],steps=3,n=8)
        for k in range(3):
            sweep(head,'EarWisp',gold,[(s*32,114,4+k,1),(s*(31.6-k)+1.31,123,7+k,1.2),
                  (s*(29-k)+1.5,131-s+k,7,1.11),(s*(25-k),139-2*s+sin(4*k),6,.17)])


def wrap_edge(t):
    """Angle of Master Mei's skirt edge, t from obi to hem."""
    return float(np.interp(t,[0,.3,.5,.62,.73,.87,1],[-.6,-.6,-.43,-.24,-.05,.1,.17]))


def wrap_outfit():
    pink = slot == 3
    if pink:
        pinned_hair()
        piping = material('WrapEdge','#aa8a79',.49)
        binding = material('Collar','#a65162',.46)
    else:
        blonde_hair()
    # The overlapping blue lapel continues past the point of the V and
    # disappears under the belt. Round off the outer edge of the fold.
    def jacket_fold(x,y,z,a):
        folds = (2.83*sin(a*10+.19*y)*exp(-((y-207)/19)**2)
                 + 2.16*sin(a*8-.13*y)*exp(-((y-177)/16)**2)
                 - 2.2*exp(-(x/4)**2-((y-190)/9)**2))
        if not pink:
            folds *= .5
            along = x+.7*(y-180)
            flap = 2.7*exp(-((along-4.4)/5.6)**2)-2.5*exp(-((along+2)/3.7)**2)
            folds += flap*exp(-((y-189)/24)**4)*max(0,min(1,2.5*cos(a)))
            # The hem closes evenly over the sash.
            folds *= .5-.5*math.tanh((y-212)/3)
        return x,y,z+cos(a)*(.39 if pink else .94)*folds
    wrap = loft(torso,'Wrap',coat,[(161,13,13),(167,22,18),(177,35.3,21),(187,35.9,24,0,2),
         (194,32 if pink else 32.8,22,0,2),(202,25 if pink else 30.3,19),*([(214,23,17),(223,22,16)] if pink else
          # cOZ 39.62: the tunic hangs over the sash all the way round.
          [(212,28.9,20.5),(217.5,27.6,22.3),(219.4,26.8,22),(220,24,18)])],8 if pink else 10,132 if pink else 180,jacket_fold)
    # The V lies on the cloth. Above it, the same sheet hugs the neck stem, so
    # neither the inset nor the lapels stand off the shoulders from the side.
    hull = np.array([(150,10.4,13.2,0),(158,11,14.4,0),(161,13.4,14.6,0),(167,22,18,0),
                     (177,35.3,21,0),(187,35.9,24,2),(194,32,22,2)],float).T

    # Measure the finished cloth. The key table alone misses its spline and folds,
    # and the neck stem or the lining then breaks through the inset.
    cloth_tree = BVHTree.FromPolygons([v.co for v in wrap.data.vertices],
                                      [p.vertices for p in wrap.data.polygons])

    def on_cloth(x,y,lift):
        rx,rz,cz = (float(np.interp(y,hull[0],k)) for k in hull[1:])
        a = math.asin(max(-.97,min(.97,x/rx)))
        z = jacket_fold(x,y,rz*cos(a),a)[2] if y > 161 else rz*cos(a)
        z += cz
        origin = xyz((rx*sin(a),y,60))-centers[torso]
        # Rest on the highest fold nearby, not in the trough between two.
        for dx in (-1.2,0,1.2):
            for dy in (-1.2,0,1.2):
                hit = cloth_tree.ray_cast(origin+Vector((dx,0,dy))*SCALE,Vector((0,1,0)))[0]
                if hit is not None and hit.y < 0:
                    z = max(z,-hit.y/SCALE)
        return rx*sin(a),y,z+lift

    top,bottom,wide = (161.4,167.4,14.6) if pink else (162.2,183,16.2)
    rows = []
    # Her skin sheet starts below the neck ring and rises out of the stem.
    above = [160.7,161] if pink else np.linspace(top-8,top,4,endpoint=False)
    for y in [*above,*np.linspace(top,bottom,24)]:
        t = max(0,(y-top)/(bottom-top))
        w = wide*(1-.98*t) if y >= top else 10.2
        lift = .7-2.2*max(0,1-(y-160.7)/1.6) if pink else .7
        rows.append([on_cloth(w*u,y,lift) for u in np.linspace(-1,1,25)])
    inset = material('Inset','#c49a99' if pink else '#d1ac9c',.51)
    grid(torso,'Inset',inset,rows,False)
    if pink:
        for side in (-1,1):
            path = [on_cloth(side*wide*(1-.98*t),top+(bottom-top)*t,.7) for t in np.linspace(0,1,10)]
            sweep(torso,'CrossBinding',binding,[(*q,.92) for q in path],steps=1)
    else:
        lining = material('Inner collar','#9494be',.58)
        for side in (-1,1):
            # Rounded lapels turn in at the throat and cross at the sternum.
            rows = []
            for i in range(19):
                t = i/18
                y = top-.8+(bottom-top+1.6)*t
                x = side*(wide+.4-(wide+1.4)*t+.72*sin(pi*t))
                rows.append([on_cloth(x+side*u,y+.57*u,.55+side*.3+.95*sin(pi*(u+.72)/2.97))
                             for u in (-.72,0,.63,1.52,2.25)])
            grid(torso,'Lapels',lining,rows,False,side<0)
    joint(torso,'Waist',sash,(20,10,15),80,1,axis=(0,-1,0))
    if pink:
        def silk(x,y,z,a):
            # Stacked horizontal pleats with two pressed grooves.
            fold = .38*cos((y-198)*2*pi/7.5) + .13*sin(2*a+.3*y)
            fold -= 1.34*exp(-((y-204.5)/1.24)**2) + .87*exp(-((y-215)/1.55)**2)
            fold += .38*sin(7*a+.14*y)
            return x+fold*sin(a),y+.45*sin(3*a-.16*y),z+fold*cos(a)
        loft(torso,'WrapBelt',sash,[(199.7,26,24),(203.74,26.25,25),(212.8,24.94,23),
             (222,25,21),(226,24,20),(228,22,18)],5,36,silk)
    else:
        loft(torso,'WrapBelt',sash,[(218,25,21),(222,25,21),(227,24,18),
             (230,23,18),(232,20,16)])
        # cOZ 41: the band is tied in front, one flat turn over the crossing.
        for x,z in ((-11.6,17.3),(-6,18.6)):
            loft(torso,'Knot',sash,[(218.6,2.2,1.4,x,z),(219.6,3.3,2.6,x,z),(224.4,2.8,2.9,x,z),
                 (229,3.2,2.4,x,z-.8),(230,2.2,1.2,x,z-.8)],3,16)
    loft(pelvis,'Seat',coat if pink else cloth,[(232,21,16),(240,27,20),
         *([(251,30,20),(259,23,16),(264,11,12),(266,4,10)] if pink else
           [(251,30,20),(260,25,16),(268,15,13),(274,7,10),(276.5,3,7)])])
    if pink:
        loft(pelvis,'WaistTrim',material('WaistStrip','#b49789',.56),[(231,22,17),
             (232,27,22.5),(235,28,23.5),(236.2,25,20)],2,24,
             lambda x,y,z,a:(x,y+.5*sin(5*a),z+.35*sin(9*a+.4*y)*cos(a)))
    else:
        # Recess the waistband under the overlapping hip panels.
        loft(pelvis,'WaistTrim',sash,[(227,21,15),(229,23,18),
             (232,23,18),(236,21,16)])
    if pink:
        # The rose skirt is a continuous pleated shell between two short tabs.
        def pleats(x,y,z,a):
            t = (y-235)/59
            crease = a+.35-.63*t**2
            fold = 1.3*sin(5*a-4*t) + .8*cos(7*a+3*t)
            fold -= 7.3*exp(-(crease/.14)**2)
            fold += 3*exp(-((crease-.21)/.22)**2)
            # Keep the underlap behind the returning outside hem.
            tucked = 2.6*exp(-((a-.51)/.74)**4)
            return x,y+t*(1.72*sin(4*a)-2.9*max(0,cos(a))**12),z+(.59*fold-tucked)*cos(a)
        loft(pelvis,'Pleats',coat,[(236,23,20),(241,26,22),(264,34,24.2),
             (277.6,37.5,25),(280.6,39,26.6),(287,39.4,27.1),(291.5,39,26.8),(294.2,35.6,24),(294,31,20),(291,27,17)],5,72,pleats)
        # The overlapping skirt hangs from the obi and turns under toward
        # the right hip. Its free edge shadows the pleats underneath.
        rows = []
        for t in np.linspace(0,1,26):
            row = []
            for u in np.linspace(0,1,31):
                a = wrap_edge(t)+u*(1.8-.4*t*t)
                radius = 24+13*sin(1.45*t)
                fold = 2.07*sin(14*a-3*t)*exp(-2.8*t)+0.6*sin(8*t+2*a)+.36*cos(7*a+22*t)
                fold += 1.6*exp(-((t+.26*u-.8)/.18)**2)
                # The hem balloons over the thigh, then turns back under itself.
                # 4FB 1064: the hem is a thick band turned up on the outside.
                bubble = 1.7/(1+math.exp(-(t-.76)/.02))-5.5*max(0,(t-.9)/.1)**2
                # A full rounded lip stands along the edge.
                bubble += 1.5*exp(-((u-.09)/.09)**2)*min(1,4*t)
                bubble -= .7*exp(-((t+.3*u-.62)/.07)**2)
                z = (24.6+4.6*sin(1.6*t)+fold+bubble)*cos(a) + 1.2*sin(t*pi)
                # G 34: the hem lifts into a notch where the two halves meet.
                notch = 2.2*exp(-((a-.12)/.2)**2)*t**5
                row.append((radius*sin(a)+1,236+54*t+3.5*sin(pi*u)*t-notch,z))
            rows.append(row)
        overlap = grid(pelvis,'WrapFold',coat,rows,False)
        overlap.modifiers.new('Rolled hem','SOLIDIFY').thickness = SCALE*2.4
    for s in (-1,1):
        rows = []
        for t in np.linspace(0,1,11 if pink else 41):
            row = []
            for i in range(25 if pink else 49):
                angle = pi*i/24
                if pink:
                    # G 34 and 4FB 1070 s: a cream flap on each hip, hung from
                    # the belt, flaring clear of the skirt, corners rounded.
                    u = i/12-1
                    a = 1.62+u*(.78+.1*t)
                    drop = 31-7.5*abs(u)**3.2
                    row.append((s*(25.5+11.8*t**.8)*sin(a),233.6+drop*t,(23+11*t)*cos(a)))
                else:
                    # G 41: two crescent swags part left of centre, under the
                    # knot. The viewer's right one is longer. Traced hems.
                    start = -.25 if s > 0 else .2
                    a = start+(pi+.24-start)*i/48
                    turns,drops = (([-.25,-.05,.12,.3,.6,1,1.57],[4,13,21.5,28.5,35,38,33]) if s > 0 else
                                   ([.2,.4,.7,1.1,1.57],[9,20,27,28,25]))
                    hem = float(np.interp(a,turns,drops))
                    # Behind, both tails share one soft edge over the seat.
                    rear = .5-.5*math.tanh((cos(a)+.25)/.22)
                    hem += rear*(23.5+1.3*cos(2*a)-hem)
                    r = 24+14*t-3.4*t**5
                    # Each swag is laid in three layers. The folds fan out
                    # from the knot, every layer lapping over the next.
                    fan = min(1,max(0,(a-start)/.5))*(1-rear)
                    step = sum(1.45*max(0,1-(e-t)/.3)/(1+math.exp((t-e)/.014)) for e in (.4,.7))*fan
                    depth = (22.5+4.5*t+step+.5*sin(3*a+5*t)-2.2*max(0,(t-.85)/.15)**2)*cos(a)-4*rear
                    r += .7*step
                    # The top edge turns in under the belt. Nothing to look into.
                    tuck = exp(-(t/.05)**2)
                    r -= 5*tuck
                    depth -= 9*tuck*cos(a)
                    row.append((s*r*sin(a)+1.32,230+t*hem+2.12-1.4*tuck,depth+2+1.1*s))
            rows.append(row)
        panel = grid(pelvis,'SkirtPanel',material('HipFlap','#cdb497',.4) if pink else sash,rows,False,s<0)
        panel.modifiers.new('Fabric','SOLIDIFY').thickness = SCALE*(1.5 if pink else 1.5)
        if pink:
            hem = [r[0] for r in rows]+rows[-1][1:-1]+[r[-1] for r in rows[::-1]]
            sweep(pelvis,'PanelHem',piping,[(*p,.75) for p in hem],steps=1)


def alternate_arm(s,side):
    bare = slot == 2
    shell = skin if bare else silk if slot == 3 else coat
    upper = part('UpperArm'+side,torso,(44*s,185,0))
    lower = part('LowerArm'+side,upper,(50*s,222,0))
    x,y = (56.61,55.31,56.73)[slot-2]*s-1.67,(255.5,256.8,260.1)[slot-2]-1.6*s
    hand = part('Hand'+side,lower,(x,y,0))
    joint(upper,'Shoulder',shell,8.11,67,1.09,side,(s,0,0))
    cap = 10.7 if slot == 4 else 9.55
    loft(upper,'ShoulderCap',shell,[(175.76,2,2,42*s),(177.81,6,6,43*s),(183,8.63,8.74,43*s),(190,8,8,44*s),
         *([(201,9,9,46*s),(203,10,10,46*s),(204,7,7,46*s)] if bare else
           # A clean rim: it clears the swivel segment below on every side.
           [(197,cap-.75,cap-.75,46.3*s),(202.6,cap,cap,47.5*s),(203.6,cap-.15,cap-.15,47.6*s),(204,cap-.6,cap-.6,47.6*s),(204,7,7,47.6*s)])],2,32,
         warp=lambda x,y,z,a:(x*(1.07 if bare else .98)-1.7*s,y+.13*s*x,z))
    radius = 8.95 if bare else 10 if slot == 4 else 8.8
    top = 46 if bare else 45.2
    loft(upper,'Biceps',shell,[(198,6,6,top*s),(204.6,radius-(.3 if bare else .7),radius-(.3 if bare else .7),top*s),(211,radius,radius,47*s),
         (219,radius,radius,49.6*s),(221.5,7,7,50.5*s)],2,20)
    joint(lower,'Elbow',shell,8.2,76,.6,side,(7*s,37,0))
    if bare:
        loft(lower,'Forearm',skin,[(221,7.5,7,51*s),(227,8.6,8.5,51.4*s),
             (241,7.8,7.8,x-1.6*s),(248.6,7.2,7.2,x-.6*s),(249.6,5,5,x-.4*s)])
    else:
        def bias(u,v,z,a):
            scale = .94 if slot == 3 else 1+.046*max(0,(v-222)/30)
            return u*scale-2.06*s,v-.29*s*u+.57*sin(a*4),z*scale+cos(a)*1.48*sin(5*a+.134*v*s)
        loft(lower,'Bell',shell,[(219.5,8.2,8.2,51*s),(222,9.8,9.8,51.5*s),
             (233,11.3,11.3,54*s),(246,15,15,x),(249.4,15.3,15.3,x)],2,24,bias,caps=(0,))
        # Cream piping on Master Ren. Master Mei's mouth turns in without a trim.
        # 4FB 1070 s looks into her sleeve: a dull teal lining.
        cuff_mouth(lower,edge if slot==4 else shell,x,251,15.6,12.2 if slot==4 else 13.4,bias,
                   hollow=None if slot==4 else material('SleeveLining','#46605c',.5))
        loft(lower,'WristPeg',mitt,[(238,6.6,6.6,x-1.5*s),(y-6,6.6,6.6,x)],2)
    make_fist(hand,s,x,y)


def alternate_leg(s,side):
    thigh = part('Thigh'+side,pelvis,(16*s,HIP,0))
    shin = part('Shin'+side,thigh,(KNEE_X*s,KNEE,0))
    foot = part('Foot'+side,shin,(26*s,383,0))
    pink = slot == 3
    joint(thigh,'Hip',cloth,10,80,1.1,side)
    joint(shin,'Knee',cloth,10.6 if kit else (11,8,8.4)[slot-2],40 if kit else 56 if slot == 2 else 78,.5,side,(5*s,KNEE-HIP,0))
    ankle = skin if slot == 2 or kit else material('Ankle peg','#654124' if slot == 2 or kit else '#21140c',.41)
    if pink:
        ankle = material('Sandal strap','#75411e',.45)
    # G 34: her ankle ball is bare skin under a dark ring.
    joint(foot,'Ankle',material('BareFeet','#e6b689',.5) if pink else ankle,(5.1 if slot == 4 and not kit else 6.6) if slot >= 3 else 7.3,44,1.2 if slot >= 3 else .8,side,(7*s,383-KNEE,-4))

    def folds(x,y,z,a):
        if slot == 2:
            ripple = 1.5*sin(.4*y+.13*s*x+.4*sin(2*a))*exp(-((y-276)/24)**2)
            ridge = .3*sin(a*5+.086*y*s)+ripple*max(0,cos(a))
            ridge -= .73*exp(-((y-264+.41*x*s)/2.55)**2)
        else:
            ridge = 1.31*sin(a*6+.104*y*s)+.75*cos(a*4-.081*y*s)
            ridge += 1.39*sin(.36*y+.14*s*x)*exp(-((y-290)/19)**2)
            ridge += 1.33*sin(a*9+.085*y*s)*exp(-((y-265)/31)**2)
            if pink:
                ridge *= .3
            if slot == 4:
                # Master Ren's trousers hang in long, shallow vertical creases.
                # Two or three creases per leg and a short diagonal at the crotch.
                ridge = .16*ridge + .72*sin(5*a+1.7*s+.022*y)*max(0,cos(a))**.5
                ridge += .6*sin(3*a-.12*y*s)*exp(-((y-272)/11)**2)
                ridge += .45*sin(8*a+.32*y*s)*exp(-((y-360)/12)**2)
                ridge *= 1-(1 if kit else .92)*exp(-((y-KNEE)/(6 if kit else 9))**2)
                if kit:
                    # 5bf 59.25: slimmer, softer cloth with one long front crease.
                    ridge *= .5
                    ridge += 1.5*exp(-((x*s+3-.1*(y-262))/2.6)**2)*max(0,cos(a))*exp(-((y-276)/20)**2)
                    ridge -= 1.3*exp(-((x*s-1.6-.1*(y-262))/2.2)**2)*max(0,cos(a))*exp(-((y-272)/19)**2)
                    ridge -= 1.75*max(0,min(1,(y-250)/22))*(1-max(0,min(1,(y-284)/20)))
        if slot == 2 and x*s < 0:
            # Square the inner half off so both legs meet in one centre seam.
            meet = .8*(1-min(1,max(0,(y-259)/11)))
            z *= max(.02,abs(cos(a)))**-meet
        return x+ridge*sin(a),y,z+ridge*cos(a)

    if slot == 2:
        loft(thigh,'PuffedLeg',cloth,[(242,15,18,15*s),(260,19.45,22,17*s-1),
             (273,18.2,19,18.4*s-1),(284,17.3,17,19.6*s-1,2),(291,18,18,20*s-1,3),
             (302,18,18,21*s,2.6),(306.6,15.8,16,21*s,1),(307,14.6,14.8,21*s),(305.6,11.6,11.8,21*s)],6,36,folds,caps=(0,))
        # A closed dome about the knee pivot, so a bent knee shows no rim.
        loft(shin,'KneeCuff',cloth,[(297.4,3,3,21*s),(300,9.6,9.8,21*s),(303.5,13.2,13.4,21*s-.5,.5),(307,15.4,15.6,21*s-1,1),(313,17.55,18,22*s-1,2),
             (326,18,18,25*s-3,3),(334,15,15,25*s-3,2),(336,12,12,25*s-3,2)],3,24,folds,caps=(0,-1))
        for i,(y,r,end,r2) in enumerate([(333,14.2,347,12.8),(347,11.3,355,10.8),
                                         (355,11.4,366,10.9),(366,9.4,377,8.4)]):
            loft(shin,'ShinBand',hinge if i%2==0 else edge,[(y,r-1,r-1,26*s),
                 (y+1,r,r,26*s),(end-1,r2,r2,26*s),(end,r2-1,r2-1,26*s)],2,28,
                 lambda x,y,z,a:(x-2.61*min(1,(378-y)/17),y+.52*sin(3*a+.16*y)+.093*x*s,z))
    elif pink:
        loft(thigh,'Shorts',coat,[(247,10,11.5,14*s),(264,11.5,13,16*s),
             (284,12.6,13.8,18*s),(290,12.6,13.6,18*s),(292,11.4,12.4,18*s)],4,24,folds)
        # Match the tangent and diameter across the articulated knee.
        loft(thigh,'Tights',cloth,[(284,13,14,18*s),(301,11.67,12.1,19*s,1.6),
             (KNEE,11.2,11.8,20*s,.6)],2,24,caps=(0,))
        loft(shin,'Leggings',cloth,[(KNEE-.51,11.2,11.8,20*s,.6),(322,10.7,11.6,20.4*s,.8),
             (348,9.4,9.8,21.35*s),(357,9.2,9.7,21.94*s),(359,7.7,8,23*s)],2,24,caps=(-1,))
        loft(shin,'Calf',material('Ankle bronze','#d8a464',.43),[(354,6.5,6,23.61*s),(362,5.32,5,24.1*s),(378,4.52,4,25.6*s)])
    else:
        k = 1.82*s
        knee_x = 21*s if kit else 21*s-k*.4
        loft(thigh,'Breeches',cloth,[(243,13,16,14.5*s),(253,16.2,19,15.6*s,.6),(265,16.9,18.6,17.4*s-k*.7,1),
             (286,16.2+.5*kit,17.2,19.6*s-k*.7,1.2),(KNEE,13.9+1.1*kit,13.9+.6*kit,knee_x,0 if kit else .4),
             *([(KNEE+5,14.6,14.2,knee_x)] if kit else [])],6,44,folds,caps=(0,-1) if kit else (0,))
        loft(shin,'Gather',cloth,[(KNEE,13.9+1.1*kit,13.9+.6*kit,knee_x,0 if kit else .4),(334,12.8+.7*kit,13.4+.3*kit,23*s-k,1.2),
             (359,13.6,14,23.46*s-1.06),(369,12.2,11.6,24.47*s-1.11),(375,9.7,9.2,26*s)],5,36,folds,caps=(-1,))
        if kit:
            loft(shin,'AnkleTrim',sash,[(370,5.6,5.6,25.4*s),(377.4,5.8,5.8,26*s),(379,4.6,4.6,26*s)])
        else:
            # cOZ 39.62: a pale band, then a slim dark ankle down into the shoe.
            loft(shin,'AnkleTrim',edge,[(373,8,8,26*s),(376,7.7,7.7,26*s),(377.2,7,7,26*s),(377.4,5,5,26*s)],2,28)
            loft(shin,'AnklePeg',ankle,[(376,5.6,5.6,26*s),(383,5.6,5.6,26*s),(385,5.3,5.3,26*s)],2,24)

    if kit:
        slip_on(foot,s)
        return

    # G 41.25: the red outfit's feet splay evenly. The other two share a lean.
    splay = .41*s if slot == 2 else .32*s-.09
    shift = (-.6 if s > 0 else -3.57) if slot == 2 else -3.49

    def turnout(x,y,z,a):
        return x+splay*z+shift*min(1,(y-383)/21),y,z

    top = material('Tabi','#b58e6b',.45) if slot == 2 else (
        material('BareFeet','#e6b689',.5) if pink else shoe)
    if pink:
        # Compact sandal around the ankle, with exposed stem and toe joints.
        loft(foot,'Instep',top,[(384,4.9,5,26*s),(397,6,7,26*s),
             (406,9,12,27*s,2),(411,11.8,17,28*s,6),(415,11,16,28*s,6)],2,20,turnout)
        loft(foot,'Sole',sole,[(413.6,12.2,20.5,28*s,8),(415.4,13.1,22.4,28*s,8.4),
             (419,12.8,22,28*s,8.4),(420,11.5,19,28*s,8)],1,32,
             lambda x,y,z,a: turnout(x,y,z*max(.2,abs(cos(a)))**-.42,a))
        # G 34: five long toes side by side, inside the rim of the sole.
        for i in range(5):
            wide,tip = 2.35-.17*i,28.6-1.3*i
            sweep(foot,'Toe',top,[(*turnout((28+3.75*(i-2))*s,y,z,0),wide*k) for y,z,k in
                  ((409.5,11,.8),(411.3,17,.95),(412.3,tip-5,1),(412.7,tip-2,.98),(412.9,tip-.5,.7),(413,tip,.15))],n=10)
        # One thin band from rim to rim across the root of the toes.
        sweep(foot,'Strap',ankle,[(*turnout(28*s+10.6*sin(b),414.4-8.2*max(0,cos(b))**.6,14+2.5*cos(b),0),1.25)
                                  for b in np.linspace(-1.52,1.52,15)],axis=(0,0,1),steps=1,n=8)
        return
    if slot == 4:
        # cOZ 39.62: a low slope from the ankle to the toe, with one raised
        # band across it that ends in a lip above the toe cap.
        def vamp(x,y,z,a):
            # It lies on top only. The low toe carries on in front of it.
            band = .5*(math.tanh((z-13)/.4)-math.tanh((z-19.5)/.4))
            band *= .5-.5*math.tanh((abs(math.atan2(sin(a),cos(a)))-.95)/.12)
            band *= min(1,max(0,(412-y)/5)) # Never lifts the toe off the sole.
            return turnout(x,y-1.5*band,z+.3*band,a)
        # The top line runs straight from the ankle down to a low toe.
        loft(foot,'Instep',shoe,[(385.4,4.9,5.3,26*s),(386.6,5.8,6.2,26*s),(391,6.2,6.9,26*s,.5),
             (396,7.2,9.6,26.5*s,2.6),(401,9,12.95,27.2*s,4.65),(405,11.2,15.8,28*s,6.2),
             (409,13.5,18.85,28.7*s,7.95),(412,15,20.8,29*s,9.4),(414.6,15.4,21.6,29*s,10),(416,14.4,20.6,29*s,10)],12,80,vamp)
        loft(foot,'Sole',sole,[(414.2,14,21,29*s,10),(415.2,18.1,23.6,29*s,10),(418,17.9,23.4,29*s,10),
             (420,13.7,22,29*s,10)],1,24,turnout)
        return
    # The pale foot in G 41.25 has one split next to the big toe and no other
    # toes: a sock-like mould, flared and flat, with a crease up the instep.
    def split(x,y,z,a):
        # Seen from the side the foot is long and flat, near half a hat wide.
        z *= 1+.6*min(1,max(0,z/14))*min(1,max(0,(y-392)/16))
        y += (420-y)*min(.5,max(0,z-8)/52)
        x,y,z = turnout(x,y,z,a)
        front = max(0,min(1,(z-9)/13))
        line = 29*s+shift-5.2*s+splay*min(z,22)*.8
        groove = exp(-((x-line)/1.25)**2)*front*max(0,min(1,(y-398)/10))
        inner = (line-x)*s
        lobe = 1.9*front*exp(-((inner-5.5)/4)**2)
        crease = .8*exp(-((x-26*s-.1*z)/1.1)**2)*exp(-((y-390)/5)**2)*max(0,cos(a))
        return x,y+3*groove*max(0,1-(y-410)/10),z-9*groove+lobe-crease
    loft(foot,'Instep',top,[(379.5,6.9,7.4,26*s),(384,8.2,9.1,26*s),(388,9.2,9.4,26*s),
         (392,8.8,9,26*s),(400,11.2,14,27*s,3),(408,14.4,18.6,29*s,7),
         (414,16.38,21.6,29*s,9),(418,16.41,21,29*s,9),
         (420,15,18,29*s,8)],3,72,split)
    mould = foot.children[-1]
    skinned = BVHTree.FromPolygons([v.co for v in mould.data.vertices],[p.vertices for p in mould.data.polygons])
    path = []
    for t in np.linspace(.45,1,7):
        y,x = 404+14.6*t,29*s+shift-5.2*s+splay*(17+5*t)
        hit = skinned.ray_cast(xyz((x,y,70))-centers[foot],Vector((0,1,0)))[0]
        if hit is not None:
            path.append((x,y,-hit.y/SCALE-.1,.1+.26*t))
    sweep(foot,'ToeSplit',material('ToeShade','#5d4030',.6),path,steps=1,n=6)


def kit_hips():
    """5bf 59.25: white trousers, one soft flap from the navel over the left hip."""
    # The seat ends under the jacket hem. Below it the two legs meet in one
    # crotch fold, with no second garment line across the hips.
    loft(pelvis,'Seat',cloth,[(225.4,22,15.5,0,1),(228,26.2,18.2,0,1.6),(232,26,17.9,0,1.4),(240,27.6,19,0,.8),
         (246,31,19.8,0,.6),(252,31,20,0,.4),(257,25.5,19,0,.2),(263,17,16.5),(268.5,9,12.5),(272,3,8)],4,48,
         lambda x,y,z,a:(x,y,z+max(0,cos(a))*(.9*exp(-((x-1.5-.35*(y-250))/2.4)**2)-.8*exp(-((x-6-.5*(y-250))/2.6)**2))
                         *exp(-((y-254)/12)**2)))


def fuse_trousers():
    """One continuous pair of trousers.

    Separate seat and leg shells always show where they cross. Fuse them and
    press the hip fold into the cloth. scenes/characters/soft_cloth.gd bends the
    result between the pelvis, thighs and shins.
    """
    bpy.context.view_layer.update()
    shells = [ob for ob in bpy.context.scene.objects if ob.name.startswith(('Seat','Breeches','Gather'))]
    verts,faces = [],[]
    for ob in shells:
        start = len(verts)
        offset = centers[ob.parent]
        verts += [v.co+offset for v in ob.data.vertices]
        faces += [[start+i for i in p.vertices] for p in ob.data.polygons]
    raw = bpy.data.meshes.new('Fused')
    raw.from_pydata(verts,[],faces)
    solid = bpy.data.objects.new('Fused',raw)
    bpy.context.collection.objects.link(solid)
    voxels = solid.modifiers.new('Union','REMESH')
    voxels.mode,voxels.voxel_size = 'VOXEL',1.25*SCALE
    soft = solid.modifiers.new('Drape','SMOOTH')
    soft.factor,soft.iterations = .5,9
    cloth_mesh = bpy.data.meshes.new_from_object(solid.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(solid)

    def table(domain,key):
        out = np.empty(len(domain)*3)
        domain.foreach_get(key,out)
        return out.reshape(-1,3)
    co = table(cloth_mesh.vertices,'co')/SCALE
    x,y,z = co[:,0],420-co[:,2],-co[:,1]
    a = np.arctan2(x,z)
    normal = table(cloth_mesh.vertices,'normal')
    outward = normal[:,0]*np.sin(a)-normal[:,1]*np.cos(a)

    def ramp(v,lo,hi):
        t = np.clip((v-lo)/(hi-lo),0,1)
        return t*t*(3-2*t)
    # Traced by eye on 5bf 59.25: a flat flap draped from the navel over his
    # left hip, then long soft creases that run out of the crotch.
    nz = -normal[:,1]
    front = ramp(nz,-.05,.35)
    hem = np.interp(x,[-1,4,13,24,34],[246,251.6,260.2,267,269.6])
    top = np.interp(x,[-1,2,13,24,34],[243,244.6,249,254,257])
    on = ramp(x,1,10)*ramp(z,-9,1)*ramp(outward,.05,.4)
    drop = np.clip((y-top)/(hem-top),0,1)
    lift = on*1.7*drop**.8/(1+np.exp(np.clip((y-hem)/.7,-40,40)))
    creases = on*.6*np.exp(-((y-hem-1.4)/1.9)**2)
    lines = [ # points, depth, width, shade
        ([(-1,243.5),(5,246.5),(13,251),(24,256.5),(34,259)],1.2,1.9,.5),
        ([(-1.5,246),(-2,257),(-1,268)],.7,2,.22),
        ([(-2,249),(-7,262),(-9.5,271)],.6,1.9,.13),
        ([(-15,256),(-12.7,267),(-13.5,283),(-15,296)],1.0,2.6,.22),
        ([(6,266),(10.8,276.7),(17,287.6),(17,300),(14.7,316),(17,333)],1.05,2.4,.22),
        ([(-24,300),(-19,312),(-22,330)],.8,2.4,.1)]
    for path,depth,width,shade in lines:
        near = np.full(len(x),1e3)
        for (ax,ay),(bx,by) in zip(path,path[1:]):
            t = np.clip(((x-ax)*(bx-ax)+(y-ay)*(by-ay))/((bx-ax)**2+(by-ay)**2),0,1)
            near = np.minimum(near,np.hypot(x-ax-t*(bx-ax),y-ay-t*(by-ay)))
        lift += front*depth*(.45*np.exp(-((near-2.1*width)/width)**2)-np.exp(-(near/width)**2))
        creases = np.maximum(creases,front*shade*np.exp(-(near/(1.25*width))**2))
    co += normal*lift[:,None]
    cloth_mesh['creases'] = creases.tolist()
    cloth_mesh.vertices.foreach_set('co',(co*SCALE-np.array(centers[pelvis])).ravel())
    cloth_mesh.update()
    cloth_mesh.materials.clear()
    cloth_mesh.materials.append(cloth)
    cloth_mesh.polygons.foreach_set('use_smooth',[True]*len(cloth_mesh.polygons))
    uv = cloth_mesh.uv_layers.new()
    for loop in cloth_mesh.loops:
        u = co[loop.vertex_index]
        uv.data[loop.index].uv = (.5+(u[0]-u[1])/90,u[2]/90)
    skin = bpy.data.objects.new('TrouserSkin',cloth_mesh)
    bpy.context.collection.objects.link(skin)
    skin.parent = pelvis
    for ob in shells:
        bpy.data.objects.remove(ob)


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
                    light = .2+.69*light
                else:
                    light *= .53
            # Deep folds either side of the central red mask ridge.
            if ob.name == 'Mask':
                x = v.co.x/SCALE
                light *= .14+.86*exp(-((x-1)/11.6)**2)
                light *= 1-.16*exp(-((x+12)/6.5)**2)
            visible = sum(tree.ray_cast(origin, ray, 106*SCALE)[3] is None for ray in samples)
            if ob.active_material == face and slot <= 2:
                # Soft return along the recessed eyelid beneath the bangs.
                socket = exp(-((v.co.z/SCALE-36)/4.25)**2)
                light += .62*socket*(1-light)
                visible += (len(samples)-visible)*socket*(.4 if slot == 2 else .43)
            if slot == 2 and ob.active_material == face:
                # The brim masks the top of the softbox. Fade the occlusion
                # below the brow so the light returns across the lower lids.
                y = 157-v.co.z/SCALE
                shade = .5+.5*math.tanh((119.5-y)/2.3)
                light *= 1-.19*shade-.24*max(0,v.co.x/(28*SCALE))
                visible *= .89-.16*shade
            if slot == 4 and ob.active_material == edge and ob.parent.name.startswith('LowerArm'):
                light = .97
                visible = len(samples)
            if slot == 2 and ob.name == 'Vest':
                light *= .78+.22*min(1,abs(v.co.z/SCALE-70)/18)
            if slot >= 3 and ob.active_material == coat and ob.parent == torso:
                # Cloth tucked under the collar must not print black teeth
                # along its edge.
                light = max(light,.55)
                visible = max(visible,.4*len(samples))
            if kit and ob.name.startswith(('KneeBall','HipBall')):
                light,visible = .97,len(samples)
            elif ob.name.startswith(('ElbowBall','KneeBall','HipBall','Shorts')):
                # Hidden at rest, on show once the limb folds.
                light = max(light,.84)
                visible = max(visible,.8*len(samples))
            if ob.parent.name.startswith('Hand'):
                light = .1+.9*light**1.4
                # The rest pose turns the knuckles to the floor, away from the
                # softbox. Hands swing freely, so only nearby creases count.
                visible = len(samples)*light
            if ob.parent.name.startswith('Foot') and slot in (2,3):
                light = .35+.65*light if slot == 2 else .13+.86*light**1.64
            if slot == 2 and ob.active_material == skin and ob.parent != head:
                light += .45*(1-light)
                if ob.name.startswith(('Neck','Throat')):
                    light *= .65
                    visible *= .71
            if slot == 3 and ob.active_material == skin and ob.parent == torso:
                # The peg catches a narrow band of light just above the choker.
                y = 230-v.co.z/SCALE
                reveal = .5+.5*math.tanh((y-154.1)/1.16)
                light = .39+.34*reveal+.12*light
                visible = (.21+.46*reveal)*len(samples)+.12*visible
            if slot == 1 and ob.active_material == skin and ob.name.startswith('Neck'):
                # Soft contact shadow from the jaw on the neck peg.
                light *= .64
                visible *= .46
            if slot == 1 and ob.active_material == face:
                # A little reflected light reaches the brow through the part.
                x, y = v.co.x/SCALE, 157-v.co.z/SCALE
                part = exp(-((x-7)/5.6)**2-((y-114.8)/5.3)**2)
                light += .39*(1-light)*part
                visible += .22*(len(samples)-visible)*part
                light += .21*(1-light)*exp(-((x+11)/6)**2-((y-133)/7)**2)
                light *= 1-.17*exp(-((x+6)/6)**2-((y-118)/3.7)**2)
                light += (1-light)*.53*exp(-(x/4)**2-((y-147)/2.7)**2)
            if slot == 1 and ob.active_material in (raven,lock):
                light += .42*(1-light)
                visible += .1*(len(samples)-visible)
            if slot >= 3 and ob.active_material == face:
                light += .31*(1-light)
                if slot == 3:
                    x = v.co.x/SCALE
                    y = 157-v.co.z/SCALE
                    light *= 1-.12*exp(-((x+19)/6.55)**2-((y-119)/8)**2)
                    light *= 1-.17*exp(-((x-10)/9)**2-((y-110)/8)**2)
                    light *= 1-.13*exp(-((x+18)/6)**2-((y-137)/7)**2)
                    visible += .44*(len(samples)-visible)*exp(-((y-137)/6)**2)
                    light += (1-light)*.41*exp(-((x+12)/5)**2-((y-138)/7)**2)
                visible += .14*(len(samples)-visible)
                if slot == 4:
                    # Warm return under the left sweep and under the jaw.
                    x = v.co.x/SCALE
                    y = 157-v.co.z/SCALE
                    light *= 1-.29*exp(-((x+23)/8)**2)-.63*exp(-((y-157)/4.6)**2)
                    light *= 1-.26*exp(-((x+11)/7)**2-((y-150)/7)**2)
                    light *= 1-.31*exp(-((x-17)/6)**2-((y-121)/3.6)**2)
                    light *= 1-.115*exp(-((x+13)/8)**2-((y-131)/5.5)**2)
                    light *= 1-.14*exp(-((x-4)/10)**2-((y-114)/3.2)**2)
                    visible *= 1-.3*exp(-((x+23)/8)**2)
            if slot == 4 and ob.name.startswith('SkirtPanel'):
                # The flaps fall into the shade of the band and the tunic.
                light = .84*max(light,.62)
                visible = max(visible,.5*len(samples))
            if slot == 4 and ob.name.startswith('Inset'):
                y = 230-v.co.z/SCALE
                lift = .5+.5*math.tanh((y-162)/3)
                light = .42+.55*lift
                visible = len(samples)*(.4+.6*lift)
            if slot == 4 and ob.name.startswith(('Lapels','Fringe')):
                light = .75+.25*light
                visible += .52*(len(samples)-visible)
            plain = light,visible
            if slot == 4 and ob.name.startswith('Fringe'):
                # A honey shadow beneath the knot and the low temple turn.
                y = 157-v.co.z/SCALE
                x = v.co.x/SCALE
                light *= 1-.25*exp(-((y-72.1)/1.96)**2)-.68*exp(-((x+27)/15)**2-((y-110)/12)**2)
                light *= 1-.27*exp(-((x+25)/11)**2-((y-90)/13)**2)
                # The underturn at the hairline picks up less studio light.
                light *= 1-.69*exp(-((y-101+.81*x)/2.65)**2-((x+8)/19)**2)
                if y < 70 or 73.2 < y < 81:
                    visible = len(samples)
                    light += .86*(1-light)
                light *= 1-.47*exp(-((x-13)/3.03)**2-((y-90)/7)**2)
                light *= 1-.26*exp(-((x-1)/14)**2-((y-88)/8)**2)
                visible *= 1-.58*exp(-((x+27)/13)**2-((y-96)/15)**2)
                if y > 117 and x < 0:
                    light *= .51
                    visible *= .47
                if y > 78:
                    light += .23*(1-light)*exp(-((x+21)/9)**2)
                # That shade is painted for the front. Without this it prints
                # a dark diagonal across the back of the head.
                rear = .5+.5*math.tanh(v.co.y/SCALE/4)
                light += rear*(plain[0]-light)
                visible += rear*(plain[1]-visible)
            if slot == 3 and ob.name.startswith(('Pleats','WrapFold')):
                # The two layers cross at the hip. Baked shade there prints a
                # ragged patch, so keep it only by the wrap edge and the obi.
                x,y = v.co.x/SCALE,HIP-v.co.z/SCALE
                t = min(1,max(0,(y-236)/54))
                line = 1+(24+13*sin(1.45*t))*sin(wrap_edge(t))
                away = min(1,max(0,(y-240)/8))*(1 if v.co.y > 0 else min(1,max(0,(abs(x-line)-7)/8)))
                light += away*(max(light,.92)-light)
                visible += away*(max(visible,.92*len(samples))-visible)
            if slot == 3 and ob.name.startswith(('Pleats','WrapFold')) and v.co.y < 0:
                # G 34: the wrap edge runs down from the obi and curls under
                # to the right in one S. Its fold is the darkest line of the skirt.
                x,y = v.co.x/SCALE,HIP-v.co.z/SCALE
                t = min(1,max(0,(y-236)/54))
                line = 1+(24+13*sin(1.45*t))*sin(wrap_edge(t))
                if ob.name.startswith('Pleats'):
                    light *= 1-.75*exp(-((x-line+1.4)/3)**2)
                else:
                    light *= 1-.28*exp(-((t+.3*(x-line)/30-.6)/.06)**2)*min(1,max(0,(x-line)/5))
            if slot == 4 and ob.active_material == cloth and not kit:
                # The sash lifts with the leg. Do not print its shadow on the thigh.
                light = max(light,.8)
            if ob.name == 'TrouserSkin':
                light *= 1-mesh['creases'][v.index]
            porcelain = float(slot >= 3 and ob.active_material == face)
            attribute.data[v.index].color = (light, visible/len(samples), porcelain, 1)
        if slot == 4 and not kit and ob.name == 'Wrap':
            # Nine shadow rays step from vertex to vertex along the wrap line.
            # Average the bake over neighbours so it reads as soft shade.
            tone = np.array([d.color[:] for d in attribute.data])
            a,b = np.array([e.vertices[:] for e in mesh.edges]).T
            for _ in range(12):
                total,count = tone.copy(),np.ones(len(tone))
                np.add.at(total,a,tone[b]); np.add.at(total,b,tone[a])
                np.add.at(count,a,1); np.add.at(count,b,1)
                tone = total/count[:,None]
            for d,c in zip(attribute.data,tone):
                d.color = c


def export(slot, name):
    # Batch repeated details of one finish under their rigid driver.
    for node in centers:
        if node is None:
            continue
        groups = {}
        for obj in node.children:
            if (obj.type == 'MESH' and not obj.modifiers and
                    not any(k in obj.name for k in ('Ball', 'Socket', 'PaintedFace', 'TrouserSkin'))):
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
    meshes = [ob for ob in bpy.context.scene.objects if ob.type == 'MESH']
    cloth_fuse.thin(meshes,{'Crown':3000,'Fringe':3500,'Wrap':5000,'Instep':1500,'TrouserSkin':9000,
        'SkirtPanel':1800,'Pleats':2200,'Coil':1700,'Roll':1400},{1:9500,3:8000,4:8500}.get(slot,0))
    bpy.ops.export_scene.gltf(export_vertex_color="ACTIVE", filepath=str(OUT/name), export_format='GLB',
        export_apply=True, export_yup=True, export_animations=False, export_cameras=False,
        export_lights=False, export_tangents=False, export_texcoords=True)
    # The editor tints by finish name, and Blender numbers the second Jacket.
    glb = OUT/name
    glb.write_bytes(glb.read_bytes().replace(b'"Jacket.001"',b'"Jacket"    '))


# Reuse the same neutral rig for all four exports. Every build starts empty.
parser = argparse.ArgumentParser()
parser.add_argument('--slots', nargs='+', type=int, choices=range(1,6), default=range(1,6))
args = parser.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else [])
for build in args.slots:
    # Outfit 5 is the duel costume of 5bf 59.25 and Glade [05]: the masked
    # head and gloves (2), the open jacket (1) and the gathered trousers (4).
    kit = build == 5
    slot = 2 if kit else build
    bpy.ops.wm.read_factory_settings(use_empty=True)
    centers = {None: Vector()}
    filename = 'face.png' if slot == 1 else f'face_p{slot}.png'
    tone = ('#c98155','#cd955f','#ddc9c8','#ffc5a1')[slot-1]
    paint(slot, [int(tone[i:i+2],16) for i in (1,3,5)], filename)
    face = material('Expression', filename, (.467, .462, .388, .365)[slot-1])
    skin = material('Vinyl', tone, .454)
    skin_shadow = material('SkinShadow', '#512c20', .66)
    mitt = material('Mitt', ('#bd976e','#261a16','#efd2b6','#362119')[slot-1], .341 if slot == 2 else .427)
    raven = material('Hair', '#1c1009' if slot == 1 else '#200e08', .49 if slot == 1 else .501)
    lock = material('HairHigh', '#1a100b' if slot == 1 else '#1d0c07', .398 if slot == 1 else .452)
    coat = material('Jacket', ('#100a09','#b21211','#a3465e','#193ec4')[slot-1], (.391,.386,.468,.4)[slot-1])
    # Master Mei's sleeves are a redder plastic than her rose bodice.
    silk = material('Jacket','#b44346',.44)
    cloth = material('Trousers', ('#0c0707','#a01614','#5e2320','#1d40a6')[slot-1], (.416,.302,.421,.365)[slot-1])
    hinge = material('Joint', '#110b09', .34 if slot == 2 else .50)
    edge = material('Piping', '#fde1bf', .48)
    ink = material('Recess', '#0d0808', .65)
    cream = material('Linen', '#d7d0c4', .5)
    trim = material('Fold', '#95837c', .585)
    sash = material('Band', ('#3b302b','#710906','#9f8776','#8382be')[slot-1], (.42,.39,.376,.431)[slot-1])
    shoe = material('Shoe', '#2c1b0e' if slot == 4 else '#433010', .386 if slot == 4 else .64)
    sole = material('Sole', '#745863' if slot == 4 else '#5a2a17' if slot == 3 else '#432e13', .56)

    if kit:
        coat = material('Jacket','#925418',.48)
        cloth = material('Trousers','#d9cbd6',.44)
        sash = material('Band','#4d3a36',.42)
        cream = material('Linen','#c6b9ad',.55)
        shoe = material('Shoe','#3d3025',.62)
        sole = material('Sole','#30261e',.56)

    pelvis = part('Pelvis',None,(0,HIP,0))
    torso = part('Torso',pelvis,(0,230,0))
    head = part('Head',torso,(0,157,0))

    sculpt_head()
    if kit:
        masked()
        jacket()
        kit_hips()
    elif slot == 1:
        hair()
        jacket()
        loft(pelvis,'Yoke',cloth,[(233,24,18),(236,27,20),(244,28.4,21.5),
             (250,29.8,20),(257,31,17.5),(263,25,14),(268,11,11),(271.5,5,8)],3)
        loft(pelvis,'Waistband',coat,[(233,26,20),(234,27,20),(238,27,20),
             (240,27.5,21),(242,27,20)],2)
    elif slot == 2:
        masked()
    else:
        wrap_outfit()
    for sign, label in [(1,'L'),(-1,'R')]:
        if kit:
            arm(sign,label)
            slot = 4
            alternate_leg(sign,label)
            slot = 2
        elif slot == 1:
            arm(sign,label)
            leg(sign,label)
        else:
            alternate_arm(sign,label)
            alternate_leg(sign,label)
    if kit:
        fuse_trousers()
    elif slot != 2:  # The red outfit really is made of separate puffed tiers.
        bpy.context.view_layer.update()
        names = {1:('Yoke','Breeches','Flare'),3:(None,'Tights','Leggings'),4:('Seat','Breeches','Gather')}[slot]
        shells = [ob for ob in bpy.context.scene.objects if ob.name.startswith(tuple(n for n in names if n))]
        cloth_fuse.fuse(shells,centers,SCALE,names,KNEE,258,smooth=16 if slot == 1 else 6,swell=(.5,0,0,.25)[slot-1])
    export(slot,'fighter_p2_duel.glb' if kit else f'fighter_p{slot}.glb')
