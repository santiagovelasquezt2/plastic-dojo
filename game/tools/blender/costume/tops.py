"""Modeled tops: bare torsos, the frog shell and the printed or layered jackets.

Every top is built on Torso, UpperArm and LowerArm, then copied into an Icon
group so that the grid shows the flat cut waist without the donor's waist ball.
"""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
from lib import *
start()

SHOULDER = (.223, .228, 0)
ELBOW = (.036, -.188, 0)
JOINTS = ['Torso', 'UpperArmL', 'LowerArmL', 'UpperArmR', 'LowerArmR']


def smooth(a, b, x):
    t = min(1, max(0, (x-a)/(b-a)))
    return t*t*(3-2*t)


def bump(x, center, sigma):
    return math.exp(-((x-center)/sigma)**2)


def begin(piece):
    return {j: group(piece, j) for j in ['Torso', 'UpperArmL', 'LowerArmL']}


def finish(piece, g):
    """Mirror the arms (unless a right arm was built) and compose the Icon."""
    for part in ['UpperArm', 'LowerArm']:
        if part+'R' not in g:
            g[part+'R'] = mirror(piece, part+'L', part+'R')
    # One seam rule for every outfit: a fitted top ends at the top edge of the
    # trousers (y .050 on the pelvis, whose torso socket is at .064). Overlapping
    # hems nearly touch the waistband and the two surfaces show through each other.
    # The frog shell hangs clear of every waistband and keeps its length.
    if piece != 'Top_18':
        for ob in g['Torso'].children:
            for v in ob.data.vertices:
                if v.co.z < .03:
                    v.co.z = .03-(.03-v.co.z)*.043/.070
    bpy.context.view_layer.update()
    icon = group(piece, 'Icon')
    for joint in JOINTS:
        side = -1 if joint.endswith('R') else 1
        x = y = 0
        if 'Arm' in joint:
            x, y = SHOULDER[0], SHOULDER[1]
            if joint.startswith('Lower'):
                x, y = x+ELBOW[0], y+ELBOW[1]
        for ob in list(g[joint].children):
            if ob.name.startswith('Neck') and not ob.name.startswith('Neckline'):
                continue                              # reference's icons stop at the collar
            copy = bpy.data.objects.new(ob.name, ob.data.copy())
            bpy.context.collection.objects.link(copy)
            copy.parent = icon
            for v in copy.data.vertices:
                v.co.x += side*x*(.86 if joint != 'Torso' else 1)
                v.co.z = v.co.z+y if ob.name.startswith('Collar') else min(v.co.z+y, .318)
                # Reference's icons slope from the collar, taper to the waist and splay the arms.
                out, up = abs(v.co.x), v.co.z
                if joint == 'Torso':
                    v.co.x *= 1-.13*(1-smooth(.02, .20, up))
                else:
                    v.co.x += side*(.16*max(0, .20-up)-.012)
                v.co.z -= .40*max(0, out-.085)*smooth(-.05, .20, up) if joint == 'Torso' else .042


class Body:
    """A torso as superellipse sections (y, rx, rz[, cz]) with surface relief."""

    def __init__(self, keys, relief=None, square=.86):
        pts = spline([(*k, *([0]*(4-len(k)))) for k in keys], 24)
        self.table = np.array(pts)
        self.relief = relief
        self.square = square

    def size(self, y):
        t = self.table
        return [float(np.interp(y, t[:, 0], t[:, i])) for i in (1, 2, 3)]

    def at(self, a, y, off=0):
        rx, rz, cz = self.size(y)
        s, c = sin(a), cos(a)
        x = rx*math.copysign(abs(s)**self.square, s)
        z = rz*math.copysign(abs(c)**self.square, c)
        d = off+(self.relief(x, y, c, a) if self.relief else 0)
        return (x+d*s, y, z+d*c+cz)

    def angle(self, x, y, back=False):
        rx = self.size(y)[0]
        a = math.asin(min(1, abs(x)/rx)**(1/self.square))
        a = math.copysign(a, x)
        return math.copysign(pi, x)-a if back else a

    def point(self, x, y, off=0, back=False):
        return self.at(self.angle(x, y, back), y, off)

    def skin(self, parent, name, mat, y0, y1, n=72, rows=60, off=0, top=None, uv=None, **options):
        """top(a) may trim the upper edge per column."""
        grid = []
        for j in range(rows+1):
            row = []
            for i in range(n):
                a = (i*2/n-1)*pi
                hi = top(a) if top else y1
                row.append(self.at(a, y0+(hi-y0)*j/rows, off))
            grid.append(row)
        uv = uv or (lambda j, i: (i/n, (grid[j][i % n][1]-y0)/(y1-y0)))
        return surface(parent, name, mat, grid, uv=uv, **options)

    def line(self, parent, name, mat, xy, w=.004, h=None, off=.003, back=False, steps=6, n=8):
        pts = spline([(x, y) for x, y in xy], steps)
        keys = [(*self.point(float(p[0]), float(p[1]), off, back), w, h or w) for p in pts]
        return sweep(parent, name, mat, keys, steps=1, n=n)


def limb(parent, name, mat, keys, n=20, steps=3, ridge=None, uv=None, caps=True):
    """Arm segment from (y, radius, cx) keys. ridge(y, a) adds to the radius."""
    pts = spline(keys, steps)
    rows = []
    for y, r, cx in pts:
        row = []
        for i in range(n):
            a = (i*2/n-1)*pi
            d = r+(ridge(y, a) if ridge else 0)
            row.append((cx+d*sin(a), y, d*cos(a)))
        rows.append(row)
    return surface(parent, name, mat, rows, uv=uv, caps=caps)


def band(parent, name, mat, y0, y1, r0, r1, cx0=0, cx1=0, ribs=0, depth=.0022, n=48, flat=1):
    """Cuff or hem: a short open-ended ring with rounded edges and ribs."""
    rows = []
    for j in range(7):
        t = j/6
        y, r, cx = y0+(y1-y0)*t, r0+(r1-r0)*t, cx0+(cx1-cx0)*t
        r -= .004*(j in (0, 6))
        row = []
        for i in range(n):
            a = (i*2/n-1)*pi
            d = r+(depth*cos(ribs*a) if ribs else 0)
            row.append((cx+d*sin(a), y, d*cos(a)*flat))
        rows.append(row)
    return surface(parent, name, mat, rows)


def along(y):
    """Forearm axis: x of the centre at height y."""
    return ELBOW[0]*0+.018*(y/-.175)


def upper_x(y):
    return .036*(y/-.188)


# ----------------------------------------------------------------- bare torso

def muscles(x, y, c, a):
    front = smooth(.12, .5, c)
    back = smooth(.12, .5, -c)
    u = abs(x)
    d = 0
    if front:
        lower = .176+.022*((u-.062)/.085)**2
        pec = (smooth(lower-.007, lower+.016, y)*smooth(.285, .232, y)
               * smooth(.002, .03, u)*smooth(.175, .125, u))
        d += front*.013*pec
        # sternum and the line down the belly
        d -= front*.006*bump(x, 0, .007)*smooth(.035, .08, y)*smooth(.27, .22, y)
        for row, height in [(.140, .003), (.102, .0026), (.064, .002)]:
            d += front*height*bump(u, .034, .024)*bump(y, row, .0155)
        d += front*.004*bump(u, .085, .02)*bump(y, .1, .045)      # flanks
        clavicle = .272+.12*(u-.02)
        d += front*.0085*bump(y, clavicle, .0065)*smooth(.01, .028, u)*smooth(.15, .11, u)
        d -= front*.006*bump(y, clavicle+.018, .008)*bump(u, .055, .035)
    if back:
        d += back*.015*bump(u, .078, .042)*bump(y, .212, .042)
        d -= back*.007*bump(x, 0, .012)*smooth(.02, .08, y)*smooth(.3, .24, y)
    return d


BARE = Body([(-.032, .140, .1), (.02, .136, .097), (.065, .138, .096), (.11, .150, .1),
             (.165, .172, .11), (.21, .189, .115), (.248, .195, .106), (.275, .180, .092),
             (.296, .145, .078), (.312, .108, .068)], muscles)


def bare_neck(parent, mat):
    loft(parent, 'Neck', mat, [(.29, .118, .08), (.312, .088, .075), (.34, .072, .072), (.367, .073, .072)], 3, 28)


def bare_arms(g, mat, uv_upper=None, uv_lower=None):
    limb(g['UpperArmL'], 'Upper', mat, [(.05, .016, -.004), (.038, .038, -.003), (.012, .053, .001),
         (-.028, .054, .007), (-.062, .044, .012), (-.096, .048, .018), (-.13, .045, .025),
         (-.162, .037, .031), (-.174, .042, .033), (-.182, .037, .035)], uv=uv_upper)
    # elbow joint, then the forearm with a moulded seam
    ball(g['LowerArmL'], 'Elbow', mat, (0, 0, 0), .043, 16)
    limb(g['LowerArmL'], 'Fore', mat, [(-.022, .033, along(-.022)), (-.032, .044, along(-.032)),
         (-.058, .048, along(-.058)), (-.1, .042, along(-.1)), (-.128, .034, along(-.128)),
         (-.135, .043, along(-.135)), (-.166, .043, along(-.166)), (-.173, .034, along(-.173))], uv=uv_lower)


def bare(piece, color, roughness=.38, suffix=' skin'):
    g = begin(piece)
    skin = material(piece+suffix, color, roughness)
    BARE.skin(g['Torso'], 'Body', skin, -.032, .312, 64, 52)
    bare_neck(g['Torso'], skin)
    bare_arms(g, skin)
    finish(piece, g)


bare('Top_01', '#ac805c')
# The select screen's dark chest matches the face, with small glints and no
# broad lacquer strips (gZvqGoZZ3Ys frames 7 to 16).
bare('Top_03', '#4e2e1e', .46, '')
bare('Top_15', '#83582f')


# ------------------------------------------------------------- images

def rgb(color):
    return np.array([int(color[i:i+2], 16) for i in (1, 3, 5)], np.float32)


def noise(h, w, scale, seed):
    """Smooth value noise in 0..1, wrapping horizontally."""
    rng = np.random.default_rng(seed)
    gh, gw = h//scale+2, w//scale
    grid = rng.random((gh, gw))
    y = np.arange(h)/scale
    x = np.arange(w)/scale
    yi, xi = y.astype(int), x.astype(int)
    fy, fx = y-yi, x-xi
    fy, fx = fy*fy*(3-2*fy), fx*fx*(3-2*fx)
    a = grid[yi][:, xi % gw]
    b = grid[yi][:, (xi+1) % gw]
    c = grid[yi+1][:, xi % gw]
    d = grid[yi+1][:, (xi+1) % gw]
    return (a*(1-fx)+b*fx)*(1-fy[:, None])+(c*(1-fx)+d*fx)*fy[:, None]


def paint(image, color, mask):
    image += (rgb(color)-image)*np.clip(mask, 0, 1)[..., None]


def stroke(mask, X, Y, keys, width, steps=24, taper=True):
    """Add a brush stroke through (x, y) keys in metres."""
    pts = np.array(spline(keys, steps))
    for k, (px, py) in enumerate(pts):
        t = k/(len(pts)-1)
        r = width*(.35+.65*sin(pi*min(max(t, .06), .94))) if taper else width
        d = np.hypot(X-px, Y-py)
        np.maximum(mask, np.clip((r-d)/.003+.5, 0, 1), out=mask)


def torso_grid(body, y0, y1, w=512, h=320):
    """x, y and the front/back cosine of every texel of a Body.skin image."""
    a = ((np.arange(w)+.5)/w*2-1)*pi
    y = y1-(np.arange(h)+.5)/h*(y1-y0)
    rx = np.interp(y, body.table[:, 0], body.table[:, 1])
    X = rx[:, None]*(np.sign(np.sin(a))*np.abs(np.sin(a))**body.square)[None, :]
    Y = np.repeat(y[:, None], w, 1)
    C = np.repeat(np.cos(a)[None, :], h, 0)
    return X, Y, C


def tattoo_torso(color, ink, arm_marks=True):
    X, Y, C = torso_grid(BARE, -.032, .312)
    mask = np.zeros_like(X)
    front = np.where(C > -.2, X, 9)
    # a dragon that comes over the left shoulder, crosses the chest and coils on the belly
    stroke(mask, front, Y, [(.17, .235), (.125, .285), (.065, .262), (.07, .212), (.095, .175),
                            (.07, .14), (.028, .128)], .022)
    turns = [(.035+r*cos(t), .08+r*sin(t)) for t, r in
             zip(np.linspace(1.7, -6.0, 18), np.linspace(.048, .006, 18))]
    stroke(mask, front, Y, turns, .012, 10, False)
    for keys in [[(.115, .25), (.155, .2), (.135, .17)], [(.06, .25), (.012, .232), (-.012, .255)],
                 [(.08, .165), (.125, .13), (.11, .095)], [(.125, .285), (.11, .31)]]:
        stroke(mask, front, Y, keys, .011)
    head = np.hypot((front-.155)/1.1, Y-.222)
    np.maximum(mask, np.clip((.031-head)/.003, 0, 1), out=mask)
    scales = noise(*X.shape, 6, 4)
    image = np.zeros(X.shape+(3,), np.float32)+rgb(color)
    paint(image, ink, mask*(.84-.4*smooth_array(.55, .75, scales)))
    paint(image, ink, .25*smooth_array(.58, .8, noise(*X.shape, 14, 9))*(mask < .5)*(front > .01)*(front < 8))
    return image


def smooth_array(a, b, x):
    t = np.clip((x-a)/(b-a), 0, 1)
    return t*t*(3-2*t)


def tattoo_arm(color, ink, seed, cover):
    h, w = 256, 256
    image = np.zeros((h, w, 3), np.float32)+rgb(color)
    u = np.arange(w)/w
    v = np.arange(h)/h
    U, V = np.meshgrid(u, v)
    swirl = np.sin(2*pi*(U*2+V*1.6)+4*noise(h, w, 32, seed))
    mask = smooth_array(.25, .55, swirl)*smooth_array(cover[0], cover[0]+.08, V)*smooth_array(cover[1], cover[1]-.08, V)
    paint(image, ink, mask*(.85-.4*smooth_array(.55, .75, noise(h, w, 8, seed+1))))
    return image


def arm_uv(rows, n):
    return lambda j, i: (i/n, j/(rows-1))


# ------------------------------------------------------------- Top_16 tattoo

def top16():
    piece = 'Top_16'
    g = begin(piece)
    skin, ink = '#8a6440', '#2b2a1b'
    plain = material(piece+' skin', skin, .38)
    BARE.skin(g['Torso'], 'Body', material(piece+' print', None, .38, tattoo_torso(skin, ink).astype(np.uint8)),
              -.032, .312, 64, 52)
    bare_neck(g['Torso'], plain)
    bare_arms(g, material(piece+' arm', None, .38, tattoo_arm(skin, ink, 3, (.1, .9)).astype(np.uint8)))
    finish(piece, g)


top16()


# ------------------------------------------------------------- Top_24 tank

def top24():
    piece = 'Top_24'
    g = begin(piece)
    skin, ink = '#8a603f', '#3a2c22'
    plain = material(piece+' skin', skin, .38)
    BARE.skin(g['Torso'], 'Body', plain, -.032, .312, 56, 46)
    bare_neck(g['Torso'], plain)
    cloth = material(piece+' cloth', '#303a1c', .46)

    def top(a):
        s, c = abs(sin(a)), cos(a)
        centre = .228 if c > 0 else .262
        return float(np.interp(s, [0, .25, .42, .64, .78, 1], [centre, centre+.014, .31, .31, .232, .196]))

    BARE.skin(g['Torso'], 'Tank', cloth, -.034, .312, 72, 32, .0045, top, caps=False)
    hem = material(piece+' hem', '#222a14', .46)
    rim = [BARE.at((i/72*2-1)*pi, top((i/72*2-1)*pi), .006) for i in range(73)]
    sweep(g['Torso'], 'Neckline', hem, [(*p, .0035) for p in rim], steps=1, n=8)
    star = material(piece+' star', '#b9b49a', .4)
    cx, cy = .062, .198
    ring = [(cx, cy)]+[(cx+r*sin(t), cy+r*cos(t)) for t, r in
                       zip(np.linspace(0, 2*pi, 11), [.031, .013]*5+[.031])]
    rows = [[BARE.point(cx+(x-cx)*k, cy+(y-cy)*k, .008) for x, y in ring[1:-1]] for k in (.05, 1)]
    surface(g['Torso'], 'Star', star, rows, caps=False)
    bare_arms(g, material(piece+' arm', None, .38, tattoo_arm(skin, ink, 11, (.08, .72)).astype(np.uint8)))
    finish(piece, g)


top24()


# ------------------------------------------------------------- Top_18 frog

def top18():
    piece = 'Top_18'
    g = begin(piece)
    green = material(piece+' green', '#739b37', .24)
    # Broad shouldered box with a soft edge and a flat base, not a pear.
    def shell(top):
        return loft(g['Torso'], 'Shell', green, [(-.040, .10, .08), (-.036, .178, .134), (-.018, .208, .156),
                    (.03, .228, .172), (.09, .234, .178), (.15, .229, .172), *top], 3, 48, warp=lambda x, y, z, a:
                    (x*abs(sin(a))**-.14 if abs(sin(a)) > .01 else x, y,
                     z*abs(cos(a))**-.10 if abs(cos(a)) > .01 else z))
    # The icon has round shoulders and a short neck.
    icon_shell = shell([(.205, .213, .156), (.240, .188, .134), (.264, .148, .108), (.284, .112, .092),
                        (.304, .086, .082), (.335, .077, .077), (.372, .075, .075), (.377, .062, .062)])
    for s in (-1, 1):
        sweep(g['Torso'], 'Stub', green, [(s*.12, .222, 0, .04), (s*.175, .232, 0, .034),
              (s*.222, .228, 0, .03)], axis=(0, 0, 1), n=16)
    limb(g['UpperArmL'], 'Upper', green, [(.046, .012, -.002), (.035, .033, -.001), (.012, .044, 0),
         (-.02, .041, .004), (-.06, .033, upper_x(-.06)), (-.13, .031, upper_x(-.13)),
         (-.158, .033, upper_x(-.158)), (-.172, .042, upper_x(-.172)), (-.188, .036, .036)])
    ball(g['LowerArmL'], 'Elbow', green, (0, 0, 0), .04, 16)
    limb(g['LowerArmL'], 'Fore', green, [(-.02, .028, along(-.02)), (-.04, .033, along(-.04)),
         (-.08, .033, along(-.08)), (-.125, .029, along(-.125)), (-.137, .043, along(-.137)),
         (-.165, .043, along(-.165)), (-.174, .033, along(-.174))])
    finish(piece, g)
    # Worn, the shoulders stay broad and round over just under the chin: half widths
    # measured on rACwTMDssIE 269 s are .215, .185, .125 at y .24, .28, .32.
    bpy.data.objects.remove(icon_shell)
    shell([(.205, .222, .162), (.240, .213, .154), (.262, .200, .144), (.282, .180, .130), (.302, .152, .114),
           (.322, .121, .098), (.342, .097, .086), (.360, .083, .079), (.372, .076, .076), (.377, .062, .062)])


top18()


# ------------------------------------------------------------- jackets

def folds(x, y, c, a):
    return .0035*sin(31*y+2.2*sin(2*a))*smooth(.2, .06, y)+.002*sin(5*a+17*y)*smooth(.24, .1, y)


JACKET_KEYS = [(-.034, .147, .106), (.02, .137, .1), (.07, .132, .098), (.13, .15, .108),
               (.19, .175, .118), (.235, .193, .116), (.275, .18, .098), (.3, .13, .082), (.314, .082, .066)]
JACKET = Body(JACKET_KEYS, folds)


def shoulder_keys(top, mid, low):
    return [(.066, .016, -.008), (.052, .044, -.007), (.022, top, -.001), (-.03, top*.95, .006),
            (-.09, mid, upper_x(-.09)), (-.15, low, upper_x(-.15)), (-.182, low, upper_x(-.182)),
            (-.196, low*.8, .037)]


def neck(parent, mat):
    loft(parent, 'Neck', mat, [(.29, .08, .074), (.32, .072, .072), (.367, .073, .072)], 3, 28)


def collar(parent, mat, keys, name='Collar', n=12):
    """Thick roll around the neck from (x, y, z, w, h) keys of the left half."""
    full = keys+[(-x, y, z, w, h) for x, y, z, w, h in reversed(keys[:-1])]
    sweep(parent, name, mat, full, axis=(0, 1, 0), steps=5, n=n)


def panel(body, parent, name, mat, edges, off=.004, n=10):
    """Front inset between left and right x at each height: (y, x0, x1)."""
    pts = spline(edges, 5)
    rows = [[body.point(float(x0+(x1-x0)*i/n), float(y), off) for i in range(n+1)] for y, x0, x1 in pts]
    surface(parent, name, mat, rows, closed=False)


# ---- Top_13 blue quilted hoodie

def quilt_puff(s, y, period):
    return abs(sin(pi*(s+y)/period)*sin(pi*(s-y)/period))**.45


def top13():
    piece = 'Top_13'
    g = begin(piece)
    period, count = .052, 19
    scale = count*period/(2*pi)
    body = Body(JACKET_KEYS, lambda x, y, c, a:
                .0075*quilt_puff(a*scale, y, period)*smooth(.0, .02, y)*smooth(.31, .28, y))

    def diamonds(w, h, around, y0, y1):
        a = ((np.arange(w)+.5)/w*2-1)*pi
        y = y1-(np.arange(h)+.5)/h*(y1-y0)
        S, Y = np.meshgrid(a*around, y)
        p = np.abs(np.sin(pi*(S+Y)/period)*np.sin(pi*(S-Y)/period))**.45
        image = np.zeros((h, w, 3), np.float32)+rgb('#3a2aa5')
        paint(image, '#201668', smooth_array(.45, .15, p))
        paint(image, '#a29be8', smooth_array(.9, .98, p))
        return image.astype(np.uint8)

    cloth = material(piece+' quilt', None, .42, diamonds(768, 384, scale, -.032, .314))
    body.skin(g['Torso'], 'Body', cloth, -.032, .314, 95, 52)
    dark = material(piece+' rib', '#15122c', .5)
    skin = material(piece+' skin', '#4a2e22', .4)
    shirt = material(piece+' shirt', '#121016', .5)
    band(g['Torso'], 'Hem', dark, -.04, .008, .15, .149, ribs=40, depth=.002, n=80, flat=.73)
    neck(g['Torso'], skin)
    panel(body, g['Torso'], 'Shirt', shirt, [(.232, -.004, .004), (.27, -.034, .034), (.308, -.056, .056)], .009)
    zip_ = material(piece+' zip', '#b6b4c4', .3)
    body.line(g['Torso'], 'Zip', zip_, [(0, .005), (0, .1), (0, .232)], .0042, off=.009)
    edge = material(piece+' edge', '#3a2c9c', .42)
    collar(g['Torso'], edge, [(.008, .232, .128, .012, .01), (.052, .272, .112, .022, .018),
           (.098, .312, .066, .028, .024), (.112, .33, -.005, .032, .028), (.08, .332, -.072, .036, .03),
           (0, .318, -.098, .044, .036)])

    sleeve = material(piece+' sleeve', None, .42, diamonds(256, 192, .052*6/(2*pi), -.2, .06))

    def quilted(keys, part, name, y0, y1):
        pts = spline(keys, 7)
        rows = []
        for y, r, cx in pts:
            row = []
            for i in range(48):
                a = (i/48*2-1)*pi
                d = r+.0055*quilt_puff(a*.052*6/(2*pi), y, period)
                row.append((cx+d*sin(a), y, d*cos(a)))
            rows.append(row)
        surface(g[part], name, sleeve, rows, uv=lambda j, i: (i/48, (rows[j][0][1]-y0)/(y1-y0)))

    quilted(shoulder_keys(.056, .048, .043), 'UpperArmL', 'Upper', -.2, .06)
    quilted([(.012, .03, 0), (-.004, .045, 0), (-.04, .047, along(-.04)), (-.09, .045, along(-.09)),
             (-.138, .045, along(-.138))], 'LowerArmL', 'Fore', -.2, .06)
    band(g['LowerArmL'], 'Cuff', dark, -.175, -.132, .044, .048, along(-.175), along(-.132), ribs=18)
    finish(piece, g)


top13()


# ---- Top_17 purple biker jacket

def top17():
    piece = 'Top_17'
    g = begin(piece)
    purple = material(piece+' purple', '#2e1540', .32)
    dark = material(piece+' dark', '#1a1323', .34)
    pale = material(piece+' piping', '#c9bfd6', .35)
    JACKET.skin(g['Torso'], 'Body', purple, -.022, .314, 56, 42)
    neck(g['Torso'], dark)
    band(g['Torso'], 'Hem', pale, -.04, -.018, .146, .146, n=64, flat=.73)
    collar(g['Torso'], dark, [(.012, .31, .08, .022, .008), (.058, .318, .058, .026, .009),
           (.078, .322, 0, .028, .009), (.05, .324, -.062, .03, .009), (0, .324, -.075, .03, .009)])
    JACKET.line(g['Torso'], 'Piping', pale, [(.122, .288), (.138, .24), (.118, .17), (.082, .09), (.038, .03),
                (.004, -.018)], .0078, off=.004)
    JACKET.line(g['Torso'], 'Seam', pale, [(-.11, .006), (-.06, -.006), (-.004, -.012)], .0032, off=.003)
    JACKET.line(g['Torso'], 'Piping back', pale, [(.122, .285), (.112, .19), (.07, .02)], .004, off=.004, back=True)
    # the pale crest: a small spider with a tall head mark
    cx, cy = -.062, .198

    def mark(keys, w):
        JACKET.line(g['Torso'], 'Crest', pale, [(cx+x*1.3, cy+y*1.15) for x, y in keys], w*1.3, .0032, .004, steps=5)

    mark([(0, -.022), (0, .002), (0, .018)], .0095)
    mark([(0, .022), (0, .048)], .0036)
    mark([(-.014, .044), (0, .034), (.014, .044)], .0026)
    for s in (-1, 1):
        mark([(0, .006), (s*.022, .022), (s*.042, .008)], .0032)
        mark([(0, -.006), (s*.024, .0), (s*.038, -.022)], .0032)
        mark([(0, -.016), (s*.012, -.028), (s*.012, -.046)], .0028)
    limb(g['UpperArmL'], 'Upper', dark, shoulder_keys(.053, .042, .038))
    limb(g['LowerArmL'], 'Fore', dark, [(.012, .026, 0), (-.004, .04, 0), (-.05, .04, along(-.05)),
         (-.125, .035, along(-.125)), (-.14, .043, along(-.14))])
    band(g['LowerArmL'], 'Cuff', material(piece+' cuff', '#0e0b12', .4), -.176, -.126, .046, .048,
         along(-.176), along(-.126))
    finish(piece, g)


top17()


# ---- Top_25 short black jacket with flared blue-grey sleeves

def top25():
    piece = 'Top_25'
    g = begin(piece)
    black = material(piece+' black', '#111015', .34)
    slate = material(piece+' slate', '#27354a', .4)
    pale = material(piece+' piping', '#cfd0cc', .35)
    skin = material(piece+' skin', '#6e4732', .4)
    shirt = material(piece+' shirt', '#0a0a0d', .5)
    JACKET.skin(g['Torso'], 'Body', black, -.022, .314, 56, 42)
    band(g['Torso'], 'Hem', black, -.04, -.014, .15, .149, n=64, flat=.73)
    neck(g['Torso'], skin)
    panel(JACKET, g['Torso'], 'Inner', shirt, [(.245, -.004, .004), (.28, -.022, .022), (.308, -.044, .044)], .006)
    collar(g['Torso'], black, [(.046, .316, .068, .028, .008), (.076, .328, .036, .036, .009),
           (.082, .334, -.01, .038, .009), (.052, .336, -.062, .04, .009), (0, .336, -.075, .04, .009)])
    collar(g['Torso'], pale, [(.046, .342, .072, .0028, .0028), (.079, .362, .037, .0028, .0028),
           (.085, .37, -.01, .0028, .0028), (.054, .374, -.064, .0028, .0028), (0, .374, -.079, .0028, .0028)],
           'Collar edge', 8)
    for s in (-1, 1):
        JACKET.line(g['Torso'], 'Lapel', pale, [(s*.05, .304), (s*.026, .27), (s*.008, .235)], .0033, off=.008)
    JACKET.line(g['Torso'], 'Opening', pale, [(.006, .238), (.006, .12), (.006, -.022)], .0045, off=.005)
    JACKET.line(g['Torso'], 'Hem edge', pale, [(-.11, -.014), (0, -.018), (.11, -.014)], .0028, off=.006)
    limb(g['UpperArmL'], 'Shoulder', black, [(.066, .016, -.008), (.052, .046, -.007), (.022, .06, -.001),
         (-.012, .058, .004), (-.026, .05, .006)])
    limb(g['UpperArmL'], 'Upper', slate, [(-.01, .052, .004), (-.07, .048, upper_x(-.07)),
         (-.15, .049, upper_x(-.15)), (-.186, .047, upper_x(-.186)), (-.196, .036, .037)])

    def flare(y, a):
        return .004*cos(6*a)*smooth(-.05, -.17, y)

    limb(g['LowerArmL'], 'Fore', slate, [(.014, .028, 0), (-.006, .047, 0), (-.05, .047, along(-.05)),
         (-.1, .056, along(-.1)), (-.172, .074, along(-.172))], n=40, ridge=flare, caps=False)
    band(g['LowerArmL'], 'Cuff edge', pale, -.182, -.17, .075, .074, along(-.182), along(-.17))
    limb(g['LowerArmL'], 'Lining', black, [(-.174, .066, along(-.174)), (-.14, .046, along(-.14))], n=40)
    finish(piece, g)


top25()


# ---- Top_12 ochre crossover with a fur collar

def top12():
    piece = 'Top_12'
    g = begin(piece)
    ochre = material(piece+' ochre', '#b28522', .46)
    fur = material(piece+' fur', '#6e4e10', .55)
    linen = material(piece+' linen', '#bdbbb6', .48)
    sash = material(piece+' sash', '#17130f', .45)
    skin = material(piece+' skin', '#6e4732', .4)
    JACKET.skin(g['Torso'], 'Body', ochre, .024, .314, 56, 42)
    neck(g['Torso'], skin)
    # A deep V, open almost to the sash.
    panel(JACKET, g['Torso'], 'Shirt', linen, [(.112, -.006, .0), (.15, -.040, .030), (.22, -.080, .070),
          (.285, -.104, .096), (.31, -.098, .090)], .006)
    panel(JACKET, g['Torso'], 'Chest', skin, [(.262, -.006, .004), (.29, -.026, .024), (.312, -.036, .034)], .009)
    # crossover: the figure's right side passes over the left
    for keys, off in [([(-.106, .31), (-.086, .24), (-.040, .155), (.020, .095), (.078, .062)], .012),
                      ([(.098, .31), (.078, .24), (.032, .155), (.002, .118)], .009)]:
        JACKET.line(g['Torso'], 'Lapel', fur if off < .01 else ochre, keys, .017, .007, off, n=12)
    JACKET.line(g['Torso'], 'Lapel edge', fur, [(-.122, .306), (-.104, .24), (-.058, .155), (.004, .090),
                (.070, .054)], .006, off=.014)

    def tuft(x, y, z, w, h):
        return (x, y, z, w, h)

    keys = [tuft(.038, .272, .112, .012, .012), tuft(.072, .31, .084, .022, .02), tuft(.104, .322, .03, .028, .025),
            tuft(.1, .328, -.032, .03, .027), tuft(.06, .332, -.082, .032, .029), tuft(0, .326, -.098, .033, .03)]
    full = keys+[(-x, *rest) for x, *rest in reversed(keys[:-1])]
    pts = spline(full, 9)
    rng = np.random.default_rng(12)
    rows = []
    for j, (x, y, z, w, h) in enumerate(pts):
        t = Vector((pts[min(j+1, len(pts)-1)]-pts[max(0, j-1)])[:3]).normalized()
        u = Vector((0, 1, 0))
        v = t.cross(u).normalized()
        u = v.cross(t).normalized()
        rows.append([Vector((x, y, z))+(u*float(w*cos(k*2*pi/14))+v*float(h*sin(k*2*pi/14)))
                     * (1+float(rng.uniform(-.16, .16))) for k in range(14)])
    surface(g['Torso'], 'Fur', fur, rows)
    band(g['Torso'], 'Sash', sash, -.04, .034, .152, .146, ribs=0, n=64, flat=.73)

    def gathers(y, a):
        return .0058*abs(sin(62*y+.25*sin(a)))-.002

    limb(g['UpperArmL'], 'Upper', ochre, shoulder_keys(.058, .05, .046), ridge=gathers, steps=8)
    limb(g['LowerArmL'], 'Fore', ochre, [(.012, .03, 0), (-.004, .047, 0), (-.045, .05, along(-.045)),
         (-.1, .047, along(-.1)), (-.142, .046, along(-.142)), (-.152, .037, along(-.152))], ridge=gathers, steps=10)
    limb(g['LowerArmL'], 'Wrist', skin, [(-.13, .034, along(-.13)), (-.15, .043, along(-.15)),
         (-.17, .042, along(-.17)), (-.176, .032, along(-.176))])
    finish(piece, g)


top12()


# ---- Top_23 grey and black mottled wrap

def mottled(w, h, grey_rows, seed):
    """grey_rows(v) gives how grey each image row is, v going up."""
    v = 1-(np.arange(h)+.5)/h
    amount = np.repeat(grey_rows(v)[:, None], w, 1)
    cloud = noise(h, w, 64, seed)*.7+noise(h, w, 16, seed+1)*.3
    amount = smooth_array(.35, .65, amount+(cloud-.5)*.9)
    image = np.zeros((h, w, 3), np.float32)+rgb('#18171b')
    paint(image, '#77757b', amount)
    paint(image, '#a3a1a6', amount*smooth_array(.5, .85, noise(h, w, 32, seed+2)))
    paint(image, '#2b2a30', amount*smooth_array(.78, .86, noise(h, w, 16, seed+3)))
    return image.astype(np.uint8)


def top23():
    piece = 'Top_23'
    g = begin(piece)
    black = material(piece+' black', '#151419', .4)
    cloth = material(piece+' mottle', None, .4,
                     mottled(512, 256, lambda v: smooth_array(.46, .66, v), 23))
    arm = material(piece+' sleeve', None, .4, mottled(256, 256, lambda v: .56+0*v, 51))
    JACKET.skin(g['Torso'], 'Body', cloth, -.022, .314, 56, 42)
    neck(g['Torso'], black)

    def wraps(y, a):
        return .0045*abs(sin(105*y+.8*sin(a)))

    rows = [[(x*(1.0+wraps(y, a)/.14), y, z*(1.0+wraps(y, a)/.1)) for a, (x, _, z) in
             (((i/64*2-1)*pi, JACKET.at((i/64*2-1)*pi, y, .006)) for i in range(64))]
            for y in np.linspace(-.04, .112, 40)]
    surface(g['Torso'], 'Wrap', black, rows)
    collar(g['Torso'], black, [(.01, .288, .1, .007, .007), (.05, .306, .074, .012, .011),
           (.072, .316, .004, .013, .012), (.045, .32, -.058, .014, .012), (0, .318, -.07, .014, .012)])
    limb(g['UpperArmL'], 'Upper', arm, shoulder_keys(.055, .045, .042))
    limb(g['LowerArmL'], 'Fore', arm, [(.012, .028, 0), (-.004, .044, 0), (-.05, .044, along(-.05)),
         (-.1, .042, along(-.1)), (-.128, .045, along(-.128))])
    limb(g['LowerArmL'], 'Cuff', black, [(-.118, .044, along(-.118)), (-.135, .049, along(-.135)),
         (-.178, .066, along(-.178)), (-.183, .056, along(-.183))], n=32)
    finish(piece, g)


top23()

for root in [o for o in bpy.context.scene.objects if o.type == 'EMPTY' and o.name.endswith(('Torso', 'UpperArmL', 'LowerArmL'))]:
    print('[COSTUME] verts', root.name, sum(len(o.data.vertices) for o in root.children))
# ---- Top_08 and Top_09: Master Bao's toggled jacket in yellow and black dyes

def toggled(piece, cloth, dark, green, cord, bar, skin):
    g = begin(piece)
    torso = g['Torso']
    body = Body(JACKET_KEYS, folds)

    def neckline(a):
        c = cos(a)
        return .312-.088*smooth(.55, 1, c)-.012*smooth(.2, .55, c)

    body.skin(torso, 'Chest', skin, .17, .312, 48, 14, -.007)
    bare_neck(torso, skin)
    body.skin(torso, 'Jacket', cloth, -.036, .312, 56, 28, 0, neckline, caps=False, thickness=.005)
    ring = [(*body.at(angle, neckline(angle), .003), .013, .010) for angle in np.linspace(-pi, pi, 61)]
    sweep(torso, 'Jacket', cloth, ring, axis=(0, 1, 0), steps=1, n=10, caps=False)
    for s in (-1, 1):                                     # turned lapels
        keys = [(s*.090, .300, .012), (s*.068, .272, .026), (s*.042, .244, .024), (s*.016, .220, .006)]
        sweep(torso, 'Jacket', cloth, [(*body.point(x, y, .010), w, .006) for x, y, w in keys],
              axis=(1, 0, 0), steps=4, n=10)
    body.line(torso, 'Placket', dark, [(0, .218), (.002, .12), (0, -.03)], .0025, off=.001)
    for y in (.198, .168, .138, .108):
        body.line(torso, 'Closure', bar, [(-.034, y+.002), (0, y), (.034, y+.002)], .0042, off=.004, n=6)
        for x in (-.034, .034):
            ball(torso, 'Closure', bar, body.point(x, y+.002, .005), .0068, 8)
    # Green sash ends: a broad leaf across the figure's right flank and a strip on the left.
    for keys in ([(-.150, .170, .010), (-.128, .125, .030), (-.090, .070, .036), (-.052, .018, .028),
                  (-.020, -.030, .008)],
                 [(.146, .165, .008), (.139, .115, .017), (.132, .06, .020), (.128, .005, .018), (.122, -.034, .006)]):
        sweep(torso, 'Sash', green, [(*body.point(x, y, .008), w, .008) for x, y, w in keys],
              axis=(1, 0, 0), steps=4, n=12)
    belt = [(*body.at(a, .038+.004*sin(a), .017), .0062) for a in np.linspace(-pi, pi, 41)]
    sweep(torso, 'Cord', cord, belt, axis=(0, 1, 0), steps=1, n=8, caps=False)
    puff = lambda y, a: .0045*sin(y*150+1.1*sin(a))
    limb(g['UpperArmL'], 'Sleeve', cloth, shoulder_keys(.062, .055, .050), 24, 4, puff)
    limb(g['LowerArmL'], 'Elbow', cloth, [(.044, .03, 0), (.030, .048, 0), (0, .054, 0), (-.030, .053, along(-.03)),
         (-.056, .050, along(-.056))], 24, 4, puff)
    band(g['LowerArmL'], 'Roll', cloth, -.050, -.082, .057, .056, along(-.05), along(-.082), n=24)
    limb(g['LowerArmL'], 'Fore', skin, [(-.060, .040, along(-.06)), (-.10, .039, along(-.1)), (-.128, .033, along(-.128)),
         (-.135, .041, along(-.135)), (-.166, .041, along(-.166)), (-.173, .034, along(-.173))], 20, 2)
    finish(piece, g)


toggled('Top_08', material('Ochre dye', '#ffffff', .34, mottle('#dab726', '#8a701a', '#e8cf55', 11, blotch=.55)),
        material('Ochre seam', '#5d4a12', .45), material('Ochre sash', '#2f7a4c', .32), material('Ochre cord', '#8a6a35', .4),
        material('Ochre toggles', '#d9cfae', .4), material('Ochre skin', '#c08e66', .34))
toggled('Top_09', material('Ink cloth', '#201c20', .4), material('Ink seam', '#0c0a0c', .45),
        material('Ink sash', '#8c1f1c', .34), material('Ink cord', '#7a5a2c', .4),
        material('Ink toggles', '#b9b3a8', .4), material('Ink skin', '#c08e66', .34))
# ---- Top_05 and Top_14: V-neck wraps with a banded midriff and bell sleeves

def kimono(piece, cloth, trim, midriff, split, skin, cuff=None, crest=None, dragon=None):
    g = begin(piece)
    torso = g['Torso']
    body = Body(JACKET_KEYS, folds)

    def neckline(a):
        c = cos(a)
        return .312-.105*max(0, 1-abs(a)/.62)-.010*smooth(.2, .6, c)   # a straight V

    body.skin(torso, 'Chest', skin, .18, .312, 40, 10, -.007)
    bare_neck(torso, skin)
    body.skin(torso, 'Wrap', cloth, split, .312, 56, 24, 0, neckline, caps=False, thickness=.005)
    ring = [(*body.at(angle, neckline(angle), .003), .009, .007) for angle in np.linspace(-pi, pi, 61)]
    sweep(torso, 'Trim', trim, ring, axis=(0, 1, 0), steps=1, n=8, caps=False)
    ribs = 4 if split > .08 else 2
    rows = [[body.at((i/56*2-1)*pi, float(y), -.002+.007*abs(sin(pi*ribs*(y+.036)/(split+.044)))**.6) for i in range(56)]
            for y in np.linspace(-.036, split+.008, 26)]
    surface(torso, 'Midriff', midriff, rows)
    if crest:
        ring = [(.088+.030*cos(t), .192+.030*sin(t)) for t in np.linspace(0, 2*pi, 21)]
        body.line(torso, 'Crest', crest, ring, .0042, off=.004, steps=1, n=6)
        for keys in ([(.074, .176), (.088, .212)], [(.102, .176), (.088, .212)], [(.079, .190), (.098, .190)]):
            body.line(torso, 'Crest', crest, keys, .0036, off=.004, steps=3, n=6)
    if dragon:
        for keys, w in (([(.030, .262), (.075, .252), (.108, .222), (.085, .196), (.048, .200), (.052, .222), (.080, .222)], .0095),
                        ([(.108, .222), (.124, .190), (.098, .168), (.070, .176)], .0075)):
            body.line(torso, 'Dragon', dragon, keys, w, .0016, .0016, steps=5)
    limb(g['UpperArmL'], 'Upper', cloth, shoulder_keys(.056, .046, .044))
    limb(g['LowerArmL'], 'Fore', cloth, [(.014, .028, 0), (-.006, .044, 0), (-.05, .045, along(-.05)),
         (-.105, .054, along(-.105)), (-.150, .064, along(-.150))], n=32, caps=False)
    end = cuff or cloth
    limb(g['LowerArmL'], 'Cuff', end, [(-.146, .060, along(-.146)), (-.150, .066, along(-.150)),
         (-.180, .074, along(-.180)), (-.184, .068, along(-.184)), (-.165, .050, along(-.165))], n=32, caps=False)
    limb(g['LowerArmL'], 'Wrist', skin, [(-.12, .034, along(-.12)), (-.173, .034, along(-.173))], 16, 1)
    finish(piece, g)


ink = material('Wrap ink', '#141216', .4)
kimono('Top_05', material('White wrap', '#dcd6d6', .4), ink, ink, .030, material('White wrap skin', '#a87a5c', .36),
       crest=material('Wrap crest', '#a3242c', .36))
kimono('Top_14', material('Teal wrap', '#178165', .34), ink, material('Gold sash', '#a8903c', .36), .118,
       material('Teal wrap skin', '#3a2a24', .36), cuff=ink, dragon=material('Teal dragon', '#0d3a2e', .4))

export('tops')
