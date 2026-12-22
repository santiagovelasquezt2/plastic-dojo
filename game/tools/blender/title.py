"""Render the title's two airborne poses from the shipped fighter parts."""
from previews import load, setup, light, render, V, Y, rot, MODELS


def fighter(origin, facing, hat, color, kick):
    # Pivot each link at its socket. The nearer elbow clears the printed face.
    turn = -90 + facing * 42
    body = rot(12 if kick else -12) @ rot(turn, 'Y')

    def part(name, pos, basis):
        load('fighter_parts', name, origin + pos, basis, color)

    part('pelvis', V((0, 0, 0)), body)
    part('torso', body @ Y * .248, body)
    head = rot(-facing * 9) @ rot(-90 + facing * 35, 'Y')
    for piece in ('head', hat):
        part(piece, body @ Y * .611, head)

    for side in (-1, 1):
        near = side == facing
        shoulder = body @ V((0, .342, side * .189))
        reach = (-36, 55) if near else ((34, 139) if kick else (86, 97))
        upper = rot(turn, 'Y') @ rot(-side * 36, 'X') @ rot(reach[0])
        lower = rot(turn - side * 12, 'Y') @ rot(reach[1])
        elbow = shoulder - upper @ Y * .244
        part('upper_arm', shoulder - upper @ Y * .117, upper)
        part('lower_arm', elbow - lower @ Y * .129, lower)

        hip = body @ V((0, -.055, side * .084))
        bend = ((20, -80) if kick else (-23, -61)) if near else ((98, 92) if kick else (79, -15))
        thigh = rot(turn, 'Y') @ rot(-side * 24, 'X') @ rot(bend[0])
        shin = rot(turn - side * 8, 'Y') @ rot(bend[1])
        knee = hip - thigh @ Y * .316
        part('upper_leg', hip - thigh @ Y * .153, thigh)
        part('lower_leg', knee - shin @ Y * .18, shin)


def build():
    scene = setup()
    scene.render.film_transparent = True
    scene.render.image_settings.color_mode = 'RGBA'
    light((-2, 4, 3), (0, 1, 0), 400, 3, (1, .87, .74), width=1.6)
    light((3, 2, 2), (0, 1, 0), 200, 1.45, (.65, .85, 1), width=3)
    light((0, 3, -2), (0, 1, 0), 550, 4, (1, .78, .38), width=.75)
    fighter(V((-1.39, .65, 0)), 1, 'hat_p1_spiky', '2FC44F', False)
    fighter(V((1.39, .62, 0)), -1, 'hat_p2_conical', '2E86F5', True)
    output = MODELS.parent / 'ui'
    output.mkdir(exist_ok=True)
    render('duel', (0, 1.35, 10), (0, .91, 0), 4.45, 2560, 1440, output=output / 'title_duel.png')
