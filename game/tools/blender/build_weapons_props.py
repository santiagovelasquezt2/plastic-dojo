"""/workspace/plastic-dojo-rebuild/with_render_slot.sh blender -b -t 2 -P game/tools/blender/build_weapons_props.py

Metres, Z up, front -Y. T/P/M are the supplied physics_vfx_audio takes.
Generates geometry, albedo and roughness maps without reading references.
"""
import sys
from math import cos, sin, pi, tau
from pathlib import Path
from random import Random
from tempfile import TemporaryDirectory

import bpy
from mathutils import Vector
from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[2] / 'assets/props'
OUT.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)


def patina(rng, width, height, scales):
    """Tile the pigment around the circumference without a vertical seam."""
    layers = []
    for across, down, strength in scales:
        grid = Image.new('L', (across, down))
        grid.putdata([rng.randrange(256) for _ in range(across*down)])
        padded = Image.new('L', (across*3, down))
        for i in range(3):
            padded.paste(grid, (across*i, 0))
        field = padded.resize((3*width, height), Image.Resampling.BICUBIC)
        layers.append((field.crop((width, 0, width*2, height)).load(), strength))
    return lambda x,y: sum((pixels[x,y]-128)*strength/128 for pixels,strength in layers)


def paint(name, colors, roughness=.28, metal=0):
    """One little strip atlas per finish. Pad bands for mip filtering."""
    rng = Random(name)
    w = 256
    h = 128 if name in ('paper','clay','gold','wood') else 64
    image = Image.new('RGB', (w, h * len(colors)))
    finish = Image.new('RGB', image.size)
    ceramic = name in ('clay','gold')
    # Cloudy washes beneath the glaze, long fibres in timber, short scuffs
    # around the weapon grips. The second map stores roughness in green.
    fields = {
        'wood': [(5,6,10),(18,7,6),(52,12,3)],
        'lacquer': [(5,12,9),(31,15,6),(69,44,4)],
        'enamel': [(7,4,7),(38,16,5)],
        'paper': [(5,7,3),(47,36,2)],
        'scales': [(7,5,5),(17,11,2)],
    }
    scales = ([(7,5,8),(21,9,5),(56,25,3)] if ceramic
              else fields.get(name, [(7,6,9),(30,19,5)]))
    for i, color in enumerate(colors):
        base = bytes.fromhex(color)
        pigment = patina(rng, w, h, scales)
        for x in range(w):
            for y in range(h):
                grain = rng.uniform(-3,3)
                stain = pigment(x,y)
                noise = stain + grain
                tint = (1,1,1)
                gloss_loss = -1.7*stain + grain
                if ceramic:
                    tint = (1,.97,.91) if name == 'clay' else (1,1,.38)
                    # Sparse pits, oxide flecks and chalky broken edges.
                    if rng.random() < .002:
                        noise -= rng.uniform(6,16)
                        gloss_loss += 44
                    if i == 5:
                        noise += rng.uniform(-22,22)
                        gloss_loss += 92
                    elif i == 4:
                        gloss_loss += 4
                elif name == 'wood':
                    if i == 0:
                        t = x + 4*sin(y/22 + x/29)
                        noise += 1.6*sin(t*.23+stain*.18) + cos(t*.49)
                        # Broad panel UVs use the middle 66% of each band.
                        edge = max(abs(x/w-.5)*2,abs(y/h-.5)*3)
                        noise -= max(0,edge-.68)**2*169
                    else:
                        noise *= .50
                    if i == 4:
                        gloss_loss += 49
                elif name in ('blade','steel'):
                    noise *= .12
                    gloss_loss *= .15
                elif name == 'scales':
                    noise -= 10*max(0,(y/h-.58)*3)
                    gloss_loss *= .32
                elif name == 'lacquer' and i:
                    noise *= .32
                    gloss_loss = -.08*255+grain
                elif name == 'lacquer' and i == 0:
                    grip = max(0,1-abs(y/h-.5)*5)
                    noise -= grip*(12+6*sin(y*2.4+.35*cos(tau*x/w)))
                    gloss_loss += 28*grip
                image.putpixel((x,y+h*i), tuple(round(c+f*noise) for c,f in zip(base,tint)))
                finish.putpixel((x,y+h*i), (255,round(255*roughness+gloss_loss),255))
    if name == 'paper':
        # T 7420, small round ink stamp on the broad side.
        seal = Image.new('RGB', (256, 256), '#' + colors[0])
        d = ImageDraw.Draw(seal)
        red = '#83091a'

        # Variable pressure around the ring and in the two sweeping marks.
        def brush(points, widths):
            for i in range(0,len(points)-2,2):
                a,b,c = points[i:i+3]
                for j in range(48):
                    t = j/48
                    x,y = ((1-t)**2*u + 2*t*(1-t)*v + t*t*w for u,v,w in zip(a,b,c))
                    r = (1-t)*widths[i//2] + t*widths[i//2+1] + rng.uniform(-1,1)
                    d.ellipse((x-r,y-r,x+r,y+r),fill=red)

        brush([(131,21),(236,20),(238,125),(234,227),(130,236),
               (21,237),(20,135),(16,24),(137,20)], [3,5,3,6,3])
        brush([(40,166),(63,122),(83,142),(99,161),(115,165),
               (150,175),(174,158),(195,150),(215,176)], [2,8,4,6,1])
        brush([(174,135),(126,115),(136,61),(164,96),(202,80),
               (192,100),(203,123)], [1,8,6,2])
        brush([(116,92),(117,120),(139,135)], [1,5])
        brush([(69,142),(90,103),(108,146)], [2,5])
        brush([(141,170),(155,181),(175,169)], [3,1])
        brush([(62,132),(67,115),(79,108)], [1,3])
        d.ellipse((166,106,176,116),fill=red)
        # Uneven transfer through waxed stock, with a soft ink edge.
        seal = seal.filter(ImageFilter.GaussianBlur(1.7))
        seal = seal.rotate(-90).resize((210, 75), Image.Resampling.LANCZOS)
        mask = Image.new('L',seal.size)
        mask.putdata([rng.randrange(234,256) for _ in range(seal.width*seal.height)])
        image.paste(seal,(23,26),mask)
    mat = bpy.data.materials.new(name)
    mat['bands'] = len(colors)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = nodes.get('Principled BSDF')
    bsdf.inputs['Roughness'].default_value = roughness
    bsdf.inputs['Metallic'].default_value = metal

    if name in ('enamel','scales','lacquer'):
        bsdf.inputs['Coat Weight'].default_value = .55
        bsdf.inputs['Coat Roughness'].default_value = .14

    def texture(pixels, label, data=False):
        node = nodes.new('ShaderNodeTexImage')
        with TemporaryDirectory() as folder:
            path = Path(folder) / (label + '.png')
            pixels.save(path)
            node.image = bpy.data.images.load(str(path))
            if data:
                node.image.colorspace_settings.name = 'Non-Color'
            node.image.pack()
        return node.outputs[0]

    link = mat.node_tree.links.new
    link(texture(image,name), bsdf.inputs['Base Color'])
    if ceramic or name in ('wood','lacquer','blade','scales'):
        channels = nodes.new('ShaderNodeSeparateColor')
        link(texture(finish,name+'_finish',True),channels.inputs[0])
        link(channels.outputs[1],bsdf.inputs['Roughness'])
    return mat


class Mesh:
    def __init__(self, mat):
        self.mat = mat
        self.vertices, self.faces, self.data = [], [], []
        self.shade = []

    def row(self, points, light=1.):
        start = len(self.vertices)
        self.vertices.extend(points)
        self.shade.extend([light] * (len(self.vertices)-start))
        return list(range(start, len(self.vertices)))

    def face(self, indices, band=0, smooth=False, u=(0, 1), v=(0, 1), coords=None):
        if coords is None:
            if len(indices) == 4:
                coords = [(u[0], v[0]), (u[1], v[0]), (u[1], v[1]), (u[0], v[1])]
            else:
                # Give every cap loop UVs inside the assigned band. Unmapped
                # corners would interpolate across the entire atlas.
                coords = [(.5+.45*cos(tau*i/len(indices)), .5+.45*sin(tau*i/len(indices)))
                          for i in range(len(indices))]
        self.faces.append(indices)
        self.data.append((band, smooth, coords))

    def strip(self, a, b, band=0, wrap=True, smooth=True, v=(0, 1)):
        n = len(a) if wrap else len(a)-1
        for j in range(n):
            k = (j+1) % len(a)
            self.face([a[j], a[k], b[k], b[j]], band, smooth, (j/n, (j+1)/n), v)

    def glazed_strip(self, a, b, uv_a, uv_b, band, wrap):
        # Repeat u=0 at u=1 on the closing face of a complete revolution.
        if wrap:
            a, b = a + a[:1], b + b[:1]
            uv_a = uv_a + [(1,uv_a[0][1])]
            uv_b = uv_b + [(1,uv_b[0][1])]
        for j in range(len(a)-1):
            self.face([a[j],a[j+1],b[j+1],b[j]],band,True,
                      coords=[uv_a[j],uv_a[j+1],uv_b[j+1],uv_b[j]])

    def finish(self, name, center=False, finishes=None):
        pivot = Vector((0, 0, 0))
        if center:
            # Detail-heavy handles must not shift the pivot towards one corner.
            pivot = Vector([(min(axis)+max(axis))/2 for axis in zip(*self.vertices)])
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([Vector(p)-pivot for p in self.vertices], [], self.faces)
        mesh.materials.append(self.mat)
        for mat in dict.fromkeys((finishes or {}).values()):
            mesh.materials.append(mat)
        uv = mesh.uv_layers.new()
        for polygon, (band, smooth, coords) in zip(mesh.polygons, self.data):
            polygon.use_smooth = smooth
            if finishes and band in finishes:
                polygon.material_index = mesh.materials.find(finishes[band].name)
            for loop, (u, v) in zip(polygon.loop_indices, coords):
                uv.data[loop].uv = (u, 1-(band+.83-.66*v)/self.mat['bands'])
        if min(self.shade) < 1:
            color = mesh.color_attributes.new('Occlusion', 'BYTE_COLOR', 'POINT')
            for vert, factor in zip(color.data, self.shade):
                vert.color = (factor, factor, factor, 1)
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        obj.location = pivot

    def rod(self, start, end, profile, n=32):
        axis = Vector(end)-Vector(start)
        a = axis.orthogonal().normalized()
        b = axis.normalized().cross(a)
        rows = []
        for t, r, band in profile:
            c = Vector(start) + axis*t
            row = self.row(c+r*(a*cos(tau*j/n)+b*sin(tau*j/n)) for j in range(n))
            if rows:
                self.strip(rows[-1], row, band)
            rows.append(row)
        self.face(rows[0][::-1], profile[0][2])
        self.face(rows[-1], profile[-1][2])

    def loop(self, path, radius, normal, band, n=6, closed=True):
        rows = []
        points = list(map(Vector, path))
        for j, p in enumerate(points):
            before = points[j-1] if j or closed else p
            after = points[(j+1) % len(points)] if closed or j+1 < len(points) else p
            axis = (after-before).normalized()
            a = Vector(normal)
            b = axis.cross(a)
            rows.append(self.row(p+radius*(a*cos(tau*k/n)+b*sin(tau*k/n)) for k in range(n)))
        if closed:
            self.strip(rows[-1], rows[0], band)
        for a, b in zip(rows, rows[1:]):
            self.strip(a, b, band)
        if not closed:
            self.face(rows[0][::-1], band)
            self.face(rows[-1], band)


def export(name):
    if '--props-only' not in sys.argv or name not in ('staff','chain','nunchaku','shuriken'):
        bpy.ops.export_scene.gltf(filepath=str(OUT/(name+'.glb')), export_format='GLB',
            export_animations=False, export_texcoords=True, export_tangents=False,
            export_vertex_color="ACTIVE", export_yup=True, export_image_format='AUTO')
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete()


# Keep silver parts on their own material, sharing the grip atlas.
def chrome_for(mat):
    chrome = mat.copy()
    chrome.name = mat.name + ' silver'
    metal = chrome.node_tree.nodes.get('Principled BSDF')
    metal.inputs['Coat Weight'].default_value = 0
    metal.inputs['Metallic'].default_value = .64
    metal.inputs['Roughness'].default_value = .19
    return {1: chrome, 2: chrome}


# T 4820. Rounded silver sleeves sit flush with the moulded red shaft.
shaft = Mesh(paint('lacquer', ['e50a20', 'e1eeff', '7990a5'], .27))
shaft.rod((-1.36, 0, 0), (1.36, 0, 0), [
    (0,.030,1),(.001,.034,1),(.003,.037,1),(.098,.043,1),(.102,.044,1),
    (.104,.043,1),(.105,.040,2),(.108,.040,2),(.110,.042,0),
    (.890,.042,0),(.892,.040,0),(.895,.040,2),(.896,.043,2),(.898,.044,1),
    (.902,.043,1),(.997,.037,1),(.999,.034,1),(1,.030,1)],48)
shaft.finish('Staff', finishes=chrome_for(shaft.mat))
export('staff')

# P 2130. Recess the swivel into each grip, keeping the physics pins
# at +/- .15 on the chain and +.295 on the handle.
handle = Mesh(paint('enamel', ['1a82df', 'e0f5ff', '8299ad'], .209))
handle.rod((-.295, 0, 0), (.280, 0, 0), [
    (0, .034, 1), (.005, .040, 1), (.012, .042, 1), (.169, .042, 1),
    (.174, .043, 2), (.793, .042, 0), (.798, .043, 1),
    (.811, .043, 1), (.820, .040, 1), (.827, .037, 2), (.953, .036, 1),
    (.964, .034, 1), (.974, .027, 1), (.978, .019, 2), (1, .017, 1)],48)
handle.loop([(.287+.019*cos(a*pi/12),.019*sin(a*pi/12),0)
             for a in range(24)],.007,(0,0,1),1,12)
handle.finish('Handle', finishes=chrome_for(handle.mat))
export('nunchaku')

links = Mesh(paint('steel', ['e4f6ff'], .17, .72))
for i in range(5):
    # Alternating planes interlock along a bowed centreline.
    path = []
    turn = pi/7 + i*pi/2
    for k in range(32):
        a = tau*k/32
        x = .061*(i-2) + .040*cos(a)
        w = .024*sin(a)
        path.append((x, w*sin(turn), w*cos(turn)))
    links.loop(path, .009, (0,cos(turn),-sin(turn)), 0, 12)
for v in links.vertices:
    v.z += .020*cos(pi*v.x/.32)
links.finish('Chain')
export('chain')

# M 19023–24. A countersunk bore and four ground blades. Each ridge
# tapers all the way to the point between two straight cutting edges.
star = Mesh(paint('blade', ['d2e1ec', 'f0f8ff', '566d82', 'a0b9cc'], .245, .34))


def blade_ring(section):
    return star.row((x*cos(a)-z*sin(a), y, x*sin(a)+z*cos(a))
                    for a in (0,-pi/2,-pi,-3*pi/2) for x,y,z in section)


def hub(r,y):
    return blade_ring([(r*cos(.14-k*pi/16),y,r*sin(.14-k*pi/16)) for k in range(8)])


front, back = hub(.021,-.009), hub(.021,.009)
star.strip(back,front,2)
for side, hole in [(-1,front),(1,back)]:
    bevel = hub(.026,side*.016)
    root = hub(.042,side*.012)
    outline = blade_ring([(.160,side*.0007,.023),(.088,side*.0007,-.021),
                          (.038,side*.0007,-.029),(.031,side*.0007,-.088)])
    ridges = blade_ring([(.087,side*.019,.010)])
    if side < 0:
        star.strip(hole,bevel,1)
        star.strip(bevel,root,0,smooth=False)
        upper = outline
    else:
        star.strip(bevel,hole,1)
        star.strip(root,bevel,0,smooth=False)
        star.strip(upper,outline,2,smooth=False)
    for i in range(4):
        tip, lo, valley = outline[4*i:4*i+3]
        hi, rise = outline[4*i-1], ridges[i]
        # Fan from each shoulder into the circular hub.
        arc = [root[(8*i+k)%32] for k in range(-4,5)]
        faces = [([hi,tip,rise],1),([rise,tip,lo],3),
                 ([hi,rise,arc[4]],1),([arc[4],rise,lo],3),
                 ([arc[8],lo,valley],3),([arc[8],valley,outline[4*i+3]],1)]
        for j in range(8):
            faces.append(([arc[j],hi if j<4 else lo,arc[j+1]],1 if j<4 else 3))
        for face, band in faces:
            star.face(face if side>0 else face[::-1], band)
star.finish('Shuriken')
export('shuriken')


# T 3794, P 1951. Each cross-section runs from foot to flared mouth.
# Outer radius, height, band, ambient visibility, inner radius and height.
profile = [
    (.085,-.261,2,.70, .085,-.230), (.118,-.259,2,.70, .114,-.229),
    (.140,-.253,2,.76, .132,-.226), (.160,-.245,0,.80, .151,-.221),
    (.176,-.234,0,.83, .166,-.214), (.195,-.221,0,.86, .183,-.201),
    (.222,-.198,0,.91, .209,-.180), (.252,-.165,0,.96, .235,-.151),
    (.275,-.122,0,1, .255,-.112), (.292,-.063,0,1, .271,-.06),
    (.296,-.015,0,1, .274,-.015), (.290,.045,0,1, .268,.041),
    (.273,.097,0,1, .253,.085), (.242,.142,0,1, .224,.125),
    (.205,.170,0,.86, .182,.143), (.171,.182,0,.65, .148,.155),
    (.157,.190,2,.74, .119,.161), (.153,.205,2,.77, .084,.175),
    (.169,.214,2,.81, .083,.190), (.196,.218,2,.87, .091,.205),
    (.210,.226,1,.95, .104,.219), (.218,.238,1,1, .125,.233),
    (.220,.253,1,1, .151,.246), (.216,.265,1,1, .174,.261),
    (.206,.271,1,1, .193,.270)]

clay_profile = profile[:16] + [
    (.153,.190,2,.62, .129,.174), (.148,.209,2,.65, .120,.184),
    (.154,.220,2,.68, .120,.201), (.175,.226,2,.78, .125,.214),
    (.197,.231,2,.87, .139,.225), (.211,.238,1,.95, .156,.235),
    (.216,.249,1,1, .174,.247), (.213,.259,1,1, .188,.258),
    (.206,.263,1,1, .198,.263)]


def ear(body, side, gold):
    # Taper the pulled clay between broad pressed pads at the two roots.
    # The clay vessel has a smaller, higher loop than the gold one.
    if gold:
        # A pulled loop, low at the outside bend, curving back up
        # under the belly. Sample the cubic evenly through the bend.
        path = []
        for i in range(33):
            t = i/32
            u = 1-t
            x = .192*u**3 + 3*.389*t*u*u + 3*.498*t*t*u + .249*t**3
            z = .157*u**3 + 3*.152*t*u*u - 3*.215*t*t*u - .084*t**3
            path.append((x,z,.018+.022*(u**6+t**6)))
    else:
        path = [(.193,.148,.036),(.230,.150,.026),(.260,.137,.018),
                (.299,.109,.015),(.328,.071,.014),(.345,.033,.015),
                (.343,.001,.014),(.328,-.023,.014),(.306,-.034,.018),
                (.288,-.036,.026),(.268,-.031,.033)]
    for j,(x,z,r) in enumerate(path):
        x0,z0,_ = path[max(0,j-1)]
        x1,z1,_ = path[min(len(path)-1,j+1)]
        normal = Vector((z0-z1,0,side*(x1-x0))).normalized()
        centre = Vector((side*x,.002*sin(.32*j+side),z))
        row = body.row((centre + r*(.88*cos(k*pi/8)*normal +
                        Vector((0,-sin(k*pi/8),0))) for k in range(16)),
                       min(1,.68+.14*min(j,len(path)-1-j)))
        if j:
            body.strip(prev,row,0,v=((j-1)/(len(path)-1),j/(len(path)-1)))
        else:
            body.face(row[::-1],2)
        prev = row
    body.face(prev,2)


def fracture(count, gold):
    # Broad sloping breaks with occasional chips. Offsets are measured in
    # profile rows, so both banks follow the same curve around the belly.
    knots = [(0,.26),(4,-.54),(7,-.4),(8,-.66),(15,.22),(19,1.12),
             (23,.95),(25,1.26),(31,.36),(36,.03),(37,-.20),(42,-.48),
             (46,-.14),(50,-.35),(56,.34),(57,.16),(60,.61),(count,.26)]
    rng = Random('glaze' if gold else 'clay')
    cuts = []
    for (j,a),(k,b) in zip(knots,knots[1:]):
        cuts.extend(a+(b-a)*(x-j)/(k-j)+rng.uniform(-.16,.16) for x in range(j,k))
    return cuts if gold else cuts[13:]+cuts[:13]


def pot(mat, broken, finishes=None):
    count = 64
    gold = mat.name == 'gold'
    shape = profile if gold else clay_profile
    cuts = fracture(count, gold)
    base = (1,20,46,65) if gold else (0,24,43,64)
    shoulders = (7,28,52,71)
    for part in range(6 if broken else 1):
        body = Mesh(mat)
        top = part >= 3
        limits = shoulders if top else base
        start, end = limits[part%3:part%3+2] if broken else (0,count-1)
        outer, inner = [], []
        for i,(_,_,band,light,_,_) in enumerate(shape):
            if broken and ((top and i < 8) or (not top and i > 8)):
                continue
            shell, lining, uv, inside_uv = [], [], [], []
            for j in range(start,end+1):
                a = tau*j/count
                r,z,_,_,ri,zi = shape[i]
                if broken:
                    # Slide sections along the profile instead of denting the
                    # surface. Shared angular samples coincide at row eight.
                    offset = cuts[j%count]*max(0,1-abs(i-8)/4)
                    if offset:
                        lower = int(i+offset)
                        t = i+offset-lower
                        r,z,_,_,ri,zi = [p+(q-p)*t for p,q in zip(shape[lower],shape[lower+1])]
                    if top:
                        a += .34*sin(a-1.72)*min(1,(i-8)/9)
                        a += .048*sin((i-8)*.76)*cos(2*a)
                    else:
                        a += .12*sin((8-i)*.66)*cos(a+.8)
                # Both skins follow the same hand-thrown distortions.
                rim = max(0,(i-15)/9)
                dent = .0012*sin(3*a+.4) + .0007*cos(5*a)
                warp = (1-rim)*(.0028*sin(3*a+.4+z*3)+.0016*cos(7*a+z*9)) + rim*dent
                dz = rim*dent
                flare = rim*.014 if gold else 0
                radius = r + flare + warp*min(1,r/.14)
                # Round the inner floor into the belly and vary wall gauge.
                if i < 8:
                    zi += (.002,.006,.009,.010,.010,.008,.006,.005)[i]
                ri += flare + warp*.64 - (.012+.38*dent)*min(1,i/6,(24-i)/7)
                if gold and i >= 16:
                    ri += .009*(1-rim)
                shell.append((radius*cos(a),radius*sin(a),z+dz))
                lining.append((ri*cos(a),ri*sin(a),zi+dz))
                uv.append((a/tau, (z+dz+.26)/.54))
                inside_uv.append((a/tau, (i-15)/9 if i>=15 else (zi+.24)/.41))
            if 14 <= i <= 18:
                light *= (.86,.75,.60,.65,.84)[i-14]
            outer.append(body.row(shell,light))
            visibility = (1 if gold else .78) if broken else .115
            if i >= 15:
                visibility = (.20,.23,.26,.32,.47,.68,.83,.94,1,1)[i-15]
            inner.append(body.row(lining,1 if gold and broken else visibility))
            if len(outer)>1:
                if i == 15:
                    # End the belly island before starting the lip at v=0.
                    inside_uv = [(u,1) for u,_ in inside_uv]
                lining_band = 1 if i >= 16 else 4
                body.glazed_strip(outer[-2],outer[-1],prev_uv,uv,band,not broken)
                body.glazed_strip(inner[-1],inner[-2],inside_uv,prev_inside,lining_band,not broken)
            prev_uv = uv
            prev_inside = [(u,0) for u,_ in inside_uv] if i == 15 else inside_uv
        if top:
            body.strip(inner[0],outer[0],5,wrap=False,smooth=False)
        else:
            # Planar floors meet along an offset Y crack. Each wall ends
            # on a level arc, with no radial fan running up the bowl.
            bottom, floor = outer[0][:], inner[0][:]
            if broken:
                bends = [(.060,.016),(-.035,.053),(-.024,-.047)]
                path = [bends[(part+1)%3],(.011,-.021),bends[part]]
                bottom += body.row([(x,y,shape[0][1]) for x,y in path],.70)
                floor += body.row([(x,y,shape[0][5]+.002) for x,y in path],1 if gold else .78)
                body.strip(bottom[-4:]+bottom[:1], floor[-4:]+floor[:1],
                           5,wrap=False,smooth=False)
            body.face(bottom[::-1],2)
            body.face(floor,4)
        body.strip(outer[-1],inner[-1],1 if top or not broken else 5,not broken,
                   smooth=top or not broken)
        if broken:
            for j in (0,-1):
                outside = [row[j] for row in outer]
                inside = [row[j] for row in inner]
                a, b = (inside, outside) if j else (outside, inside)
                body.strip(a, b, 5, wrap=False, smooth=False)
        if not broken or part == 5:
            ear(body,1,gold)
        if not broken or part == 4:
            ear(body,-1,gold)
        body.finish('Shard'+str(part) if broken else 'Pot',broken,finishes)


for name, colors in [('clay', ['b89473','c4a584','926749','786351','b98861','edd0ab']),
                     ('gold', ['d29c20','f4c442','bc8518','a36c18','ffcf32','ffe58b'])]:
    glaze = paint(name, colors, .29 if name == 'gold' else .345, .15 if name == 'gold' else 0)
    finishes = {}
    if name == 'gold':
        # Low reflected light at the bottom of the intact bowl only.
        bowl = glaze.copy()
        bowl.name = 'Deep ochre'
        shader = bowl.node_tree.nodes.get('Principled BSDF')
        shader.inputs['Emission Color'].default_value = (.029,.015,.007,1)
        shader.inputs['Emission Strength'].default_value = 1
        finishes[4] = bowl
    pot(glaze, False, finishes)
    export(name+'_pot')
    biscuit = glaze.copy()
    biscuit.name = name + ' unglazed break'
    biscuit.node_tree.nodes.get('Principled BSDF').inputs['Metallic'].default_value = 0
    breaks = {5: biscuit}
    if name == 'gold':
        # Warm interreflection in the concave glaze on exposed sections.
        lining = glaze.copy()
        lining.name = 'Honey glaze'
        shader = lining.node_tree.nodes.get('Principled BSDF')
        shader.inputs['Emission Color'].default_value = (.175,.093,.004,1)
        shader.inputs['Emission Strength'].default_value = 1
        breaks[4] = lining
    pot(glaze, True, breaks)
    export(name+'_shards')


# UI 14, W1. Cross-sections run from the tail wrist to the lower lip.
# A short, broad paddle blends into the narrow tail wrist. Continuous
# oval sections round off the head without a separate cheek or gill seam.
fish = Mesh(paint('scales', ['236a36','12482a','162f21'], .208))
sections = [
    # x, half-height, centre height, half-depth
    (-.477,.020,.001,.009),(-.474,.050,.001,.018),(-.467,.076,.001,.025),
    (-.454,.088,.001,.032),(-.436,.090,.001,.036),(-.417,.082,.001,.036),
    (-.385,.059,.002,.032),(-.350,.039,.003,.029),(-.316,.034,.004,.032),
    (-.265,.046,.004,.041),(-.181,.080,.005,.059),(-.099,.106,.006,.076),
    (-.020,.119,.004,.086),(.058,.120,.001,.088),(.128,.115,-.001,.086),
    (.177,.108,-.003,.084),(.213,.101,-.004,.083),(.254,.096,-.006,.081),
    (.293,.090,-.006,.078),(.345,.082,-.009,.073),(.389,.074,-.012,.065),
    (.423,.064,-.013,.055),(.444,.052,-.015,.046),
    (.456,.037,-.016,.034),(.463,.018,-.016,.019),(.464,.008,-.016,.009)]
rows = []
for i,(x,r,z,depth) in enumerate(sections):
    row = fish.row(((x,depth*cos(tau*j/40),z+r*sin(tau*j/40)) for j in range(40)),
                   .84 if x < -.35 else 1)
    if rows:
        fish.strip(rows[-1],row,1 if x<=-.35 else 0,
                   v=((sections[i-1][0]+.477)/.941,(x+.477)/.941))
    rows.append(row)
fish.face(rows[0][::-1],1)
fish.face(rows[-1],0)


def fin(stations):
    # Lenticular sections, swept back and pinched into a trailing edge.
    prev = None
    for x,y,z,wide,high in stations:
        row = fish.row((x,y+wide*cos(k*pi/8),z+high*sin(k*pi/8)) for k in range(16))
        if prev is None:
            fish.face(row[::-1],1)
        else:
            fish.strip(prev,row,1)
        prev = row
    fish.face(prev,1)


for side in (-1,1):
    # A small, nearly flush dot in the casting.
    fish.rod((.331,side*.058,.012),(.334,side*.073,.016),
             [(0,.012,0),(.8,.010,1),(1,.007,2)],20)
    fin([(-.252,side*.087,-.062,.002,.004),(-.232,side*.087,-.069,.004,.011),
         (-.188,side*.088,-.066,.006,.019),(-.131,side*.078,-.046,.007,.022),
         (-.087,side*.066,-.030,.007,.015),(-.078,side*.052,-.024,.003,.007)])
fin([(-.248,0,.043,.004,.006),(-.213,0,.073,.009,.025),
     (-.174,0,.086,.012,.024),(-.150,0,.089,.012,.019),
     (-.121,0,.092,.014,.028),(-.085,0,.096,.017,.020),(-.010,0,.108,.011,.008)])
fish.finish('Fish')
export('fish')


def corners(extent, radius):
    """A square with three segments on each quarter round."""
    for i,(sx,sy) in enumerate([(1,-1),(1,1),(-1,1),(-1,-1)]):
        for j in range(4):
            a = (i-1)*pi/2 + pi*j/6
            yield (sx*(extent-radius)+radius*cos(a), sy*(extent-radius)+radius*sin(a))


# T 7420. Waxed stock wrapped around a softly squared opening.
box = Mesh(paint('paper', ['fffcfa','fffdfb','604338'], .255))
for i,(r,z) in enumerate([(.122,-.15),(.128,-.148),(.132,-.143),(.166,.118),
                          (.167,.130),(.165,.133),(.161,.133),(.160,.130),
                          (.126,-.139)]):
    row = box.row([(x,y,z) for x,y in corners(r,.011)], .26 if i == 8 else .63 if i == 7 else 1)
    if i == 0:
        box.face(row[::-1],1)
    elif i == 3:
        for j in range(len(row)):
            k = (j+1)%len(row)
            printed = j in (7,15)
            # Project the stamp at constant width across the tapered panel.
            uv = [(.108,0),(.892,0),(1,1),(0,1)] if printed else None
            box.face([prev[j],prev[k],row[k],row[j]],0 if printed else 1,j%4 != 3,coords=uv)
    else:
        box.strip(prev,row,2 if i==8 else 1,smooth=i!=8)
    prev = row
box.face(prev,2)


def fold(origin, across, reach, width, tip, curl, skew=0):
    # Broad flat stock with a scored hinge, clipped corners and a thin
    # cut edge. Split normals at the edge keep the two faces distinct.
    a,b = Vector(across), Vector(reach)
    normal = a.cross(b).normalized()
    for i,t in enumerate((0,.06,.12,.84,.94,1)):
        span = width+(tip-width)*t - .012*max(0,(t-.94)/.06)
        centre = Vector(origin)+a*skew*t+b*t+normal*curl*min(1,t/.12)
        thick = normal*.0016
        row = box.row([centre+a*span*u+thick*v for u,v in
                       [(-1,1),(1,1),(1,-1),(-1,-1)]],.82 if i==0 else 1)
        if i:
            box.strip(prev,row,1,smooth=False)
        else:
            box.face(row[::-1],1)
        prev = row
    box.face(prev,1)


# Short front tuck, swept side ears and standing back flap leave the
# lining visible between the panels.
fold((-.163,0,.129),(0,1,0),(-.061,0,.099),.148,.070,.009)
fold((.163,0,.129),(0,1,0),(.132,0,.114),.148,.078,-.006,.010)
fold((0,.163,.129),(1,0,0),(0,.041,.127),.148,.072,.008,-.024)
fold((0,-.163,.129),(1,0,0),(0,-.053,.027),.148,.114,.004,.014)
box.finish('Noodles')
export('noodles')


# P 1915, 1922. The strap bows clear of the right face, wraps the far
# corner and turns back into the wood. The top rail carries the pale trim.
wood = paint('wood', ['59301e','402417','286329','512c1b','fffcf3'], .58)


def band_path(panel, path, axis, offset, width, depth, band):
    # Sweep a flattened, round-edged section along the Y/depth plane.
    points = list(map(Vector, path))
    for i,point in enumerate(points):
        tangent = (points[min(i+1,len(points)-1)]-points[max(i-1,0)]).normalized()
        normal = Vector((-tangent.y,tangent.x))
        ring = []
        for j in range(16):
            a = j*pi/8
            u = width*sin(a)*(1+.06*sin(17*point.x)+.04*cos(26*point.x))
            y,d = point + normal*depth*cos(a)*(1+.09*sin(23*point.x)+.07*cos(6*a))
            if axis == 2:
                rise = .004*sin(13*y) + .060*max(0, (point.x+.03)/.43)**3 - .012*cos(7*y)
                ring.append((d,y,offset+rise+u))
            else:
                ring.append((offset-u,y,d))
        row = panel.row(ring[::-1])
        if i == 0:
            panel.face(row[::-1],band)
        else:
            panel.strip(prev,row,band,v=((i-1)/(len(points)-1),i/(len(points)-1)))
        prev = row
    panel.face(prev,band)


def drape(panel):
    # Fold the doubled hem flush against both faces at the corner.
    path = [(-.353,.122),(-.354,.148),(-.355,.230),(-.355,.306),(-.352,.338),
            (-.341,.351),(-.319,.355),(-.259,.355),(-.135,.355),(-.070,.358),
            (.005,.359),(.092,.358),(.228,.355),(.272,.351)]
    for i,(y,z) in enumerate(path):
        t = min(1,max(0,(i-3)/3))
        edge = []
        for j in range(25):
            u = j/24
            x = -.349+(.074+.043*t+.010*sin(11*y+z*6))*u+.005*sin(16*y+z*9+u)
            wave = .012+.016*t+.005*sin(10*u+y*9+z*6)+.004*cos(19*u+z*14)
            wave += .005*t*sin(23*y+14*z+u*6)
            hem = (.030*u+.004*cos(7*u)) * max(0,1-i/2)
            edge.append((x,y-wave*(1-t),z+wave*t+hem))
        back = [(x,y+.007*(1-t),z-.007*t) for x,y,z in reversed(edge)]
        row = panel.row(edge+back)
        if i:
            panel.strip(prev,row,4,v=((i-1)/13,i/13))
        else:
            panel.face(row[::-1],4)
        prev = row
    panel.face(prev,4)


for side in (-1,1):
    for axis in range(3):
        panel = Mesh(wood)

        def square(dist, extent, radius, shade=1):
            points = [(side*x,y,side*dist) for x,y in corners(extent,radius)]
            return panel.row([p[axis:]+p[:axis] for p in points],shade)

        prev = square(.304,.304,.016,.53)
        panel.face(prev[::-1],1)
        for d,r,radius,band,shade in [(.327,.327,.027,1,.73),(.339,.339,.031,3,.88),
                                       (.345,.333,.035,3,.96),(.349,.324,.035,3,.99),
                                       (.35,.313,.031,0,1)]:
            face = square(d,r,radius,shade)
            panel.strip(prev,face,band)
            prev = face
        # Preserve a single uninterrupted UV island over the broad face.
        grain = [(.5+x/.626,.5+y/.626) for x,y in corners(.313,.031)]
        panel.face(prev,0,coords=[(v,u) for u,v in grain] if axis == 1 else grain)
        if axis == 2 and side == 1:
            band_path(panel,[(-.322,.318),(-.311,.353),(-.289,.379),(-.240,.399),
                             (-.110,.433),(.080,.456),(.236,.457),(.315,.448),
                             (.357,.435),(.386,.410),(.398,.365),(.385,.306),
                             (.363,.285),(.329,.268)],axis,.012,.052,.016,2)
        if axis == 0 and side == 1:
            band_path(panel,[(-.34,.328),(-.315,.353),(-.250,.362),(0,.368),
                             (.290,.36),(.326,.352),(.34,.328)],axis,-.137,.074,.013,2)
            drape(panel)
        panel.finish('Panel'+str(axis)+('A' if side>0 else 'B'),True)
export('crate')
