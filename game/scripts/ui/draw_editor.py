"""Character Editor sheet, in 1280x720 reference units. Reads no images."""
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
import draw_ui as ui
from draw_ui import box, oval, line, poly, gradient, word, S

ui.FONT.update({
    'E': (11, '11,2 2,2 2,28 11,28|2,14 10,14'),
    'x': (11, '2,6 9,30|9,6 2,30'),
    'w': (17, '2,6 4,28 6,28 9,10 11,28 13,28 15,6'),
    '*': (10, '5,0 5,12|0,3 10,9|0,9 10,3')
})


def shell():
    ui.begin(1280, 720)
    box('white', 0, 0, 1280, 720)
    box('#fff7ef', 11, 9, 1260, 706, 25)
    gradient(23, 19, 1236, 685, [(0,'fff900'), (70,'fff200'), (78,'ffe003'),
        (110,'fffc00'), (550,'ffcd00'), (608,'ffb500'), (619,'ff7900'),
        (638,'ffbe00'), (685,'fffb00')], 17)
    gradient(49, 96, 1182, 535, [(0,'ffdc00'), (5,'ffff20'), (56,'fff900'),
        (237,'ffe600'), (422,'ffce00'), (525,'ffbd00'), (535,'ffaa00')], 11)
    y, x = np.mgrid[:530, :1180]
    edge = np.minimum(x, 1179-x)
    rays = (np.cos(32*np.arctan2(y-232, x-590)) > .15) * 12
    light = 99*np.exp(-edge/9) + rays*np.exp(-((x-590)/460)**2)
    ui.canvas.paste('#ffff9d', (50*S, 100*S), Image.fromarray(light.astype('uint8')).resize((1180*S, 530*S)))
    line('#ffff84', 1.7, 267, 94, 1000, 94)
    ui.logo()
    word('Character Editor', 506, 34, 258, 47, '#740017', 'white')
    return ui.finish(.64)


def blister():
    # Raised transparent lip, cool inner bounce and dark recessed corners.
    y, x = np.mgrid[:524, :376]
    u, v = 188-abs(x-187.5), 262-abs(y-261.5)
    d = np.minimum(u, v+19)
    corner = (u<54) & (v<35)
    d[corner] = 54-np.hypot(54-u,35-v)[corner]
    stops = [0,11,14,19,20,22,23,25,27,29,31,32,33,36,40,47,67,116,170]
    colors = ['a8ad77','9da98b','9bb5cd','b4cce9','e5ffff','90b2d2',
              '7898b8','bbd4ee','92b4dc','c6dffa','789ec1','f2ffff','aeceed',
              '668bb1','759ac0','648bb0','628bb0','5e87ac','5981a8']
    shade = 3*np.cos((x+y)*.031)+10*(y/524)**3
    shade += 71*np.exp(-((d-40)/1.4)**2)*corner
    rgb = np.stack([np.interp(d,stops,ch)+shade for ch in zip(*(bytes.fromhex(c) for c in colors))],2)
    a = np.clip((14-np.hypot(np.maximum(14-u,0), np.maximum(14-v,0)))*2,0,1)
    a *= np.interp(d,[0,14,17],[.72,.85,1])
    return Image.fromarray(np.dstack((rgb.clip(0,255),255*a)).astype('uint8')).filter(ImageFilter.GaussianBlur(.68))


def tabs(sheet):
    ui.begin(640, 90)
    oval('white', 46, 39, 19, 23)
    oval('white', 46, 53, 15, 21)
    for x in [26,66]:
        oval('white', x, 44, 4, 7)
    poly('white', 120,25, 128,21, 137,24, 145,21, 154,25, 167,64, 154,68,
         146,47, 146,66, 126,66, 126,47, 118,68, 105,64)
    oval('white', 228, 47, 12, 16)
    box('white', 220, 48, 15, 24, 2)
    for i,h in enumerate([26,21,18,24]):
        box('white', 216+6*i, h, 4.8, 46-h, 2)
    line('white', 6, 236, 53, 246, 33)
    poly('white', 304,21, 330,21, 332,39, 329,70, 321,70, 317,38, 312,70, 305,70, 302,39)
    poly('white', 392,28, 405,30, 404,38, 414,45, 435,51, 437,57, 430,61, 419,61,
         405,56, 388,54, 384,49, 388,43)
    line('white', 5, 469,35, 527,42)
    for x,y in [(484,44),(512,47)]:
        oval('white', x,y,11,11)
    oval('white', 590, 44, 15, 18)
    oval('white', 590, 53, 25, 9)
    tile = ui.canvas.crop((550*S,0,630*S,90*S)).rotate(23)
    ui.canvas.paste(tile,(550*S,0))
    alpha = ui.finish().getchannel('A')
    for i in range(7):
        a = alpha.crop((i*91,0,i*91+90,90))
        for active in (0,1):
            size = 105 if active else 80
            mask = Image.new('L',(110,100))
            mask.paste(a.resize((size,size)),((110-size)//2,(100-size)//2))
            stamp = Image.new('RGBA',mask.size)
            stamp.paste('white',mask=mask.filter(ImageFilter.MaxFilter(9 if active else 7)))
            ramp = np.linspace([255,203,0],[255,52 if active else 119,0],100)
            stamp.paste(Image.fromarray(ramp.astype('uint8')[:,None,:]).resize(mask.size),mask=mask)
            sheet.alpha_composite(stamp.filter(ImageFilter.GaussianBlur(.6)),(i*110,720+active*100))


def main():
    sheet = Image.new('RGBA',(1280,1490))
    sheet.paste(shell())
    sheet.paste(blister(),(904,720))
    tabs(sheet)
    ui.begin(900, 560)
    # Lock tile, folded lower-right corner and clear mark.
    for x in [0,138]:
        box('#db9506',x+9,10,118,101,16)
        gradient(x+8,8,118,101,[(0,'ffe614'),(93,'ffc600' if not x else 'ffef00')],16)
    box((0,0,0,0),92,85,38,30)
    poly('#c07c05',92,87,127,85,121,98,104,111,90,111)
    poly('#ffce00',90,84,126,82,116,96,94,109,87,109)
    poly('#ffec17',88,109,94,85,125,79,107,91,98,95)
    for c,r in [('#ffe733',2),('#ffa900',0)]:
        oval(c,66,49,11+r,13+r)
        box(c,51-r,52-r,30+2*r,21+2*r,4)
    oval('#ffda0d',66,48,7,9)
    box('#ffda0d',59,48,14,4)
    for c,w in [('white',18),('#eb0005',11)]:
        for sign in [-1,1]:
            line(c,w,205-sign*20,39,205+sign*20,79)
    for i in range(2):
        x = 283+85*i
        gradient(x,8,63,36,[(0,'817878'),(6,'272527'),(30,'100e14'),(36,'383334')],8)
        word('LR'[i]+'1',x+18,18,26,19)
    oval('#060514',475,28,17,17)
    line('#eb00df',2.6,466,19,484,19,484,37,466,37,466,18)
    for i in range(5):
        for j in range(2):
            word('Custom '+str(i+1)+('*' if i==0 else ''), i*134+2,120+48*j,
                 118 if i==0 else 103,37, '#ff8800' if j else 'white')
    word('*Challenge Character', 666,121,214,34,'#790018','white')
    for i, (label,w) in enumerate([('Back',62),('Save and Exit',168),('Exit without saving',216)]):
        for j in range(2):
            word(label, 118+i*244-w//2, 220+48*j,w,36, '#ff8800' if j else 'white')
    word('Rewards',504,15,136,44,'#740017','white')
    for i,medal in enumerate(['Silver','Gold','Plastic']):
        for j in range(2):
            word(('Challenge 2' if j else 'Tutorial')+': '+medal, 282*i,325+46*j,
                 (254 if j else 212) + (12 if i==2 else 0),38,'#740017','white')
    gradient(0,424,540,132,[(0,'fff930'),(5,'fff200'),(126,'ffb111'),(132,'ff8d00')],14)
    gradient(660,10,28,56,[(0,'ff65a0'),(9,'ef006f'),(41,'de0062'),(55,'78012b')],12)
    sheet.alpha_composite(ui.finish(.58),(0,924))
    sheet.save(ui.OUT/'editor.png')


if __name__ == "__main__":
    main()
