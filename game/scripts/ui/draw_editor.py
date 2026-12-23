"""Character Editor sheet, in 1280x720 reference units. Reads no images."""
import numpy as np
from PIL import Image, ImageFilter
import draw_ui as ui
from draw_ui import box, oval, line, poly, gradient, word, S

ui.FONT.update({
    'E': (11, '11,2 2,2 2,28 11,28|2,14 10,14'),
    'x': (11, '2,6 9,30|9,6 2,30'),
    'w': (17, '2,6 4,28 6,28 9,10 11,28 13,28 15,6'),
    '*': (10, '5,0 5,12|0,3 10,9|0,9 10,3')
})


def shell():
    ui.shell(editor=True)
    word('Character Editor', 507, 34, 256, 47, '#740017', 'white', True, 4.6)
    return ui.finish(.64)


def blister():
    # Raised transparent lip, cool inner bounce and dark recessed corners.
    y, x = np.mgrid[:524, :376]
    u, v = 188-abs(x-187.5), 262-abs(y-261.5)
    d = np.minimum(u, v+9)
    corner = (u<42) & (v<33)
    d[corner] = 42-np.hypot(42-u,33-v)[corner]
    stops = [0,11,14,19,20,22,23,25,27,29,31,32,33,36,40,47,67,116,170]
    colors = ['a8ad77','9da98b','9bb5cd','b4cce9','e5ffff','90b2d2',
              '7898b8','bbd4ee','92b4dc','c6dffa','789ec1','f2ffff','aeceed',
              '668bb1','759ac0','648bb0','628bb0','5e87ac','5c85aa']
    shade = 1.6*np.cos((x+y)*.031)+10*(y/524)**3
    shade += 38*np.exp(-((d-28)/1.5)**2)
    shade += 145*np.exp(-((u-43+.55*(v-33))/1.6)**2-((v-33)/5)**2)
    shade += 8*np.exp(-((v-4)/4)**2)
    shade -= 27*np.exp(-((d-14)/1.8)**2)
    rgb = np.stack([np.interp(d,stops,ch)+shade for ch in zip(*(bytes.fromhex(c) for c in colors))],2)
    a = np.clip((14-np.hypot(np.maximum(14-u,0), np.maximum(14-v,0)))*2,0,1)
    a *= np.interp(d,[0,14,17],[.93,.94,1])
    return Image.fromarray(np.dstack((rgb.clip(0,255),255*a)).astype('uint8')).filter(ImageFilter.GaussianBlur(.52))


def tabs(sheet):
    ui.begin(640, 90)
    oval('white', 46, 39, 17, 21)
    oval('white', 46, 53, 12, 17)
    for x in [30,62]:
        oval('white', x, 44, 3, 5)
    poly('white', 120,25, 128,21, 137,24, 145,21, 154,25, 167,64, 154,68,
         146,47, 146,61, 126,61, 126,47, 118,68, 105,64)
    oval('white', 228, 47, 10, 13)
    box('white', 223, 48, 10, 23, 2)
    for i,h in enumerate([26,21,18,24]):
        box('white', 217+6*i, h, 4, 46-h, 2)
    line('white', 5, 235, 53, 244, 34)
    poly('white', 308,24, 326,24, 329,44, 328,63, 325,70, 321,66, 317,38, 312,66, 308,70, 305,62, 305,44)
    poly('white', 392,34, 405,36, 404,38, 414,45, 435,51, 437,57, 430,61, 419,61,
         405,56, 388,54, 384,49, 391,43)
    line('white', 5, 469,38, 520,46, 527,41)
    for x,y in [(484,44),(512,47)]:
        oval('white', x,y+4,11,10)
    oval('white', 590, 44, 15, 18)
    oval('white', 590, 53, 25, 9)
    tile = ui.canvas.crop((550*S,0,630*S,90*S)).rotate(23)
    ui.canvas.paste(tile,(550*S,0))
    alpha = ui.finish().getchannel('A')
    for i in range(7):
        a = alpha.crop((i*91,0,i*91+90,90))
        for active in (0,1):
            size = 94 if active else 82
            mask = Image.new('L',(110,100))
            mask.paste(a.resize((size,size)),((110-size)//2,(100-size)//2))
            stamp = Image.new('RGBA',mask.size)
            stamp.paste('white' if active else '#ffff94',mask=mask.filter(ImageFilter.MaxFilter(9 if active else 7)))
            ramp = np.linspace([255,183 if active else 211,0],[255,16 if active else 123,0],100)
            stamp.paste(Image.fromarray(ramp.astype('uint8')[:,None,:]).resize(mask.size),mask=mask)
            sheet.alpha_composite(stamp.filter(ImageFilter.GaussianBlur(1.1)),(i*110,720+active*100))



def face_print(index):
    """Paint the loose heads on the existing 0–1 cylindrical face UVs."""
    y, x = np.mgrid[:256, :256]
    x = abs(x-128)
    fine = index in (1, 3)
    skin = ['bc865e', 'f1e4d8', '875239', 'e9bd97', 'a47143'][index]
    rgb = np.tile(np.array(list(bytes.fromhex(skin)), float), (256,256,1))

    def glaze(color, amount):
        pigment = np.frombuffer(bytes.fromhex(color), dtype='uint8')
        rgb[:] += (pigment-rgb) * np.clip(amount, 0, 1)[:,:,None]

    def spot(u, v, w, h):
        return np.exp(-((x-u)/w)**2 - ((y-v)/h)**2)

    # Brow ridge, eye sockets, cheek planes and pinched folds either side
    # of the nose. The paper-white and ochre variants carry less brow ink.
    glaze('491216', .4*spot(41,170,14,26) + .46*spot(22,226,14,22))
    glaze('260e0a', .45*spot(10,148,7,28) + .7*spot(3,178,12,6))
    glaze('fff0c7', .42*spot(4,165,6,5) + .32*spot(27,151,12,6) + .24*spot(0,226,12,6))
    glaze('1a0606', .82*spot(22,126,19,17) + .37*spot(4,120,7,17))
    glaze('160401', .82*spot(6,173,4,3) + .48*spot(0,214,13,3))
    if not fine:
        for v in (81,91,99):
            glaze('663819', .25*spot(14,v+.012*(x-17)**2,16,2))
        glaze('2e1007', .38*spot(15+.31*(y-177),191,2.3,16))
    rgb += np.random.default_rng(index).normal(0, 3, (256,256,1))
    ui.begin(256, 256)
    ui.canvas.paste(Image.fromarray(rgb.clip(0,255).astype('uint8')).resize(ui.canvas.size))
    for side in (-1,1):
        def detail(c, *coords):
            poly(c, *(128+v*side if i%2 == 0 else v for i,v in enumerate(coords)))
        if fine:
            detail('#351014', 6,114, 22,97, 29,98, 40,112, 25,103)
        else:
            detail('#170805', 3,111, 8,111, 29,94, 41,95, 30,104, 5,124)
        detail('#100607', 6,137, 16,123, 26,121, 39,116, 28,132, 18,139)
        detail('#f9e3c6', 9,134, 18,128, 28,126, 21,135, 16,136)
        oval('#160906',128+side*18,131,4,6)
        oval('white',128+side*16,129,1.1,1.6)
        detail('#471b15', 10,139, 21,139, 33,133, 21,143)
        detail('#a71a2d' if fine else '#4d1c12', 0,195, 5,192, 18,201, 7,209, 0,210)
        detail('#190800', 0,199, 6,198, 18,201, 6,202, 0,202)
        detail('#f08b92' if fine else '#cd8861', 0,204, 9,204, 6,207, 0,207)
    return ui.finish(.6)


def main():
    for i in range(5):
        face_print(i).save(ui.OUT / f'portrait_{i}.png')
    sheet = Image.new('RGBA',(1280,1490))
    sheet.paste(shell())
    sheet.paste(blister(),(904,720))
    tabs(sheet)
    ui.begin(900, 560)
    # Lock tile, folded lower-right corner and clear mark.
    for x in [0,138]:
        for dx, c in [(4,'#f4b60d'),(3,'#efae08'),(1,'#d78b00')]:
            box(c,x+8+dx,8+dx,118,101,18)
        box('#ffed35',x+7,8,118,101,16)
        gradient(x+8,8,118,101,[(0,'ffe614'),(93,'ffc600' if not x else 'ffef00')],16)
    box((0,0,0,0),94,85,40,31)
    poly('#cb7d03',92,87,128,85,124,98,111,109,103,112,89,112)
    poly('#ffce00',90,84,126,82,116,96,94,109,87,109)
    poly('#ffec17',88,109,94,93,110,89,125,79,108,95,98,96)
    line('#fff239',2,97,94,111,89,125,79)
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
        line('#9e9b87',1.5,x+5,10,x+13,9,x+53,9,x+58,11)
        word('LR'[i]+'1',x+19,18,25,23)
    oval('#767064',475,28,17,17)
    oval('#060514',475,29,16,16)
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
    box('#951d12',662,12,26,56,12)
    box('#fffad9',658,8,28,58,13)
    gradient(660,10,24,54,[(0,'ff65a0'),(9,'ef006f'),(41,'de0062'),(55,'78012b')],12)
    line('#ff90c6',2,663,27,663,20,666,15,670,13)
    line('#670023',2,682,19,682,54,679,60,675,62)
    sheet.alpha_composite(ui.finish(.87),(0,924))
    # Keep the measured case, backing and controls independent. The small
    # banks below preserve the original pixel grid at 720p.
    sheet.crop((0,0,1280,720)).save(ui.OUT/'editor.png')
    sheet.crop((904,720,1280,1244)).save(ui.OUT/'case.png')
    tabs_image = Image.new('RGBA', (440,400))
    tabs_image.paste(sheet.crop((0,720,440,920)))
    tabs_image.paste(sheet.crop((440,720,770,920)), (0,200))
    tabs_image.save(ui.OUT/'tabs.png')
    controls = sheet.crop((0,924,500,1040))
    controls.save(ui.OUT/'controls.png')
    words = Image.new('RGBA', (488,496))
    words.paste(sheet.crop((498,924,694,994)))
    for i in range(5):
        words.paste(sheet.crop((134*i,1044,134*i+126,1134)), (i%3*134,70+i//3*90))
    words.paste(sheet.crop((663,1041,885,1083)), (265,0))
    for i in range(3):
        words.paste(sheet.crop((244*i,1140,244*i+236,1232)), (i%2*244,250+i//2*92))
    words.save(ui.OUT/'editor_words.png')
    rewards = Image.new('RGBA', (280,410))
    for i in range(3):
        rewards.paste(sheet.crop((282*i,1246,282*i+278,1336)), (0,92*i))
    rewards.paste(sheet.crop((0,1348,540,1480)).resize((280,132)), (0,278))
    rewards.save(ui.OUT/'rewards.png')


if __name__ == "__main__":
    main()
