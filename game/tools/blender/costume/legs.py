"""Modeled legs that no fighter donor covers: ruffled wide trousers, bell
flares, knee breeches, blue crops, slim purple trousers and the frog legs.
Each has a Pelvis, Thigh and Shin shell. The donor keeps its joint balls.
"""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
from lib import *
start()

HIP, KNEE = (.081, 0, 0), (.015, -.329, .02)


def smooth(a, b, x):
    t = min(1, max(0, (x-a)/(b-a)))
    return t*t*(3-2*t)


def bump(x, center, sigma):
    return math.exp(-((x-center)/sigma)**2)


def shell(parent, name, mat, keys, relief=None, square=1, **options):
    """Loft whose relief(y, a) pushes the wall outward; a = 0 is the front."""
    def warp(x, y, z, a):
        d = relief(y, a) if relief else 0
        s, c = sin(a), cos(a)
        if square != 1:
            x *= abs(s)**(square-1) if s else 1
            z *= abs(c)**(square-1) if c else 1
        return x+d*s, y, z+d*c
    return loft(parent, name, mat, keys, options.pop('steps', 4), options.pop('n', 32), warp, **options)


def begin(piece):
    return group(piece, 'Pelvis'), group(piece, 'ThighL'), group(piece, 'ShinL')


def finish(piece):
    mirror(piece, 'ThighL', 'ThighR')
    mirror(piece, 'ShinL', 'ShinR')
    icon = group(piece, 'Icon')
    for joint, side, offset in [('Pelvis', 1, (0, 0, 0)), ('ThighL', 1, HIP), ('ThighR', -1, HIP),
                                ('ShinL', 1, tuple(a+b for a, b in zip(HIP, KNEE))),
                                ('ShinR', -1, tuple(a+b for a, b in zip(HIP, KNEE)))]:
        for ob in list(bpy.data.objects[f'{piece}__{joint}'].children):
            copy = bpy.data.objects.new(ob.name, ob.data.copy())
            bpy.context.collection.objects.link(copy)
            copy.parent = icon
            for v in copy.data.vertices:
                v.co += Vector((side*offset[0], -offset[2], offset[1]))


def hips(parent, mat, waist=.140, seat=.166, low=-.105, crease=1.0, depth=.112):
    """Trouser top: flat waist, full seat and a crotch that rises at the sides."""
    def warp(x, y, z, a):
        front = max(0, cos(a))
        z *= 1-.42*smooth(.02, -.085, y)*bump(x, 0, .042)
        d = crease*.006*(bump(abs(x), .055+.35*(.02-y), .012)-.7*bump(abs(x), .03, .012))*front*smooth(.02, -.03, y)
        return x+d*sin(a), y, z+d*cos(a)-crease*.004*bump(x, 0, .005)*front*smooth(.04, -.01, y)
    return loft(parent, 'Yoke', mat, [(.05, waist, depth-.012), (.02, waist+.008, depth-.006), (-.025, seat-.008, depth-.010),
        (-.06, seat-.014, depth-.014), (low, seat*.62, depth*.8), (low-.014, seat*.4, depth*.5)], 4, 48, warp)


def waistband(parent, mat, waist=.142, y=.034, h=.013, z=.103):
    return shell(parent, 'Belt', mat, [(y-h, waist+.003, z-.002), (y-h*.8, waist+.008, z+.003),
        (y+h*.8, waist+.006, z+.001), (y+h, waist, z-.004)], steps=2, n=56)


def cord(parent, mat, tilt=.020, y=.004, w=.0066):
    # Lies on the yoke at every height instead of standing off at the hips.
    keys = []
    for a in np.linspace(-pi, pi, 33):
        h = y-tilt*sin(a)
        wide, deep = (float(np.interp(h, (-.025, .02, .05), v))+.0035 for v in ((.161, .162, .155), (.107, .111, .108)))
        keys.append((wide*sin(a), h, deep*cos(a), w))
    return sweep(parent, 'Cord', mat, keys, axis=(0, 1, 0), steps=2, n=8, caps=False)


def calf(parent, mat, top=-.04, r0=.036, r1=.025, end=-.372):
    x, z = .036/-.384, -.02/-.384
    keys = [(y, r, r, y*x, y*z) for y, r in [(top, r0), (-.12, (r0*1.06)), (-.22, (r0+r1)/2),
                                             (-.32, r1), (end, r1*1.08)]]
    return shell(parent, 'Calf', mat, keys, steps=3, n=24)


def folds(*rows):
    """Slanted fabric rolls. Each is (y, angle, height, slant, width_y, width_a)."""
    def relief(y, a):
        d = 0
        for yy, aa, height, slant, wy, wa in rows:
            u = (a-aa+pi) % (2*pi)-pi
            d += height*bump(y, yy+slant*u, wy)*bump(u, 0, wa)
        return d
    return relief


# ---------------------------------------------------- 01 wide ruffled trousers
piece = 'Legs_01'
p, t, s = begin(piece)
black = material(piece+'Cloth', '#28252b', .46)
cream = material(piece+'Belt', '#d9cfb8', .4)
hips(p, black, .146, .176, crease=.8)
waistband(p, cream, .148, .036, .010, .106)
ball(p, 'Buckle', cream, (0, .034, .112), (.020, .012, .007), 14)
shell(t, 'WideThigh', black, [(.028, .066, .076), (-.02, .090, .099, .003), (-.12, .092, .101, .012, .004),
    (-.24, .098, .102, .022, .012), (-.335, .112, .108, .031, .02)],
    folds((-.10, .5, .006, .05, .02, .7), (-.20, -.5, .006, -.05, .02, .7), (-.28, 1.4, .009, .02, .018, 1.0)))


def ruffles(y, a):
    side = .55+.45*abs(sin(a))
    return side*.011*(abs(sin((y+.012*sin(3*a)+.02)*pi/.062))-.5)*smooth(.02, -.03, y)


shell(s, 'Ruffles', black, [(.035, .106, .100, .018, 0), (-.02, .126, .114, .024, 0), (-.10, .144, .128, .030, 0),
    (-.19, .152, .136, .034, 0), (-.27, .147, .134, .036, 0), (-.33, .128, .120, .036, 0),
    (-.352, .098, .094, .036, 0), (-.350, .05, .05, .036, 0)], ruffles, n=64)
finish(piece)

# --------------------------------------------------------------- 03 bell flares
piece = 'Legs_03'
p, t, s = begin(piece)
satin = material(piece+'Satin', '#0f0d12', .34)
hips(p, satin, .128, .150, crease=.5, depth=.104)
shell(t, 'Flare', satin, [(.028, .056, .068), (-.02, .078, .090, .002), (-.12, .078, .088, .008, .004),
    (-.23, .071, .077, .012, .012), (-.335, .068, .073, .015, .02)], folds((-.05, .3, .004, .06, .015, .7)))
shell(s, 'Bell', satin, [(.035, .062, .066, -.002), (-.02, .069, .073, .002), (-.12, .072, .077, .012, -.004),
    (-.22, .084, .090, .024, -.008), (-.30, .099, .104, .033, -.012), (-.362, .113, .118, .038, -.012)],
    lambda y, a: .006*cos(5*a)*smooth(-.2, -.36, y), caps=False, thickness=.006)
finish(piece)


# ----------------------------------------------------------- 08, 09 knee breeches
def breeches(piece, cloth, rope, skin, baggy):
    p, t, s = begin(piece)
    hips(p, cloth, .152, .168, crease=1.3, depth=.121)   # clear of the bare torso
    cord(p, rope)
    creases = folds((-.09, .35, .007, .10, .012, .5), (-.12, -.4, .007, -.10, .012, .5),
        (-.19, .1, .009, .09, .013, .6), (-.235, -.35, .010, -.07, .013, .6), (-.28, .4, .009, .05, .013, .7),
        (-.22, 1.7, .008, .04, .016, .8), (-.29, -1.8, .008, .03, .016, .8), (-.24, 3.0, .008, .05, .016, .7))
    relief = creases if baggy else lambda y, a: .3*creases(y, a)
    shell(t, 'Breeches', cloth, [(.028, .064, .076), (-.02, .088, .102, .002), (-.11, .088, .097, .009, .004),
        (-.20, .083, .088, .013, .012), (-.28, .075, .079, .015, .018), (-.335, .067, .070, .015, .02)], relief)
    shell(s, 'Gather', cloth, [(.035, .062, .064), (.0, .068, .071), (-.035, .064, .068, .003, -.002),
        (-.060, .050, .053, .005, -.003), (-.072, .043, .046, .006, -.004), (-.066, .03, .03, .006, -.004)],
        lambda y, a: (.005 if baggy else .001)*(cos(6*a+40*y)+bump(y, -.02+.02*a, .012)))
    calf(s, skin, top=-.03)
    finish(piece)


breeches('Legs_08', material('Legs_08Dye', '#ffffff', .36, mottle('#c09a1c', '#95791c', '#d2b43a', 4, blotch=.52)),
         material('Legs_08Cord', '#7a5a2a', .4), material('Legs_08Skin', '#c08f6e', .32), True)
breeches('Legs_09', material('Legs_09Cloth', '#17141a', .42),
         material('Legs_09Cord', '#9c2620', .4), material('Legs_09Skin', '#d6ac86', .32), False)

# ---------------------------------------------------------------- 14 blue crops
piece = 'Legs_14'
p, t, s = begin(piece)
blue = material(piece+'Vinyl', '#2a5cc2', .27)
trim = material(piece+'Hem', '#dcd6e0', .36)
hips(p, blue, .143, .170, crease=2.0)
waistband(p, material(piece+'Band', '#6d1f38', .36), .150, .012, .012, .108)
ball(p, 'Buckle', trim, (0, .012, .116), (.022, .007, .005), 12)
shell(t, 'Crop', blue, [(.028, .064, .076), (-.02, .087, .099, .003), (-.12, .087, .096, .010, .006),
    (-.23, .083, .087, .014, .014), (-.335, .083, .085, .017, .02)],
    folds((-.055, -.55, .014, -.12, .013, .5), (-.10, -.35, .013, -.16, .013, .5), (-.05, .6, .012, .12, .013, .5),
          (-.17, .25, .011, .12, .015, .5), (-.29, -.2, .010, .05, .014, .7), (-.27, 2.9, .007, .08, .015, .8)))
shell(s, 'Leg', blue, [(.035, .074, .077, .002), (-.03, .083, .085, .004), (-.13, .082, .086, .014, -.004),
    (-.21, .088, .092, .022, -.008), (-.258, .094, .098, .026, -.010)],
    folds((-.05, .3, .006, .07, .014, .6), (-.13, -.4, .006, -.09, .015, .6), (-.20, .2, .007, .05, .013, .8),
          (-.225, -1.2, .006, .04, .012, .8)), caps=False, thickness=.006)
shell(s, 'Hem', trim, [(-.250, .092, .096, .026, -.010), (-.256, .099, .103, .026, -.010),
    (-.268, .100, .104, .027, -.010), (-.273, .091, .095, .027, -.010)], steps=2, caps=False, thickness=.004)
calf(s, material(piece+'Skin', '#6b4634', .34), r0=.034, r1=.032)
finish(piece)

# -------------------------------------------------------------- 15 slim purple
piece = 'Legs_15'
p, t, s = begin(piece)
plum = material(piece+'Cloth', '#2a1c33', .4)
dark = material(piece+'Strap', '#17111d', .36)
hips(p, plum, .141, .160, crease=.8)
waistband(p, dark, .143, .026, .021, .105)
sweep(p, 'Plate', material(piece+'Plate', '#3a2d4c', .3), [(-.092, .026, .088, .021, .005), (-.05, .026, .109, .022, .005),
    (-.014, .026, .116, .021, .005)], axis=(0, 1, 0), steps=2, n=4)
shell(t, 'Slim', plum, [(.028, .060, .072), (-.02, .082, .093, .002), (-.12, .080, .088, .008, .004),
    (-.23, .069, .075, .013, .012), (-.335, .062, .066, .015, .02)],
    folds((-.10, .3, .005, .09, .012, .7), (-.18, -.3, .006, -.07, .012, .7), (-.26, .2, .006, .05, .012, .8)))
shell(t, 'Pocket', dark, [(-.115, .080, .070, .018, .004), (-.122, .087, .074, .018, .005), (-.185, .082, .070, .020, .008),
    (-.194, .072, .062, .020, .009)], steps=2)
shell(s, 'Taper', plum, [(.035, .054, .058), (-.02, .063, .067, .003), (-.09, .058, .062, .009, -.004),
    (-.18, .047, .050, .017, -.009), (-.27, .037, .040, .025, -.014), (-.365, .032, .035, .034, -.019)],
    folds((-.03, 0, .006, .05, .012, 1), (-.10, .2, .005, -.05, .012, 1)))
for y in (-.235, -.285, -.335):
    r = .043+.09*(y+.235)
    shell(s, 'Bind', dark, [(y-.013, r-.004, r-.001, -y*.094, y*.052), (y-.010, r, r+.003, -y*.094, y*.052),
        (y+.010, r+.002, r+.005, -y*.094, y*.052), (y+.013, r-.002, r+.001, -y*.094, y*.052)], steps=1, n=28)
finish(piece)

# -------------------------------------------------------------- 16 frog legs
piece = 'Legs_16'
p, t, s = begin(piece)
frog = material(piece+'Skin', '#5e8232', .27)
hips(p, frog, .152, .168, low=-.11, crease=0, depth=.122)
shell(t, 'Haunch', frog, [(.028, .062, .078), (-.02, .086, .104, .003), (-.10, .083, .098, .008, .004),
    (-.20, .064, .072, .012, .010), (-.29, .049, .053, .014, .018), (-.318, .046, .049, .015, .02)], steps=6)
shell(t, 'Cuff', frog, [(-.300, .046, .049, .015, .019), (-.305, .055, .058, .015, .019),
    (-.322, .055, .058, .015, .020), (-.329, .046, .049, .015, .020)], steps=2, n=32)
calf(s, material(piece+'Shin', '#54782f', .3), top=-.005, r0=.040, r1=.027)
finish(piece)
export('legs')
