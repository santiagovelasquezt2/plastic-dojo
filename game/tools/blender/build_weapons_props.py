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
    w = 256
    h = 128 if name in ('paper', 'wood') else 64
    image = Image.new('RGB', (w, h * len(colors)))
    for i, color in enumerate(colors):
        for x in range(w):
            grain = rng.uniform(-1, 1)
            for y in range(h):
                noise = rng.uniform(-1.8, 1.8) + grain
                if name == 'wood':
                    # Long, gently wandering fibres in the bevelled panels.
                    t = x + 1.8*sin(y/36 + x/24) + .5*cos(y/9+x/13)
                    noise += 3*grain + 4*sin(t*.31) + 2*cos(t*1.8)
                if name == 'scales' and i == 0:
                    u = (x + 5*(y//6)) % 10
                    noise += 4*cos((y + (u-5)**2*.09)*tau/6)
                    noise -= 24*max(0, (y/h-.58)*3)
                if name in ('enamel', 'lacquer', 'steel', 'blade'):
                    noise *= .45
                if name in ('clay', 'gold'):
                    noise += 1.2 * sin(y * 2.5) + 2 * cos(x * pi / 8 + y / 3)
                image.putpixel((x, y+h*i), tuple(round(c+noise) for c in bytes.fromhex(color)))
    if name == 'paper':
        # T 7420, small round ink stamp on the broad side.
        seal = Image.new('RGB', (128, 128), '#ffede5')
        d = ImageDraw.Draw(seal)
        d.ellipse((9, 9, 119, 119), outline='#af533b', width=6)
        d.line([(10, 77), (24, 65), (36, 69), (44, 80), (55, 81),
                (49, 68), (45, 62), (54, 64), (62, 75), (78, 81),
                (86, 78), (70, 65), (64, 48), (71, 29), (79, 33),
                (80, 50), (94, 47), (105, 55), (105, 75)],
               fill='#4c2620', width=8, joint='curve')
        d.arc((29, 56, 94, 96), 7, 167, fill='#903e30', width=5)
        image.paste(seal.rotate(-90).resize((182, 78)), (37, 25))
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
        export_vertex_color="ACTIVE", export_yup=True, export_image_format='AUTO')
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete()


# T 4820. Flush ivory tips with a narrow brass seat, no extra grip wrap.
shaft = Mesh(paint('lacquer', ['ce0732', 'd7bc99', '885830'], .24, .08))
shaft.rod((-1.36, 0, 0), (1.36, 0, 0), [
    (0, .034, 1), (.001, .038, 1), (.003, .040, 1), (.104, .04, 1),
    (.105, .041, 2), (.108, .041, 2), (.109, .039, 2), (.891, .039, 0),
    (.892, .041, 2), (.895, .041, 2), (.896, .04, 2), (.997, .04, 1),
    (.999, .038, 1), (1, .034, 1)])
shaft.finish('Staff')
export('staff')

# P 2130. Caps taper into the pin. The grip is slightly wider at the butt.
handle = Mesh(paint('enamel', ['227ede', 'c4e0ec', '5a7988'], .24, .30))
handle.rod((-.295, 0, 0), (.295, 0, 0), [
    (0, .033, 1), (.003, .037, 1), (.009, .040, 1), (.168, .040, 1),
    (.174, .039, 1), (.177, .038, 2), (.826, .037, 0), (.829, .038, 1),
    (.834, .038, 1), (.84, .035, 1), (.845, .032, 2), (.962, .031, 1),
    (.97, .029, 1), (.975, .018, 2), (1, .017, 1)])
handle.loop([(.291+.014*cos(a*pi/10),.015*sin(a*pi/10),0)
             for a in range(20)],.006,(0,0,1),1,10)
handle.finish('Handle')
export('nunchaku')
links = Mesh(paint('steel', ['d2e6f1'], .19, .65))
for i in range(3):
    path = []
    for k in range(20):
        a = tau*k/20
        # Racetrack links. The middle link turns through both end eyes.
        x = .091*(i-1) + .021*cos(a) + (.036 if cos(a) > 0 else -.036)
        path.append((x, .021*(i%2)*sin(a), .021*(1-i%2)*sin(a)))
    links.loop(path, .007, (0, 0, 1) if i%2 else (0, 1, 0), 0, 10)
# Keep both socket centres fixed while giving the middle link some slack.
for v in links.vertices:
    v.z += .023*cos(pi*v.x/.30)
links.finish('Chain')
export('chain')

# M 19023–24. Concave shoulder behind each swept tip. The small aperture
# has a separate bevel, so it stays legible when the blade turns.
star = Mesh(paint('blade', ['cccfc7', 'fffae6', '5e605b'], .29, .36))
edge = [(.149,.022), (.119,-.008), (.085,-.022), (.061,-.029),
        (.044,-.025), (.037,-.041), (.046,-.083), (.04,-.113)]
rings = []
for y, scale, bore, band in [(-.010,0,.018,2), (-.014,0,.023,1),
                              (-.014,.72,0,0), (-.002,1,0,1),
                              (.002,1,0,2), (.014,.72,0,1),
                              (.014,0,.023,0), (.010,0,.018,1)]:
    points = []
    for j in range(4):
        a = -pi*j/2
        for k, (x,z) in enumerate(edge):
            angle = a+.15-pi*k/16
            points.append((bore*cos(angle)+scale*(x*cos(a)-z*sin(a)), y,
                           bore*sin(angle)+scale*(x*sin(a)+z*cos(a))))
    row = star.row(points)
    if rings:
        star.strip(rings[-1], row, band, smooth=False)
    rings.append(row)
star.strip(rings[-1], rings[0], 2)
star.finish('Shuriken')
export('shuriken')


# T 3794, P 1951. Each cross-section runs from foot to flared mouth.
# Outer radius, height, band, ambient visibility, inner radius and height.
profile = [
    (.001,-.259,2,.44, .001,-.222), (.145,-.259,2,.49, .132,-.222),
    (.159,-.256,2,.48, .138,-.219), (.166,-.249,2,.60, .146,-.215),
    (.166,-.231,2,.62, .151,-.210), (.181,-.224,0,.56, .159,-.205),
    (.215,-.202,0,.69, .192,-.182), (.249,-.168,0,.83, .220,-.152),
    (.275,-.122,0,.94, .246,-.115), (.292,-.063,0,1, .261,-.06),
    (.296,-.015,0,1, .265,-.015), (.290,.045,0,1, .258,.041),
    (.273,.097,0,1, .244,.082), (.242,.142,0,1, .215,.121),
    (.205,.170,0,.86, .182,.143), (.171,.182,0,.65, .148,.155),
    (.161,.191,2,.47, .132,.168), (.160,.212,2,.55, .122,.192),
    (.171,.225,2,.71, .116,.202), (.207,.240,2,.85, .107,.212),
    (.218,.249,1,.95, .103,.220), (.219,.258,1,1, .100,.231),
    (.214,.268,1,1, .102,.241), (.204,.273,1,1, .108,.249)]


def ear(body, side):
    path = [(.227,.123),(.256,.122),(.281,.103),(.302,.069),
            (.351,.035),(.382,.012),(.391,-.006),(.389,-.033),
            (.363,-.084),(.316,-.132),(.267,-.151),(.234,-.142)]
    body.loop([(side*x, 0, z) for x,z in path], .013, (0,1,0), 2, 10)


def pot(mat, broken):
    # Three large belly fragments, three offset shoulder and lip pieces.
    # Matching edges share a wavy fracture instead of straight radial cuts.
    count = 48
    for part in range(6 if broken else 1):
        body = Mesh(mat)
        top = part >= 3
        start = (part%3)*16 + (7 if top else 0)
        outer, inner = [], []
        for i,(r,z,band,light,ri,zi) in enumerate(profile):
            if broken and ((top and i < 8) or (not top and i > 8)):
                continue
            shell, lining = [], []
            for j in range(start, start+(17 if broken else count)):
                a = tau*j/count
                if broken:
                    a += .047*sin(25*z+7*(j%count)) * min(1, abs(i-8)/2)
                dz = (.023*sin(5*a)+.009*cos(11*a)) * max(0,1-abs(i-8)/3) if broken else 0
                shell.append((r*cos(a),r*sin(a),z+dz))
                bore = ri * (.82 if mat.name == 'gold' and i >= 17 else 1.)
                lining.append((bore*cos(a),bore*sin(a),zi+dz))
            outer.append(body.row(shell,light))
            inner.append(body.row(lining, .38 if i >= 16 else .75))
            if len(outer)>1:
                body.strip(outer[-2], outer[-1], band, not broken,
                           v=((profile[i-1][1]+.26)/.54, (z+.26)/.54))
                body.strip(inner[-1],inner[-2],3 if i >= 16 else 4,not broken)
        body.strip(inner[0],outer[0],4 if top else 2,not broken,smooth=False)
        body.strip(outer[-1],inner[-1],1 if top or not broken else 4,not broken,smooth=False)
        if broken:
            for j in (0,-1):
                outside = [row[j] for row in outer]
                inside = [row[j] for row in inner]
                a, b = (inside, outside) if j else (outside, inside)
                body.strip(a, b, 4, wrap=False, smooth=False)
        if not broken or part == 5:
            ear(body,1)
        if not broken or part == 4:
            ear(body,-1)
        body.finish('Shard'+str(part) if broken else 'Pot',broken)


for name, colors in [('clay', ['c6aa92','e1c7ae','795442','341f18','e7d2bd']),
                     ('gold', ['efc536','ffdf6c','dba43c','995c22','ffe170'])]:
    glaze = paint(name, colors, .34 if name == 'gold' else .235, .20 if name == 'gold' else .045)
    pot(glaze, False)
    export(name+'_pot')
    pot(glaze, True)
    export(name+'_shards')


# UI 14, W1. The toy is almost uniformly bottle green. Subtle scale arcs
# follow the body instead of repeating on every quad.
fish = Mesh(paint('scales', ['44863b','28532a','193720'], .23, .07))
sections = [(-.475,.09,.027,.022),(-.46,.095,.029,.023),(-.415,.073,.021,.023),
            (-.362,.038,.014,.026),(-.320,.034,.009,.034),(-.265,.048,.006,.047),
            (-.185,.075,.003,.068),(-.105,.101,.001,.086),(-.020,.116,0,.099),
            (.060,.120,0,.105),(.138,.111,.001,.101),(.21,.096,-.002,.087),
            (.28,.093,-.009,.083),(.352,.081,-.018,.075),(.409,.062,-.02,.055),
            (.433,.038,-.022,.034),(.446,.015,-.024,.009)]
rows = []
for i,(x,r,z,depth) in enumerate(sections):
    row = fish.row(((x,depth*cos(tau*j/32),z+r*sin(tau*j/32)) for j in range(32)),
                   .65 if i<4 else 1)
    if rows:
        for j in range(32):
            k = (j+1)%32
            u = ((sections[i-1][0]+.475)/.916,(x+.475)/.916)
            v = (j/32,(j+1)/32)
            fish.face([rows[-1][j],rows[-1][k],row[k],row[j]],0,True,v,u)
    rows.append(row)
fish.face(rows[0][::-1],1)
fish.face(rows[-1],1)
for side in (-1,1):
    fish.rod((.328,side*.042,.005),(.328,side*.079,.005),
             [(0,.013,1),(.67,.011,1),(.88,.009,2),(1,.006,2)])
    fish.rod((-.09,side*.052,-.04),(-.245,side*.11,-.111),
             [(0,.018,1),(.45,.037,1),(.86,.026,1),(1,.006,1)])
fish.rod((-.22,0,.069),(.035,0,.108),
         [(0,.005,1),(.18,.045,1),(.48,.043,1),(.85,.019,1),(1,.006,1)])
fish.finish('Fish')
export('fish')


# T 7395–7420. On its side, the flaps splay above and below the printed
# face and the two thin red chopsticks project beyond the open end.
box = Mesh(paint('paper', ['ffede5','fff7ef','ecc395','8f2f23'], .47))
for i,(r,z) in enumerate([(.126,-.15),(.132,-.145),(.167,.122),(.17,.132),
                           (.165,.136),(.157,.135),(.156,.085)]):
    row = box.row([(x*r,y*r,z) for x,y in [(-1,-1),(1,-1),(1,1),(-1,1)]],
                  .58 if i == 6 else 1)
    if i == 0:
        box.face(row[::-1],1)
    elif i == 2:
        for j in range(4):
            k = (j+1)%4
            box.face([prev[j],prev[k],row[k],row[j]],j%2)
    else:
        box.strip(prev,row,1,smooth=False)
    prev = row
box.face(prev,2)
for s in (-1,1):
    flap = box.row([(s*.166,-.156,.132),(s*.264,-.106,.226),
                    (s*.264,.106,.226),(s*.166,.156,.132)])
    box.face(flap,1)
    box.face(box.row(box.vertices[k] for k in flap[::-1]),1)
    box.rod((0,0,.09),(-.025+.037*s,.034*s,.365),[(0,.006,3),(1,.009,3)],12)
    # Short folded tabs on the two printed sides.
    tab = box.row([(-.135,s*.163,.131),(.135,s*.163,.131),
                   (.092,s*.171,.205),(-.092,s*.171,.205)])
    box.face(tab,1)
    box.face(box.row(box.vertices[k] for k in tab[::-1]),1)
for i in range(6):
    box.loop([(.12*cos(a*pi/10),.040*(i-2.5)+.033*sin(a*pi/10),.115+.021*cos(a*pi/5+i))
              for a in range(20)],.013,(0,0,1),2,8)
box.finish('Noodles')
export('noodles')


# P 1915. The strap runs across the top and horizontally on the right
# face. Each length stays on its own panel when the box opens.
wood = paint('wood', ['673e2d','412519','248339','73452e'], .41)
for side in (-1,1):
    for axis in range(3):
        panel = Mesh(wood)

        def square(dist, extent, half_width, shade=1, strap=False):
            points = [(side*x*extent,y*half_width,side*dist)
                      for x,y in [(-1,-1),(1,-1),(1,1),(-1,1)]]
            if strap:
                if axis == 0:
                    points = [(-y-.18,x,z) for x,y,z in points]
                else:
                    points = [(x,y+.048,z) for x,y,z in points]
            return panel.row([p[axis:]+p[:axis] for p in points],shade)

        prev = square(.306,.305,.305,.53)
        panel.face(prev[::-1],1)
        for d,r,band,shade in [(.337,.337,1,.65),(.346,.336,3,1),
                              (.35,.330,3,1),(.35,.323,0,.89),
                              (.348,.321,1,.76),(.348,.32,0,.86)]:
            face = square(d,r,r,shade)
            panel.strip(prev,face,band,smooth=False)
            prev = face
        panel.face(prev,0)
        if axis != 1:
            # P 1915 and 1922 show two parallel lengths. Recess the
            # returns under the end panels instead of crossing their faces.
            prev = square(.334,.324,.044,.42,True)
            panel.face(prev[::-1],2)
            for depth,length,width in [(.351,.319,.044),(.362,.309,.039),
                                        (.366,.297,.032)]:
                face = square(depth,length,width,strap=True)
                panel.strip(prev,face,2)
                prev = face
            panel.face(prev,2)
        panel.finish('Panel'+str(axis)+('A' if side>0 else 'B'),True)
export('crate')
