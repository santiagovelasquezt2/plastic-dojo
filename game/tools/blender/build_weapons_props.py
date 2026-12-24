"""/workspace/plastic-dojo-rebuild/with_render_slot.sh blender -b -t 2 -P game/tools/blender/build_weapons_props.py

Metres, Z up, front -Y. T/P/M are the supplied physics_vfx_audio takes.
Generates geometry, albedo and roughness maps without reading references.
Pass -- --only staff clay_pot clay_shards gold_shards noodles crate for v21.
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
ONLY = set(sys.argv[sys.argv.index('--only')+1:]) if '--only' in sys.argv else None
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


def paint(name, colors, roughness=.28, metal=0, shards=False):
    """One little strip atlas per finish. Pad bands for mip filtering."""
    rng = Random(name)
    w = 256
    h = 128 if name in ('paper','clay','gold','wood','scales','lacquer') else 64
    image = Image.new('RGB', (w, h * len(colors)))
    finish = Image.new('RGB', image.size)
    ceramic = name in ('clay','gold')
    # Cloudy washes beneath the glaze, long fibres in timber, short scuffs
    # around the weapon grips. The second map stores roughness in green.
    fields = {
        'wood': [(3,3,11),(8,5,8),(20,12,4),(48,24,2)],
        'lacquer': [(3,11,18),(6,29,10),(16,110,6)],
        'enamel': [(4,6,11),(20,16,7)],
        'paper': [(5,7,6),(47,36,4),(70,120,2)],
        'scales': [(7,5,9),(23,19,4)],
    }
    scales = ([(7,5,11),(21,9,9),(56,25,6),(130,76,5)] if ceramic
              else fields.get(name, [(7,6,9),(30,19,5)]))
    if name == 'clay':
        scales = [(6,4,15),(16,10,11),(42,26,7),(110,64,4)]
    elif shards:
        scales = [(6,5,5),(16,10,4),(42,24,2)]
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
                if name == 'clay' or shards:
                    # Fine stoneware mineral speckles under a continuous glaze
                    # on clay; clean luminous lacquer mottling on gold shards.
                    if name == 'clay':
                        gloss_loss = .30*gloss_loss
                        if i in (0, 1, 4):
                            if rng.random() < .024:
                                noise -= rng.uniform(9, 20)
                            elif rng.random() < .012:
                                noise += rng.uniform(7, 14)
                        if i == 5:
                            gloss_loss += 65
                            noise += rng.uniform(-7, 7)
                        elif i == 4:
                            gloss_loss += 18
                    else:
                        tint = (1, .94, .42)
                        noise *= .30
                        gloss_loss = .25*gloss_loss
                        if i == 5:
                            gloss_loss += 18
                elif ceramic:
                    tint = (1,.97,.93) if name == 'clay' else (1,.86,.38)
                    # Sparse pits, oxide flecks and chalky broken edges.
                    if rng.random() < .009:
                        noise -= rng.uniform(14,47)
                        gloss_loss += 44
                    if name == 'gold':
                        oxide = max(0,-stain-7)
                        noise -= oxide*.87
                        gloss_loss += oxide*2
                    if i == 5:
                        noise += rng.uniform(-16,16)
                        gloss_loss += 88
                    elif i == 4:
                        gloss_loss += 28
                    elif i == 1:
                        gloss_loss -= 14
                elif name == 'paper':
                    edge = max(abs(x/w-.5)*2,abs(y/h-.5)*3)
                    noise -= 9*max(0,(edge-.74)/.26)**2
                elif name == 'wood':
                    if i in (0,3):
                        # Broad warm mottled wood with soft organic fibre; no pinstripes.
                        t = x + 11*sin(y/46 + x/31) + 3*cos(y/17)
                        noise += .9*sin(t*.11+stain*.35)
                        # Broad panel UVs use the middle 66% of each band.
                        edge = max(abs(x/w-.5)*2,abs(y/h-.5)*3)
                        noise -= max(0,edge-.62)**2*75
                        if i == 3:
                            # Soft ambient shadow behind the green side handle.
                            gap = y/h-.52+.082*(x/w)**3
                            noise -= (7+13*abs(2*x/w-1))*max(0,1-abs(gap)*6)
                    else:
                        noise *= .42
                    if i == 4:
                        gloss_loss += 36
                    elif i == 2:
                        gloss_loss = -105 + .25*gloss_loss
                elif name in ('blade','steel'):
                    noise = .55*noise + 3*sin(1.65*y)
                    gloss_loss *= .73
                elif name == 'scales':
                    # Staggered half-moon impressions on the cast flanks.
                    if i == 0:
                        across = tau*x/w
                        impressed = cos(tau*y/5+1.5*cos(across*24))
                        noise += 11*sin(across) + 4*impressed
                        gloss_loss += 12*impressed
                elif name in ('lacquer','enamel'):
                    if i and name == 'lacquer':
                        # Fibrous woven strands along the wrapped off-white cord ends.
                        noise = .55*noise + 6*sin(1.85*y+.5*cos(tau*x/w))
                        gloss_loss = 92 + grain
                    elif i:
                        noise = .68*noise + 3.5*sin(1.72*y)
                        gloss_loss += 8*sin(2.7*y)-25
                    else:
                        grip = max(0,1-abs(y/h-.5)*6)
                        noise -= grip*(14+6*sin(y*2.4+.35*cos(tau*x/w)))
                        gloss_loss += 33*grip
                        # A dull rubbed band and small nicks where the shaft
                        # meets each sleeve. The strip samples v=.17 to .83.
                        rim = max(0,1-abs(abs(y/h-.5)-.33)*27)
                        noise -= rim*(21+12*cos(.12*x))
                        gloss_loss += rim*54
                        if rng.random() < .007:
                            noise += rng.uniform(10,48)
                            gloss_loss += 45
                image.putpixel((x,y+h*i), tuple(round(c+f*noise) for c,f in zip(base,tint)))
                finish.putpixel((x,y+h*i), (255,round(255*roughness+gloss_loss),255))
    if name == 'paper':
        # T 7420, small round ink stamp on the broad side.
        seal = Image.new('L', (256, 256))
        d = ImageDraw.Draw(seal)

        # Variable pressure around the ring and in the two sweeping marks.
        def brush(points, widths):
            for i in range(0,len(points)-2,2):
                a,b,c = points[i:i+3]
                for j in range(48):
                    t = j/48
                    x,y = ((1-t)**2*u + 2*t*(1-t)*v + t*t*w for u,v,w in zip(a,b,c))
                    r = (1-t)*widths[i//2] + t*widths[i//2+1] + rng.uniform(-1,1)
                    d.ellipse((x-r,y-r,x+r,y+r),fill=pressure)

        pressure = 104
        brush([(131,19),(234,15),(240,125),(235,229),(130,238),
               (19,238),(18,135),(11,24),(137,18)], [7,10,7,10,7])
        # Softer dark-brown calligraphy seal: lower wavy stroke runs
        # horizontally on the resting carton, with a bold upper arch mark.
        pressure = 205
        brush([(24,185),(43,141),(69,163),(89,178),(103,166),
               (138,145),(163,148),(178,148),(195,129)], [5,13,7,8,3])
        brush([(49,165),(71,111),(100,145),(115,164),(130,153)], [4,8,3])
        brush([(151,126),(116,117),(113,65),(147,99),(185,76),
               (201,83),(210,128)], [3,13,12,4])
        brush([(116,61),(106,79),(112,104)], [13,4])
        brush([(184,71),(194,72),(201,98)], [7,11])
        d.ellipse((152,102,164,114),fill=pressure)
        # Soft dark-brown ink diffused into warm waxed paperboard (T 7286, 7420).
        seal = seal.filter(ImageFilter.GaussianBlur(5.8))
        seal = seal.rotate(-90).resize((222,94), Image.Resampling.LANCZOS)
        ink = patina(rng,*seal.size,[(12,9,14),(78,43,10)])
        for y in range(seal.height):
            for x in range(seal.width):
                seal.putpixel((x,y),round(seal.getpixel((x,y))*(.96+ink(x,y)/100)))
        image.paste('#5d3d2e',(17,17),seal)
    mat = bpy.data.materials.new(name)
    mat['bands'] = len(colors)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = nodes.get('Principled BSDF')
    bsdf.inputs['Roughness'].default_value = roughness
    bsdf.inputs['Metallic'].default_value = metal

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
    if name != 'paper':
        channels = nodes.new('ShaderNodeSeparateColor')
        link(texture(finish,name+'_finish',True),channels.inputs[0])
        link(channels.outputs[1],bsdf.inputs['Roughness'])
    return mat


class Mesh:
    def __init__(self, mat):
        self.mat = mat
        self.vertices, self.faces, self.data = [], [], []
        self.shade = []
        self.scale = 1.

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
        pivot = pivot*self.scale
        mesh.from_pydata([Vector(p)*self.scale-pivot for p in self.vertices], [], self.faces)
        if name.startswith('Shard'):
            # Smooth along the exposed clay, split normals where it meets
            # either glazed skin. Keep the wall thickness visible in profile.
            boundary = set()
            for face, (band, _, _) in zip(self.faces, self.data):
                if band == 5:
                    boundary.symmetric_difference_update(
                        tuple(sorted(pair)) for pair in zip(face,face[1:]+face[:1]))
            for edge in mesh.edges:
                edge.use_edge_sharp = edge.key in boundary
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
    skip_weapon = '--props-only' in sys.argv and name in ('staff','chain','nunchaku','shuriken')
    if not skip_weapon and (ONLY is None or name in ONLY):
        bpy.ops.export_scene.gltf(filepath=str(OUT/(name+'.glb')), export_format='GLB',
            export_animations=False, export_texcoords=True, export_tangents=False,
            export_vertex_color="ACTIVE", export_yup=True, export_image_format='AUTO')
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete()


# Brush the silver independently of the lacquer. The map's green channel
# carries wear across the collars, including the recessed dark bands.
def silver_for(mat, amount):
    chrome = mat.copy()
    chrome.name = mat.name + ' silver'
    metal = chrome.node_tree.nodes.get('Principled BSDF')
    metal.inputs['Metallic'].default_value = amount
    return {1: chrome, 2: chrome}


# T 4815–4826, T 7675–7679, P 2145–2153. Vivid red lacquer shaft with warm
# beige/off-white wrapped cord ends slightly thicker than the shaft, flush
# junction (no black groove), fine tight spiral wrap, and tucked tips.
shaft = Mesh(paint('lacquer', ['c41826','b8a58a'], .40))
for side in (-1,1):
    for i in range(65):
        t = i/64
        points = []
        shades = []
        # Gentle raised collar at inner start, subtly tapered cylindrical wrap,
        # soft tucked swell near the outer tip (P 2152).
        collar = .0022*max(0, 1 - ((t-.045)/.065)**2)
        end_swell = .0014*max(0, 1 - ((t-.91)/.09)**2)
        base_r = .0442 if i == 0 else .0455 - .0048*t + collar + end_swell
        for j in range(48):
            a = side*tau*j/48
            phase = tau*14*t - a + .14*sin(15*t+a)
            relief = min(1, i/2.5, (64-i)/2.5)*(.5-.5*cos(phase))
            r = base_r + .0015*relief
            points.append((side*(1.055+.295*t),r*cos(a),r*sin(a)))
            shades.append(1.0 if i == 0 else .935 + .065*relief)
        row = shaft.row(points)
        for k, s in zip(row, shades):
            shaft.shade[k] = s
        if i:
            shaft.strip(prev,row,1,v=((i-1)/64,t))
        else:
            if side == -1:
                left = row[:1] + row[:0:-1]
            else:
                shaft.strip(left,row)
        prev = row
    for x,r,s in [(1.354,.039,.96),(1.358,.032,.91),(1.36,.021,.86)]:
        row = shaft.row(((side*x,r*cos(side*tau*j/48),r*sin(side*tau*j/48)) for j in range(48)), s)
        shaft.strip(prev,row,1)
        prev = row
    shaft.face(prev,1)
shaft.finish('Staff')
export('staff')

# P 2130. Recess the swivel into each grip, keeping the physics pins
# at +/- .15 on the chain and +.295 on the handle.
handle = Mesh(paint('enamel', ['306dab', 'd3e4ea', '526373'], .32))
handle.rod((-.295, 0, 0), (.280, 0, 0), [
    (0, .034, 1), (.005, .040, 1), (.012, .042, 1), (.184, .042, 1),
    (.189, .043, 2), (.793, .042, 0), (.798, .043, 1),
    (.811, .043, 1), (.820, .040, 1), (.827, .037, 2), (.953, .036, 1),
    (.964, .034, 1), (.974, .027, 1), (.978, .019, 2), (1, .017, 1)],48)
handle.loop([(.291+.016*cos(a*pi/12),.016*sin(a*pi/12),0)
             for a in range(24)],.0055,(0,0,1),1,12)
handle.finish('Handle', finishes=silver_for(handle.mat,.83))
export('nunchaku')

# Three straight-sided links. The middle link is nearly edge-on in P
# 2130. Alternate their planes and leave slack between the two swivels.
links = Mesh(paint('steel', ['dcebf4'], .21, .82))
for i in range(3):
    path = []
    turn = .24 + i*pi/2
    for k in range(32):
        a = tau*(k+.5)/32
        x = .096*(i-1) + .0185*cos(a) + (.040 if cos(a)>0 else -.040)
        w = .0185*sin(a)
        path.append((x, w*sin(turn), w*cos(turn)))
    links.loop(path, .0062, (0,cos(turn),-sin(turn)), 0, 12)
for v in links.vertices:
    v.z += .022*cos(pi*v.x/.30)
links.finish('Chain')
export('chain')

# M 19023–24. Broad curved roots run into a short clipped point. Continuous
# bevel loops allow a soft highlight along the ground edge of each blade.
star = Mesh(paint('blade', ['afa993','c7bfa9','5f594d'], .45, .53))
outline = [(.154,.022),(.149,.014),(.124,-.011),(.098,-.024),
           (.071,-.031),(.052,-.036),(.044,-.042),(.040,-.053),
           (.041,-.076),(.043,-.100),(.039,-.127),(.029,-.150)]
rings = []
for y, scale, bore, band in [
        (-.009,0,.015,2),(-.013,0,.018,1),(-.016,0,.023,1),
        (-.016,0,.029,0),(-.015,.71,0,0),(-.014,.77,0,0),
        (-.011,.83,0,1),(-.004,.98,0,1),(-.002,1,0,1),
        (.002,1,0,2),(.004,.98,0,1),(.011,.83,0,1),
        (.014,.77,0,1),(.015,.71,0,0),(.016,0,.029,0),
        (.016,0,.023,0),(.013,0,.018,1),(.009,0,.015,1)]:
    points = []
    for j in range(4):
        a = -pi*j/2
        for k,(x,z) in enumerate(outline):
            angle = a+.14-pi*k/24
            points.append((bore*cos(angle)+scale*(x*cos(a)-z*sin(a)), y,
                           bore*sin(angle)+scale*(x*sin(a)+z*cos(a))))
    row = star.row(points)
    if rings:
        star.strip(rings[-1],row,band)
    rings.append(row)
star.strip(rings[-1],rings[0],2)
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
    (.153,.192,2,.68, .120,.160), (.149,.208,2,.71, .098,.171),
    (.156,.216,2,.74, .095,.185), (.182,.222,2,.76, .101,.200),
    (.207,.234,1,.92, .112,.217), (.222,.244,1,.97, .134,.233),
    (.226,.253,1,1, .160,.244), (.225,.261,1,1, .190,.253),
    (.220,.264,1,1, .210,.262)]

# T 3789–3802, T 3958. Short dark foot, plump spherical belly, pinched neck
# under a wider, flatter, thin-edged saucer lip. No painted neck band — depth
# and soft vertex AO create the under-lip shadow.
clay_profile = [
    (.085,-.261,2,.70, .085,-.242), (.136,-.260,2,.70, .130,-.241),
    (.145,-.254,2,.77, .139,-.238), (.148,-.236,2,.81, .144,-.229),
    (.164,-.224,0,.88, .157,-.217), (.202,-.204,0,.93, .193,-.197),
    (.235,-.180,0,.97, .225,-.173), (.261,-.148,0,1, .251,-.142),
    (.279,-.110,0,1, .269,-.105), (.290,-.062,0,1, .280,-.059),
    (.294,-.006,0,1, .284,-.006), (.290,.052,0,1, .280,.050),
    (.275,.106,0,1, .266,.101), (.248,.146,0,1, .239,.138),
    (.212,.170,0,1, .204,.159), (.168,.183,0,.93, .161,.171),
    (.136,.192,0,.84, .125,.181), (.121,.206,0,.76, .110,.196),
    (.121,.224,0,.77, .109,.212), (.140,.238,0,.84, .114,.228),
    (.176,.246,1,.92, .126,.242), (.200,.252,1,.97, .148,.250),
    (.213,.258,1,1, .174,.258), (.215,.264,1,1, .196,.264),
    (.209,.268,1,1, .203,.267)]


def ear(body, side, gold):
    # T 3790, T 3794, T 3799–3814: clay pot has two slender, close-hugging
    # curved side loops that read as a thin dark-shaded arc on Shard5.
    if gold:
        # P 1951, Glade 22: sculpted rounded downward-drooping ear loops
        # (~7-10% of body diameter), tucked close to shoulder without a sharp elbow.
        path = [(.210,.150,.030),(.245,.142,.026),(.274,.125,.023),
                (.302,.097,.021),(.327,.062,.020),(.345,.023,.019),
                (.352,-.014,.019),(.346,-.050,.019),(.329,-.082,.020),
                (.305,-.106,.021),(.278,-.116,.022),(.256,-.115,.023)]
    else:
        path = [(.210,.150,.013),(.238,.150,.011),(.258,.141,.0095),
                (.285,.116,.0085),(.315,.084,.008),(.336,.053,.0078),
                (.346,.028,.0078),(.349,.005,.0078),(.345,-.018,.0078),
                (.333,-.043,.008),(.316,-.066,.0085),(.298,-.082,.0095),
                (.278,-.088,.011),(.262,-.085,.0125)]
    for j,(x,z,r) in enumerate(path):
        x0,z0,_ = path[max(0,j-1)]
        x1,z1,_ = path[min(len(path)-1,j+1)]
        normal = Vector((z0-z1,0,side*(x1-x0))).normalized()
        centre = Vector((side*x,.002*sin(.32*j+side),z))
        shade = min(1,.68+.14*min(j,len(path)-1-j))
        if gold:
            shade *= max(.46,1+z*5)
        else:
            shade *= .58+.22*cos(j*.42)
        row = body.row((centre + r*(.88*cos(k*pi/8)*normal +
                        Vector((0,-sin(k*pi/8),0))) for k in range(16)),
                       shade)
        if j:
            body.strip(prev,row,0,v=((j-1)/(len(path)-1),j/(len(path)-1)))
        else:
            body.face(row[::-1],2)
        prev = row
    body.face(prev,2)


def fracture(count, gold):
    # Broad gently undulating ceramic breaks without exaggerated zigzags.
    if gold:
        knots = [(0,-.45),(6,-.35),(11,.15),(17,.58),(22,-.32),
                 (30,-.18),(38,.42),(46,-.48),(50,.28),(55,1.35),
                 (60,.28),(62,-.28),(count,-.45)]
    else:
        knots = [(0,-.58),(5,-.46),(8,-.30),(15,.36),(19,.82),
                 (24,.68),(31,-.56),(37,-.22),(42,-.52),
                 (47,-.34),(50,-.40),(56,.78),(59,.64),(count,-.58)]
    rng = Random('glaze' if gold else 'clay')
    cuts = []
    for (j,a),(k,b) in zip(knots,knots[1:]):
        cuts.extend(a+(b-a)*(x-j)/(k-j)+rng.uniform(-.022,.022) for x in range(j,k))
    return cuts if gold else [cuts[-j]*.90 for j in range(count)]


POT_SCALE = .78
GOLD_POT_SCALE = .88


def pot(mat, broken, finishes=None, *, gold=False):
    count = 64
    shape = profile if gold else clay_profile
    cuts = fracture(count, gold)
    base = (0,22,46,64) if gold else (0,22,42,64)
    shoulders = (7,28,52,71) if gold else (9,27,54,73)
    split_row = 10 if gold else 9
    for part in range(6 if broken else 1):
        body = Mesh(mat)
        # Review 78 & 89: match console pot-to-torso scale in Glade 17/22 and T 3958.
        # Clay stays ~0.78 and gold ~0.88 (~1.13x fuller than clay).
        body.scale = GOLD_POT_SCALE if gold else POT_SCALE
        top = part >= 3
        limits = shoulders if top else base
        start, end = limits[part%3:part%3+2] if broken else (0,count-1)
        # T 3801–3814: on the upper handle shard (Shard5), the flared saucer
        # lip snaps off cleanly at the neck pinch, leaving a round shoulder +
        # slender curved handle (no protruding rim spout).
        max_row = 18 if (broken and not gold and part == 5) else len(shape)-1
        outer, inner = [], []
        for i,(_,_,band,light,_,_) in enumerate(shape):
            if broken and ((top and (i < split_row or i > max_row)) or (not top and i > split_row)):
                continue
            shell, lining, uv, inside_uv = [], [], [], []
            for j in range(start,end+1):
                a = tau*j/count
                r,z,_,_,ri,zi = shape[i]
                if broken:
                    # Slide sections along the profile instead of denting the
                    # surface. Shared angular samples coincide at split_row.
                    offset = cuts[j%count]*max(0,1-abs(i-split_row)/4)
                    if offset:
                        lower = max(0, min(len(shape)-2, int(i+offset)))
                        t = i+offset-lower
                        r,z,_,_,ri,zi = [p+(q-p)*t for p,q in zip(shape[lower],shape[lower+1])]
                    if top:
                        # Converging cracks split the saucer into unequal
                        # arcs. Keep both handle pads on the same fragment.
                        shift = .38*cos(a-1.6) if gold else -.48*sin(a+.38)
                        a += shift*min(1,(i-split_row)/11)
                        a += .055*sin((i-split_row)*.72)*cos(2*a)
                    else:
                        a += .07*sin((split_row-i)*.60)*cos(a+.8)
                # Both skins follow the same hand-thrown distortions.
                rim = max(0,(i-15)/9)
                dent = .0025*sin(3*a+.4) + .0014*cos(5*a)+.0009*sin(13*a)
                warp = (1-rim)*(.0035*sin(3*a+.4+z*3)+.0019*cos(7*a+z*9)) + rim*dent
                if gold:
                    warp += .0009*cos(19*a+53*z)*sin(11*a-46*z)
                dz = rim*dent
                radius = r + warp*min(1,r/.14)
                # Round the inner floor into the belly and vary wall gauge.
                if i < 8:
                    zi += (.002,.005,.007,.008,.008,.007,.005,.004)[i]
                if broken and gold:
                    # Thin clean gold shard walls (S 79969–73).
                    ri = max(ri, radius - .009)
                    gauge = .001
                else:
                    gauge = .006 if gold else .0008
                ri += warp*.64 - (gauge+.30*dent)*min(1,i/6,(24-i)/7)
                shell.append((radius*cos(a),radius*sin(a),z+dz))
                lining.append((ri*cos(a),ri*sin(a),zi+dz))
                uv.append((a/tau, (z+dz+.26)/.54))
                inside_uv.append((a/tau, (i-15)/9 if i>=15 else (zi+.24)/.41))
            if gold and 14 <= i <= 18:
                light *= (.86,.75,.60,.65,.84)[i-14]
            elif not gold and 15 <= i <= 20:
                light *= (.88,.62,.38,.31,.42,.78)[i-15]
            if broken and gold:
                light = min(1.0, max(.90, light))
            outer.append(body.row(shell,light))
            visibility = (.92+.08*min(1,i/8)) if (broken and gold) else (.78+.14*min(1,i/8)) if broken else .085
            if i >= 15:
                visibility = (.15,.18,.22,.26,.40,.59,.77,.94,1,1)[i-15]
                if broken:
                    visibility = max(.74,visibility)
            inner.append(body.row(lining,visibility))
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
            body.strip(inner[0],outer[0],5,wrap=False)
        else:
            # Planar floors meet along an offset Y crack. Each wall ends
            # on a level arc, with no radial fan running up the bowl.
            bottom, floor = outer[0][:], inner[0][:]
            if broken:
                bends = [(.060,.016),(-.035,.053),(-.024,-.047)]
                path = [bends[(part+1)%3],(.011,-.021),bends[part]]
                bottom += body.row([(x,y,shape[0][1]) for x,y in path],.92 if gold else .76)
                floor += body.row([(x,y,shape[0][5]+.002) for x,y in path],.92 if gold else .86)
                body.strip(bottom[-4:]+bottom[:1], floor[-4:]+floor[:1],
                           5,wrap=False,smooth=False)
            body.face(bottom[::-1],0 if (broken and gold) else 2)
            body.face(floor,4)
        body.strip(outer[-1],inner[-1],5 if (broken and max_row < len(shape)-1) else (1 if top or not broken else 5),not broken)
        if broken:
            for j in (0,-1):
                outside = [row[j] for row in outer]
                inside = [row[j] for row in inner]
                a, b = (inside, outside) if j else (outside, inside)
                body.strip(a, b, 5, wrap=False)
        if not broken or part == 5:
            ear(body,1,gold)
        if not broken or part == 4:
            ear(body,-1,gold)
        body.finish('Shard'+str(part) if broken else 'Pot',broken,finishes)


# T 3788–3795, Glade 17/25, Review 89: lighter dusty stone-taupe stoneware
# so the pot separates cleanly from the dark Glade tree trunk while keeping a
# mid-taupe saucer lip (no chalk-white rim) and crisp glossy belly glint.
for name, colors in [('clay', ['9e9081','b5a797','483c32','706153','c3b5a3','d1c5b3']),
                     ('gold', ['d0a830','e4c04a','a37c24','bd8820','ebc551','f3dc86'])]:
    gold = name == 'gold'
    glaze = paint(name, colors, .46 if gold else .22, .54 if gold else 0)
    # Light returned by the surrounding brass is only present in the
    # intact pot. Exposed interiors and cut edges are rough and unpolished.
    finishes = {}
    if name == 'gold':
        bowl = glaze.copy()
        bowl.name = 'Brass interior'
        shader = bowl.node_tree.nodes.get('Principled BSDF')
        shader.inputs['Emission Strength'].default_value = 1
        shader.inputs['Emission Color'].default_value = (.027,.013,.006,1)
        finishes[4] = bowl
    pot(glaze, False, finishes, gold=gold)
    export(name+'_pot')
    # Keep the intact gold export independent. S 79965–80 shows clean glossy
    # bright canary/yellow-gold inside and out, with thin pale-gold edges.
    for node in glaze.node_tree.nodes:
        if node.type == 'TEX_IMAGE':
            node.image.name = 'intact_' + node.image.name
    if gold:
        glaze = paint(name, ['f0cf4c','f8de70','cfa22c','dcb33c','fae16a','f2dc80'],
                      .30,.20,shards=True)
    else:
        # T 3810–3815: curved shards match the lighter stone-taupe exterior
        # and rim with pale dusty unglazed interior & break edges.
        glaze = paint(name, ['988a7b','b0a292','483c32','706153','d8ccbe','e4dacb'], .22)
    biscuit = glaze.copy()
    biscuit.name = name + ' unglazed break'
    biscuit.node_tree.nodes.get('Principled BSDF').inputs['Metallic'].default_value = .10 if gold else 0
    pot(glaze, True, {5: biscuit}, gold=gold)
    export(name+'_shards')


# UI 14, W1. The cheek is fullest just in front of the gill slit.
# Each cross section gives x, half-height, centre height and half-depth.
fish = Mesh(paint('scales', ['39662d','24441b','101c10','8a8541'], .38))
sections = [
    (-.364,.026,.004,.014),(-.344,.035,.005,.024),(-.305,.038,.004,.030),
    (-.245,.059,.004,.042),(-.187,.083,.004,.056),(-.116,.104,.002,.073),
    (-.051,.119,.000,.086),(.018,.126,-.003,.091),(.081,.127,-.003,.094),
    (.137,.118,-.004,.090),(.169,.112,-.004,.085),(.184,.109,-.005,.083),
    (.194,.106,-.005,.077),(.203,.107,-.005,.082),(.215,.107,-.006,.087),
    (.234,.105,-.007,.087),(.268,.098,-.008,.081),(.308,.084,-.009,.073),
    (.348,.071,-.010,.063),(.390,.056,-.012,.053),(.428,.044,-.014,.041),
    (.450,.035,-.013,.031),(.458,.024,-.013,.022),(.461,.012,-.014,.010)]
rows = []
for i,(x,r,z,depth) in enumerate(sections):
    points = []
    light = []
    for j in range(48):
        a = tau*j/48
        h = sin(a)
        # Sweep the operculum around the cheek. The two lips turn in
        # towards each other along the last third of the lower jaw.
        cover = max(0,1-abs(x-.194)/.17)
        jaw = max(0,(x-.304)/.157)
        slit = max(0,1-abs(h+.13)*6)*jaw
        rib = cos(117*x+2*h)*max(0,1-abs(x)/.215)
        points.append((x+.075*cover*(h*h+.26*h)-.031*slit**2,
                       (depth+.0016*rib-.018*slit)*cos(a),
                       z+r*h+.0024*rib*max(0,h)**3+.005*jaw*jaw*h))
        light.append((.72 if i == 12 else 1)*(1-.78*slit)*(1-.28*max(0,h)))
    row = fish.row(points)
    for k,value in zip(row,light):
        fish.shade[k] = value
    if rows:
        fish.strip(rows[-1],row,v=((sections[i-1][0]+.364)/.825,(x+.364)/.825))
    rows.append(row)
fish.face(rows[0][::-1],1)
fish.face(rows[-1],0)

# Pinch the fan into the tail wrist. The shallow V and two rounded lobes
# are in the trailing edge itself, with ribs radiating out from the root.
for i,(t,height,thickness) in enumerate([(0,.096,.004),(.08,.102,.010),
        (.22,.098,.016),(.54,.074,.019),(.82,.046,.021),(1,.027,.017)]):
    fan = []
    for k in range(64):
        a = k*pi/32
        h = sin(a)
        notch = .039*(1-abs(h))**2+.012*h**12
        x = -.483+.156*t+notch*(1-t)
        y = thickness*cos(a)*(1+.16*cos(26*h)*(1-t))
        fan.append((x,y,.005+h*height))
    row = fish.row(fan,.73+.27*t)
    if i:
        fish.strip(prev,row,1,v=(last,t))
    else:
        fish.face(row[::-1],1)
    prev,last = row,t
fish.face(row,1)


def fin(stations):
    # Lenticular sections, swept back and pinched into a trailing edge.
    prev = None
    for i,(x,y,z,wide,high) in enumerate(stations):
        row = fish.row((x,y+wide*cos(k*pi/8),z+high*sin(k*pi/8)) for k in range(16))
        if prev is None:
            fish.face(row[::-1],1)
        else:
            fish.strip(prev,row,1,v=((i-1)/len(stations),i/len(stations)))
        prev = row
    fish.face(prev,1)


for side in (-1,1):
    fish.rod((.327,side*.044,.022),(.333,side*.077,.032),
             [(0,.026,0),(.57,.024,0),(.76,.021,1),(.83,.016,3),
              (.90,.012,2),(1,.008,2)],24)
    fin([(-.26,side*.083,-.068,.002,.003),(-.227,side*.085,-.079,.007,.021),
         (-.202,side*.082,-.081,.011,.027),(-.15,side*.067,-.066,.012,.031),
         (-.109,side*.057,-.045,.009,.022),(-.091,side*.045,-.039,.007,.009)])
    fin([(.047,side*.108,-.065,.002,.004),(.078,side*.104,-.060,.007,.017),
         (.119,side*.099,-.043,.010,.024),(.160,side*.082,-.026,.012,.021),
         (.175,side*.066,-.019,.007,.011)])
fin([(-.232,0,.092,.003,.005),(-.204,0,.1,.011,.030),
     (-.176,0,.098,.018,.038),(-.151,0,.106,.017,.026),
     (-.125,0,.108,.016,.030),(-.082,0,.110,.018,.020),(-.03,0,.112,.009,.009)])
fish.finish('Fish')
export('fish')


def corners(extent, radius):
    """A square with three segments on each quarter round."""
    for i,(sx,sy) in enumerate([(1,-1),(1,1),(-1,1),(-1,-1)]):
        for j in range(4):
            a = (i-1)*pi/2 + pi*j/6
            yield (sx*(extent-radius)+radius*cos(a), sy*(extent-radius)+radius*sin(a))


# T 7392–7424. The carton rests on its side. A turned-over bottom seam
# gives the narrow, soft shaded stripe to the right of the stamp in T 7420.
box = Mesh(paint('paper', ['f5dfd2','f3e2d6','e8d5c9','be9f93'], .74))
for i,(r,z,light) in enumerate([
        (.116,-.151,.91),(.127,-.149,.95),(.130,-.144,.99),
        (.130,-.140,.98),(.130,-.136,.92),(.132,-.124,.89),
        (.134,-.120,1.0),(.165,.117,1),(.166,.126,.99),(.166,.130,.98),
        (.161,.130,.95),(.160,.127,.88),(.155,.091,.72),
        (.142,-.023,.50),(.126,-.132,.38)]):
    row = box.row([(x,y,z) for x,y in corners(r,.015)],light)
    if i == 0:
        box.face(row[::-1],1)
    elif i == 7:
        for j in range(len(row)):
            k = (j+1)%len(row)
            printed = j in (7,15)
            # Project the stamp at constant width across the tapered panel.
            uv = [(.100,0),(.900,0),(1,1),(0,1)] if printed else None
            box.face([prev[j],prev[k],row[k],row[j]],0 if printed else 1,j%4 != 3,coords=uv)
    else:
        box.strip(prev,row,2 if i>=11 else 3 if i==5 else 1,smooth=i not in (9,10))
    prev = row
box.face(prev,2)


def fold(origin, across, reach, tip, curl, skew=0, tab=False):
    # Bend the card around the score, bow it across its width and clip
    # both corners on a radius. The front tongue has a short locking slit.
    a,b = Vector(across), Vector(reach)
    normal = a.cross(b).normalized()
    steps = (0,.035,.09,.16,.28,.46,.64,.78,.86,.92,.96,.987,1)
    for i,t in enumerate(steps):
        span = .154+(.014*sin(t*pi))+(tip-.154)*t
        span -= .023*(max(0,t-.83)/.17)**2
        edge = []
        for j in range(33):
            u = j/16-1
            bend = curl*(.65*sin(t*pi)+(.9*u*u+.14*u)*t)
            v = t*(1-.126*u*u+.04*u)
            if tab:
                v -= .14*max(0,1-8*abs(u-.375))*max(0,(t-.65)/.35)
            edge.append(Vector(origin)+a*(span*u+skew*t)+b*v+normal*bend)
        thick = normal*.0017
        # The paper is two sided. Keep the normal split at the cut edge.
        row = box.row([p+thick for p in edge]+[p-thick for p in reversed(edge)],
                      .975+.025*min(1,t*2.3))
        if not i:
            box.face(row[::-1],2)
        else:
            for k in range(len(row)):
                m = (k+1)%len(row)
                cut = k in (32,65)
                box.face([prev[k],prev[m],row[m],row[k]],2 if cut else 1,
                         not cut,(k/66,(k+1)/66),(steps[i-1],t))
        prev = row
    box.face(row,2)


fold((-.162,0,.127),(0,1,0),(-.062,0,.132),.116,-.002,-.006)
# T 7393, 7412, 7420: the raised top flap is a broad-based pointed gable.
fold((.162,0,.127),(0,1,0),(.150,0,.104),.058,-.002,.010)
fold((0,.162,.126),(1,0,0),(0,-.035,.122),.080,.005,.010)
fold((0,-.162,.126),(1,0,0),(0,.026,.168),.114,.003,-.016,True)
box.finish('Noodles')
export('noodles')


# P 1905–1922, 5bf 14343–14427. Warm reddish-mahogany rounded wood box,
# puffy bright off-white cloth tight along the top-left ridge, and glossy
# emerald-green top band + plump bowed side handle.
wood = paint('wood', ['4b2c1d','331c12','2b6a21','422619','dcd7ce'], .68)


def band_path(panel, path, axis, offset, width, depth, band):
    # Sweep a flattened, plump round-edged strap along the Y/depth plane.
    points = list(map(Vector, path))
    for i,point in enumerate(points):
        tangent = (points[min(i+1,len(points)-1)]-points[max(i-1,0)]).normalized()
        normal = Vector((-tangent.y,tangent.x))
        ring = []
        for j in range(16):
            a = j*pi/8
            u = width*sin(a)*(1+.04*sin(15*point.x)+.03*cos(22*point.x))
            y,d = point + normal*depth*cos(a)*(1+.06*sin(19*point.x)+.05*cos(6*a))
            if axis == 2:
                rise = .046*y+.003*sin(13*y)+.032*max(0,(point.x+.03)/.43)**3-.006*cos(7*y)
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
    # Clean, tight off-white cloth folded snugly along the top-left ridge
    # with a short tuck down the upper-left corner (P 1905, P 1915).
    path = [(-.356,.175),(-.357,.205),(-.357,.245),(-.356,.292),(-.354,.326),
            (-.348,.342),(-.332,.351),(-.306,.354),(-.265,.354),(-.212,.354),
            (-.154,.354),(-.096,.354),(-.035,.354),(.030,.354),(.095,.354),
            (.158,.354),(.218,.353),(.276,.351),(.314,.347)]
    for i,(y,z) in enumerate(path):
        t = min(1,max(0,(i-4)/3.5))
        edge = []
        for j in range(25):
            u = j/24
            # P 1912–1919: the white cover reaches across to the green band.
            x = -.350+(.124+.020*t+.008*cos(10*y+z*6))*u+.005*sin(12*y+z*6+u)
            puff = sin(u*pi)
            wave = .014+.010*t+.010*puff+.005*sin(9*u+y*6+z*6)+.003*cos(15*u+z*9)
            wave += .004*t*sin(21*y+11*z+u*4)
            hem = (.026*u+.007*cos(5*u)) * max(0,1-i/3)
            edge.append((x,y-wave*(1-t),z+wave*t+hem))
        back = [(x,y+.016*(1-t),z-.016*t) for x,y,z in reversed(edge)]
        row = panel.row(edge+back,.88+.12*t)
        if i:
            panel.strip(prev,row,4,v=((i-1)/len(path),i/len(path)))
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

        prev = square(.302,.302,.022,.64)
        panel.face(prev[::-1],1)
        for d,r,radius,band,shade in [(.330,.334,.026,0,.80),(.342,.332,.030,0,.90),
                                       (.348,.323,.032,0,.96),(.350,.312,.034,0,1)]:
            face = square(d,r,radius,shade)
            panel.strip(prev,face,band)
            prev = face
        # Preserve a single uninterrupted UV island over the broad face.
        grain = [(.5+x/.624,.5+y/.624) for x,y in corners(.312,.034)]
        panel.face(prev,3 if axis == 2 and side == 1 else 0,
                   coords=[(v,u) for u,v in grain] if axis == 1 else grain)
        if axis == 2 and side == 1:
            band_path(panel,[(-.315,.316),(-.304,.354),(-.280,.382),(-.228,.404),
                             (-.100,.438),(.085,.458),(.236,.458),(.314,.448),
                             (.358,.432),(.384,.406),(.394,.362),(.382,.306),
                             (.360,.284),(.326,.268)],axis,.010,.056,.024,2)
        if axis == 0 and side == 1:
            band_path(panel,[(-.336,.324),(-.312,.352),(-.246,.362),(0,.368),
                             (.286,.360),(.322,.350),(.336,.324)],axis,-.148,.068,.015,2)
            drape(panel)
        panel.vertices = [(px, py, pz*.96) for px, py, pz in panel.vertices]
        panel.finish('Panel'+str(axis)+('A' if side>0 else 'B'),True)
export('crate')
