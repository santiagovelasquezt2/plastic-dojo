"""Run blender -b --factory-startup --python-exit-code 1 -P game/tools/blender/custom_parts.py

One rigid mesh per cosmetic, in Godot metres (+X forward, Y up).
Attach hat_* to the head and acc_* to the torso at identity.
"""
import sys
from math import cos, sin, tau
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

from fighters import black, cream, darkred, gold, ink, red
from forms import (V, X, Y, Z, ball, band, box, circle, cylinder, export, hoop,
                   lathe, mat, reset, rot, skin, tube)

snow = mat("Porcelain", "FFFAF2", .27, coat=.36)
frost = mat("Glacier", "BCD9EF", .29, coat=.31)
jade = mat("Jade lacquer", "079C91", .23, coat=.47)
navy = mat("Midnight", "303F63", .27, coat=.35)
amber = mat("Warm gold", "DF721C", .25, .32, .36)
sides = (-1, 1)


def master_beard():
    # Leave the scalp visible above a narrow jade sweatband.
    lathe(jade, (0, 0, 0), [(.093, .184), (.098, .204), (.11, .208),
                           (.143, .194), (.149, .182), (.15, .146)], 48)
    hoop(gold, (0, .14, 0), .194, .005, n=48)
    box(gold, (.202, .126, 0), (.023, .056, .056), .009, rot(45, 'X'))
    ball(red, (.216, .126, 0), (.012, .022, .022))

    # Layer the beard in front of the chin so the grin stays visible.
    tube(frost, [(.125, -.117, 0), (.155, -.171, 0), (.182, -.244, 0),
                 (.212, -.322, 0), (.272, -.38, 0)],
         [.104, .117, .09, .055, .005], 20, .56)
    for s in sides:
        def lock(path, radii):
            tube(snow, [(x, y, s*z) for x, y, z in path], radii, 12)

        lock([(.19, .055, .028), (.19, .069, .075), (.16, .09, .142),
              (.137, .111, .198), (.142, .152, .248)],
             [.012, .03, .032, .021, .003])
        lock([(.068, -.05, .165), (.11, -.106, .149), (.166, -.153, .108),
              (.207, -.24, .089), (.252, -.29, .12)],
             [.015, .04, .05, .032, .003])
        lock([(.169, -.137, .045), (.203, -.185, .059), (.213, -.259, .048),
              (.235, -.318, .033), (.291, -.365, .044)],
             [.023, .044, .037, .026, .003])
        # Short upturned moustache tips, clear of the printed eyes.
        lock([(.196, -.064, .071), (.194, -.084, .11), (.185, -.09, .164),
              (.181, -.054, .214)], [.009, .024, .019, .002])
    tube(snow, [(.177, -.128, 0), (.211, -.215, 0), (.235, -.301, 0),
                (.268, -.369, 0), (.306, -.409, -.024)],
         [.029, .046, .036, .023, .003], 14)
    export("custom", "hat_master_beard")


def ninja_hood():
    # Recess the middle of the shell beneath the face print to cut out the
    # eye slit. Keep full coverage around the ears and the back of the head.
    rings = []
    for y, radius, inset in [
        (-.187, .118, 0), (-.166, .17, 0), (-.115, .215, 0),
        (-.079, .235, 0), (-.061, .238, .008), (-.055, .239, .081),
        (.054, .233, .081), (.067, .23, .011), (.098, .221, 0),
        (.152, .199, 0), (.197, .155, 0), (.225, .086, 0), (.232, .022, 0)
    ]:
        ring = []
        for c, s in circle(64):
            opening = min(1, max(0, (c - .31) * 7))
            r = radius - inset * opening
            bridge = .045 * max(0, c)**16 if -.08 < y < 0 else 0
            corner = min(1, max(0, (.61 - c)*4)) if abs(y) < .07 else 0
            ring.append((r*c, y*(1 - .37*corner) + bridge, r*s))
        rings.append(ring)
    skin(ink, rings)
    for s in sides:
        tube(navy, [(.19, -.118, 0), (.183, -.104, s*.124),
                    (.105, -.076, s*.204), (-.044, -.039, s*.222)],
             [.004, .012, .013, .006])
    lathe(red, (0, 0, 0), [(.075, .215), (.079, .231), (.09, .236),
                           (.136, .22), (.145, .209), (.145, .183)], 48)
    hoop(darkred, (0, .092, 0), .235, .005, n=48)
    box(gold, (.229, .112, 0), (.02, .057, .057), .007, rot(45, 'X'))
    box(ink, (.24, .112, 0), (.01, .03, .03), .004, rot(45, 'X'))
    ball(darkred, (-.226, .111, 0), (.065, .055, .065))
    # Two flattened, divergent tails read separately in profile.
    for s in sides:
        tube(red, [(-.232, .108, 0), (-.305, .12+s*.047, .035*s),
                   (-.39, .119+s*.094, .055*s), (-.475, .156+s*.106, .08*s),
                   (-.529+.029*s, .201+s*.102, .096*s)],
             [.019, .021, .019, .021, .012], 12, 1.92)
    export("custom", "hat_ninja_hood")


def chef():
    # A single fluted puff leans over the back of the starched cuff.
    rings = []
    for y, radius, pleat, lean in [
        (.172, .16, .005, 0), (.219, .186, .013, 0), (.26, .242, .024, -.009),
        (.313, .264, .033, -.026), (.365, .251, .033, -.036),
        (.417, .203, .024, -.041), (.444, .137, .013, -.046),
        (.458, .075, .003, -.05), (.461, .019, 0, -.05)
    ]:
        ring = []
        for i in range(90):
            a = i*tau/90
            fold = cos(9*a + y*2)
            r = radius + pleat*fold
            ring.append((lean + r*cos(a), y + pleat*(.72*fold - cos(a)), r*sin(a)))
        rings.append(ring)
    skin(snow, rings)
    lathe(snow, (0, 0, 0), [(.091, .188), (.096, .211), (.111, .215),
                             (.198, .204), (.22, .211), (.227, .19)], 48)
    band(red, .121, .218, .033, n=48)
    hoop(frost, (0, .206, 0), .208, .007, n=48)
    # Brass button with a little red pepper enamel inlay.
    cylinder(gold, (.203, .152, 0), (.223, .152, 0), .043, 24, bevel=.005)
    tube(red, [(.226, .168, -.019), (.226, .152, -.009),
               (.226, .138, .009), (.226, .142, .027)], [.008, .012, .008, .002])
    export("custom", "hat_chef")


def dragon_crown():
    lathe(gold, (0, 0, 0), [(.1, .181), (.106, .209), (.122, .218),
                             (.18, .222), (.201, .234), (.211, .231),
                             (.213, .209), (.176, .157)], 48)
    band(amber, .149, .221, .039, n=48)
    hoop(gold, (0, .12, 0), .216, .009, n=48)
    for i in range(1, 8):
        turn = rot(i*45, 'Y')
        box(gold, turn @ (.222*X + .15*Y), (.024, .052, .052), .007,
            turn @ rot(45, 'X'))
        ball(jade, turn @ (.235*X + .15*Y), .017, 12)
        tube(gold, [turn @ V(p) for p in [(.195, .182, 0), (.215, .234, 0),
                                         (.221, .29 if i%2 == 0 else .264, 0)]],
             [.045, .034, .005], 12, .65)

    # A projecting dragon mask, forked antlers and a pearl between the jaws.
    ball(amber, (.197, .24, 0), (.079, .096, .135), 24)
    ball(gold, (.262, .211, 0), (.077, .048, .096), 24)
    ball(red, (.301, .161, 0), .035)
    for s in sides:
        tube(gold, [(.17, .264, s*.075), (.144, .334, s*.155),
                    (.099, .369, s*.225), (.057, .442, s*.253)],
             [.045, .04, .027, .004], 14)
        tube(gold, [(.14, .334, s*.16), (.129, .37, s*.143),
                    (.099, .411, s*.147)], [.026, .02, .003])
        ball(cream, (.25, .257, s*.081), (.031, .033, .036))
        ball(black, (.274, .257, s*.084), (.016, .024, .021))
        tube(gold, [(.272, .273, s*.023), (.261, .292, s*.078),
                    (.236, .306, s*.136), (.19, .335, s*.186)],
             [.013, .027, .018, .003], 12)
        ball(amber, (.326, .221, s*.045), (.014, .014, .018), 12)
        tube(gold, [(.289, .187, s*.071), (.274, .165, s*.131),
                    (.233, .181, s*.198), (.195, .225, s*.217)],
             [.013, .016, .011, .002])
    box(gold, (.237, .327, 0), (.045, .077, .077), .012, rot(45, 'X'))
    ball(jade, (.26, .327, 0), (.019, .032, .029))
    export("custom", "hat_dragon_crown")


def back_scroll():
    # Wrap over the collar and around the ribs, ending behind the scroll.
    for s in sides:
        tube(black, [(-.22, .012+s*.057, s*.084), (-.091, .14, s*.108),
                     (.014, .155, s*.12), (.094, .112, s*.107),
                     (.115, .036, s*.122), (.081, -.045, s*.131),
                     (-.034, -.087, s*.129), (-.22, .012+s*.057, s*.084)],
             .022, 12, .54)
        ball(gold, (.116, .076, s*.114), (.016, .023, .023))

    center = V((-.218, .012, 0))
    axis = rot(56, 'X') @ Y
    cylinder(jade, center-axis*.263, center+axis*.263, .092, 32, bevel=.009)
    for s in sides:
        def cuff(a, b, r, material):
            cylinder(material, center+s*a*axis, center+s*b*axis, r, 28, bevel=.004)

        cuff(.176, .24, .095, black)
        cuff(.173, .19, .1, gold)
        cuff(.231, .258, .1, gold)
        cuff(.254, .272, .084, cream)
        hoop(amber, center+s*.272*axis, .054, .004, rot(56, 'X'))
        cuff(.265, .298, .034, black)
        cuff(.292, .311, .039, gold)
        cuff(.028, .057, .096, red)
    # Wax seal and knotted red tassel on the outer face.
    cylinder(gold, center-X*.08, center-X*.11, .054, 24, bevel=.005)
    ball(red, center-X*.11, (.017, .037, .037))
    tube(red, [center-X*.103, (-.335, -.034, .025), (-.328, -.087, .04),
               (-.305, -.11, .033)], .01)
    ball(gold, (-.305, -.11, .033), .022)
    lathe(red, (-.305, -.11, .033), [(-.101, .032), (-.094, .039),
                                     (-.054, .029), (-.013, .012)])
    export("custom", "acc_back_scroll")


def shoulder_pads():
    # Nested lamellar shells flare away from the torso. Face the bosses out
    # along +/- Z, so the near one reads from either game camera direction.
    for s in sides:
        turn = rot(-s*14, 'X')
        center = V((0, .095, s*.203))
        for i, material in enumerate((darkred, red)):
            p = center + turn @ (Y*(i*.069) + Z*(s*(.019-i*.024)))
            lathe(material, p, [(-.061, .123, .092), (-.053, .134, .102),
                                (-.021, .132, .099), (.018, .119, .084),
                                (.044, .085, .058), (.052, .035, .024)],
                  32, turn, power=.76)
            lathe(gold, p, [(-.064, .122, .091), (-.061, .137, .104),
                            (-.041, .138, .105), (-.038, .13, .098)],
                  32, turn, power=.76)
        face = V((0, .093, .335*s))
        cylinder(ink, face-Z*s*.052, face+Z*s*.009, .071, 24, bevel=.008)
        hoop(gold, face+Z*s*.007, .06, .009, rot(90, 'X'))
        box(gold, face+Z*s*.013, (.06, .06, .017), .007, rot(45))
        ball(red, face+Z*s*.023, (.02, .02, .01))
        for x in sides:
            ball(gold, (x*.13, .129, s*.214), .016)
    export("custom", "acc_shoulder_pads")


if __name__ == "__main__":
    reset()
    master_beard()
    ninja_hood()
    chef()
    dragon_crown()
    back_scroll()
    shoulder_pads()
