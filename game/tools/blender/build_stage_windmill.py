"""Generate Windmill with Blender 4.3 in background mode. No image inputs.

Drafting coordinates are pixel-sized units on the M1 fighting plane.
Right, down, away map to Godot +X, -Y, -Z. p() places an observed
landmark at a chosen depth while preserving its opening projection.
"""
from collections import defaultdict
from math import cos, sin, exp, tau, radians
from pathlib import Path
import random

import bpy
from mathutils import Vector as V
import numpy as np
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[2] / "assets/stages/windmill"
TEX = OUT / "textures"
TEX.mkdir(exist_ok=True, parents=True)
rng = random.Random(61)
r = rng.uniform
noise_rng = np.random.default_rng(187)
FOCAL = 570.887
WHITE = (128, 128, 128)
batches = defaultdict(lambda: ([], [], [], []))


def textures():
    def noise(w, h):
        grid = noise_rng.normal(size=(h, w)).astype('f')
        return np.array(Image.fromarray(np.tile(grid, (3, 3))).resize(
            (size, size), Image.Resampling.BICUBIC, box=(w, h, 2*w, 2*h)))

    def save(name, im):
        image = Image.fromarray(np.clip(im, 0, 255).astype('uint8'))
        if image.mode == 'L':
            image = image.convert('RGB')
        image.save(TEX / (name + '.png'))

    size = 512
    y, x = np.mgrid[:size, :size] / size
    warp = noise(4, 9)
    grain = 128 + 17*noise(7, 78) + 14*noise(13, 300) + 8*noise(300, 440)
    grain += 11*np.sin(2*tau*(y*42 + .4*warp)) + 11*noise(4, 16)
    # Split fibres and pale exposed ridges follow the long axis of each board.
    cracks = noise(6, 112) - .4*warp
    grain -= 38*np.clip(cracks-1.14,0,1.7)
    grain += 31*np.clip(-cracks-1.1,0,1)
    save('timber', grain)
    # Warm paper between the spars. Soiling near the seams, worn spots,
    # silhouettes of narrow internal ribs and an illuminated belly.
    edge = (np.sin(tau*x/2)*np.sin(tau*y/2))**.53
    light = .29 + .68*edge**1.32 + .058*noise(5, 6) + .017*noise(32, 9) + .014*noise(384, 480)
    # Backlit transverse reeds and a softer shadow where cloth wraps each batten.
    light -= .065*np.exp(-np.square(np.sin(3*tau*x)*9))
    light -= .045*np.exp(-np.square(np.sin(tau*x)*6))
    for a, b in [(.06,.17),(.09,.26),(.76,.96),(.86,.06),(.46,.87)]:
        light -= .47*np.exp(-((x-a)**2*9000+(y-b)**2*750))
    save('canvas', light[..., None]*[204, 161, 88] + (1-edge[..., None])*[8, 3, 1])
    # M2 shows the upper plume running up and right from the horizon.
    u, v = x*1240-300, y*620-320
    keys = [(-320,(166,218,255)),(22,(188,228,255)),(87,(199,229,254)),
            (102,(205,226,248)),(129,(230,232,211)),(147,(235,224,159)),
            (172,(219,178,76)),(300,(183,121,42))]
    sky = np.stack([np.interp(v, [k for k,c in keys], [c[i] for k,c in keys])
                    for i in range(3)], -1)
    plume = np.zeros_like(u)
    for i in range(23):
        t = i/22
        width = 5 + 9*t
        plume += (1-t)**.7*np.exp(-((u-422-39*t+r(-4,4))**2+
                                   (v-136+39*t+r(-5,5))**2)/width**2)
    sky += np.minimum(plume[...,None]*.32, 1)*[59,38,46]
    sky += np.exp(-((v-151)/19)**2)[...,None]*[5, 2, 4]
    sky += np.exp(-((u-410)/56)**2-((v-143)/29)**2)[...,None]*[12,15,21]
    save('sky', sky)
    # Patchy cereal fields. The path map covers X -120..760, depth -340..340.
    grain = noise(27, 42)*.055 + noise(75, 98)*.047 + noise(200, 255)*.031
    field = noise(9, 12)*.055 + grain + .017*noise(710, 660)
    save('wheat', (1+.92*field)*128)
    u, d = x*880-120, y*680-340
    def pool(a, b, w, h):
        return np.exp(-((u-a)/w)**2-((d-b)/h)**2)
    field += (.066*np.sin(.021*u-.073*d) + .096*noise(21,35)) * np.minimum(1, abs(d)/142)
    soil = (1+field[...,None])*[128, 66, 3]
    wear = np.clip((1-((u-322)/290)**6-((d-11*np.sin(u*.014))/89)**4)*2.8+grain*2, 0, 1)
    track = np.array([92, 52, 8]) + grain[...,None]*[49,39,16]
    track += (pool(150,6,77,56)+pool(347,-34,123,43))[...,None]*[89,71,24]
    soil += (track-soil)*wear[...,None]
    shadow = .88*pool(299,46,109,55)+.91*pool(507,-25,110,96)+.52*pool(45,1,35,44)
    shadow += .35*pool(470,-103,96,60)+.63*pool(364,48,141,50)
    soil *= np.clip(1-shadow, .11, 1)[...,None]
    soil += pool(519,-88,110,62)[...,None]*[14,2,0]
    # Contact shadows under the guardian and curved run of pickets.
    soil *= (1-.47*pool(263,8,24,20)-.64*pool(207,-55,76,16))[...,None]
    save('field', soil)

    # Small radial petals with orange discs. The same head is tinted pink
    # along the fence. The alpha only clips the outer edge of the petals.
    size = 256
    y, x = np.mgrid[-128:128,-128:128]
    col = np.zeros((size,size,4))
    for j in range(18):
        a = j*tau/18 + r(-.04,.04)
        s, t = x*cos(a)+y*sin(a), y*cos(a)-x*sin(a)
        radius = ((s-68)/r(48,58))**2 + (t/r(12,16))**2
        value = (.60+.003*s-.10*radius)*r(.91,1.09)
        col[radius < 1] = (value[...,None]*[252,225,199,0])[radius < 1]
        col[radius < 1,3] = 255
    radius = np.hypot(x,y)
    center = 1 - .21*(radius/43)**2 + noise(90,90)*.05
    col[radius<43] = (center[...,None]*[219,139,52,0])[radius<43]
    col[radius<43,3] = 255
    # Roll the outer petals into a soft amber fringe for flowers close
    # enough to the gameplay plane to receive little optical defocus.
    fringe = np.clip((radius-77)/44, 0, 1)[...,None]
    col[:,:,:3] *= 1-.35*fringe
    save('petal', col)
    sign = Image.new('RGB', (96, 278), (48,28,12))
    pen = ImageDraw.Draw(sign)
    for i in range(95):
        k = r(.7,1.25)
        pen.line((i,0,i+1,r(60,300)),tuple(int(c*k) for c in (51,29,11)))
    # The two brush groups on the hanging board under the mill shelf.
    for stroke in [[(10,34),(40,32)],[(26,34),(24,79)],[(7,88),(42,73)],
                   [(41,45),(81,43),(72,99),(59,93)],[(62,19),(53,76),(38,103)],
                   [(21,163),(78,160)],[(10,192),(85,188)],[(50,135),(45,205),(14,247)],
                   [(45,191),(68,227),(86,237)]]:
        pen.line(stroke,(67,42,22),width=5,joint='curve')
    sign.save(TEX / "sign.png")


def p(x, y, d=0):
    k = 1+d/FOCAL
    return V((320+(x-320)*k, 180+(y-180)*k, d))


def tint(c, k):
    return tuple(max(0, min(255, v*k)) for v in c)


def face(points, color, mat='solid', uv=None):
    verts, colors, tex, tris = batches[mat]
    start = len(verts)
    verts.extend(points)
    colors.extend([color]*len(points) if isinstance(color[0], (int,float)) else color)
    tex.extend(uv or [(0,0),(1,0),(1,1),(0,1)][:len(points)])
    for i in range(2,len(points)):
        tris.append((start,start+i-1,start+i))


def axes(a, b):
    v = (V(b)-V(a)).normalized()
    n = V((0,0,1)) if abs(v.z)<.95 else V((0,1,0))
    side = n.cross(v).normalized()
    return side, v.cross(side)


def beam(a, b, w, depth, color, mat='timber', roll=0, end_color=None):
    """Square sawn timber between two 3D centres, with lit arrises."""
    end_color = end_color or color
    side, back = axes(a,b)
    s = (side*cos(roll) + back*sin(roll))*w/2
    t = (back*cos(roll) - side*sin(roll))*depth/2
    corners = [-s-t,s-t,s+t,-s+t]
    A, B = [[V(v)+q for q in corners] for v in (a,b)]
    u, v = r(0,1),r(0,1)
    length = (V(b)-V(a)).length/108
    for i in range(4):
        j = (i+1)%4
        n = (corners[i]+corners[j]).normalized()
        k = 1 + .59*max(-n.y,0) - .56*max(n.y,0) - .21*n.x
        h = (w if i%2==0 else depth)/70
        face([A[i],A[j],B[j],B[i]], [tint(color,k)]*2 + [tint(end_color,k)]*2,mat,
             [(u,v),(u,v+h),(u+length,v+h),(u+length,v)])
    face(A[::-1],tint(color,.73),mat)
    face(B,tint(end_color,.81),mat)


def rod(a,b,radius,c, count=8, end=None, mat='solid'):
    side, back = axes(a,b)
    ring = [side*cos(i*tau/count)+back*sin(i*tau/count) for i in range(count)]
    A = [V(a)+q*radius for q in ring]
    B = [V(b)+q*(end if end is not None else radius) for q in ring]
    for i,n in enumerate(ring):
        j = (i+1)%count
        face([A[i],A[j],B[j],B[i]],tint(c,1-.32*n.x-.36*n.y),mat)
    for rim in (A[::-1],B):
        for i in range(2,count):
            face([rim[0],rim[i-1],rim[i]],c,mat)


def plank(x,y,u,v,d,w,h,c,**kwargs):
    beam(p(x,y,d),p(u,v,d),w,h,c,**kwargs)


def panel(x,y,u,v,d,c,mat='solid'):
    face([p(x,y,d),p(u,y,d),p(u,v,d),p(x,v,d)],c,mat)


HUB = p(296,65,23)


def sails():
    wood = (69,45,26)
    line = (125,92,54)
    for blade in range(4):
        angle = radians(154.7+90*blade)
        axis = V((cos(angle),sin(angle),0))
        side = V((-sin(angle),cos(angle),0))
        def q(a,b=0,z=0):
            return HUB + (axis*a+side*b)*1.04 + V((0,0,z))
        def spar(a,b,w,c=wood):
            beam(q(*a),q(*b),w,4.2,c,'sailwood')
        def cord(a,b,w=.83):
            rod(q(*a),q(*b),w,line,6,mat='sailwood')
        spar((2,0),(42,0),5.2)
        spar((41,-17),(41,17),3.4)
        stations = [(40,0,14),(73,1,14),(110,2,15),(147,1,17),(192,-3,21)]
        for i,((a,s,h),(b,t,j)) in enumerate(zip(stations,stations[1:])):
            u = i%2*.5
            face([q(a,s-h,1),q(b,t-j,1),q(b,t+j,1),q(a,s+h,1)],
                 tint(WHITE,r(.9,1.04) * (.84 if blade == 3 and i < 2 else 1)), 'canvas',[(u,0),(u+.5,0),(u+.5,1),(u,1)])
            for sign in (-1,1):
                spar((a,s+h*sign),(b,t+j*sign),4.8 if sign<0 else 3.7,tint(wood,r(.87,1.12)))
        spar((110,-17,-1),(110,20,-1),3.2)
        spar((193,-29,-1),(193,23,-1),5)
        spar((190,-24,0),(190,19,0),2.2)
        for sign in (-1,1):
            spar((190,-3+sign*21),(199,-3+sign*21),3.9)
            cord((13,7*sign,-4),(43,17*sign,-4))
            for k in range(2):
                cord((40+k*3,sign*11,-3),(43+k*3,sign*18,-3))
                cord((190+k*3,sign*16-3,-4),(192+k*3,sign*23-3,-4))
            cord((110,sign*10,-4),(118,sign*16,-4),.63)
            cord((104,sign*17,-4),(112,sign*6,-4),.65)
            rod(q(111,1+sign*15,-2),q(111,1+sign*15,-4),1.2,(43,26,12),mat='sailwood')
    # Build the wheel as eight sectors around actual open mortises.
    def polar(a,r,z):
        return HUB+V((cos(a)*r,sin(a)*r,z))
    for i in range(8):
        a = tau*i/8+.18
        for j in range(6):
            t = a+tau*(j-3)/48
            u = t+tau/48
            for lo,hi in [(3,8),(8,12),(12,16)]:
                if lo==8 and 1<=j<=4:
                    continue
                pts = [polar(t,lo,-6),polar(t,hi,-6),polar(u,hi,-6),polar(u,lo,-6)]
                face(pts,tint((107,62,28),1-.24*sin(t)),'sailwood')
                # Faces inside the brass rim and the holes only.
                walls = [1] if hi == 16 else []
                if lo == 8:
                    walls.append(2 if j == 0 else 0)
                elif 1 <= j <= 4:
                    walls.append(1 if hi == 8 else 3)
                for k in walls:
                    l = (k+1)%4
                    depth = V((0,0,5))
                    face([pts[l],pts[k],pts[k]+depth,pts[l]+depth],
                         tint((77,43,22),1-.48*sin(t)),'sailwood')
        rod(polar(a,15,-6),polar(a+tau/8,15,-6),.73,(142,94,44),mat='sailwood')
    for z,radius,c in [(-7,7,(62,33,14)),(-9,5.8,(101,57,24)),(-11,4.5,(96,50,17))]:
        rod(HUB,HUB+V((0,0,z)),radius,c,16,mat="sailwood")


def tower():
    # Side light grazes the board ends. Keep a warm floor under the shelf
    # shadow so the overlapping courses remain legible in the recess.
    for i in range(32):
        y = 274-i*5.12
        a = 222+.111*(273-y)+r(-3,2)
        b = 347+.05*(y-218)+r(-3,3)
        d = 53+.092*(273-y)+r(-2,1)
        c = tint((73,43,23),r(.68,1.14))
        offset = r(-2,2)
        plank(a,y,b,y+offset,d+6,10,11,(18,10,5))
        shade = .14+.76*min(1,max(0,abs(y-175)-18)/21)
        light = [1.14,.87,.53,.22,.13,.21,.45]
        if y > 234:
            light[3:] = [k*.76 for k in light[3:]]
        course = [tint(c,max(.04,shade*k)) for k in light]
        for j in range(6):
            x1,x2 = a+(b-a)*j/6, a+(b-a)*(j+1)/6
            plank(x1-.2,y+offset*j/6,x2+.2,y+offset*(j+1)/6,d,6.3,7,
                  course[j],roll=r(-.23,.06),end_color=course[j+1])
        if i%3:
            plank(a-2,y-2.2,a+r(12,58),y-2+r(-1,1),d-4,.8,1,
                  tint((94,68,42),r(.32,1)*(.5 if 145<y<201 else 1)))
    for y in (208,213,216):
        plank(226,y-3,349,y+2,43,3,8,(37,22,15))
        plank(229,y-4,307,y,38,.85,2,(98,76,59))
    for x,y,u,v in [(231,226,271,228),(224,239,258,241),(225,254,200,273),
                    (206,267,264,275),(347,250,365,275),(327,264,353,280)]:
        plank(x,y,u,v,35,r(3,7),9,(46,26,15),roll=.23)
    # Recessed door, jambs, head board, threshold timbers and scattered ends.
    panel(280,232,325,275,38,(10,5,3))
    for x in (281,287,316,323):
        plank(x,234,x-1,275,33,4.8,9,(28,14,7))
    plank(274,235,327,233,31,5,9,(27,13,8))
    plank(305,220,305,233,35,12,8,(43,31,17))
    plank(300,225,310,224,29,1.6,2,(107,92,69))
    for i in range(4):
        beam(p(293+i*6,270,30),p(281+i*6,283,-11),5.5,3,(37,20,10))
    for i in range(22):
        x = r(317,375) if i<14 else r(232,276)
        y = r(269,279)
        beam(p(x,y,29),p(x+r(-6,16),y+r(2,8),r(-4,12)),r(1.7,4),3,
             tint((50,31,16),r(.3,1.36)))
    # Hanging sign on the shadowed wall.
    face([p(316,155,35),p(334,157,35),p(328,204,35),p(309,202,35)],
         (40,39,34),'sign')
    # Timber framed upper storey and swept gable.
    face([p(245,113,70),p(301,-14,70),p(357,111,70),p(343,140,70)],(51,28,14),'timber')
    for x,y,u,v,w in [(245,90,252,130,7),(344,128,349,72,7),(249,111,346,117,8),
                       (254,119,328,27,5),(340,119,273,26,5),(244,81,265,114,3),
                       (327,109,352,69,3),(276,58,326,54,5),(277,117,324,114,6)]:
        plank(x,y,u,v,61,w,8,(59,32,16) if w==5 else (32,17,11))
    panel(284,87,315,115,56,(15,7,3))
    for x in (281,318):
        plank(x,87,x-1,118,51,5,7,(44,24,12))
    plank(278,118,320,116,49,4,8,(58,34,18))
    for sign in (-1,1):
        path = [(301,-14),(301+14*sign,-6),(300+29*sign,13),
                (298+48*sign,44),(294+66*sign,64),(292+83*sign,76)]
        for (x,y),(u,v) in zip(path,path[1:]):
            face([p(x,y,80),p(u,v,80),p(301,v+26,80),p(301,y+15,80)],(46,24,12),"timber")
            beam(p(x,y,49),p(u,v,49),13,40,(34,20,13))
            plank(x,y,u,v,32,6,6,(61,40,27))
            for j in range(4):
                a,b = j/4,(j+1)/4
                plank(x+(u-x)*a,y+(v-y)*a,x+(u-x)*b,y+(v-y)*b,
                      r(38,43),r(11,16),7,(27,18,14))
    plank(291,-14,311,-14,42,7,24,(57,33,18))


def guardian():
    # cOZJkHw1MEw f_00117 resolves the low statue and door ornament.
    def stone(x, y, d, rx, ry, rz, base):
        def point(i,j):
            a = tau*i/9
            b = tau*(j-2.5)/10
            n = V((cos(a)*cos(b),sin(b),sin(a)*cos(b)))
            light = max(0,-n.y*.72+n.x*.55-n.z*.39)
            return p(x+n.x*rx,y+n.y*ry,d+n.z*rz), tint(base,.37+.88*light+.9*light**10)
        for i in range(9):
            for j in range(5):
                ring = [point(i,j),point(i+1,j),point(i+1,j+1),point(i,j+1)]
                face([pt for pt,c in ring],[c for pt,c in ring])

    dark = (24,22,15)
    pale = (57,51,33)
    plank(251,277,273,277,15,6,15,(41,33,20))
    plank(250,274,274,274,15,1.6,16,(51,44,31))
    stone(264,266,18,8,8,7,dark)
    stone(262,262,16,6,6,6,dark)
    for side in (-1,1):
        x = 262+6*side
        rod(p(x,262,13),p(x-1,273,9),2.4,dark,9,1.6)
        stone(x-1,273,9,2.8,1.3,2.4,pale)
        stone(x,263,12,2.4,2.8,2.5,dark)
    stone(261,256,14,5.7,5.6,6,(39,35,24))
    stone(260,258,8,3.3,1.7,2.6,pale)
    stone(260,257,6,1.5,1.2,1.6,dark)
    for i in range(11):
        a = tau*i/11
        stone(262+5.5*cos(a),255+5.5*sin(a),14,1.9,2,2,pale)
    for x in (258,262):
        stone(x,255,8,1.25,1,1,(18,15,8))
    stone(305,224,26,5.6,4.7,4,(44,42,22))
    stone(305,225,22,2.4,1.4,2,(48,43,32))
    rod(p(305,227,24),p(305,233,24),1.6,(23,21,12),8,.25)


def shelves():
    # Crooked box duct, with raised lip and ferrules at each joint.
    path = [(343,112),(385,117),(431,123),(468,122),(531,124)]
    for (a,y),(b,v) in zip(path,path[1:]):
        plank(a-1,y,b+1,v,92,24,28,(59,46,30))
        plank(a,y-7,b,v-7,76,6,6,(96,80,59))
        plank(a,y-11,b,v-11,75,1.1,5,(155,133,94))
        plank(a,y-11,a-2,y+11,72,1.6,3,(49,34,20))
    # M1/M3: two battered uprights under the elbow. The diagonal ties
    # sit behind their faces, visible in the narrow mortise between them.
    for x,foot,base in [(523,519,(46,28,13)),(535,532,(37,23,13))]:
        for top,bottom,k,l in [(118,151,.89,.23),(151,198,.15,.43),
                               (198,247,.84,1.15),(247,274,.63,.34)]:
            def axis(y):
                return x+(foot-x)*(y-118)/156
            plank(axis(top),top,axis(bottom),bottom,82,12.6,13,
                  tint(base,k),end_color=tint(base,l),roll=.06)
    for y,h in [(153,45),(199,49)]:
        offset = (y-150)*.025
        for a,b in [(523,535),(535,523)]:
            plank(a-offset,y,b-offset-1,y+h,92,4.8,5,(17,9,5))
    # Recessed side knee, projecting tenon, bands and sunlit edge.
    plank(510,154,510,183,94,6,7,(15,8,4))
    plank(516,151,512,247,67,2.1,3,(12,6,3))
    plank(517,185,514,247,69,1.25,2,(144,110,74))
    plank(514,186,511,243,69,1.1,2,(130,96,59))
    for a,b,y in [(502,527,183),(518,541,199),(513,541,248)]:
        plank(a,y,b,y+1,62,4.6,9,(15,8,4))
        rod(p(522,y,57),p(522,y,55),1.25,(63,42,22))
    plank(515,126,541,127,67,22,14,(48,34,21))
    plank(480,149,545,148,41,7,24,(24,14,8))
    plank(485,151,545,151,24,3,8,(29,18,10))
    for a,b,y,slope in [(227,336,143,2),(468,557,145,0)]:
        for i in range(6):
            # World centres share the collision plane. Break up the edge
            # along Z, especially the staggered ends of the right deck.
            d = 15-i*6
            left = a+r(0,10) if i else a
            right = b-r(0,8) if i!=2 else b
            if a == 468:
                # Keep the measured span at z=0 and fill the full front lip.
                left = a if i == 2 else left+8
                right = b if i == 2 else right-7
                right += min(0,d+3)*(b-320)/FOCAL
            beam((left,y+1.6,d),(right,y+slope+1.6,d),3.2,7.6,
                 tint((40,26,15),r(.75,1.19)),roll=r(-.15,.16))
        plank(a,y+.1,b,y+slope+.1,-19,1,1,(106,77,46))
    for x,y,u,v in [(468,153,541,153),(471,147,550,148),(478,150,546,151),
                    (501,155,543,154),(235,146,329,149)]:
        plank(x,y,u,v,3,r(1.9,2.8),12,(29,17,9))


def shed():
    panel(431,245,521,288,16,(19,10,5))
    for i in range(15):
        x = 432+6*i
        plank(x,247,x+r(-1,1),r(286,290),10,6,10,
              tint((22,14,8),r(.5,1.12) if 5<i<10 else r(.13,.36)))
    for i in range(6):
        plank(432+i*4,254,433+i*4,287,1,1.6,3,(14,10,7))
    for x in (432,459,497,516):
        plank(x,248,x+1,290,2,4,9,(15,10,7))
    for x in (430,464,494):
        plank(x,288,x+27,287,1,2,5,(13,9,6))
    # Red-brown pantiles run in courses down both pitches to deep eaves.
    for direction in (-1,1):
        def tile(t, z, lift=0):
            return p(462+direction*44*t+7*z,232+10*t+12*z+lift,43-58*z)
        for j in range(12):
            z = j/12
            for i in range(4):
                a,b = i/4,(i+1)/4
                c = tint((40,20,13),r(.61,1.35))
                beam(tile(a,z,1),tile(b+.02,z,1),2.4,6,c)
                rod(tile(a,z),tile(b+.02,z),1.19,c,5)
                rod(tile(a,z,-1.3),tile(b,z,-1.3),.37,tint(c,2.3),4)
        beam(tile(1,0),tile(1,1),3,3,(29,13,7))
        beam(tile(0,1),tile(1,1),4,5,(33,12,7))
    rod(p(462,231,43),p(469,244,-15),2,(52,23,12))
    plank(513,245,544,256,1,4,14,(43,21,10))


def fence(a,b,n):
    a,b = V(a), V(b)
    for i in range(n+1):
        x,y,d = a.lerp(b,i/n)
        post = i in (0,n) or (n>11 and i%6==0)
        w = 3.5 if post else 1.65
        h = r(15,19) if post else r(10,15)
        dx = r(-1,2)
        c = tint((40,23,12),r(.66,1.28))
        beam((x,y+6,d),(x+dx,y-h,d),w,w,c)
        if post:
            for f in (0,3):
                rod((x+dx,y-h+f,d),(x+dx,y-h+f+1.7,d),3,c)
    beam(a-V((0,12,0)),b-V((0,12,0)),2.6,3,(46,28,14))


def boundaries():
    for x,y,sign,w in [(43,126,-1,9),(610,54,1,14)]:
        plank(x,y,x+sign,286,0,w,13,(58,50,47),roll=sign*.18,end_color=(23,11,4))
        for i in (6,9):
            plank(x-w/2-1,y+i+1,x+w/2+1,y+i-1,-8,1.25,1.5,(196,167,115))
        beam(p(x+sign*w/2,y+6,-4),p(x+sign*122,y+228,9),1.15,1,(187,142,74))
    fence(p(36,276,-18),p(59,265,64),7)
    fence(p(143,282,-16),p(155,287,-47),4)
    fence(p(155,287,-47),p(275,297,-63),24)
    fence(p(575,279,50),p(622,300,-38),10)
    for i in range(12):
        x = 138+i*27
        y = 254+5*cos(i*.83)+i*.49
        plank(x,y,x+30,y+r(-3,3),127,18,21,tint((49,31,12),r(.55,1.21)),roll=r(-.36,.36))


def flower(x,y,d,size,pink=False,visibility=1):
    k = 1+d/FOCAL
    rod(p(x,y,d+1),p(x+size*.3,y+size*2.1,d+1),k*size*.064,
        tint((81,62,10),visibility),5)
    c = (99,59,70) if pink else (150,106,32)
    panel(x-size,y-size,x+size,y+size,d,tint(c,visibility),'petal')


def distant_mill(x,y,d,s,angle,c):
    def at(a,b,h=0):
        return p(x+a*s,y+b*s,d+h)
    # at() corrects positions for perspective. Give the nearer edges enough
    # thickness to survive the lens pass, especially on the smaller mill.
    width = s*(1+d/FOCAL)
    rod(at(-5,42),at(1,-9),16*width,c,9,8*width)
    rod(at(0,-8),at(2,-20),10*width,c,9,1)
    beam(at(0,11),at(22,41),3*width,3*width,c)
    for j in range(4):
        t = radians(angle+90*j)
        beam(at(0,0,-32),at(36*cos(t),36*sin(t),-32),8*width,3*width,c)
        beam(at(33*cos(t)+6*sin(t),33*sin(t)-6*cos(t),-33),
             at(33*cos(t)-6*sin(t),33*sin(t)+6*cos(t),-33),2*width,3*width,c)


def landscape():
    panel(-300,-320,940,300,1950,WHITE,'sky')
    # Two independently receding horizons behind the near grass.
    for d,y,phase in [(1450,164,.2),(730,208,1.3)]:
        def hill(u):
            return y-5*cos(u/51+phase)-4*cos(u/112+phase)-1.3*sin(u/19)
        for u in range(-200,840,10):
            a,b = hill(u),hill(u+10)
            for h,j,c1,c2 in [(0,22,(135,78,3),(104,52,0)),
                              (22,53,(104,52,0),(85,39,0)),
                              (53,180,(85,39,0),(149,81,6))]:
                if d == 730:
                    c1,c2 = {0:((85,35,2),(108,55,3)),22:((108,55,3),(89,42,1)),
                             53:((89,42,1),(133,72,4))}[h]
                face([p(u,a+h,d),p(u+10,b+h,d),p(u+10,b+j,d),p(u,a+j,d)],
                     [c1,c1,c2,c2],'wheat',
                     [(u/204,h/160),((u+10)/204,h/160),((u+10)/204,j/160),(u/204,j/160)])
    distant_mill(202,165,1180,.34,34,(42,28,6))
    distant_mill(434,163,512,.96,23,(12,6,0))
    for x,y in [(406,201),(449,213),(497,211),(573,215),(160,182)]:
        flower(x,y,436,6,visibility=.76)
    for i in range(21):
        x,y = r(-85,730),r(191,257)
        flower(x,y,r(302,449),r(2,6),visibility=r(.66,.96))
    for x,y,d,size in [(118,217,230,8),(140,210,268,7),(142,230,97,10),
                       (657,259,-31,15),(-34,266,-10,13),(561,338,-196,11)]:
        flower(x,y,d,size,visibility=.94 if size<9 else 1)
    for x,y,d,size in [(38,273,-24,7),(207,261,53,6),(216,263,50,5),(402,265,44,6)]:
        flower(x,y,d,size,True)


PROFILE = [(43,280),(104,277),(236,282),(355,287),(501,288),(610,287)]


def ground(x,d):
    y = np.interp(x, *zip(*PROFILE))
    # The lip of the worn path breaks into clumps past the collision lane.
    return y-min(1,max(0,(abs(d)-38)/55))*(2+1.5*sin(x*.14+d*.04)+1.5*cos(x*.28+d*.11))


def meadow():
    xs = [-200,-120,0] + [x for x,y in PROFILE] + [760,870]
    for x,u in zip(xs,xs[1:]):
        for d in range(-340,340,20):
            coords = [(x,d+20),(u,d+20),(u,d),(x,d)]
            face([(a,ground(a,b),b) for a,b in coords], WHITE, 'field',
                 [((a+120)/880,(b+340)/680) for a,b in coords])
    for i in range(1900):
        x = r(-122,770)
        d = r(-302,-107+14*sin(x*.051)) if i%2 else r(132,305)
        y = ground(x,d)
        k = min(1,(abs(d)-57)/86)
        h = r(1.1,3.2)*k
        w = r(.7,2.0)
        light = 1-.88*exp(-((x-466)/111)**2-((d+42)/99)**2)
        light += .056*cos(.15*x+.09*d) + .057*sin(.09*x-.11*d)
        c = tint((123,63,4),r(.86,1.11)*light)
        face([(x-w,y+2,d),(x+w,y+2,d),(x+w*.45+h*.4,y-h,d-1),(x+h*.4,y-h-2,d-1)],
             [tint(c,.9),tint(c,.9),tint(c,1.08),c])


def export():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name,(verts,colors,uvs,tris) in batches.items():
        origin = HUB if name in ('sailwood','canvas') else V((320,280,0))
        mesh = bpy.data.meshes.new(name)
        points = [((x-origin.x)/39,(d-origin.z)/39,(origin.y-y)/39) for x,y,d in verts]
        mesh.from_pydata(points,[],tris)
        uv = mesh.uv_layers.new()
        coords = np.array(uvs,'f')
        coords[:,1] = 1-coords[:,1]
        uv.data.foreach_set("uv",coords[np.ravel(tris)].ravel())
        attr = mesh.color_attributes.new(name='Light',type='FLOAT_COLOR',domain='POINT')
        attr.data.foreach_set("color",np.column_stack([np.asarray(colors,'f')/255,np.ones(len(colors),'f')]).ravel())
        mesh.color_attributes.active_color = attr
        mesh.update()
        obj = bpy.data.objects.new(name,mesh)
        obj.location = ((origin.x-320)/39,origin.z/39,(280-origin.y)/39)
        bpy.context.collection.objects.link(obj)
    bpy.ops.export_scene.gltf(filepath=str(OUT/'windmill.glb'),export_format='GLB',
        export_materials='NONE',export_vertex_color='ACTIVE',export_animations=False,
        export_cameras=False,export_lights=False,export_yup=True)


textures()
tower()
guardian()
shelves()
shed()
boundaries()
sails()
landscape()
meadow()
export()
