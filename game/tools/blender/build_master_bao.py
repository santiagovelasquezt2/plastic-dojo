"""Master Bao, cream selector outfit. Blender 4.3 with NumPy and Pillow.

Use G 40.75 selector coordinates (origin x=480, y down, depth towards
camera). The head uses the larger U 18.85 local ruler before assembly.
All painting and surface relief are analytic. No frame I/O.
"""
import math
import sys
from math import cos, sin, pi, exp
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import cloth_fuse
import fist_fit

OUT = Path(__file__).resolve().parents[2] / 'assets/characters/master_bao'
# These painted textures are embedded in the GLB during export.
TEX = Path(__file__).resolve().parents[3] / 'build/textures/master_bao'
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


def grid(parent, name, mat, rows, closed=True, uv_y=None, uv_x=None, caps=(0,-1)):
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
        for j in [k % m for k in caps]:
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


def loft(parent,name,mat,keys,steps=3,n=32,warp=None,caps=(0,-1)):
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
    # A cup in the garment's own colour cannot print a dark tear through it.
    grid(driver.parent, name+'Socket'+side, mat if name in ('Hip','Knee','Shoulder','Elbow') else ink, rows)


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
skin = material('Honey vinyl', '#c79661', .333)
limb = material('Honey vinyl', '#dc9a45', .333) # G 40.75: arms and shins are yellower than the head.
palm = material('Hand vinyl', '#dc9a45', .42) # G 40.75: one tan from the forearm to the knuckles.
bronze = material('Foot patina', '#a05b22', .415)
whisker = material('Whisker', '#efd5ca', .429)
amber = material('Golden temple', '#bb884f', .46)
ivory = material('Ivory hair', '#f7dfbf', .375)
tooth = material('Enamel', '#ccb1a9', .479)
gum = material('Gums', '#854639', .46)
cream = material('Cream jacket', '#ead8cc', .36)
pants = material('Ivory trousers', '#f6e0c9', .43)
seam = material('Recesses', '#88664f', .44)
band = material('Waist binding', '#90774a', .36)
green = material('Olive', '#637321', .39)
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
    (193,185,207,-194),(232,184,206,-187),(275,175,184,-173),
    (312,167,187,-153),(355,161,191,-115),(387,151,185,-74),
    (424,136,184,-19),(455,109,173,27),(482,61,153,68),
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

    # U 18.82–19.16. Each ridge crosses the bridge with a separate
    # inflection. The raised cheek hooks back round the smile corner.
    wrinkle = 1.8*np.sin(x/8) + 2*np.cos(x/21)
    upper = 134 + .0012*q*q - 13*np.exp(-((q-81)/43)**2)
    lower = 165 + .0015*q*q - 18*np.exp(-((q-74)/41)**2)
    knot = 203 + 7*np.sin(q/15) - .18*q + .25*wrinkle
    brow = 240 + .0078*(q-75)**2 - 2*np.sin(x/33)+.48*wrinkle
    lid = 287 + .006*(q-75)**2 - 1.2*np.sin(x/41)
    laugh = 318 + .009*(q-64)**2 + .00034*np.maximum(0,q-80)**3
    # The high corner and taller right incisor interrupt the mouth outline.
    centre = 411 - .0016*q*q - .044*x + 1.7*np.sin(x*.071)
    opening = (q/68)**4.45 + np.abs((y-centre)/(31.5+.042*x))**2.86
    hollow = np.clip((1.22-opening)*2.5,0,1)
    hollow = hollow*hollow*(3-2*hollow)
    if paint:
        rgb = np.full((*x.shape,3), [178,135,86], np.float32)

        def glaze(col, a):
            rgb[:] += (col-rgb)*(a*mask)[:,:,None]

        glaze([194,146,94], .71*g(22,98,143,160))
        glaze([87,31,12], .74*g(122,225,78,340)*np.clip(-x/93,0,1))
        glaze([244,190,123], .47*g(50,214,75,36))
        glaze([128,70,35], .39*g(93,304,106,93))
        # The fill reaches the left brow while the right turns away
        # underneath the mass of the temple hair.
        glaze([237,171,112], .24*g(95,198,65,81)*np.clip(-x/72,0,1))
        glaze([126,73,38], .39*g(88,157,80,122)*np.clip(x/64,0,1))
        glaze([227,179,130], .44*g(18,298,22,31))
        glaze([149,82,48], .26*g(95,365,90,115))
        # Broken umber creases sit on the shadow side of each raised fold.
        for v in [upper, lower, knot]:
            glaze([91,45,27], .146*g(63,v+4+wrinkle,58,6))
            glaze([235,192,140], .15*g(46,v-6+wrinkle,65,9))
        glaze([111,64,28], .19*g(13,216+.31*q,6,23))
        glaze([255,216,163], .51*g(6,221+.38*q,11,7))
        glaze([255,224,184], .84*g(79,brow-6,66,13))
        # The ivory brow crests break into short points at both ends.
        glaze([255,244,208], .87*g(76,brow-3+2*np.sin(.41*x),41,7.3))
        glaze([78,34,19], .61*g(0,260-.33*q,32,12))
        glaze([70,32,18], .17*g(0,246,4,18))
        glaze([66,25,14], .67*g(80,brow+25,64,25))
        glaze([52,21,10], .13*g(80,brow+19+.002*(q-76)**2+wrinkle,55,6))
        glaze([231,166,108], .56*g(78,lid+1,42,21))
        # Broken highlights pick out a pair of lids inside a recessed orbit.
        crease = lid + 1.16*wrinkle
        # Puffy, bright wrinkled lids squeezed round a thin dark crease.
        glaze([243,190,136], .74*g(70,crease-8,26,8))
        glaze([120,66,40], .38*g(79,crease-2.6,38,2.2))
        glaze([66,30,16], np.minimum(1,1.08*g(79,crease,27,4.32)))
        glaze([236,191,140], .59*g(74,crease+8,26,7))
        for k in (-1,1):
            glaze([150,92,60], .22*g(80,crease-5+3*k+wrinkle,34,1.2))
        glaze([240,190,138], .43*g(83,lid+11,28,6))
        glaze([79, 37, 24], .6*g(110,279,16,20))
        glaze([68, 29, 14], .58*g(42,278,11,22))
        glaze([255,229,194], .81*g(62,274,9,7))
        glaze([75,33,17], .22*g(85,lid+20+wrinkle,41,5))
        glaze([87,40,21], .12*g(106,lid+27-.14*(q-95),28,4))
        glaze([251,201,144], .58*g(68,laugh,50,10))
        glaze([89,37,16], .32*g(72,laugh+19,49,12))
        glaze([60,27,14], .08*g(84,laugh+17+wrinkle,48,7))
        glaze([78,38,13], .76*g(24,361,21,7))
        glaze([157,97,69], .51*g(59,399,64,53))
        glaze([173,102,66], .73*g(16,447-.003*q*q,66,10))
        glaze([155,91,78], np.clip((1.31-opening)*3.5,0,1))
        for i in range(3):
            glaze([75,32,17], .3*g(137,289+12*i+(.32*i-.32)*(q-128),22,3.6))
        glaze([87,38,20], .15*g(14,208+.56*q,8,21))
        glaze([104,48,23], .12*g(7,195+.16*q,29,7))
        glaze([175,118,76], .49*g(12,322,26,38))
        glaze([181,126,79], .63*g(14,349,27,11))
        glaze([104,54,33], .4*g(111,384,14,50))
        glaze([209,157,120], .54*g(111,329,44,35)*np.clip(-x/78,0,1))
        glaze([230,171,124], .47*g(48,357,48,12))
        glaze([231,171,124], .27*g(34,450,57,7))
        rng = np.random.default_rng(1885)
        for resolution, contrast in ((24, 3.1), (63, 5), (156, 5), (319, 3)):
            noise = rng.normal(0,contrast,(resolution,resolution)).astype('float32')
            grain = Image.fromarray(noise).resize((512,512), Image.Resampling.BICUBIC)
            rgb += np.asarray(grain)[:,:,None] * (.37+.82*g(71,306,146,135))[:,:,None]
        Image.fromarray(rgb.clip(0,255).astype('uint8')).save(TEX/'bao_face.png')
        return

    z = .5*((1+f)*np.interp(y,lat,front) + (1-f)*np.interp(y,lat,back))
    # Undercut the brow shelf into a deep socket, then close the lids
    # inside it. The lateral smile folds run all the way up to the socket.
    relief = sum(.97*g(66,v-6+wrinkle,64,12)-.54*g(62,v+5+wrinkle,63,8)
                 for v in (upper,lower))
    relief += (2.8*g(17,knot-5,35,8) - 1.53*g(17,knot+2,38,8)
        + 8.1*g(23,231,19,23) - 2.6*g(9,221+.21*q,6,21)
        + 22.3*g(74,brow+1,73,23) + 15.1*g(35,brow-5,41,25)
        - 12.91*g(77,269,58,28) - 1.29*g(0,244,9,24)
        + 17*g(75,lid-8,39,21) + 5*g(73,lid-3,31,12)
        - 4*g(76,lid,32,3) + 9*g(76,lid+10,37,16)
        - 3*g(87,lid+19,48,5) + 16*g(123,324,43,37)
        + 10*g(76,laugh,53,19) - 6*g(74,laugh+18,43,11)
        + 13*g(109,380,23,42) - 6*g(91,372,13,24)
        + 31*g(0,296,28,56) + 14*g(0,336,27,36)
        + 17*g(0,345,43,21) + 14*g(33,344,18,12)
        - 8*g(31,358,11,6) + 9*g(0,375,72,24)
        + 6.6*g(19,451-.003*q*q,68,11) + 14*g(0,471,53,25))
    for i in range(3):
        relief -= 2.4*g(136,296+i*10+(.12*i-.32)*(q-136),20,3.5)
    relief += .19*np.sin(.12*x+.14*y)*np.cos(.21*y-.08*x)
    z += relief*mask
    z += (151-z)*hollow*mask
    # The dome leans away from the forward chin in the selector pose.
    x -= 15*np.exp(-((y-47)/125)**2)
    return np.stack((x,np.broadcast_to(y,x.shape),z),axis=-1)


def sculpt():
    expression(np.linspace(0,500,512)[:,None], np.linspace(-pi,pi,512), True)
    face = material('Golden face', 'bao_face.png', .414)
    y = np.r_[lat[0:64:4], np.arange(82,218,4.), np.arange(218,465,3.5), np.linspace(465,500,8)]
    # Finer latitude spacing through the expression. UVs track true height.
    a = np.r_[np.linspace(-pi,-1.25,10,endpoint=False),
              np.linspace(-1.25,1.25,83,endpoint=False),
              np.linspace(1.25,pi,10,endpoint=False)]
    surface = expression(y[:,None],a)*[H*HEAD_WIDTH,H,H] + np.array([0,83,6])
    grid(head,'PaintedFace',face,surface,uv_y=y/500,uv_x=(a+pi)/(2*pi))

    # U 18.85 shows a chip on the left and a gap just right of centre.
    # Round only the edges of each incisor, keeping the big flat enamel faces.
    lock('Gums',gum,[(-68,385,141,6),(-41,386,164,10),
         (0,390,169,11),(36,386,161,10),(67,382,138,3)],axis=(0,1,0))
    def incisor(left,right,base,tilt,depth):
        rows = []
        for t,d in [(0,-5),(.24,-1),(.64,0),(.88,-.3),(1,-2),(1,-8)]:
            row = []
            for u in (-1,-.88,-.69,0,.69,.88,1):
                x = (left+right+(right-left)*u)/2
                y = 383 - .0018*x*x - .05*x
                bevel = abs(u)**6
                edge = base + tilt*u - 2.8*bevel
                row.append(local(x, y+(edge-y)*t, depth-.003*x*x+d-3.4*bevel))
            rows.append(row)
        grid(head,'Grin',tooth,rows,closed=False)
    for shape in [(-59,-41,405,2,167),(-41,-22,411,-1,173),
                  (-22,-6,411,1,173),(-6,13,414,-2,176),(24,52,417,-2,174),
                  (52,62,401,1,168)]:
        incisor(*shape)
    lock('LowerGlint',tooth,[(-46,421,158,1),(-34,426,165,3.6),
         (-12,429,175,2),(3,428,178,4),(18,432,174,2),
         (29,431,170,5),(35,426,159,2)],axis=(0,1,0))

    for s in [-1,1]:
        def mirror(name,mat,path,**options):
            lock(name,mat,[(s*x,*rest) for x,*rest in path],**options)

        mirror('Ear',amber,[(161,216,-3,10,18),(191,244,0,23,41),
               (191,290,4,24,33),(179,332,10,20,19),(173,365,14,17,15),
               (172,391,17,15,13),(170,401,18,6,6)],n=24)
        mirror('EarRim',amber,[(171,250,29,3),(192,237,24,12),
               (205,247,15,12),(202,279,12,10),(185,326,20,6),
               (172,347,19,1)],n=16)
        mirror('Sideburn',ivory,[(175,173,53,22,26),(185,208,72,27,31),
               (176,249,79,24,29),(171,279,73,18,19),(171,307,59,7,6)],
               n=24,flute=.058)
        # Each handlebar flattens as it leaves the nostril. Two ribs run
        # down the curved outer edge and taper separately at the ends.
        def whiskers(name,path,**options):
            # The left handlebar curls in close to the cheek, then swings
            # outward over the collar. Its raised ribs follow the same bend.
            def bend(x,y,*radius):
                arc = -5.3*exp(-((y-407)/64)**2) + 12*exp(-((y-591)/54)**2)
                offset = arc if s < 0 else -5.4*exp(-((y-553)/39)**2)
                drop = (4.9-3*s)*exp(-((y-366)/29)**2)
                return (x+offset, y+drop, *radius)
            mirror(name,whisker,[bend(*v) for v in path],**options)

        whiskers('Moustache',[(0,375,211,5,6),(24,369,215,10.21,8),
               (56,365,205,11.3,9),(82,372,190,9.8,8),(95,394,183,8.1,7),
               (94+2*s,452,181,6.9,6),(89+3*s,502,186,5.8,5),
               (89+6*s,545,190,5,4),(95+8*s,597,195,4.1,3),
               (101+5*s,632+13*s,198,1.7,1)],axis=(0,1,0),flute=.074)
        whiskers('WhiskerRidge',[(13,376,219,2),(52,367,213,3.5),
               (79,372,197,2.9),(91,393,189,2.1),(89,450,185,2.2),
               (84+3*s,503,189,1.9),(85+6*s,546,194,1.1),(92+7*s,599,196,.2)])
        whiskers('WhiskerStrand',[(98,411,184,1.7),(101,450,183,1.8),
               (94+3*s,509,189,1.6),(94+6*s,547,192,1.2),(99+7*s,599,193,.21)])


sculpt()
# A slight turn toward the key carries the teeth and whiskers with the grin.
for piece in head.children:
    piece.data.transform(Matrix.Rotation(math.radians(2.93), 4, "Z"))


def hair():
    # The ridges on the chin piece extend through its broad convex centre.
    # Use the same angular function for the grooves and their shaded roots.
    def ribs(a,t):
        return np.cos(15*a+1.65*np.sin(3*a+5*t)+.59*np.sin(10*t))

    a = np.linspace(-pi,pi,256)[None,:]
    t = np.linspace(0,1,256)[:,None]
    # Narrow hair streaks follow the turns of the broader moulded locks.
    phase = a+.057*np.sin(4*a+5*t)+.023*np.sin(10*t)
    strands = .061*np.sin(61*phase) + .041*np.cos(103*phase+4*t)
    dye = 1.007 + strands - .18*((1-ribs(a,t))*.5)**2 - .184*t**4 - .23*(1-t)**4
    Image.fromarray((dye[:,:,None]*[211,202,211]).astype('uint8')).save(TEX/'bao_beard.png')
    beard = material('Ivory ridges','bao_beard.png',.47)
    keys = [(455,10,10,182),(477,29,16,184),(497,41,24,186),
            (508,51,33,188),(555,65,39,189),(606,67,42,188),
            (666,63,37,182),(709,56,31,176),(730,46,22,174),(739,21,11,174)]
    rows,vs = [],[]
    for y,rx,rz,z in spline(keys,2):
        t = (y-464)/281
        row = []
        for a in np.linspace(-pi,pi,48,endpoint=False):
            groove = ribs(a,t)
            r = 1+.014*groove-.007*groove**2
            row.append(local(.914*rx*r*sin(a)+8.92*sin(5*t)-1.28-3.4*t, y+5-18.8*t+3.56*t*t*cos(9*a+1.2), z+rz*r*cos(a)))
        rows.append(row)
        vs.append(t)
    grid(head,'Beard',beard,rows,uv_y=vs)

    # A scalloped ring round the back, turning under behind both ears.
    rows = []
    for t,radius in spline([(0,129),(.08,164),(.32,210),(.67,219),(.91,203),
                            (1,201),(.96,180),(.7,148),(.28,123)],2):
        row = []
        for a in np.linspace(1.18,2*pi-1.18,52):
            side = max(0,cos(a))
            nape = max(0,-cos(a))
            cut = 216 + 160*nape**.64 - 20*nape**8 + 9*cos(22*a) + 7*sin(35*a)
            y = (1-t)*(92+43*side-58*nape)+t*cut
            r = radius + (4*cos(24*a+.95*sin(5*t+a))+4*sin(17*a+t))*t
            row.append(local(r*sin(a),y,r*cos(a)-7))
        rows.append(row)
    grid(head,'Fringe',ivory,rows,closed=False)
    lock('TempleCurl',ivory,[(-181,152,42,5),(-208,135,57,5),
         (-232,145,45,3.7),(-251,146,38,.5)],axis=(0,1,0))
    for s in [-1,1]:
        def scallop(x,y,z,a):
            t = (y-83)/H
            ripple = .044*sin(9*a+t*.018) + .03*cos(5*a-t*.012) + .021*cos(16*a-.14*t)
            return x*(1+ripple), y+H*max(0,t-162)*.14*sin(8*a), z*(1+ripple)
        loft(head,'TempleTuft',ivory,[(83+(y+3+3*s)*H,rx*H,rz*H,(x*s-16)*H,6+z*H)
             for x,y,z,rx,rz in [(179,115,48,8,10),(196,124,64,38,43),
                (213,153,71,50,57),(221,188,71,54,61),
                (219,216,66,53,55),(213,235,57,38,42),
                (204,240,45,15,20)]],3,36,scallop)
        for j in range(7):
            x = 178+8.61*j
            end = 250+17*sin(7*j)-j*4
            lock('TempleLock',ivory,[(s*(x-19),132+4*j,81,3),
                 (s*x,178,100-3*j,13),(s*(x+5),205,102-4*j,9),
                 (s*(x+6+6*cos(j)),end+7*sin(3*j),87-4*j,3)],flute=.063)
        lock('TempleFlick',ivory,[(s*183,141,51,4),(s*209,164,74,10),
             (s*221,186,76,8),(s*225,228,76,.35)])
        lock('RearTip',ivory,[(s*95,107,-130,4),(s*131,92,-156,18),
             (s*161,96,-167,6),(s*183,101,-189,.25)],axis=(0,1,0))


hair()
joint(head,'Neck',amber,(12,11,12),85,1,axis=(0,-1,0))
loft(torso,'NeckStem',amber,[(140,9,9,0,6),(146,14,14,0,5),(153,15,15,0,5),
     (162,16,16,0,3),(169,20,17)],2)
joint(torso,'Waist',cord,(23,9,15),81,1,axis=(0,-1,0))


def hip_fold(x,y):
    """G 40.75: a deep crease from the hip down to the crotch, a roll outside it."""
    d = x-22+.75*(y-250)
    return (-3.4*exp(-(d/2.1)**2)+1.7*exp(-((d-4.4)/3)**2))*exp(-((y-261)/12)**2)


def jacket():
    def folds(x,y,z,a):
        d = abs(x) - .68*(220-y) - 4 + 1.6*sin(x*.41)
        back = sin(9*a+.032*y)*1.2 + .75*sin(14*a-.02*y)
        front = 3*exp(-((d+5)/4)**2)-2.6*exp(-(d/3.5)**2) + 1.28*sin(11*a+.12*y) + .28*cos(21*a-.27*y)
        f = sin(pi*(y-158)/70)*(front if z>0 else back)
        return x+f*sin(a),y,z+f*cos(a)

    loft(torso,'Jacket',cream,[(162,24,14),(167,32,19),(174,37,22),
        (185,36,24),(196,34,23),(213,28.2,19),(222,27,18),(226,27,18)],
        5,64,folds)

    def opening(x,y,z,a):
        drape = max(0,cos(a))**1.4
        crease = .89*cos(13*a+.36*y) + .71*sin(22*a-.5*y)
        return x,y+1.87+12.6*drape+1.2*sin(a*5)+2.35*sin(a)+crease,z+5.5*drape+.77*crease

    # A rolled shawl collar that stands up round the neck.
    loft(torso,'Collar',cream,[(165,23.5,16),(160,24.5,17),(159,27,18.5),
        (159.5,28.5,19.5),(162,32,21.3),(163,32.5,21),(166,31,20)],3,84,opening)
    loft(torso,'Belt',band,[(221,26,18),(221.5,32.5,24.2),(222,33.5,24.6),
         (224.4,33.5,24.7),(225,32.5,24.2),(225.2,26,18)],2,48)
    loft(torso,'Skirt',cream,[(225,26,18),(228,27,18),(236,29,19),
         (237,29,19),(237.2,26,16)],2,48)
    sweep(torso,'Opening',seam,[(0,168,20,.4),(0,190,22,.44),
         (0,213,18,.44),(0,235,18,.5)])
    for s in [-1,1]:
        sweep(torso,'Placket',cream,[(s*15,163,17,.4),(s*4,172,21,1.4),
              (s*1.3,189,22.6,1.3),(s*1.4,214,18.2,1.26),(s*1.6,236,18.8,1.3)])
        # Broad wrap crosses the viewer's left flank, with only a
        # narrow exposed edge under the opposite arm.
        wrap = ([(32,186,11,1,1),(28.5,198,16,6.5,2.6),(21,212,14,8.5,3),
                 (15.5,224,14,7.5,2),(8.5,235,17.5,7,2.6),(0,246,19.5,.35,.5)]
                if s < 0 else
                [(25,191,14.5,1,1),(24,203,17.5,4,2),(23.5,216,14.5,3,2),
                 (25,229,14.5,4,2),(23.5,237,18,1,1)])
        sweep(torso,'OliveInset',green,[(s*x,y+12*max(0,(225-y)/34),z,w,h) for x,y,z,w,h in wrap])
    for y,z in [(190,23.1),(201,21.6),(213,19.2)]:
        sweep(torso,'Closure',cream,[(-6,y,z,.3),(-5,y,z,1.05),
              (0,y,z+.55,1.1),(5,y,z,1.05),(6,y,z,.3)],axis=(0,1,0))

    loft(pelvis,'Seat',pants,[(236,23,16),(240,27,18),(250,30,20),
         (256,28,15.5),(263,25,13.5),(269,17,11),(272,11,9),(273,5,6)],3,28,
         lambda x,y,z,a: (x,y,z-.8*sin(a*6+.26*y)*sin((y-236)*.085)+hip_fold(abs(x),y)*max(0,cos(a))))
    for phase in (0, pi):
        strand = []
        for a in np.linspace(-pi,pi,81):
            twist = a*19+phase
            x = (31.6+.54*cos(twist))*sin(a)
            strand.append((x,248+.21*x+1.7*cos(a)+.6*sin(twist),(22.4+.62*cos(twist))*cos(a),.83))
        sweep(pelvis,'Twine',cord,strand,axis=(0,1,0),steps=1,n=5)
    loft(pelvis,'HipCord',cord,[(246.5,29.9,21.4),(247,31.9,22.4),(249,31.9,23),
         (249.7,30,21),(249.7,27,18)],2,56,lambda x,y,z,a:(x,y+.21*x+1.7*cos(a),z),caps=())


jacket()


# The joints of active_ragdoll_fighter.gd on this 334-unit ruler. The seam at
# 203 in G 40.75 is the biceps swivel. The elbow is the next one down, as on
# every other fighter, so the arm folds where the physics folds it.
def rig(y):
    return 417 - (420-y)*334/335


SHOULDER, ELBOW, HIP, KNEE = rig(185), rig(222), rig(253), rig(313)


def arm(s,side):
    upper = part('UpperArm'+side,torso,(44*s,SHOULDER,0))
    lower = part('LowerArm'+side,upper,(50*s,ELBOW,0))
    hand = part('Hand'+side,lower,(56*s,257,2))
    joint(upper,'Shoulder',cream,9.5,55,.76,side,(s,.15,0))

    def rumple(x,y,z,a):
        return x,y-.12*s*x+.7*sin(3*a+.17*y),z

    # Both rims of the biceps swivel are level, so the seam stays one thin line.
    def level(y):
        return max(0,min(1,(199-y)/12))

    loft(upper,'Sleeve',cream,[(171.6,1.2,1.6,40.6*s),(172.3,3.4,4.6,40.8*s),(174,5.7,7.2,41*s),(178,8.1,8.8,42*s),(185,9.4,9.6,43.5*s),
        (190,8.6,8.6,45*s),(194,9.3,9.5,46*s),(197,8.5,8.8,46.5*s),(200.5,9.6,9.7,47*s),
        (202.3,8.8,8.8,47*s)],2,20,lambda x,y,z,a:(x,y+.2*x*s*level(y)+.6*sin(3*a)*level(y),z))
    loft(upper,'SwivelCut',seam,[(200,8.2,8.2,47*s),(205,8.2,8.2,47.4*s)],1,16)
    loft(upper,'LowerSleeve',cream,[(203,8.4,8.4,47.3*s),(205.2,9.4,9.4,47.5*s),(209,8.6,8.6,48*s),
        (213,9.4,9.4,48.7*s),(217,8.9,8.9,49.3*s),(ELBOW-.4,8.4,8.4,49.8*s)],2,20,
        lambda x,y,z,a:(x,rumple(x,y,z,a)[1] if y > 212 else y+(rumple(x,y,z,a)[1]-y)*max(0,(y-205)/7),z))
    joint(lower,'Elbow',cream,8.3,72,.5,side,(6*s,37,0))
    loft(lower,'SleeveFolds',cream,[(ELBOW+.2,8.4,8.4,50*s),(222,9.3,9.3,50.4*s),
        (225,8.9,8.9,51*s),(227.5,9.7,9.7,51.6*s)],2,20,rumple,caps=(0,))
    loft(lower,'Turnback',cream,[(225,8.8,8.8,51.2*s),(227,10.2,10.2,51.6*s),
        (231,10.6,10.6,52.2*s),(234.6,10.3,10.3,52.8*s),(235.4,9.6,9.6,52.9*s),(234,8.4,8.4,52.8*s)],2,20,
        rumple,caps=())
    loft(lower,'CuffHollow',ink,[(234.6,8.5,8.5,52.8*s),(230,7,7,52.2*s)],1,20,rumple,caps=(-1,))
    loft(lower,'Forearm',limb,[(229,6.3,6.3,52*s),(236,6.45,6.45,53*s),
        (247,5.8,5.8,55*s,1),(251,5.9,5.9,55*s,2)],2)
    # The shared fist with the old man's thinner fingers and raised tendons.
    fist_fit.fit(hand,s,SCALE,palm,socket_mat=ink,opening=44,bony=True,
                 axis=centers[lower]-centers[hand])


def leg(s,side):
    thigh = part('Thigh'+side,pelvis,(16*s,HIP,0))
    shin = part('Shin'+side,thigh,(21*s,KNEE,0))
    foot = part('Foot'+side,shin,(26*s,383,0))
    joint(thigh,'Hip',pants,10,77,.6,side)
    joint(shin,'Knee',pants,8.2,74,.5,side,(5*s,KNEE-HIP,0))

    def wrinkle(x,y,z,a):
        # G 40.75: one long fold from the hip to the inner knee, one crossing
        # it, both broad and soft. The cloth between them is smooth.
        front = .5+.5*cos(a)
        v = y+.67*x*s
        w = y-.77*x*s
        f = (2.7*exp(-((v-288)/4.6)**2)-2.1*exp(-((v-295)/4)**2)
             + 2.4*exp(-((w-298)/4)**2)-1.7*exp(-((w-303.5)/3.4)**2))*front
        f += .55*sin(4*a+.05*y)+hip_fold(x*s+15,y)*front
        f *= 1-.9*exp(-((y-KNEE)/5)**2)
        return x+f*sin(a),y,z+f*cos(a)

    # The top is round about the hip pivot. A square one lifts over the cord.
    loft(thigh,'Trousers',pants,[(239.5,3,3,15*s),(243,9.8,10.4,15*s),(247,13,13.8,14.6*s),(HIP,14.9,16.2,14.4*s),
         (262,15.8,16.8,14.4*s),(268,15,16.6,15.6*s),(275,13.4,16,18*s),(289,13.6,14.8,19.1*s),(299,13.2,14,20*s),
         (KNEE,11.2,11.6,21*s)],4,26,wrinkle,caps=(0,))
    # The gathered hem wraps over the top of the shin and turns with it.
    loft(shin,'ShinCuff',pants,[(KNEE,11.2,11.6,21*s),(312.5,10.9,11.3,21*s),(315.5,9.6,9.9,21*s),
         (317,9.2,9.4,21*s),(318.4,9.1,9.2,21*s),(319.3,8.2,8.2,21*s),(318.2,6.9,6.9,21*s)],2,24,
         lambda x,y,z,a:(x*(1+.02*sin(9*a)*min(1,(y-KNEE)/5)),y+.5*sin(3*a+s)*min(1,(y-KNEE)/5),z),caps=(-1,))
    loft(shin,'Shank',limb,[(316,6.6,6.7,21*s,.6),(323,5.8,6.1,21.2*s,.8),
         (339,4.6,5.1,22*s,.8),(362,3.9,4.2,24*s),(373,4.9,5,25*s),
         (377,6.65,6.6,25*s),(378,4,4,26*s)],3,28)
    joint(foot,'Ankle',limb,6.45,49,.85,side,(5*s,67,-1))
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

bpy.context.view_layer.update()
# The editor narrows the thigh cloth by the name KneeCuff.
cloth_fuse.fuse([ob for ob in bpy.context.scene.objects if ob.name.startswith(('Seat','Trousers','ShinCuff'))],
                centers,SCALE,('Seat','KneeCuff','ShinCuff'),KNEE,258,smooth=4,swell=.2)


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
    body_rng = np.random.default_rng(4075)
    for ob in pieces:
        # Hands draw their own flecks, so later hand edits leave the limbs alone.
        rng = np.random.default_rng(4076) if ob.parent.name.startswith('Hand') else body_rng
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
            if ob.parent.name.startswith('Hand'):
                light = max(.12, 1-1.1*shade/len(rays))
            if ob.active_material == cream:
                # The deep left fold stays in the shadow of the raised collar.
                light = (.48 + .52*light) * (.985 + .015*math.tanh(v.co.x/(16*SCALE))) * rng.uniform(.93,1)
                if ob.parent == torso:
                    y = 232-v.co.z/SCALE
                    light *= 1-.49*exp(-((y-164)/8.4)**2-(v.co.x/(24*SCALE))**2)
                elif ob.parent.name.startswith('UpperArm'):
                    light += .37*(1-light)
            elif ob.active_material in (skin, palm, bronze, green):
                light *= rng.uniform(.81, 1.0)
            if ob.name == 'PaintedFace':
                # Bounce within the sockets keeps the closed eyelids visible.
                y = (155-83-v.co.z/SCALE)/H
                light += (1-light)*.72*exp(-((y-288)/18)**2)
                light *= 1-.085*exp(-((y-263)/12)**2)
                light *= 1-.064*exp(-((y-312)/14)**2)
                # The near side of the laugh sits in the whisker shadow.
                x = v.co.x/(SCALE*H*HEAD_WIDTH)
                light *= 1-.19*exp(-((y-458)/49)**2-((x+88)/68)**2)
                light += .36*(1-light)*exp(-((y-461)/26)**2-(x/69)**2)
                light *= 1-.07*exp(-((y-124)/92)**2-((x-122)/47)**2)
            if ob.name.startswith(('Ear','EarRim')):
                light *= .91+.065*math.tanh(v.co.x/(8*SCALE))
            if ob.active_material == tooth:
                light *= rng.uniform(.78,.98)
            if ob.active_material in (whisker,ivory):
                # The high forehead screens the left tuft from the key.
                left = .5-.5*math.tanh(v.co.x/(8*SCALE))
                if ob.active_material == ivory:
                    light *= 1-.158*left
                else:
                    y = (155-83-v.co.z/SCALE)/H
                    arch = exp(-((y-369)/39)**2)
                    light *= .904 + .088*left - arch*(.035+.185*left)
                light *= rng.uniform(.91,1.)
            if ob.active_material == amber and ob.parent == torso:
                light *= .64
            if ob.name.startswith('Turnback'):
                light *= .82
            if ob.name.startswith(('ElbowBall','KneeBall','HipBall')):
                light = max(light,.84)  # Hidden at rest, on show in a fold.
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

cloth_fuse.thin([ob for ob in bpy.context.scene.objects if ob.type == 'MESH'],
    {'Fringe':2000,'Closure':1000},9000)
bpy.ops.export_scene.gltf(filepath=str(OUT/'master_bao.glb'), export_format='GLB',
    export_apply=True, export_yup=True, export_animations=False, export_cameras=False,
    export_lights=False, export_texcoords=True, export_vertex_color='ACTIVE')
# The editor tints both skins by one finish name.
glb = OUT/'master_bao.glb'
glb.write_bytes(glb.read_bytes().replace(b'"Honey vinyl.001"',b'"Honey vinyl"    '))
