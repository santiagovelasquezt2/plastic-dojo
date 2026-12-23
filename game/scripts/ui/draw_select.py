"""Select Character card, type and miniature stamps. No source images."""
from PIL import Image, ImageFilter
import numpy as np
import draw_ui as ui
from draw_ui import S, box, line, oval, poly, word, gradient

HEADING = ('#740017', 'white', True, 4.7)
ui.FONT['E'] = (11, '11,2 2,2 2,28 11,28|2,14 10,14')


def well():
    # Rounded distance field. The lip catches a narrow highlight on the
    # right, with a soft, wide amber penumbra inside the upper edge.
    y, x = np.mgrid[-18:468, -18:250]
    u, v = 116 - abs(x - 115.5), 225 - abs(y - 224.5)
    d = 17 - np.hypot(np.maximum(17-u, 0), np.maximum(17-v, 0))
    light = np.clip((x-32)/190, 0, 1) + .6*np.clip((y-411)/36, 0, 1)
    g = np.interp(y, [0, 63, 201, 311, 410, 450], [211, 220, 239, 244, 239, 229])
    g -= 9*np.exp(-u/18)
    g += np.interp(d, [-18, -5, -1, 1, 4, 7, 17], [0, 10, -14, -33, -5, 0, 0])
    g += light * 32*np.exp(-((d+1)/6)**2)
    b = np.interp(y, [0, 155, 292, 450], [0, 4, 0, 13])
    b += 28*light*np.exp(-((d+3)/3)**2)
    a = np.interp(d, [-18, -6, -2, 0, 4], [0, 75, 155, 253, 255])
    rgba = np.stack([np.full_like(x, 255), g, b, a], 2)
    return Image.fromarray(rgba.clip(0, 255).astype('uint8')).filter(ImageFilter.GaussianBlur(1.15))


def card():
    ui.shell(editor=True)
    word('Select Character', 506, 34, 258, 47, *HEADING)
    for x in [946, 1074]:
        box('#965e00', x+3, 29, 126, 60, 16)
        box('#ffb200', x+2, 27, 126, 60, 16)
        gradient(x, 24, 126, 60, [(0,'ffffad'), (4,'fffe4b'), (12,'fff92b'), (56,'fffd10'), (60,'ffdd07')], 16)
    result = ui.finish(.68)
    recess = well()
    for x in [68, 374, 680, 986]:
        result.alpha_composite(recess, (x - 18, 122))
    return result


def stage_icon(index):
    ui.begin(84, 52)
    c = '#be0048'
    line(c, 3, 8, 46, 76, 46)
    if index == 0:  # whale
        oval(c, 35, 31, 26, 12)
        poly(c, 55,32, 64,19, 61,11, 70,17, 80,14, 71,24, 68,33, 48,41)
        oval(ui.CLEAR, 22, 29, 2, 2)
        line(c, 3, 19,10, 24,7, 30,14, 35,6, 42,9)
    elif index in [1, 4, 7]:
        for level in range([0,3,0,0,1,0,0,2][index]):
            x, y = 42, 33 - 12*level
            w = 32 - 5*level
            poly(c, x-w,y-7, x-w+7,y-4, x,y-12, x+w-7,y-4, x+w,y-7, x+w-5,y, x-w+5,y)
            box(c, x-w+9, y+2, w*2-18, 9)
        box(ui.CLEAR, 38, 37, 8, 6)
        if index == 7:
            oval(c, 64, 10, 6, 6)
    elif index in [2, 3, 5]:
        for x, h in [(18,24), (43,40), (66,28)]:
            line(c, 4, x,44, x,48-h)
            if index == 2:
                oval(c, x, 49-h, 12, 6)
            elif index == 3:
                poly(c, x-12,34, x,41-h, x+13,34)
            else:
                box(c, x-8, 44-h, 16, h)
                for y in range(47-h, 40, 8):
                    box(ui.CLEAR, x-5, y, 3, 4)
                    box(ui.CLEAR, x+2, y, 3, 4)
    else:
        poly(c, 29,42, 34,23, 42,16, 50,23, 55,42)
        for angle in np.arange(4)*np.pi/2 + .73:
            dx, dy = np.cos(angle), np.sin(angle)
            line(c, 5, 42,21, 42+dx*23,21+dy*23)
            line(c, 4, 42+dx*12-3*dy,21+dy*12+3*dx, 42+dx*23-3*dy,21+dy*23+3*dx)
        oval(ui.CLEAR, 42, 21, 2, 2)
        box(ui.CLEAR, 39, 34, 6, 9)
        for x in (17, 65):
            line(c, 4, x,42, x,29, x+4,26)
    alpha = ui.canvas.getchannel('A')
    stamp = Image.new('RGBA', alpha.size)
    stamp.paste('white', mask=alpha.filter(ImageFilter.MaxFilter(4*S+1)))
    stamp.alpha_composite(ui.canvas)
    return stamp


def stamps():
    stages = [stage_icon(i) for i in range(8)]
    # Reuse the multiplayer diorama's raised figurines without the plinth.
    modes = []
    for i in range(4):
        ui.begin(264, 132)
        ui.icon(i, 132, 137)
        mark = ui.canvas.crop((0,0,264*S,102*S))
        mark.paste('#c10046', mask=mark.getchannel('G').point(lambda g: 255 if g == 113 else 0))
        mark = mark.crop(mark.getbbox())
        mark.thumbnail((84*S,49*S), Image.Resampling.LANCZOS)
        modes.append(mark)
    ui.begin(512, 356)
    for i, stamp in enumerate(stages + modes):
        x, y = 42 + 84*(i%6), 242 + 56*(i//6)
        ui.canvas.alpha_composite(stamp, (x*S-stamp.width//2, y*S-stamp.height//2))
    for i in range(4):
        for row, color, outline in [(0,'#fff879','#643100'), (1,'#ffff93','black'), (2,'#ff8812','black')]:
            word(f'Player {i+1}', 2 + i*112, 2+row*46, 99 if row != 2 else 106, 39 if row != 2 else 42,
                 color, outline, False, 4.9)
    word('AI Setup', 2, 145, 127, 53, *HEADING)
    word('Press', 142, 145, 58, 28, '#bc162b', '#ffe53a', False, 5.2)
    word('PRESS START BUTTON', 214, 145, 234, 37, '#fffc85', '#652b00', False, 4.9)
    box('white', 215,189,156,22,11)
    gradient(217,191,152,18,[(0,'ff8f03'),(5,'ffd20a'),(18,'fff340')],9)
    box('#fffbc0', 383,186,38,28,13)
    gradient(385,188,34,24,[(0,'ffa5c0'),(3,'ff4b99'),(11,'e80066'),(19,'c20049'),(23,'781128')],11)
    return ui.finish(.43)


if __name__ == '__main__':
    card().save(ui.OUT / 'select_character.png')
    stamps().save(ui.OUT / 'select_stamps.png')
