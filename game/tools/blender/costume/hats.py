"""Headwear of the character editor, all mounted on the Head joint.

Skull to clear: half width .167 at the ears (y .12..20), .142 above them,
back z -.135, forehead z .14, chin and masks up to z .18, crown .365.
"""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
from lib import *
start()


def sgn(v, e):
    return math.copysign(abs(v)**(2/e), v)


def lerp(keys, v):
    """keys: [(x, y), ...] with rising x."""
    return float(np.interp(v, [k[0] for k in keys], [k[1] for k in keys]))


def angle(i, n):
    return (i*2/n-1)*pi


def loop(parent, name, mat, rows, **options):
    """A surface whose profile closes on itself or ends at the poles."""
    return surface(parent, name, mat, rows, caps=False, **options)


def shell(parent, name, mat, outer, inner, n, m_out, m_in, **options):
    """outer(a, s) and inner(a, s) run from the open edge (s 0) to a pole (s 1)."""
    rows = [[inner(angle(i, n), s) for i in range(n)] for s in np.linspace(1, 0, m_in)]
    rows += [[outer(angle(i, n), s) for i in range(n)] for s in np.linspace(0, 1, m_out)]
    return loop(parent, name, mat, rows, **options)


def cap(parent, name, mat, edge, top, radii, thick=.012, n=48, m=16, box=2.0, cz=-.008,
        relief=None, **options):
    """Dome over the skull with a lower edge that varies with the angle.

    edge(a) is the height of the lower rim, radii(y) gives (rx, rz front, rz back).
    """
    def point(a, s, inset):
        y0 = edge(a)
        y = y0+(top-inset-y0)*sin(s*pi/2)
        rx, rf, rb = radii(y0+(top-y0)*sin(s*pi/2))
        k = 1.0 if s < 1 else 0.0
        x = k*(rx-inset)*sgn(sin(a), box)
        z = cz+k*((rf if cos(a) > 0 else rb)-inset)*sgn(cos(a), box)
        p = Vector((x, y, z))
        if relief and not inset:
            p = relief(p, a, s)
        return p
    return shell(parent, name, mat, lambda a, s: point(a, s, 0),
                 lambda a, s: point(a, s, thick), n, m, max(6, m//3), **options)


def brim(parent, name, mat, inner, outer, y, lift, thick=.014, bead=.008, n=72, cz=-.004):
    """Hat brim as one closed section. inner/outer are (rx, rz), lift(a) raises the edge."""
    profile = [(0, -thick/2), (.35, -thick/2), (.7, -thick/2), (.93, -thick/2),
               (1.0, -bead), (1.035, 0), (1.02, bead), (.97, bead*.9),
               (.92, thick/2), (.7, thick/2), (.35, thick/2), (0, thick/2), (-.03, 0), (0, -thick/2)]
    rows = []
    for t, dy in profile:
        row = []
        for i in range(n):
            a = angle(i, n)
            rx = inner[0]+(outer[0]-inner[0])*t
            rz = inner[1]+(outer[1]-inner[1])*t
            row.append((rx*sin(a), y+dy+lift(a)*max(0, t)**2, cz+rz*cos(a)))
        rows.append(row)
    return loop(parent, name, mat, rows)


def lock(parent, name, mat, keys, out, n=20, steps=6, groove=.22):
    """Flat combed strand along a curve, grooved on its outer face.

    Keys are (x, y, z, half width, half depth); out(p) is the way the face looks.
    """
    pts = spline(keys, steps)
    rows = []
    for j, (x, y, z, w, h) in enumerate(pts):
        p = Vector((x, y, z))
        t = Vector((pts[min(j+1, len(pts)-1)]-pts[max(0, j-1)])[:3]).normalized()
        up = out(p)
        up = (up-t*up.dot(t)).normalized()
        side = t.cross(up).normalized()
        row = []
        for i in range(n):
            a = 2*pi*i/n
            k = 1-(groove if i % 2 and sin(a) > -.3 else 0)
            row.append(p+side*float(w*cos(a))+up*float(h*sin(a)*k))
        rows.append(row)
    return surface(parent, name, mat, rows)


def stripes(width=256, height=64):
    """Pale pink cloth with wandering zebra stripes."""
    v, u = np.mgrid[0:height, 0:width]
    u, v = u/width, v/height
    phase = u*17+v*2.2+.55*np.sin(u*2*pi*5+v*5)+.3*np.sin(u*2*pi*11-v*9)
    dark = np.clip((np.sin(phase*2*pi)-.15)*6, 0, 1)[..., None]
    pale, ink = np.array([222, 186, 205.]), np.array([78, 34, 66.])
    return (pale+(ink-pale)*dark).astype(np.uint8)


def recolor(node, swaps):
    """The grid lights parts harder than reference did, so some icons get deeper pigment."""
    for ob in node.children:
        mat = ob.data.materials[0]
        if mat.name in swaps:
            ob.data = ob.data.copy()
            ob.data.materials[0] = material(mat.name+'Icon', *swaps[mat.name])


def icon(piece, yaw, pitch=0.0, roll=0.0, skip=()):
    """Grid-only copy turned to the angle at which the grid shows the part."""
    source = bpy.data.objects[f'{piece}__Head']
    target = group(piece, 'Icon')
    for ob in list(source.children):
        if ob.name in skip:
            continue
        copy = bpy.data.objects.new(f'{piece}_Icon_{ob.name}', ob.data.copy())
        bpy.context.collection.objects.link(copy)
        copy.parent = target
        for v in copy.data.vertices:
            x, y, z = v.co.x, v.co.z, -v.co.y
            x, z = x*cos(yaw)+z*sin(yaw), z*cos(yaw)-x*sin(yaw)
            y, z = y*cos(pitch)-z*sin(pitch), y*sin(pitch)+z*cos(pitch)
            x, y = x*cos(roll)-y*sin(roll), x*sin(roll)+y*cos(roll)
            v.co = (x, -z, y)
    return target


# --- Hair_03: afro with braided rows and two locks ---------------------------
g = group('Hair_03', 'Head')
afro = material('Afro', '#190d09', .57)
AFRO_EDGE = [(0, .272), (.55, .262), (1.0, .222), (1.45, .185), (2.2, .11), (pi, .08)]
AFRO = [(.07, .17), (.12, .215), (.2, .252), (.3, .262), (.4, .24), (.47, .192), (.54, .08)]


def braids(p, a, s):
    centre = Vector((0, .25, -.02))
    d = p-centre
    if d.length < 1e-4:
        return p
    u = d.normalized()
    # Rows run from front to back; each is a chain of short plaits. The
    # original's are fine and shallow: the outline stays one round dome.
    row = math.atan2(u.x, u.y+.35)
    along = math.atan2(u.z, math.hypot(u.x, u.y))
    ridge = abs(sin(row*12.0))**.4
    plait = abs(sin(along*13.0+(.5*pi if int(math.floor(row*12.0/pi)) % 2 else 0)))**.45
    fade = min(1.0, s*7)*min(1.0, (1-s)*6)
    return p+u*(.018*(ridge*(.45+.55*plait)-.6)*fade)


cap(g, 'Mass', afro, lambda a: lerp(AFRO_EDGE, abs(a)), .535,
    lambda y: (lerp(AFRO, y)*.97, lerp(AFRO, y)*.88, lerp(AFRO, y)*.88),
    thick=.045, n=96, m=34, box=2.0, cz=-.028, relief=braids)
for x, z, drop, w in ((-.17, .14, .068, .025), (-.228, .092, .095, .024)):
    sweep(g, 'Lock', afro, [(x+.016, .29, z-.04, w), (x, .23, z, w), (x-.006, .18, z+.01, w*.72),
          (x-.004, .145, z+.012, w), (x-.01, .115, z+.012, w*.7), (x-.008, drop+.022, z+.012, w),
          (x-.008, drop, z+.01, w*.35)], n=10, steps=4)


icon('Hair_03', -1.2)


# --- Hair_06: bowler ---------------------------------------------------------
g = group('Hair_06', 'Head')
felt = material('BowlerFelt', '#141219', .3)
loft(g, 'Dome', felt, [(.262, .178, .173, 0, -.004), (.32, .186, .181, 0, -.004), (.39, .182, .178, 0, -.004),
     (.455, .159, .156, 0, -.004), (.502, .115, .113, 0, -.004), (.528, .055, .054, 0, -.004),
     (.534, .004, .004, 0, -.004)], steps=4, n=48)
brim(g, 'Brim', material('BowlerBrim', '#15131a', .31), (.16, .156), (.257, .242), .267,
     lambda a: .074*abs(sin(a))**3.5-.016*max(0, cos(a))**2, thick=.016, bead=.012)
loft(g, 'Band', material('BowlerBand', '#0c0a10', .46), [(.272, .183, .178, 0, -.004),
     (.306, .188, .183, 0, -.004), (.312, .184, .179, 0, -.004)], steps=1, n=48)


icon('Hair_06', -.1, -.09)


# --- Hair_07: top hat ---------------------------------------------------------
g = group('Hair_07', 'Head')
silk = material('TopSilk', '#5d4124', .34)
loft(g, 'Stovepipe', silk, [(.262, .166, .162, 0, -.004), (.33, .158, .154, 0, -.004),
     (.40, .155, .151, 0, -.004), (.47, .163, .159, 0, -.004), (.55, .176, .171, 0, -.004),
     (.615, .19, .184, 0, -.004), (.628, .182, .176, 0, -.004), (.631, .09, .087, 0, -.004),
     (.632, .004, .004, 0, -.004)], steps=4, n=48)
brim(g, 'TopBrim', silk, (.15, .146), (.262, .246), .268,
     lambda a: .052*abs(sin(a))**3-.012*max(0, cos(a))**2, thick=.015, bead=.012)
loft(g, 'Band', material('TopBand', '#342012', .42), [(.276, .166, .162), (.286, .176, .172),
     (.301, .168, .164), (.313, .1735, .1695), (.33, .1625, .1585), (.342, .1695, .1655),
     (.358, .1595, .1555), (.368, .165, .161), (.384, .154, .15)], steps=3, n=48,
     warp=lambda x, y, z, a: (x, y+.004*sin(3*a+y*90), z-.004))


icon('Hair_07', .05, -.14, -.13)


# --- Hair_08: swept grey hair --------------------------------------------------
g = group('Hair_08', 'Head')
grey = material('SweptGrey', '#8d8c8f', .42)
pale = material('SweptPale', '#d2d0cc', .42)
shade = material('SweptShade', '#5b5a60', .46)
CENTRE = Vector((0, .2, -.012))


def outward(p):
    d = p-CENTRE
    return Vector((d.x, d.y*.8, d.z)).normalized()


def at(az, el, lift=0.0):
    """Point over the skull: az 0 is front, +pi/2 the figure's left."""
    a, e = math.radians(az), math.radians(el)
    rx, ry = .178+lift, .19+lift
    rz = (.17 if cos(a) > 0 else .158)+lift
    return (rx*sin(a)*cos(e), CENTRE.y+ry*sin(e), CENTRE.z+rz*cos(a)*cos(e))


GREY_EDGE = [(0, .288), (.6, .272), (1.0, .235), (1.5, .185), (2.1, .11), (pi, .085)]
GREY = [(.08, .15), (.14, .172), (.22, .178), (.3, .168), (.36, .13), (.40, .03)]
def combed(p, a, s):
    u = (p-CENTRE).normalized()
    groove = abs(sin(math.atan2(u.z, u.y+.25)*13+u.x*2.5))**.35
    return p+u*(.012*(groove-.75)*min(1.0, s*6)*min(1.0, (1-s)*5))


cap(g, 'Scalp', grey, lambda a: lerp(GREY_EDGE, abs(a)), .398,
    lambda y: (lerp(GREY, y), lerp(GREY, y)*.93, lerp(GREY, y)*.89), thick=.02, n=64, m=30, relief=combed)
# Each lock: (material, width, [(azimuth, elevation, lift), ...]). They leave a
# parting on the figure's right and comb over and back to the left.
STRANDS = [
    (pale, .034, [(-58, 50, -.012), (-20, 62, .03), (35, 54, .04), (80, 34, .03), (116, 8, .016)]),
    (grey, .03, [(-60, 55, -.012), (-28, 72, .03), (48, 68, .036), (94, 46, .032), (124, 18, .016)]),
    (pale, .032, [(-64, 60, -.012), (-60, 80, .028), (95, 72, .042), (118, 45, .034), (140, 12, .016)]),
    (grey, .036, [(-72, 64, -.012), (-118, 72, .03), (150, 66, .036), (140, 36, .028), (150, 4, .014)]),
    (pale, .032, [(-55, 42, -.012), (-18, 50, .03), (30, 43, .036), (66, 27, .03), (92, -4, .014)]),
    (grey, .026, [(-50, 38, -.012), (-12, 41, .02), (30, 33, .022), (58, 17, .018), (72, -6, .01)]),
    (pale, .034, [(-78, 56, -.01), (-112, 58, .028), (-145, 46, .032), (178, 22, .022), (158, -14, .012)]),
    (grey, .032, [(-82, 46, -.01), (-108, 42, .024), (-136, 30, .026), (-165, 8, .018), (178, -24, .01)]),
    (pale, .03, [(-70, 42, -.012), (-84, 34, .024), (-104, 20, .024), (-128, 0, .016), (-146, -22, .01)]),
    (grey, .028, [(-58, 46, -.012), (-70, 28, .02), (-80, 8, .03), (-88, -10, .036), (-96, -26, .026)]),
    (pale, .024, [(-52, 40, -.012), (-58, 24, .014), (-66, 6, .024), (-72, -12, .034), (-70, -27, .034)]),
    (grey, .028, [(96, 36, .0), (116, 24, .024), (138, 8, .024), (158, -12, .016), (170, -30, .008)]),
    (pale, .026, [(90, 32, .0), (94, 16, .024), (104, -2, .032), (116, -16, .032), (128, -28, .02)]),
    (grey, .024, [(80, 34, .0), (78, 18, .022), (82, 2, .034), (90, -12, .038), (100, -22, .03)]),
]
for mat, width, path in STRANDS:
    keys = []
    for k, (az, el, lift) in enumerate(path):
        taper = (.55, .95, 1.0, .72, .12)[k]
        keys.append((*at(az, el, lift), width*taper, .022*(.5, 1, 1, .8, .2)[k]))
    lock(g, 'Strand', mat, keys, outward, groove=.34)
for mat, dx, drop, z in ((grey, 0.0, .075, .07), (pale, -.008, .098, .035), (grey, .004, .06, .0)):
    for side in (-1, 1):
        lock(g, 'Fall', mat, [(side*.14, .33, z-.01, .018, .012), (side*(.185-dx), .26, z, .028, .016),
             (side*(.19-dx), .17, z+.004, .022, .013), (side*(.18-dx), drop+(.035 if side > 0 else 0), z+.01, .004, .003)],
             lambda p: Vector((p.x, 0, p.z*.4)).normalized(), n=14, groove=.34)
# The pointed tip that juts out at the front right.
lock(g, 'Point', pale, [(*at(-40, 52, 0), .034, .014), (*at(-66, 34, .024), .038, .018),
     (-.19, .258, .082, .024, .012), (-.236, .228, .09, .004, .003)], outward)
# The big flick at the other end: out, up and rolled back over itself.
for mat, dz, dy, scale in ((pale, 0.0, 0.0, 1.0), (grey, -.055, -.012, .85), (grey, .04, .02, .6)):
    lock(g, 'Flick', mat, [(*at(20, 66, .0), .025*scale, .014), (.155, .352+dy, .05+dz, .046*scale, .027),
         (.222, .304+dy, .048+dz, .046*scale, .031), (.252, .235+dy, .04+dz, .042*scale, .031),
         (.278, .192+dy, .036+dz, .037*scale, .028), (.32, .196+dy, .032+dz, .029*scale, .024),
         (.329, .238+dy, .029+dz, .019*scale, .017), (.302, .252+dy, .027+dz, .005, .005)], outward,
         groove=.34)
# The grid lays the hair out as one combed wave: a point on the left, long locks
# falling from the ridge and a curl that rolls over on the right.
wave = group('Hair_08', 'Icon')
front = lambda p: Vector((.12*p.x, .25, 1)).normalized()
RIDGE = [(-.20, .335), (-.10, .385), (.02, .372), (.14, .392), (.26, .372)]
TIPS = [(0, .262), (.2, .175), (.45, .100), (.60, .062), (.70, .110), (.85, .135), (1, .190)]
loft(wave, 'WaveBack', grey, [(.13, .03, .02, 0, 0), (.19, .10, .04, 0, 0), (.27, .165, .055, .01, 0),
     (.33, .195, .06, .02, 0), (.375, .16, .045, .03, 0), (.385, .02, .01, .03, 0)], steps=3, n=32)
rng = np.random.default_rng(8)
for k in range(34):                                       # fine overlapping strands, uneven at the tips
    t = k/33
    x0 = -.185+.40*t
    y0, drop = lerp(RIDGE, x0), lerp(TIPS, t)+rng.uniform(-.012, .016)
    x1 = -.150+.335*t+rng.uniform(-.006, .006)
    mat = (pale, grey, pale, pale, shade)[k % 5]
    z = .062+rng.uniform(-.010, .010)
    lock(wave, 'Wave', mat, [(x0+.02, y0+.004, -.03, .014, .008), (x0, y0-.012, .035, .018, .010),
         (x0*.97, (y0+drop)/2+.05, z+.012, .0185, .010), (x1, drop+.030, z, .0165, .008),
         (x1+.010, drop, z-.02, .002, .002)], front, n=8, steps=4, groove=.25)
for dz, scale, mat in ((.05, 1.0, pale), (.02, 1.18, grey), (-.02, 1.05, pale)):
    c = Vector((.232, .272, dz))
    lock(wave, 'Curl', mat, [(.10, .375, dz+.02, .02, .016), (.18, .378, dz+.03, .030, .020), (.242, .345, dz+.03, .028*scale, .020),
         (.266, .290, dz+.02, .024, .018), (.252, .245, dz+.02, .018, .014), (.226, .242, dz+.03, .010, .009),
         (.226, .256, dz+.03, .003, .003)], front, n=14, groove=.4)
for dy, mat in ((0, pale), (-.03, grey)):
    lock(wave, 'Tail', mat, [(-.06, .372+dy, .03, .02, .014), (-.15, .345+dy, .05, .03, .018), (-.215, .292+dy, .05, .022, .013),
         (-.262, .262+dy, .04, .003, .003)], front, n=14, groove=.4)


# --- Hair_09: faceted blue helmet-hood ----------------------------------------
g = group('Hair_09', 'Head')
blue = material('HelmBlue', '#3038a0', .36)
slate = material('HelmStrap', '#5c6890', .4)
navy = material('HelmTrim', '#1b1d52', .4)
BLUE_EDGE = [(0, .272), (.5, .262), (.85, .205), (1.15, .105), (1.5, .14), (2.1, .085), (pi, .1)]


def blue_radii(y):
    r = lerp([(.08, .2), (.13, .244), (.19, .232), (.27, .242), (.34, .228), (.40, .172), (.45, .05)], y)
    return r, r*.82, r*.82


def blue_point(a, y, lift=0.0):
    rx, rf, rb = blue_radii(y)
    return ((rx+lift)*sgn(sin(a), 2.35), y, -.008+((rf if cos(a) > 0 else rb)+lift)*sgn(cos(a), 2.35))


helm = cap(g, 'Helm', blue, lambda a: lerp(BLUE_EDGE, abs(a)), .452, blue_radii, thick=.014, n=40, m=14,
           box=2.35)
sweep(g, 'Lip', navy, [(*blue_point(a, lerp(BLUE_EDGE, abs(a))+.008, .006), .013, .013)
      for a in (-1.15, -.85, -.5, 0, .5, .85, 1.15)], axis=(0, 1, 0), steps=3, n=8)
# Two raised straps run from the brow over the top to the back.
for s in (-1, 1):
    keys = []
    for y, z in ((.292, .172), (.36, .158), (.418, .10), (.455, .02), (.45, -.07), (.40, -.142),
                 (.31, -.178), (.22, -.184)):
        keys.append((s*lerp([(.22, .082), (.36, .088), (.455, .078)], y), .25+(y-.25)*1.05, z*1.09, .027, .014))
    sweep(g, 'Strap', slate, keys, steps=4, n=8)
    sweep(g, 'Guard', blue, [(s*.21, .25, .02, .045, .016), (s*.235, .18, .035, .055, .019),
          (s*.252, .125, .06, .026, .012), (s*.268, .085, .08, .003, .003)], axis=(0, 0, 1), steps=3, n=8)


# In the grid it is a closed, puffed hood with two short tabs and a dark scoop below.
g = group('Hair_09', 'Icon')
PUFF = [(.062, .05), (.074, .14), (.12, .198), (.19, .246), (.25, .268), (.31, .250), (.38, .205), (.43, .135), (.452, .01)]
loft(g, 'IconHood', blue, [(y, r, r*.80) for y, r in PUFF], steps=4, n=48,
     warp=lambda x, y, z, a: (x*(1+.10*max(0, 1-abs(y-.25)/.07)*abs(sin(a))**8), y, z))
loft(g, 'IconScoop', navy, [(.056, .02, .02, 0, .09), (.064, .10, .06, 0, .105), (.092, .125, .055, 0, .138),
     (.118, .09, .035, 0, .165), (.128, .01, .01, 0, .170)], steps=3, n=32)
for side in (-1, 1):
    sweep(g, 'IconStrap', slate, [(side*x, y, z, .025, .012) for x, y, z in ((.150, .305, .150), (.146, .36, .128),
          (.128, .415, .085), (.112, .445, .035))], steps=4, n=8)


# --- Hair_10 and Hair_18: closed hoods with a face opening ---------------------
def hood_point(a, s, c, radii, hole, inset=0.0, box=2.3):
    """a runs round the face (0 is up), s from the rim of the opening to the back pole.

    radii is (x, up, down, front, back); hole is (half width, up, down, centre y).
    """
    rx, up, down, front, back = radii
    ca, sa = cos(a), sin(a)
    ry = up if ca > 0 else down
    hx, hu, hd, hy = hole
    # Polar angle of the rim from the front axis, chosen so it projects onto the hole.
    qx = hx*sgn(sa, 2.4)
    qy = hy-c[1]+(hu if ca > 0 else hd)*sgn(ca, 2.4)
    nx, ny = qx/rx, qy/ry
    reach = min(.985, math.hypot(nx, ny))
    phi = math.atan2(nx, ny)
    t0 = math.asin(min(1.0, reach**(box/2)))
    t = t0+(pi-t0)*s
    st, ct = sin(t), cos(t)
    r = abs(st)**(2/box)
    x = (rx-inset)*r*sin(phi)
    y = c[1]+(ry-inset)*r*cos(phi)
    z = c[2]+((front if ct > 0 else back)-inset)*sgn(ct, box)
    return Vector((x, y, z))


def hood(parent, name, mat, c, radii, hole, thick=.014, n=56, m=18, box=2.3, lined=True):
    if not lined:
        # Single sided: the grid sees through the opening, as reference does.
        rows = [[hood_point(angle(i, n), s, c, radii, hole, 0, box) for i in range(n)]
                for s in np.linspace(0, 1, m)]
        return loop(parent, name, mat, rows)
    return shell(parent, name, mat, lambda a, s: hood_point(a, s, c, radii, hole, 0, box),
                 lambda a, s: hood_point(a, s, c, radii, hole, thick, box), n, m, 8)


def rim(parent, name, mat, c, radii, hole, w, lift=0.0, box=2.3, n=56):
    pts = [hood_point(angle(i, n), 0, c, radii, hole, lift, box) for i in range(n)]
    rows = []
    for k in range(9):
        b = 2*pi*k/8
        row = []
        for i, p in enumerate(pts):
            t = (pts[(i+1) % n]-pts[i-1]).normalized()
            u = Vector((0, 0, 1))
            u = (u-t*u.dot(t)).normalized()
            row.append(p+u*(w*sin(b))+t.cross(u).normalized()*(w*cos(b)))
        rows.append(row)
    return loop(parent, name, mat, rows)


g = group('Hair_10', 'Head')
fur = material('BearFur', '#84503a', .44)
skin = material('BearPale', '#d3b5aa', .46)
dark = material('BearNose', '#1a0f10', .28)
seam = material('BearSeam', '#4c2c24', .5)
BEAR = ((0, .19, -.008), (.208, .24, .212, .196, .178), (.142, .122, .128, .132))
hood(g, 'Hood', fur, *BEAR)
rim(g, 'Hem', fur, *BEAR, .016, .006)


def muzzle(x, y, z, a):
    return x*(1+.04*cos(a)), y, z


loft(g, 'Muzzle', skin, [(.268, .03, .02, 0, .162), (.277, .088, .046, 0, .164), (.305, .128, .056, 0, .152),
     (.345, .132, .060, 0, .142), (.388, .112, .060, 0, .124), (.422, .066, .056, 0, .108),
     (.437, .008, .008, 0, .09)], steps=3, n=32)
ball(g, 'Nose', dark, (0, .412, .162), (.027, .015, .016))
sweep(g, 'Stitch', seam, [(0, .396, .186, .003), (0, .36, .200, .003), (0, .325, .207, .003),
      (0, .282, .206, .003)], steps=4, n=6)
for s in (-1, 1):
    ball(g, 'Eye', dark, (s*.136, .372, .112), (.013, .014, .012))
    # Cupped ear: a thick rim round a pale hollow.
    ex, ey = s*.224, .372

    def ear(u, v, z, tilt=s*.95):
        v = v*(1.12+1.3*max(0, v))                    # petal, longest at the outer tip
        u = u*(1-2.2*max(0, v))
        return (ex+(u*cos(tilt)+v*sin(tilt)), ey+(v*cos(tilt)-u*sin(tilt)), z-.012)
    for name, mat, profile in (('Ear', fur, [(0, -.038), (.06, -.036), (.094, -.024), (.11, .0), (.106, .022),
                                (.092, .03), (.076, .022), (.066, .006), (.05, -.004), (0, -.008)]),
                               ('Inner', skin, [(0, -.012), (.045, -.008), (.072, .008), (.086, .029),
                                (.074, .024), (.05, .005), (0, .0)])):
        loop(g, name, mat, [[ear(r*sin(angle(i, 32)), r*.94*cos(angle(i, 32)), z) for i in range(32)]
             for r, z in profile])


bear_icon = icon('Hair_10', 0, skip=('Hood',))
hood(bear_icon, 'HoodOpen', fur, *BEAR, lined=False)
recolor(bear_icon, {'BearFur': ('#57301f', .45)})


# --- Hair_11: pointed purple hat ----------------------------------------------
g = group('Hair_11', 'Head')
violet = material('PointViolet', '#4a217e', .33)
stud = material('PointStud', '#4a3868', .26)
loft(g, 'Drum', violet, [(.25, .162, .158), (.258, .169, .165), (.272, .163, .159), (.35, .162, .158),
     (.356, .157, .153), (.363, .162, .158), (.46, .162, .158), (.466, .157, .153), (.473, .162, .158),
     (.542, .162, .158), (.55, .171, .167), (.56, .161, .157), (.63, .09, .088), (.705, .01, .01),
     (.71, .003, .003)], steps=1, n=40, warp=lambda x, y, z, a: (x, y-.016, z-.006))
for y in (.289, .389, .489):
    loft_rows = []
    for r, depth in ((.036, -.004), (.036, .01), (.029, .017), (.019, .01), (.012, .018), (.0015, .02)):
        loft_rows.append([(r*sin(angle(i, 20)), y+r*cos(angle(i, 20)), .151+depth) for i in range(20)])
    surface(g, 'Stud', stud, loft_rows)
recolor(icon('Hair_11', -.45, -.12, -.1), {'PointViolet': ('#361562', .35)})


# --- Hair_13: magenta wide brim hat -------------------------------------------
g = group('Hair_13', 'Head')
magenta = material('WideMagenta', '#9c0a7e', .33)
loft(g, 'Crown', magenta, [(.212, .180, .176), (.3, .175, .17), (.345, .18, .175), (.38, .19, .184),
     (.395, .186, .18), (.4, .16, .155), (.39, .09, .087), (.388, .004, .004)], steps=4, n=48,
     warp=lambda x, y, z, a: (x, y, z-.004))
brim(g, 'WideBrim', magenta, (.16, .155), (.392, .368), .214,
     lambda a: .022*sin(a)**2-.016*max(0, cos(a))**3+.01*sin(3*a+.6)-.004, thick=.014, bead=.01, n=80)
cloth = material('WideZebra', '#dec0d0', .45, stripes())
loft(g, 'Band', cloth, [(.218, .183, .179), (.226, .196, .192), (.243, .187, .183), (.260, .195, .191),
     (.278, .184, .180), (.294, .189, .185), (.308, .176, .172)], steps=3, n=64,
     warp=lambda x, y, z, a: (x, y+.007*sin(2*a+.8)+.003*sin(5*a), z-.004))
recolor(icon('Hair_13', 0, .2), {'WideMagenta': ('#580345', .36)})


# --- Hair_18: kendo men --------------------------------------------------------
g = group('Hair_18', 'Head')
lacquer = material('MenNavy', '#131320', .3)
padding = material('MenCloth', '#1b1d2e', .46)
steel = material('MenSteel', '#aaa8b0', .24)
red = material('MenRed', '#7c1c2a', .34)
MEN = ((0, .185, -.008), (.205, .262, .215, .192, .178), (.15, .178, .158, .152))
hood(g, 'Helmet', lacquer, *MEN, thick=.016)
rim(g, 'RedEdge', red, *MEN, .013, .004)
rim(g, 'Binding', lacquer, (0, .185, -.008), (.205, .262, .215, .192, .178), (.17, .2, .176, .152), .012)


def grille(y):
    """Half width and front depth of the face opening at height y."""
    t = (y-.162)/.17
    half = .155*max(0, 1-abs(t)**2.4)**(1/2.4)
    return half, lerp([(-.01, .192), (.07, .216), (.17, .232), (.26, .218), (.34, .17)], y)


for y in np.linspace(.018, .306, 12):
    half, z = grille(y)
    sweep(g, 'Bar', steel, [(-half-.004, y, .112, .0046), (-half*.72, y, z-.03, .0046), (0, y, z, .0046),
          (half*.72, y, z-.03, .0046), (half+.004, y, .112, .0046)], axis=(0, 1, 0), steps=5, n=6)
sweep(g, 'Spine', steel, [(0, y, grille(y)[1]+.005 if .0 < y < .32 else .14, .0068)
      for y in (-.012, .04, .10, .17, .24, .3, .345)], steps=4, n=8)
for s in (-1, 1):
    sweep(g, 'Cheek', red, [(s*grille(y)[0]*.73, y, grille(y)[1]-.02, .0045)
          for y in (.01, .06, .12, .18, .25, .315)], steps=4, n=6)
    # Stiff padded flaps, down and out past each shoulder.
    rows = []
    for x, top, low, z, thick in ((.14, .135, -.005, .055, .03), (.205, .11, -.045, .058, .03),
                                  (.29, .06, -.075, .05, .026), (.375, .012, -.092, .038, .022),
                                  (.39, -.004, -.092, .035, .01)):
        mid, half = (top+low)/2, (top-low)/2
        rows.append([(s*x, mid+half*sgn(cos(angle(i, 20)), 5), z+thick/2*sgn(sin(angle(i, 20)), 5)
                      - .04*((mid+half*cos(angle(i, 20))-mid)/.1)**2*.3) for i in range(20)])
    surface(g, 'Flap', padding, rows)
    sweep(g, 'FlapEdge', lacquer, [(s*x, y, z, .007) for x, y, z in ((.15, .132, .07), (.205, .112, .075),
          (.29, .062, .064), (.378, .012, .048))], steps=3, n=6)
# Throat guard.
loft(g, 'Throat', padding, [(-.105, .058, .016, 0, .15), (-.09, .072, .022, 0, .152), (-.03, .068, .024, 0, .15),
     (.012, .076, .026, 0, .14), (.028, .06, .014, 0, .128)], steps=3, n=24)

# --- Hair_14 icon: the red coiffure from behind, four rolls round a centre one ----
g = group('Hair_14', 'Icon')
wine = material('RollWine', '#93243b', .34)
rod = material('RollPin', '#b4aeae', .3)
for c, r in (((0, .262, .055), (.112, .102, .085)), ((-.132, .252, -.005), (.090, .098, .075)),
             ((.132, .234, .005), (.096, .106, .080)), ((0, .362, -.01), (.105, .058, .075)),
             ((0, .145, -.02), (.084, .105, .055))):
    loft(g, 'Roll', wine, [(c[1]+r[1]*sin(t), r[0]*cos(t)**.8, r[2]*cos(t)**.8, c[0], c[2]) for t in np.linspace(-1.55, 1.55, 11)],
         2, 32, warp=lambda x, y, z, a: (x*(1+.018*cos(14*a)), y, z*(1+.018*cos(14*a))))
for a, b in (((-.12, .34), (-.285, .455)), ((.12, .33), (.315, .455)), ((.17, .23), (.315, .185))):
    sweep(g, 'Pin', rod, [(a[0], a[1], -.03, .007), (b[0], b[1], -.01, .008)], steps=4, n=8)
    ball(g, 'PinEnd', rod, (b[0], b[1], -.01), (.015, .015, .015), 10)

export('hats')
