"""blender -b -t 2 -P game/tools/blender/build_weapons_props.py

Metres, Z up, front -Y. T/P/M are the supplied physics_vfx_audio takes.
All geometry and embedded albedo maps are generated here. No reference I/O.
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
    for i, color in enumerate(colors):
        if name in ('clay','gold','wood'):
            scales = [(9,4,4),(22,9,3),(64,22,2)]
            if name == 'wood':
                scales = [(8,5,7),(44,3,7),(128,5,5),(165,32,4)]
            pigment = patina(rng, w, h, scales)
        for x in range(w):
            grain = rng.uniform(-1, 1)
            for y in range(h):
                noise = rng.uniform(-1.8, 1.8) + grain
                if name == 'wood':
                    # Long, gently wandering fibres in the bevelled panels.
                    t = x + 5*sin(y/22 + x/29)
                    if i == 0:
                        noise += pigment(x,y) + 3*sin(t*.19) + 2*cos(t*.49)
                    elif i == 4:
                        noise += .65*pigment(x,y)
                    else:
                        noise += .36*pigment(x,y)
                if name == 'paper':
                    noise *= .22
                if name == 'scales' and i == 0:
                    u = (x + 5*(y//6)) % 10
                    noise += 4*cos((y + (u-5)**2*.09)*tau/6)
                    noise -= 24*max(0, (y/h-.58)*3)
                if name in ('enamel', 'lacquer', 'steel', 'blade'):
                    noise *= .45
                if name in ('clay', 'gold'):
                    tone = pigment(x,y) + .6*noise
                    base = bytes.fromhex(color)
                    tint = (1,.93,.83) if name == 'clay' else (.86,1,.43)
                    image.putpixel((x,y+h*i), tuple(round(c+f*tone) for c,f in zip(base,tint)))
                    continue
                image.putpixel((x, y+h*i), tuple(round(c+noise) for c in bytes.fromhex(color)))
    if name == 'paper':
        # T 7420, small round ink stamp on the broad side.
        seal = Image.new('RGB', (256, 256), '#' + colors[0])
        d = ImageDraw.Draw(seal)
        red = '#af3927'

        # Variable pressure around the ring and in the two sweeping marks.
        def brush(points, widths):
            for i in range(0,len(points)-2,2):
                a,b,c = points[i:i+3]
                for j in range(48):
                    t = j/48
                    x,y = ((1-t)**2*u + 2*t*(1-t)*v + t*t*w for u,v,w in zip(a,b,c))
                    r = (1-t)*widths[i//2] + t*widths[i//2+1] + rng.uniform(-1,1)
                    d.ellipse((x-r,y-r,x+r,y+r),fill=red)

        brush([(131,19),(237,15),(239,126),(237,226),(134,238),
               (17,236),(17,136),(10,27),(137,18)], [6,11,6,10,6])
        brush([(32,166),(65,116),(84,139),(101,157),(116,164),
               (141,178),(167,157),(189,147),(212,172)], [6,15,8,12,3])
        brush([(181,136),(126,108),(142,58),(159,102),(197,83),
               (199,93),(205,117)], [3,13,10,5])
        brush([(101,129),(117,119),(136,150)], [2,9])
        seal = seal.filter(ImageFilter.GaussianBlur(2.8))
        image.paste(seal.rotate(-90).resize((184, 70), Image.Resampling.LANCZOS), (36, 29))
    mat = bpy.data.materials.new(name)
    mat['bands'] = len(colors)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = nodes.get('Principled BSDF')
    bsdf.inputs['Roughness'].default_value = roughness
    bsdf.inputs['Metallic'].default_value = metal
    tex = nodes.new('ShaderNodeTexImage')
    with TemporaryDirectory() as folder:
        path = Path(folder) / (name + '.png')
        image.save(path)
        tex.image = bpy.data.images.load(str(path))
        tex.image.pack()
    mat.node_tree.links.new(tex.outputs[0], bsdf.inputs['Base Color'])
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


# T 4820. Rounded silver-grey sleeves sit flush with the moulded red shaft.
shaft = Mesh(paint('lacquer', ['eb1229', 'b8c1cb', '969ea8'], .365, .045))
shaft.rod((-1.36, 0, 0), (1.36, 0, 0), [
    (0, .021, 1), (.001, .032, 1), (.004, .042, 1), (.009, .047, 1), (.105, .051, 1),
    (.108, .051, 2), (.110, .050, 0), (.890, .050, 0), (.892, .051, 0),
    (.895, .051, 2), (.991, .047, 1), (.996, .042, 1), (.999, .032, 1), (1, .021, 1)])
shaft.finish('Staff')
export('staff')

# P 2130. Caps taper into the pin. The grip is slightly wider at the butt.
handle = Mesh(paint('enamel', ['50b4fa', 'f0faff', '92abb9'], .29, .04))
chrome = handle.mat.copy()
chrome.name = 'Chrome'
metal = chrome.node_tree.nodes.get('Principled BSDF')
metal.inputs['Roughness'].default_value = .195
metal.inputs['Metallic'].default_value = .68
handle.rod((-.295, 0, 0), (.295, 0, 0), [
    (0, .035, 1), (.004, .042, 1), (.013, .046, 1), (.167, .046, 1),
    (.173, .045, 1), (.177, .044, 2), (.797, .043, 0), (.802, .044, 1),
    (.811, .043, 1), (.820, .040, 1), (.827, .037, 2), (.953, .036, 1),
    (.964, .034, 1), (.974, .027, 1), (.978, .019, 2), (1, .017, 1)])
handle.loop([(.291+.014*cos(a*pi/10),.015*sin(a*pi/10),0)
             for a in range(20)],.007,(0,0,1),1,10)
handle.finish('Handle', finishes={1: chrome, 2: chrome})
export('nunchaku')
links = Mesh(paint('steel', ['eefaff'], .16, .62))
for i in range(3):
    path = []
    for k in range(20):
        a = tau*k/20
        # Racetrack links. The middle link turns through both end eyes.
        x = .091*(i-1) + .021*cos(a) + (.036 if cos(a) > 0 else -.036)
        path.append((x, .021*(i%2)*sin(a), .021*(1-i%2)*sin(a)))
    links.loop(path, .009, (0, 0, 1) if i%2 else (0, 1, 0), 0, 12)
# Keep both socket centres fixed while giving the middle link some slack.
for v in links.vertices:
    v.z += .023*cos(pi*v.x/.30)
links.finish('Chain')
export('chain')

# M 19023–24. Concave shoulder behind each swept tip. The small aperture
# has a separate bevel, so it stays legible when the blade turns.
star = Mesh(paint('blade', ['8b99a4', 'dfebf3', '44505c'], .22, .73))
edge = [(.151,.024), (.115,-.003), (.080,-.016), (.051,-.023),
        (.038,-.030), (.033,-.046), (.038,-.077), (.037,-.115)]
rings = []
for y, scale, bore, band in [(-.010,0,.017,2), (-.014,0,.022,1),
                              (-.014,.70,0,0), (-.012,.78,0,1),
                              (-.001,1,0,1), (.001,1,0,2),
                              (.012,.78,0,1), (.014,.70,0,1),
                              (.014,0,.022,0), (.010,0,.017,1)]:
    points = []
    for j in range(4):
        a = -pi*j/2
        for k, (x,z) in enumerate(edge):
            angle = a+.15-pi*k/16
            points.append((bore*cos(angle)+scale*(x*cos(a)-z*sin(a)), y,
                           bore*sin(angle)+scale*(x*sin(a)+z*cos(a))))
    row = star.row(points)
    if rings:
        star.strip(rings[-1], row, band, smooth=band == 1)
    rings.append(row)
star.strip(rings[-1], rings[0], 2)
star.finish('Shuriken')
export('shuriken')


# T 3794, P 1951. Each cross-section runs from foot to flared mouth.
# Outer radius, height, band, ambient visibility, inner radius and height.
profile = [
    (.102,-.253,2,.70, .102,-.230), (.134,-.253,2,.70, .130,-.229),
    (.149,-.250,2,.76, .145,-.226), (.163,-.243,0,.80, .156,-.221),
    (.176,-.234,0,.83, .166,-.214), (.195,-.221,0,.86, .183,-.201),
    (.222,-.198,0,.91, .209,-.180), (.252,-.165,0,.96, .235,-.151),
    (.275,-.122,0,1, .255,-.112), (.292,-.063,0,1, .271,-.06),
    (.296,-.015,0,1, .274,-.015), (.290,.045,0,1, .268,.041),
    (.273,.097,0,1, .253,.085), (.242,.142,0,1, .224,.125),
    (.205,.170,0,.86, .182,.143), (.171,.182,0,.65, .148,.155),
    (.157,.190,2,.74, .119,.161), (.153,.205,2,.77, .084,.175),
    (.170,.214,2,.81, .081,.190), (.197,.223,2,.87, .090,.202),
    (.215,.234,2,.95, .106,.215), (.222,.247,1,1, .123,.225),
    (.223,.260,1,1, .147,.235), (.215,.271,1,1, .174,.251),
    (.203,.272,1,1, .192,.266)]

# A thinner, slightly darker stoneware saucer with a wider aperture.
clay_profile = profile[:16] + [
    (.153,.190,2,.52, .129,.174), (.148,.209,2,.57, .120,.184),
    (.154,.220,2,.68, .120,.201), (.175,.229,2,.78, .125,.214),
    (.201,.239,2,.87, .139,.225), (.218,.248,1,.95, .156,.234),
    (.222,.256,1,1, .177,.243), (.219,.261,1,1, .197,.253),
    (.213,.262,1,1, .206,.259)]


def rounded(path, passes=2):
    """Cut corners of a closed control polygon while retaining straight spans."""
    points = list(map(Vector, path))
    for _ in range(passes):
        points = [a.lerp(b, t) for a,b in zip(points, points[1:] + points[:1])
                  for t in (.25, .75)]
    return points


def ear(body, side):
    # One convex arch. Both ends disappear into the upper wall.
    path = [(.220,.142),(.262,.134),(.302,.108),(.339,.078),
            (.370,.048),(.386,.015),(.384,-.019),(.368,-.052),
            (.339,-.078),(.302,-.094),(.264,-.097)]
    body.loop([(side*x, 0, z) for x,z in path], .023, (0,1,0), 2, 16, closed=False)


def fracture(count, gold):
    # Broad sloping breaks with occasional chips. Offsets are measured in
    # profile rows, so both banks follow the same curve around the belly.
    knots = [(0,.26),(4,-.54),(7,-.4),(8,-.66),(15,.22),(19,1.12),
             (23,.95),(25,1.26),(31,.36),(36,.03),(37,-.20),(42,-.48),
             (46,-.14),(50,-.35),(56,.34),(57,.16),(60,.61),(count,.26)]
    rng = Random('glaze' if gold else 'clay')
    cuts = []
    for (j,a),(k,b) in zip(knots,knots[1:]):
        cuts.extend(a+(b-a)*(x-j)/(k-j)+rng.uniform(-.08,.08) for x in range(j,k))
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
                # A slight thrown wobble survives around both broken lips.
                warp = .0025*sin(3*a+.4) + .0016*cos(7*a+z*9)
                dz = warp*max(0,(i-14)/10)
                radius = r+warp*min(1,r/.14)
                shell.append((radius*cos(a),radius*sin(a),z+dz))
                lining.append((ri*cos(a),ri*sin(a),zi+dz))
                uv.append((a/tau, (z+dz+.26)/.54))
                # Spread the lip over its own band to avoid radial smears.
                v = (i-20)/4 if i >= 20 else (zi+dz+.23)/.50
                inside_uv.append((a/tau, v))
            outer.append(body.row(shell,light))
            visibility = .90 if broken else .47
            if i >= 16:
                visibility = (.56,.62,.69,.75,.81,.90,.96,1,1)[i-16]
            inner.append(body.row(lining,visibility))
            if len(outer)>1:
                lining_band = 1 if i >= 21 else 3 if i >= 16 else 4
                body.glazed_strip(outer[-2],outer[-1],prev_uv,uv,band,not broken)
                body.glazed_strip(inner[-1],inner[-2],inside_uv,prev_inside,lining_band,not broken)
            prev_uv, prev_inside = uv, inside_uv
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
                floor += body.row([(x,y,shape[0][5]) for x,y in path],.90)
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
            ear(body,1)
        if not broken or part == 4:
            ear(body,-1)
        body.finish('Shard'+str(part) if broken else 'Pot',broken,finishes)


for name, colors in [('clay', ['cbb49c','c2a98e','ac8b73','876a55','c3aa90','dbc5aa']),
                     ('gold', ['ffd72d','ffe578','f1bf2c','dda136','f8cb43','ffdf79'])]:
    glaze = paint(name, colors, .32 if name == 'gold' else .44, .045 if name == 'gold' else 0)
    finishes = {}
    if name == 'gold':
        # Approximate warm bounce deep in the vessel, confined to the
        # shadowed lining. Loose pieces receive direct light instead.
        for band, label, bounce in [(3,'Gold lining',(.042,.022,.010,1)),
                                    (4,'Gold bowl',(.073,.043,.021,1))]:
            lining = glaze.copy()
            lining.name = label
            shader = lining.node_tree.nodes.get('Principled BSDF')
            shader.inputs['Emission Color'].default_value = bounce
            shader.inputs['Emission Strength'].default_value = 1
            finishes[band] = lining
    pot(glaze, False, finishes)
    export(name+'_pot')
    pot(glaze, True)
    export(name+'_shards')


# UI 14, W1. Cross-sections run from the tail wrist to the lower lip.
# A shallow fork at the tail and a slight overbite at the nose.
fish = Mesh(paint('scales', ['397e3b','285c2c'], .25, .035))
sections = [
    # x, half-height, centre height, half-depth
    (-.475,.028,.001,.006),(-.472,.060,.001,.011),(-.464,.074,.001,.015),
    (-.451,.079,.001,.018),(-.433,.074,.001,.020),
    (-.396,.054,.002,.021),(-.357,.032,.003,.024),(-.311,.028,.004,.030),
    (-.265,.041,.004,.040),(-.181,.069,.002,.057),(-.099,.092,.001,.071),
    (-.020,.106,0,.080),(.058,.110,0,.084),(.128,.103,0,.081),
    (.186,.097,-.002,.080),(.239,.091,-.004,.077),(.293,.083,-.006,.070),
    (.347,.070,-.008,.061),(.391,.060,-.011,.051),(.426,.046,-.012,.040),
    (.446,.033,-.011,.029),(.456,.019,-.009,.018),(.459,.007,-.008,.007)]
rows = []
for i,(x,r,z,depth) in enumerate(sections):
    ring = []
    for j in range(32):
        a = tau*j/32
        fork = .017*max(0,(-x-.36)/.115)**2*cos(a)**4
        jaw = max(0,(x-.37)/.09)
        crease = jaw**2*max(0,1-abs(sin(a)+.195)*5)
        ring.append((x+fork+.008*jaw*sin(a)-.010*crease,
                     (depth-.006*crease)*cos(a), z+r*sin(a)))
    row = fish.row(ring, .83 if x < -.35 else 1)
    if rows:
        for j in range(32):
            k = (j+1)%32
            u = ((sections[i-1][0]+.475)/.93,(x+.475)/.93)
            fish.face([rows[-1][j],rows[-1][k],row[k],row[j]],0,True,
                      (j/32,(j+1)/32),u)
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
    # Low relief in the same moulded green, with no painted pupil.
    fish.rod((.327,side*.047,.017),(.332,side*.066,.022),
             [(0,.018,0),(.64,.017,0),(.91,.012,0),(1,.007,1)],24)
    fin([(-.218,side*.068,-.076,.003,.011),(-.207,side*.076,-.075,.008,.022),
         (-.180,side*.081,-.073,.012,.027),(-.131,side*.073,-.057,.016,.026),
         (-.087,side*.057,-.044,.012,.018),(-.078,side*.045,-.037,.007,.008)])
fin([(-.248,0,.043,.004,.006),(-.213,0,.063,.009,.021),
     (-.160,0,.077,.013,.026),(-.085,0,.087,.018,.020),(-.010,0,.097,.011,.008)])
fish.finish('Fish')
export('fish')


def corners(extent, radius):
    """A square with three segments on each quarter round."""
    for i,(sx,sy) in enumerate([(1,-1),(1,1),(-1,1),(-1,-1)]):
        for j in range(4):
            a = (i-1)*pi/2 + pi*j/6
            yield (sx*(extent-radius)+radius*cos(a), sy*(extent-radius)+radius*sin(a))


# T 7420. White folded stock throughout, open to the bottom fold.
box = Mesh(paint('paper', ['fffcf4','fffdf7'], .49))
for i,(r,z) in enumerate([(.122,-.15),(.128,-.148),(.132,-.143),(.166,.118),
                          (.167,.130),(.165,.133),(.161,.133),(.160,.130),
                          (.126,-.139)]):
    row = box.row([(x,y,z) for x,y in corners(r,.011)], .80 if i == 8 else 1)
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
        box.strip(prev,row,1)
    prev = row
box.face(prev,1)


def fold(origin, across, reach, width, tip):
    # Both skins of the flap have a shared rolled edge. This keeps the
    # lit interior distinct from the outer face even at grazing angles.
    a,b = Vector(across), Vector(reach)
    normal = a.cross(b).normalized()
    outline = rounded([(-width,0),(width,0),(width,.22),(tip,.95),
                       (tip*.76,1),(-tip*.76,1),(-tip,.95),(-width,.22)],1)
    for i,(scale,d) in enumerate([(.98,-.0018),(1,0),(.98,.0018)]):
        row = box.row(Vector(origin)+a*u*scale+b*(.5+(v-.5)*scale)+normal*d
                      for u,v in outline)
        if i == 0:
            box.face(row[::-1],1)
        else:
            box.strip(prev,row,1)
        prev = row
    box.face(prev,1)


# Fold the bottom flap into the opening, just behind the near wall.
fold((-.157,0,.128),(0,1,0),(.088,0,.035),.154,.111)
fold((.163,0,.128),(0,1,0),(.126,0,.114),.166,.084)
fold((0,.163,.128),(1,0,0),(0,.036,.085),.154,.096)
fold((0,-.163,.128),(1,0,0),(0,-.049,.104),.155,.120)
box.finish('Noodles')
export('noodles')


# P 1915, 1922. The strap bows clear of the right face, wraps the far
# corner and turns back into the wood. The top rail carries the pale trim.
wood = paint('wood', ['794230','5d3526','369335','7a4430','f8f0dc'], .51)


def band_path(panel, path, axis, offset, width, depth, band):
    # Sweep a flattened, round-edged section along the Y/depth plane.
    points = list(map(Vector, path))
    for i,point in enumerate(points):
        tangent = (points[min(i+1,len(points)-1)]-points[max(i-1,0)]).normalized()
        normal = Vector((-tangent.y,tangent.x))
        ring = []
        for j in range(16):
            a = j*pi/8
            u = width*sin(a)
            y,d = point + normal*depth*cos(a)
            if axis == 2:
                rise = .065*max(0, (point.x+.03)/.43)**3 - .012*cos(7*y)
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
    # A thin, rippled cloth, turning over the top edge onto the front.
    path = [(-.365,.110),(-.362,.136),(-.358,.240),(-.357,.313),(-.352,.343),
            (-.341,.355),(-.319,.360),(-.259,.361),(-.135,.361),(-.070,.366),
            (.005,.369),(.092,.365),(.228,.361),(.272,.357)]
    for i,(y,z) in enumerate(path):
        t = min(1,max(0,(i-3)/3))
        edge = []
        for j in range(17):
            u = j/16
            x = -.362+.162*u+.005*sin(14*y+u)
            wave = .006*sin(15*u+y*5)+.004*cos(22*u+z*7)+.005
            hem = (.024*u+.011*cos(10*u)) * max(0,1-i/2)
            edge.append((x,y-wave*(1-t),z+wave*t+hem))
        back = [(x,y+.008*(1-t),z-.008*t) for x,y,z in reversed(edge)]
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
        for d,r,radius,band,shade in [(.332,.332,.022,1,.86),(.342,.342,.010,3,.99),
                                       (.348,.332,.016,3,1),(.35,.321,.022,0,1),
                                       (.35,.305,.020,0,.97)]:
            face = square(d,r,radius,shade)
            panel.strip(prev,face,band)
            prev = face
        # Preserve a single uninterrupted UV island over the broad face.
        panel.face(prev,0,coords=[(.5+x/.61,.5+y/.61) for x,y in corners(.305,.020)])
        if axis == 2 and side == 1:
            band_path(panel,[(-.31,.318),(-.305,.355),(-.296,.382),(-.250,.400),
                             (-.110,.433),(.080,.456),(.236,.457),(.315,.448),
                             (.357,.435),(.386,.410),(.398,.365),(.385,.306),
                             (.363,.285),(.329,.268)],axis,.018,.066,.023,2)
        if axis == 0 and side == 1:
            band_path(panel,[(-.34,.328),(-.315,.353),(-.250,.362),(0,.368),
                             (.290,.36),(.326,.352),(.34,.328)],axis,-.137,.074,.013,2)
            drape(panel)
        panel.finish('Panel'+str(axis)+('A' if side>0 else 'B'),True)
export('crate')
