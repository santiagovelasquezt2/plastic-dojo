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
    h = 128 if name in ('paper','clay','gold','wood','scales','lacquer') else 64
    image = Image.new('RGB', (w, h * len(colors)))
    finish = Image.new('RGB', image.size)
    ceramic = name in ('clay','gold')
    # Cloudy washes beneath the glaze, long fibres in timber, short scuffs
    # around the weapon grips. The second map stores roughness in green.
    fields = {
        'wood': [(5,5,8),(18,5,5),(52,10,4)],
        'lacquer': [(3,11,18),(6,29,10),(16,110,6)],
        'enamel': [(4,6,11),(20,16,7)],
        'paper': [(5,7,6),(47,36,4),(70,120,2)],
        'scales': [(7,5,9),(23,19,4)],
    }
    scales = ([(7,5,11),(21,9,9),(56,25,6),(130,76,5)] if ceramic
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
                    noise -= 34*max(0,(edge-.72)/.28)**2
                elif name == 'wood':
                    if i in (0,3):
                        t = x + 4*sin(y/22 + x/29)
                        noise += 2.3*sin(t*.23+stain*.18) + 1.2*cos(t*.49)
                        # Broad panel UVs use the middle 66% of each band.
                        edge = max(abs(x/w-.5)*2,abs(y/h-.5)*3)
                        noise -= max(0,edge-.68)**2*169
                        if i == 3:
                            # Ambient shadow where the strap returns into
                            # the side. Fade it towards the middle of the bow.
                            gap = y/h-.52+.082*(x/w)**3
                            noise -= (8+15*abs(2*x/w-1))*max(0,1-abs(gap)*6)
                    else:
                        noise *= .50
                    if i == 4:
                        gloss_loss += 49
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
                    if i:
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

        pressure = 152
        brush([(131,21),(232,16),(238,125),(234,227),(130,236),
               (21,237),(20,135),(12,26),(137,20)], [4,7,5,7,4])
        pressure = 232
        brush([(40,166),(63,122),(83,142),(99,161),(115,165),
               (150,175),(174,158),(195,150),(215,176)], [2,8,4,6,1])
        brush([(174,135),(126,115),(136,61),(164,96),(202,80),
               (192,100),(203,123)], [1,8,6,2])
        brush([(116,92),(117,120),(139,135)], [1,5])
        brush([(69,142),(90,103),(108,146)], [2,5])
        brush([(141,170),(155,181),(175,169)], [3,1])
        brush([(62,132),(67,115),(79,108)], [1,3])
        d.ellipse((166,106,176,116),fill=pressure)
        # Uneven transfer through waxed stock, with a soft ink edge.
        seal = seal.filter(ImageFilter.GaussianBlur(3.6))
        seal = seal.rotate(-90).resize((208,77), Image.Resampling.LANCZOS)
        ink = patina(rng,208,77,[(12,9,16),(78,43,10)])
        for y in range(77):
            for x in range(208):
                seal.putpixel((x,y),round(seal.getpixel((x,y))*(.97+ink(x,y)/100)))
        image.paste('#632e28',(24,25,232,102),seal)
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
    if '--props-only' not in sys.argv or name not in ('staff','chain','nunchaku','shuriken'):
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


# T 4820. The crimson finish is abraded around the grip and darkens
# where the tapered nickel caps crimp over the ends.
shaft = Mesh(paint('lacquer', ['8a0116', '9a8d7f', '574638'], .50))
shaft.rod((-1.36, 0, 0), (1.36, 0, 0), [
    (0,.031,1),(.001,.036,1),(.003,.039,1),(.098,.045,1),(.102,.046,1),
    (.104,.045,1),(.105,.042,2),(.108,.042,2),(.110,.045,0),
    (.890,.045,0),(.892,.042,0),(.895,.042,2),(.896,.045,2),(.898,.046,1),
    (.902,.045,1),(.997,.039,1),(.999,.036,1),(1,.031,1)],48)
shaft.finish('Staff', finishes=silver_for(shaft.mat,.42))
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

clay_profile = profile[:16] + [
    (.147,.189,2,.58, .123,.165), (.139,.204,2,.54, .110,.181),
    (.143,.218,2,.57, .110,.202), (.158,.228,2,.69, .121,.215),
    (.185,.234,2,.82, .137,.227), (.205,.243,1,.95, .149,.237),
    (.211,.256,1,1, .165,.248), (.210,.268,1,1, .180,.260),
    (.201,.274,1,1, .192,.271)]


def ear(body, side, gold):
    # Broad pads at the shoulder narrow into a sloping handle. The gold
    # casting has a distinct elbow, the clay lugs are higher and heavier.
    if gold:
        path = [(.208,.151,.033),(.245,.144,.024),(.262,.127,.019),
                (.272,.096,.016),(.304,.060,.014),(.348,.024,.013),
                (.381,-.005,.012),(.390,-.022,.012),(.386,-.038,.012),
                (.367,-.061,.012),(.330,-.095,.012),(.292,-.117,.015),
                (.272,-.119,.018),(.257,-.118,.020)]
    else:
        path = [(.195,.158,.034),(.221,.161,.031),(.241,.157,.028),
                (.274,.144,.025),(.305,.121,.024),(.33,.092,.023),
                (.349,.058,.022),(.354,.024,.022),(.350,-.005,.022),
                (.336,-.025,.023),(.310,-.040,.025),(.288,-.045,.03),
                (.274,-.042,.030)]
    for j,(x,z,r) in enumerate(path):
        x0,z0,_ = path[max(0,j-1)]
        x1,z1,_ = path[min(len(path)-1,j+1)]
        normal = Vector((z0-z1,0,side*(x1-x0))).normalized()
        centre = Vector((side*x,.002*sin(.32*j+side),z))
        shade = min(1,.68+.14*min(j,len(path)-1-j))
        if gold:
            shade *= max(.46,1+z*5)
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
    # Broad sloping breaks with occasional chips. Offsets are measured in
    # profile rows, so both banks follow the same curve around the belly.
    knots = [(0,-.78),(5,-.65),(7,-.33),(8,-.48),(15,.49),(19,1.23),
             (23,.95),(25,1.26),(31,-.79),(36,-.43),(37,-.24),(42,-.74),
             (46,-.47),(50,-.59),(56,1.16),(57,.86),(59,.97),(count,-.78)]
    rng = Random('glaze' if gold else 'clay')
    cuts = []
    for (j,a),(k,b) in zip(knots,knots[1:]):
        cuts.extend(a+(b-a)*(x-j)/(k-j)+rng.uniform(-.043,.043) for x in range(j,k))
    return cuts if gold else [cuts[-j]*1.42 for j in range(count)]


def pot(mat, broken, finishes=None):
    count = 64
    gold = mat.name == 'gold'
    shape = profile if gold else clay_profile
    cuts = fracture(count, gold)
    base = (1,20,46,65) if gold else (0,24,43,64)
    shoulders = (7,28,52,71) if gold else (9,27,56,73)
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
                        # Converging cracks split the saucer into unequal
                        # arcs. Keep both handle pads on the same fragment.
                        shift = .46*cos(a-1.6) if gold else -.63*sin(a+.38)
                        a += shift*min(1,(i-8)/11)
                        a += .095*sin((i-8)*.76)*cos(2*a)
                    else:
                        a += .12*sin((8-i)*.66)*cos(a+.8)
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
                    zi += (.002,.006,.009,.010,.010,.008,.006,.005)[i]
                ri += warp*.64 - (.006+.38*dent)*min(1,i/6,(24-i)/7)
                shell.append((radius*cos(a),radius*sin(a),z+dz))
                lining.append((ri*cos(a),ri*sin(a),zi+dz))
                uv.append((a/tau, (z+dz+.26)/.54))
                inside_uv.append((a/tau, (i-15)/9 if i>=15 else (zi+.24)/.41))
            if 14 <= i <= 18:
                light *= (.86,.75,.60,.65,.84)[i-14]
            outer.append(body.row(shell,light))
            visibility = .61+.28*min(1,i/8) if broken else .085
            if i >= 15:
                visibility = (.15,.18,.22,.26,.40,.59,.77,.94,1,1)[i-15]
                if broken:
                    visibility = max(.63,visibility)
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
                bottom += body.row([(x,y,shape[0][1]) for x,y in path],.70)
                floor += body.row([(x,y,shape[0][5]+.002) for x,y in path],.61)
                body.strip(bottom[-4:]+bottom[:1], floor[-4:]+floor[:1],
                           5,wrap=False,smooth=False)
            body.face(bottom[::-1],2)
            body.face(floor,4)
        body.strip(outer[-1],inner[-1],1 if top or not broken else 5,not broken)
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


for name, colors in [('clay', ['847265','a69481','504137','766458','87725e','baa58c']),
                     ('gold', ['b99332','ceaa46','886123','a36c18','d1a444','dbc176'])]:
    glaze = paint(name, colors, .46 if name == 'gold' else .63, .54 if name == 'gold' else 0)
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
    pot(glaze, False, finishes)
    export(name+'_pot')
    biscuit = glaze.copy()
    biscuit.name = name + ' unglazed break'
    biscuit.node_tree.nodes.get('Principled BSDF').inputs['Metallic'].default_value = 0
    pot(glaze, True, {4: biscuit, 5: biscuit})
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
# gives the narrow, shaded stripe to the right of the stamp in T 7420.
box = Mesh(paint('paper', ['e7d0c1','eadacd','d9cab9','827064'], .69))
for i,(r,z,light) in enumerate([
        (.116,-.151,.76),(.127,-.149,.85),(.132,-.144,.94),
        (.132,-.138,.90),(.129,-.134,.56),(.130,-.124,.68),
        (.134,-.120,.97),(.165,.117,1),(.167,.127,.91),(.166,.131,.79),
        (.161,.131,.85),(.160,.127,.74),(.155,.091,.57),
        (.142,-.023,.42),(.126,-.132,.31)]):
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
        box.strip(prev,row,2 if i>=11 else 3 if i==5 else 1,smooth=i not in (5,9,10))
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
            v = t*(1-.179*u*u+.04*u)
            if tab:
                v -= .17*max(0,1-7*abs(u-.3125))*max(0,(t-.65)/.35)
            edge.append(Vector(origin)+a*(span*u+skew*t)+b*v+normal*bend)
        thick = normal*.0017
        # The paper is two sided. Keep the normal split at the cut edge.
        row = box.row([p+thick for p in edge]+[p-thick for p in reversed(edge)],
                      .68+.32*min(1,t*2.3))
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


fold((-.162,0,.127),(0,1,0),(-.085,0,.138),.134,-.023,-.021)
fold((.162,0,.127),(0,1,0),(.145,0,.101),.086,-.015,.031)
fold((0,.162,.126),(1,0,0),(0,-.050,.143),.075,.023,.024)
fold((0,-.162,.126),(1,0,0),(0,.093,.151),.093,.033,-.029,True)
box.finish('Noodles')
export('noodles')


# P 1915, 1922. The strap bows clear of the right face, wraps the far
# corner and turns back into the wood. The top rail carries the pale trim.
wood = paint('wood', ['442a1e','281b14','235321','3b241b','bcb4a2'], .67)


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
                rise = .044*y+.004*sin(13*y)+.036*max(0,(point.x+.03)/.43)**3-.008*cos(7*y)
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
    # Gather the fabric over the corner, relaxing the folds at the hem.
    path = [(-.372,.119),(-.368,.135),(-.359,.177),(-.355,.230),(-.353,.307),
            (-.351,.334),(-.345,.346),(-.332,.353),(-.314,.355),(-.279,.355),
            (-.225,.355),(-.164,.355),(-.110,.355),(-.070,.355),(.005,.355),
            (.052,.355),(.115,.355),(.174,.355),(.228,.355),(.291,.353)]
    for i,(y,z) in enumerate(path):
        t = min(1,max(0,(i-4)/4))
        edge = []
        for j in range(25):
            u = j/24
            x = -.35+(.098+.034*t+.011*cos(12*y+z*6))*u+.008*sin(14*y+z*7+u)
            wave = .018+.008*t+.008*sin(11*u+y*6+z*6)+.004*cos(17*u+z*10)
            wave += .006*t*sin(25*y+13*z+u*4)
            hem = (.060*u+.013*cos(6*u)) * max(0,1-i/3)
            edge.append((x,y-wave*(1-t),z+wave*t+hem))
        back = [(x,y+.011*(1-t),z-.011*t) for x,y,z in reversed(edge)]
        row = panel.row(edge+back,.72+.19*t)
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

        prev = square(.304,.304,.016,.53)
        panel.face(prev[::-1],1)
        for d,r,radius,band,shade in [(.337,.337,.011,1,.67),(.345,.345,.012,1,.80),
                                       (.349,.342,.013,0,.92),(.35,.337,.013,0,1)]:
            face = square(d,r,radius,shade)
            panel.strip(prev,face,band)
            prev = face
        # Preserve a single uninterrupted UV island over the broad face.
        grain = [(.5+x/.674,.5+y/.674) for x,y in corners(.337,.013)]
        panel.face(prev,3 if axis == 2 and side == 1 else 0,
                   coords=[(v,u) for u,v in grain] if axis == 1 else grain)
        if axis == 2 and side == 1:
            band_path(panel,[(-.322,.318),(-.311,.353),(-.289,.379),(-.240,.399),
                             (-.110,.433),(.080,.456),(.236,.457),(.315,.448),
                             (.357,.435),(.386,.410),(.398,.365),(.385,.306),
                             (.363,.285),(.329,.268)],axis,.012,.048,.017,2)
        if axis == 0 and side == 1:
            band_path(panel,[(-.34,.328),(-.315,.353),(-.250,.362),(0,.368),
                             (.290,.36),(.326,.352),(.34,.328)],axis,-.137,.074,.013,2)
            drape(panel)
        panel.finish('Panel'+str(axis)+('A' if side>0 else 'B'),True)
export('crate')
