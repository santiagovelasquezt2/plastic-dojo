"""Build the Whale Restaurant from the W1 projection. Run with Blender 4.3 -b -P.

Local modelling axes are right, down, toward the camera, in units of a W1
pixel at the group's anchor depth. No capture or source art is loaded.
"""
from collections import defaultdict
from math import cos, exp, pi, sin, tau
from pathlib import Path
import random

import bpy
from mathutils import Vector
import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parents[2] / 'assets/stages/whale_restaurant'
TEX = OUT / 'textures'
TEX.mkdir(exist_ok=True, parents=True)
rng = random.Random(924)
rand = rng.uniform
V = Vector
D = 15.0233438
batches = defaultdict(lambda: ([], [], [], []))


def textures():
    size = 512
    gen = np.random.default_rng(217)
    y, x = np.mgrid[:size, :size] / size

    def noise(w, h=None):
        h = h or w
        tile = gen.standard_normal((h, w)).astype('f')
        return np.array(Image.fromarray(np.tile(tile, (3, 3))).resize(
            (size, size), Image.Resampling.BICUBIC, box=(w, h, w*2, h*2)))

    def save(name, value):
        Image.fromarray(np.clip(value, 0, 255).astype('uint8')).save(TEX / (name+'.png'))

    # Grain runs along V. Distort rings around occasional knots.
    knot = np.exp(-((x-.35)/.11)**2-((y-.65)/.16)**2)
    g = x + .012*noise(6, 2) + .005*noise(22, 4) + (x-.35)*knot*1.2
    fibres = noise(96, 7)[np.arange(size)[:,None], (g*size).astype(int) % size]
    wood = 128 + 10*noise(14,4) + 6*noise(210,50) + 7*fibres - 23*np.maximum(0, fibres-1)
    save('timber', wood+6*np.sin(210*g)-31*knot)
    save('rock', 128+13*noise(5)+12*noise(17)+9*noise(48)+8*noise(220))
    save('enamel', 128+4*noise(8)+4*noise(24)+6*noise(140))
    chop = noise(34,160)
    save('water', 127+4*noise(7,19)+4*chop+3*noise(75,330)+24*np.maximum(0, chop-1.7))
    u, v = x*1000-180, y*520-260
    haze = noise(12,7)*2+noise(27)*1.4+noise(180)*.6
    stops = [-260,-15,65,104,150,174,194,260]
    rgb = [(81,50,21),(166,120,31),(178,129,31),(200,153,44),(240,199,92),
           (255,236,148),(243,226,150),(182,167,85)]
    sky = np.stack([np.interp(v, stops, c) for c in zip(*rgb)], 2)
    sun = np.exp(-((u-384)/135)**2-((v-139)/97)**2)
    right = np.clip((u-410)/163,0,1)
    sky += sun[:,:,None]*[66,78,104] + right[:,:,None]*[-55,-49,-41]
    sky += np.exp(-((u-143)/92)**2-((v-183)/32)**2)[:,:,None]*[12,12,12]
    sky += np.exp(-((u-215)/32)**2-((v-126)/25)**2)[:,:,None]*[-43,-49,-33]
    sky += np.exp(-((u-194)/86)**2-((v-129)/64)**2)[:,:,None]*[9,7,3]
    save('sky', sky+haze[:,:,None])


# Parametric grid primitives and vertex lighting follow build_stage_village.py.
def scale(c, k):
    return tuple(max(0, min(255, a*k)) for a in c)


def layer(distance):
    global depth, unit
    depth = distance
    unit = (1+depth/D)/38


def grid(mat, rows):
    points, uv, colors, faces = batches[mat]
    width = len(rows[0])
    for j, row in enumerate(rows):
        for i, ((x, y, z), u, v, c) in enumerate(row):
            k = len(points)
            # Blender Z up. glTF export converts to Godot Y up, camera at +Z.
            points.append(((x-320)*unit, depth-z*unit, 107/38+(180-y)*unit))
            uv.append((u, 1-v))
            colors.append((*c, 255))
            if j and i:
                faces.append((k-width-1, k-width, k, k-1))


def paint(c, p, n):
    if callable(c):
        return c(p, n)
    return scale(c, .74-.29*n.y+.16*n.x+.13*n.z)


def sweep(path, c, mat='rock', sides=12, rough=0, flatten=1):
    """Tapered limbs and turned metal, with a transported radial frame."""
    path = [V(p) for p in path]
    front = V((0, 0, 1))
    rows = []
    length = 0
    phase = rand(0, tau)
    for i, p in enumerate(path):
        a, b = path[max(i-1, 0)], path[min(i+1, len(path)-1)]
        if i:
            length += (p.xyz-a.xyz).length
        axis = (b.xyz-a.xyz).normalized()
        if abs(front.dot(axis)) > .99:
            front = V((0, 1, 0))
        right = axis.cross(front).normalized()
        front = right.cross(axis).normalized()
        slope = (b.w-a.w)/(b.xyz-a.xyz).length
        row = []
        for j in range(sides+1):
            ang = j*tau/sides
            ripple = rough*(sin(5*ang+phase+length*.02)+.48*cos(9*ang-phase)+.25*sin(13*ang))
            radial = right*sin(ang)+front*cos(ang)*flatten
            pos = p.xyz+radial*p.w*(1+ripple)
            n = (radial-axis*slope).normalized()
            row.append((pos, j/sides, length/84, scale(paint(c, pos, n), 1+1.7*ripple)))
        rows.append(row)
    grid(mat, rows)


def oval(center, radii, c, mat='rock', tilt=0, rough=0, sides=12, rings=7):
    w, h, d = radii
    phase = rand(0, tau)
    rows = []
    for j in range(rings+1):
        b = pi*(j/rings-.5)
        row = []
        for i in range(sides+1):
            a = tau*i/sides
            x, y, z = sin(a)*cos(b), sin(b), cos(a)*cos(b)
            k = 1+rough*(sin(a*3+b+phase)+.54*sin(7*a-b*3))*cos(b)
            n = V((x/w, y/h, z/d)).normalized()
            n.xy = (n.x*cos(tilt)-n.y*sin(tilt), n.y*cos(tilt)+n.x*sin(tilt))
            p = V(center)+V((x*w*cos(tilt)-y*h*sin(tilt), y*h*cos(tilt)+x*w*sin(tilt), z*d))*k
            row.append((p, i/sides, j/rings, scale(paint(c, p, n), k)))
        rows.append(row)
    grid(mat, rows)


def rod(a,b,r,c,mat='timber',end=None,sides=10):
    sweep([(*a,r),(*b,end if end is not None else r)],c,mat,sides)


def beam(a,b,width,thick,c,mat='timber',bevel=.65):
    """Bevelled plank with cut ends, grain along its long axis."""
    a,b = V(a),V(b)
    axis = (b-a).normalized()
    ref = V((0,0,1)) if abs(axis.z)<.9 else V((0,1,0))
    across = axis.cross(ref).normalized()
    front = across.cross(axis)
    w,h = width/2,thick/2
    r = min(bevel,w*.48,h*.48)
    contour = [(-w+r,h),(w-r,h),(w,h-r),(w,-h+r),(w-r,-h),(-w+r,-h),(-w,-h+r),(-w,h-r)]
    u0,v0 = rand(0,1),rand(0,1)
    for i,(x,y) in enumerate(contour):
        s,t = contour[(i+1)%8]
        n = (across*(y-t)+front*(s-x)).normalized()
        rows = []
        for center in (a,b):
            row = []
            for j,(l,m) in enumerate([(x,y),(s,t)]):
                p = center+across*l+front*m
                uv = (u0+j*((s-x)**2+(t-y)**2)**.5/38,v0+(center-a).length/85)
                row.append((p,*uv,paint(c,p,n)))
            rows.append(row)
        grid(mat,rows)
    for center,n in [(a,-axis),(b,axis)]:
        rows = []
        for y in (-h,h):
            row = []
            for x in (-w,w):
                p = center+across*x+front*y
                row.append((p,x/22,y/22,paint(c,p,n)))
            rows.append(row)
        grid(mat,rows)


def sea():
    layer(150)
    grid('sky',[[((u,v,0),i,j,(128,128,128)) for i,u in enumerate((-180,820))]
                for j,v in enumerate((-260,260))])
    # Horizontal surface from the horizon to well beyond the near pilings.
    layer(0)
    rows = []
    for j in range(100):
        v = 195+j*2.6
        k = 131/(v-180)
        row = []
        for i in range(201):
            u = i*7-380
            z = (1-k)*38*D
            x = (u-320)*k
            gleam = exp(-((u-136)/82)**2-((v-219)/41)**2)
            sun = exp(-((u-445)/87)**2-((v-343)/28)**2)+.64*exp(-((u-240)/78)**2-((v-342)/23)**2)
            sun += .7*exp(-((u-367)/55)**2-((v-326)/14)**2)
            sun += .55*exp(-((u-272)/48)**2-((v-327)/15)**2)
            shade = exp(-((u-305)/233)**8-((v-303)/22)**2)
            fade = exp(-(v-195)/64)
            rgb = (34+51*fade+102*gleam+81*sun,63+46*fade+95*gleam+72*sun,47+17*fade+23*gleam+19*sun)
            row.append(((320+x,311,z),x/320,z/310,scale(rgb,1-.69*shade)))
        rows.append(row)
    grid('water',rows)


def flower(x,y,r,z):
    rod((x+2,y+r*2.7,z-2),(x,y,z),r*.08,(41,45,20))
    for i in range(18):
        a = i*tau/18
        t = rand(.95,1.09)
        oval((x+r*.63*cos(a),y+r*.63*sin(a),z+rand(-1,0)),
             (r*.39*t,r*.116,1.3),scale((126,54,82),rand(.8,1.19)),
             'enamel',a,sides=8,rings=5)
    oval((x,y,z+1),(r*.27,r*.29,r*.2),(192,135,39),'enamel',rough=.07)


def shores():
    layer(10)
    oval((465,214,-7),(182,49,26),(56,46,30),rough=.085,sides=48)
    oval((192,223,0),(70,30,17),(63,56,29),rough=.09,sides=36)
    oval((517,215,9),(80,108,38),(52,47,25),rough=.055,sides=32,rings=21)
    for i in range(11):
        x = 467+i*9
        y = 105+.012*(x-520)**2
        oval((x,y+35,31),(16,39,13),scale((76,65,34),rand(.74,1)),rough=.09)
    flower(542,102,10,32)
    for x in [475,490,508,531]:
        beam((x,151,45),(x+rand(-7,7),233,45),4,3,(27,20,13))
    beam((467,154,48),(548,152,48),4,3,(31,26,16))
    layer(6)
    oval((649,227,0),(109,146,35),(27,24,16),tilt=.6,rough=.06,sides=32,rings=24)
    oval((178,265,3),(36,37,20),(44,44,25),rough=.1)
    flower(171,197,9,4)
    flower(447,198,13,12)
    layer(1.85)
    for x,y,w,h in [(407,258,27,25),(448,251,31,38),(489,251,32,50)]:
        oval((x,y+18,0),(w+15,h,12),(21,18,18),rough=.075)
    for x,y,w,h,a in [(397,261,27,12,-.5),(409,251,23,8,-.36),(432,240,15,9,.22),
                      (430,269,21,12,-.25),(455,256,16,9,.41),(467,229,23,12,-.24),
                      (490,250,12,10,-.52),(489,265,13,14,-.05),(493,228,13,9,-.28)]:
        def stone(p,n):
            side = .62-.47*n.y-.13*n.x
            return scale((76,69,62),side*max(.28,1-(x-411)*.007))
        beam((x-w*cos(a),y-w*sin(a),13),(x+w*cos(a),y+w*sin(a),13),
             h*1.65,14,stone,'rock',3.7)
        oval((x,y+3,16),(w,h,5),stone,'rock',a,rough=.1,sides=10)
    layer(.15)
    oval((77,288,0),(34,38,32),(39,35,20),rough=.09,sides=22)
    for x,y,w,h in [(81,256,26,6),(68,281,17,20),(88,300,20,11),(80,314,32,8)]:
        oval((x,y,19),(w,h,18),scale((57,48,35),rand(.75,1.14)),rough=.11)
    oval((94,294,33),(11,8,7),(74,60,49),rough=.16)
    oval((85,309,30),(19,5,8),(67,56,47),rough=.19)
    layer(-.65)
    oval((612,316,0),(101,63,28),(25,21,15),rough=.085,sides=32,rings=18)
    oval((646,243,-10),(53,80,11),(27,21,18),rough=.16)
    layer(-3.25)
    oval((625,349,0),(104,76,47),(22,19,16),tilt=.59,rough=.09)
    layer(-.65)
    flower(561,235,22,5)
    flower(644,190,14,9)
    layer(-4.55)
    oval((124,370,0),(55,26,46),(32,27,16),rough=.16)


def dock():
    layer(0)
    beam((117,296,18),(503,296,18),12,14,(21,13,14))
    beam((100,285,-24),(534,285,-24),4.2,4,(77,56,40))
    for i in range(35):
        x = 111+(i+.5)*395/35
        def board(p,n):
            key = .98+.15*cos((p.x-169)/63)
            return scale((115,87,65),key*t*(.38-.57*n.y-.12*n.z))
        t = rand(.86,1.08)
        beam((x,289,-25),(x+rand(-.7,.7),289,rand(32,37)),10.48,4,board,bevel=.84)
    for x,y,u,v in [(137,307,240,303),(240,307,305,309),(305,302,399,305),(399,305,480,303)]:
        beam((x,y-3,34),(u,v-3,34),3.9,4,(85,59,39))
    for x in (140,233,301,401,489):
        # Posts just in front of the deck, extending below water.
        u = 320+(x-320)*.928
        beam((u,rand(281,284),42),(u+rand(-4,4),323,42),8,8,(47,33,24))
    # Suspended boards. Leave the exact standing plane through each centre.
    shelves = [(10,87,151,6,(148,111,60),.05),
               (259,383,187,8,(129,107,69),.19),
               (463,532,215,6,(89,70,46),.16),
               (466,536,112,6,(83,60,41),.04)]
    for a,b,y,count,wood,tilt in shelves:
        w = (b-a)/count
        beam((a+7,y+4,-6),(b-6,y+4,-6),5,13,(38,27,19))
        for i in range(count):
            x = a+(i+.5)*w
            t = rand(.85,1.14)
            front = rand(10,15)
            beam((x,y+1.7-15*tilt,-15),(x+rand(-.8,.8),y+1.7+front*tilt,front),
                 w-.78,3.4,scale(wood,t))
    layer(.78)
    for x,y,u,v,c in [(16,71,63,295,(94,65,34)),(528,48,504,293,(62,42,22))]:
        def pole(p,n):
            g = .87-.31*n.x+.16*n.z-.48*(p.y-y)/(v-y)
            return scale(c,g)
        rod((x,y,0),(u,v,0),6.6,pole,end=7.3,sides=16)
        oval((x,y,0),(6.6,1.8,6.6),c,'timber',.2)
    for y in (128,145,162,255):
        x = 16+(y-71)*.21
        rod((x-1,y-3,0),(x,y+2,0),10,(92,67,35))
    for x,y,u,v,r,c in [(28,141,214,84,1.33,(252,209,119)),(390,82,512,183,.47,(170,135,66))]:
        rod((x,y,7),(u,v,7),r,c)
    for y in (134,137,140):
        oval((29,y,0),(8,1.2,8),(223,189,123),'timber',.09)


def wheel():
    layer(1.93)
    cx,cy = 329,247
    def point(a,r,z):
        return (cx+r*cos(a),cy+r*sin(a),z)
    def metal(p,n):
        glint = max(0,-.65*n.y+.74*n.x+.25*n.z)**24
        return scale((32,27,25),.78-.22*n.y+.18*n.z+glint*4.5)
    for radius,thick,z in [(49,5,0),(43,2,3),(50,1.1,5),(12,2.5,6)]:
        sweep([(*point(tau*i/64,radius,z),thick) for i in range(65)],metal,'enamel',10)
    for i in range(10):
        a = .18+i*tau/10
        rod(point(a,8,0),point(a,44,0),3.8,metal,'enamel',end=2.4)
        oval(point(a,44,5),(1.6,1.5,1.3),metal,'enamel')
    oval((cx,cy,4),(11,11,5),metal,'enamel')
    for i in range(9):
        oval((297+rand(0,64),rand(261,282),5),(12,9,6),(37,31,29),rough=.21)
    beam((295,261,15),(371,238,15),15,6,(39,32,29))
    beam((307,255,19),(350,242,19),4,3,(27,22,20))
    for x,y in [(301,253),(369,231)]:
        beam((x,y,21),(x+9,285,21),6,6,(42,34,30))
        oval((x+1,y+6,25),(1.1,1.1,1),(130,103,81),'enamel')
    layer(.55)
    for x in (267,375):
        beam((x,188,0),(x+rand(-3,3),288,0),4,5,(38,26,21))


def letters():
    # Raised strokes on the weathered fascia.
    strokes = {
        'R': ['08005061635404','3468'],
        'E': ['60000868','0454'], 'S':['600004646808'],
        'T':['0060','3038'], 'A':['083068','1555'],
        'U':['000617586660'],'N':['08006860']
    }
    for i,letter in enumerate('RESTAURANT'):
        for line in strokes[letter]:
            path = []
            for j in range(0,len(line),2):
                u = 178+i*7.25+int(line[j])*.87
                v = 151+int(line[j+1])*.88-(u-178)*.039
                path.append((u,v,9,rand(.38,.69)))
            sweep(path,(153,126,93),'enamel',6)


def store():
    layer(3.35)
    beam((175,230,-14),(272,230,-14),115,20,(26,19,17))
    for i in range(12):
        x = 179+i*7.7
        beam((x,186,0),(x+rand(-1,1),266,0),7.35,5,scale((69,44,31),rand(.68,1.1)))
    beam((220,200,4),(220,244,4),24,4,(39,25,20))
    for x in (211,217,224,230):
        beam((x,202,7),(x,242,7),5.6,2,(43,27,20))
    for x in (207,234):
        beam((x,198,8),(x,245,8),3,3,(69,45,34))
    for y in (199,242,250,278):
        beam((176,y,9),(265,y,9),6,6,(46,29,20))
    beam((137,263,-1),(193,263,-1),12,20,(102,77,46))
    for x in (163,177,263):
        beam((x,203,4),(x,275,4),3,3,(34,23,16))
    beam((157,208,4),(183,205,4),3,13,(79,59,32))
    for x in [197,241]:
        beam((x-22,266,14),(x+21,266,14),18,8,(62,48,34),'rock',2)
    for i in range(7):
        rod((161+4*i,251,3),(161+4*i,256,3),2,(56,43,26))
    # Two tubs and the translucent green bottle by the door (W3).
    for x in (196,245):
        rod((x,256,13),(x,243,13),6,(66,49,36),end=8)
        for y in (246,253):
            rod((x,y,13),(x,y+1.6,13),8,(36,29,26),'enamel')
    sweep([(196,244,14,4),(196,234,14,4),(196,229,14,2),(196,224,14,1.6),
           (196,222,14,2)],(101,103,66),'enamel')
    oval((195,234,18),(.65,3,.6),(216,211,152),'enamel')
    for x in [240,249,252]:
        rod((245,245,13),(x,rand(233,239),13),2,(126,119,91),'enamel',end=.6)
    beam((169,187,6),(263,187,6),7,17,(31,22,19))
    for i in range(12):
        x = 175+i*7.5
        rod((x+4,169,-4),(x,185,14),4.55,scale((52,37,29),rand(.77,1.2)),end=4.1)
        oval((x,185,14),(3.9,2,1.4),(38,27,24),'timber')
    beam((171,188,17),(262,188,17),2,2,(72,48,34))
    beam((172,175,-10),(255,175,-10),21,6,(30,20,13))
    layer(2.95)
    oval((215,145,0),(25,19,5),(98,68,47),'timber',sides=32)
    beam((174,157,4),(256,154,4),27,7,(89,60,44))
    for y in [144,168]:
        beam((174,y,8),(256,y-3,8),1.4,2,(142,110,76))
    for x in (191,241):
        rod((x,138,10),(x,172,10),.95,(135,105,69))
    letters()


def tower():
    layer(2.8)
    beam((260,190,-17),(388,190,-17),187,19,(18,14,13))
    beam((321,83,-15),(384,58,-15),42,21,(24,16,13))
    for i in range(13):
        x = 265+9.55*i
        y = 88-max(0,x-288)*.54
        k = rand(.8,1.09)
        def siding(p,n):
            glow = min(1,max(0,(p.y-79)/86))
            light = (.42+.7*glow)*k*(.82+.17*n.z-.14*n.x)
            if 305<p.x<350 and 151<p.y<172:
                light *= .6
            return scale((49+65*glow,29+71*glow,21+36*glow),light)
        for a,b in [(y,135),(135,165),(165,183)]:
            beam((x+(185-a)*.041,a,0),(x+(185-b)*.041,b,0),8.95,4,siding)
    for x in (265,383):
        beam((x+1,100 if x==265 else 40,3),(x,278,3),10,11,(43,28,20))
    beam((388,177,-1),(431,226,-1),6,7,(40,27,19))
    beam((260,188,0),(386,188,0),13,20,(29,21,15))
    beam((260,190,9),(386,190,9),24,13,(24,18,15))
    # Four recessed lights with a timber sill and cantilevered slats.
    beam((327,97,5),(327,147,5),39,6,(32,20,15))
    beam((327,101,10),(327,142,10),30,4,(16,11,11))
    for x in (314,327,340):
        beam((x+1,101,13),(x,143,13),1.4,2,(110,89,62))
    for y in (101,122,141):
        beam((313,y,13),(341,y+.7,13),1.7,2,(91,73,53))
    for x in (311,322,333,344):
        beam((x,151,6),(x,154,28),9.8,5.8,(117,91,54))
    for x in (310,344):
        beam((x,151,22),(x,170,4),3,4,(42,29,19))
    # Narrow board reading 功夫 beside the window.
    beam((368,72,7),(366,136,7),21,5,(98,68,42))
    for y in (74,135):
        beam((356,y,10),(377,y+1,10),1.4,2,(128,91,57))
        for x in (359,374):
            oval((x,y-2,11),(.9,.9,.8),(190,143,88),'enamel')
    for coords in [[(361,82),(367,82)],[(364,82),(363,94)],[(359,96),(367,92)],
                   [(368,85),(374,85),(373,98),(370,97)],[(371,79),(369,92),(365,98)],
                   [(361,111),(372,112)],[(359,117),(374,118)],
                   [(367,106),(366,117),(364,122),(360,126)],[(367,117),(373,126)]]:
        sweep([(x,y,10.5,rand(.65,1.04)) for x,y in coords],(188,143,92),'enamel',7)
    # Bracket and tapered glass street lamp.
    sweep([(386,104,0,1.8),(394,100,0,1.5),(401,101,0,1.5),(403,105,0,1)],(55,39,22))
    sweep([(402,76,0,.3),(402,81,0,7.3),(402,84,0,7),(402,97,0,4.4),
           (402,101,0,1.6)],(69,51,30),'enamel')
    rod((402,85,0),(402,94,0),6.95,(206,174,119),'enamel',end=5.9)
    for i in range(6):
        a = tau*i/6
        rod((402+7*cos(a),83,7*sin(a)),(402+6*cos(a),96,6*sin(a)),.8,(49,36,25))
    rod((279,105,11),(279,119,11),3.6,(130,82,56),'enamel')
    for i in range(3):
        beam((230+7*i,101+5*i,1),(275,101+5*i,1),13,10,(35,24,19))
    # Sweep the deep curved roof and fascia along the W1 eave.
    def roof_point(i):
        return 212+191*i,84+25*i-98*i*i+5*sin(5*i),12
    for i in range(27):
        x,y,z = roof_point(i/27)
        u,v,_ = roof_point((i+1)/27)
        beam((x,y+10,0),(u+.4,v+10,0),20,22,(23,18,17))
        beam((x,y+5,11),(x+3,y+15,11),2.4,3,(47,37,28))
        beam((x,y+18,10),(u+.6,v+18,10),5,7,(38,29,22))
        beam((x,y-1,-16),(x,y+1,14),8.2,4,(68,50,32))
    for delta,r,c in [(2,4,(60,45,31)),(-1,1.5,(174,151,102)),(15,1.2,(59,45,35))]:
        sweep([(x,y+delta,15,r) for x,y,z in [roof_point(i/40) for i in range(41)]],c,'timber')


def whale():
    layer(4.0)
    for x in (253,320):
        beam((x,40,0),(x,86,0),9,10,(44,32,20))
    for y in (54,61,68):
        beam((244,y,0),(337,y,0),6,7,(75,52,28))
    def glaze(p,n):
        # Bronze underside and cool specular patches on the curved shoulder.
        light = .64-.33*n.y+.23*n.z-.24*max(0,n.y)
        glow = exp(-((p.x-255)/41)**2-((p.y-37)/14)**2)
        sheen = exp(-((p.x-287-.52*(p.y-24))/13)**2-((p.y-24)/16)**2)
        sheen += exp(-((p.x-351)/22)**2-((p.y-29)/9)**2)
        sheen += exp(-((p.x-398)/12)**2-((p.y+4)/11)**2)
        sheen *= 1.15+.1*sin(2*p.x+p.y)
        rim = max(0,-n.y)**18
        return tuple(min(255, a*light+b*glow+c*sheen+d*rim) for a,b,c,d in
                     [(105,83,91,66),(93,81,135,61),(55,35,185,53)])
    # Asymmetric head, narrow peduncle and twin flukes.
    path = [(150,13,.2),(151,13,18),(153,13,23),(159,14,25),(173,16,26),
            (204,21,29),(232,22,33),(267,22,33),(301,22,29),(324,26,20),
            (347,26,15),(364,22,12),(380,14,10),(394,3,8),(401,-6,2)]
    rows = []
    for x,y,r in path:
        row = []
        for j in range(41):
            a = j*tau/40
            n = V((min(0,(x-159)/11),sin(a),cos(a))).normalized()
            p = V((x,y+r*sin(a),r*.87*cos(a)))
            row.append((p,j/40,x/110,glaze(p,n)))
        rows.append(row)
    grid('enamel',rows)
    for x,y,w,h,a in [(391,-10,17,6,1.1),(407,5,18,6,.36)]:
        oval((x,y,1),(w,h,8),glaze,'enamel',a,sides=28,rings=14)
    # Eye set into the flank, lower jaw and small teeth along its edge.
    oval((216,40,22),(10,5,2),(59,46,26),'enamel',-.16)
    oval((216,40,24),(5,3.2,1.6),(33,24,16),'enamel')
    oval((217,39,25.4),(.87,.97,.6),(244,221,167),'enamel')
    sweep([(166,69,0,1),(170,69,0,3),(201,64,0,4.5),(227,59,0,8),
           (251,49,0,8)],(150,114,63),'enamel',24,flatten=1.65)
    for i in range(10):
        x,y = 174+4*i,65-i*.94
        rod((x,y,3),(x,y-2,3),1.15,(160,126,72),'enamel',end=.08)
    sweep([(235,52,23,1),(239,54,23,5),(254,55,24,9),(261,57,24,7),
           (262,58,23,1)],glaze,'enamel',16,flatten=.75)
    oval((316,50,15),(16,15,6),(43,35,21),'enamel')
    for y in (44,51,58):
        beam((302,y,22),(331,y,22),1.2,2,(150,138,99),'enamel')


def basket():
    # W1 and W2 goal. Kept separate from the permanent stage for other modes.
    layer(0)
    def glaze(p,n):
        spot = exp(-((p.x-132)/14)**2-((p.y-274)/13)**2)
        return scale((174,133,84),.73-.29*n.y+.46*spot)
    rows = []
    for y,r in [(287,0),(287,15),(284,19),(278,24),(266,27),(266,25),
                (276,21),(283,14),(283,0)]:
        row = []
        for i in range(49):
            a = i*tau/48
            p = V((137+r*cos(a),y,.82*r*sin(a)))
            row.append((p,i/48,(y-266)/24,glaze(p,V((cos(a),.2,sin(a))))))
        rows.append(row)
    grid('basket',rows)
    sweep([(137+27*cos(i*tau/48),266,22*sin(i*tau/48),1.1)
           for i in range(49)],(199,156,97),'basket',10)


def export():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name, (points, uv, colors, faces) in batches.items():
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(points, [], faces)
        mesh.uv_layers.new().data.foreach_set('uv', np.asarray(uv,'f')[np.ravel(faces)].ravel())
        color = mesh.color_attributes.new(name='Light',type='FLOAT_COLOR',domain='POINT')
        color.data.foreach_set('color', (np.asarray(colors,'f')/255).ravel())
        mesh.color_attributes.active_color = color
        mesh.shade_smooth()
        mesh.update()
        bpy.context.collection.objects.link(bpy.data.objects.new(name, mesh))
    bpy.ops.export_scene.gltf(filepath=str(OUT/'whale_restaurant.glb'),export_format='GLB',
        export_materials='NONE',export_vertex_color='ACTIVE',export_animations=False,
        export_cameras=False,export_lights=False,export_yup=True)


textures()
sea()
shores()
whale()
tower()
store()
wheel()
dock()
basket()
export()
