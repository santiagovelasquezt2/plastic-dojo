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
from mathutils import Vector
from PIL import Image

OUT = Path(__file__).resolve().parents[2] / 'assets/characters'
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


def grid(parent, name, mat, rows, closed=True, uv_y=None):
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
    pivot = Vector((center.x, 417-center.z, -center.y))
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


ink = material('Socket umber', '#542c17', .43)
skin = material('Honey vinyl', '#d99040', .32)
amber = material('Golden temple', '#d49758', .385)
ivory = material('Ivory hair', '#f5dfcd', .365)
tooth = material('Enamel', '#d5c5b9', .315)
gum = material('Gums', '#6e3025', .46)
cream = material('Cream jacket', '#f4dfd0', .365)
pants = material('Ivory trousers', '#f9e4cd', .37)
seam = material('Recesses', '#9b7358', .44)
band = material('Waist binding', '#c4a67b', .36)
green = material('Olive panels', '#737022', .39)
cord = material('Hip cord', '#815b34', .385)

pelvis = part('Pelvis', None, (0,253,0))
torso = part('Torso', pelvis, (0,232,0))
head = part('Head', torso, (0,155,5))
H = 72/500


def local(x,y,z):
    return (x*H, 83+y*H, 6+z*H)


def lock(name, mat, keys, **options):
    sweep(head, name, mat, [(*local(x,y,z), *(v*H for v in r))
                            for x,y,z,*r in keys], **options)


# Each latitude specifies half width, front and rear depth. The retreating
# nape and forward chin are particularly visible at U 19.165.
profile = spline([(0,4,5,-4),(4,46,51,-54),(17,82,93,-102),
    (42,114,135,-145),(81,144,172,-177),(136,171,197,-193),
    (193,182,207,-194),(232,180,206,-187),(275,175,184,-173),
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
    lid = 284 + .0057*(q-71)**2
    brow = 230 + .004*(q-76)**2
    laugh = 320 + .009*(q-65)**2 + .00025*np.maximum(0,q-80)**3
    opening = ((q/81)**3.4 + np.abs((y-414+.003*q*q)/23)**2.6)
    hollow = np.clip((1.24-opening)*2.2,0,1)
    hollow = hollow*hollow*(3-2*hollow)
    if paint:
        rgb = np.full((*x.shape,3), [222,161,92], np.float32)

        def glaze(col, a):
            rgb[:] += (col-rgb)*(a*mask)[:,:,None]

        glaze([245,188,106], .48*g(22,98,143,160))
        glaze([175,101,52], .46*g(95,365,90,115))
        for v in [upper,lower]:
            glaze([116,65,31], .42*g(53,v+4,85,5))
        glaze([85,29,13], .69*g(80,273,79,33))
        glaze([227,162,86], .78*g(85,lid+2,56,17))
        glaze([65,23,10], .99*g(85,lid,53,3))
        glaze([102,52,23], .65*g(84,lid+18,47,3))
        glaze([245,188,113], .37*g(68,laugh,54,9))
        glaze([90,44,23], .8*g(72,laugh+19,49,13))
        glaze([78,38,13], .91*g(21,361,29,8))
        glaze([105,52,29], .75*g(59,399,64,53))
        glaze([215,149,84], .86*g(16,447-.003*q*q,66,10))
        glaze([34,9,6], np.clip((1.31-opening)*3.5,0,1))
        rgb += np.random.default_rng(1885).normal(0,1,(*x.shape,1))
        Image.fromarray(rgb.clip(0,255).astype('uint8')).save(TEX/'tang_face.png')
        return

    z = .5*((1+f)*np.interp(y,lat,front) + (1-f)*np.interp(y,lat,back))
    # Long forehead creases taper out into the temples.
    relief = sum(4*g(56,v-6,91,11)-3.7*g(57,v+4,84,6) for v in [upper,lower])
    relief += 6*g(0,185,25,7)-5*g(0,195+.18*q,47,5)-7*g(13,205,6,16)
    # One continuous mould from the brow ridge down through the smile.
    relief += (20*g(70,brow,88,32)+12*g(25,231,22,38)-12*g(79,269,62,31)
        + 8*g(85,lid-7,53,11) - 3*g(82,lid,49,3)
        + 8*g(84,lid+10,52,10) - 3*g(83,lid+18,50,4)
        + 12*g(126,323,39,34) + 17*g(65,laugh,47,18)
        - 13*g(74,laugh+20,42,11) + 12*g(103,389,12,46)
        + 26*g(0,296,20,63) + 12*g(0,337,23,33)
        + 24*g(0,348,36,20)+19*g(34,343,21,12)
        - 7*g(27,358,12,6) + 10*g(0,385,69,26)
        + 14*g(20,445-.003*q*q,62,11)+14*g(0,474,46,28))
    for i in range(3):
        relief -= 2.85*g(146,303+i*8-.16*(q-146),17,2.8)
    z += relief*mask
    z += (126-z)*hollow*mask
    return np.stack((x,np.broadcast_to(y,x.shape),z),axis=-1)


def sculpt():
    expression(np.linspace(0,500,1024)[:,None], np.linspace(-pi,pi,2048), True)
    face = material('Golden face', 'tang_face.png', .393)
    y = np.r_[lat[0:64:2], np.arange(82,465,2.), np.linspace(465,500,13)]
    # Finer latitude spacing through the expression. UVs track true height.
    a = np.linspace(-pi,pi,224,endpoint=False)
    surface = expression(y[:,None],a)*H + np.array([0,83,6])
    grid(head,'PaintedFace',face,surface,uv_y=y/500)

    # The projecting tip overlaps the alae, with a short rounded underside.
    nose = [(307,4,5,203),(326,17,19,214),(340,32,26,222),
            (349,39,27,222),(358,31,21,222),(365,17,13,217),(368,4,5,212)]
    loft(head,'Nose',amber,[(83+y*H,rx*H,rz*H,0,6+z*H) for y,rx,rz,z in nose],4,40)

    # Grinning mouth. Short rounded teeth with an offset gap on the right.
    lock('Gums',gum,[(-68,385,137,4),(-41,388,163,9),
         (0,392,175,8),(36,388,165,8),(67,382,138,3)],axis=(0,1,0))
    for x,w,h in [(-53,10,10),(-36,9,12),(-19,8,12),(-4,8,9),(11,9,10),
                  (39,8,9),(52,7,8)]:
        y = 401-.003*x*x
        z = 174-.009*x*x
        loft(head,'Grin',tooth,[(83+H*(y+i*h),w*H*r,9*H*r,x*H,6+z*H)
             for i,r in [(-.86,.48),(-.53,.95),(.62,1),(.94,.81),(1,.48)]],2,16)
    lock('LowerGlint',tooth,[(-48,420,143,1),(-27,430,151,4),
         (4,433,154,3),(28,430,149,4),(35,420,146,1)],axis=(0,1,0))

    for s in [-1,1]:
        def mirror(name,mat,path,**options):
            lock(name,mat,[(s*x,*rest) for x,*rest in path],**options)

        # Trace the actual displaced surface so brow tips sit on the temples.
        def depth(x,y):
            a = np.arcsin(x/np.interp(y,lat,wide))
            return float(expression(np.array([[y]]),np.array([a]))[0,0,2])

        eyebrow = [(60,240,.45),(83,234,6),(112,229,10),
                   (135,239,8),(153,255,5),(161,267,.2)]
        mirror('Brow',ivory,[(x,y,depth(x,y)+1,r,r*.88) for x,y,r in eyebrow],
               axis=(0,1,0),n=24,flute=.12)
        mirror('Ear',amber,[(163,214,-3,10,18),(186,244,0,21,41),
               (184,291,4,21,33),(172,342,9,11,17),(179,370,15,9,13),
               (181,379,18,2,4)],n=28)
        mirror('EarRim',amber,[(171,250,29,3),(186,237,24,12),
               (197,247,15,12),(193,279,12,10),(179,326,20,6),
               (176,347,19,1)],n=20)
        mirror('Helix',amber,[(194,274,31,3),(201,247,25,8),
               (205,239,3,9),(202,253,-20,8),(197,280,-22,7),
               (192,308,-10,5),(180,338,5,1)],axis=(1,0,0),n=16)
        mirror('Sideburn',ivory,[(178,177,52,14,19),(186,212,61,19,23),
               (176,244,66,15,19),(172,281,52,10,10),(169,303,46,.3,.3)],
               n=36,flute=.085)
        mirror('Moustache',ivory,[(8,381,211,1,2),(33,373,208,13,16),
               (60,365,192,13,18),(81,369,181,11,14),(93,395,178,11,13),
               (98,435,177,10,12),(94,494,181,7.5,9),(98,559,190,6,7),
               (108,623,191,4,6),(111,642,193,.5,1)],
               axis=(0,1,0),n=36,flute=.075)
        mirror('TempleTip',ivory,[(161,146,7,7),(191,149,11,10),
               (208,155,15,4),(226,159,18,.3)],axis=(0,1,0))


sculpt()


def hair():
    # The ridges on the chin piece extend through its broad convex centre.
    # Use the same angular function for the grooves and their shaded roots.
    def ribs(a,t):
        return np.cos(20*a+1.15*np.sin(3*a+5*t)+.44*np.sin(10*t))

    a = np.linspace(-pi,pi,512)[None,:]
    t = np.linspace(0,1,512)[:,None]
    dye = 1 - .13*((1-ribs(a,t))*.5)**2 - .10*t**4
    Image.fromarray((dye[:,:,None]*[248,227,211]).astype('uint8')).save(TEX/'tang_beard.png')
    beard = material('Ivory ridges','tang_beard.png',.39)
    keys = [(453,4,3,182),(462,21,14,184),(490,37,24,186),
            (508,57,33,188),(555,72,39,189),(606,78,42,188),
            (666,74,37,182),(718,57,27,176),(739,36,20,174),(745,8,9,174)]
    rows,vs = [],[]
    for y,rx,rz,z in spline(keys,5):
        t = (y-453)/292
        row = []
        for a in np.linspace(-pi,pi,128,endpoint=False):
            groove = ribs(a,t)
            r = 1+.05*groove-.018*groove**2
            row.append(local(rx*r*sin(a), y+4*t*t*cos(9*a), z+rz*r*cos(a)))
        rows.append(row)
        vs.append(t)
    grid(head,'Beard',beard,rows,uv_y=vs)

    # A scalloped ring round the back, turning under behind both ears.
    rows = []
    for t,radius in spline([(0,129),(.08,164),(.32,210),(.67,219),(.91,203),
                            (1,201),(.96,180),(.7,148),(.28,123)],4):
        row = []
        for a in np.linspace(1.18,2*pi-1.18,145):
            side = max(0,cos(a))
            nape = max(0,-cos(a))
            cut = 216 + 131*nape**.64 - 20*nape**8 + 9*cos(22*a) + 7*sin(35*a)
            y = (1-t)*(92+43*side-37*nape)+t*cut
            r = radius + (4*cos(24*a+.95*sin(5*t+a))+4*sin(17*a+t))*t
            row.append(local(r*sin(a),y,r*cos(a)-7))
        rows.append(row)
    grid(head,'Fringe',ivory,rows,closed=False)
    for s in [-1,1]:
        for j in range(4):
            x = 171+13*j
            z = 92-23*j
            lock('TempleTuft',ivory,[(150*s,133,34,5),((x-9)*s,153,z-12,19),
                 (x*s,190,z,16),((x+3)*s,202+7*(j%2),z,9),
                 ((x+5)*s,209+10*(j%2),z-3,.4)],n=20)
        lock('RearTip',ivory,[(s*95,107,-130,4),(s*131,92,-156,18),
             (s*161,96,-167,6),(s*183,101,-189,.25)],axis=(0,1,0))


hair()
joint(head,'Neck',amber,(12,11,12),85,1,axis=(0,-1,0))
loft(torso,'NeckStem',amber,[(140,9,9,0,6),(146,13,13,0,5),(153,14,14,0,5),
     (162,15,15,0,3),(169,20,17)],2)
joint(torso,'Waist',cord,(23,9,15),81,1,axis=(0,-1,0))


def jacket():
    def folds(x,y,z,a):
        d = abs(x) - .45*(220-y) - 8
        back = sin(9*a+.032*y)*1.2 + .75*sin(14*a-.02*y)
        front = 2.1*exp(-((d+4)/5)**2)-1.8*exp(-(d/3.5)**2)
        f = sin(pi*(y-158)/70)*(front if z>0 else back)
        return x+f*sin(a),y,z+f*cos(a)

    loft(torso,'Jacket',cream,[(158,22,16),(163,32,21),(173,37,23),
        (185,37,24),(196,35,23),(213,28,19),(222,27,18),(226,27,18)],
        5,64,folds)

    def opening(x,y,z,a):
        return x,y+7*max(0,cos(a))**5,z

    loft(torso,'Collar',cream,[(161,24,16),(155,25,17),(154.7,26,18),
        (155,27,19),(162,33.5,22),(163,33.5,22),(163.6,31,20)],2,56,opening)
    loft(torso,'Belt',band,[(221,26,18),(221.4,31,21),(222,32,21.4),
         (225,32,21.5),(226,31,21),(226.2,26,18)],2,48)
    loft(torso,'Skirt',cream,[(225,26,18),(228,27,18),(236,29,19),
         (237,29,19),(237.2,26,16)],2,48)
    sweep(torso,'Opening',seam,[(0,168,21,.7),(0,190,24,.8),
         (0,213,19,1),(0,235,19,1)])
    for s in [-1,1]:
        sweep(torso,'Placket',cream,[(s*15,163,17,.4),(s*4,172,23,1.6),
              (s*3,189,24,1.85),(s*2,214,19,1.4),(s*3,236,19,1.4)])
        sweep(torso,'OliveInset',green,[(30*s,194,10,1,1),(28*s,204,12,5,4),
              (25*s,216,11,5,4),(21*s,223,10,4,3),(15*s,234,16,5,3),
              (12*s,240,16,.4,.6)],
              n=24,flute=.04)
    for y,z in [(190,25),(201,23),(213,20)]:
        sweep(torso,'Closure',cream,[(-7,y,z,.5),(-6,y,z,1.4),
              (0,y,z+1,1.25),(6,y,z,1.4),(7,y,z,.5)],axis=(0,1,0))

    loft(pelvis,'Seat',pants,[(236,23,16),(240,27,18),(250,30,20),
         (260,29,19),(268,22,16),(273,10,12),(274,4,6)],3,48)
    loft(pelvis,'HipCord',cord,[(246,29,20),(246.5,31,21),(249,31,21.6),
         (250,30,21),(250,27,18)],2,56,lambda x,y,z,a:(x,y+.225*x,z))


jacket()


def arm(s,side):
    upper = part('UpperArm'+side,torso,(43*s,182,0))
    lower = part('LowerArm'+side,upper,(48*s,204,0))
    hand = part('Hand'+side,lower,(56*s,257,2))
    joint(upper,'Shoulder',cream,9.5,55,.76,side,(s,.15,0))
    loft(upper,'Sleeve',cream,[(180,8,8,43*s),(186,9,9,44*s),
        (193,8.4,8.8,46*s),(197,9,9.3,47*s),(201,9.4,9.4,47*s),
        (202,7,7,47*s)],3,28)
    joint(lower,'Elbow',cream,7.9,62,.82,side,(5*s,20,0))
    loft(lower,'SleeveFolds',cream,[(205,6.8,7,48*s),(210,8,8.5,49*s),
        (216,8,8,50*s),(221,9.5,9.5,51*s),(225,9,9,51*s),
        (228,10,10,52*s),(233,8.4,8.4,52*s)],3,32,
        lambda x,y,z,a:(x,y+.26*s*x,z))
    loft(lower,'Turnback',cream,[(225,9,9,52*s),(226,10,10,52*s),
        (233,10.4,10.5,53*s),(235,10,10,53*s),(235,7,7,53*s)],2,32,
        lambda x,y,z,a:(x,y-.19*s*x,z))
    loft(lower,'Forearm',skin,[(232,6,6,52*s),(236,6.7,6.7,53*s),
        (248,5,5,55*s,1),(251,6,6,55*s,2),(251,4,4,55*s,2)],2)
    joint(hand,'Wrist',skin,7.2,51,1.2,side,(8*s,53,2))

    def digit(name,keys):
        sweep(hand,name,skin,[(x*s,y,z,r) for x,y,z,r in keys],n=16)

    loft(hand,'Palm',skin,[(260,5,6,56*s,2),(268,8,9,56*s,2),
         (277,12,12,57*s,3),(288,16,15,58*s,4),(297,16,13,59*s,3),
         (302,13,9,60*s,2),(304,6,4,61*s,1)],4)
    ball(hand,'Grip',ink,(56*s,293,15),(5,4,2.6))
    for j in range(4):
        z = 14-7*j
        y = 302-1.1*j
        r = 4.4-.22*j
        digit('Finger',[(68,282,z-3,3),(71,291,z-3,r),(71,y-3,z-2,r),
            (66,y,z,r),(54,y,z,r),(50,y-4,z,r-.25),
            (51,y-8,z,r-.6),(55,y-10,z,1)])
    digit('Thumb',[(56,273,7,4),(52,279,11,6.9),(47,285,14,6.4),
         (43,291,16,5.6),(44,295,18,4.3),(46,296,17,2)])


def leg(s,side):
    thigh = part('Thigh'+side,pelvis,(15*s,253,0))
    shin = part('Shin'+side,thigh,(21*s,316,1))
    foot = part('Foot'+side,shin,(26*s,383,0))
    joint(thigh,'Hip',pants,13.7,77,1,side)
    joint(shin,'Knee',skin,7.9,72,.91,side,(6*s,63,1))

    def wrinkle(x,y,z,a):
        v = y+.62*x*s
        w = y-.57*x*s
        f = (1.65*exp(-((v-291)/4)**2)-1.5*exp(-((v-296)/3)**2)
             + 1.26*exp(-((w-301)/3)**2)-1.2*exp(-((w-305)/2.7)**2)
             + .9*sin(6*a+.078*y))
        return x+f*sin(a),y,z+f*cos(a)

    loft(thigh,'Trousers',pants,[(249,13,15,15*s),(258,14.9,18,15*s),
         (270,14,17,17*s),(287,13.9,16,19*s),(297,14.6,16,20*s),
         (305,12,12,21*s),(310,9.7,10,21*s)],5,40,wrinkle)
    loft(thigh,'KneeCuff',pants,[(306,10,10,21*s),(308,11,11,21*s),
         (312,10,10,21*s),(313,8,8,21*s)],2)
    loft(shin,'Shank',skin,[(319,6,6,21*s,1),(323,6.5,6.5,21*s,1),
         (339,4.9,5,22*s,1),(364,4.3,4.5,24*s),(374,6,6,25*s),
         (377,6.65,6.6,25*s),(378,4,4,26*s)],3,28)
    joint(foot,'Ankle',skin,6.9,58,1,side,(5*s,67,-1))
    loft(foot,'Instep',skin,[(387,5.4,6,26*s),(391,6.9,9,26*s),
         (398,9,17,27*s,5),(405,12,23,29*s,11),(411,13,23,30*s,12),
         (415,12,21,30*s,12),(416.9,9,17,30*s,12)],3,36)
    for i in range(5):
        x = 20+i*5.6
        r = 3.56-.27*i
        z = 49-i*2.8
        toe = sweep(foot,'Toe',skin,[((x*.79+6)*s,409,22,r*.88), ((x*.93+2)*s,412,31,r),
             (x*s,417-r,z-4,r),((x+1)*s,417-r,z,r*.92),
             ((x+1)*s,417-r,z+1.7,.5)],n=16)
        # Flatten only the contact patch where the spline crosses the sole.
        for v in toe.data.vertices:
            v.co.z = max(v.co.z, -centers[foot].z)


for sign,label in [(1,'L'),(-1,'R')]:
    arm(sign,label)
    leg(sign,label)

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
    export_lights=False, export_texcoords=True)
