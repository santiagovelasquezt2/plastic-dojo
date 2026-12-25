"""Editor feet, Foot_00..15. Long, low feet on a slim ankle.

Organic bodies are blocked out from sections and toes, then fused with a voxel
remesh so that ankle, heel and instep read as one moulded piece. Shoes are
cross-section shells; laces, straps and panels ride on the same sections.
The floor is y -.188 and the ankle ball stays on the origin.
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from lib import *
from mathutils import Matrix

start()
FLOOR = -.188
_mats = {}


def mat(name, color, roughness=.34):
    if name not in _mats:
        _mats[name] = material(name, color, roughness)
    return _mats[name]


# ---- sections along the foot ------------------------------------------------
# A key is (z, cx, half width, top, bottom). Negative x is the inner side of
# the left foot.
def at(keys, z):
    zs = [k[0] for k in keys]
    return [float(np.interp(z, zs, [k[i] for k in keys])) for i in range(1, 5)]


def section(cx, hw, top, bottom, a, grow=0.0, flat=.55):
    """Point at angle a of a foot cross-section; 0 is the top, +pi/2 outer side."""
    mid = bottom+(top-bottom)*.38
    s, c = sin(a), cos(a)
    x = cx+(hw+grow)*math.copysign(abs(s)**.82, s)
    if c >= 0:
        y = mid+(top+grow-mid)*abs(c)**.82
    else:
        y = mid-(mid-bottom)*abs(c)**flat
    return x, max(y, FLOOR)


def smooth_keys(keys, steps=3):
    return [tuple(float(v) for v in row) for row in spline(keys, steps)]


def body(parent, material_, keys, name='Body', grow=0.0, n=28, flat=.55):
    rows = []
    for z, cx, hw, top, bottom in smooth_keys(keys):
        rows.append([(*section(cx, hw, top, bottom, (i/n)*2*pi-pi, grow, flat), z) for i in range(n)])
    return surface(parent, name, material_, rows)


def shell(parent, material_, keys, z0, z1, a0, a1, grow=.003, name='Panel', nz=14, na=14, thick=.003, taper=1.0):
    """A raised patch lying on the sections: toe caps, side panels, tongues."""
    rows = []
    for t, z in zip(np.linspace(0, 1, nz), np.linspace(z0, z1, nz)):
        cx, hw, top, bottom = at(keys, z)
        k, mid = 1+(taper-1)*t, (a0+a1)/2
        rows.append([(*section(cx, hw, top, bottom, mid+(a-mid)*k, grow), float(z))
                     for a in np.linspace(a0, a1, na)])
    return surface(parent, name, material_, rows, closed=False, caps=False, thickness=thick)


def band(parent, material_, keys, z, width, height, a0=-1.75, a1=1.75, grow=.004, slant=0.0, name='Strap'):
    """A strap or lace over the instep, from angle a0 to a1."""
    points = []
    for t in np.linspace(0, 1, 9):
        a = a0+(a1-a0)*t
        zz = z+slant*(t-.5)
        cx, hw, top, bottom = at(keys, zz)
        x, y = section(cx, hw, top, bottom, a, grow)
        points.append((x, y, zz, width, height))
    return sweep(parent, name, material_, points, axis=(0, 0, 1), steps=2, n=8)


def sole(parent, material_, keys, y0=FLOOR, y1=-.170, grow=.004, name='Sole'):
    rows = []
    n = 32
    ks = smooth_keys(keys)
    for k, (z, cx, hw, *_) in enumerate(ks):
        w = hw+grow
        row = []
        for i in range(n):
            a = (i/n)*2*pi-pi
            s, c = sin(a), cos(a)
            row.append((cx+w*math.copysign(abs(s)**.5, s), (y0+y1)/2+(y1-y0)/2*math.copysign(abs(c)**.5, c), z))
        rows.append(row)
    return surface(parent, name, material_, rows)


# ---- fusing -----------------------------------------------------------------
def fuse(parts, material_, voxel=.0032, smooth=6, target=2600, name='Skin'):
    bpy.ops.object.select_all(action='DESELECT')
    for ob in parts:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    if len(parts) > 1:
        bpy.ops.object.join()
    ob = parts[0]
    mod = ob.modifiers.new('Remesh', 'REMESH')
    mod.mode, mod.voxel_size = 'VOXEL', voxel
    mod = ob.modifiers.new('Soft', 'SMOOTH')
    mod.factor, mod.iterations = .6, smooth

    def apply():
        dg = bpy.context.evaluated_depsgraph_get()
        old = ob.data
        ob.data = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
        ob.modifiers.clear()
        bpy.data.meshes.remove(old)
    apply()
    if len(ob.data.vertices) > target:
        ob.modifiers.new('Thin', 'DECIMATE').ratio = target/len(ob.data.vertices)
        apply()
    ob.data.materials.clear()
    ob.data.materials.append(material_)
    while ob.data.uv_layers:
        ob.data.uv_layers.remove(ob.data.uv_layers[0])
    layer = ob.data.uv_layers.new()
    co = [(0.5+v.co.x, 0.5+v.co.y) for v in ob.data.vertices]
    layer.data.foreach_set('uv', np.array([co[l.vertex_index] for l in ob.data.loops], np.float32).ravel())
    for f in ob.data.polygons:
        f.use_smooth = True
    ob.name = name
    return ob


def ankle(parent, material_, low=-.135, r=1.0):
    """Slim leg of the foot, from under the ball down into the heel."""
    return loft(parent, 'Ankle', material_, [
        (low, .037*r, .048*r, 0, .002), (-.105, .035*r, .043*r, 0, -.006), (-.07, .031*r, .036*r, 0, -.005),
        (-.035, .030*r, .033*r, 0, -.002), (-.012, .027*r, .029*r)], 3, 24)


def knob(parent, material_, radius=.0395):
    """Covers the donor's ankle ball so that it takes the part's colour."""
    ball(parent, 'AnkleKnob', material_, (0, 0, 0), radius, 18)


# ---- bare feet ---------------------------------------------------------------
BARE = [(-.066, .000, .016, -.150, -.180), (-.052, .000, .036, -.114, FLOOR), (-.020, .000, .041, -.090, FLOOR),
        (.020, -.001, .041, -.090, FLOOR), (.060, .000, .045, -.115, FLOOR), (.100, .001, .054, -.140, FLOOR),
        (.130, .001, .056, -.152, FLOOR), (.146, .000, .046, -.163, -.186)]
# (x, tip z, radius): big toe inside, little toe outside and set back.
TOES = [(-.033, .200, .0185), (-.004, .192, .0125), (.018, .183, .0118), (.038, .171, .0112), (.054, .156, .0100)]


def bare(g, skin, tendons=True):
    parts = [body(g, skin, BARE), ankle(g, skin, -.135)]
    for i, (x, tip, r) in enumerate(TOES):
        base = x*.82
        parts.append(sweep(g, 'Toe', skin, [
            (base, -.170, .115, r*1.0, r*1.1), (x*.95, FLOOR+r*1.18, tip-.040, r*.86, r*.92),
            (x, FLOOR+r*1.02, tip-.015, r*.98, r*.98), (x, FLOOR+r*.9, tip-r*.35, r*.55, r*.55)],
            steps=4, n=12))
    if tendons:
        for x, z in [(-.026, .125), (-.004, .12), (.017, .11), (.035, .10)]:
            cx, hw, top, bottom = at(BARE, z)
            parts.append(sweep(g, 'Tendon', skin, [
                (x*.25, -.103, .022, .006, .006), (x*.65, at(BARE, .072)[2]-.0055, .072, .0045, .0045),
                (x, top-.005, z, .0042, .0042), (x, -.168, .15, .004, .004)], steps=4, n=8))
    for x, y, z in [(-.024, -.082, -.008), (.025, -.094, -.014)]:
        parts.append(ball(g, 'AnkleBone', skin, (x, y, z), (.011, .016, .013), 12))
    parts.append(ball(g, 'Heel', skin, (0, -.157, -.038), (.035, .030, .032), 16))
    fuse(parts, skin, .0026, 4, 3200)


# ---- sock-like boot -----------------------------------------------------------
BOOT = [(-.066, .000, .016, -.150, -.180), (-.050, .000, .038, -.105, FLOOR), (-.020, .000, .044, -.076, FLOOR),
        (.022, .000, .044, -.076, FLOOR), (.065, .000, .047, -.108, FLOOR), (.108, .000, .053, -.133, FLOOR),
        (.150, -.001, .052, -.142, FLOOR), (.180, -.003, .040, -.150, -.186), (.198, -.005, .017, -.163, -.182)]


def sock(g, skin, split=True, keys=BOOT):
    parts = [body(g, skin, keys), ankle(g, skin, -.13, 1.34)]   # one thick sock up to the ball
    ob = fuse(parts, skin, .0032, 8, 2600)
    if split:
        # tabi notch: a shallow groove between the big toe and the rest
        for v in ob.data.vertices:
            x, z, y = v.co.x, -v.co.y, v.co.z
            if z > .14:
                k = math.exp(-((x+.014)/.0045)**2)*min(1, (z-.14)/.035)
                v.co.y += .014*k*max(0, min(1, (z-.175)/.02))
                v.co.z -= .009*k*max(0, min(1, (y+.175)/.02))
    return ob


# ---- the sixteen ----------------------------------------------------------------
def foot(index, build):
    name = f'Foot_{index:02d}'
    g = group(name, 'FootL')
    build(g)
    # Reference's feet are broad: widen below the heel and leave the neck slim.
    for ob in g.children:
        if not ob.name.startswith('AnkleKnob'):
            for v in ob.data.vertices:
                t = max(0, min(1, (-.075-v.co.z)/.06))
                v.co.x *= 1+.22*t*t*(3-2*t)
    mirror(name, 'FootL', 'FootR')
    icon = group(name, 'Icon')
    # The editor shows the grid at yaw -1, pitch .18. Reference looks down harder.
    editor = Matrix.Rotation(-1.0, 3, 'Y') @ Matrix.Rotation(.18, 3, 'X')
    want = Matrix.Rotation(.70, 3, 'X') @ Matrix.Rotation(-1.08, 3, 'Y')
    turn = editor.transposed() @ want
    to_godot = Matrix(((1, 0, 0), (0, 0, 1), (0, -1, 0)))
    in_blender = (to_godot.transposed() @ turn @ to_godot).to_4x4()
    for ob in list(g.children):
        copy = bpy.data.objects.new(ob.name, ob.data.copy())
        bpy.context.collection.objects.link(copy)
        copy.parent = icon
        # Reference's grid shows a shorter neck under the ball than the worn rig
        # allows, so the thumbnail alone is squashed above the heel.
        if ob.name.startswith('AnkleKnob'):
            for v in copy.data.vertices:
                v.co *= .8
                v.co.z -= .054
        else:
            for v in copy.data.vertices:
                if v.co.z > -.11:
                    v.co.z = -.11+(v.co.z+.11)*.58
                v.co.x *= .82                         # reference's grid feet are long and slim
                v.co.y *= 1.10
        copy.data.transform(in_blender)
    # In the case reference's foot is .106 m across, broader than its thumbnail.
    for side in 'LR':
        for ob in bpy.data.objects[f'{name}__Foot{side}'].children:
            if not ob.name.startswith('AnkleKnob'):
                for v in ob.data.vertices:
                    t = max(0, min(1, (-.05-v.co.z)/.07))
                    v.co.x *= 1+.30*t*t*(3-2*t)


def slipper(g):
    canvas, skin = mat('Canvas', '#29252d', .42), mat('SlipperSkin', '#b98c6c')
    inner = [(z, cx, hw*.84, top, bot+.012) for z, cx, hw, top, bot in BOOT]
    fuse([body(g, skin, inner), ankle(g, skin, -.135, .98)], skin, .0032, 6, 1400)
    upper = [(-.070, 0, .020, -.125, -.180), (-.054, 0, .042, -.082, FLOOR), (-.022, 0, .048, -.082, FLOOR),
             (.018, 0, .047, -.108, FLOOR), (.050, 0, .050, -.092, FLOOR), (.090, 0, .056, -.112, FLOOR),
             (.135, -.001, .058, -.133, FLOOR), (.175, -.002, .050, -.147, FLOOR), (.203, -.004, .025, -.163, -.182)]
    fuse([body(g, canvas, upper)], canvas, .0032, 5, 1800, 'Upper')
    sole(g, mat('SlipperSole', '#141117', .4), upper[:], FLOOR, -.174, .0035)
    shell(g, skin, upper, -.004, .066, -.62, .62, .0018, 'Instep', 14, 10, taper=.2)
    band(g, mat('SlipperSole', '#141117'), upper, .070, .004, .003, -.9, .9, .001, name='Lip')
    knob(g, skin)


SHOE = [(-.070, 0, .020, -.128, -.180), (-.054, 0, .040, -.092, FLOOR), (-.022, 0, .045, -.072, FLOOR),
        (.018, 0, .044, -.078, FLOOR), (.060, 0, .046, -.108, FLOOR), (.105, 0, .052, -.130, FLOOR),
        (.150, -.002, .046, -.145, FLOOR), (.185, -.005, .028, -.157, -.186), (.212, -.008, .008, -.170, -.182)]


def pointed(g, leather, collar, knob_mat, stocking):
    parts = [body(g, leather, SHOE), loft(g, 'Top', leather, [
        (-.13, .036, .046), (-.085, .035, .040, 0, -.002), (-.058, .034, .037, 0, -.002)], 3, 24)]
    fuse(parts, leather, .0032, 6, 2400, 'Upper')
    loft(g, 'Collar', collar, [(-.064, .0362, .039, 0, -.002), (-.056, .0362, .039, 0, -.002),
                               (-.051, .033, .036, 0, -.002)], 2, 28)
    loft(g, 'Stocking', stocking, [(-.075, .028, .030), (-.012, .024, .025)], 1, 20)
    sole(g, collar, SHOE, FLOOR, -.176, .0015)
    knob(g, knob_mat)


def strap_sandal(g):
    skin, black = mat('SandalSkin', '#aea1a4'), mat('SandalBlack', '#1c161a', .4)
    lifted = [(z*.94, cx, hw*.92, top+.010, min(bot+.022, top)) for z, cx, hw, top, bot in BARE]
    parts = [body(g, skin, lifted), ankle(g, skin, -.125)]
    for x, tip, r in TOES:
        parts.append(sweep(g, 'Toe', skin, [(x*.8, -.150, .105, r), (x*.95, -.1665+r*.2, tip-.042, r*.82),
                                             (x, -.1665+r*.1, tip-.016, r*.88)], steps=4, n=10))
    fuse(parts, skin, .0028, 5, 2600)
    plate = [(-.074, 0, .026, 0, 0), (-.054, 0, .046, 0, 0), (0, 0, .048, 0, 0), (.06, 0, .054, 0, 0),
             (.13, 0, .064, 0, 0), (.18, -.004, .054, 0, 0), (.205, -.008, .025, 0, 0)]
    sole(g, black, plate, FLOOR, -.164, 0)
    for ob in g.children:                 # sole, post and straps merge under this name
        if ob.name.startswith('Sole'):
            ob.name = 'StrapSole'
    for side in (-1, 1):
        sweep(g, 'Thong', black, [(-.014, -.140, .150, .0055), (-.006+side*.022, -.122, .105, .008),
                                   (side*.047, -.135, .070, .009), (side*.052, -.166, .052, .008)],
              axis=(0, 0, 1), steps=5, n=8)
    sweep(g, 'StrapPost', black, [(-.014, -.170, .150, .005), (-.014, -.138, .150, .005)], steps=2, n=8)
    knob(g, skin)


def slide(g):
    navy, strap, rubber = mat('NavyBoot', '#171a3c', .36), mat('NavyStrap', '#222752', .32), mat('NavySole', '#1d2148', .42)
    # A long low wedge: thick flat sole, slope from the toes straight up to a slim neck.
    keys = [(-.060, 0, .020, -.128, -.168), (-.044, 0, .038, -.098, -.168), (-.012, 0, .041, -.076, -.168),
            (.030, 0, .042, -.092, -.168), (.080, 0, .046, -.118, -.168), (.130, 0, .049, -.138, -.168),
            (.172, -.002, .042, -.150, -.168), (.192, -.004, .020, -.160, -.168)]
    fuse([body(g, navy, keys), ankle(g, navy, -.11, .92)], navy, .0032, 7, 2400)
    plate = [(-.092, 0, .026, 0, 0), (-.070, 0, .046, 0, 0), (0, 0, .050, 0, 0), (.08, 0, .054, 0, 0),
             (.15, 0, .056, 0, 0), (.205, -.004, .044, 0, 0), (.236, -.008, .018, 0, 0)]
    sole(g, rubber, plate, FLOOR, -.158, 0)
    band(g, strap, keys, .098, .015, .007, -1.65, 1.65, .004, .012)
    knob(g, navy, .033)


def plain_sock(color, name, roughness=.32):
    def build(g):
        skin = mat(name, color, roughness)
        sock(g, skin)
        knob(g, skin)
    return build


def bare_foot(color, name):
    def build(g):
        skin = mat(name, color, .36)
        bare(g, skin)
        knob(g, skin)
    return build


def shoe_boot(g):
    black, fold, trim = mat('Boot', '#19141d', .32), mat('BootCuff', '#1f1924', .4), mat('BootStrap', '#2a2430', .28)
    keys = [(-.070, 0, .022, -.130, -.180), (-.054, 0, .042, -.090, FLOOR), (-.020, 0, .048, -.066, FLOOR),
            (.025, 0, .048, -.078, FLOOR), (.070, 0, .051, -.110, FLOOR), (.125, 0, .057, -.130, FLOOR),
            (.180, -.002, .056, -.142, FLOOR), (.196, -.003, .052, -.146, FLOOR)]
    # One boot: a straight shaft in line with the heel that closes round the shin.
    parts = [body(g, black, keys, flat=.3), loft(g, 'Shaft', black, [
        (-.14, .048, .066, 0, .000), (-.09, .049, .063, 0, -.004), (-.05, .050, .061, 0, -.008),
        (-.01, .051, .061, 0, -.011), (.026, .052, .062, 0, -.013), (.034, .045, .054, 0, -.013),
        (.030, .034, .038, 0, -.008)], 3, 24)]
    fuse(parts, black, .0036, 4, 2800, 'Upper')
    sweep(g, 'Cuff', fold, [(.0530*sin(a), .022, -.013+.0630*cos(a), .010, .004) for a in np.linspace(-pi, pi, 25)],
          axis=(0, 1, 0), steps=1, n=8, caps=False)
    sole(g, trim, keys, FLOOR, -.171, .005)
    band(g, trim, keys, .058, .017, .0055, -1.7, 1.7, .004)
    band(g, trim, keys, .092, .006, .003, -1.5, 1.5, .002, name='Stitch')


def frog(g):
    green = mat('Frog', '#3f7714', .27)
    # Long flat webbed foot: a low instep that spreads into four stubby toes.
    keys = [(-.052, 0, .016, -.150, -.178), (-.035, 0, .030, -.128, FLOOR), (0, 0, .033, -.120, FLOOR),
            (.050, 0, .036, -.146, FLOOR), (.110, 0, .050, -.160, FLOOR), (.165, 0, .062, -.168, FLOOR),
            (.195, 0, .058, -.174, -.187)]
    parts = [body(g, green, keys), loft(g, 'Ankle', green, [
        (-.15, .032, .042), (-.11, .028, .035), (-.05, .025, .028), (-.012, .022, .023)], 3, 24)]
    for x, z, r in [(-.056, .232, .0170), (-.020, .256, .0185), (.020, .250, .0180), (.055, .222, .0165)]:
        parts.append(sweep(g, 'Toe', green, [(x*.7, -.172, .14, .015, .012), (x*.9, -.174, .185, .014, .012),
                                              (x, FLOOR+r*.9, z-.012, r*.95, r*.85)], steps=5, n=12))
        parts.append(ball(g, 'Pad', green, (x, FLOOR+r*.85, z), (r, r*.85, r*1.15), 14))
    fuse(parts, green, .0028, 4, 3400)
    knob(g, green, .0395)


def sneaker(g):
    blue, red = mat('SneakBlue', '#2334a2', .36), mat('SneakRed', '#a3141f', .34)
    white, pale = mat('SneakWhite', '#e6e2e4', .4), mat('SneakToe', '#c4b9bd', .36)
    skin = mat('SneakSkin', '#8b5a41', .36)
    keys = [(-.070, 0, .022, -.122, -.175), (-.054, 0, .043, -.084, -.172), (-.020, 0, .048, -.070, -.172),
            (.022, 0, .049, -.076, -.172), (.065, 0, .051, -.101, -.172), (.112, 0, .056, -.124, -.172),
            (.155, -.001, .055, -.134, -.172), (.185, -.003, .044, -.145, -.172), (.205, -.004, .020, -.160, -.170)]
    fuse([body(g, blue, keys, flat=.3)], blue, .0032, 4, 2200, 'Upper')
    for a0, a1 in [(.65, 2.1), (-2.1, -.65)]:
        shell(g, red, keys, -.052, .135, a0, a1, .0025, 'Side', 22, 10)
    shell(g, pale, keys, .148, .203, -2.0, 2.0, .003, 'ToeCap', 14, 24)
    shell(g, white, keys, .030, .140, -.36, .36, .0025, 'Throat', 16, 8)
    for k, z in enumerate([.040, .062, .084, .106, .126]):
        band(g, white, keys, z, .0042, .0036, -.50, .50, .0065, .020 if k % 2 else -.020, 'Lace')
    for k, z in enumerate([.050, .072, .095, .117]):
        band(g, blue, keys, z, .0035, .003, -.44, .44, .0062, 0, 'Gap')
    loft(g, 'Collar', blue, [(-.090, .037, .045), (-.066, .037, .041), (-.055, .0355, .039)], 3, 28)
    loft(g, 'Sock', skin, [(-.08, .028, .030), (-.012, .024, .025)], 1, 20)
    sole(g, white, keys, FLOOR, -.162, .004)
    sole(g, red, keys, -.173, -.169, .0052, name='Stripe')
    knob(g, skin)


def low_shoe(g):
    black, sock_, edge = mat('LowBlack', '#161319', .3), mat('LowSock', '#b9b1b1', .5), mat('LowSole', '#bdb3b4', .4)
    keys = [(-.068, 0, .022, -.130, -.178), (-.052, 0, .042, -.100, -.176), (-.020, 0, .047, -.104, -.176),
            (.018, 0, .048, -.110, -.176), (.060, 0, .050, -.098, -.176), (.108, 0, .056, -.112, -.176),
            (.150, -.001, .056, -.128, -.176), (.182, -.002, .047, -.142, -.176), (.204, -.003, .022, -.160, -.174)]
    fuse([body(g, black, keys)], black, .0032, 5, 2200, 'Upper')
    fuse([ankle(g, sock_, -.135, 1.05), body(g, sock_, [(-.03, 0, .030, -.098, -.15), (.02, 0, .032, -.096, -.15),
                                                        (.055, 0, .028, -.110, -.15)])],
         sock_, .0032, 5, 1200, 'Sock')
    shell(g, sock_, keys, .004, .082, -.66, .66, .0018, 'Tongue', 14, 10, taper=.18)
    sole(g, edge, keys, FLOOR, -.170, .003)
    knob(g, sock_)


foot(0, slipper)
foot(1, bare_foot('#b08b64', 'PaleBare'))
foot(2, lambda g: pointed(g, mat('Brown', '#453129', .34), mat('BrownDark', '#2b1e1a'), mat('BrownKnob', '#3a2721'),
                          mat('BrownKnob', '#3a2721')))
foot(3, strap_sandal)
foot(4, bare_foot('#69432f', 'DarkBare'))
foot(5, lambda g: pointed(g, mat('Black', '#141117', .3), mat('BlackDark', '#0c0a0e'), mat('BlackSkin', '#7b4f37'),
                          mat('BlackSkin', '#7b4f37')))
foot(6, slide)
foot(7, plain_sock('#b0a5a9', 'PaleSock', .36))
foot(8, bare_foot('#835f52', 'TanBare'))
foot(9, plain_sock('#343136', 'Charcoal'))
foot(10, plain_sock('#33528a', 'BlueSock', .26))
foot(11, bare_foot('#94713f', 'GoldBare'))
foot(12, shoe_boot)
foot(13, frog)
foot(14, sneaker)
foot(15, low_shoe)
export('feet')
