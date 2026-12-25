"""Eyewear and face masks (Eyes_01, _02, _03, _07), all on joint Head.

Each mask is one moulded shell: an outline with eye holes, triangulated and
lifted onto a face surface. ENV is the front envelope of the five editor heads
(largest z over P1-P4 and Bao), so one mask clears every face.
"""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
from lib import *
import bmesh
from mathutils import Matrix
from mathutils.geometry import delaunay_2d_cdt
start()

XS = [0, .03, .06, .09, .12, .145, .17]
ENV = {
    -.02: [.075, .07, .05, .02, -.01, -.04, -.06],
    .00: [.105, .095, .075, .05, .02, -.02, -.05],
    .02: [.133, .127, .107, .07, .035, 0, -.04],
    .04: [.142, .139, .127, .106, .06, .02, -.02],
    .06: [.132, .128, .118, .118, .078, .03, -.01],
    .085: [.140, .134, .120, .120, .090, .045, 0],
    .11: [.174, .165, .137, .125, .098, .050, 0],
    .13: [.172, .158, .140, .130, .098, .055, .005],
    .15: [.168, .153, .140, .125, .093, .056, .008],
    .175: [.168, .164, .140, .123, .096, .061, .01],
    .20: [.167, .167, .160, .138, .104, .076, .02],
    .23: [.157, .153, .144, .128, .101, .072, .02],
    .26: [.152, .148, .138, .120, .092, .058, .01],
    .30: [.136, .130, .117, .094, .055, .02, -.03],
    .34: [.098, .089, .067, .040, 0, -.04, -.07],
    .37: [.050, .040, .020, -.01, -.04, -.07, -.09],
}
YS = list(ENV)
TABLE = np.array(list(ENV.values()))


def env(x, y):
    """Envelope, box filtered so that the shells stay smooth."""
    total = 0
    for dx in (-.012, 0, .012):
        for dy in (-.012, 0, .012):
            column = [np.interp(abs(x+dx), XS, row) for row in TABLE]
            total += np.interp(y+dy, YS, column)
    return total/9


def loop(keys, steps=5):
    """Closed Catmull-Rom curve through 2D points."""
    n, out = len(keys), []
    for i in range(n):
        a, b, c, d = (np.array(keys[(i+k-1) % n], float) for k in range(4))
        for s in range(steps):
            t = s/steps
            out.append(.5*(2*b+(c-a)*t+(2*a-5*b+4*c-d)*t*t+(3*b-a-3*c+d)*t**3))
    return out


def inside(p, poly):
    hit = False
    for a, b in zip(poly, poly[1:]+poly[:1]):
        if (a[1] > p[1]) != (b[1] > p[1]) and p[0] < a[0]+(p[1]-a[1])*(b[0]-a[0])/(b[1]-a[1]):
            hit = not hit
    return hit


def shell(parent, name, mat, outline, holes, zf, step=.007, thickness=.006):
    loops = [outline]+holes
    points, edges = [], []
    for ring in loops:
        first = len(points)
        points += [(float(p[0]), float(p[1])) for p in ring]
        edges += [(first+i, first+(i+1) % len(ring)) for i in range(len(ring))]
    boundary = np.array(points)
    low, high = np.min(outline, 0), np.max(outline, 0)
    for j, y in enumerate(np.arange(low[1], high[1], step*.866)):
        for x in np.arange(low[0]+(j % 2)*step/2, high[0], step):
            p = (float(x), float(y))
            if (inside(p, outline) and not any(inside(p, h) for h in holes)
                    and np.min(np.hypot(*(boundary-p).T)) > step*.55):
                points.append(p)
    verts, _, faces = delaunay_2d_cdt([Vector(p) for p in points], edges, [], 0, 1e-7)[:3]
    keep = []
    for f in faces:
        c = sum((verts[i] for i in f), Vector((0, 0)))/len(f)
        if inside(c, outline) and not any(inside(c, h) for h in holes):
            keep.append(list(f))
    used = sorted({i for f in keep for i in f})
    index = {old: new for new, old in enumerate(used)}
    xy = [(verts[i].x, verts[i].y) for i in used]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([(x, -zf(x, y), y) for x, y in xy], [], [[index[i] for i in f] for f in keep])
    mesh.materials.append(mat)
    layer = mesh.uv_layers.new()
    for poly in mesh.polygons:
        poly.use_smooth = True
        for li in poly.loop_indices:
            x, y = xy[mesh.loops[li].vertex_index]
            layer.data[li].uv = (x/.4+.5, y/.4)
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(ob)
    ob.parent = parent
    solid = ob.modifiers.new('Wall', 'SOLIDIFY')
    solid.thickness = thickness
    solid.offset = -1
    ob.data = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    ob.modifiers.clear()
    return ob


def gauss(d, width):
    return math.exp(-(d/width)**2)


def bump(x, y, cx, cy, rx, ry):
    return math.exp(-((x-cx)/rx)**2-((y-cy)/ry)**2)


def ridge(x, y, line, width):
    """Height 0..1 of a rounded ridge along a 2D polyline, mirrored in x."""
    p = np.array((abs(x), y))
    best = 9
    for a, b in zip(line, line[1:]):
        a, b = np.array(a), np.array(b)
        t = np.clip((p-a).dot(b-a)/(b-a).dot(b-a), 0, 1)
        best = min(best, np.linalg.norm(p-a-(b-a)*t))
    return gauss(best, width)


def line(parent, name, mat, zf, path, h=.0035, lift=.0012, depth=.0022, taper=True):
    """A painted stroke, built as a thin raised strip on the surface."""
    n = len(path)
    keys = [(x, y, zf(x, y)+lift, depth, h*(.45 if taper and i in (0, n-1) else 1))
            for i, (x, y) in enumerate(path)]
    sweep(parent, name, mat, keys, axis=(0, 0, 1), steps=5, n=8)


def icon(piece, yaw, keep=lambda p: True):
    """Turned copy for the grid, which reference shows nearer three-quarter."""
    target = group(piece, 'Icon')
    for ob in list(bpy.data.objects[f'{piece}__Head'].children):
        copy = bpy.data.objects.new(ob.name, ob.data.copy())
        bpy.context.collection.objects.link(copy)
        copy.parent = target
        bm = bmesh.new()
        bm.from_mesh(copy.data)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not keep(v.co)], context='VERTS')
        bm.to_mesh(copy.data)
        bm.free()
        copy.data.transform(Matrix.Rotation(yaw, 4, 'Z'))


def both(points):
    """Mirror a right-half outline (top centre to bottom centre) into a loop."""
    return points+[(-x, y) for x, y in points[-2:0:-1]]


def almond(cx, cy, w, h, slant):
    s = 1 if cx > 0 else -1
    pts = [(-w, -.1*h), (-.45*w, .85*h), (.2*w, h), (w, .25*h), (.4*w, -.8*h), (-.35*w, -h)]
    return loop([(cx+s*a, cy+b+a*slant) for a, b in pts], 4)


# --- Eyes_01: black moulded Venetian domino -----------------------------------
black = material('DominoBlack', '#1b191d', .27)
g = group('Eyes_01', 'Head')
outline = loop(both([(0, .222), (.028, .238), (.07, .252), (.115, .242), (.148, .218),
    (.147, .165), (.132, .124), (.100, .112), (.070, .116), (.048, .108), (.036, .087),
    (.018, .079), (0, .085)]))


def domino(x, y):
    z = env(x, y)+.0065
    z += .017*gauss(x, .017)*np.interp(y, [.08, .10, .135, .19, .23], [.75, 1, .7, .3, 0])
    z += .006*ridge(x, y, [(.012, .196), (.05, .212), (.09, .212), (.128, .198)], .012)
    z += .004*bump(abs(x), y, .03, .100, .012, .012)
    z -= .005*bump(abs(x), y, .064, .174, .034, .022)
    return z


shell(g, 'Domino', black, outline, [almond(s*.063, .173, .030, .0135, .12) for s in (-1, 1)],
      domino, .0058, .006)
for s in (-1, 1):
    rim = [(s*(.063+.033*cos(a)), .173+.0165*sin(a)+s*.033*cos(a)*.12*s) for a in np.linspace(0, 2*pi, 17)]
    line(g, 'EyeRim', black, domino, rim, .003, .0005, .0035, False)
icon('Eyes_01', -.22)

# --- Eyes_02: purple scowling oni face ----------------------------------------
purple = material('OniPurple', '#412678', .27)
pale = material('OniWear', '#8566b0', .3)
dark = material('OniHollow', '#12081f', .45)
g = group('Eyes_02', 'Head')
outline = loop(both([(0, .325), (.045, .345), (.105, .325), (.142, .275), (.154, .215),
    (.148, .150), (.130, .092), (.100, .045), (.058, .002), (0, -.016)]))
BROW = [(.008, .196), (.035, .213), (.072, .232), (.112, .237)]
MOUTH = [(0, .083), (.028, .080), (.052, .065), (.070, .043)]


def oni(x, y):
    a = abs(x)
    z = env(x, y)+.008
    z += .026*ridge(x, y, BROW, .0135)
    z += .007*ridge(x, y, [(.012, .236), (.05, .262), (.10, .266)], .011)
    z -= .020*bump(a, y, .064, .185, .034, .017)
    z += .010*ridge(x, y, [(.028, .156), (.07, .152), (.108, .172), (.12, .2)], .010)
    z += .024*gauss(x, .017)*np.interp(y, [.10, .122, .14, .18, .21], [0, 1, .85, .35, 0])
    z += .016*bump(a, y, .029, .120, .014, .012)
    z += .012*bump(a, y, .083, .128, .028, .024)
    z -= .012*ridge(x, y, [(.028, .140), (.056, .108), (.092, .082), (.098, .058)], .0085)
    z += .012*ridge(x, y, [(a_, b+.015) for a_, b in MOUTH], .0085)
    z -= .012*ridge(x, y, MOUTH, .0055)
    z += .009*ridge(x, y, [(a_, b-.017) for a_, b in MOUTH], .009)
    z += .012*bump(x, y, 0, .022, .040, .022)
    z += .006*bump(a, y, .0, .235, .011, .028)
    return z


eyes = []
for s in (-1, 1):
    pts = [(.018, .175), (.040, .192), (.070, .203), (.104, .204), (.098, .183), (.068, .171), (.038, .169)]
    eyes.append(loop([(s*a, b) for a, b in pts], 4))
shell(g, 'OniFace', purple, outline, eyes, oni, .0064, .007)
for s in (-1, 1):
    back = loop([(s*(.060+.052*cos(t)), .186+.026*sin(t)) for t in np.linspace(0, 2*pi, 9)[:-1]], 3)
    shell(g, 'Hollow', dark, back, [], lambda x, y: env(x, y)+.001, .012, .002)
    line(g, 'BrowEdge', pale, oni, [(s*a, b+.010) for a, b in BROW[1:]], .0032, -.0004)
    line(g, 'LidEdge', pale, oni, [(s*.024, .162), (s*.055, .161), (s*.086, .166), (s*.110, .185)], .0028, -.0006)
    # Small ears, set where the jaw shell turns back.
    loft(g, 'Ear', purple, [(.128, .004, .008, s*.150, .030), (.145, .010, .018, s*.156, .028),
         (.185, .012, .021, s*.162, .024), (.208, .006, .012, s*.156, .024)], 3, 14)
line(g, 'MouthCut', dark, oni, [(x, y) for x, y in [(-a, b) for a, b in MOUTH[:0:-1]]+MOUTH], .0048, .0004)
icon('Eyes_02', -.12)

# --- Eyes_03: dark rounded sunglasses -----------------------------------------
lens = material('LensSmoke', '#1c100c', .12)
frame = material('FrameBrown', '#170e0d', .24)
g = group('Eyes_03', 'Head')


def shade(x, y):
    return .166-1.6*x*x+.12*(y-.17)+.007*bump(abs(x), y, .07, .175, .05, .045)


for s in (-1, 1):
    pts = [(.016, .188), (.031, .208), (.070, .216), (.113, .209), (.128, .188),
           (.120, .141), (.090, .115), (.052, .116), (.025, .145)]
    ring = loop([(s*a, b) for a, b in pts], 5)
    shell(g, 'Lens', lens, ring, [], shade, .0075, .006)
    sweep(g, 'Rim', frame, [(x, y, shade(x, y)-.002, .0035) for x, y in ring[::3]+ring[:1]],
          axis=(0, 0, 1), steps=2, n=8)
    sweep(g, 'Arm', frame, [(s*.122, .190, shade(.122, .19)-.002, .006, .0075),
        (s*.152, .191, .118, .0045, .006), (s*.170, .188, .062, .004, .0052),
        (s*.173, .184, .000, .004, .0052), (s*.168, .160, -.028, .004, .0055),
        (s*.160, .132, -.040, .0035, .0045)], axis=(1, 0, 0), steps=4, n=8)
sweep(g, 'Bridge', frame, [(x, y, z, .0045) for x, y, z in
      [(-.022, .190, shade(.022, .19)), (-.010, .198, .173), (.010, .198, .173), (.022, .190, shade(.022, .19))]],
      axis=(0, 0, 1), steps=4, n=8)
icon('Eyes_03', -.34, lambda p: -p.y > .112)

# --- Eyes_07: smooth yellow oval with a painted smile -------------------------
yellow = material('YellowPorcelain', '#c9c22c', .25)
ink = material('MaskInk', '#241b10', .45)
red = material('MaskRed', '#a8122a', .35)
g = group('Eyes_07', 'Head')
HEIGHT = [-.022, -.01, .02, .06, .11, .17, .23, .29, .33, .355, .366]
HALF = [.012, .042, .080, .110, .134, .146, .145, .128, .100, .060, .016]
CENTRE = [.118, .134, .158, .178, .192, .192, .182, .161, .130, .096, .070]


def egg(x, y):
    y = min(max(y, HEIGHT[0]), HEIGHT[-1])
    centre, half = (np.mean([np.interp(y+d, HEIGHT, t) for d in (-.01, 0, .01)]) for t in (CENTRE, HALF))
    u = min(abs(x)/max(half, .012), 1)
    z = .034+(centre-.034)*(1-u**2.3)**.5
    z = max(z, env(x, y)+.007)
    return z+.008*gauss(x, .016)*np.interp(y, [.09, .13, .2, .25], [0, 1, .5, 0])


ys = np.linspace(HEIGHT[0], HEIGHT[-1], 30)
outline = [np.array((np.interp(y, HEIGHT, HALF), y)) for y in ys]
outline += [np.array((-p[0], p[1])) for p in outline[::-1]]
shell(g, 'Oval', yellow, outline, [], egg, .0078, .007)
for s in (-1, 1):
    line(g, 'Brow', ink, egg, [(s*.040, .236), (s*.062, .252), (s*.078, .251), (s*.094, .236)], .0032)
    line(g, 'ClosedEye', ink, egg, [(s*.030, .174), (s*.050, .187), (s*.072, .188), (s*.096, .176)], .0042)
    spiral = [(s*.078+s*r*cos(t), .088+r*sin(t)) for t, r in
              zip(np.linspace(pi, pi+3.6*pi, 25), np.linspace(.023, .002, 25))]
    line(g, 'Cheek', red, egg, spiral, .0036, .0014, .0022, False)
line(g, 'Smile', ink, egg, [(-.056, .086), (-.034, .079), (0, .076), (.034, .079), (.056, .086)], .0028, .0012, .0022, False)
icon('Eyes_07', -.38)

# --- Facial hair and scalp of the editor-only heads, added over the donor face -
ink = material('FaceHair', '#17100f', .5)
g = group('Head_02', 'Extra')
for s in (-1, 1):
    sweep(g, 'Horseshoe', ink, [(s*.002, .114, .150, .008, .006), (s*.024, .111, .149, .012, .008),
          (s*.043, .094, .138, .012, .008), (s*.050, .066, .126, .011, .008), (s*.046, .038, .118, .009, .006),
          (s*.040, .022, .112, .003, .003)], axis=(0, 1, 0), steps=5, n=12)
plum = material('FaceHairPlum', '#1d1620', .5)
g = group('Head_09', 'Extra')
for s in (-1, 1):
    sweep(g, 'Wisp', plum, [(s*.003, .113, .150, .006, .005), (s*.026, .108, .149, .008, .006), (s*.046, .086, .142, .006, .005),
          (s*.055, .040, .140, .005, .004), (s*.057, -.015, .142, .004, .0035), (s*.053, -.062, .143, .0015, .0015)],
          axis=(0, 1, 0), steps=5, n=10)
loft(g, 'Goatee', plum, [(-.052, .006, .005, 0, .128), (-.03, .015, .011, 0, .127), (0, .023, .017, 0, .122),
     (.025, .030, .022, 0, .112), (.045, .026, .016, 0, .112), (.056, .010, .006, 0, .118)], steps=4, n=24,
     warp=lambda x, y, z, a: (x*(1+.06*cos(9*a)), y, z*(1+.06*cos(9*a))))
g = group('Head_01', 'Extra')
loft(g, 'Scalp', material('PaleScalp', '#cfc3c0', .3), [(.232, .1435, .139), (.262, .1430, .138), (.292, .134, .129),
     (.320, .114, .111), (.344, .083, .082), (.360, .045, .045), (.367, .004, .004)], steps=4, n=48,
     warp=lambda x, y, z, a: (x, y-.055*(1-cos(a))/2*max(0, 1-(y-.232)/.09), z), caps=False)

export('masks')
