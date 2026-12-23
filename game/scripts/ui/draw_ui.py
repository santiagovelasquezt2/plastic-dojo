"""Rebuild the UI textures from hand-drawn paths and gradients. No source images."""
from pathlib import Path
from math import sin, cos, pi
from random import Random
from PIL import Image, ImageDraw, ImageFilter
import numpy as np

OUT = Path(__file__).resolve().parents[2] / 'scenes/ui'
S = 4
CLEAR = (0, 0, 0, 0)


def begin(w, h):
    global canvas, pen
    canvas = Image.new('RGBA', (w * S, h * S))
    pen = ImageDraw.Draw(canvas)


def finish(blur=0):
    im = canvas.resize((canvas.width // S, canvas.height // S), Image.Resampling.LANCZOS)
    return im.filter(ImageFilter.GaussianBlur(blur)) if blur else im


def points(xy):
    return [round(x * S) for x in xy]


def poly(c, *xy):
    pen.polygon(points(xy), fill=c)


def line(c, w, *xy):
    pen.line(points(xy), fill=c, width=round(w * S), joint='curve')


def box(c, x, y, w, h, r=0):
    pen.rounded_rectangle(points((x, y, x + w, y + h)), r * S, fill=c)


def oval(c, x, y, a, b):
    pen.ellipse(points((x - a, y - b, x + a, y + b)), fill=c)


def gradient(x, y, w, h, stops, radius):
    mask = Image.new('L', (w * S, h * S))
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, w * S - 1, h * S - 1), radius * S, fill=255)
    ramp = Image.new('RGB', (1, h * S))
    colors = [bytes.fromhex(c) for _, c in stops]
    for i in range(h * S):
        ramp.putpixel((0, i),
                      tuple(round(np.interp(i / S, [k for k, _ in stops], row)) for row in zip(*colors)))
    canvas.paste(ramp.resize(mask.size), (x * S, y * S), mask)


# Display lettering. Each glyph has an advance and one or more pen paths on
# a 30-unit cap grid. A dot is a short independent stroke.
FONT = {
    'A': (13, '2,30 5,2 8,2 11,30|3,21 10,21'),
    'B': (12, '2,0 2,30|2,2 8,2 10,4 10,12 8,14 2,14 8,14 10,16 10,26 8,28 2,28'),
    'C': (12, '10,11 10,4 8,2 4,2 2,4 2,26 4,28 8,28 10,26 10,18'),
    'D': (12, '2,0 2,30|2,2 7,2 10,5 10,25 7,28 2,28'),
    'F': (10, '2,30 2,2 10,2|2,14 9,14'),
    'G': (12, '10,11 10,4 8,2 4,2 2,4 2,26 4,28 8,28 10,26 10,16 6,16|10,24 10,30'),
    'H': (12, '2,0 2,30|10,0 10,30|2,14 10,14'),
    'I': (5, '2,0 2,30'),
    'K': (13, '2,0 2,30|11,0 3,16 7,11 11,30'),
    'L': (10, '2,0 2,28 10,28'),
    'M': (18, '2,30 2,2 4,2 9,24 14,2 16,2 16,30'),
    'N': (13, '2,30 2,2 3,2 10,28 11,28 11,0'),
    'O': (12, '2,5 4,2 8,2 10,5 10,25 8,28 4,28 2,25 2,4'),
    'P': (12, '2,30 2,2 8,2 10,4 10,15 8,17 2,17'),
    'R': (12, '2,30 2,2 8,2 10,4 10,13 8,15 2,15 8,15 10,17 10,30'),
    'S': (12, '10,10 10,4 8,2 4,2 2,4 2,10 10,19 10,26 8,28 4,28 2,26 2,20'),
    'T': (12, '0,2 12,2|6,2 6,30'),
    'U': (12, '2,0 2,26 4,28 8,28 10,26 10,0'),
    'V': (13, '2,0 5,28 8,28 11,0'),
    'W': (19, '2,0 4,28 6,28 9,5 10,5 13,28 15,28 17,0'),
    'a': (11, '2,14 2,10 4,8 7,8 9,10 9,30|9,14 2,19 2,26 4,28 6,28 9,25'),
    'b': (11, '2,0 2,30|2,11 5,8 7,8 9,10 9,26 7,28 5,28 2,26'),
    'c': (11, '9,16 9,10 7,8 4,8 2,10 2,26 4,28 7,28 9,26 9,20'),
    'd': (11, '9,0 9,30|9,11 6,8 4,8 2,10 2,26 4,28 6,28 9,25'),
    'e': (11, '9,21 9,26 7,28 4,28 2,26 2,10 4,8 7,8 9,10 9,17 2,17'),
    'f': (8, '3,30 3,4 5,2 8,2|0,9 8,9'),
    'g': (11, '9,6 9,32 7,34 2,34|9,10 6,8 4,8 2,10 2,25 4,27 6,27 9,24'),
    'h': (11, '2,0 2,30|2,11 5,8 7,8 9,10 9,30'),
    'i': (4, '2,0 2,4|2,6 2,30'),
    'j': (5, '3,0 3,4|3,6 3,32 1,34 -1,34'),
    'k': (12, '2,0 2,30|10,6 3,20|6,14 10,30'),
    'l': (4, '2,0 2,30'),
    'm': (18, '2,6 2,30|2,11 5,8 7,8 9,10 9,30|9,11 12,8 14,8 16,10 16,30'),
    'n': (11, '2,6 2,30|2,11 5,8 7,8 9,10 9,30'),
    'o': (11, '2,10 4,8 7,8 9,10 9,26 7,28 4,28 2,26 2,9'),
    'p': (11, '2,6 2,36|2,11 5,8 7,8 9,10 9,26 7,28 5,28 2,25'),
    'r': (9, '2,6 2,30|2,12 6,8 9,8'),
    's': (11, '9,14 9,10 7,8 4,8 2,10 2,14 9,21 9,26 7,28 4,28 2,26 2,22'),
    't': (8, '3,1 3,26 5,28 8,28|0,8 8,8'),
    'u': (11, '9,6 9,30|9,25 6,28 4,28 2,26 2,6'),
    'v': (11, '2,6 5,28 6,28 9,6'),
    'y': (11, '2,6 5,27 6,27 9,6|6,26 5,32 3,34 0,34'),
    '!': (5, '2,0 2,23|2,25 2,30'),
    '0': (12, '2,5 4,2 8,2 10,5 10,25 8,28 4,28 2,25 2,4'),
    '1': (8, '0,7 6,2 6,30'),
    '2': (12, '2,11 2,5 4,2 8,2 10,5 10,11 2,24 2,28 12,28'),
    '3': (12, '2,10 2,5 4,2 8,2 10,5 10,12 8,15 5,15 8,15 10,17 10,26 8,28 4,28 2,26 2,21'),
    '4': (13, '9,30 9,2 7,2 2,19 2,21 13,21'),
    '5': (12, '12,2 2,2 2,15 5,13 8,13 10,15 10,26 8,28 4,28 2,26 2,21'),
    '6': (12, '10,9 10,5 8,2 4,2 2,5 2,26 4,28 8,28 10,26 10,15 8,13 5,13 2,16'),
    '7': (12, '0,2 10,2 10,6 4,30'),
    '8': (12, '2,5 4,2 8,2 10,5 10,12 8,15 4,15 2,12 2,4|4,15 2,18 2,26 4,28 8,28 10,26 10,18 8,15'),
    '9': (12, '2,21 2,26 4,28 8,28 10,26 10,5 8,2 4,2 2,5 2,15 4,17 7,17 10,14'),
    ':': (4, '2,10 2,16|2,23 2,29'),
    ' ': (5, '')
}


def lettering(text, w, h, color='white', border='black', shadow=True):
    start = 5
    mask = Image.new('L', ((len(text) * 22 + 10) * S, 46 * S))
    for ch in text:
        advance, paths = FONT[ch]
        for path in paths.split('|') if paths else []:
            coords = [(round(start * S) + int(p.split(',')[0]) * S, (5 + int(p.split(',')[1])) * S)
                      for p in path.split()]
            ImageDraw.Draw(mask).line(coords, fill=255, width=int(4.55 * S), joint='curve')
        start += advance + 2.7
    mask = mask.crop((0, 0, round((start + 4) * S), 46 * S))
    mask = mask.resize((w * S, h * S))
    outer = mask.filter(ImageFilter.MaxFilter(4 * S + 1))
    outer = outer.filter(ImageFilter.GaussianBlur(1.6 *
                                                  S)).point(lambda p: max(0, min(255, (p - 90) * 5)))
    im = Image.new('RGBA', (w * S + 3 * S, h * S + 3 * S))
    if shadow:
        im.paste('#140300', (2 * S, 2 * S), outer)
    im.paste(border, (0, 0), outer)
    im.paste(color, (0, 0), mask)
    return im.crop(im.getbbox()).resize((w * S, h * S), Image.Resampling.LANCZOS)


def word(text, x, y, w, h, *style):
    canvas.alpha_composite(lettering(text, w, h, *style), (x * S, y * S))


def logo():
    # Curved brush lettering and arched black field.
    for c, extra in [('white', 4), ('black', 0)]:
        for i in range(13):
            oval(c, 66 + i * 9.6, 56 + 0.0039 * (i * 9.6 - 57)**2, 7 + extra, 18 + extra)
    for text, y, height, color in [('Plastic Dojo', 39, 23, '#f00428'),
                                   ('Plastic Dojo', 65, 9, '#e9d129')]:
        for i, ch in enumerate(text):
            if ch == ' ':
                continue
            t = i - (len(text) - 1) / 2
            stamp = lettering(ch, 10, height, color).rotate(-t * 3.5, expand=True)
            x = 124 + t * (8 if height > 10 else 6)
            canvas.alpha_composite(stamp, (round(x * S - stamp.width / 2), round((y + t * t * .21) * S)))


def chrome():
    begin(1280, 720)
    box('white', 0, 0, 1280, 720)
    gradient(22, 20, 1236, 684, [(0, 'fffe00'), (70, 'ffea00'), (86, 'ffdb00'), (110, 'fffc03'),
                                 (320, 'ffe100'), (592, 'ffdc00'), (617, 'f07400'), (634, 'ffb600'),
                                 (649, 'ffd401'), (684, 'fffa00')], 16)
    # Curved bevel softens into the shell at the four corners.
    for i in range(24):
        box((255, 224 + int(13 * cos(i * .26)), 0), 25 + i, 86 + i / 2, 1230 - 2 * i, 555 - i * .8, 24)
    gradient(48, 98, 1184, 534, [(0, 'ffde00'), (8, 'fffc03'), (223, 'ffe100'), (328, 'ffc500'),
                                 (494, 'ffd00e'), (521, 'ffce00'), (534, 'ffae00')], 10)
    # Raised shoulders and the faint rays across the two lists.
    x, y = np.meshgrid(np.arange(1184), np.arange(534))
    u = np.minimum(x, 1183 - x)
    rays = (np.cos(np.arctan2(u, y + 1) * 32) > .35) * np.clip(1 - y / 500, 0, 1)
    light = 32 * rays + 36 * np.exp(-((x - 592) / 330)**2) + 80 * np.exp(-u / 4)
    a = Image.fromarray(light.astype('uint8')).resize((1184 * S, 534 * S))
    canvas.paste('#ffffab', (48 * S, 98 * S), a)
    line('#fffc80', 1.6, 300, 94, 980, 94)
    logo()
    word('Multiplayer', 551, 37, 167, 46, '#700015', '#fff4fe')
    for x in (72, 930):
        line('#442400', 2, x, 187, x + 278, 187)
    word('Level', 286, 140, 64, 36, '#f68e13')
    word('Game Mode', 930, 140, 133, 36, '#f68e13')
    # Bezel follows the raised step at the foot of the aperture.
    for d, c, base in [(22, '#fff354', 507), (17, '#ffe242', 502), (13, '#ffcc00', 499),
                       (10, '#ffda17', 494), (5, '#ffec52', 488), (2, '#e3ae2c', 484), (0, CLEAR, 481)]:
        box(c, 386 - d, 182 - d * .91, 508 + d * 2, 267 + d * .91, 21 + d * .15)
        box(c, 386 - d, 410, 508 + d * 2, 40)
        for i in range(base - 449):
            b = 449 + i
            end = 570 - max(0, i - d * 1.15)
            edge = 386 - d + max(0, 20 - (400 - max(0, 20 - base + b)**2)**.5)
            line(c, 1.3, edge, b, end, b)
            line(c, 1.3, 1279 - end, b, 1280 - edge, b)
        if d:
            box(c, 560, 448, 160, d + 2, 4)
    # Clear the full aperture, including the bottom chamfers.
    box(CLEAR, 387, 183, 506, 266, 21)
    poly(CLEAR, 387, 416, 893, 416, 893, 459, 890, 470, 883, 477, 873, 480, 739, 480, 705, 449, 570, 449,
         538, 480, 408, 480, 396, 477, 389, 470, 387, 460)
    result = finish(.76)
    data = np.asarray(result).astype(float)
    y, x = np.indices(data.shape[:2])
    edge = np.minimum(x - 22, 1257 - x)
    inside = (edge > 0) & (y >= 20) & (y < 704)
    bevel = np.exp(-(edge / 28)**2 - ((y - 638) / 18)**2) * 74
    data[:, :, 1] += inside * (bevel + 13 * np.exp(-(edge / 10)**2))
    seam = np.exp(-((y - 638) / 10)**2) * np.clip(edge / 62, 0, 1)
    data[:, :, 1] += inside * seam * (140 - data[:, :, 1])
    data[:, :, 1] += inside * np.random.default_rng(3).normal(0, 1.05, x.shape)
    return Image.fromarray(np.clip(data, 0, 255).astype('uint8'))


def labels():
    begin(1024, 1024)
    levels = [
        'Whale Restaurant', 'Lion Temple', 'Glade', 'Staring Forest', 'Village', 'City Park', 'Windmill',
        'Ninja Hideout'
    ]
    modes = ['Deathmatch', 'King of the Hill', 'Capture the Fish', 'Dodgeball']
    for i, (text, w, h) in enumerate(
            zip(levels, [196, 128, 62, 161, 76, 105, 95, 144], [36, 40, 35, 40, 39, 39, 35, 39])):
        word(text, 200 - w, i * 44, w, h)
    for i, (text, w, h) in enumerate(zip(modes, [130, 161, 179, 105], [34, 40, 40, 39])):
        word(text, 210, i * 44, w, h)
    for i, (text, w) in enumerate(
            zip(['Team', 'Time Limit', 'Score Limit', 'Damage Scoring'], [64, 112, 126, 176])):
        for j, c in enumerate(['#ffff82', '#ff931c']):
            word(text, 200 - w + j * 200, 360 + i * 44, w, 39 if i == 3 else 36, c)
    gradient(0, 540, 283, 48, [(0, 'ff9bbf'), (4, 'ff54b3'), (10, 'ff33a6'), (36, 'ff33a6'),
                               (44, 'f9003f'), (47, 'b20000')], 9)
    for i, c in enumerate('0123456789:'):
        word(c, 24 * i, 600, 10 if i == 10 else (13 if i == 1 else 17), 18 if i == 10 else 25, 'white',
             '#210000', False)
    for i, (s, w) in enumerate([('Go!', 74), ('FIGHT!', 142), ('KO', 67)]):
        word(s, 0, 640 + 80 * i, w, 70, '#ffffd8', 'black', False)
    for x in (20, 60):
        oval('#201e12', x, 920, 17, 17)
        oval('#6c6449', x, 919, 15, 15)
        oval('#05071c', x, 921, 14, 14)
    for d in [-1, 1]:
        line('#5afae2', 3, 11, 920 + d * 9, 29, 920 - d * 9)
    oval('#ee0029', 60, 920, 12, 12)
    oval('#08091e', 60, 920, 9, 9)
    for x, side in [(100, -1), (130, 1)]:
        for r, c in [(10, 'white'), (7, '#b20028')]:
            poly(c, x - side * r, 920 - r * 1.35, x + side * r, 920, x - side * r, 920 + r * 1.35)
    gradient(160, 900, 132, 45, [(0, 'ffa415'), (3, 'ffff1c'), (39, 'ffff1c'), (44, 'ff9a21')], 6)
    # Golden light fades to transparent between dark spokes.
    x, y = np.meshgrid(np.arange(-144, 144), np.arange(-144, 144))
    r = np.hypot(x, y) / 144
    ray = np.cos(np.arctan2(y, x) * 28)
    burst = np.zeros((288, 288, 4), dtype='uint8')
    burst[:, :, :3] = np.where((ray < -.64)[:, :, None], [23, 7, 0], [255, 251, 100])
    burst[:, :, 3] = (np.maximum(0, 1 - r**1.25)**1.6 * 245).astype('uint8')
    canvas.paste(
        Image.fromarray(burst).filter(ImageFilter.GaussianBlur(1)).resize((288 * S, 288 * S)),
        (430 * S, 0))
    for i in range(4):
        icon(i, 600, 436 + i * 184)
    return finish(.5)


def icon(mode, x, y):
    # Coordinates relative to the axle. Separate passes unite the silhouettes.
    def stroke(xy, w, color):
        pts = [(x + u + offset, y + v + offset) for u, v in xy]
        line(color, w + extra, *[n for pair in pts for n in pair])
        for u, v in pts:
            oval(color, u, v, (w + extra) / 2, (w + extra) / 2)

    def figure(ox, oy, scale, pose):

        def path(w, *pts):
            stroke([(ox + u * scale, oy + v * abs(scale)) for u, v in pts], w * abs(scale), ink)

        path(20, pose[0])
        path(14, *pose[1:3])
        path(8, *pose[3:8])
        path(9, *pose[8:])

    run = [(7, -27), (3, -15), (-5, 2), (-22, -8), (-14, -16), (3, -14), (10, -3), (21, -5), (-22, 19),
           (-12, 17), (-5, 2), (10, 4), (17, 19)]
    kick = [(-10, -30), (-5, -15), (4, 0), (-9, -42), (-2, -38), (-5, -15), (-18, -5), (-26, -3),
            (-9, 29), (-5, 15), (4, 0), (16, -9), (25, 7)]
    for u in [[0], [-100, 0, 100], [-55, 42], [-93, 95]][mode]:
        line('#ea9441', 6, x, y, x + u, y - 54)
    for extra, offset, ink in [(6, 3, '#361907'), (5, 0, '#fff9f0'), (0, 0, '#ff7100')]:
        if mode == 0:
            figure(-24, -70, 1.28, kick)
            figure(11, -95, 1, [(23, -19), (9, -17), (2, -1), (-4, -29), (3, -25), (9, -17), (20, -12),
                                (29, -9), (-21, 8), (-9, 10), (2, -1), (5, 13), (7, 28)])
        elif mode == 1:
            figure(-95, -33, 1.1, run)
            figure(95, -33, -1.1, run)
            figure(0, -68, 1, [(0, -29), (0, -14), (0, 4), (-28, -31), (-22, -18), (0, -14), (22, -18),
                               (28, -31), (-26, 20), (-17, 10), (0, 4), (17, 10), (26, 20)])
            stroke([(-34, -39), (34, -39)], 6, ink)
            stroke([(-10, -114), (-8, -107), (0, -117), (8, -107), (10, -114)], 5, ink)
        elif mode == 2:
            figure(-45, -56, 1.1, run)
            stroke([(-83, -95), (-72, -102), (-57, -100)], 10, '#6a9e34' if not extra else ink)
            for k in range(5):
                stroke([(15, -52), (34, -53 - k * 4), (52, -64 - k * 5), (62, -82), (62, -98)], 15, ink)
        else:
            figure(-93, -37, 1.2, run)
            figure(93, -34, -1.1, kick)
            stroke([(1, -74)], 21, ink)
    oval('#ff9200', x, y + 12, 55, 32)
    oval('#ffaf36', x, y + 15, 53, 28)


# Stage miniatures use a local 508 x 300 coordinate system. The common
# moving sky and lens shading are composited separately in the scene.
INK = '#210e05'
WOOD = '#582b0e'
LIT = '#92612b'


def plank(x1, y1, x2, y2, width=10, c=WOOD):
    line(INK, width + 2, x1, y1, x2, y2)
    line(c, width, x1, y1, x2, y2)
    line('#a97438', width * .17, x1 - width * .24, y1, x2 - width * .24, y2)


def wheel(x, y, r, angle=0):
    oval(INK, x, y, r + 5, r + 5)
    oval(WOOD, x, y, r, r)
    oval('#190900', x, y, r - 6, r - 6)
    for i in range(10):
        a = i * pi / 5 + angle
        plank(x, y, x + r * .91 * cos(a), y + r * .91 * sin(a), 3)
    oval(WOOD, x, y, 10, 10)
    oval(INK, x, y, 5, 5)


def whale():
    for x, y, dx in [(34, 75, 24), (489, 73, -26)]:
        plank(x, y, x + dx, 285, 9, LIT)
    for x, y in [(28, 145), (435, 128), (427, 219)]:
        plank(x, y, x + 61, y + 1, 4)
    line(INK, 1.5, 34, 136, 224, 84)
    for i in range(3):
        line(WOOD, 4, 31, 124 + i * 6, 48, 122 + i * 6)
    for i in range(35):
        x = rng.randint(54, 457)
        box(rng.choice([WOOD, LIT, '#744519']), x, rng.randint(232, 263), rng.randint(14, 34), 27, 4)
    box(INK, 143, 235, 291, 53)
    plank(348, 165, 420, 254, 9)
    box(INK, 160, 175, 194, 97)
    for i in range(19):
        x = 164 + i * 10
        y = 182 if i < 8 else 114 - (i - 8) * 4
        box(rng.choice([WOOD, '#462309', '#673a11']), x, y, 9, 255 - y)
    wheel(302, 247, 49, .12)
    plank(275, 263, 347, 242, 9)
    box(INK, 229, 63, 112, 44)
    # Whale silhouette, open jaw, eye, pectoral fin and tail.
    poly('#492807', 150, 1, 168, -8, 253, 4, 295, 10, 338, 36, 355, 32, 377, 12, 407, 27, 370, 40, 348,
         77, 216, 78, 158, 84, 205, 66, 155, 55)
    oval('#694016', 228, 25, 80, 32)
    box('#694016', 149, 0, 76, 51, 10)
    poly('#694016', 200, 4, 274, 9, 306, 23, 333, 36, 350, 45, 271, 64, 219, 57, 210, 73, 193, 67)
    line('#85592b', 5, 153, 45, 206, 59, 203, 72)
    oval('#532e0d', 206, 39, 8, 6)
    oval('#7c5227', 206, 38, 4, 3)
    for x in [247, 354]:
        plank(x, 86, x - 6, 275, 9)
    box('#3b1c06', 283, 110, 41, 59)
    for x in (286, 305):
        for y in (113, 136):
            box('#785027', x, y, 16, 21)
    plank(279, 164, 331, 168, 5)
    plank(243, 184, 362, 191, 5)
    plank(272, 114, 264, 183, 16)
    plank(341, 87, 341, 142, 14)
    for i in range(87):
        x = 208 + 2 * i
        y = 94 - .0028 * (x - 228)**2
        line('#351804', 3, x, y, x + 4, y + 18)
        if i % 4 == 0:
            oval('#6e4316', x + 4, y + 16, 3, 2)
        line('#825627', 3, x, y, x + 4, y + 10)
        line('#a27036', 3, x, y, x + 1, y + 3)
    line(INK, 3, 359, 94, 376, 93, 376, 116)
    oval(INK, 376, 101, 7, 9)
    oval('#ffc735', 376, 101, 4, 6)
    box('#321301', 158, 146, 81, 44)
    box(WOOD, 158, 142, 76, 26)
    oval(WOOD, 195, 144, 23, 15)
    for x in range(166, 238, 7):
        line('#734216', 4, x, 169, x - 6, 187)
    for x in (169, 211, 231):
        plank(x, 193, x, 253, 6)
    for i in range(4):
        plank(185, 254 + i * 4, 209, 254 + i * 4, 3)
    for x in (142, 154):
        plank(x, 198, x, 256, 4)
    line(INK, 4, 137, 201, 146, 196, 165, 196)
    for x in range(-40, 548, 86):
        poly('#645336', x, 274, x + 41, 260, x + 86, 277, x + 86, 300, x, 300)
        box('#645336', x, 274, 86, 26)
        line('#91876b', 3, x, 274, x + 41, 260, x + 86, 277)


def mill():
    poly('#e3b844', 0, 231, 79, 223, 230, 246, 320, 222, 508, 243, 508, 300, 0, 300)
    for x, y in [(84, 231), (466, 223)]:
        line('#af812d', 6, x, y, x, y - 18)
        line('#af812d', 3, x - 9, y - 13, x + 9, y - 27)
        line('#af812d', 3, x - 9, y - 27, x + 9, y - 13)
    box('#976125', 0, 267, 508, 33)
    for x in [25, 475]:
        plank(x, 163 if x == 25 else 88, x + 6, 280, 8, LIT)
    plank(254, 131, 421, 150, 17)
    plank(412, 147, 421, 272, 16)
    plank(365, 166, 431, 165, 4)
    for i in range(30):
        x = rng.randint(64, 404)
        box(rng.choice([LIT, WOOD, INK]), x, rng.randint(254, 275), 25, 16, 4)
    box(WOOD, 345, 248, 82, 40)
    poly(INK, 324, 252, 383, 234, 437, 248, 384, 259)
    poly(INK, 163, 285, 182, 102, 228, 13, 273, 111, 286, 286)
    for y in range(105, 280, 7):
        w = (y - 105) * .075 + 39
        box(rng.choice(['#462009', '#5a2607', '#672f0b']), 222 - w, y, w * 2, 6)
    for y in (125, 170, 220, 228):
        plank(170, y, 277, y + 4, 5)
    for x in [191, 212, 235]:
        box(INK, x, 188, 13, 19)
    box('#ffe973', 216, 190, 4, 14)
    box(INK, 218, 242, 36, 33)
    box('#ebbd4b', 232, 250, 4, 16)
    poly('#582409', 145, 107, 197, 81, 226, 10, 249, 76, 295, 128, 249, 118, 187, 120)
    line('#ae6c1c', 6, 148, 109, 188, 89, 228, 11, 254, 80, 295, 124)
    for i in range(4):
        a = i * pi * .5 + .75

        def p(u, v):
            return (224 + u * cos(a) - v * sin(a), 106 + u * sin(a) + v * cos(a))

        poly('#8c4d10', *p(45, -10), *p(148, -20), *p(151, 20), *p(45, 12))
        for side in (-1, 1):
            line('#5e2d09', 5, *p(0, side * 2), *p(160, side * 20))
            line('#bc8129', 2, *p(0, side * 3), *p(160, side * 21))
        for d in (46, 98, 149):
            line('#66330b', 4, *p(d, -d * .13 - 6), *p(d, d * .13 + 6))
            line('#b17521', 2, *p(d + 2, -d * .13 - 6), *p(d + 2, d * .13 + 6))
    oval('#7f4810', 224, 106, 15, 15)
    oval('#a2691d', 224, 106, 11, 11)


def leaves(x, y, r, c):
    for i in range(int(r * 5)):
        a = rng.random() * 2 * pi
        d = r * rng.random()**.5
        oval(rng.choice(c), x + cos(a) * d, y + sin(a) * d * .69, rng.randint(3, 10), rng.randint(2, 7))


def tree(x, y, c):
    for dx in (-66, -38, 12, 55):
        line(c[0], 16, x, y, x + dx * .5, y - 60, x + dx, y - 81)
        leaves(x + dx, y - 98, 69, c)
    line(c[0], 37, x, y + 140, x + 14, y + 10, x, y - 87)
    line(c[1], 8, x + 11, y + 140, x + 21, y + 10, x + 4, y - 62)


def forest(stage):
    c = ['#142406', '#374911', '#071202', '#33451d'
         ] if stage == 2 else ['#190903', '#311608', '#0a0402', '#241406']
    if stage == 4:
        for x, y in [(200, 136), (150, 178), (249, 180)]:
            box('#dfab43', x - 40, y, 80, 107)
            poly('#cf9e39', x - 70, y - 10, x, y - 28, x + 70, y - 10, x + 42, y + 8, x - 42, y + 8)
        for x in [302, 349]:
            line(INK, 5, x, 210, x, 273)
        line(INK, 7, 287, 207, 312, 211, 343, 211, 362, 207)
        line(INK, 4, 293, 222, 359, 222)
        oval('#3b220b', 246, 240, 30, 45)
        oval('#52371b', 246, 185, 13, 19)
        oval('#372411', 246, 261, 47, 18)
    if stage == 3:
        for x in (103, 196, 289):
            box('#603012', x, 91, 90, 193, 9)
            for i in range(5):
                box('#ad7537', x + 3, 98 + i * 35, 85, 33, 3)
            for dx in [21, 68]:
                oval(INK, x + dx, 178, 16, 7)
                oval('#e5b779', x + dx, 179, 12, 5)
                oval('#673711', x + dx, 179, 4, 5)
            box('#d89b4c', x + 35, 165, 19, 50, 5)
            plank(x + 17, 227, x + 73, 227, 7)
        leaves(140, 45, 121, c)
        leaves(320, 33, 130, c)
    if stage == 2:
        tree(314, 151, c)
        for x, y in [(219, 185), (448, 168)]:
            line(c[0], 13, 318, 220, x, y)
            line(c[1], 6, 318, 214, x, y - 6)
    for x in (14, 81, 465):
        tree(x, 123, c)
        for y in (180, 217, 261):
            oval(c[0], x, y, 39, 41)
    for x in range(0, 550, 19):
        oval(c[rng.randrange(3)], x, rng.randint(273, 305), 42, 20)


def temple():
    for x in (0, 412):
        for y in range(40, 310, 38):
            box('#44230e', x, y, 96, 38)
            box('#96703c', x, y, 95, 35, 4)
    for x, d in [(128, 1), (386, -1)]:
        box(INK, x - 44, 81, 93, 212)
        for y in (115, 156, 218):
            plank(x - 54, y, x + 52, y, 14)
        for u in (-37, 37):
            plank(x + u, 80, x + u, 275, 13)
        for dx in (-32, 32):
            oval(WOOD, x + dx, 134, 20, 59)
        x += d * 46
        y = 71 if d == 1 else 92
        for i in range(17):
            a = i * 2 * pi / 17
            oval('#462007', x + cos(a) * 46, y + sin(a) * 50, 16, 16)
            oval('#805126', x + cos(a) * 46, y + sin(a) * 50, 12, 12)
        oval('#603710', x, y, 48, 50)
        oval('#966734', x + 11 * d, y + 7, 38, 29)
        for dx in (-14, 14):
            oval(INK, x + 14 * d + dx, y - 2, 10, 6)
        oval('#462409', x + 19 * d, y + 14, 13, 9)
        oval(INK, x + 16 * d, y + 29, 21, 7)
        for u in range(-15, 16, 6):
            oval('#996833', x + 16 * d + u, y + 26, 2.5, 3)
        for dx in (-13, 13):
            oval('#4e2b0f', x + 14 * d + dx, y - 1, 7, 4)
            oval('#966734', x + 15 * d + dx, y - 2, 1.6, 1.6)
        line('#835325', 8, x - 21, y - 10, x + 12, y - 6, x + 41, y - 11)
        for j in range(18):
            a = j * pi / 9
            oval('#603914', x + cos(a) * 50, y + sin(a) * 51, 9, 10)
            oval('#4a2a11', x + cos(a) * 49, y + sin(a) * 49, 6, 7)
            oval('#724419', x + cos(a) * 48, y + sin(a) * 48, 4, 5)
    for x in (204, 298):
        plank(x, 155, x, 279, 22)
    plank(173, 151, 332, 151, 21, LIT)
    line(INK, 2, 250, 160, 250, 255)
    oval(WOOD, 250, 255, 15, 15)
    box(INK, 0, 264, 508, 36)


def tower(x, y, w):
    box('#151129', x - w, y, w * 2, 300 - y)
    box('#2c3549', x - w, y, w * .72, 300 - y)
    for i in range(3):
        dx = x + (i - 1) * w * .64
        box('#08071a', dx - 8, y + 26, 16, 34)
        line('#3c4757', 4, dx + 10, y + 20, dx + 10, y + 60)
    for dx in range(-w - 6, w + 7, 9):
        line('#424252', 4, x + dx, y + 62, x + dx, y + 86)
    plank_color = '#34384b'
    line(plank_color, 9, x - w - 13, y + 86, x + w + 13, y + 86)
    poly('#111324', x - w - 25, y - 6, x - w * .6, y - 18, x, y - 48, x + w * .6, y - 18, x + w + 25,
         y - 6, x + w, y + 9, x - w, y + 9)
    for i in range(-5, 6):
        line('#373e50', 5, x + i * w * .12, y - 21, x + i * w * .22, y + 3, x + i * w * .24, y - 5)
    line('#4a5460', 6, x - w * .7, y - 24, x + w * .7, y - 24)


def rooftops(city):
    if city:
        for x in (62, 450):
            tower(x, 81, 53)
            line('#2e3847', 39, x, 229, x + (-1 if x > 200 else 1) * 49, 10)
            line('#435360', 26, x - 55, 212, x + 55, 177 if x > 200 else 247)
            tree(x * 1.22 - 56, 98, ['#090712', '#151122', '#090816'])
        tower(233, 101, 55)
        tower(233, 187, 67)
        for d in (-1, 1):
            line('#242338', 19, 241, 104, 241 + 36 * d, 54, 239, 22, 230, 5)
        oval('#222338', 230, 50, 26, 38)
        line('#343d4d', 16, 232, 30, 245, 14, 255, 8, 249, 45, 261, 60, 287, 77, 289, 102, 274, 126)
        line('#15132a', 12, 222, 53, 230, 73, 251, 91)
        line('#1e2334', 10, 180, 175, 149, 165, 144, 146, 153, 123)
    else:
        oval('#ffffee', 279, 110, 100, 100)
        tower(355, 106, 59)
        tower(355, 200, 59)
        line(INK, 2, 156, 99, 245, 130, 298, 135)
        layer = canvas.copy()
        canvas.paste(CLEAR, (0, 0, canvas.width, canvas.height))
        tower(145, 12, 58)
        tower(145, 111, 58)
        tower(145, 210, 58)
        layer.alpha_composite(canvas.rotate(-8, center=(145 * S, 180 * S)))
        canvas.paste(layer)
    box('#12101e', 0, 275, 508, 25)


def stages():
    global rng
    sheet = Image.new('RGBA', (2032, 600))
    for i, draw in enumerate([
            whale, temple, lambda: forest(2), lambda: forest(3), lambda: forest(4),
            lambda: rooftops(True), mill, lambda: rooftops(False)
    ]):
        rng = Random(i)
        begin(508, 300)
        draw()
        sheet.paste(relief(finish(1.12), i), (508 * (i % 4), 300 * (i // 4)))
    return sheet


def details():
    begin(1024, 1152)
    gradient(5, 6, 915, 540, [(0, 'fff999'), (535, 'ffe896'), (540, 'c19e42')], 16)
    box('#ffffcf', 13, 11, 898, 524, 14)
    gradient(16, 14, 892, 518, [(0, 'ffff71'), (31, 'fffb12'), (78, 'ffe815'), (373, 'ffe815'),
                                (433, 'fffa1b'), (455, 'ffcd00'), (466, 'fc7100'), (477, 'ffaa00'),
                                (518, 'ffef15')], 14)
    # Health trough, rim and color-neutral fill for runtime tinting.
    gradient(3, 560, 152, 21, [(0, '775744'), (2, 'fffeff'), (18, 'fffeff'), (21, '5a362a')], 4)
    gradient(7, 563, 144, 15, [(0, '302b31'), (3, '544e54'), (6, '88868b'), (13, '8d8b8e'),
                               (15, '595357')], 2)
    gradient(3, 588, 144, 15, [(0, 'a6a6a6'), (3, 'ffffff'), (8, 'ffffff'), (13, 'ececec'),
                               (15, 'a5a5a5')], 1)
    for i, c in enumerate(['#09ff00', '#0018ff', '#fff807', '#e00000']):
        x = 20 + 40 * i
        poly('#180c03', x - 15, 610, x + 15, 610, x + 1, 634, x - 1, 634)
        poly(c, x - 12, 612, x + 12, 612, x, 630)
        line('#ffffec', 1.6, x - 11, 613, x + 10, 613)
    oval('#d8d3c5', 184, 621, 5, 5)
    oval('#221b20', 184, 621, 3.6, 3.6)
    for i in range(30):
        a = i * pi / 15
        line('#fff99880', 1, 275, 620, 275 + cos(a) * 39, 620 + sin(a) * 39)
    for d, c in [(2, '#160d00'), (0, '#fffa4e')]:
        poly(c, 265 - d, 613 - d, 271, 616 - d, 275, 610 - d, 279, 616 - d, 285 + d, 613 - d, 281 + d,
             626 + d, 269 - d, 626 + d)
        box(c, 267 - d, 627 - d, 16 + 2 * d, 4 + 2 * d, 2)
        for x in (265, 275, 285):
            oval(c, x, 611 if x == 275 else 613, 2 + d, 2 + d)
    line('#f5a010', 2, 268, 625, 282, 625)
    # Precompute soft edges for the lens shading, rotating rays and Chi glow.
    result = finish(.45)
    x, y = np.meshgrid(np.arange(508), np.arange(300))
    shade = np.zeros((300, 508, 4), dtype='uint8')
    shade[:, :, :3] = [15, 9, 2]
    shade[:, :, 3] = np.clip(
        218 * np.exp(-np.minimum(x, 507 - x) / 16) + 225 * np.exp(-y / 19) +
        247 * np.exp(-(299 - y) / 21), 0, 255).astype('uint8')
    result.paste(Image.fromarray(shade), (0, 700))
    horizon = np.zeros((106, 508, 4), dtype='uint8')
    for j in range(106):
        horizon[j, :, :3] = [255 - j * .75, 238 - j * .8, 95 - j * .55]
        horizon[j, :, 3] = min(255, j * 6)
    result.paste(Image.fromarray(horizon), (0, 1024))
    x, y = np.meshgrid(np.arange(-200, 200), np.arange(-200, 200))
    rays = np.cos(np.arctan2(y, x) * 26) > .635
    sky = np.zeros((400, 400, 4), dtype='uint8')
    sky[:, :, :3] = np.where(rays[:, :, None], [255, 217, 34], [255, 255, 193])
    sky[:, :, 3] = 255
    result.paste(Image.fromarray(sky).filter(ImageFilter.GaussianBlur(.72)), (540, 600))
    x, y = np.meshgrid(np.arange(-20, 20), np.arange(-20, 20))
    r = np.hypot(x, y)
    orb = np.zeros((40, 40, 4), dtype='uint8')
    for i, colors in enumerate(
            zip(*[(23, 41, 149), (67, 81, 190), (128, 163, 255), (206, 243, 255), (79, 162, 255)])):
        orb[:, :, i] = np.clip(
            np.interp(r, [1, 6, 9, 10.5, 12], colors) + np.exp(-((x - 1)**2 + (y + 6)**2) / 13) * 85, 0,
            255)
    orb[:, :, 3] = np.interp(r, [0, 10, 12, 16, 20], [255, 255, 88, 33, 0])
    result.paste(Image.fromarray(orb), (192, 600))
    return result


def relief(im, i):
    # Directional highlights on the miniature boards, branches and masonry.
    src = np.asarray(im)
    y, x = np.indices(src.shape[:2])
    gray = im.convert('L')
    shade = .86 + .19 * np.cos((x - 140) / 127) - .16 * y / 300
    if i in (2, 3, 4):
        shade += .23 * np.cos(x / 37)
    for radius, strength in [(1, .004), (6, .003), (18, .002)]:
        z = np.asarray(gray.filter(ImageFilter.GaussianBlur(radius)), dtype=float)
        shade += (np.roll(z, -radius, axis=0) - np.roll(z, radius, axis=0)) * strength
    shade += np.random.default_rng(i).normal(0, .022, x.shape)
    rgb = src[:, :, :3] * shade[:, :, None]
    return Image.fromarray(np.dstack((np.clip(rgb, 0, 255), src[:, :, 3])).astype('uint8'))


if __name__ == '__main__':
    details().save(OUT / 'details.png')
    chrome().save(OUT / 'multiplayer.png')
    labels().save(OUT / 'lettering.png')
    stages().save(OUT / 'previews.png')
