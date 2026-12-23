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
    h = 128 if name == 'paper' else 64
    image = Image.new('RGB', (w, h * len(colors)))
    for i, color in enumerate(colors):
        for x in range(w):
            grain = rng.uniform(-1, 1)
            for y in range(h):
                noise = rng.uniform(-1.8, 1.8) + grain
                if name == 'wood':
                    # Long, gently wandering fibres in the bevelled panels.
                    t = x + 5*sin(y/22 + x/29)
                    noise = noise*.5 + (2*sin(t*.12) + 1.6*cos(t*.27) if i == 0 else 0)
                if name == 'paper':
                    noise *= .22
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
        seal = Image.new('RGB', (128, 128), '#' + colors[0])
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
shaft = Mesh(paint('lacquer', ['fc1225', 'edd6b7', 'a37048'], .26, .04))
shaft.rod((-1.36, 0, 0), (1.36, 0, 0), [
    (0, .013, 1), (.001, .024, 1), (.004, .032, 1), (.008, .036, 1), (.104, .04, 1),
    (.105, .041, 2), (.108, .041, 2), (.109, .039, 2), (.891, .039, 0),
    (.892, .041, 2), (.895, .041, 2), (.896, .04, 2), (.992, .036, 1),
    (.996, .032, 1), (.999, .024, 1), (1, .013, 1)])
shaft.finish('Staff')
export('staff')

# P 2130. Caps taper into the pin. The grip is slightly wider at the butt.
handle = Mesh(paint('enamel', ['169ffa', 'f0faff', '7295a7'], .23, .04))
chrome = handle.mat.copy()
chrome.name = 'Chrome'
metal = chrome.node_tree.nodes.get('Principled BSDF')
metal.inputs['Roughness'].default_value = .145
metal.inputs['Metallic'].default_value = .68
handle.rod((-.295, 0, 0), (.295, 0, 0), [
    (0, .033, 1), (.003, .037, 1), (.009, .040, 1), (.168, .040, 1),
    (.174, .039, 1), (.177, .038, 2), (.826, .037, 0), (.829, .038, 1),
    (.834, .038, 1), (.84, .035, 1), (.845, .032, 2), (.962, .031, 1),
    (.97, .029, 1), (.975, .018, 2), (1, .017, 1)])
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
star = Mesh(paint('blade', ['cad8e2', 'f2fcff', '52616e'], .27, .32))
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


def rounded(path, passes=2):
    """Cut corners of a closed control polygon while retaining straight spans."""
    points = list(map(Vector, path))
    for _ in range(passes):
        points = [a.lerp(b, t) for a,b in zip(points, points[1:] + points[:1])
                  for t in (.25, .75)]
    return points


def ear(body, side):
    path = [(.216,.129),(.266,.128),(.293,.076),(.340,.040),
            (.399,.010),(.390,-.052),(.314,-.125),(.246,-.100)]
    body.loop(rounded((side*x, 0, z) for x,z in path), .020, (0,1,0), 2, 12)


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
                # The gold neck turns down inside the flared lip.
                bore = ri * (.945 if mat.name == 'gold' and i >= 17 else 1.)
                lining.append((bore*cos(a),bore*sin(a),zi+dz))
            outer.append(body.row(shell,light))
            visibility = .38 if i >= 16 else .75
            inner.append(body.row(lining, .65 if i == len(profile)-1 else visibility))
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


for name, colors in [('clay', ['dbc4ad','eddbc4','8c6654','432b22','f5e7d3']),
                     ('gold', ['ffda20','ffeb69','f4be31','844a18','fff18c'])]:
    glaze = paint(name, colors, .26 if name == 'gold' else .49, .055 if name == 'gold' else 0)
    pot(glaze, False)
    export(name+'_pot')
    pot(glaze, True)
    export(name+'_shards')


# UI 14, W1. Cross-sections run from the tail wrist to the lower lip.
# The paired opercula overlap the body. Their rear edges curve back at
# mid-height and soften into the crown and underside.
fish = Mesh(paint('scales', ['28703c','19512d','0b261b','83a653','071415'], .205, .035))
sections = [
    # x, half-height, centre height, half-depth
    (-.472,.061,.020,.008),(-.465,.072,.020,.014),(-.443,.074,.019,.017),
    (-.396,.053,.014,.020),(-.357,.031,.010,.024),(-.311,.028,.007,.030),
    (-.265,.041,.004,.040),(-.181,.069,.002,.057),(-.099,.092,.001,.071),
    (-.020,.106,0,.080),(.058,.110,0,.084),(.128,.103,0,.081),
    (.170,.094,-.001,.076),(.176,.092,-.002,.074),(.182,.097,-.002,.080),
    (.194,.098,-.002,.082),(.239,.088,-.004,.075),(.293,.074,-.007,.064),
    (.350,.061,-.010,.052),(.398,.048,-.012,.042),(.432,.035,-.011,.030),
    (.447,.026,-.011,.021),(.454,.014,-.010,.012)]
rows = []
for i,(x,r,z,depth) in enumerate(sections):
    ring = []
    for j in range(32):
        a = tau*j/32
        cheek = max(0, 1-abs(x-.183)/.102)
        # Recess the seam between upper and lower jaw on both sides.
        gape = max(0, min(1, (x-.337)/.067))
        y = (depth - (.004*gape if j%16 == 0 else 0))*cos(a)
        jaw = max(0, min(1, (x-.293)/.057)) if j%16 in (1,15) else 0
        ring.append((x+.055*cheek*sin(a)**2, y, z+r*sin(a)*(1-.54*jaw)))
    row = fish.row(ring, .77 if i < 5 else .78 if i == 13 else 1)
    if rows:
        for j in range(32):
            k = (j+1)%32
            band = 2 if i >= 19 and j%16 in (0,15) else 1 if i == 14 else 0
            u = ((sections[i-1][0]+.475)/.93,(x+.475)/.93)
            fish.face([rows[-1][j],rows[-1][k],row[k],row[j]],band,True,
                      (j/32,(j+1)/32),u)
    rows.append(row)
fish.face(rows[0][::-1],1)
fish.face(rows[-1],1)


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
    fish.rod((.301,side*.045,.014),(.311,side*.070,.020),
             [(0,.020,1),(.52,.021,1),(.66,.019,2),(.76,.016,3),
              (.81,.013,3),(.94,.011,4),(1,.006,4)],24)
    fin([(-.251,side*.073,-.082,.002,.003),(-.228,side*.080,-.081,.006,.012),
         (-.178,side*.086,-.075,.010,.022),(-.117,side*.078,-.060,.014,.025),
         (-.060,side*.064,-.039,.016,.017),(-.038,side*.052,-.035,.009,.011)])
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
box = Mesh(paint('paper', ['fff3ed','fffdf8'], .58))
for i,(r,z) in enumerate([(.12,-.15),(.129,-.147),(.134,-.140),(.167,.119),
                          (.169,.13),(.166,.135),(.160,.135),(.157,.130),
                          (.123,-.128)]):
    row = box.row([(x,y,z) for x,y in corners(r,.014)], .80 if i == 8 else 1)
    if i == 0:
        box.face(row[::-1],1)
    elif i == 3:
        for j in range(len(row)):
            k = (j+1)%len(row)
            printed = j in (7,15)
            box.face([prev[j],prev[k],row[k],row[j]],0 if printed else 1,j%4 != 3)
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
    for i,(scale,d) in enumerate([(.95,-.003),(1,0),(.95,.003)]):
        row = box.row(Vector(origin)+a*u*scale+b*(.5+(v-.5)*scale)+normal*d
                      for u,v in outline)
        if i == 0:
            box.face(row[::-1],1)
        else:
            box.strip(prev,row,1)
        prev = row
    box.face(prev,1)


for s in (-1,1):
    reach = (.164,0,.071) if s > 0 else (-.025,0,.117)
    fold((s*.162,0,.127),(0,1,0),reach,.154,.090)
    fold((0,s*.16,.127),(1,0,0),(0,s*.047,.11),.148,.093)
box.finish('Noodles')
export('noodles')


# P 1915, 1922. The strap bows clear of the right face, wraps the far
# corner and turns back into the wood. The top rail carries the pale trim.
wood = paint('wood', ['633c2f','3c231a','1a7432','754731','faf8e8'], .43)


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
                rise = .045*max(0, (point.x+.03)/.43)**3
                ring.append((d,y,offset+rise+u))
            else:
                ring.append((offset-u,y,d))
        row = panel.row(ring[::-1])
        if i == 0:
            panel.face(row[::-1],band)
        else:
            panel.strip(prev,row,band)
        prev = row
    panel.face(prev,band)


for side in (-1,1):
    for axis in range(3):
        panel = Mesh(wood)

        def square(dist, extent, radius, shade=1):
            points = [(side*x,y,side*dist) for x,y in corners(extent,radius)]
            return panel.row([p[axis:]+p[:axis] for p in points],shade)

        prev = square(.304,.304,.016,.53)
        panel.face(prev[::-1],1)
        for d,r,radius,band,shade in [(.332,.332,.020,1,.67),(.341,.333,.022,3,.93),
                                       (.348,.327,.023,3,1),(.35,.317,.022,0,1),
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
                             (.363,.285),(.329,.268)],axis,.022,.052,.028,2)
        if axis == 0 and side == 1:
            band_path(panel,[(-.34,.328),(-.315,.353),(-.250,.362),(0,.368),
                             (.290,.36),(.326,.352),(.34,.328)],axis,-.187,.040,.012,2)
            band_path(panel,[(-.330,.103),(-.353,.119),(-.356,.249),(-.354,.319),
                             (-.347,.342),(-.33,.356),(-.297,.36),(.25,.36),
                             (.31,.354),(.33,.33)],axis,-.30,.040,.012,4)
        panel.finish('Panel'+str(axis)+('A' if side>0 else 'B'),True)
export('crate')
