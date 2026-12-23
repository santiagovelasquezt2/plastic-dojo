"""Master Bao, cream selector outfit. Blender 4.3 with NumPy and Pillow.

Use G 40.75 selector coordinates (origin x=480, y down, depth towards
camera). The head uses the larger U 18.85 local ruler before assembly.
All painting and surface relief are analytic. No frame I/O.
"""
import math
from math import cos, sin, pi, exp
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from PIL import Image

OUT = Path(__file__).resolve().parents[2] / 'assets/characters/master_bao'
TEX = OUT / 'textures'
TEX.mkdir(parents=True, exist_ok=True)
SCALE = 1.70 / 334
bpy.ops.wm.read_factory_settings(use_empty=True)

# Ring and sweep primitives follow build_fighter.py's rigid pivot convention.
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


def xyz(p):
    return Vector((p[0], -p[2], 417-p[1])) * SCALE


centers = {None: Vector()}


def part(name, parent, p):
    node = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(node)
    node.parent = parent
    centers[node] = xyz(p)
    node.location = centers[node]-centers[parent]
    return node


def grid(parent, name, mat, rows, closed=True, uv_y=None, uv_x=None):
    """Shared ring topology with a per-loop UV split. Caps use planar UVs."""
    n, m = len(rows[0]), len(rows)
    verts = [xyz(p)-centers[parent] for row in rows for p in row]
    faces, maps = [], []
    width = n if closed else n-1
    us = np.linspace(0,1,width+1) if uv_x is None else np.r_[uv_x,1]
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
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.materials.append(mat)
    if uv_y is not None:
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
    steps = min(steps, 2 if warp is None else 4)
    n = min(n, 12 if warp is None else 26)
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
    pivot = Vector((center.x, 417-center.z, -center.y))
    ball(driver, name+'Ball'+side, mat, pivot, radius)
    radii = Vector(radius if isinstance(radius, tuple) else (radius,)*3)
    t = Vector(axis).normalized()
    u = t.orthogonal().normalized()
    v = t.cross(u)
    rim = math.radians(opening)
    profile = [(a, wall) for a in np.linspace(.025,rim-.035,4)]
    profile += [(rim,wall-.21),(rim,.46)]
    profile += [(a,.25) for a in np.linspace(rim-.035,.025,4)]
    rows = []
    for a,offset in profile:
        row = []
        for i in range(10):
            b = i*pi/5
            radial = u*cos(b) + v*sin(b)
            unit = radial*sin(a) - t*cos(a)
            row.append(pivot + radii*unit + unit*offset)
        rows.append(row)
    grid(driver.parent, name+'Socket'+side, ink, rows)


def sweep(parent,name,mat,keys,axis=(1,0,0),steps=4,n=12,flute=0):
    # Transport a section frame along a curved lock, finger or welt.
    n = min(n,9)
    steps = min(steps, 2)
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


ink = material('Socket umber', '#69402b', .43)
skin = material('Honey vinyl', '#c79661', .45)
bronze = material('Foot patina', '#a05b22', .415)
whisker = material('Whisker', '#d1bbad', .48)
amber = material('Golden temple', '#bb884f', .46)
ivory = material('Ivory hair', '#edd6b0', .48)
tooth = material('Enamel', '#dbc0b4', .329)
gum = material('Gums', '#713a32', .46)
cream = material('Cream jacket', '#d7c5bc', .4)
pants = material('Ivory trousers', '#e1c8b1', .448)
seam = material('Recesses', '#88664f', .44)
band = material('Waist binding', '#90774a', .36)
green = material('Olive panels', '#637321', .39)
cord = material('Hip cord', '#624427', .385)

pelvis = part('Pelvis', None, (0,253,0))
torso = part('Torso', pelvis, (0,232,0))
head = part('Head', torso, (0,155,5))
H = 72/500
HEAD_WIDTH = 1.17


def local(x,y,z):
    return (x*H*HEAD_WIDTH, 83+y*H, 6+z*H)


def lock(name, mat, keys, **options):
    sweep(head, name, mat, [(*local(x,y,z), *(v*H for v in r))
                            for x,y,z,*r in keys], **options)


# Each latitude specifies half width, front and rear depth. The retreating
# nape and forward chin are particularly visible at U 19.165.
profile = spline([(0,4,5,-4),(4,46,51,-54),(17,82,93,-102),
    (42,122,135,-145),(81,156,172,-177),(136,181,197,-193),
    (193,188,207,-194),(232,180,206,-187),(275,175,184,-173),
    (312,171,187,-153),(355,161,189,-115),(387,148,185,-74),
    (424,121,183,-19),(455,88,167,27),(482,61,153,68),
    (497,31,133,92),(500,3,114,107)],16)
lat, wide, front, back = np.array(profile).T


def expression(y, angle, paint=False):
    radius = np.interp(y, lat, wide)
    x = radius*np.sin(angle)
    q = np.abs(x)
    f = np.cos(angle)
    mask = np.clip(f*2.8, 0, 1)

    def g(u,v,w,h):
        return np.exp(-((q-u)/w)**2 - ((y-v)/h)**2)

    upper = 136 + .0016*q*q - 12*np.exp(-((q-73)/46)**2)
    lower = upper + 30 - 4*np.cos(q/38)
    lid = 285 + .008*(q-73)**2 + 2*np.sin(x/41)
    brow = 235 + .0054*(q-76)**2
    laugh = 320 + .009*(q-65)**2 + .00025*np.maximum(0,q-80)**3
    opening = ((q/61)**2.7 + np.abs((y-410+.0024*q*q+2*np.sin(x/13))/27)**2.2)
    hollow = np.clip((1.24-opening)*2.2,0,1)
    hollow = hollow*hollow*(3-2*hollow)
    wrinkle = 1.6*np.sin(x/8) + 2.4*np.cos(x/21)
    if paint:
        rgb = np.full((*x.shape,3), [173,125,85], np.float32)

        def glaze(col, a):
            rgb[:] += (col-rgb)*(a*mask)[:,:,None]

        glaze([198,149,95], .46*g(22,98,143,160))
        glaze([104,46,24], .69*g(123,225,75,340)*np.clip(-x/93,0,1))
        glaze([244,190,123], .48*g(50,214,75,36))
        glaze([149,82,48], .26*g(95,365,90,115))
        # Broken umber creases sit on the shadow side of each raised fold.
        for v in [upper,lower]:
            glaze([91,45,27], .17*g(63,v+4+wrinkle,58,7))
            glaze([235,192,140], .14*g(46,v-6+wrinkle,65,9))
        glaze([246,200,158], .7*g(70,brow-4,76,11))
        glaze([78,34,19], .36*g(0,255-.35*q,26,12))
        glaze([70,32,18], .42*g(0,246,4,18))
        glaze([68,29,15], .57*g(80,brow+29,62,31))
        glaze([52,21,10], .2*g(80,brow+19+.002*(q-76)**2+wrinkle,55,6))
        glaze([231,166,108], .56*g(78,lid+1,42,21))
        # Broken highlights pick out a pair of lids inside a recessed orbit.
        crease = lid + 1.1*wrinkle
        # Puffy, bright wrinkled lids squeezed round a thin dark crease.
        glaze([248,200,143], .66*g(70,crease-8,24,6))
        glaze([120,66,40], .38*g(79,crease-2.6,38,2.2))
        glaze([66,30,16], np.minimum(1,1.02*g(79,crease,26,3.6)))
        glaze([247,215,173], .66*g(74,crease+7,24,6))
        for k in (-1,1):
            glaze([150,92,60], .22*g(80,crease-5+3*k+wrinkle,34,1.2))
        glaze([240,190,138], .43*g(83,lid+11,28,6))
        glaze([79, 37, 24], .6*g(110,279,16,20))
        glaze([68, 29, 14], .58*g(42,278,11,22))
        glaze([255,229,194], .81*g(62,274,9,7))
        glaze([75,33,17], .22*g(85,lid+20+wrinkle,41,5))
        glaze([87,40,21], .12*g(106,lid+27-.14*(q-95),28,4))
        glaze([235,177,119], .29*g(68,laugh,54,9))
        glaze([91,44,23], .15*g(72,laugh+19,49,13))
        glaze([60,27,14], .08*g(84,laugh+17+wrinkle,48,7))
        glaze([78,38,13], .76*g(24,361,21,7))
        glaze([139,75,45], .59*g(59,399,64,53))
        glaze([173,102,66], .73*g(16,447-.003*q*q,66,10))
        glaze([146,95,84], np.clip((1.31-opening)*3.5,0,1))
        for i in range(3):
            glaze([75,32,17], .3*g(137,289+12*i+(.32*i-.32)*(q-128),22,3.6))
        glaze([87,38,20], .15*g(14,208+.56*q,8,21))
        glaze([104,48,23], .12*g(7,195+.16*q,29,7))
        glaze([238,183,118], .54*g(12,322,26,38))
        glaze([236,171,122], .48*g(14,349,27,11))
        glaze([104,54,33], .39*g(111,384,14,50))
        rng = np.random.default_rng(1885)
        for resolution, contrast in ((18, 1.4), (48, 1.7), (126, 1.8), (236, 1.1)):
            noise = rng.normal(0,contrast,(resolution,resolution)).astype('float32')
            grain = Image.fromarray(noise).resize((512,512), Image.Resampling.BICUBIC)
            rgb += np.asarray(grain)[:,:,None] * (.43+.85*g(71,306,146,126))[:,:,None]
        Image.fromarray(rgb.clip(0,255).astype('uint8')).save(TEX/'tang_face.png')
        return

    z = .5*((1+f)*np.interp(y,lat,front) + (1-f)*np.interp(y,lat,back))
    # Long forehead creases taper out into the temples.
    relief = sum(1.5*g(56,v-6+wrinkle,78,12)-.85*g(57,v+4+wrinkle,66,8) for v in [upper,lower])
    relief += 1.9*g(0,185,25,9)-1.42*g(0,195+.18*q,47,7)-1.3*g(13,205,9,18)
    # One continuous mould from the brow ridge down through the smile.
    relief += (17*g(70,brow+1,76,20)+8*g(25,231,24,38)-17*g(79,270,55,34)
        + 9*g(50,brow-8,26,15) - 7*g(0,240,7,26)
        + 24*g(77,lid-7,33,20) + 2*g(73,lid-6,23,10)
        - 3.6*g(79,lid,32,3)
        + 9*g(76,lid+10,30,13) - 1.6*g(83,lid+20,51,4)
        + 16*g(126,323,39,34) + 4*g(65,laugh,47,20)
        - 2*g(74,laugh+20,42,13) + 12*g(103,389,12,46)
        + 36*g(0,296,30,61) + 17*g(0,337,22,33)
        + 26*g(0,343,39,21)+15*g(31,343,21,13)
        - 6*g(27,358,12,6) + 10*g(0,385,69,26)
        + 14*g(20,445-.003*q*q,62,11)+14*g(0,474,46,28))
    for i in range(3):
        relief -= 1.4*g(146,303+i*8-.16*(q-146),17,2.8)
    # Low-amplitude tooling grain across the skin breaks up glossy highlights.
    relief += .075*np.sin(.29*x+.07*y)*np.cos(.36*y-.18*x) + .065*np.sin(.63*x-.23*y)*np.cos(.53*y+.18*x)
    z += relief*mask
    z += (144-z)*hollow*mask
    return np.stack((x,np.broadcast_to(y,x.shape),z),axis=-1)


def sculpt():
    expression(np.linspace(0,500,512)[:,None], np.linspace(-pi,pi,512), True)
    face = material('Golden face', 'tang_face.png', .433)
    y = np.r_[lat[0:64:6], np.arange(82,218,6.), np.arange(218,465,4.5), np.linspace(465,500,8)]
    # Finer latitude spacing through the expression. UVs track true height.
    a = np.r_[np.linspace(-pi,-1.25,10,endpoint=False),
              np.linspace(-1.25,1.25,61,endpoint=False),
              np.linspace(1.25,pi,10,endpoint=False)]
    surface = expression(y[:,None],a)*[H*HEAD_WIDTH,H,H] + np.array([0,83,6])
    grid(head,'PaintedFace',face,surface,uv_y=y/500,uv_x=(a+pi)/(2*pi))

    # Grinning mouth. Short rounded teeth with an offset gap on the right.
    lock('Gums',gum,[(-68,385,137,4),(-41,388,163,9),
         (0,392,175,8),(36,388,165,8),(67,382,138,3)],axis=(0,1,0))
    for x,w,h in [(-45,9,7),(-26,12,12),(-5,12,11),(10,5,5),
                  (40,15,13)]:
        y = 401-.0023*x*x-.053*x
        z = 182-.006*x*x
        loft(head,'Grin',tooth,[(83+H*(y+i*h),w*H*r*(1+.1*sin(x+i)),6*H*r,(x+.22*h*i*sin(x))*H*HEAD_WIDTH,6+z*H)
             for i,r in [(-1.25,.61),(-.73,1),(.77,1),(.98,.93),(1,.64)]],1,8)
    lock('LowerGlint',tooth,[(-48,416,157,1),(-27,424,169,5),
         (4,429,175,4),(28,426,165,4),(35,417,156,1)],axis=(0,1,0))

    for s in [-1,1]:
        def mirror(name,mat,path,**options):
            lock(name,mat,[(s*x,*rest) for x,*rest in path],**options)

        mirror('Ear',amber,[(163,214,-3,10,18),(186,244,0,21,41),
               (184,291,4,21,33),(172,342,9,11,17),(181,384,15,9,13),
               (183,397,18,2,4)],n=28)
        mirror('EarRim',amber,[(171,250,29,3),(186,237,24,12),
               (197,247,15,12),(193,279,12,10),(179,326,20,6),
               (176,347,19,1)],n=20)
        mirror('Helix',amber,[(194,274,31,3),(201,247,25,8),
               (205,239,3,9),(202,253,-20,8),(197,280,-22,7),
               (192,308,-10,5),(180,338,5,1)],axis=(1,0,0),n=16)
        mirror('Sideburn',ivory,[(178,177,52,14,19),(186,212,61,19,23),
               (176,244,66,18,22),(172,281,52,12,13),(169,303,46,.3,.3)],
               n=36,flute=.085)
        mirror('Moustache',whisker,[(2,381,211,4,3.8),(35,375,211,6,7.6),
               (62,367,196,6.5,7.6),(83,382,181,5.3,6.8),(91,404,177,5.2,5.5),
               (97+s,443,178,4.1,4.5),(94-3*s,490,183,3.4,4),(89+s,552,188,2.6,3.3),
               (94+6*s,612,190,2.1,2.8),(102,644+7*s,193,.4,.8)],
               axis=(0,1,0),n=36,flute=.09)
        for k in (-1,1):
            mirror('WhiskerTip',ivory,[(49,370,197,3),(84+6*k,378,182,4),
                   (91+7*k,406,177,2.1),(94+6*k,451,178,1.9),(93+5*k,500,185,1.65),
                   (91+10*k,554,191,1.8),(93+21*k,622+15*s*k,194,.22)],
                   axis=(0,1,0))
        for k in range(3):
            mirror('TuftWisp',ivory,[(184,151+16*k,62,8),(218,136+14*k,65,6),
                   (237,139+18*k,60,4),(244-6*k,138+34*k,55,.4)],axis=(0,1,0),n=7,steps=2)
        mirror('TempleTip',ivory,[(161,146,7,7),(191,149,11,10),
               (222,139,15,5),(241,146,18,.45)],axis=(0,1,0))


sculpt()
# A slight turn toward the key carries the teeth and whiskers with the grin.
for piece in head.children:
    piece.data.transform(Matrix.Rotation(math.radians(1.5), 4, "Z"))


def hair():
    # The ridges on the chin piece extend through its broad convex centre.
    # Use the same angular function for the grooves and their shaded roots.
    def ribs(a,t):
        return np.cos(15*a+1.65*np.sin(3*a+5*t)+.59*np.sin(10*t))

    a = np.linspace(-pi,pi,256)[None,:]
    t = np.linspace(0,1,256)[:,None]
    dye = 1 - .16*((1-ribs(a,t))*.5)**2 - .10*t**4
    Image.fromarray((dye[:,:,None]*[215,204,210]).astype('uint8')).save(TEX/'tang_beard.png')
    beard = material('Ivory ridges','tang_beard.png',.39)
    keys = [(464,6,3,182),(476,23,14,184),(497,46,24,186),
            (508,57,33,188),(555,72,39,189),(606,78,42,188),
            (666,74,37,182),(718,57,30,176),(739,36,22,174),(745,8,9,174)]
    rows,vs = [],[]
    for y,rx,rz,z in spline(keys,2):
        t = (y-464)/281
        row = []
        for a in np.linspace(-pi,pi,48,endpoint=False):
            groove = ribs(a,t)
            r = 1+.019*groove-.012*groove**2
            row.append(local(.806*rx*r*sin(a)+6*sin(5*t)-.5, y+6-24*t+2.8*t*t*cos(9*a+1.2), z+rz*r*cos(a)))
        rows.append(row)
        vs.append(t)
    grid(head,'Beard',beard,rows,uv_y=vs)
    for s in (-1,1):
        for k in range(3):
            lock('ChinWisp',whisker,[(s*26,504,198,3),(s*(44-8*k),549,205+5*k,5),
                 (s*(56-11*k),607,201+9*k,4),(s*(55-13*k),673,192+8*k,3.7),
                 (s*(41-9*k),723+8*k+4*s,187,2),(s*(29-15*k),724+5*s+4*k,177,.16)])

    # A scalloped ring round the back, turning under behind both ears.
    rows = []
    for t,radius in spline([(0,129),(.08,164),(.32,210),(.67,219),(.91,203),
                            (1,201),(.96,180),(.7,148),(.28,123)],2):
        row = []
        for a in np.linspace(1.18,2*pi-1.18,52):
            side = max(0,cos(a))
            nape = max(0,-cos(a))
            cut = 216 + 131*nape**.64 - 20*nape**8 + 9*cos(22*a) + 7*sin(35*a)
            y = (1-t)*(92+43*side-37*nape)+t*cut
            r = radius + (4*cos(24*a+.95*sin(5*t+a))+4*sin(17*a+t))*t
            row.append(local(r*sin(a),y,r*cos(a)-7))
        rows.append(row)
    grid(head,'Fringe',ivory,rows,closed=False)
    for s in [-1,1]:
        # One soft mound per temple, with feathered, irregular lower tips.
        def scallop(x,y,z,a):
            bottom = max(0, (y-104)*.09)
            ripple = .05*sin(7*a + y*.44) + .06*cos(5*a - y*.21) + .035*sin(13*a + y*.7)
            return x*(1+ripple), y+bottom*(sin(6*a)+.65*cos(9*a)+.4*sin(14*a)), z*(1+ripple)
        loft(head,'TempleTuft',ivory,[(83+y*H,rx*H,rz*H,x*H*s,6+z*H)
             for x,y,z,rx,rz in [(183,123,45,7,8),(196,141,49,39,55),
                (212,168,55,47,62),(217,196,57,49,66),
                (218,221,56,47,60),(213,246,53,27,39)]],2,26,scallop)
        lock('RearTip',ivory,[(s*95,107,-130,4),(s*131,92,-156,18),
             (s*161,96,-167,6),(s*183,101,-189,.25)],axis=(0,1,0))


hair()
joint(head,'Neck',amber,(12,11,12),85,1,axis=(0,-1,0))
loft(torso,'NeckStem',amber,[(140,9,9,0,6),(146,13,13,0,5),(153,14,14,0,5),
     (162,15,15,0,3),(169,20,17)],2)
joint(torso,'Waist',cord,(23,9,15),81,1,axis=(0,-1,0))


def jacket():
    def folds(x,y,z,a):
        d = abs(x) - .68*(220-y) - 4 + 1.6*sin(x*.41)
        back = sin(9*a+.032*y)*1.2 + .75*sin(14*a-.02*y)
        front = 3*exp(-((d+5)/4)**2)-2.6*exp(-(d/3.5)**2) + 1.28*sin(11*a+.12*y) + .28*cos(21*a-.27*y)
        f = sin(pi*(y-158)/70)*(front if z>0 else back)
        return x+f*sin(a),y,z+f*cos(a)

    loft(torso,'Jacket',cream,[(163,21,14),(167,30,19),(174,36,22),
        (185,37,24),(196,35,23),(213,29,19),(222,27,18),(226,27,18)],
        5,64,folds)

    def opening(x,y,z,a):
        return x,y+14*max(0,cos(a))**1.4+1.1*sin(a*5),z+5.3*max(0,cos(a))**1.4

    # A rolled shawl collar that stands up round the neck.
    loft(torso,'Collar',cream,[(165,23.5,16),(160,24.5,17),(159,26,18.5),
        (159.5,27.5,19.5),(164.5,33.3,22.3),(166.5,33.5,22),(168,31,20)],2,56,opening)
    loft(torso,'Belt',band,[(221,26,18),(221.5,31,23),(222,32,23.4),
         (224.4,32,23.5),(225,31,23),(225.2,26,18)],2,48)
    loft(torso,'Skirt',cream,[(225,26,18),(228,27,18),(236,29,19),
         (237,29,19),(237.2,26,16)],2,48)
    sweep(torso,'Opening',seam,[(0,168,20,.4),(0,190,22,.44),
         (0,213,18,.44),(0,235,18,.5)])
    for s in [-1,1]:
        sweep(torso,'Placket',cream,[(s*15,163,17,.4),(s*4,172,21,1.4),
              (s*1.3,189,22.6,1.3),(s*1.4,214,18.2,1.26),(s*1.6,236,18.8,1.3)])
        # Broad wrap crosses the viewer's left flank, with only a
        # narrow exposed edge under the opposite arm.
        wrap = ([(32,191,11,1,1),(29,201,16,6,2.6),(22,214,16,8,3),
                 (18,224,16,7,2),(12,235,18,7,2.6),(6,241,19,.35,.5)]
                if s < 0 else
                [(32,193,10,1,1),(29,204,13,3.8,2),(28,215,12,4,2),
                 (27,222,11,3,2),(28,235,11,1,1)])
        sweep(torso,'OliveInset',green,[(s*x,y+12*max(0,(225-y)/34),z,w,h) for x,y,z,w,h in wrap])
    for y,z in [(190,23.1),(201,21.6),(213,19.2)]:
        sweep(torso,'Closure',cream,[(-6,y,z,.3),(-5,y,z,1.05),
              (0,y,z+.55,1.1),(5,y,z,1.05),(6,y,z,.3)],axis=(0,1,0))

    loft(pelvis,'Seat',pants,[(236,23,16),(240,27,18),(250,30,20),
         (256,28,15),(263,25,12),(270,14,6),(272,4,2)],3,28,
         lambda x,y,z,a: (x,y,z-1.7*sin(a*6+.26*y)*sin((y-236)*.085)))
    for phase in (0, pi):
        strand = []
        for a in np.linspace(-pi,pi,81):
            twist = a*19+phase
            x = (30.7+.54*cos(twist))*sin(a)
            strand.append((x,248+.21*x+1.7*cos(a)+.6*sin(twist),(21+.62*cos(twist))*cos(a),.83))
        sweep(pelvis,'Twine',cord,strand,axis=(0,1,0),steps=1,n=5)
    loft(pelvis,'HipCord',cord,[(246.5,29,20),(247,31,21),(249,31,21.6),
         (249.7,30,21),(249.7,27,18)],2,56,lambda x,y,z,a:(x,y+.21*x+1.7*cos(a),z))


jacket()


def arm(s,side):
    upper = part('UpperArm'+side,torso,(43*s,182,0))
    lower = part('LowerArm'+side,upper,(48*s,204,0))
    hand = part('Hand'+side,lower,(56*s,257,2))
    joint(upper,'Shoulder',cream,9.5,55,.76,side,(s,.15,0))
    loft(upper,'Sleeve',cream,[(180,8,8,43*s),(186,9,9,44*s),
        (191,8,8,46*s),(194,9.7,9.8,46*s),(197,8.7,9.1,47*s),(200,10,10,47*s),
        (203,8.6,8.6,47*s)],2,16,lambda x,y,z,a:(x,y+.23*x*s+.8*sin(3*a),z))
    joint(lower,'Elbow',cream,8.4,42,.72,side,(5*s,20,0))
    loft(lower,'SleeveFolds',cream,[(202,8.5,8.5,48*s),(209,9,9,49*s),
        (215,8.25,8,50*s),(219,9.8,9.8,51*s),(223,8.4,8.4,51*s),
        (228,10,10,52*s),(233,8.4,8.4,52*s)],2,16,
        lambda x,y,z,a:(x,y-.19*s*x+.8*sin(3*a+.17*y),z))
    loft(lower,'Turnback',cream,[(223,8.4,8.4,52*s),(226,10,10,52*s),
        (233,10.4,10.5,53*s),(235,10,10,53*s),(235,7,7,53*s)],2,16,
        lambda x,y,z,a:(x,y-.19*s*x+.74*sin(3*a+.27*y),z))
    loft(lower,'Forearm',skin,[(232,6,6,52*s),(236,6.7,6.7,53*s),
        (248,5.6,5.6,55*s,1),(251,6,6,55*s,2),(251,4,4,55*s,2)],2)
    joint(hand,'Wrist',skin,7.3,48,1,side,(8*s,53,2))

    def digit(name,keys):
        sweep(hand,name,skin,[(x*s,y-s*1.6,z,r) for x,y,z,r in keys],n=16)

    def thenar(x,y,z,a):
        pad = exp(-((a*s+.81)/.73)**2-((y-282)/10)**2)
        return x-s*5*pad,y-s*1.6,z+4*pad

    loft(hand,'Palm',skin,[(259,5.5,6,56*s,2),(267,9.2,9.2,56*s,2),
         (276,11.7,12,57*s,3),(287,15.7,14,58*s,3),(295,15.7,13,59*s,2),
         (301,13.8,10,60*s,1),(304,8,5,61*s,1)],3,21,thenar)
    ball(hand,'Grip',ink,(55*s,292,13),(6,5,3))
    for j in range(4):
        z = 11-6.7*j
        y = 300.5-1.1*j
        r = 5.3-.32*j
        digit('Finger',[(67,281,z-5,3),(70,290,z-4,r),(70,y-2,z-2,r),
            (66,y+1,z-2,r),(55,y,z+1,r),(51,y-3,z+3,r),
            (52,y-6,z+5,r-.65),(55,y-7,z+6,3.5),(57,y-7,z+5,1)])
    digit('Thumb',[(56,270,2,4),(54,276,6,7.7),(48,282,9,7.8),
         (44,286,12,6.75),(43,290,14,5.65),(44,293,15,4.1),(46,294,15,1)])


def leg(s,side):
    thigh = part('Thigh'+side,pelvis,(15*s,253,0))
    shin = part('Shin'+side,thigh,(21*s,316,1))
    foot = part('Foot'+side,shin,(26*s,383,0))
    joint(thigh,'Hip',pants,13.7,77,1,side)
    joint(shin,'Knee',skin,7.33,52,.8,side,(6*s,63,1))

    def wrinkle(x,y,z,a):
        v = y+.67*x*s+2.2*sin(a*3)+1.3*s
        w = y-.77*x*s+1.3*sin(a*4)-s
        f = (2.4*exp(-((v-291)/4)**2)-1.5*exp(-((v-296)/3)**2)
             + 2.1*exp(-((w-301)/3)**2)-1.2*exp(-((w-305)/2.7)**2)
             + 1.4*sin(6*a+.078*y) + .76*sin(4*a-.13*y)
             - 3.5*exp(-((x*s+7-.49*(y-262))/3.3)**2-((y-269)/17)**2))
        return x+f*sin(a),y,z+f*cos(a)

    loft(thigh,'Trousers',pants,[(248,13.8,16,14*s),(258,15.9,16.8,13.3*s),
         (270,15.9,16,15*s),(287,14.6,15,18.5*s),(297,14.4,15,20*s),
         (305,12,12,21*s),(310,9.7,10,21*s)],4,24,wrinkle)
    loft(thigh,'KneeCuff',pants,[(306,10,10,21*s),(308,11,11,21*s),
         (312,10,10,21*s),(314,8,8,21*s)],2)
    loft(shin,'Shank',skin,[(319,6.32,6.32,21*s,1),(323,6.23,6.23,21*s,1),
         (339,5.2,5.25,22*s,1),(364,4.55,4.6,24*s),(374,5.2,5.2,25*s),
         (377,6.65,6.6,25*s),(378,4,4,26*s)],3,28)
    joint(foot,'Ankle',skin,6.45,49,.85,side,(5*s,67,-1))
    loft(foot,'Instep',bronze,[(387,5.4,6,26*s),(391,6.9,9,26*s),
         (398,8,14,27*s,4),(405,11,18,29*s,9),(411,12,18,30*s,10),
         (415,11,17,30*s,10),(416.9,8,14,30*s,10)],3,36)
    for i in range(5):
        x = 22+i*5.3
        r = 3.36-.25*i
        z = 39-i*3.1
        toe = sweep(foot,'Toe',bronze,[((x*.74+7)*s,407,15,r*.88), ((x*.93+2)*s,410,21,r),
             (x*s,414-r,z-5,r*.95),((x+2)*s,417-r-.53*i,z-2,r),
             ((x+2.8)*s,416-r*.7-.53*i,z+1,.6)],n=12)
        # Flatten only the contact patch where the spline crosses the sole.
        for v in toe.data.vertices:
            v.co.z = max(v.co.z, -centers[foot].z)


for sign,label in [(1,'L'),(-1,'R')]:
    arm(sign,label)
    leg(sign,label)

def bake_recesses():
    """Cosine-weighted short rays darken the crease between adjacent forms."""
    pieces, points, faces = [], [], []
    for ob in bpy.context.scene.objects:
        if ob.type != 'MESH':
            continue
        pieces.append(ob)
        offset = len(points)
        points.extend(v.co + centers[ob.parent] for v in ob.data.vertices)
        faces.extend([i + offset for i in f.vertices] for f in ob.data.polygons)
    tree = BVHTree.FromPolygons(points, faces)
    rays = []
    for i in range(32):
        a, r = 2.39996*i, ((i+.5)/32)**.5
        rays.append(Vector((cos(a)*r, sin(a)*r, (1-r*r)**.5)))
    rng = np.random.default_rng(4075)
    for ob in pieces:
        mesh = ob.data
        ao = mesh.color_attributes.new(name='Occlusion', type='BYTE_COLOR', domain='POINT')
        for v in mesh.vertices:
            normal = v.normal
            orient = normal.to_track_quat('Z','Y')
            p = v.co + centers[ob.parent] + normal*(.12*SCALE)
            reach = 12*SCALE
            shade = 0
            for ray in rays:
                distance = tree.ray_cast(p, orient @ ray, reach)[3]
                if distance is not None:
                    shade += 1-distance/reach
            # The stacked folds of the costume and the closed grip are
            # already shaded by the key. Keep some reflected light there.
            strength = .68 if ob.parent.name.startswith(('Hand','Foot','Thigh','Pelvis')) else .96
            if ob.name.startswith(('Grin','LowerGlint','Placket','Closure','Moustache')):
                strength = .35
            light = max(.33, 1-strength*shade/len(rays))
            if ob.active_material == cream:
                # The deep left fold stays in the shadow of the raised collar.
                light = (.08 + .92*light) * (.95 + .05*math.tanh(v.co.x/(16*SCALE)))
            elif ob.active_material in (pants, skin, bronze, green):
                light *= rng.uniform(.81, 1.0)
            if ob.name == 'PaintedFace':
                # Bounce within the sockets keeps the closed eyelids visible.
                y = (155-83-v.co.z/SCALE)/H
                light += (1-light)*.92*exp(-((y-288)/18)**2)
                light *= 1-.035*exp(-((y-263)/12)**2)
            if ob.name.startswith('Turnback'):
                light *= .82
            ao.data[v.index].color = (light, light**1.14, light**1.2, 1)

bake_recesses()

# Keep joint hardware addressable, batch the remaining surfaces by finish.
for node in centers:
    if node is None:
        continue
    batches = {}
    for ob in node.children:
        if ob.type == 'MESH' and not any(k in ob.name for k in ('Socket','Ball')):
            batches.setdefault(ob.active_material,[]).append(ob)
    for group in batches.values():
        if len(group)>1:
            bpy.ops.object.select_all(action='DESELECT')
            for ob in group:
                ob.select_set(True)
            bpy.context.view_layer.objects.active = group[0]
            bpy.ops.object.join()

bpy.ops.export_scene.gltf(filepath=str(OUT/'master_bao.glb'), export_format='GLB',
    export_apply=True, export_yup=True, export_animations=False, export_cameras=False,
    export_lights=False, export_texcoords=True, export_vertex_color='ACTIVE')
