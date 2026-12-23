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
from mathutils.bvhtree import BVHTree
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
    wood = 128 + 14*noise(14,4) + 9*noise(210,50) + 11*fibres - 32*np.maximum(0, fibres-1)
    save('timber', wood+11*np.sin(210*g)-38*knot+34*np.maximum(0,noise(58,13)-1.12))
    save('rock', 128+17*noise(5)+16*noise(17)+15*noise(48)+14*noise(220))
    # Worn lacquer with patches of chalky oxidation and chips.
    enamel = 128+4*noise(8)+6*noise(24)+6*noise(140)
    chips = noise(69,45)+.7*noise(168)
    save('enamel', enamel+33*np.maximum(0,chips-1.82)-22*np.maximum(0,-chips-1.6))
    # Channels encode long swells, short wavelets and the broken light on crests.
    chop = noise(34,109)
    save('water', np.stack([128+47*noise(9,26), 128+58*chop,
                            177*np.maximum(0, chop+.6*noise(77,185)-1.19)], 2))
    u, v = x*1000-180, y*520-260
    haze = noise(12,7)*3+noise(27)*1.9+noise(180)*.6
    stops = [-260,-15,65,104,150,174,194,260]
    rgb = [(68,54,24),(154,111,40),(164,120,36),(153,116,41),(202,168,99),
           (230,210,144),(212,196,123),(171,161,89)]
    sky = np.stack([np.interp(v, stops, c) for c in zip(*rgb)], 2)
    sun = np.exp(-((u-370)/140)**2-((v-128)/102)**2)
    right = np.clip((u-410)/163,0,1)
    sky += sun[:,:,None]*[51,62,77] + right[:,:,None]*[-17,-3,-4]
    sky += np.exp(-((u-143)/95)**2-((v-178)/33)**2)[:,:,None]*[12,10,14]
    sky += np.exp(-((u-215)/30)**2-((v-126)/25)**2)[:,:,None]*[-57,-62,-42]
    sky += np.exp(-((u-194)/86)**2-((v-129)/64)**2)[:,:,None]*[9,7,3]
    sky += np.exp(-((u-224)/81)**2-((v-77)/70)**2)[:,:,None]*[37,40,34]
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
    for j in range(79):
        v = 195+j*3
        k = 131/(v-180)
        row = []
        for i in range(121):
            u = i*12-380
            z = (1-k)*38*D
            x = (u-320)*k
            gleam = exp(-((u-136)/82)**2-((v-219)/41)**2)
            sun = exp(-((u-455)/100)**2-((v-343)/28)**2)+.64*exp(-((u-240)/78)**2-((v-342)/23)**2)
            sun += .7*exp(-((u-367)/55)**2-((v-326)/14)**2)
            sun += .55*exp(-((u-272)/48)**2-((v-327)/15)**2)
            shade = exp(-((u-305)/233)**8-((v-307)/20)**2)
            fade = exp(-(v-195)/59)
            bounce = exp(-((u-49)/77)**2-((v-286)/33)**2)
            # Broken reflection of the vat and dark bank beyond the last post.
            shade += .56*exp(-((u-84)/39)**2-((v-320)/14)**2)
            shade += .39*exp(-((u-523)/52)**2-((v-319)/35)**2)
            rgb = (36+39*fade+86*gleam+68*sun+19*bounce,
                   60+39*fade+84*gleam+66*sun+20*bounce,
                   45+19*fade+29*gleam+23*sun+6*bounce)
            row.append(((320+x,311,z),x/320,z/310,scale(rgb,1-.72*shade)))
        rows.append(row)
    grid('water',rows)


def flower(x,y,r,z):
    rod((x+2,y+r*2.7,z-2),(x,y+r*.54,z-3),r*.054,(41,45,20))
    # The petal edges and defocus are evaluated in flower-local UVs.
    grid('flowers', [[((x+(i-.5)*r*2.8,y+(j-.5)*r*2.8,z),i,j,(r*10,0,0))
                      for i in range(2)] for j in range(2)])


def worn(c):
    """Warm upper-left edge light, pitted faces and occluded undersides."""
    def finish(p,n):
        rim = max(0,-.5*n.x-.83*n.y+.25*n.z)**8
        grit = .07*sin(3.1*p.x+p.y)*cos(1.8*p.z-p.y)
        ao = 1-.57*max(0,n.y)
        return scale(c,(.73-.30*n.y+.12*n.z+.75*rim+grit)*ao)
    return finish


def shores():
    layer(10)
    oval((465,214,-7),(182,49,26),(56,46,30),rough=.085,sides=48)
    oval((195,222,0),(70,29,17),(59,49,25),rough=.09,sides=36)
    oval((515,211,9),(75,110,38),(40,36,25),rough=.055,sides=32,rings=21)
    for i in range(11):
        x = 467+i*9
        y = 103+.016*(x-519)**2
        oval((x,y+35,31),(16,39,13),scale((56,51,32),rand(.74,1)),rough=.09)
    layer(6)
    oval((649,227,0),(109,146,35),(32,29,26),tilt=.6,rough=.06,sides=32,rings=24)
    oval((178,265,3),(36,37,20),(44,44,25),rough=.1)
    flower(171,197,9,4)
    flower(447,198,13,12)
    layer(1.85)
    for x,y,w,h in [(407,258,27,25),(448,251,31,38),(489,251,32,50)]:
        oval((x,y+18,0),(w+15,h,12),(21,18,18),rough=.075)
    for x,y,w,h,a in [(397,261,27,12,-.5),(409,251,23,8,-.36),(432,240,15,9,.22),
                      (430,269,21,12,-.25),(455,256,16,9,.41),(467,229,23,12,-.24),
                      (490,250,12,10,-.52),(489,265,13,14,-.05),(493,228,13,9,-.28)]:
        stone = worn(scale((73,69,64),max(.44,1-(x-411)*.006)))
        # Recess the body behind a chipped, uneven leading face.
        z = rand(8,15)
        beam((x-w*cos(a),y-w*sin(a),z),(x+w*cos(a),y+w*sin(a),z),
             h*1.43,12,stone,'rock',4.1)
        oval((x,y+1,z+3),(w*.92,h*1.04,9),stone,'rock',a,rough=.18,sides=10)
    layer(.15)
    oval((77,288,0),(34,38,32),worn((38,35,26)),rough=.09,sides=22)
    for x,y,w,h in [(81,256,26,6),(68,281,17,20),(88,300,20,11),(80,314,32,8)]:
        oval((x,y,19),(w,h,18),worn(scale((54,48,37),rand(.74,1.08))),rough=.13)
    oval((94,294,33),(11,8,7),worn((62,58,50)),rough=.16)
    oval((85,309,30),(19,5,8),worn((67,61,55)),rough=.19)
    sweep([(80+25*cos(i*tau/32),255-2*cos(i*tau/32),18+17*sin(i*tau/32),1.3)
           for i in range(33)],worn((87,74,50)),'timber',8)
    for a in (-1,1):
        beam((79+a*22,255,27),(79+a*28,298,26),3.3,4,worn((57,46,30)))
    layer(-.65)
    oval((609,301,0),(102,57,28),(23,21,19),rough=.085,sides=32,rings=18)
    oval((646,243,-10),(53,80,11),(27,21,18),rough=.16)
    layer(-3.25)
    oval((625,334,0),(103,69,47),(19,17,17),tilt=.59,rough=.09)
    layer(-.65)
    flower(560,235,21,5)
    layer(-4.55)
    oval((112,379,0),(48,25,46),(32,27,16),rough=.16)


def dock():
    layer(0)
    beam((117,296,18),(503,296,18),12,14,(21,13,14))
    beam((100,285,-24),(511,285,-24),4.2,4,(77,56,40))
    for i in range(35):
        x = 111+(i+.5)*395/35
        def board(p,n):
            key = .98+.15*cos((p.x-169)/63)
            seam = abs(p.x-x)/5.24
            edge = max(0,-.68*n.x-.73*n.y)**10
            light = .46-.56*n.y-.15*n.z+.55*edge
            return scale((116,88,70),key*t*light*(1-.15*seam))
        t = rand(.86,1.08)
        beam((x,289,-25),(x+rand(-.7,.7),289,rand(32,37)),10.48,4,board,bevel=.84)
    for x,y,u,v in [(137,307,240,303),(240,307,305,309),(305,302,399,305),(399,305,480,303)]:
        beam((x,y-3,34),(u,v-3,34),3.9,4,(85,59,39))
    for x in (140,233,301,401,489):
        # Posts just in front of the deck, extending below water.
        u = 320+(x-320)*.928
        beam((u,rand(281,284),42),(u+rand(-4,4),323,42),8,8,(47,33,24))
    # Suspended boards. Leave the exact standing plane through each centre.
    pole_depth = .78
    right_pole = (528,48,501,293)
    shelves = [(10,87,151,6,(137,102,57),.05),
               (259,383,187,8,(129,107,69),.19),
               (463,532,215,6,(89,70,46),.16),
               (466,536,112,6,(83,60,41),.04)]
    for a,b,y,count,wood,tilt in shelves:
        w = (b-a)/count
        right = a > 450
        beam((a+7,y+4,-6),(b-6,y+4,-6),5,13,worn((40,32,24)))
        if right:
            # Convert the post anchor from its projected layer to dock units.
            x0,y0,x1,y1 = right_pole
            post = x0+(x1-x0)*(y+21-y0)/(y1-y0)
            k = 1+pole_depth/D
            anchor = (320+(post-320)*k,180+(y+21-180)*k,-38*pole_depth)
            for tip in (a+9,b-7):
                beam(anchor,(tip,y+4,-9),3.7,5,worn((57,42,29)))
            beam((a+4,y+5,1),(b-4,y+4,1),3,4,worn((60,44,31)))
        for i in range(count):
            x = a+(i+.5)*w
            t = rand(.81,1.12)
            front = rand(9,16)
            color = scale(wood,t)
            beam((x,y+1.7-15*tilt,-15),(x+rand(-1.3,1.3),y+1.7+front*tilt,front),
                 w-.86,3.4,worn(color) if right else color)
    layer(pole_depth)
    for x,y,u,v,c,r in [(16,71,63,295,(94,68,39),6.8),(*right_pole,(55,39,25),5.6)]:
        def pole(p,n):
            g = .82-.28*n.x+.16*n.z-.49*(p.y-y)/(v-y)
            return scale(c,g+.36*max(0,-.93*n.x+.36*n.z)**12)
        rod((x,y,0),(u,v,0),r,pole,end=r+.6,sides=16)
        oval((x,y,0),(r,1.8,r),c,'timber',.2)
    rod((521,115,0),(518,142,0),6.3,(19,16,16),end=6.5)
    for y in (128,145,162,255):
        x = 16+(y-71)*.21
        rod((x-1,y-3,0),(x,y+2,0),10,worn((89,65,38)))
    # Overlapping turns around the leaning mast and a single taut guy line.
    for i,y in enumerate((132,135,138,141,251,254,257)):
        x = 16+(y-71)*.21
        sweep([(x+8*cos(t),y-1.5*cos(t)+.6*sin(t+i),8*sin(t),1.55)
               for t in (j*tau/20 for j in range(21))],
              worn((138,115,73) if i<4 else (91,69,39)),'timber',8)
    rod((28,141,7),(214,84,7),1.33,(219,178,97))


def wheel():
    layer(1.93)
    cx,cy = 329,247
    def point(a,r,z):
        return (cx+r*cos(a),cy+r*sin(a),z)
    def metal(p,n):
        glint = max(0,-.65*n.y+.74*n.x+.25*n.z)**19
        edge = max(0,-.56*n.x-.79*n.y+.25*n.z)**12
        ao = 1-.5*exp(-((p.y-260+.31*(p.x-295))/11)**2)
        return scale((35,31,30),ao*(.77-.24*n.y+.15*n.z+glint*2.6+edge*.73))
    for radius,thick,z in [(49,5,0),(43,2,3),(50,1.1,5),(12,2.5,6)]:
        sweep([(*point(tau*i/64,radius,z),thick) for i in range(65)],metal,'enamel',10)
    for i in range(10):
        a = .18+i*tau/10
        rod(point(a,8,0),point(a,44,0),3.8,metal,'enamel',end=2.4)
        oval(point(a,44,5),(1.4,1.3,1.3),worn((63,52,42)),'enamel')
    oval((cx,cy,4),(11,11,5),metal,'enamel')
    # Thin reflected strip on the upper right iron rim, visible in W3.
    sweep([(*point(-.99+i*.05,51,5.8),.58*sin(i*pi/13)+.04) for i in range(14)],
          (151,132,107),'enamel',7)
    for i in range(9):
        oval((297+rand(0,64),rand(261,282),5),(12,9,6),(37,31,29),rough=.21)
    beam((295,261,15),(371,238,15),15,6,worn((42,36,33)))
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
    def emboss(p,n):
        return scale((159,135,106),.71-.62*n.y-.12*n.x+.11*n.z+.16*sin(1.9*p.x+p.y))
    for i,letter in enumerate('RESTAURANT'):
        for line in strokes[letter]:
            path = []
            for j in range(0,len(line),2):
                u = 178+i*7.55+int(line[j])*.92
                v = 151.5+int(line[j+1])*.97-(u-178)*.039+.63*sin(u*2.4)
                path.append((u,v,10,rand(.53,.89)))
            sweep([(x+.43,y+.85,9,r*1.24) for x,y,z,r in path],(51,36,26),'enamel',7)
            sweep(path,emboss,'enamel',8)


def store():
    layer(3.35)
    beam((175,230,-14),(272,230,-14),115,20,(26,19,17))
    for i in range(12):
        x = 179+i*7.7
        beam((x,186,0),(x+rand(-1,1),266,0),7.35,5,scale((73,55,42),rand(.68,1.1)))
    beam((220,200,4),(220,244,4),24,4,(45,33,26))
    for x in (211,217,224,230):
        beam((x,202,7),(x,242,7),5.6,2,(44,32,24))
    for x in (207,234):
        beam((x,198,8),(x,245,8),3,3,(69,45,34))
    for y in (199,242,250,278):
        beam((176,y,9),(265,y,9),6,6,(48,34,27))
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
           (196,222,14,2)],(117,124,86),'enamel')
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
    # Layer the convex wooden arch behind the lip of the inset sign.
    oval((215,144,0),(25,17,5),worn((88,70,52)),'timber',sides=32)
    for radius,z,c in [(1.9,4,(64,48,32)),(.82,5,(177,149,105))]:
        sweep([(215-24*cos(t),144-16*sin(t),z,radius)
               for t in (j*pi/28 for j in range(29))],worn(c),'timber',8)
    def fascia(p,n):
        light = .89+.5*exp(-((p.x-173)/32)**2)-.21*n.y
        return scale((90,72,56),light)
    beam((173,157,4),(256,154,4),28,7,fascia)
    for y in (144,168):
        beam((174,y,8),(256,y-3,8),2.2,2,worn((146,126,98)))
    for x in (175,254):
        y = 144-(x-174)*.039
        beam((x,y,8),(x+.8,y+24,8),1.8,2,worn((120,97,68)))
    for x in (190,240):
        rod((x,138,11),(x+1,172,11),1.05,worn((126,109,83)))
        for y in (144,166):
            oval((x,y,12),(1.45,1.45,1),worn((158,131,92)),'enamel')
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
            light = (.43+.78*glow)*k*(.82+.17*n.z-.14*n.x)
            if 305<p.x<350 and 151<p.y<172:
                light *= .6
            return scale((47+65*glow,33+69*glow,24+34*glow),light)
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
    beam((369,74,7),(366,136,7),19,5,worn((93,71,48)))
    for x in (360.5,377.5):
        beam((x,74,10),(x-3,136,10),1,1.6,worn((88,63,42)))
    for y,x in ((75,369),(135,366)):
        beam((x-9,y,10),(x+9,y+1,10),1.45,2,worn((136,105,68)))
        for offset in (-6,6):
            oval((x+offset,y+2 if y==75 else y-2,11),(.9,.9,.8),(190,157,105),'enamel')
    for coords in [[(361,82),(367,82)],[(364,82),(363,94)],[(359,96),(367,92)],
                   [(368,85),(374,85),(373,98),(370,97)],[(371,79),(369,92),(365,98)],
                   [(361,111),(372,112)],[(359,117),(374,118)],
                   [(367,106),(366,117),(364,122),(360,126)],[(367,117),(373,126)]]:
        sweep([(369-.05*(y-74)+.82*(x-366.5),y,10.5,rand(.62,.97))
               for x,y in coords],worn((163,140,98)),'enamel',8)
    # Bracket and tapered glass street lamp.
    sweep([(386,104,0,1.8),(394,100,0,1.5),(401,101,0,1.5),(403,105,0,1)],(55,39,22))
    sweep([(402,76,0,.3),(402,81,0,7.3),(402,84,0,7),(402,97,0,4.4),
           (402,101,0,1.6)],(69,51,30),'enamel')
    rod((402,85,0),(402,94,0),6.55,(184,161,113),'enamel',end=5.9)
    for i in range(6):
        a = tau*i/6
        rod((402+7*cos(a),83,7*sin(a)),(402+6*cos(a),96,6*sin(a)),.8,(49,36,25))
    rod((279,105,11),(279,119,11),3.15,(116,77,54),'enamel')
    for y in (105,117):
        rod((279,y,11),(279,y+1.8,11),3.7,(61,44,36),'enamel')
    oval((278,111,14),(.7,2,.8),(229,183,108),'enamel')
    for i in range(3):
        beam((230+7*i,101+5*i,1),(275,101+5*i,1),13,10,(35,24,19))
    # Sweep the deep curved roof and fascia along the W1 eave.
    def roof_point(i):
        return 212+191*i,84+22*i-91*i*i+4*sin(5*i),12
    for i in range(27):
        x,y,z = roof_point(i/27)
        u,v,_ = roof_point((i+1)/27)
        beam((x,y+10,0),(u+.4,v+10,0),20,22,(23,18,17))
        beam((x,y+5,11),(x+3,y+15,11),2.4,3,(47,37,28))
        beam((x,y+18,10),(u+.6,v+18,10),5,7,(38,29,22))
        beam((x,y-1,-16),(x,y+1,14),8.2,4,(68,50,32))
    for delta,r,c in [(2,4,(53,46,41)),(-1,1.5,(148,136,117)),(15,1.2,(59,45,35))]:
        sweep([(x,y+delta,15,r) for x,y,z in [roof_point(i/40) for i in range(41)]],c,'timber')


def whale():
    layer(4.0)
    for x in (253,320):
        beam((x,40,0),(x,92,0),9,10,(44,32,20))
    beam((248,54,0),(338,54,0),14,19,(32,24,17))
    for y in (59,66,73):
        beam((244,y,0),(337,y,0),6,7,worn((67,48,29)))
    def glaze(p,n):
        # Cool softbox reflection across the blue-grey shoulder. Retain the
        # reflected sunset on the throat and a dark contact band on the belly.
        light = .72-.22*n.y+.23*n.z-.45*max(0,n.y)
        glow = exp(-((p.x-248)/46)**2-((p.y-40)/15)**2)
        sheen = exp(-((p.x-294-.48*(p.y-30))/21)**2-((p.y-30)/16)**2)
        sheen += exp(-((p.x-356)/26)**2-((p.y-35)/11)**2)
        sheen += exp(-((p.x-401)/16)**2-((p.y+2)/11)**2)
        sheen += .14*exp(-((p.x-279)/56)**2-((p.y-14)/22)**2)
        sheen *= .88+.15*sin(p.x*.84+p.y*1.7)+.1*sin(p.y*2.04)
        rim = max(0,-n.y)**18 + .66*exp(-((p.x-369)/42)**2-((p.y-32)/5)**2)
        return tuple(min(255, a*light+b*glow+c*sheen+d*rim) for a,b,c,d in
                     [(104,79,76,69),(98,78,106,66),(66,35,142,56)])
    # Extend the head left and deepen the belly, keeping the tip at the eave.
    path = [(146,15,.2),(147,15,18),(149,15,24),(155,16,26),(172,18,27),
            (203,22,30),(232,24,34),(259,24,35),(273,24,35),(283,24,34),
            (291,24,33),(302,25,31),(324,28,22),(347,28,16),(364,23,12),
            (380,15,10),(394,3,8),(401,-6,2)]
    rows = []
    # Extra samples along the polished shoulder break up the painted reflection.
    profile = []
    for a,b in zip(path,path[1:]):
        steps = max(1,round((b[0]-a[0])/3))
        profile.extend(V(a).lerp(V(b),i/steps) for i in range(steps))
    for x,y,r in profile+[path[-1]]:
        row = []
        for j in range(41):
            a = j*tau/40
            n = V((min(0,(x-155)/11),sin(a),cos(a))).normalized()
            p = V((x,y+r*sin(a),r*.87*cos(a)))
            row.append((p,j/40,x/110,glaze(p,n)))
        rows.append(row)
    grid('enamel',rows)
    for x,y,w,h,a in [(391,-10,17,6,1.1),(407,5,18,6,.36)]:
        oval((x,y,1),(w,h,8),glaze,'enamel',a,sides=28,rings=14)
    # Eye set into the flank, lower jaw and small teeth along its edge.
    oval((217,41,24),(8,4,2),(59,46,26),'enamel',-.16)
    oval((217,41,26),(4,3.2,1.6),(33,24,16),'enamel')
    oval((218,40,27.4),(.87,.97,.6),(244,221,167),'enamel')
    def jaw(p,n):
        return scale((140,113,68),.78-.54*n.y-.19*n.z+.32*max(0,-n.y))
    sweep([(164,70,0,1),(169,69,0,3),(201,63,0,4.5),(227,59,0,8),
           (251,50,0,8)],jaw,'enamel',24,flatten=1.65)
    for i in range(10):
        x,y = 174+4*i,65-i*.96
        rod((x,y,6),(x,y-2.6,6),1.25,(182,151,98),'enamel',end=.08)
    sweep([(234,50,23,1),(239,51,23,5),(252,54,24,9),(261,51,24,7),
           (262,49,23,1)],lambda p,n: scale(glaze(p,n),.85-.21*n.y),'enamel',16,flatten=.75)
    oval((316,49,20),(16,15,6),(43,35,21),'enamel')
    for y in (44,51,58):
        beam((302,y,27),(331,y,27),1.2,2,(150,138,99),'enamel')


def basket():
    # W1 and W2 goal. Kept separate from the permanent stage for other modes.
    layer(0)
    def glaze(p,n):
        spot = exp(-((p.x-130)/14)**2-((p.y-274)/12)**2)
        rim = max(0,-n.y-.2*n.x)**9
        ao = 1-.52*max(0,(p.y-279)/8)
        return scale((165,132,83),ao*(.68+.49*spot+.51*rim-.12*n.x))
    rows = []
    outer = [(287,0),(287,15),(284,19),(278,24),(270,26),(266,27)]
    inner = [(266,25),(269,24),(276,21),(283,14),(283,0)]
    for y,r in outer+inner:
        row = []
        for i in range(49):
            a = i*tau/48
            p = V((137+r*cos(a),y,.82*r*sin(a)))
            shade = glaze(p,V((cos(a),.2,sin(a))))
            if len(rows) >= len(outer):
                shade = scale(shade,.59+.27*min(1,(y-266)/7))
            row.append((p,i/48,(y-266)/24,shade))
        rows.append(row)
    grid('basket',rows)
    sweep([(137+27*cos(i*tau/48),266,22*sin(i*tau/48),1.25)
           for i in range(49)],glaze,'basket',12)


def contact_shadows():
    # Bake short rays toward the sky and camera into the existing vertex light.
    # The removable bowl receives occlusion but never darkens an empty dock.
    solids = ('rock','timber','enamel')
    vertices, quads = [], []
    for name in solids:
        points, _, _, faces = batches[name]
        base = len(vertices)
        quads.extend(tuple(i+base for i in face) for face in faces)
        vertices.extend(points)
    tree = BVHTree.FromPolygons(vertices, quads)
    rays = [V((cos(a),-.7+sin(a),.55)).normalized() for a in (i*tau/12 for i in range(12))]
    for name in (*solids,'basket'):
        points, _, colors, _ = batches[name]
        for i,point in enumerate(points):
            # Only the lower dock, rubble, wheel and vat are in this pass.
            if point[2] > 2.6 or abs(point[1]) > 4:
                continue
            p = V(point)
            blocked = 0
            for ray in rays:
                distance = tree.ray_cast(p+ray*.005,ray,.29)[3]
                if distance is not None:
                    blocked += 1-distance/.29
            colors[i] = (*scale(colors[i][:3],1-.52*blocked/len(rays)),255)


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
contact_shadows()
export()
