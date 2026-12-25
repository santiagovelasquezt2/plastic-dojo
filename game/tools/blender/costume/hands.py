"""Hands: one relaxed open left hand for the grid icons (Hand_00..08), the
boxing glove (Hand_11, worn and icon) and cloth wraps for the worn Hand_06.

Plain fists belong to the donor and are not supplied here. Every hand is built
in a canonical frame (+Z wrist to fingertips, +Y back of the hand, -X thumb),
then turned into the view or the joint that receives it.
"""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
from lib import *
import bmesh
from mathutils import Matrix
start()


def aim(along, back):
    """Canonical frame to target axes, both given as (x, y, z) with +Y up."""
    u = Vector(along).normalized()
    d = Vector(back)
    d = (d-u*d.dot(u)).normalized()
    return Matrix((d.cross(u), d, u)).transposed()


def grid_frame():
    """Undo the grid's Hand rotation, so that icons are posed in screen space."""
    return (Matrix.Rotation(.35, 3, 'Y') @ Matrix.Rotation(.35, 3, 'X') @ Matrix.Rotation(-.68, 3, 'Z')).transposed()


def place(ob, turn, node=None):
    """Move a mesh built in canonical game coordinates. node stays on the
    object: an icon posed in screen space carries the undo of the grid turn
    there, which keeps the grid's bounds (and so the icon's size) tight."""
    to_blender = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))
    ob.data.transform((to_blender @ turn @ to_blender.transposed()).to_4x4())
    if node:
        ob.matrix_world = (to_blender @ node @ to_blender.transposed()).to_4x4()


def moulded(parts, voxel, smooth=4):
    """Fuse overlapping parts into one smooth casting."""
    bpy.ops.object.select_all(action='DESELECT')
    for ob in parts:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    ob = parts[0]
    ob.select_set(False)
    remesh = ob.modifiers.new('Cast', 'REMESH')
    remesh.mode = 'VOXEL'
    remesh.voxel_size = voxel
    ease = ob.modifiers.new('Ease', 'SMOOTH')
    ease.iterations = smooth
    ease.factor = .6
    mesh = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    ob.modifiers.clear()
    ob.data = mesh
    return ob


def regions(ob, cuts, choose, mats):
    """Split one casting into a mesh per material. cuts are lengthwise stations
    for clean edges; choose(x, y, z) names the material of a face."""
    # Blender stores game (x, y, z) as (x, -z, y): the station is game Z.
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for z in cuts:
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:]+bm.edges[:]+bm.faces[:],
                               plane_co=(0, -z, 0), plane_no=(0, 1, 0))
    bm.faces.ensure_lookup_table()
    names = []
    for f in bm.faces:
        c = f.calc_center_median()
        names.append(choose(c.x, c.z, -c.y))
        f.smooth = True
    result = []
    for name in dict.fromkeys(names):
        part = bm.copy()
        part.faces.ensure_lookup_table()
        bmesh.ops.delete(part, geom=[f for f, n in zip(part.faces, names) if n != name], context='FACES')
        mesh = bpy.data.meshes.new(name)
        part.to_mesh(mesh)
        part.free()
        mesh.materials.clear()
        mesh.materials.append(mats[name])
        for poly in mesh.polygons:
            poly.material_index = 0
        if not mesh.uv_layers:
            mesh.uv_layers.new()
        mesh.uv_layers[0].data.foreach_set('uv', np.full(len(mesh.loops)*2, .5, np.float32))
        copy = bpy.data.objects.new(f'{ob.name}_{name}', mesh)
        bpy.context.collection.objects.link(copy)
        copy.parent = ob.parent
        result.append(copy)
    bm.free()
    bpy.data.objects.remove(ob)
    return result


def open_hand(g, mat, thick=1.0):
    """Relaxed left hand: four separated fingers that curl off the palm."""
    parts = []
    keys = [(.000, .000, .022, .025, .022), (.000, .004, .045, .034, .022),
            (.000, .006, .080, .056, .024), (.000, .004, .112, .060, .021),
            (.000, .002, .130, .050, .015)]
    parts.append(sweep(g, 'Palm', mat, keys, steps=4, n=20))
    # x, knuckle station, length, spread
    for x, z, length, spread in [(-.039, .124, .112, -.016), (-.013, .134, .128, -.004),
                                 (.014, .131, .122, .008), (.039, .120, .098, .022)]:
        w = .0158*thick
        path = [(x*.7, .004, z-.045, w*1.25), (x, .010, z, w*1.12),
                (x+spread*.45, .010, z+length*.40, w), (x+spread*.8, -.008, z+length*.67, w*.95),
                (x+spread, -.040, z+length*.82, w*.86)]
        parts.append(sweep(g, 'Finger', mat, path, steps=4, n=12))
        parts.append(ball(g, 'Tip', mat, path[-1][:3], w*.88, 12))
        parts.append(ball(g, 'Knuckle', mat, (x, .012, z), w*1.12, 12))
    thumb = [(-.028, -.004, .045, .025), (-.062, -.014, .076, .022),
             (-.079, -.036, .108, .0185), (-.076, -.058, .137, .0155)]
    parts.append(sweep(g, 'Thumb', mat, thumb, steps=4, n=12))
    parts.append(ball(g, 'ThumbTip', mat, thumb[-1][:3], .0154, 12))
    return parts


def traced(g, mat, chains, scale, centre, voxel=.0035, depth=.82):
    """Cast an icon in screen space from outline traces. Each chain is a list
    of circles (u, v, r) in pixels of an 8x blow-up of a reference frame, read by
    eye; only the numbers are used."""
    parts = []
    for chain in chains:
        keys = [((u-centre[0])*scale, (centre[1]-v)*scale, 0, r*scale*depth, r*scale) for u, v, r in chain]
        parts.append(sweep(g, 'Limb', mat, keys, axis=(0, 0, 1), steps=5, n=24))
        for x, y, z, w, h in keys:
            parts.append(ball(g, 'Joint', mat, (x, y, z), (h, h, w), 24))
    return moulded(parts, voxel, 3)


def frog_icon(piece, skin):
    """Two long fingers and a hanging thumb on a flat palm, each with a pad."""
    g = group(piece, 'Icon')
    mat = material(piece+'Skin', skin, .34)
    hand = traced(g, mat, [
        [(775, 128, 54), (725, 140, 50)],                                      # wrist knob
        [(710, 145, 64), (625, 172, 98), (530, 195, 82), (440, 212, 52)],      # palm
        [(470, 195, 54), (340, 228, 41), (236, 278, 34), (182, 326, 39), (150, 362, 54)],
        [(530, 215, 56), (425, 258, 41), (346, 314, 32), (298, 364, 39), (268, 400, 58)],
        [(640, 205, 84), (612, 290, 62), (582, 355, 49), (552, 420, 66), (538, 450, 82)],   # thumb
    ], .0003, (460, 300), depth=.72)
    for ob in regions(hand, [], lambda x, y, z: 'skin', {'skin': mat}):
        place(ob, Matrix.Identity(3), grid_frame())


def worn_fist(index, skin, style=''):
    """Our own fist casting from fighter_p1.glb, split into the option's surfaces."""
    global FIST_MESH
    if FIST_MESH is None:
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=str(OUT.parent/'fighter_p1.glb'))
        new = [ob for ob in bpy.data.objects if ob not in before]
        FIST_MESH = next(ob for ob in new if ob.type == 'MESH' and ob.parent and ob.parent.name == 'HandL'
                         and ob.name.startswith('Fist')).data.copy()
        for ob in new:
            bpy.data.objects.remove(ob)
    piece = f'Hand_{index:02d}'
    g = group(piece, 'HandL')
    base = material(piece+'Fist', skin, .34)
    cover = {'cuff': ('#151114', .4), 'glove': ('#171319', .34), 'wraps': ('#b3ab9a', .55),
             'nails': ('#251a2b', .36)}.get(style)
    mats = {'skin': base, 'cloth': material(piece+'Cover', *cover) if cover else base}
    # +x is the back of the left hand, -y runs to the knuckles.
    covered = {'cuff': lambda x, y: y > -.070 or (x > .012 and y > -.165), 'glove': lambda x, y: y > -.172,
               'wraps': lambda x, y: y > -.150, 'nails': lambda x, y: y > -.062}.get(style, lambda x, y: False)
    bm = bmesh.new()
    bm.from_mesh(FIST_MESH)
    planes = {'cuff': [('y', -.070), ('y', -.165), ('x', .012)], 'glove': [('y', -.172)],
              'wraps': [('y', -.150)], 'nails': [('y', -.062)]}.get(style, [])
    for axis, at in planes:
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:]+bm.edges[:]+bm.faces[:],
            plane_co=(at, 0, 0) if axis == 'x' else (0, 0, at), plane_no=(1, 0, 0) if axis == 'x' else (0, 0, 1))
    for name in ('skin', 'cloth'):
        part = bm.copy()
        drop = [f for f in part.faces if covered(f.calc_center_median().x, f.calc_center_median().z) != (name == 'cloth')]
        bmesh.ops.delete(part, geom=drop, context='FACES')
        if part.faces:
            mesh = bpy.data.meshes.new('Fist')
            part.to_mesh(mesh)
            while mesh.color_attributes:
                mesh.color_attributes.remove(mesh.color_attributes[0])
            while mesh.uv_layers:
                mesh.uv_layers.remove(mesh.uv_layers[0])
            mesh.uv_layers.new().data.foreach_set('uv', np.full(len(mesh.loops)*2, .5, np.float32))
            mesh.materials.clear()
            mesh.materials.append(mats[name])
            for f in mesh.polygons:
                f.material_index, f.use_smooth = 0, True
            ob = bpy.data.objects.new('Fist' if name == 'skin' else 'Cover', mesh)
            bpy.context.collection.objects.link(ob)
            ob.parent = g
        part.free()
    if style == 'glove':                                 # the argyle row across the back
        tree = BVHTree.FromBMesh(bm)
        white = material('FistDiamond', '#d5d0c8', .3)
        for z, y in ((-.052, -.128), (-.018, -.120), (.016, -.126)):
            hit = tree.ray_cast(Vector((.3, -z, y)), Vector((-1, 0, 0)))[0]
            if hit:
                sweep(g, 'Diamond', white, [(hit.x, y-.017, z, .001, .002), (hit.x+.0015, y, z, .0125, .0035),
                      (hit.x, y+.017, z, .001, .002)], axis=(0, 0, 1), steps=1, n=4)
    bm.free()
    return g


FIST_MESH = None


def studs(g, hand):
    """Four square studs on the knuckle band. They are placed as fractions of
    the icon's outline on screen, where reference shows them."""
    # The meshes are still in screen space; the grid undo sits on the object.
    points, faces = [], []
    for ob in hand:
        ob.data.calc_loop_triangles()
        first = len(points)
        points.extend(v.co.copy() for v in ob.data.vertices)
        faces.extend([first+i for i in t.vertices] for t in ob.data.loop_triangles)
    tree = BVHTree.FromPolygons(points, faces, all_triangles=True)
    left, right = min(p.x for p in points), max(p.x for p in points)
    low, high = min(p.z for p in points), max(p.z for p in points)
    white = material('StudWhite', '#ffffff', .22)
    half = .045*(right-left)
    for fx, fy in [(.664, .178), (.362, .310), (.465, .362), (.578, .427)]:
        x, y = left+fx*(right-left), high-fy*(high-low)
        hit = tree.ray_cast(Vector((x, -1, y)), Vector((0, 1, 0)))[0]
        assert hit, ('stud misses the hand', fx, fy)
        z = -hit.y
        corners = [(cos(.35+k*pi/2)*half*1.3, sin(.35+k*pi/2)*half) for k in range(4)]
        rows = [[(x+a*s, y+b*s, z+lift) for a, b in corners] for s, lift in ((1, -.002), (.88, .007), (.1, .009))]
        ob = surface(g, 'Stud', white, rows)
        for face in ob.data.polygons:
            face.use_smooth = False
        place(ob, Matrix.Identity(3), grid_frame())


def icon_hand(index, skin, style=''):
    piece = f'Hand_{index:02d}'
    g = group(piece, 'Icon')
    mats = {'skin': material(piece+'Skin', skin, .34)}
    mats['wrist'] = mats['skin']
    if style == 'cuff':
        mats['wrist'] = mats['cloth'] = material(piece+'Cuff', '#151114', .42)
    if style == 'glove':
        mats['cloth'] = material(piece+'Glove', '#171319', .36)
    if style == 'wraps':
        mats['cloth'] = material(piece+'Cloth', '#aaa497', .5)
    if style == 'nails':
        mats['nail'] = material(piece+'Nail', '#c4bab4', .25)
        mats['wrist'] = material(piece+'Wrist', '#251a2b', .34)
    hand = moulded(open_hand(g, mats['skin'], .9 if style == 'nails' else 1), .0042, 3)
    spans = {'cuff': (-1, .046), 'glove': (.02, .154), 'wraps': (.036, .128)}
    low, high = spans.get(style, (9, 9))
    cuts = [z for z in (low, high) if 0 < z < 1]

    def choose(x, y, z):
        if style == 'cuff' and x > -.045 and z < .070+1.1*x:
            return 'cloth'                        # the black runs up the back of the hand
        return 'cloth' if low < z < high and not (style == 'glove' and x < -.050 and z > .106) else 'skin'
    tree = BVHTree.FromObject(hand, bpy.context.evaluated_depsgraph_get())

    def top(x, z):
        return tree.ray_cast(Vector((x, -z, .2)), Vector((0, 0, -1)))[0].z
    made = regions(hand, cuts, choose, mats)
    made.append(ball(g, 'WristKnob', mats['wrist'], (0, 0, 0), .029, 20))
    if style == 'wraps':
        for z0, slant, w, h in [(.044, .012, .037, .030), (.064, -.014, .046, .030),
                                (.084, .016, .056, .028), (.104, -.010, .059, .025)]:
            ring = [(w*cos(a), .005+h*sin(a)*.95, z0+slant*cos(a), .0042, .0042)
                    for a in np.linspace(0, 2*pi, 17)]
            made.append(sweep(g, 'Band', mats['cloth'], ring, axis=(0, 0, 1), steps=2, n=8))
    if style == 'nails':
        for x, z, length, spread in [(-.039, .124, .112, -.016), (-.013, .134, .128, -.004),
                                     (.014, .131, .122, .008), (.039, .120, .098, .022)]:
            end = (x+spread, -.040, z+length*.82)
            made.append(sweep(g, 'Claw', mats['nail'], [(end[0], -.030, end[2]-.008, .0085, .005),
                (end[0]+spread*.15, -.050, end[2]+.010, .0062, .004),
                (end[0]+spread*.25, -.068, end[2]+.017, .0008, .0008)], steps=4, n=10))
    for ob in made:                       # reference shows the thumb below, nearest the viewer
        ob.data.transform(Matrix.Diagonal((-1, 1, 1, 1)))
        ob.data.flip_normals()
        place(ob, aim((-.89, -.42, .16), (-.25, .62, .74)), grid_frame())
    if style == 'glove':
        studs(g, made)


for args in [(0, '#977761'), (1, '#aeaaa9'), (2, '#4a3326'), (3, '#3f2a20', 'cuff'),
             (4, '#cc9a6c', 'glove'), (5, '#5e3418'), (6, '#573928', 'wraps'),
             (7, '#47364a', 'nails')]:
    icon_hand(*args)
frog_icon('Hand_08', '#598a1c')


# --- Hand_11: boxing glove ----------------------------------------------------
def glove(piece, joint, turn, size=1.14, node=None, spread=0):
    g = group(piece, joint)
    leather = bpy.data.materials.get('GloveLeather') or material('GloveLeather', '#84503e', .3)
    seam = bpy.data.materials.get('GloveSeam') or material('GloveSeam', '#4a1a14', .45)
    band = bpy.data.materials.get('GloveCuff') or material('GloveCuff', '#693020', .38)
    body = [sweep(g, 'Mitt', leather, [(0, 0, .050, .046, .044), (.004, -.004, .090, .068, .064),
                (.012, -.010, .145, .090, .087), (.014, -.008, .195, .094, .089),
                (.010, .010, .232, .078, .072), (.006, .026, .248, .044, .042)], steps=4, n=28),
            sweep(g, 'Thumb', leather, [(-.040, .020, .070, .034), (-.102-spread, .048, .112, .038),
                (-.112-1.5*spread, .058, .165, .035), (-.078-1.2*spread, .062, .198, .027)], steps=4, n=16),
            ball(g, 'ThumbTip', leather, (-.078-1.2*spread, .062, .198), .027, 14)]
    mitt = moulded(body, .0078, 3)
    made = regions(mitt, [], lambda x, y, z: 'leather', {'leather': leather})
    made.append(sweep(g, 'Cuff', band, [(0, 0, .016, .050, .048), (0, 0, .030, .057, .054),
        (0, 0, .062, .054, .051), (0, .001, .078, .050, .047)], steps=3, n=28))
    for z, w in [(.032, .0575), (.060, .0550)]:
        made.append(sweep(g, 'Stitch', seam, [(w*cos(a), w*.945*sin(a), z, .0022, .0022)
            for a in np.linspace(0, 2*pi, 25)], axis=(0, 0, 1), steps=2, n=6))
    # A welt round the edge of the mitt, sitting on the casting.
    tree = BVHTree.FromObject(made[0], bpy.context.evaluated_depsgraph_get())
    welt = []
    for a in np.linspace(-.5*pi+.25, 1.5*pi-.25, 40):
        z, x = .165+.11*sin(a), .13*cos(a)
        hit = tree.find_nearest(Vector((x+.012, -z, -.008)))[0]
        welt.append((hit.x, hit.z, -hit.y, .0028, .0028))
    made.append(sweep(g, 'Welt', seam, welt, axis=(0, 1, 0), steps=2, n=6))
    for ob in made:
        place(ob, Matrix.Diagonal((size,)*3) @ turn, node)


glove('Hand_11', 'HandL', aim((0, -1, 0), (0, 0, 1)))
mirror('Hand_11', 'HandL', 'HandR')


def glove_icon(piece):
    """The reference icon: wrist knob up and left, a round mitt hanging low and
    right, and the thumb hooked over it with a narrow slot between."""
    g = group(piece, 'Icon')
    leather = material(piece+'Leather', '#7d3d2b', .32)
    seam = material(piece+'Seam', '#35150f', .45)
    mitt = traced(g, leather, [
        [(172, 188, 66), (222, 232, 62), (270, 278, 82)],                      # wrist
        [(300, 290, 105), (400, 352, 156), (500, 428, 188), (592, 440, 172)],  # fist
        [(345, 250, 90), (445, 182, 84), (560, 160, 60), (654, 180, 56)],      # thumb
    ], .0003, (440, 350), depth=.86)
    made = regions(mitt, [], lambda x, y, z: 'leather', {'leather': leather})
    tree = BVHTree.FromObject(made[0], bpy.context.evaluated_depsgraph_get())
    for u, v in [(228, 238), (262, 270)]:                  # the laced cuff's two creases
        ring = []
        for a in np.linspace(-1.5, 1.5, 17):
            x, y, z = (u-440)*.0003, (350-v)*.0003, 0.
            d = Vector((.707*sin(a), .707*sin(a), cos(a)))  # screen right/up, then front
            aim_at = Vector((x, -z, y))
            out = Vector((d.x, -d.z, d.y))
            hit = tree.ray_cast(aim_at+out*.2, -out)[0]
            if hit:
                ring.append((hit.x, hit.z, -hit.y, .0022, .0022))
        made.append(sweep(g, 'Stitch', seam, ring, axis=(0, 0, 1), steps=2, n=6))
    for ob in made:
        place(ob, Matrix.Identity(3), grid_frame())


glove_icon('Hand_11')

# --- Hand_06 worn: cloth wraps laid over the donor fist ----------------------
g = worn_fist(6, '#7a5238', 'wraps')
cloth = material('WrapCloth', '#b3ab9a', .55)
FIST = [(-.034, 0, 0, .043, .042), (-.050, 0, .001, .047, .047), (-.070, -.001, .003, .055, .056),
        (-.090, -.004, .006, .065, .068), (-.108, -.008, .008, .074, .077)]


def fist_at(y):
    return [np.interp(y, [f[0] for f in FIST[::-1]], [f[i] for f in FIST[::-1]]) for i in range(1, 5)]


for y0, slant in [(-.043, .005), (-.060, -.007), (-.078, .008), (-.096, -.006)]:
    ring = []
    for a in np.linspace(0, 2*pi, 33):
        y = y0+slant*sin(a)
        cx, cz, rx, rz = fist_at(y)
        ring.append((cx+(rx+.0015)*sin(a), y, cz+(rz+.0015)*cos(a), .012, .0032))
    sweep(g, 'Wrap', cloth, ring, axis=(0, 1, 0), steps=1, n=8)
mirror('Hand_06', 'HandL', 'HandR')
for args in [(3, '#5a3c30', 'cuff'), (4, '#a87650', 'glove'), (7, '#6b5570', 'nails'), (8, '#527a22')]:
    worn_fist(*args)
    mirror(f'Hand_{args[0]:02d}', 'HandL', 'HandR')

export('hands')
