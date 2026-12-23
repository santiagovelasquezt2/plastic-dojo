"""blender -b -t 2 -P game/tools/blender/build_weapons_props.py

Metres, Z up, front -Y. T/P/M are the supplied physics_vfx_audio takes.
All geometry and embedded albedo maps are generated here. No reference I/O.
"""
from math import cos, sin, pi, tau
from pathlib import Path
from random import Random
from tempfile import TemporaryDirectory

import bpy
from mathutils import Vector
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[2] / 'assets/props'
OUT.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)


def paint(name, colors, roughness=.28, metal=0):
    """One little strip atlas per finish. Pad bands for mip filtering."""
    rng = Random(name)
    h = 64 if name == 'paper' else 16
    image = Image.new('RGB', (64, h * len(colors)))
    for i, color in enumerate(colors):
        for x in range(64):
            grain = rng.uniform(-1, 1)
            for y in range(h):
                noise = rng.uniform(-2, 2) + grain * (7 if name == 'wood' else 1)
                if name in ('clay', 'gold'):
                    noise += 2.5 * sin(y * 2.5) + 3 * cos(x * pi / 8 + y / 3)
                image.putpixel((x, y+h*i), tuple(round(c+noise) for c in bytes.fromhex(color)))
    if name == 'paper':
        # T 7420, small round ink stamp on the broad side.
        d = ImageDraw.Draw(image)
        d.ellipse((12, 12, 52, 52), outline='#b55340', width=2)
        d.line([(14, 36), (22, 31), (31, 35), (39, 33), (44, 28),
                (36, 24), (34, 18)], fill='#512721', width=4, joint='curve')
        d.arc((21, 27, 44, 42), 0, 180, fill='#843425', width=3)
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

    def row(self, points):
        start = len(self.vertices)
        self.vertices.extend(points)
        return list(range(start, len(self.vertices)))

    def face(self, indices, band=0, smooth=False, u=(0, 1), v=(0, 1)):
        self.faces.append(indices)
        self.data.append((band, smooth, [(u[0], v[0]), (u[1], v[0]),
                                         (u[1], v[1]), (u[0], v[1])]))

    def strip(self, a, b, band=0, wrap=True, smooth=True, v=(0, 1)):
        n = len(a) if wrap else len(a)-1
        for j in range(n):
            k = (j+1) % len(a)
            self.face([a[j], a[k], b[k], b[j]], band, smooth, (j/n, (j+1)/n), v)

    def finish(self, name, center=False):
        pivot = Vector((0, 0, 0))
        if center:
            pivot = sum(map(Vector, self.vertices), pivot) / len(self.vertices)
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([Vector(p)-pivot for p in self.vertices], [], self.faces)
        mesh.materials.append(self.mat)
        uv = mesh.uv_layers.new()
        for polygon, (band, smooth, coords) in zip(mesh.polygons, self.data):
            polygon.use_smooth = smooth
            for loop, (u, v) in zip(polygon.loop_indices, coords):
                uv.data[loop].uv = (u, 1-(band+.83-.66*v)/self.mat['bands'])
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        obj.location = pivot

    def rod(self, start, end, profile, n=16):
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

    def loop(self, path, radius, normal, band, n=6):
        rows = []
        points = list(map(Vector, path))
        for j, p in enumerate(points):
            axis = (points[(j+1) % len(points)]-points[j-1]).normalized()
            a = Vector(normal)
            b = axis.cross(a)
            rows.append(self.row(p+radius*(a*cos(tau*k/n)+b*sin(tau*k/n)) for k in range(n)))
        for i, row in enumerate(rows):
            self.strip(rows[i-1], row, band)


def export(name):
    bpy.ops.export_scene.gltf(filepath=str(OUT/(name+'.glb')), export_format='GLB',
        export_animations=False, export_texcoords=True, export_tangents=False,
        export_yup=True, export_image_format='AUTO')
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete()


# T 4820. About 1.6 standing heights, pale sleeves occupy ~11% per end.
shaft = Mesh(paint('lacquer', ['d70938', 'e4cd99', 'ad8444'], .21, .12))
shaft.rod((-1.36, 0, 0), (1.36, 0, 0), [
    (0, .034, 1), (.003, .042, 1), (.106, .042, 1), (.11, .043, 2),
    (.112, .039, 2), (.888, .039, 0), (.89, .043, 2), (.894, .042, 2),
    (.997, .042, 1), (1, .034, 1)])
shaft.finish('Staff')
export('staff')

# P 2130. Two instances of one handle. The inner ferrule meets a short chain.
handle = Mesh(paint('enamel', ['1269bd', 'bcd0d9', '66909f'], .22, .26))
handle.rod((-.295, 0, 0), (.295, 0, 0), [
    (0, .032, 1), (.014, .041, 1), (.17, .041, 1), (.184, .037, 2),
    (.84, .036, 0), (.855, .038, 1), (.97, .035, 1), (1, .02, 2)])
handle.finish('Handle')
export('nunchaku')
links = Mesh(paint('steel', ['d0e1eb'], .22, .52))
for i in range(3):
    links.loop([((i-1)*.09+.06*cos(a*pi/8), .021*(i%2)*sin(a*pi/8),
                 .021*(1-i%2)*sin(a*pi/8)) for a in range(16)], .008,
               (0, 0, 1) if i%2 else (0, 1, 0), 0)
links.finish('Chain')
export('chain')

# M 19024. Four swept blades with a cut-through centre and ground bevel.
star = Mesh(paint('blade', ['bcc5c5', 'f7f9ed', '68777c'], .24, .38))
rings = []
for z, r, band in [(-.011, .021, 2), (-.011, .045, 0), (0, .06, 1),
                   (.011, .045, 1), (.011, .021, 0)]:
    points = []
    for i in range(16):
        a = tau*i/16
        length = r if r == .021 else [r*2.96, r*1.25, r*.86, r*.99][i%4]
        points.append((length*cos(a), z, -length*sin(a)))
    row = star.row(points)
    if rings:
        star.strip(rings[-1], row, band, smooth=False)
    rings.append(row)
star.strip(rings[-1], rings[0], 2)
star.finish('Shuriken')
export('shuriken')


# T 3794, 3803, 3813 and P 1951. Trace from foot around rolled lip to
# recessed interior. Split along continuous irregular seams for breakage.
profile = [(.012, -.26, 2), (.15, -.26, 2), (.166, -.25, 2), (.167, -.226, 2),
           (.227, -.183, 0), (.279, -.095, 0), (.296, -.02, 0), (.288, .068, 0),
           (.252, .14, 0), (.20, .18, 0), (.186, .198, 1), (.19, .222, 2),
           (.218, .243, 2), (.219, .265, 1), (.201, .278, 1), (.121, .278, 1),
           (.109, .265, 2), (.113, .211, 3), (.16, .158, 3), (.226, .105, 4),
           (.254, .026, 4), (.233, -.106, 4), (.15, -.203, 4), (.012, -.203, 4)]


def pot(mat, broken):
    cuts = [0, 6, 10, 17, 21, 26, 32] if broken else [0, 32]
    for part, (lo, hi) in enumerate(zip(cuts, cuts[1:])):
        body = Mesh(mat)
        rows = []
        for i, (r, z, band) in enumerate(profile):
            row = []
            for j in range(lo, hi+int(broken)):
                offset = .44*sin(23*z + 7*(j%32)) if broken else 0
                a = tau*(j+offset)/32
                row.append((r*cos(a), r*sin(a), z))
            rows.append(body.row(row))
            if i:
                body.strip(rows[-2], rows[-1], band, not broken, v=((profile[i-1][1]+.26)/.54, (z+.26)/.54))
        body.strip(rows[-1], rows[0], 4, not broken)
        if broken:
            # Bridge each outside edge to the inside of the ceramic.
            for edge in [0, -1]:
                outer = [rows[j][edge] for j in range(15)]
                inner = [rows[j][edge] for j in (23,22,22,22,21,21,20,20,19,18,17,17,16,16,15)]
                for j in range(14):
                    face = list(dict.fromkeys([outer[j], inner[j], inner[j+1], outer[j+1]]))
                    body.face(face if edge else face[::-1], 4)
        for s, j in [(1, 0), (-1, 16)]:
            if lo <= j < hi:
                body.loop([(s*(.264+.076*cos(a*pi/8)), 0, .05+.122*sin(a*pi/8))
                           for a in range(16)], .014, (0, 1, 0), 2)
        body.finish('Shard'+str(part) if broken else 'Pot', broken)


for name, colors in [('clay', ['d2b79e', 'f0d8c1', '624432', '301e19', 'e4cdb8']),
                     ('gold', ['eab929', 'ffdf72', 'ad7423', '56310e', 'f5d797'])]:
    glaze = paint(name, colors, .22, .36 if name == 'gold' else .05)
    pot(glaze, False)
    export(name+'_pot')
    pot(glaze, True)
    export(name+'_shards')


# W1, UI 14/19. Low green body, dark dorsal side, narrow tail wrist.
fish = Mesh(paint('scales', ['23894f', '13513b', '69bb6e', '152b20', 'afcb81']))
rows = []
for x, r, z in [(-.45,.008,.075), (-.33,.029,.026), (-.255,.054,.01),
                (-.12,.122,0), (.08,.156,0), (.23,.135,0), (.35,.092,-.013),
                (.421,.041,-.019), (.44,.008,-.026)]:
    row = fish.row((x, .66*r*cos(a*pi/8), z+r*sin(a*pi/8)) for a in range(16))
    if rows:
        for j in range(16):
            k = (j+1)%16
            band = 1 if 1 <= j <= 6 else (2 if 10 <= j <= 13 else 0)
            fish.face([rows[-1][j], rows[-1][k], row[k], row[j]], band, True)
    rows.append(row)
for side in (-1, 1):
    fish.rod((.305, side*.058,.024), (.305,side*.082,.024),
             [(0,.025,4), (.7,.022,4), (1,.014,3)], 10)
    fish.rod((.158,side*.084,-.01), (.02,side*.129,-.098),
             [(0,.022,1), (.65,.04,1), (1,.013,1)], 8)
for contour in [[(-.305,.035),(-.48,.175),(-.46,.05),(-.50,-.053),(-.324,-.006)],
                [(-.22,.08),(-.145,.18),(.08,.142),(.10,.116)]]:
    a, b = [fish.row((x,y,z) for x,z in contour) for y in (-.015,.015)]
    fish.face(a,1)
    fish.face(b[::-1],1)
    fish.strip(a,b,1)
fish.finish('Fish')
export('fish')

# T 7200 silhouette, T 7420 open flaps and front stamp.
box = Mesh(paint('paper', ['ffefe5', 'fff6ea', 'ecd19a', 'c4965b'], .5))
for i, (r, z) in enumerate([(.126,-.146), (.169,.135), (.157,.135), (.157,.10)]):
    row = box.row([(x*r,y*r,z) for x,y in [(-1,-1),(1,-1),(1,1),(-1,1)]])
    if i == 0:
        box.face(row[::-1],1)
    elif i == 1:
        for j in range(4):
            k = (j+1)%4
            box.face([prev[j],prev[k],row[k],row[j]],j%2)
    else:
        box.strip(prev,row,1,smooth=False)
    prev = row
box.face(prev,2)
for s in (-1, 1):
    flap = box.row([(s*.166,-.156,.134), (s*.275,-.104,.236),
                    (s*.275,.104,.236), (s*.166,.156,.134)])
    box.face(flap,1)
    box.face(box.row(box.vertices[k] for k in flap[::-1]),1)
    box.rod((-.04,0,.10), (-.169+.044*s,.04*s,.39), [(0,.01,3),(1,.014,3)],8)
for i in range(6):
    box.loop([(.118*cos(a*pi/8), .042*(i-2.5)+.032*sin(a*pi/8), .13+.035*cos(a*pi/4+i))
              for a in range(16)], .016, (0,0,1), 2)
box.finish('Noodles')
export('noodles')


# Glade 21. Six panels double as the loose pieces of the strapped crate.
wood = paint('wood', ['915839','593626','249747'], .44)
for side in (-1, 1):
    for axis in range(3):
        panel = Mesh(wood)
        for band, width, depth in [(0,.345,.308), (1,.345,.351), (2,.042,.358)]:
            if band == 2 and axis == 2:
                continue
            def square(dist):
                return panel.row([(x*.346,y*width,dist)[axis:]+(x*.346,y*width,dist)[:axis]
                                  for x,y in [(-1,-1),(1,-1),(1,1),(-1,1)]])
            if not band:
                previous = square(side*depth)
                panel.face(previous if side < 0 else previous[::-1],1)
                continue
            face = square(side*depth)
            if band == 1:
                panel.strip(previous,face,1,smooth=False) if side>0 else panel.strip(face,previous,1,smooth=False)
            panel.face(face if side>0 else face[::-1], 0 if band == 1 else 2)
        panel.finish('Panel'+str(axis)+('A' if side>0 else 'B'), True)
export('crate')
