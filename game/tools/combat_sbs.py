"""Reference-left / ours-right strips for the combat lane.
python3 game/tools/combat_sbs.py SHEET REFERENCE_DIR OURS_DIR OUT.jpg [mirror]
Reference stills are single decoded frames named by source and frame number.
The pot pickup is aligned on the start of the reach (3957, our tick 4).
Both sides are cropped to the same multiple of standing height."""
import sys
from PIL import Image, ImageDraw, ImageFont
import numpy as np

FONT = ImageFont.load_default(17)


def throw_pairs(deepest):
    return [(label, still, deepest + late, 178) for label, still, late in [
        ('deepest draw', 'T4003', 0), ('swing', 'T4006', 1), ('last contact', 'T4008', 3),
        ('+5 knee peak', 'T4013', 8), ('+8', 'T4016', 11)]]


# label, reference still, our tick, reference standing height in px, optional reference centre
SHEETS = {
    'pot': ('pot_turn', [('reach +5', 'T3962', 9, 178), ('reach +8', 'T3965', 12, 178, (785, 500)),
                         ('reach +14', 'T3971', 18, 178), ('reach +17', 'T3974', 21, 178, (765, 485)),
                         ('reach +20', 'T3977', 24, 178, (735, 475)),
                         ('carry', 'T3986', 30, 178, (675, 478)), ('deepest draw', 'T4003', 43, 178), ('swing', 'T4006', 45, 178),
                         ('release', 'T4008', 47, 178), ('+3', 'T4011', 50, 178), ('+5 knee peak', 'T4013', 52, 178),
                         ('+8', 'T4016', 55, 178)]),
    # For the left-facing (reference mirrored), crate and gold pot runs.
    'pot_check': ('pot_turn', [('deepest draw', 'T4003', 43, 178), ('release', 'T4008', 47, 178),
                               ('+5 knee peak', 'T4013', 52, 178)]),
    # Throws aligned on the last tick of contact, 120 Hz runs: from a stand
    # (also with a wall behind), straight out of the pickup, and that with a turn.
    'pot_throw': ('pot_turn', throw_pairs(43)),
    'pot_quick': ('pot_turn', throw_pairs(28)),
    'pot_quick_turn': ('pot_turn', throw_pairs(22)),
    # Our first punch is the reference punch of 6591-6614, the one its study measured.
    'jab': ('chain', [('draw', 'T6593', 4, 273), ('full', 'T6596', 11, 273), ('held', 'T6605', 14, 273)]),
    'chain': ('chain', [('cross, wind-up', 'T6593', 24, 273), ('cross, full', 'T6596', 28, 273),
                        ('cross, held', 'T6605', 36, 273), ('uppercut, low', 'T6545', 44, 273),
                        ('uppercut, rising', 'T6549', 46, 273), ('uppercut, full', 'T6555', 52, 273),
                        ('uppercut, return', 'T6563', 58, 273)]),
    'heavy_punch': ('heavy_punch', [('wind-up', 'T2655', 2, 200), ('contact', 'T2659', 6, 200),
                                    ('held', 'T2662', 10, 200), ('follow-through', 'T2676', 20, 200)]),
    'kick': ('kick_miss', [('chamber', 'T3928', 4, 205, (741, 387)), ('full', 'T3934', 10, 205, (741, 380)),
                           ('fold', 'T3940', 18, 205, (667, 381))]),
    'heavy_kick': ('heavy_kick', [('low wind-up', 'T6735', 4, 240, (581, 413)), ('full', 'T6739', 8, 240, (573, 421)),
                                  ('held', 'T6743', 13, 240, (587, 421)), ('recovery', 'T6755', 18, 240, (533, 480))]),
    'flinch': ('flinch', [('contact', 'S6389', 7, 170, (1125, 493)), ('+5', 'S6394', 12, 170, (1133, 467)),
                          ('peak', 'S6412', 14, 170, (1133, 440)), ('guard', 'S6426', 26, 170, (1115, 413))]),
    # Reference falls on the back from a pot, ours face down from a heavy punch.
    'getup': ('heavy_hit', [('floor', 'Q5694', 60, 190, (1045, 355)), ('lying', 'Q5699', 66, 190, (1075, 360)),
                            ('rise', 'Q5707', 72, 190, (1061, 347)), ('feet under', 'Q5712', 76, 190, (1027, 333)),
                            ('upright', 'Q5719', 80, 190, (1019, 395))]),
    'grab': ('throw', [('reach', 'T5592', 4, 205, (595, 400)), ('catch', 'T5594', 11, 205, (600, 400)),
                       ('lift', 'T5596', 14, 205, (610, 400)), ('overhead', 'T5600', 20, 205, (630, 395)),
                       ('hold', 'T5423', 50, 230, (584, 410))]),
    'throw': ('throw', [('wind-up', 'Q10288', 60, 266, (636, 400)), ('deepest', 'Q10294', 70, 266, (678, 400)),
                        ('swing', 'Q10299', 74, 266, (650, 430)), ('release', 'Q10306', 80, 266, (610, 405)),
                        ('+5', 'Q10311', 86, 266, (565, 410)), ('guard', 'Q10316', 90, 266, (488, 410))]),
}


def hat_and_trousers(im, box=(0, 150, 1280, 720)):
    """Centre of the tutorial fighter: pink hat over blue trousers."""
    a = np.asarray(im.crop(box)).astype(int)
    pink = (a[..., 0] > 140) & (a[..., 1] < 90) & (a[..., 2] > 80)
    blue = (a[..., 2] > 90) & (a[..., 2] > a[..., 0] * 1.6) & (a[..., 2] > a[..., 1] * 1.4)
    best = np.argwhere(blue)
    cx, cy = np.median(best[:, 1]), np.median(best[:, 0])
    near = np.argwhere(pink | blue)
    near = near[(abs(near[:, 1] - cx) < 110) & (abs(near[:, 0] - cy) < 170)]
    return (box[0] + float(np.percentile(near[:, 1], [3, 97]).mean()),
            box[1] + float(np.percentile(near[:, 0], [3, 97]).mean()))


def main():
    move, pairs = SHEETS[sys.argv[1]]
    size, cols = 250, 4
    rows = (len(pairs) + cols - 1) // cols
    sheet = Image.new('RGB', (cols * (2 * size + 10), rows * (size + 26)))
    draw = ImageDraw.Draw(sheet)
    for i, (label, still, tick, height, *centre) in enumerate(pairs):
        im = Image.open(f'{sys.argv[2]}/{still}.jpg').convert('RGB')
        x, y = centre[0] if centre else hat_and_trousers(
            im, (520, 330, 960, 640) if move == 'pot_turn' else (0, 150, 1280, 720))
        half = height * .85
        left = im.crop((int(x - half), int(y - half), int(x + half), int(y + half))).resize((size, size), 3)
        if 'mirror' in sys.argv[5:]:
            left = left.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        ours = Image.open(f'{sys.argv[3]}/{move}/t{tick:03d}.jpg').convert('RGB')
        # The probe camera sees 3.4 m from top to bottom, centred just above the
        # hips, and a standing fighter is 1.70 m.
        cx, cy = ours.size[0] / 2, ours.size[1] / 2
        h = ours.size[1] / 3.4 * 1.70 * .85
        right = ours.crop((int(cx - h), int(cy - h), int(cx + h), int(cy + h))).resize((size, size), 3)
        px, py = i % cols * (2 * size + 10), i // cols * (size + 26)
        sheet.paste(left, (px, py + 24))
        sheet.paste(right, (px + size, py + 24))
        draw.text((px + 3, py + 2), f'{label}   REFERENCE {still} | OURS t{tick}', fill='yellow', font=FONT)
    sheet.save(sys.argv[4], quality=88)


main()
