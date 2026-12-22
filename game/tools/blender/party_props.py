"""Build the six party props with blender --background --python game/tools/blender/party_props.py.

Godot metres, Y up, camera on +Z. The basket stands on Y=0. Hats share the
head origin and face +X. The remaining props attach at their body centres.
"""
import sys
from math import cos, sin, tau
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from forms import (TO_BLENDER, V, X, Y, Z, ball, band, circle, cylinder,
                   export, finish, hoop, lathe, mat, reset, rot, skin, tube)

ORIGIN = (0, 0, 0)
FRONT = rot(90, 'X')
SIDES = (-1, 1)

ink = mat('Midnight', '15132E', .21, coat=.48)
milk = mat('Milk glass', 'FFF8D9', .23, coat=.32)
shine = mat('Catchlight', 'FFFFFF', .19, light=.48)
gold = mat('Marigold enamel', 'FFBC23', .24, .26, .42)
chilli = mat('Chilli', 'F53216', .23, coat=.52)
jade = mat('Kingfisher', '009B80', .22, coat=.49)
mint = mat('Seafoam', '50F799', .25, coat=.34)


def eye(center, radius, facing=0):
    """A raised socket and a pair of pad-printed highlights."""
    turn = rot(facing, 'Y')
    for m, x, y, z, r, depth in [
        (ink, 0, 0, -.11, 1.08, .64), (milk, 0, 0, 0, 1, .65),
        (ink, 0, .02, .49, .68, .32), (shine, -.24, .27, .77, .195, .07),
        (shine, .26, -.18, .77, .08, .04),
    ]:
        pos = V(center) + turn @ V((x, y, z)) * radius
        ball(m, pos, V((r, r, depth))*radius, 20 if r > .5 else 8, turn)


def pivot(name, parent, x):
    """Keep the authored pose while moving the origin to the hinge pin."""
    ob = finish(name)
    offset = TO_BLENDER @ (X*x)
    for v in ob.data.vertices:
        v.co -= offset
    ob.parent = parent
    bpy.context.view_layer.update()
    ob.location = offset - parent.matrix_world.translation
    return ob


def fish():
    citrus = mat('Citrus', 'D0FA36', .24, coat=.4)
    orange = mat('Baoerine', 'FF6C10', .24, coat=.45)
    # Plump cheek shell and stepped back. Lathe height runs tail to nose.
    axial = rot(-90)
    lathe(jade, ORIGIN, [(-.135,.11,.082),(-.128,.139,.108),(-.105,.161,.122),
          (-.05,.178,.136),(.016,.185,.14),(.056,.18,.134),(.08,.158,.116)], 32, axial)
    lathe(mint, ORIGIN, [(.04,.162,.121),(.05,.178,.135),(.062,.182,.137),
          (.115,.177,.136),(.166,.155,.124),(.206,.119,.101),(.24,.066,.064),
          (.244,.04,.042)], 32, axial)
    ball(milk, (.111,-.088,0), (.123,.095,.119), 24)
    hoop(orange, (.243,-.032,0), .043, .016, axial)
    ball(ink, (.246,-.032,0), (.008,.034,.034))
    # Each fin is lofted through asymmetric sections, with a raised leading ray.
    lathe(orange, ORIGIN, [(.112,.116,.031,-.036),(.179,.108,.026,-.043),
          (.215,.087,.021,-.061),(.253,.054,.014,-.104),(.265,.018,.008,-.139)], 16)
    tube(gold, [(.061,.166,0),(.024,.218,0),(-.054,.257,0),(-.141,.264,0)],
         [.014,.013,.011,.008])
    for s in SIDES:
        eye((.153,.039,.123*s), .076, 0 if s > 0 else 180)
        ball(orange, (.111,-.051,.132*s), (.032,.017,.009), 12)
        tube(gold, [(.239,-.055,.034*s),(.223,-.099,.065*s),(.181,-.12,.092*s),
                    (.16,-.109,.102*s)], [.01,.009,.007,.004])
        tube(orange, [(.049,-.054,.126*s),(.008,-.104,.164*s),
             (-.063,-.151,.195*s),(-.09,-.157,.202*s)], [.025,.041,.032,.007], 12, 1.18)
        tube(gold, [(.035,-.037,.138*s),(-.01,-.081,.18*s),
             (-.059,-.118,.202*s),(-.087,-.153,.204*s)], [.009,.009,.007,.004])
        # Staggered overlapping scales follow the curved flank.
        for i in range(3):
            x = -.083 + i*.05
            for j in range(-1, 2):
                y = j*.066 + (i%2)*.03
                z = (.128 + i*.006) * (1 - (y/.178)**2)**.5
                ball(citrus if j == 1 else mint, (x,y,z*s), (.039,.036,.01),
                     12, rot(-s*y*280,'X') @ rot(-s*8,'Y'), 5)
    body = finish('Koi')
    hinge = -.143
    ball(ink, (hinge,0,0), (.078,.136,.098), 20)
    lathe(jade, ORIGIN, [(-.308,.046,.04),(-.281,.071,.054),(-.217,.098,.077),
          (-.161,.135,.103),(-.151,.132,.1),(-.148,.102,.086)], 24, axial)
    for s in SIDES:
        cylinder(gold, (hinge,0,.084*s), (hinge,0,.123*s), .032, 16, bevel=.006)
        ball(jade, (hinge,0,.123*s), (.014,.014,.004), 12)
        for j in (-1, 1):
            ball(citrus, (-.211,j*.034,s*.076), (.041,.031,.011), 12,
                 rot(s*20,'Y') @ rot(-s*j*16,'X'), 5)
    tail = pivot('Tail', body, hinge)
    ball(ink, (-.301,0,0), .056)
    for s in SIDES:
        path = [(-.301,0,0),(-.358,s*.043,0),(-.423,s*.092,0),
                (-.467,s*.151,0),(-.474,s*.177,0)]
        tube(orange, path, [.034,.045,.036,.02,.006], 14, 1.6)
        tube(gold, [(-.306,s*.032,0),(-.359,s*.116,0),
             (-.433,s*.165,0),(-.471,s*.176,0)], [.012,.016,.012,.006])
        for side in SIDES:
            tube(chilli, [(x,y,side*z) for (x,y,_),z in zip(path,[.031,.044,.035,.019,.005])],
                 [.004,.008,.007,.005,.002], 6)
    pivot('Fan', tail, -.301)
    export('props', 'plastic_fish')


def basket():
    honey = mat('Honey bamboo', 'FFBE58', .33, coat=.26)
    cane = mat('Split cane', 'CB6A21', .38, coat=.19)
    wheat = mat('Wheat', 'FFDE84', .34, coat=.22)
    red = mat('Vermilion lacquer', 'B61922', .26, coat=.49)
    dark = mat('Lacquered wood', '253041', .29, coat=.4)
    lathe(dark, ORIGIN, [(0,.79),(.018,.85),(.071,.85),(.097,.82),
          (.133,.68),(.21,.59),(.26,.61),(.3,.68),(.33,.67)], 48)
    band(red, .151, .694, .063, n=48)
    for y,r in [(.075,.837),(.194,.633),(.297,.678)]:
        hoop(gold, Y*y, r, .019, n=48)
    cylinder(cane, (0,.31,0), (0,.39,0), .665, 48, .7, .018)
    # Alternate the path of each horizontal cane inside/outside the staves.
    def radius(y):
        return .68 + (y-.35)*.4

    count = 20
    for i in range(count):
        turn = rot(i*360/count,'Y')
        skin(honey, [[turn @ V((u,y,radius(y)+v))
                      for u,v in [(-.054,-.016),(.054,-.016),(.054,.016),(-.054,.016)]]
                     for y in (.33,1.25)])
    for row in range(8):
        rings = []
        for step,(c,s) in enumerate(circle(4*count)):
            # Cosine peaks at every other stave, with half a period per crossing.
            wave = .051*cos(tau*(step/4 + row/2))
            ring = []
            for dy,dr in [(-.046,-.011),(-.046,.011),(-.038,.018),(.038,.018),
                          (.046,.011),(.046,-.011),(.038,-.018),(-.038,-.018)]:
                y = .402 + row*.103 + dy
                r = radius(y)+wave+dr
                ring.append((r*c,y,r*s))
            rings.append(ring)
        skin(cane if row%2 else wheat, rings, closed=True)
    hoop(red, Y*.36, .69, .071, n=48, k=8)
    lathe(red, ORIGIN, [(1.135,.978),(1.14,1.071),(1.174,1.101),(1.26,1.154),
          (1.28,1.14),(1.28,1.027),(1.25,1.005),(1.15,.97)], 64, closed=True)
    hoop(gold, Y*1.166, 1.102, .02, n=64)
    hoop(wheat, Y*1.28, 1.085, .069, n=48, k=10)
    for i in range(10):
        turn = rot(i*36,'Y')
        for offset in (-.019,.019):
            hoop(red, turn @ V((offset,1.28,1.085)), .068, .013,
                 turn @ rot(90), 12, 6)
    # Hanging fish crest on the front and back, pitched to match the weave.
    for angle in (0,180):
        turn = rot(angle,'Y')
        center = turn @ V((0,.789,.942))
        axis = turn @ rot(22,'X')
        normal = axis @ Z
        cylinder(dark, center-normal*.056, center+normal*.028, .268, 32, bevel=.017)
        hoop(gold, center+normal*.024, .254, .024, axis @ FRONT, 36)
        ball(wheat, center+normal*.03+axis@X*.042, (.131,.089,.024), 20, axis)
        ball(dark, center+normal*.052+axis@V((.109,.018,0)), .021, 10)
        for s in SIDES:
            ball(wheat, center+axis@V((-.117,s*.035,.031)),
                 (.081,.032,.018), 12, axis @ rot(-s*42))
    export('props', 'fish_basket')


def dodgeball():
    core = mat('Blue ember', '0755F8', .27, light=.62)
    shell = mat('Ice candy', '36DEFF', .16, coat=.55)
    shell.node_tree.nodes['Principled BSDF'].inputs['Alpha'].default_value = .35
    shell.surface_render_method = 'BLENDED'
    navy = mat('Deep cobalt', '101574', .23, coat=.45)
    spark = mat('Chi', 'FFF086', .21, light=1.6)
    arc = mat('Arc', '64F4FF', .24, light=1.25)
    # Only the outer shell blends. The opaque core writes depth even in motion.
    ball(core, ORIGIN, .219, 32)
    ball(shell, ORIGIN, .237, 40)
    hoop(navy, ORIGIN, .225, .017, FRONT, 48, 10)
    hoop(arc, ORIGIN, .239, .005, FRONT, 48)
    for s in SIDES:
        pole = rot(90*s,'X')
        hoop(arc, Z*(s*.061), .218, .005, pole, 48)
        hoop(navy, Z*(s*.137), .192, .011, pole, 48)
        hoop(arc, Z*(s*.141), .194, .006, pole, 48)
        lathe(navy, ORIGIN, [(.153,.158),(.168,.171),(.18,.159),(.212,.118),
              (.231,.066),(.239,.023)], 40, pole)
        hoop(gold, Z*(s*.173), .162, .009, pole, 48)
        # Dome the five-pointed star to follow the curvature of the badge.
        rings = []
        for scale,lift in [(1,-.009),(1,.004),(.92,.009),(.52,.01),(.13,.01)]:
            ring = []
            for i in range(10):
                a = tau*i/10
                r = scale*(.148 if i%2 == 0 else .071)
                ring.append((r*sin(a),r*cos(a),s*((.24**2-r**2)**.5+lift)))
            rings.append(ring)
        skin(spark, rings)
    export('props', 'dodgeball')


def frog():
    leaf = mat('Spring green', '78DC18', .23, coat=.45)
    moss = mat('Pond green', '229A31', .24, coat=.42)
    pear = mat('Pear', 'ECFF82', .26, coat=.23)
    coral = mat('Peach blush', 'FF7247', .3)
    # Squat stance, folded haunches and splayed toe pads.
    ball(moss, (0,-.09,-.009), (.186,.166,.154), 24)
    ball(pear, (0,-.093,.055), (.149,.139,.121), 24)
    for s in SIDES:
        ball(leaf, (.154*s,-.16,-.013), (.104,.092,.126), 16, rot(-s*29))
        ball(moss, (.155*s,-.227,.06), (.09,.038,.108), 14)
        for i in range(3):
            ball(leaf, ((.106+.057*i)*s,-.235,.145-.015*i), (.035,.03,.059),
                 12, rot(s*(i*20-6),'Y'))
        # A raised guard, with a little gold bracer below each fist.
        turn = rot(-s*24)
        elbow = V((.177*s,-.108,.089))
        fist = V((.234*s,-.026,.143))
        ball(moss, elbow, .065, 14)
        cylinder(ink, elbow, fist, .052, 16, .058, .006)
        hoop(gold, elbow.lerp(fist,.5), .052, .01, turn @ rot(29,'X'), 16)
        ball(leaf, fist, (.072,.072,.065), 16)
        ball(leaf, fist+V((-.043*s,-.008,.039)), .032, 12)
    # Knotted red scarf with two windswept ends.
    hoop(chilli, (0,-.039,0), .153, .035, n=32)
    ball(chilli, (-.179,-.037,-.059), .052)
    for s in SIDES:
        tube(chilli, [(-.186,-.04,-.066),(-.261,-.02+s*.021,-.083),
             (-.317,-.024+s*.054,-.11),(-.383,.014+s*.065,-.111)],
             [.015,.021,.023,.016], 8, 1.6)
    ball(leaf, (0,.091,0), (.229,.153,.179), 32)
    ball(pear, (0,.047,.021), (.198,.107,.163), 24)
    for s in SIDES:
        ball(leaf, (.119*s,.204,.025), (.116,.116,.11), 20)
        eye((.119*s,.214,.107), .094, s*8)
        ball(coral, (.148*s,.071,.134), (.033,.018,.009), 12, rot(s*35,'Y'))
        ball(moss, (.024*s,.112,.177), (.008,.01,.004), 10)
    tube(ink, [(-.113,.058,.159),(-.079,.039,.172),(-.04,.032,.182),
               (0,.03,.183),(.04,.032,.182),(.079,.039,.172),(.113,.058,.159)],
         [.004,.007,.007,.007,.007,.007,.004], 8)
    export('props', 'juggling_frog')


def hat(team, color, height, stripes):
    enamel = mat('Team '+team, color, .225, coat=.56, light=.13)
    # Peak height and the number of ivory stripes are secondary team cues.
    lathe(ink, ORIGIN, [(.075,.164),(.083,.203),(.097,.207),(.141,.201),(.17,.16)], 40)
    band(enamel, .107, .211, .039, n=40)
    ball(enamel, (-.199,.105,0), (.055,.044,.067))
    for s in SIDES:
        tube(enamel, [(-.208,.102,0),(-.267,.062,.027*s),(-.342,.042+.034*s,.049*s),
             (-.418,.05+.061*s,.064*s)], [.015,.022,.021,.017], 10, 1.58)
    lathe(enamel, ORIGIN, [(.129,.172),(.118,.31),(.12,.343),(.127,.355),(.144,.354),
          (.153,.344),(height-.018,.073),(height,.041),(height+.003,.026)], 64)
    hoop(ink, Y*.124, .344, .009, n=64)
    hoop(gold, Y*.142, .352, .006, n=64)
    for i in range(stripes):
        t = .11 + .116*i
        hoop(milk, Y*(.153+t*(height-.171)), .344-.271*t, .005, n=64)
    for c,s in circle(12):
        tube(enamel, [(.073*c,height-.018,.073*s),(.344*c,.153,.344*s)], .004, 6)
    band(gold, height, .052, .022)
    ball(enamel, (0,height+.019,0), (.044,.032,.044))
    export('props', 'team_hat_'+team)


if __name__ == '__main__':
    reset()
    fish()
    basket()
    dodgeball()
    frog()
    hat('red', 'FF1426', .356, 1)
    hat('blue', '0963FF', .302, 2)
