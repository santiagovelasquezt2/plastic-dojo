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
    chop = noise(24,89)
    save('water', np.stack([128+59*noise(12,36), 128+76*chop,
                            214*np.maximum(0, chop+.62*noise(69,147)-1.21)], 2))
    u, v = x*1000-180, y*520-260
    haze = noise(12,7)*3+noise(27)*1.9+noise(180)*.6
    stops = [-260,-15,65,104,150,174,194,260]
    rgb = [(68,54,24),(153,113,41),(162,122,38),(158,122,41),(205,174,100),
           (230,210,144),(212,196,123),(171,161,89)]
    sky = np.stack([np.interp(v, stops, c) for c in zip(*rgb)], 2)
    sun = np.exp(-((u-370)/140)**2-((v-128)/102)**2)
    right = np.clip((u-410)/163,0,1)
    sky += sun[:,:,None]*[52,65,91] + right[:,:,None]*[-18,-8,-6]
    sky += np.exp(-((u-143)/95)**2-((v-178)/33)**2)[:,:,None]*[16,18,14]
    sky += np.exp(-((u-215)/30)**2-((v-126)/25)**2)[:,:,None]*[-57,-62,-42]
    sky += np.exp(-((u-194)/86)**2-((v-129)/64)**2)[:,:,None]*[9,7,3]
    sky += np.exp(-((u-232)/88)**2-((v-77)/70)**2)[:,:,None]*[37,40,34]
    sky += np.exp(-((u-58)/127)**2-((v-8)/54)**2)[:,:,None]*[7,3,0]
    save('sky', sky+.72*haze[:,:,None])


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
            sun = .88*exp(-((u-455)/100)**2-((v-348)/29)**2)+.74*exp(-((u-240)/78)**2-((v-342)/23)**2)
            sun += .7*exp(-((u-367)/55)**2-((v-326)/14)**2)
            sun += .55*exp(-((u-272)/48)**2-((v-327)/15)**2)
            shade = exp(-((u-305)/233)**8-((v-307)/20)**2)
            fade = exp(-(v-195)/59)
            bounce = exp(-((u-49)/77)**2-((v-286)/33)**2)
            # Broken reflection of the vat and dark bank beyond the last post.
            shade += .56*exp(-((u-84)/39)**2-((v-320)/14)**2)
            shade += .39*exp(-((u-523)/52)**2-((v-319)/35)**2)
            # Reeds of broken reflected shadow below the deck and pilings.
            for post in (140,233,301,401,489):
                shade += .21*exp(-((u-post-3*sin(v*1.3))/8)**2-((v-326)/18)**2)
            shade += .21*exp(-((u-310)/204)**8-((v-318)/9)**2)
            shade += .34*exp(-((u-80)/42)**2-((v-317)/12)**2)
            rgb = (36+38*fade+104*gleam+68*sun+19*bounce,
                   58+36*fade+101*gleam+66*sun+20*bounce,
                   49+6*fade+39*gleam+25*sun+6*bounce)
            row.append(((320+x,311,z),x/320,z/310,scale(rgb,1-.70*min(1.25,shade))))
        rows.append(row)
    grid('water',rows)


def flower(x,y,r,z,focus=1):
    rod((x+2,y+r*2.7,z-2),(x,y+r*.54,z-3),r*.054,(41,45,20))
    # The petal edges and defocus are evaluated in flower-local UVs.
    grid('flowers', [[((x+(i-.5)*r*2.8,y+(j-.5)*r*2.8,z),i,j,(r*10*focus,0,0))
                      for i in range(2)] for j in range(2)])


def worn(c):
    """Warm upper-left edge light, pitted faces and occluded undersides."""
    def finish(p,n):
        rim = max(0,-.5*n.x-.83*n.y+.25*n.z)**8
        grit = .07*sin(3.1*p.x+p.y)*cos(1.8*p.z-p.y)
        ao = 1-.57*max(0,n.y)
        return scale(c,(.73-.30*n.y+.12*n.z+.75*rim+grit)*ao)
    return finish


def bluff():
    # A raked ridge with offsets between strata. Stack the upper ledges
    # behind the flower and let their clefts open toward the water.
    layer(5.4)
    profile = [(514,213),(543,190),(571,170),(585,153),(610,135),
               (620,124),(639,112),(650,97),(685,92),(744,124)]
    rows = []
    for j in range(22):
        row = []
        for i in range(4*(len(profile)-1)+1):
            a = min(i//4,len(profile)-2)
            t = i/4-a
            x,y = V(profile[a]).lerp(V(profile[a+1]),t)
            step = j*8
            cleft = sin(i*1.35+.22*j)+.68*cos(i*2.24-j*.33)
            ledge = sin(j*1.57+i*.44)
            z = -8+min(21,step*.58)+4*cleft+4*ledge
            moss = max(0,cos(.24*i+j*.21))**2
            light = (.65+.22*cleft+.30*ledge+rand(-.13,.13))
            light *= .58+.62*exp(-(step/26)**2)
            color = scale((40+12*moss,37+16*moss,38-10*moss),light)
            row.append(((x+5*sin(j*.6+i*.19),y+step+rand(-3,3),z),i/16,j/12,color))
        rows.append(row)
    grid('rock',rows)


def cobble(center,radii,tilt,c):
    # Rounded fracture planes with asymmetric shoulders and lichen in the light.
    def rounded(t):
        return t/max(.01,abs(t))**.39
    w,h,d = radii
    phase = rand(0,tau)
    rows = []
    for j in range(9):
        b = pi*(j/8-.5)
        row = []
        for i in range(17):
            a = tau*i/16
            x,y,z = (rounded(t) for t in (sin(a)*cos(b),sin(b),cos(a)*cos(b)))
            chip = .12*sin(3*a+b+phase)+.074*cos(5*a-4*b)
            k = 1+chip*cos(b)
            u,v = x*w*k,y*h*k
            p = V(center)+V((u*cos(tilt)-v*sin(tilt),v*cos(tilt)+u*sin(tilt),z*d*k))
            moss = max(0,-y)*(.5+.5*cos(6*x+phase+2*y))
            light = max(.12,.64-.45*y-.18*x+.14*z+chip+rand(-.15,.15))
            tint = (c[0]+9*moss,c[1]+13*moss,c[2]-6*moss)
            row.append((p,i/10+phase,j/11,scale(tint,light)))
        rows.append(row)
    grid('rock',rows)


def retaining_wall():
    layer(1.85)
    # Recess the backing into the bank. Interlock stones across the courses.
    oval((454,273,-13),(82,40,15),(21,18,18),tilt=-.19,rough=.05)
    for x,y,w,h,z,angle in [
        (389,274,13,18,5,-.32),(407,277,13,9,6,.08),(431,276,15,12,8,-.12),
        (457,272,12,10,5,-.28),(482,273,15,12,7,.06),(502,270,9,15,3,-.21),
        (393,257,16,8,4,-.45),(407,254,9,11,8,-.39),(423,255,12,8,6,-.19),
        (443,250,13,9,5,.35),(463,252,10,12,4,-.27),(488,249,17,10,6,-.41),
        (420,244,12,8,7,-.26),(437,236,9,7,4,.25),(458,237,14,9,5,-.18),
        (479,228,14,10,4,-.12),(497,232,9,13,4,.18),(448,226,16,5,2,-.12)]:
        light = rand(.8,1.17)*(.27+.78*exp(-((x-419)/39)**2))
        cobble((x,y,z),(w,h,rand(7,10)),angle,scale((64,60,58),light))


def shores():
    layer(10)
    oval((465,214,-7),(182,49,26),(56,46,30),rough=.085,sides=48)
    sweep([(119,226,0,2),(128,225,0,8),(143,217,0,16),(174,215,0,22),
           (205,213,0,24),(250,217,0,22)],(72,67,36),rough=.19,sides=22)
    # Fluted karst outcrop. Keep the sunny broken crown above the platform
    # and let the shaded clefts run down behind the masonry.
    oval((512,224,9),(70,111,38),(52,45,28),rough=.078,sides=32,rings=21)
    for i in range(12):
        x = 469+i*8
        y = 116+.020*(x-512)**2+rand(-6,5)
        z = 25+rand(0,9)
        c = scale((76,68,46),rand(.77,1.12))
        def moss(p,n):
            return scale(c,(1.06-.67*min(1,(p.y-y)/105))*(.84-.32*n.y-.36*n.x+.13*sin(p.x*.43)))
        sweep([(x,y,z,1),(x,y+6,z,7),(x-6,y+31,z,13),
               (x-4,193,z,11),(x-16,251,z,19)],moss,rough=.15)
    oval((537,106,14),(6,6,3),(125,79,61),'enamel')
    oval((510,97,11),(7,6,3),(126,73,56),'enamel')
    layer(6)
    oval((178,265,3),(36,37,20),(44,44,25),rough=.1)
    # This distant bloom is largely eclipsed by the awning in W1.
    oval((176,195,4),(8,6,4),(118,68,72),'enamel')
    bluff()
    layer(4.5)
    flower(646,190,16,0,.31)
    layer(4.8)
    flower(450,198,14,0,.94)
    retaining_wall()
    layer(.15)
    def lichen(p,n):
        stain = .79+.21*cos(.34*p.x+.17*p.y)+.12*sin(.41*p.z)
        return scale((77,68,44),stain*(.9-.38*n.y-.007*(p.y-254)))
    sweep([(80,254,0,.3),(80,255,0,24),(78,264,0,28),(78,297,0,30),
           (78,313,0,32)],lichen,sides=24,rough=.085)
    for x,y,w,h in [(62,277,11,19),(94,269,11,15),(82,308,29,9),(64,299,12,12)]:
        oval((x,y,17),(w,h,15),lichen,rough=.17)
    beam((55,255,8),(104,254,8),2,11,worn((82,71,47)),'rock')
    # Squat carved stone lion with a flared muzzle, ears, paws and plinth.
    stone = worn((63,57,45))
    beam((85,312,31),(117,310,31),6,13,stone,'rock',2)
    oval((101,303,30),(12,9,8),stone,rough=.09)
    oval((101,294,33),(10,8,8),stone,rough=.08)
    for side in (-1,1):
        oval((101+side*7,289,34),(3,3,3),stone,tilt=side*.42)
        oval((101+side*6,307,37),(4,2,5),stone,rough=.1)
        oval((101+side*4,294,40),(1.6,1.4,1),(22,19,16))
        rod((101+side,293,41),(101+side*6,291,39),1.35,stone,'rock')
    oval((101,297,40),(6,3,3),worn((71,64,51)),rough=.09)
    oval((101,295,43),(2,1.5,1),(36,31,25))
    # Shadowed, overlapping spurs, stepping back from the right deck.
    oval((532,274,-31),(33,50,18),(25,24,21),rough=.12)
    layer(-3.25)
    def bank(p,n):
        moss = max(0,sin(.11*p.x+.06*p.y)+.5*sin(.31*p.z))
        light = .57-.49*n.y-.27*n.x+.36*sin(.32*p.x+.12*p.y)
        return scale((26+8*moss,24+13*moss,25-5*moss),light)
    for x,y,w,h,angle in [(549,301,38,31,-.13),(571,300,25,37,-.27),
                          (607,297,33,46,.42),(642,275,39,58,.41),
                          (655,320,60,45,.31)]:
        oval((x,y,0),(w,h,21),bank,tilt=angle,rough=.16,sides=22,rings=12)
    layer(-2.7)
    # Separate tapered rays radiate past a soft translucent central disc.
    for i in range(18):
        a = i*tau/18+.036*sin(i*11)
        oval((562+14.4*cos(a),235+14.4*sin(a),-2),(rand(7.3,10.3),1.75,1.6),
             scale((157,139,125),rand(.84,1.17)),'enamel',a,sides=8,rings=4)
    flower(562,235,21.5,0,.52)
    layer(-4.55)
    for x,y,w,h in [(108,357,23,16),(128,360,18,18),(152,367,25,14),(144,350,4,11)]:
        oval((x,y,0),(w,h,14),worn((40,37,28)),rough=.16)


def dock():
    layer(0)
    beam((117,296,18),(503,296,18),12,14,(21,13,14))
    beam((100,285,-24),(511,285,-24),4.2,4,(77,56,40))
    for i in range(35):
        x = 111+(i+.5)*395/35
        def board(p,n):
            key = .98+.23*cos((p.x-169)/63)
            seam = abs(p.x-x)/5.24
            edge = max(0,-.68*n.x-.73*n.y)**10
            light = .4-.68*n.y-.17*n.z+.59*edge
            return scale((120,92,67),key*t*light*(1-.24*seam))
        t = rand(.78,1.19)
        beam((x,289,-25),(x+rand(-1,1),289+rand(-.55,.55),rand(29,39)),rand(9.8,10.7),4,board,bevel=.84)
    for x,y,u,v in [(137,307,240,303),(240,307,305,309),(305,302,399,305),(399,305,480,303)]:
        beam((x,y-3,34),(u,v-3,34),3.4,4,(86,71,56))
    for x in (140,233,301,401,489):
        # Posts just in front of the deck, extending below water.
        u = 320+(x-320)*.928
        top = rand(283,286)
        beam((u,top,42),(u+rand(-5,5),323,42),9.5,10,worn((39,32,26)))
        beam((u-5,top+2,42),(u+5,top+2,42),3.5,10,worn((54,42,28)))
    # Suspended boards. Leave the exact standing plane through each centre.
    pole_depth = .78
    right_pole = (523,48,496,293)
    shelves = [(10,87,151,6,(137,102,57),.05),
               (259,383,187,8,(121,100,65),.19),
               (463,532,215,6,(89,70,46),.16),
               (466,536,112,6,(83,60,41),.04)]
    for a,b,y,count,wood,tilt in shelves:
        right = a > 450
        lower = right and y == 215
        slope = .062 if lower else 0
        if lower:
            # Overhang the uphill edge and keep the midpoint at lane height.
            a -= 5
            b -= 5
            beam((b-12,y+3,-4),(b+5,y+4,-4),4,11,worn(wood))
        w = (b-a)/count
        beam((a+7,y+4-26*slope,-6),(b-6,y+4+26*slope,-6),4 if right else 5,13,worn((40,32,24)))
        if right:
            # Convert the post anchor from its projected layer to dock units.
            x0,y0,x1,y1 = right_pole
            post = x0+(x1-x0)*(y+21-y0)/(y1-y0)
            k = 1+pole_depth/D
            anchor = (320+(post-320)*k,180+(y+21-180)*k,-38*pole_depth)
            for tip in (a+11,b-7):
                beam(anchor,(tip,y+4,-9),3 if lower else 2.1,4,worn((43,32,22)))
            beam((a+4,y+4-29*slope,1),(b-4,y+4+29*slope,1),3,4,worn((48,36,24)))
        for i in range(count):
            x = a+(i+.5)*w
            t = rand(.81,1.12)
            front = rand(9,16)
            color = scale(wood,t*(.78 if lower else 1))
            row = y+1.7+slope*(x-(a+b)/2)
            gap = 1.95 if lower else .86
            beam((x,row-15*tilt,-15),(x+rand(-1.3,1.3),row+front*tilt,front),
                 w-gap,3.4,worn(color) if right else color)
    layer(pole_depth)
    for x,y,u,v,c,r in [(16,71,63,295,(94,68,39),6.8),(*right_pole,(55,39,25),5.6)]:
        def pole(p,n):
            g = .82-.28*n.x+.16*n.z-.49*(p.y-y)/(v-y)
            if x>450:
                g *= 1-.72*min(1,max(0,(p.y-90)/45))
            return scale(c,g+.36*max(0,-.93*n.x+.36*n.z)**12)
        sweep([(x+(u-x)*t,y+(v-y)*t,0,r+.6*t) for t in (0,.25,.4,1)],pole,'timber',16)
        oval((x,y,0),(r,1.8,r),c,'timber',.2)
    rod((516,115,0),(513,142,0),6.3,(14,13,15),end=6.5)
    for y in (128,145,162,255):
        x = 16+(y-71)*.21
        rod((x-1,y-3,0),(x,y+2,0),10,worn((89,65,38)))
    # Overlapping turns around the leaning mast and its taut guy line.
    for i,y in enumerate((132,135,138,141,251,254,257)):
        x = 16+(y-71)*.21
        sweep([(x+8*cos(t),y-1.5*cos(t)+.6*sin(t+i),8*sin(t),1.23+.22*sin(2*t+4*i))
               for t in (j*tau/20 for j in range(21))],
              worn((138,115,73) if i<4 else (91,69,39)),'timber',8)
    # Terminate the port line on the projecting tip of the roof.
    k = (1+2.8/D)/(1+pole_depth/D)
    rod((28,141,7),(320-106*k,180-96*k,(pole_depth-2.8)/unit),1.52,lambda p,n: scale((244,199,104),.72-.66*n.y+.12*n.z))
    layer(2.8)
    # Attach the far end to the leaning pole in its own depth plane.
    post_x = 523-27*(181-48)/245
    k = (1+pole_depth/D)/(1+depth/D)
    start = V((402,101,0))
    end = V((320+(post_x-320)*k,180+k,(depth-pole_depth)/unit))
    wire = []
    for i in range(13):
        t = i/12
        p = start.lerp(end,t)
        p.y += 2.1*sin(pi*t)
        wire.append((*p,.73-.31*t))
    sweep(wire,lambda p,n: scale((167,138,82),.69-.37*n.y),'timber',7)


def wheel():
    layer(1.93)
    cx,cy = 329,247
    def point(a,r,z):
        return (cx+r*cos(a),cy+r*sin(a),z)
    def wet_oak(p,n):
        glint = max(0,-.65*n.y+.74*n.x+.25*n.z)**19
        edge = max(0,-.56*n.x-.79*n.y+.25*n.z)**12
        ao = 1-.5*exp(-((p.y-260+.31*(p.x-295))/11)**2)
        return scale((43,37,31),ao*(.76-.24*n.y+.13*n.z+glint*1.75+edge*.8))
    for radius,thick,z in [(48,6,0),(12,2.6,6)]:
        sweep([(*point(tau*i/64,radius,z),thick) for i in range(65)],
              wet_oak,'timber',10,rough=.025)
    for i in range(10):
        a = .18+i*tau/10
        beam(point(a,8,0),point(a,46,0),6,7,wet_oak,bevel=1.4)
        beam(point(a-.27,48,4),point(a+.27,48,4),8,3,wet_oak,bevel=1.1)
        oval(point(a,47,5.7),(1.25,1.25,1),worn((64,56,48)),'enamel')
        oval(point(a,16,4),(1,1,1),worn((87,83,62)),'enamel')
    oval((cx,cy,4),(11,11,5),wet_oak,'timber')
    # A thin wet catchlight on the exposed shoulder of the rim in W3.
    sweep([(*point(-.92+i*.041,51,8),.74*sin(i*pi/13)+.04) for i in range(14)],
          (157,137,104),'enamel',7)
    for i in range(9):
        oval((297+rand(0,64),rand(261,282),5),(12,9,6),(37,31,29),rough=.21)
    # Debris caught at the foot and the cracked diagonal retaining timber.
    for i in range(7):
        x,y = rand(304,359),rand(270,280)
        beam((x-7,y+2,10),(x+7,y-2,10),rand(5,12),6,worn((48,44,39)),'rock',2)
    beam((295,261,15),(371,238,15),15,6,worn((47,42,37)))
    beam((307,255,19),(350,242,19),3,2,(27,22,20))
    beam((310,256,20),(348,244,20),.7,1,(71,58,44))
    for x,y in [(301,253),(369,231)]:
        beam((x,y,21),(x+9,288,21),6.6,6,worn((56,49,43)))
        oval((x+1,y+6,25),(1.1,1.1,1),(130,103,81),'enamel')
    layer(.55)
    beam((259,189,0),(385,189,0),8,12,worn((42,34,22)))
    for x in (267,375):
        beam((x,188,0),(x+rand(-3,3),288,0),4,5,(38,26,21))


def stained_face(origin,across,down,nx,ny,finish):
    # Subdivide the paint layer independently of the timber underneath.
    # Water stains follow the grain and chips expose the lighter primer.
    rows = []
    grain = random.Random(nx*ny+round(origin[1]))
    for j in range(ny+1):
        row = []
        for i in range(nx+1):
            u,v = i/nx,j/ny
            p = V(origin)+V(across)*u+V(down)*v
            grit = grain.uniform(-1,1)
            stain = .09*cos(37*u+5*v)+.08*sin(23*v-19*u)+.19*grit
            wear = max(0,grit-.87)*2.2
            row.append((p,u,v,scale(finish(u,v),1+stain+wear)))
        rows.append(row)
    grid('enamel',rows)


def letters():
    # Raised strokes on the weathered fascia.
    strokes = {
        'R': ['08005061635404','3468'],
        'E': ['60000868','0454'], 'S':['600004646808'],
        'T':['0060','3038'], 'A':['083068','1555'],
        'U':['000628486660'],'N':['08006860']
    }
    def emboss(p,n):
        flake = sin(1.81*p.x+1.3*p.y)*cos(3.8*p.y-.4*p.x)
        scuff = max(0,flake)**3*min(1,(p.x-165)/66)
        return scale((162,137,105),.74-.36*n.y-.1*n.x+.12*n.z+.48*flake+scuff)
    for i,letter in enumerate('RESTAURANT'):
        for line in strokes[letter]:
            path = []
            for j in range(0,len(line),2):
                u = 177.5+i*7.5+int(line[j])*.89
                v = 151.5+int(line[j+1])*.96-(u-178)*.039+.25*sin(u*2.4)
                path.append(V((u,v,10,rand(.65,.86))))
            # Abraded enamel and short patches of exposed base metal.
            strokes_3d = []
            for a,b in zip(path,path[1:]):
                steps = max(1,round((b.xyz-a.xyz).length))
                for k in range(steps):
                    point = a.lerp(b,k/steps)
                    point.w *= rand(.28,1.13)
                    strokes_3d.append(point)
            strokes_3d.append(path[-1])
            sweep([(x+.25,y+.59,9,r*1.2) for x,y,z,r in path],(60,43,31),'enamel',7)
            sweep(strokes_3d,emboss,'enamel',7)


def store():
    layer(3.35)
    beam((175,230,-14),(272,230,-14),115,20,(26,19,17))
    for i in range(12):
        x = 179+i*7.7
        beam((x,186,0),(x+rand(-1,1),266,0),7.35,5,scale((81,62,49),rand(.68,1.1)))
    beam((220,200,4),(220,244,4),24,4,(53,38,31))
    for x in (211,217,224,230):
        beam((x,202,7),(x,242,7),5.6,2,(51,37,30))
    for x in (207,234):
        beam((x,198,8),(x,245,8),3,3,(69,45,34))
    for y in (199,242,250,278):
        beam((176,y,9),(265,y,9),6,6,(48,34,27))
    beam((137,263,-1),(193,263,-1),12,20,(102,77,46))
    for x in (163,177,263):
        beam((x,203,4),(x,275,4),3,3,(34,23,16))
    beam((157,208,4),(183,205,4),3,13,(79,59,32))
    for x in [197,241]:
        beam((x-22,266,14),(x+21,266,14),18,8,(63,51,40),'rock',2)
    for i in range(7):
        rod((161+4*i,251,3),(161+4*i,256,3),2,(56,43,26))
    # Two tubs and the pale green bottle by the door (W3).
    for x in (196,245):
        rod((x,256,13),(x,243,13),6,(66,49,36),end=8)
        for y in (246,253):
            rod((x,y,13),(x,y+1.6,13),8,(36,29,26),'enamel')
    # Glass picks up the wood at the base and a narrow sky reflection.
    def bottle(p,n):
        highlight = max(0,-.66*n.x+.75*n.z)**26
        edge = max(0,n.x)**8
        through = .48+.18*n.z+.86*highlight+.46*edge+.12*sin(p.y)
        return scale((111,119,91),through*(.75+.25*min(1,(244-p.y)/8)))
    sweep([(196,244,14,4),(196,241,14,5),(196,234,14,5.3),(196,229,14,4.2),
           (196,226,14,2.2),(196,218,14,1.9),(196,217,14,2.6),
           (196,215,14,2.5)],bottle,'enamel',20)
    oval((193,233,18),(.73,3,.6),(215,211,163),'enamel')
    rod((196,216,14),(196,218,14),2.6,(86,87,61),'enamel')
    for x in (239,242,247,249,252):
        rod((245,245,13),(x,rand(232,240),13),1.56,(125,114,85),'timber',end=.6)
    for x in (240,249):
        oval((x,239,16),(2.6,4.5,2),worn((121,111,85)),'enamel',.67 if x<245 else -.67)
    sweep([(251,247,14,.87),(255,246,15,.95),(256,251,15,.93),
           (251,253,14,.84)],(137,116,78),'enamel')
    for x,y,w in [(156,242,8),(178,238,9)]:
        sweep([(x,257,11,w-.5),(x,y+6,11,w+1),(x,y-4,11,w-.5)],
              worn((56,45,29)),'timber',13)
        oval((x,y-4,11),(w-.5,1.5,w),(36,27,18),'timber')
        for row in (y-3,y+2,253):
            rod((x,row,11),(x,row+1.8,11),w+1.25,worn((49,42,35)),'enamel')
    beam((161,253,18),(173,253,18),8,6,worn((88,67,44)))
    beam((202,253,17),(237,253,17),2.5,6,worn((71,55,38)))
    beam((218,237,12),(219,245,12),4,4,worn((68,47,32)))
    beam((169,187,6),(263,187,6),7,17,(31,22,19))
    for i in range(12):
        x = 175+i*7.5
        rod((x+4,169,-4),(x,185,14),4.55,scale((52,37,29),rand(.77,1.2)),end=4.1)
        oval((x,185,14),(3.9,2,1.4),(38,27,24),'timber')
    beam((171,188,17),(262,188,17),2,2,(72,48,34))
    beam((172,175,-10),(255,175,-10),21,6,(30,20,13))
    layer(2.95)
    # Layer the convex wooden arch behind the lip of the inset sign.
    oval((215,144,0),(25,17,5),worn((97,79,56)),'timber',sides=32)
    for i in range(19):
        a = (i+.5)*pi/19
        rod((215-20*cos(a),144-13*sin(a),4),(215-24*cos(a),144-16*sin(a),4),
            .86,worn((106,81,55)),'timber',end=1.32)
    for radius,z,c in [(1.8,4,(68,51,35)),(.87,6.14,(132,110,74))]:
        sweep([(215-24*cos(t),144-16*sin(t),z,radius)
               for t in (j*pi/28 for j in range(29))],worn(c),'timber',8)
    def fascia(u,v):
        wash = .8+.84*exp(-(u/.39)**2)+.15*exp(-((u-.72)/.19)**2-((v-.2)/.37)**2)
        return scale((88,70,50),wash-.18*v)
    for y in (148,157,166):
        beam((173,y,4),(256,y-3,4),9,7,(59,44,34))
        stained_face((173,y-4.4,7.6),(83,-3,0),(0,8.8,0),51,6,fascia)
    for y in (144,168):
        beam((174,y,8),(256,y-3,8),1.46,2,worn((151,130,98)))
    for x in (175,254):
        y = 144-(x-174)*.039
        beam((x,y,8),(x+.8,y+24,8),1.8,2,worn((115,93,66)))
    for x in (184,245):
        beam((x,138,5),(x+1,177,5),3.1,4,worn((99,76,51)))
        rod((x,137,8),(x+1,172,8),.92,worn((115,92,66)))
        oval((x,137,8),(1.9,1.4,1.5),worn((117,99,76)),'enamel')
        for y in (144,166):
            oval((x,y,11),(1.3,1.3,1),worn((158,131,92)),'enamel')
    # Bright chips catch the sun across the crest and right mounting strap.
    for i in range(94):
        x = rand(181,252) if i<62 else rand(230,252)
        y = rand(140,165) if i<62 else rand(140,154)
        z = 11.2 if i%3 else 8.2
        tint = (232,215,174) if i%4 else (37,26,20)
        beam((x,y,z),(x+rand(.4,3),y+rand(-.8,.5),z),rand(.36,1.14),.4,
             scale(tint,rand(.51,1.34)*(.62 if x<225 else 1.11)),'enamel')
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
            # Sweep the eave shadow across the siding and under the sill.
            shadow_edge = 130-.32*(p.x-265)
            glow = min(1,max(0,(p.y-shadow_edge+13)/58))
            light = (.38+.70*glow)*k*(.88 if p.x>350 else 1.05)*(1+.16*exp(-((p.x-293)/18)**2)*glow)*(.82+.17*n.z-.14*n.x)
            if 303<p.x<350 and 146<p.y<181:
                light *= .42
            return scale((48+62*glow,34+65*glow,25+31*glow),light)
        for a,b in [(y,112),(112,138),(138,153),(153,168),(168,186)]:
            beam((x+(185-a)*.041,a,0),(x+(185-b)*.041,b,0),8.95,4,siding)
    for x in (265,383):
        beam((x+1,100 if x==265 else 40,3),(x,278,3),10,11,(43,28,20))
    beam((388,177,-1),(431,226,-1),6,7,(40,27,19))
    beam((260,188,0),(386,188,0),11,20,(29,21,15))
    beam((260,192,9),(386,192,9),22,13,(24,18,15))
    # Four recessed lights with a timber sill and cantilevered slats.
    beam((327,97,5),(327,147,5),39,6,(32,20,15))
    # Smoky reflective glazing with the sunset reflected along the bevels.
    for x in (314,327):
        for y in (102,122):
            rows = []
            for j in range(9):
                row = []
                for i in range(6):
                    px,py = x+i*2.6, y+j*2.5
                    haze = exp(-((px-327+.34*(py-141))/10)**2)
                    value = .69+.37*j/8+.59*haze+.08*sin(i+j*2)
                    row.append(((px,py,12.2),i/7,j/10,scale((22,18,16),value)))
                rows.append(row)
            grid('enamel',rows)
    for x in (314,327,340):
        beam((x+1,101,13),(x,143,13),1.14,1.5,worn((104,89,66)))
    for y in (102,122,142):
        beam((313,y,13),(341,y+.7,13),1.29,1.6,worn((101,85,64)))
    for x in (311,322,333,344):
        beam((x,153,6),(x,156,28),9.8,5.8,(125,98,65))
        beam((x-4.7,153,28),(x+4.7,153,28),.86,1.1,(178,144,92))
    beam((312,144,13),(342,144.5,13),4.6,2,worn((88,72,48)))
    for x in (310,344):
        beam((x,151,22),(x,170,4),3,4,(42,29,19))
    # Gouged timber board reading 功夫 beside the window.
    beam((369,74,7),(366,136,7),21.7,5,worn((74,55,39)))
    def plaque(u,v):
        shade = .48+.58*min(1,1.8*v)+.14*cos(7*u+2*v)
        return scale((89,71,44),shade)
    stained_face((359,74,9.6),(20,.7,0),(-3,61,0),14,41,plaque)
    for x in (359,379):
        beam((x,74,10),(x-3,136,10),1,1.6,worn((88,63,42)))
    for y,x in ((75,369),(135,366)):
        beam((x-10,y,10),(x+10,y+1,10),1.45,2,worn((136,105,68)))
        for offset in (-6,6):
            oval((x+offset,y+2 if y==75 else y-2,11),(.9,.9,.8),(190,157,105),'enamel')
    # Vary the brush pressure along each stroke and taper the lifted ends.
    for stroke in [
        [(359,84,.19),(362,83,1.34),(365,82,1.03),(366,82,.28)],
        [(363,83,1.37),(363,86,.78),(362,91,1.02),(361,94,.8)],
        [(358,96,1.36),(362,94,1.26),(367,91,.32)],
        [(366,86,.17),(370,85,.94),(374,84,1.54),(374,87,.84),(373,93,1.06),(371,98,1.51),(368,95,.16)],
        [(371,79,.42),(372,81,1.45),(370,87,1.13),(368,92,1.28),(365,96,.83),(362,98,.12)],
        [(360,112,.45),(364,112,1.35),(372,111,1.01)],
        [(358,118,1.46),(364,117,1.12),(370,116,1.51),(375,116,.26)],
        [(366,106,.27),(367,108,1.46),(367,113,.95),(365,120,1.38),(362,124,.98),(358,126,.14)],
        [(366,117,.27),(369,121,1.02),(371,123,1.31),(374,125,1.52),(375,125,.11)]]:
        ink = []
        for a,b in zip(stroke,stroke[1:]):
            steps = max(1,round((V(b)-V(a)).length))
            for j in range(steps):
                x,y,r = V(a).lerp(V(b),j/steps)
                ink.append((369-.05*(y-74)+.92*(x-366.5)+.23*sin(y*1.8),
                            y+1,10.2,r*(.88+.19*sin(3*x+y))))
        x,y,r = stroke[-1]
        ink.append((369-.05*(y-74)+.92*(x-366.5),y+1,10.2,r))
        sweep(ink,worn((149,124,83)),'enamel',9,rough=.11,flatten=.46)
    # Bracket and tapered glass street lamp.
    sweep([(386,104,0,1.8),(394,100,0,1.5),(401,101,0,1.5),(403,105,0,1)],(55,39,22))
    sweep([(402,76,0,.3),(402,81,0,7.3),(402,84,0,7),(402,97,0,4.4),
           (402,101,0,1.6)],(69,51,30),'enamel')
    rod((402,85,0),(402,94,0),6.55,(184,161,113),'enamel',end=5.9)
    for i in range(6):
        a = tau*i/6
        rod((402+7*cos(a),83,7*sin(a)),(402+6*cos(a),96,6*sin(a)),.8,(49,36,25))
    # Tilting mug on the near balcony, open end facing out.
    layer(0)
    sweep([(370,177,2,3),(371,179,5,5.1),(374,183,11,4.3),
           (374.4,183.5,12,3.6),(373,182,10,2.9)],worn((124,99,57)),'enamel')
    oval((374,183,11),(3,2.6,1.1),(40,29,19),'enamel')
    sweep([(376,179,7,.8),(379,179,7,.94),(379,182,8,.8),
           (377,183,9,.64)],(156,124,73),'enamel')
    layer(2.8)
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
        beam((x,y+10,0),(u+.4,v+10,0),20,22,(21,18,17))
        beam((x,y+5,11),(x+3,y+15,11),2.4,3,(38,34,30))
        beam((x,y+18,10),(u+.6,v+18,10),5,7,(31,27,23))
        beam((x,y-1,-16),(x,y+1,14),8.2,4,(68,50,32))
    for delta,r,c in [(2,4,(42,38,34)),(-1.9,1.83,(168,153,126)),(15,1.2,(59,45,35))]:
        sweep([(x,y+delta,15,r) for x,y,z in [roof_point(i/40) for i in range(41)]],c,'timber')


def whale():
    layer(4.0)
    beam((325,49,1),(373,28,1),10,10,(47,34,25))
    for x in (253,320):
        beam((x,40,0),(x,92,0),9,10,(44,32,20))
    beam((248,54,0),(338,54,0),14,19,(32,24,17))
    for y in (59,66,73):
        beam((244,y,0),(337,y,0),6,7,worn((55,42,27)))
    def glaze(p,n):
        # Diffuse skylight across the satin olive shoulder. Retain the
        # reflected sunset on the throat and a dark contact band on the belly.
        light = .78-.19*n.y+.21*n.z-.42*max(0,n.y)
        # The painted lip follows the upturned snout into the hinge.
        lip = 32+.22*(p.x-150)
        if p.x < 226 and p.y > lip:
            light *= .77+.23*exp(-((p.y-lip)/3)**2)
        glow = exp(-((p.x-248)/46)**2-((p.y-40)/15)**2)
        sheen = exp(-((p.x-288-.39*(p.y-30))/23)**2-((p.y-30)/18)**2)
        sheen += exp(-((p.x-356)/26)**2-((p.y-35)/11)**2)
        sheen += exp(-((p.x-401)/16)**2-((p.y+2)/11)**2)
        sheen += .14*exp(-((p.x-279)/56)**2-((p.y-14)/22)**2)
        sheen *= .81+.14*sin(p.x*.84+p.y*1.7)+.1*sin(p.y*2.04)
        rim = max(0,-n.y)**18 + .66*exp(-((p.x-369)/42)**2-((p.y-32)/5)**2)
        return tuple(min(255, a*light+b*glow+c*sheen+d*rim) for a,b,c,d in
                     [(115,73,64,69),(103,70,100,66),(66,21,155,56)])
    # Keep the belly in the saddle and the fluke at the eave.
    path = [(153,17,.2),(153,17,17),(155,18,25),(159,19,28),(174,21,29),
            (203,23,31),(232,24,34),(259,24,35),(273,24,35),(283,24,34),
            (291,24,33),(302,25,31),(324,28,22),(347,28,16),(364,23,12),
            (380,15,10),(394,3,8),(401,-6,2)]
    rows = []
    # Extra samples along the shoulder break up the painted reflection.
    profile = []
    for a,b in zip(path,path[1:]):
        steps = max(1,round((b[0]-a[0])/3))
        profile.extend(V(a).lerp(V(b),i/steps) for i in range(steps))
    for x,y,r in profile+[path[-1]]:
        row = []
        for j in range(41):
            a = j*tau/40
            n = V((min(0,(x-158)/11),sin(a),cos(a))).normalized()
            p = V((x,y+r*sin(a),r*.87*cos(a)))
            row.append((p,j/40,x/110,glaze(p,n)))
        rows.append(row)
    grid('enamel',rows)
    for x,y,w,h,a in [(391,-10,17,6,1.1),(407,5,18,6,.36)]:
        oval((x,y,1),(w,h,8),glaze,'enamel',a,sides=28,rings=14)
    # Eye set into the flank, lower jaw and small teeth along its edge.
    oval((217,40.6,25),(7.8,3.1,2.6),(94,85,48),'enamel',-.14)
    oval((217,40.6,27),(6,2.42,1.8),(64,57,31),'enamel',-.13)
    oval((217,40.6,28),(2.74,2.4,1.6),(29,21,14),'enamel')
    oval((218,39.6,29.5),(.93,1,.5),(251,224,167),'enamel')
    oval((213,42,28),(1,.6,.5),(165,151,101),'enamel')
    sweep([(207,41,24,.4),(211,37,26,2),(216,35.8,27,2.6),
           (222,36.6,26,2.1),(226,40,25,.5)],worn((83,79,43)),'enamel')
    sweep([(209,40,27,.15),(215,37.5,29,.55),(221,37.5,28,.22)],
          (174,156,91),'enamel',7)
    def jaw(p,n):
        return scale((140,113,68),.78-.54*n.y-.19*n.z+.32*max(0,-n.y))
    sweep([(164,70,0,1),(169,69,0,3),(201,63,0,4.6),(227,60,0,6.6),
           (251,50,0,8)],jaw,'enamel',24,flatten=1.65)
    for i in range(9):
        x,y = 173+4.1*i,65.5-i*1.11
        sweep([(x,y,1,1.32),(x+.24,y-1.7,1,.89),(x+.8,y-2.76,1,.2)],
              (84,65,36),'enamel',8)
    sweep([(234,51,23,1),(239,52,23,5),(252,56,24,9),(261,51,24,7),
           (262,49,23,1)],lambda p,n: scale(glaze(p,n),.77-.15*n.y),'enamel',16,flatten=.75)
    oval((316,51,20),(15.8,14,6),(41,32,20),'timber',rough=.05)
    for y,w in [(44,12),(51,16),(58,12)]:
        beam((316-w,y,26),(316+w,y-.55,26),2.7,2,worn((68,57,39)))
    beam((315,53,28),(314,69,28),5,4,(57,43,31))


def basket():
    # W1 and W2 goal. Kept separate from the permanent stage for other modes.
    layer(0)
    def glaze(p,n):
        spot = exp(-((p.x-130)/14)**2-((p.y-274)/12)**2)
        rim = max(0,-n.y-.2*n.x)**9
        ao = 1-.52*max(0,(p.y-279)/8)
        patina = .055*sin(.6*p.x+.7*p.z)*cos(p.y*.75)
        return scale((172,136,89),ao*(.67+.48*spot+.45*rim-.13*n.x+patina))
    rows = []
    outer = [(287,0),(287,14),(284,18),(278,23),(270,26),(264,27)]
    inner = [(264,25),(269,24),(276,21),(283,14),(283,0)]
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
    for y,radius,rim in [(264,27,1.3),(267,26.6,.52),(285,16,1.35)]:
        sweep([(137+radius*cos(i*tau/48),y,.82*radius*sin(i*tau/48),rim)
               for i in range(49)],glaze,'basket',12)
    # Contact darkening lives in the removable goal mesh.
    oval((137,286.6,1),(20,.48,15),(49,32,18),'basket',sides=28)


def finishing_details():
    layer(.15)
    for i in range(10):
        x = 60+i*4.7
        oval((x,309+rand(-1,3),rand(16,27)),(rand(3,7),rand(2,6),6),
             worn((48,42,29)),rough=.2,sides=8,rings=5)
    layer(2.8)
    # Reflected sky above the lamp and the weathered lower edge of its hood.
    rod((402,81,0),(402,82,0),7.5,worn((95,76,44)),'enamel')
    oval((402,102,0),(2,2.9,2),(68,48,28),'enamel')
    for x in (270,281,291,301,310,321,330,339,349,359,369,378):
        for y in (140,177):
            oval((x,y+rand(-1,1),2.2),(.66,.79,.53),worn((53,40,24)),'enamel',sides=7,rings=4)
    layer(3.35)
    for x in (156,178,196,245):
        beam((x-6,256,21),(x+7,256,21),1.62,2,(37,31,22))
    for x in (191,197,200):
        rod((x,245,21),(x+.3,251,21),.5,worn((123,97,63)),'timber')
    for x in range(175,259,8):
        rod((x,189,16),(x+.6,rand(190,194),16),.9,(48,34,24))
    layer(10)
    for x,y,z in [(537,106,14),(510,97,11)]:
        rod((x,y,z-2),(x-4,141,z-1),.87,(74,66,32))
    # Close the underside between the projecting balcony and the siding.
    # The low W3 sightline otherwise sees sunlit boards above the wheel.
    layer(2.8)
    beam((268,185,42),(378,185,42),6,62,(23,17,15))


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
            # Limit this pass to the dock, masonry, wheel, stall and pedestal.
            if point[2] > 2.6 or abs(point[1]) > 4:
                continue
            p = V(point)
            blocked = 0
            for ray in rays:
                distance = tree.ray_cast(p+ray*.005,ray,.29)[3]
                if distance is not None:
                    blocked += 1-distance/.29
            colors[i] = (*scale(colors[i][:3],1-.61*blocked/len(rays)),255)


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
finishing_details()
contact_shadows()
export()
