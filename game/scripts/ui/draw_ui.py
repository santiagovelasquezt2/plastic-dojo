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
    'E': (11, '11,2 2,2 2,28 11,28|2,14 10,14'),
    'F': (10, '2,30 2,2 10,2|2,14 9,14'),
    'G': (12, '10,11 10,4 8,2 4,2 2,4 2,26 4,28 8,28 10,26 10,16 6,16|10,24 10,30'),
    'H': (12, '2,0 2,30|10,0 10,30|2,14 10,14'),
    'I': (5, '2,0 2,30'),
    'J': (11, '9,0 9,24 7,28 4,28 2,25 2,21'),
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


def lettering(text, w, h, color='white', border='black', shadow=True, stroke=4.55):
    start = 5
    mask = Image.new('L', ((len(text) * 22 + 10) * S, 46 * S))
    for ch in text:
        advance, paths = FONT[ch]
        for path in paths.split('|') if paths else []:
            coords = [(round(start * S) + int(p.split(',')[0]) * S, (5 + int(p.split(',')[1])) * S)
                      for p in path.split()]
            ImageDraw.Draw(mask).line(coords, fill=255, width=int(stroke * S), joint='curve')
        start += advance + 2.65
    mask = mask.crop((0, 0, round((start + 4) * S), 46 * S))
    mask = mask.resize((w * S, h * S))
    outer = mask.filter(ImageFilter.MaxFilter(4 * S - 1))
    outer = outer.filter(ImageFilter.GaussianBlur(1.05 * S)).point(lambda p: max(0, min(255, (p - 116) * 5)))
    im = Image.new('RGBA', (w * S + 3 * S, h * S + 3 * S))
    if shadow:
        im.paste('#140300', (2 * S, 2 * S), outer)
    im.paste(border, (0, 0), outer)
    im.paste(color, (0, 0), mask)
    return im.crop(im.getbbox()).resize((w * S, h * S), Image.Resampling.LANCZOS)


def word(text, x, y, w, h, *style):
    canvas.alpha_composite(lettering(text, w, h, *style), (x * S, y * S))


def logo():
    # Two arcs share a die-cut border. The baseline of the subtitle is flatter.
    mask = Image.new('L', (150*S, 72*S))
    draw = ImageDraw.Draw(mask)
    for i in range(27):
        x = 13 + i*4.7
        y = 25 + .0039*(x-75)**2 + 1.6*sin(i*2.4)
        draw.rounded_rectangle(points((x-5, y-15, x+5, y+24-abs(x-75)*.13)), 5*S, 255)
    outline = mask.filter(ImageFilter.MaxFilter(6*S+1))
    canvas.paste('#9c6907', (50*S, 32*S), outline.filter(ImageFilter.GaussianBlur(3*S)))
    canvas.paste('white', (50*S, 28*S), outline)
    canvas.paste('black', (50*S, 28*S), mask)
    for text, y, height, color in [('PLASTIC DOJO', 37, 25, '#ff0323'),
                                   ('ACTION BRAWLER', 64, 10, '#ffeb54')]:
        for i, ch in enumerate(text):
            if ch == ' ':
                continue
            t = i - (len(text) - 1) / 2
            upper = height > 10
            w = (8 if ch == 'I' else 14) if upper else (5 if ch == 'I' else 9)
            stamp = lettering(ch, w, height + (i%3 if upper else 0),
                              color, 'black', False, 5.2 if upper else 7)
            stamp = stamp.rotate((sin(i*3.6)*7 if upper else 0)-t * (4.1 if upper else 3.0), expand=True)
            x = 124 + t * (10.2 if upper else 6.6)
            canvas.alpha_composite(stamp, (round(x*S-stamp.width/2), round((y+t*t*(.36 if upper else .14))*S)))


def shell(editor=False):
    # The lower lip is continuous. The corners turn back up into the side
    # walls before the shadow reaches the edge of the yellow plastic.
    begin(1280, 720)
    box('white', 0, 0, 1280, 720)
    if editor:
        box('#fff8f3', 11, 9, 1262, 706, 20)
    y, x = np.mgrid[:684, :1236]
    edge = np.minimum(x, 1235-x)
    stops = [(0,'fffc04'), (44,'fff606'), (72,'ffe200'), (79,'ffe204'),
             (90,'fff404'), (110,'fffa0b'), (180,'ffef0a'), (300,'ffde08')]
    if editor:
        stops += [(380,'ffd30a'), (450,'ffc809'), (560,'ffba0a'), (596,'ffbf11')]
    else:
        stops += [(380,'ffbf00'), (440,'ffbf00'), (510,'ffcc05'), (590,'ffcc09')]
    stops += [(605,'ffbf03'), (609,'ff9e05'), (615,'fe8406'), (619,'f07400'),
              (625,'fd9400'), (633,'ffc000'), (647,'ffd100'), (683,'fff305')]
    face = np.stack([np.interp(y, [p[0] for p in stops], channel)
                     for channel in zip(*(bytes.fromhex(c) for _, c in stops))], axis=2)
    green = face[:, :, 1]
    blue = face[:, :, 2]
    if not editor:
        angle = np.arctan2(edge-34, y-75)
        ray = np.clip(6*np.cos(angle*24)-3.0, 0, 1)
        beam = ray * np.clip((535-y)/167, 0, 1)*np.clip((y-78)/120, 0, 1)
        green += 19*beam + 12*np.exp(-((edge-20)/104)**2)
        blue += 7*beam + 23*np.exp(-((x-618)/320)**2)
    wall = np.interp(y, [0,55,100,320,580,605,635,684], [255,250,238,221,201,206,225,246])
    wall += 14*np.exp(-edge/6) + 16*np.exp(-((edge-30)/5)**2)*np.clip((620-y)/14,0,1)
    blend = np.clip((edge-18)/61, 0, 1)**.62
    green[:] = wall + (green-wall)*blend
    blue *= blend
    glint = np.exp(-((y-73)/1.5)**2 - ((x-618)/266)**4)
    green += glint*29
    blue += glint*111
    green += np.random.default_rng(3).normal(0, 1.4, x.shape)
    mask = Image.new('L', (1236*S, 684*S))
    ImageDraw.Draw(mask).rounded_rectangle((0,0,mask.width-1,mask.height-1), 16*S, 255)
    canvas.paste(Image.fromarray(face.clip(0,255).astype('uint8')).resize(mask.size),
                 ((24 if editor else 22)*S, (19 if editor else 20)*S), mask)
    logo()


def chrome():
    shell()
    word('Multiplayer', 548, 34, 174, 54, '#740018', '#fff4fe', True, 4.75)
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
    result = finish(.65)
    rim = (362, 159, 918, 511)
    result.paste(result.crop(rim).filter(ImageFilter.GaussianBlur(1.14)), rim)
    return result


def sunburst():
    # Clockwise from the right. Allow for the banner's rotation at 0.25 s.
    angles = np.array([0, 14, 29, 44, 62, 76, 90, 104, 119, 135, 151, 166,
                       180, 195, 208, 224, 239, 254, 270, 285, 297, 313, 330, 345])
    lengths = [129, 139, 148, 138, 159, 142, 159, 152, 134, 149, 112, 106,
               121, 114, 143, 155, 141, 154, 158, 143, 132, 145, 112, 101]
    y, x = np.mgrid[-144:144, -144:144] + .5
    radius = np.hypot(x, y)
    angle = np.degrees(np.arctan2(y, x)) + 3.6
    # Fade each spoke independently of the light between spokes. Interpolate
    # across the gaps so the glow has no hard radial seams.
    length = np.interp(angle, angles, lengths, period=360)
    phase = np.interp(angle % 360, np.append(angles, 360), np.arange(len(angles) + 1))
    distance = radius * np.abs(phase - np.round(phase)) * (2 * pi / len(angles))
    width = .54 + radius * .03
    ink = np.clip(.5 + (width - distance) / (1.4 + (radius / 46)**2), 0, 1)
    glow = np.maximum(0, 1 - (radius / length)**1.45)**2
    spoke = np.maximum(0, 1 - (radius / length)**2.6)**1.6
    alpha = (1 - ink) * glow * .68 + ink * spoke
    alpha *= np.random.default_rng(12).uniform(.87,1.05,radius.shape)
    burst = np.empty((288, 288, 4), dtype='uint8')
    burst[:, :, :3] = [255, 252, 128] - ink[:, :, None] * [249, 245, 112]
    edge = np.clip((144 - np.maximum(abs(x), abs(y))) / 20, 0, 1)
    burst[:, :, 3] = 242 * alpha * edge
    return Image.fromarray(burst).filter(ImageFilter.GaussianBlur(.8))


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
        word(c, 24 * i, 600, 10 if i == 10 else (13 if i == 1 else 17), 18 if i == 10 else 25,
             'white', '#080808', False, 5.5)
    # Round the clock and score zeroes independently of the condensed display face.
    box(CLEAR, 0, 600, 18, 25)
    box('#10060a', .5, 601, 16, 23, 7)
    box('white', 3, 603, 11, 19, 5)
    box('#130b0a', 7, 606, 3, 13, 1.5)
    for i, (s, w) in enumerate([('Go!', 74), ('FIGHT!', 142), ('KO', 67)]):
        word(s, 2, 643 + 80 * i, w - 4, 65, '#fffbd6', '#150b00', False, 5.3)
    for x in (20, 60):
        oval('#201e12', x, 920, 17, 17)
        oval('#6c6449', x, 919, 15, 15)
        oval('#05071c', x, 921, 14, 14)
        line('#aab4ab', 1.3, x-10, 909, x-4, 905, x+4, 905, x+9, 908)
    for d in [-1, 1]:
        line('#5afae2', 3, 11, 920 + d * 9, 29, 920 - d * 9)
    oval('#ed0030', 60, 920, 12, 12)
    oval('#08091e', 60, 920, 9, 9)
    for x, side in [(100, -1), (130, 1)]:
        for r, c in [(10, 'white'), (7, '#b20028')]:
            poly(c, x - side * r, 920 - r * 1.35, x + side * r, 920, x - side * r, 920 + r * 1.35)
    gradient(160, 900, 132, 45, [(0, 'ffa415'), (3, 'ffff1c'), (39, 'ffff1c'), (44, 'ff9a21')], 6)
    canvas.paste(sunburst().resize((288 * S, 288 * S)), (430 * S, 0))
    for i in range(4):
        icon(i, 600, 436 + i * 184)
    result = finish(.5)
    for area, radius in [((0, 638, 158, 880), .95), ((0, 538, 288, 590), 1.3)]:
        result.paste(result.crop(area).filter(ImageFilter.GaussianBlur(radius)), area)
    buttons = result.crop((0, 900, 80, 940))
    result.paste(buttons.filter(ImageFilter.GaussianBlur(.67)), (0, 900))
    return result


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


def wheel(x, y, r):
    oval('#260e03', x, y, r + 3, r + 3)
    oval('#854a1c', x, y, r, r)
    oval('#190600', x, y, r - 8, r - 8)
    for i in range(10):
        a = i * pi / 5 - .06
        line('#633311', 4, x, y, x + (r - 6) * cos(a), y + (r - 6) * sin(a))
    oval('#77411c', x, y, 11, 10)
    plank(x - 30, y + 10, x + 42, y - 7, 11, '#84491c')
    line(INK, 5, x - 4, y + 1, x + 4, y - 1)


def whale():
    # Mast, lashings and tension line against the bright moving sky.
    for x, y, dx in [(32, 73, 25), (490, 74, -25)]:
        plank(x, y, x + dx, 271, 9, '#865322')
    for x, y in [(27, 145), (434, 128), (427, 218)]:
        poly('#48220a', x, y, x + 20, y - 3, x + 63, y, x + 54, y + 3, x + 7, y + 2)
        line(LIT, 1.5, x + 5, y - 1, x + 48, y)
    for i in range(4):
        line('#361800', 3.5, 31 + i, 125 + i * 6, 48 + i, 123 + i * 6)
    line('#290d00', 2, 40, 136, 211, 92)
    # Dock and support strut behind the mill.
    box('#472407', 54, 248, 415, 40)
    box('#3b1904', 137, 235, 302, 53)
    plank(350, 181, 403, 246, 7, '#452005')
    for x in [54, 72, 90, 108, *range(356, 458, 15)]:
        y = rng.randint(230, 240) + (5 if x < 135 else 0)
        w = rng.randint(14, 34)
        for row in range(2):
            tilt = rng.randint(-6, 6)
            poly(rng.choice([WOOD, LIT, '#744519']), x, y, x + w, y + tilt,
                 x + w - 2, y + tilt + 21, x + 2, y + 21)
            line(INK, 2, x, y + 20, x, y, x + w, y + tilt)
            y += 20
    # Narrow props, crates and irregular planking catch light at the waterline.
    for x in range(103, 185, 7):
        h = rng.randint(5, 32)
        plank(x, 265, x+rng.randint(-4,5), 265-h, 4, '#5b2a0a')
    box(INK, 166, 175, 189, 97)
    for i in range(8):
        box(rng.choice([WOOD, '#462309', '#673a11']), 166 + i * 10, 182, 9, 73)
    wheel(306, 246, 51)
    for x in (255, 349):
        plank(x, 186, x - 1, 274, 6, '#9c713a')
    # Leave daylight between the jaw, the mounting rails and the roof.
    plank(237, 70, 305, 73, 7, '#391701')
    plank(241, 82, 297, 84, 4)
    for x in (241, 298):
        plank(x, 57, x - 2, 96, 11, '#3b1604')
    # The snout clips the aperture. The back slopes down before the flukes turn up.
    poly('#57310f', 337, 39, 364, 26, 355, 10, 356, -4, 368, -4, 375, 17, 386, 20,
         400, 33, 383, 36, 371, 33, 351, 53)
    poly('#351200', 157, 48, 205, 57, 222, 69, 190, 74, 160, 76, 158, 71, 194, 62, 161, 56)
    line('#91602c', 3, 160, 71, 200, 61)
    poly('#825327', 149, -9, 229, 5, 247, 9, 270, 15, 293, 15, 304, 25, 315, 26,
         326, 35, 344, 36, 367, 26, 371, 39, 309, 66, 249, 65, 245, 72, 237, 71,
         221, 63, 207, 69, 191, 70, 194, 61, 158, 54, 151, 49, 149, 41)
    for x, y, r in [(285, 27, 17), (308, 35, 10), (327, 42, 9)]:
        oval('#825327', x, y, r, r * .8)
    poly('#482007', 164, 54, 195, 59, 211, 64, 192, 70, 195, 62)
    poly('#4a2006', 222, 62, 245, 69, 248, 61, 304, 62, 290, 69, 251, 66, 247, 73, 237, 72)
    oval('#754619', 206, 43, 9, 7)
    oval('#865728', 205, 43, 5, 4)
    oval('#310f01', 297, 58, 13, 8)
    # Slanted upper storey and recessed window.
    poly('#532809', 243, 107, 366, 49, 359, 191, 242, 182)
    for x, y, w in [(249, 106, 8), (277, 95, 18), (335, 70, 14), (363, 49, 7)]:
        plank(x, y, x - 6, 184 + (x - 249) * .07, w, '#754316')
    # Loose boards and the shadow under the pitched roof.
    for x in range(245, 354, 6):
        top = 109 - (x-245)*.46
        line('#41200c', 1.1, x, top, x-6, 181)
        line('#2c1002', 4, x, top, x+4, top+12)
    box('#452008', 285, 100, 42, 62)
    for x in (290, 306):
        for y in (105, 129):
            box('#75421c', x, y, 14, 22)
            line('#916032', 1.8, x, y, x, y+21, x+13, y+21)
    plank(284, 157, 327, 160, 5)
    plank(241, 182, 362, 193, 6, '#92602c')
    # The eave dips above the left post, then climbs in a long, shallow sweep.
    poly('#381603', 210, 98, 228, 132, 246, 136, 247, 107)
    for x in range(206, 386, 2):
        y = np.interp(x, [206, 222, 240, 258, 275, 312, 367, 384],
                      [88, 91, 91, 89, 84, 66, 38, 27])
        line('#381600', 3, x, y, x + 5, y + 23)
        line('#ad7635', 3, x, y, x + 4, y + 9)
        line('#b47d40', 3, x, y, x + 1, y + 2)
        line('#744119', 3, x + 4, y + 15, x + 5, y + 21)
        if x % 8 == 0:
            oval('#240b00', x + 4, y + 13, 2.5, 2.5)
    line(INK, 3, 362, 114, 376, 111, 376, 91)
    line(INK, 2, 369, 99, 376, 92, 383, 99, 376, 117)
    line('#341200', 2, 373, 101, 377, 116)
    oval(INK, 376, 101, 7, 9)
    oval('#ffc735', 376, 101, 4, 6)
    box('#321301', 158, 146, 86, 44)
    box(WOOD, 158, 142, 78, 26)
    oval(WOOD, 196, 144, 23, 16)
    for x in range(166, 244, 7):
        line('#734216', 4, x, 169, x - 6, 187)
    plank(160, 186, 244, 191, 5)
    for x in (169, 211, 241):
        plank(x, 193, x, 253, 6)
    for i in range(4):
        plank(185, 242 + i * 5, 209, 242 + i * 5, 4)
    for x in (144, 155):
        plank(x, 200, x, 256, 4)
    line(INK, 4, 141, 201, 149, 197, 168, 196)
    for x in (151, 169, 222):
        oval('#2d0d00', x, 245, 6, 11)
        oval('#734117', x-2, 243, 4, 9)
        line('#2b0f04', 2, x-5, 240, x+4, 240)
    for x in range(0, 548, 86):
        # The foreground water laps over the wharf in shallow alternating scallops.
        height = rng.randint(10,17)
        for i in range(86):
            y = 275 - height * (abs(i-43)/43)**1.85
            line('#685a3c', 1.2, x+i, y, x+i, 300)
            line('#a28c62', 1.2, x+i, y, x+i, y+2)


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
    # Each miniature stays in its own 508 x 300 texture.
    for i, draw in enumerate([
            whale, temple, lambda: forest(2), lambda: forest(3), lambda: forest(4),
            lambda: rooftops(True), mill, lambda: rooftops(False)
    ]):
        rng = Random(i)
        begin(508, 300)
        draw()
        name = 'previews' if i == 0 else f'preview_{i}'
        relief(finish(.88 if i == 0 else 1.12), i).save(OUT / f'{name}.png')


def details():
    begin(1024, 1152)
    gradient(5, 6, 915, 540, [(0, 'fff999'), (535, 'ffe896'), (540, 'c19e42')], 16)
    box('#ffffcf', 13, 11, 898, 524, 14)
    gradient(16, 14, 892, 518, [(0, 'ffff71'), (31, 'fffb12'), (78, 'ffe815'), (373, 'ffe815'),
                                (433, 'fffa1b'), (455, 'ffcd00'), (466, 'fc7100'), (477, 'ffaa00'),
                                (518, 'ffef15')], 14)
    # Health trough, rim and color-neutral fill for runtime tinting.
    gradient(3, 560, 152, 21, [(0, '86695a'), (2, 'fffeff'), (16, 'fffeff'), (19, 'c4b6ac'), (21, '4e2d20')], 4)
    gradient(7, 563, 144, 15, [(0, '302b31'), (3, '544e54'), (6, '88868b'), (13, '8d8b8e'),
                               (15, '595357')], 2)
    gradient(3, 588, 144, 15, [(0, 'a6a6a6'), (3, 'ffffff'), (8, 'ffffff'), (13, 'ececec'),
                               (15, 'a5a5a5')], 1)
    for i, c in enumerate(['#09ff00', '#0018ff', '#fff807', '#e00000']):
        x = 20 + 40 * i
        poly('#160d14', x - 15, 612, x-13, 610, x+13, 610, x + 15, 612, x + 2, 633, x - 1, 633)
        poly(c, x - 12, 612, x + 12, 612, x, 630)
        line('#ffffec', 1.6, x - 11, 613, x + 10, 613)
    oval('#f2e6d6be', 184, 621, 4.7, 4.7)
    oval('#150d12dc', 184, 621, 3.35, 3.35)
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
    result = finish(.68)
    # Blur a little light into the shell at the top of the bevel.
    trough = result.crop((0,557,158,584))
    result.paste(trough.filter(ImageFilter.GaussianBlur(.53)), (0,557))
    for j in range(4):
        x = j*40 + 20
        area = (x-15,610,x+15,634)
        pointer = result.crop(area)
        intensity = np.interp(np.arange(24), [0, 3, 8, 20, 24], [1, 1, .98, .61, .52])
        pixels = np.array(pointer)
        pixels[:,:,:3] = pixels[:,:,:3]*intensity[:,None,None]
        result.paste(Image.fromarray(pixels), area)
    x, y = np.meshgrid(np.arange(508), np.arange(300))
    shade = np.zeros((300, 508, 4), dtype='uint8')
    shade[:, :, :3] = [15, 9, 2]
    shade[:, :, 3] = np.clip(
        192 * np.exp(-np.minimum(x, 507 - x) / 14) + 199 * np.exp(-y / 16) +
        247 * np.exp(-(299 - y) / 21), 0, 255).astype('uint8')
    result.paste(Image.fromarray(shade), (0, 700))
    horizon = np.zeros((106, 508, 4), dtype='uint8')
    for j in range(106):
        horizon[j, :, :3] = [255 - j * .75, 238 - j * .8, 95 - j * .55]
        horizon[j, :, 3] = min(255, j * 6)
    result.paste(Image.fromarray(horizon), (0, 1024))
    x, y = np.meshgrid(np.arange(-200, 200), np.arange(-200, 200))
    rays = np.cos(np.arctan2(y, x) * 24) > .50
    sky = np.zeros((400, 400, 4), dtype='uint8')
    sky[:, :, :3] = np.where(rays[:, :, None], [255, 221, 40], [255, 255, 193])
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
    orb[:, :, 3] = np.interp(r, [0, 10, 12, 16, 20], [255, 240, 65, 16, 0])
    result.paste(Image.fromarray(orb).filter(ImageFilter.GaussianBlur(1.0)), (192, 600))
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
    noise = np.random.default_rng(i)
    if i == 0:
        # Dapple the hull, siding and wharf at three scales.
        for scale, amount in [(5, .034), (16, .062), (36, .073)]:
            grain = noise.normal(0, amount, (300//scale, 508//scale)).astype('float32')
            shade += np.array(Image.fromarray(grain).resize(im.size, Image.Resampling.BICUBIC))
        shade += .10*np.exp(-((x-60)/146)**2)
        shade -= .15*np.exp(-((y-232)/56)**2)
        shade -= .16*np.exp(-((x-252)/90)**2 - ((y-64)/18)**2)
    shade += noise.normal(0, .025, x.shape)
    rgb = src[:, :, :3] * shade[:, :, None]
    return Image.fromarray(np.dstack((np.clip(rgb, 0, 255), src[:, :, 3])).astype('uint8'))


def export_sheets():
    # Group by draw pass. Keep single-pixel type, each preview and each HUD
    # stamp whole, with no sampling across neighboring cells during rotation.
    trim, words = details(), labels()
    trim.crop((5, 6, 920, 546)).save(OUT / 'settings.png')
    trim.crop((0, 557, 316, 662)).save(OUT / 'details.png')
    trim.crop((0, 700, 508, 1130)).save(OUT / 'lens.png')
    trim.crop((540, 600, 940, 1000)).save(OUT / 'sky.png')
    words.crop((0, 0, 400, 352)).save(OUT / 'lettering.png')
    words.crop((0, 360, 400, 632)).save(OUT / 'options.png')
    words.crop((0, 900, 296, 948)).save(OUT / 'buttons.png')
    burst = words.crop((430, 0, 718, 288))
    hud = Image.new('RGBA', (448, 328))
    hud.paste(burst, (160, 40))
    hud.paste(words.crop((0, 600, 260, 628)))
    hud.paste(words.crop((0, 640, 148, 872)), (0, 40))
    hud.save(OUT / 'start.png')
    for i in (0, 1):
        y = 298 + 368*i
        words.crop((450, y, 750, y+324)).save(OUT / f'modes_{i}.png')


if __name__ == '__main__':
    export_sheets()
    chrome().save(OUT / 'multiplayer.png')
    stages()
