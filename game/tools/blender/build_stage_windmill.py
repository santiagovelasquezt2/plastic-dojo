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
    light = .235 + .685*edge**1.21 + .069*noise(5, 6) + .034*noise(32, 9) + .014*noise(384, 480)
    # Backlit transverse reeds and a softer shadow where cloth wraps each batten.
    light -= .096*np.exp(-np.square(np.sin(3*tau*x)*9))
    light -= .045*np.exp(-np.square(np.sin(tau*x)*6))
    for a, b in [(.06,.17),(.09,.26),(.76,.96),(.86,.06),(.46,.87)]:
        light -= .24*np.exp(-((x-a)**2*9000+(y-b)**2*750))
    save('canvas', light[..., None]*[200, 153, 75] + (1-edge[..., None])*[8, 3, 1])
    # M2 shows the upper plume running up and right from the horizon.
    u, v = x*1240-300, y*620-320
    keys = [(-320,(164,208,239)),(22,(191,226,248)),(87,(199,229,251)),
            (102,(205,226,248)),(129,(222,231,213)),(147,(231,221,158)),
            (172,(219,178,76)),(300,(183,121,42))]
    sky = np.stack([np.interp(v, [k for k,c in keys], [c[i] for k,c in keys])
                    for i in range(3)], -1)
    plume = np.zeros_like(u)
    for i in range(23):
        t = i/22
        width = 16 + 15*t
        plume += (1-t)**.7*np.exp(-((u-422-39*t+r(-4,4))**2+
                                   (v-136+39*t+r(-5,5))**2)/width**2)
    sky += np.minimum(plume[...,None]*.09, 1)*[14,11,16]
    sky += np.exp(-((v-151)/19)**2)[...,None]*[5, 2, 4]
    sky += np.exp(-((u-410)/170)**2-((v-143)/33)**2)[...,None]*[6,6,10]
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
    # Foot traffic fades into the grass along a ragged, meandering edge.
    wear = np.clip(1.27-((u-322)/285)**6-((d-14*np.sin(u*.014))/77)**4
                   + grain*2 + field*1.7, 0, 1)
    track = np.array([90, 51, 9]) + field[...,None]*[69,50,20]
    track += (pool(142,6,74,44)+pool(344,-34,115,57))[...,None]*[52,48,21]
    soil += (track-soil)*wear[...,None]
    # Amber skylight persists outside the contact line of the buildings.
    shadow = .70*pool(299,46,104,45)+.94*pool(507,-32,104,87)+.42*pool(45,1,35,44)
    shadow += .22*pool(470,-103,96,60)+.55*pool(364,48,141,50)
    bounce = (1+field[...,None])*[38,13,4]
    soil += (bounce-soil)*np.clip(shadow,0,1)[...,None]
    soil *= (1-.46*pool(470,1,57,16)-.35*pool(324,7,66,18))[...,None]
    # Contact shadows under the guardian and curved run of pickets.
    soil *= (1-.47*pool(263,8,24,20)-.32*pool(207,-55,76,15))[...,None]
    soil += pool(193,-54,57,29)[...,None]*[15,9,2]
    save('field', soil)

    # Small radial petals with orange discs. The same head is tinted pink
    # along the fence. The alpha only clips the outer edge of the petals.
    size = 256
    y, x = np.mgrid[-128:128,-128:128]
    col = np.zeros((size,size,4))
    for j in range(18):
        a = j*tau/18 + r(-.04,.04)
        s, t = x*cos(a)+y*sin(a), y*cos(a)-x*sin(a)
        radius = ((s-68)/r(48,58))**2 + (t/r(12,17.5))**2
        value = (.60+.003*s-.10*radius)*r(.91,1.09)
        col[radius < 1] = (value[...,None]*[252,225,199,0])[radius < 1]
        col[radius < 1,3] = 255
    radius = np.hypot(x,y)
    center = .9 - .37*(radius/43)**2 + noise(90,90)*.05
    col[radius<43] = (center[...,None]*[193,132,60,0])[radius<43]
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
    wood = (65,41,23)
    line = (113,81,45)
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
        spar((2,0),(35,0),6.6)
        spar((33,-18),(33,18),4.3)
        stations = [(33,0,15),(73,1,14),(110,2,15),(147,1,17),(192,-3,21)]
        for i,((a,s,h),(b,t,j)) in enumerate(zip(stations,stations[1:])):
            u = i%2*.5
            face([q(a,s-h,1),q(b,t-j,1),q(b,t+j,1),q(a,s+h,1)],
                 tint(WHITE,r(.935,1.04) * (.97 if blade == 0 else 1)), 'canvas',[(u,0),(u+.5,0),(u+.5,1),(u,1)])
            for sign in (-1,1):
                spar((a,s+h*sign),(b,t+j*sign),(5.7 if sign<0 else 4.6)+.6*sin(i*4+blade),tint(wood,r(.87,1.12)))
        spar((110,-17,-1),(110,20,-1),3.2)
        spar((193,-29,-1),(193,23,-1),5.7)
        spar((190,-24,0),(190,19,0),2.2)
        for sign in (-1,1):
            spar((190,-3+sign*21),(199,-3+sign*21),3.9)
            cord((13,7*sign,-4),(35,17*sign,-4))
            for k in range(2):
                cord((32+k*3,sign*11,-3),(35+k*3,sign*18,-3))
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
            for lo,hi in [(3,8),(8,12),(12,17.5)]:
                if lo==8 and 1<=j<=4:
                    continue
                pts = [polar(t,lo,-6),polar(t,hi,-6),polar(u,hi,-6),polar(u,lo,-6)]
                face(pts,tint((96,51,19),1-.24*sin(t)+.08*cos(3*a)),'sailwood')
                # Faces inside the brass rim and the holes only.
                walls = [1] if hi == 17.5 else []
                if lo == 8:
                    walls.append(2 if j == 0 else 0)
                elif 1 <= j <= 4:
                    walls.append(1 if hi == 8 else 3)
                for k in walls:
                    l = (k+1)%4
                    depth = V((0,0,5))
                    face([pts[l],pts[k],pts[k]+depth,pts[l]+depth],
                         tint((77,43,22),1-.48*sin(t)),'sailwood')
        rod(polar(a,16,-6),polar(a+tau/8,16,-6),1.12,(115,74,33),mat='sailwood')
    for z,radius,c in [(-7,7,(62,33,14)),(-9,5.8,(101,57,24)),(-11,4.5,(96,50,17))]:
        rod(HUB,HUB+V((0,0,z)),radius,c,16,mat="sailwood")


def tower():
    # Side light grazes the board ends. Keep a warm floor under the shelf
    # shadow so the overlapping courses remain legible in the recess.
    for i in range(32):
        y = 274-i*5.12
        a = 224+.133*(273-y)+r(-3,2)
        b = 347+.05*(y-218)+r(-3,3)
        d = 53+.092*(273-y)+r(-2,1)
        c = tint((73,43,23),r(.68,1.14))
        offset = r(-2,2)
        plank(a,y,b,y+offset,d+6,10,11,(18,10,5))
        shade = .30+.60*min(1,max(0,abs(y-175)-14)/25)
        light = [1.14,.87,.53,.26,.17,.25,.48]
        if y > 234:
            light[3:] = [k*.76 for k in light[3:]]
        course = [tint(c,max(.04,shade*k)) for k in light]
        for j in range(6):
            x1,x2 = a+(b-a)*j/6, a+(b-a)*(j+1)/6
            plank(x1-.2,y+offset*j/6,x2+.2,y+offset*(j+1)/6,d,6.3,7,
                  course[j],roll=r(-.23,.06),end_color=course[j+1])
        if i%3:
            plank(a-2,y-2.2,a+r(12,58),y-2+r(-1,1),d-4,.8,1,
                  tint((94,68,42),r(.32,1)*(.42 if 145<y<201 else 1)))
    # Broad moulding with a worn bevel and a shadow under the return.
    for y,w,c in [(207,3,(31,18,10)),(211,6,(62,40,27)),(215,3,(25,14,9))]:
        plank(227,y-3,347,y+2,43,w,9,c,end_color=tint(c,.43),roll=.12)
    plank(229,206,302,209,37,1.3,2,(77,51,32),end_color=(36,21,14))
    for x,y,u,v in [(231,226,271,228),(224,239,258,241),(225,254,200,276),
                    (206,269,264,275),(347,250,365,275),(327,264,353,280)]:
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
    # Short boards resting against the door sill and under the flowers.
    for x,y,u,v in [(198,270,236,276),(207,273,248,279),(327,272,369,282),(344,274,379,277)]:
        beam(p(x,y,21),p(u,v,6),4,6,(34,19,10),end_color=(19,11,8))
    # Hanging sign on the shadowed wall.
    face([p(316,155,35),p(334,157,35),p(328,204,35),p(309,202,35)],
         (40,39,34),'sign')
    # The front truss sits forward of the warm infill and behind the rotor.
    # Carry the infill right down to the sill between the angled corner posts.
    for side in (-1,1):
        face([p(300,-7,74),p(296+side*73,75+side*9,74),p(300+side*51,121,74),
              p(300,121,74)],[(45,21,10),(99,58,26),(79,44,21),(64,32,14)],'timber')
        plank(300+side*57,75,300+side*49,124,61,8,11,(39,20,11))
        plank(300+side*26,32,300+side*35,120,62,6,8,(29,13,8))
        plank(300+side*49,113,300-side*23,40,56,7,8,(31,15,7))
        plank(300+side*27,117,300+side*55,81,56,5,7,(37,18,8))
        # Straight pitched rafters with short exposed tile ends at each eave.
        x = 292+side*81
        y = 86+side*6
        beam(p(300,-6,57),p(x,y,57),12,32,(32,18,12))
        plank(300,-6,x,y,34,6,6,(56,34,21))
        for j in range(10):
            a,b = j/10,(j+1)/10
            plank(300+(x-300)*a,-6+(y+6)*a,300+(x-300)*b,-6+(y+6)*b,
                  r(39,43),r(12,15),7,(26,17,13))
    plank(239,114,349,121,49,8,9,(34,16,9))
    plank(270,116,325,71,46,5.5,6,(28,12,7))
    # Fascia closes the short return where the right pitch meets the duct.
    face([p(348,80,58),p(374,92,58),p(371,108,58),p(348,104,58)],
         (27,15,9),'timber')
    plank(348,81,372,99,50,6,10,(29,17,10))
    plank(292,-7,309,-7,42,7,24,(57,33,18))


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
    path = [(343,112),(385,118),(431,126),(468,125),(539,128)]
    for (a,y),(b,v) in zip(path,path[1:]):
        plank(a-1,y,b+1,v,92,24,28,(69,53,37))
        plank(a,y-7,b,v-7,76,6,6,(101,84,63))
        plank(a,y-11,b,v-11,75,1.1,5,(155,133,94))
        plank(a,y-11,a-2,y+11,72,1.2,3,(66,51,35))
    # M1/M3: two battered uprights under the elbow. The diagonal ties
    # sit behind their faces, visible in the narrow mortise between them.
    for x,foot,base in [(523,519,(54,35,23)),(535,532,(44,28,19))]:
        for top,bottom,k,l in [(134,151,.68,.27),(151,198,.21,.55),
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
    plank(518,185,515,247,61,1.8,2,(220,172,127))
    plank(514,186,511,243,61,1.2,2,(166,126,87))
    for a,b,y in [(502,527,183),(518,541,199),(513,541,248)]:
        plank(a,y,b,y+1,62,4.6,9,(15,8,4))
        rod(p(522,y,57),p(522,y,55),1.25,(63,42,22))
    plank(521,137,540,138,78,6,11,(53,37,24))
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
            rise = 0 if i == 2 else 1.15*sin(2.7*i)
            beam((left,y+1.6+rise,d),(right,y+slope+1.6-rise,d),3.2,7.6,
                 tint((40,26,15),r(.75,1.19)),roll=r(-.15,.16))
        plank(a,y+.1,b-14,y+slope+.1,-19,.9,1,(92,66,37),end_color=(45,30,16))
    for x,y,u,v in [(478,146,514,143),(483,150,542,147),(522,144,550,146)]:
        plank(x,y,u,v,-20,1.8,4,(65,44,26),roll=.25)
    for x,y,u,v in [(468,153,541,153),(471,147,550,148),(478,150,546,151),
                    (501,155,543,154),(235,146,329,149)]:
        plank(x,y,u,v,3,r(1.9,2.8),12,(29,17,9))


def shed():
    panel(431,245,521,288,16,(19,10,5))
    face([p(421,255,34),p(431,249,16),p(431,288,16),p(421,283,34)],(14,7,3),'timber')
    for i in range(15):
        x = 432+6*i
        plank(x,247,x+r(-1,1),r(286,290),10,6,10,
              tint((27,17,10),r(.62,1.12) if 5<i<10 else r(.16,.36)))
    for i in range(6):
        plank(432+i*4,254,433+i*4,287,1,1.6,3,(14,10,7))
    for x in (432,459,497,516):
        plank(x,248,x+1,290,2,4,9,(15,10,7))
    for x in (430,464,494):
        plank(x,288,x+27,287,1,2,5,(13,9,6))
    # Diagonal ridge. The broad pitch faces the camera, the other recedes
    # towards the pier. Overlapping clay channels taper towards the eave.
    def tile(t, z, lift=0):
        return p(462+51*z-(44+6*z)*t,232+9*z+(10+3*z)*t+lift,56-39*z-36*t)

    face([tile(0,0),tile(0,1),tile(1,1),tile(1,0)],(47,18,10),'timber')
    for j in range(17):
        z = j/16
        for i in range(4):
            a,b = i/4,(i+1)/4
            c = tint((55,26,15),r(.72,1.24))
            rod(tile(a,z),tile(b+.016,z),1.18,c,5,.96)
            lip = .9 + .2*cos(j*4)
            rod(tile(a,z,-lip),tile(b,z,-lip),.51,tint(c,2.15),4)
    for t in (.25,.5,.75,1):
        beam(tile(t,0,-.75),tile(t,1,-.75),.79,3,(27,12,7))
    beam(tile(1,0),tile(1,1),3.4,4,(36,15,7))
    beam(tile(0,1),tile(1,1),4.4,6,(34,13,7))
    rod(tile(0,0,-1),tile(0,1,-1),1.75,(60,26,13))
    face([tile(0,0),p(492,247,64),p(544,254,0),tile(0,1)],(31,13,8),'timber')
    face([tile(0,1),p(544,254,0),p(463,257,-15)],(15,7,4),'timber')
    beam(tile(0,1),p(544,255,0),3.7,8,(40,19,10))


def fence(a,b,n):
    a,b = V(a), V(b)
    far_right = a.x > 500
    height = 1.35 if far_right else 1
    for i in range(n+1):
        x,y,d = a.lerp(b,i/n)
        post = i in (0,n) or (n>11 and i%6==0)
        w = 3.5 if post else 1.65
        h = r(15,19) if post else r(10,15)
        h *= height
        dx = r(-1,2) + (3 if far_right else 0)
        c = tint((40,23,12),r(.66,1.28))
        foot = c if far_right else (107,67,20)
        beam((x,y+6,d),(x+dx,y-h,d),w,w,foot,end_color=c)
        if post:
            for f in (0,3):
                rod((x+dx,y-h+f,d),(x+dx,y-h+f+1.7,d),3,c)
    cap = V((3 if far_right else 0,-12*height,0))
    beam(a+cap,b+cap,2.6,3,(46,28,14))
    bevel = cap-V((0,1.2,1.6))
    beam(a+bevel,b+bevel,.8,1,(99,68,31),end_color=(56,33,12))


def boundaries():
    for x,y,sign,w in [(43,126,-1,9),(610,54,1,14)]:
        plank(x,y,x+sign,286,0,w,12,(75,58,49),roll=sign*.14,end_color=(46,23,9))
        plank(x-w*.37,y+10,x+sign-w*.37,279,-6,.85,1,(104,76,46),
              end_color=(68,35,14))
        for i in (6,9):
            plank(x-w/2-.7,y+i+1,x+w/2+.7,y+i-1,-8,1.05,1.5,(132,104,71))
        beam(p(x+sign*w/2,y+6,-4),p(x+sign*122,y+228,9),1.05,1,(148,109,58))
    fence(p(36,276,-18),p(59,265,64),7)
    fence(p(143,282,-16),p(155,291,-47),4)
    fence(p(155,291,-47),p(275,299,-63),23)
    fence(p(572,281,30),p(622,302,-65),10)
    # Earth piled against the back of the retaining boards.
    face([p(140,256,141),p(466,260,141),p(466,280,141),p(140,275,141)],
         [(59,33,10),(35,16,6),(42,20,6),(88,45,8)],'wheat')
    for i in range(12):
        x = 138+i*27
        y = 254+5*cos(i*.83)+i*.49
        plank(x,y,x+30,y+r(-3,3),127,18,21,tint((49,31,12),r(.55,1.21)),roll=r(-.36,.36))


def flower(x,y,d,size,pink=False,visibility=1):
    k = 1+d/FOCAL
    rod(p(x,y,d+1),p(x+size*.3,y+size*2.1,d+1),k*size*.064,
        tint((81,62,10),visibility),5)
    c = (92,56,64) if pink else (137,95,25)
    panel(x-size,y-size,x+size,y+size,d,tint(c,visibility),'petal')


def distant_mill(x,y,d,s,angle,c):
    def at(a,b,h=0):
        return p(x+a*s,y+b*s,d+h)
    # at() corrects positions for perspective. Give the nearer edges enough
    # thickness to survive the lens pass, especially on the smaller mill.
    width = s*(1+d/FOCAL)
    # Bury the foot in the nearer ridge, which occludes the foundation.
    foot = (-10,58) if s > .5 else (-5,43)
    rod(at(*foot),at(2,-9),18*width,c,9,8*width)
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
    for d,y,phase in [(1450,164,.2),(730,201,1.3)]:
        def hill(u):
            slope = -4*exp(-((u-420)/48)**2) if d == 730 else 0
            return y+slope-5*cos(u/51+phase)-4*cos(u/112+phase)-1.3*sin(u/19)
        for u in range(-200,840,10):
            a,b = hill(u),hill(u+10)
            for h,j,c1,c2 in [(0,22,(129,73,2),(104,52,0)),
                              (22,53,(104,52,0),(85,39,0)),
                              (53,180,(85,39,0),(149,81,6))]:
                if d == 730:
                    c1,c2 = {0:((85,35,2),(108,55,3)),22:((108,55,3),(89,42,1)),
                             53:((89,42,1),(133,72,4))}[h]
                face([p(u,a+h,d),p(u+10,b+h,d),p(u+10,b+j,d),p(u,a+j,d)],
                     [c1,c1,c2,c2],'wheat',
                     [(u/204,h/160),((u+10)/204,h/160),((u+10)/204,j/160),(u/204,j/160)])
    distant_mill(202,165,1180,.34,34,(53,37,12))
    distant_mill(434,163,823,.96,23,(19,12,5))
    for x,y in [(406,201),(449,213),(497,211),(573,215),(160,182)]:
        flower(x,y,436,5.7,visibility=.84)
    for i in range(9):
        x,y = r(-85,730),r(191,257)
        flower(x,y,r(302,449),r(2,6),visibility=r(.48,.68))
    for x,y,d,size in [(118,217,230,8),(140,210,268,7),(142,230,58,10),
                       (651,259,-31,17),(-34,266,-10,15),(561,338,-171,12)]:
        flower(x,y,d,size,visibility=1.13 if size<9 or d < -100 else 1)
    for x,y,d,size in [(38,273,-24,7),(207,261,21,6.7),(216,263,19,5.8),(402,265,44,6)]:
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
        light = 1-.62*exp(-((x-466)/111)**2-((d+42)/99)**2)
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
