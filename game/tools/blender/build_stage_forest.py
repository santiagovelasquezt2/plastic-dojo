"""Staring Forest, Blender 4.3 background build. No external image inputs.

Dimensions are in F1 pixels on the fighting plane. X right, Y down, D away
from the camera. cast() locates a surveyed landmark at its estimated depth.
The relief, canopy cutouts, surface grain and distant haze are procedural.
"""
from collections import defaultdict
from math import cos, sin, pi, exp, ceil, tau, radians
from pathlib import Path
import random

import bpy
from mathutils import Vector
import numpy as np
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[2] / "assets/stages/staring_forest"
TEX = OUT / "textures"
TEX.mkdir(parents=True, exist_ok=True)
F = 180 / np.tan(radians(17.5))
METRE = 45 / 1.7
rng = random.Random(722)
rand = rng.uniform
noise_rng = np.random.default_rng(323)
batches = defaultdict(lambda: ([], [], [], []))
WHITE = (255, 255, 255)


def cast(x, y, d):
    return Vector((320+(x-320)*(1+d/F), 180+(y-180)*(1+d/F), d))


def tint(c, k):
    return tuple(max(0, min(255, a*k)) for a in c)


def grid(name, rows):
    """Shared vertices along a run of rings or a tessellated patch."""
    points, colors, tex, tris = batches[name]
    for j, row in enumerate(rows):
        n = len(row)
        for i, (pt, col, uv) in enumerate(row):
            t = len(points)
            points.append(pt)
            colors.append(col)
            tex.append(uv)
            if i and j:
                tris.extend([(t-n-1,t-n,t), (t-n-1,t,t-1)])


def quad(pts, cols, name="grain", uv=((0,0),(1,0),(1,1),(0,1))):
    if isinstance(cols[0], (int,float)):
        cols = [cols]*4
    v = list(zip(pts,cols,uv))
    grid(name, [v[:2],v[3:1:-1]])


def noise(w, h, size=512):
    a = noise_rng.normal(size=(h,w)).astype('f')
    im = Image.fromarray(np.tile(a, (3,3)))
    return np.asarray(im.resize((size,size),Image.Resampling.BICUBIC,box=(w,h,2*w,2*h)))


def save(name, pixels):
    Image.fromarray(np.clip(pixels,0,255).astype('uint8')).convert("RGB").save(TEX / (name+".png"))


def bell(x, y, a, b, w, h):
    return np.exp(-((x-a)/w)**2-((y-b)/h)**2)


def carving(lean):
    """Sculpt the two heads as courses of individual relief blocks.

    The depth field generates both the chisel work and grazing light. Keep
    fine grooves in the baked map, sample the broad forms into the mesh.
    """
    name = "inclined" if lean else "upright"
    ox,oy,depth,scale,angle = ((216,239,275,.735,-.176) if lean else (347,221,175,1,0))
    def point(u,v,d):
        x = ox + scale*(u*cos(angle)-v*sin(angle))
        y = oy + scale*(u*sin(angle)+v*cos(angle))
        return cast(x,y,depth+scale*d)

    y,x = np.mgrid[-146:76:512j,-119:115:512j]
    grit = noise(180,180)
    wear = noise(48,46)
    x = x+.15*wear+.35*noise(9,8)
    y = y+.14*noise(63,63)+.38*noise(11,12)
    def spot(a,b,w,h):
        return bell(x,y,a,b,w,h)
    def ridge(q,w):
        return np.exp(-(q/w)**2)

    # Broad round cheeks flanking the projecting nose and two-part lip.
    relief = 5 - .0016*x*x + 5*spot(0,4,55,38)
    relief += 6*spot(40,9,23,15)+5*spot(-40,9,24,17)
    relief += 12*spot(0,-5,10,30)+16*spot(0,19,13,12)
    relief += 4*spot(11,23,5,5)+4*spot(-11,23,5,5)
    lip = y-45+.003*x*x
    relief += (8*ridge(lip+5,4)+9*ridge(lip-3,5))*ridge(x,22)
    relief += 6*spot(0,59,30,10)
    relief -= 3*ridge(abs(x)-25+.28*(y-37),3)*ridge(y-44,22)
    # Brow ledge, paired concentric rings in the split forehead medallion.
    relief += 10*ridge(y+46-.002*(65-abs(x))**2,6)
    disk = np.hypot(x,y+70)
    relief += 4*ridge(disk-13,2)+6*ridge(disk-7.5,3)
    relief += 3*ridge(y+69,9)
    # One closed eyelid, and the deeply incised circular iris of the open eye.
    eye_light = np.zeros_like(x)
    shadow = np.ones_like(x)
    for side in [-1,1]:
        u = side*x-36
        v = y+23+.145*u
        q = np.hypot(u/16,v/10)
        arch = v+7-.018*u*u
        relief -= 9*ridge(q,1.2)
        relief += 8*ridge(q,.81)+2.6*ridge(q-1.02,.16)
        relief += 4*ridge(arch,2.7)*ridge(u,16)
        shadow *= 1-.78*ridge(arch+4,4)*ridge(u,20)
        eye_light += 60*ridge(arch,1.4)*ridge(u+3,13)
        if side < 0 and not lean:
            line = v+1-.009*u*u
            relief -= 5*ridge(line,1.45)*ridge(u,17)
            shadow *= 1-.98*ridge(line,2.4)*ridge(u,20)
            eye_light += 100*ridge(line-4,2.15)*ridge(u+3,11)
        else:
            iris = np.hypot(u+1,v*1.05)
            relief += 2*ridge(iris-6.6,.9)-3*ridge(iris,3)
            eye_light += (109 if not lean else 58)*ridge(q,.85)
            eye_light += 50*ridge(v-7+.009*u*u,1.3)*ridge(u,16)
            eye_light += 32*ridge(iris-4.6,1.7)+115*bell(u,v,-3,-2,1.4,1.7)
            shadow *= 1-.93*ridge(iris,3.9)
            shadow *= 1-.87*ridge(iris-6.6,1.2)
            shadow *= 1-.86*ridge(v+5-.014*u*u,1.32)*ridge(u,20)
            shadow *= 1-.86*ridge(v-5+.009*u*u,1.26)*ridge(u,20)
    # Arch around the ear, pierced band at its side, lotus-shaped crown courses.
    ear = np.hypot((abs(x)-79+.04*y)/12,(y+16)/29)
    ear_z = 5*ridge(ear-1,.18)+6*ridge(ear-.68,.17)-5*ridge(ear,.6)
    relief = np.where(abs(x)>62,ear_z-9,relief)
    scroll = (abs(x)-98)+3.1*np.sin(y*.36)
    jewel = np.hypot(scroll,(y+8)%17-8.5)
    band = 2*ridge(scroll,1.7)+3*ridge(jewel-5.3,1.3)+3*ridge(abs(x)-92,1)
    band += 1.1*np.sin(.6*y+abs(x)*.64)+wear*.28
    relief = np.where(abs(x)>89,band-13,relief)
    lotus = np.hypot(((x+5)%11-5.5)/4.6,(y+86)/11)
    beads = np.hypot((x+4)%8-4,y+107)
    crown = 3*ridge(lotus-1,.21)+2*ridge(beads-2.6,.9)
    crown += 3*ridge(y+113,1.8)+3*ridge(y+101,1.6)+2*ridge(y+119,1)
    crown += 3*ridge(lotus-.65,.25)+1.5*ridge((x+3)%7-3,1.6)*ridge(y+129,7)
    if not lean:
        arch = np.hypot((x+48)/21,(y+88)/42)
        frame = 4*ridge(arch-1,.11)+1.5*ridge(arch-.64,.08)+.56*wear
        crown = np.where(x < -48,frame,crown)
    relief = np.where(y < -85,crown-13,relief)
    relief += .16*wear+.042*grit
    # Pools of filtered light under the canopy. The oblique face catches
    # a brighter streak across the bridge and the right side of the nose.
    light = 9+10*spot(0,0,100,132)+eye_light
    light += 88*spot(38,-8,17,9)+112*spot(28,5,18,10)
    light += 76*spot(3,-44,32,8)+72*spot(5,17,4,11)+36*spot(0,14,14,19)
    light += 94*spot(8,49,8,4)+65*spot(-5,48,8,4)+28*spot(22,60,11,9)
    light += 49*spot(0,-70,15,14)+20*spot(30,-65,21,6)
    light += 78*spot(79,-32,15,36)+26*spot(74,22,13,35)
    light += 36*spot(97,9,13,60)+115*spot(22,-108,26,28)+32*spot(-65,-113,22,34)
    light += 44*spot(-29,-19,27,20)+24*spot(-24,39,6,17)
    if lean:
        light += 101*spot(8,-2,14,32)+20*spot(34,-37,49,47)
        light += 26*spot(17,-76,72,47)+33*spot(10,46,15,9)
        light *= .58+.42/(1+np.exp(-x/19))
        light += 31*spot(-91,-17,11,51)+36*spot(2,14,13,27)
        light *= .65+.35*spot(13,-3,40,70)
    else:
        light += 72*ridge(abs(x)-2.9,1.35)*ridge(y+15,15)
    shadow *= 1-.78*ridge(lip,1.7)*ridge(x,25)
    shadow *= 1-.88*ridge(y-25+.2*(abs(x)-10),2.4)*ridge(abs(x)-9,6)
    shadow *= 1-.66*ridge(ear-.81,.10)*(abs(x)>62)
    dy,dx = np.gradient(relief)
    diffuse = (.48+.8*dx+1.6*dy)/np.sqrt(.32+dx*dx+dy*dy)
    gloss = np.maximum(0,diffuse-1.43)**3
    power = light*shadow*np.clip(.67+.37*diffuse+.68*gloss,.19,2.2)
    power *= np.clip(1+.045*wear+.055*grit+.075*noise(18,19),.5,1.5)
    # Small bevels catching light from the right-hand opening.
    power += 64*spot(6,17,3.4,10)+57*spot(6,23,5,2)+19*spot(1,12,9,16)
    power += 42*spot(-8,4,6,2)+42*spot(-9,26,2,1.5)+33*spot(6,34,9,2)
    power += 56*ridge(y-36+.19*abs(x),.93)*ridge(x-10,22)
    power += 26*ridge(abs(x)-30+.34*(y-38),3)*ridge(y-45,12)
    power += 35*ridge(ear-1.05,.07)*ridge(y+22,27)*(x>60)
    power += 29*ridge(disk-11,1.4)*spot(-8,-76,10,8)
    if lean:
        power += 28*spot(4,-2,5,32)+34*spot(20,-4,16,17)+24*spot(19,-12,19,38)
        power *= 1-.43*spot(-36,-23,24,22)-.16*spot(15,-5,21,21)
    else:
        power += 18*spot(-68,-109,8,26)+30*spot(26,-102,15,19)
        power += 26*spot(-35,-30,14,6)+17*spot(16,30,5,12)+9*spot(49,15,15,13)
        power += 54*spot(6,-22,1.3,15)+23*spot(2,49,7,3)
        power += 20*spot(35,-26,10,12)+16*spot(6,20,4,7)
    rgb = np.stack([power*.94+7,power+4,power*.37+4],-1)
    rgb += spot(94,-18,18,89)[...,None]*[11,-4,-2]
    rgb += spot(-35,14,44,70)[...,None]*[5,1,5]
    save(name,rgb)

    def block(a,b,top,bottom):
        # Independently bevel each course. Gaps reveal the stone core.
        def divisions(x0,x1):
            return [x0,x0+.75,*np.linspace(x0+1.8,x1-1.8,ceil((x1-x0)/2.25)),x1-.75,x1]
        xs,ys = divisions(a+.42,b-.42),divisions(top+.43,bottom-.43)
        rows = []
        for j,v in enumerate(ys):
            row = []
            for i,u in enumerate(xs):
                s = min(i,len(xs)-1-i,j,len(ys)-1-j)
                edge = [3.6,.89,0][min(s,2)]
                yy = v+.008*(abs(u)-20)+.43*sin(u*.1+v*.015)
                yy += 2.85*exp(-(u/19)**2)*exp(-((v-35)/7)**2)
                xx = u+.031*(v-top)*sin(a*.12)+.14*cos(v*.23)
                U,V = (xx+119)/234,(yy+146)/222
                z = relief[round(V*511),round(U*511)]
                value = (.19 if not s else (.75 if s==1 else 1))
                if j==1:
                    value *= 1.64
                row.append((point(xx,yy,edge-z),tint(WHITE,value),(U,V)))
            rows.append(row)
        grid(name,rows)
        edges = [rows[0],rows[-1],[q[0] for q in rows],[q[-1] for q in rows]]
        for border in edges:
            far = [(Vector((p.x,p.y,depth+40)),(14,12,7),uv) for p,_,uv in border]
            grid("grain",[[(p,(24,22,11),uv) for p,_,uv in border],far])

    def backing(l,t,r,b):
        quad([point(u,v,39) for u,v in [(l,t),(r,t),(r,b),(l,b)]],(8,7,4))
    left = -109 if lean else -79
    backing(left,-85,109,76)
    for top,bottom,cuts in [
        (-85,-50,[left,-62,-29,0,29,62,109]),
        (-50,0,[left,-62,0,62,109]),
        (0,35,[left,-62,-18,18,62,109]),
        (35,75,[left,-62,0,62,109])]:
        for a,b in zip(cuts,cuts[1:]):
            block(a,b,top,bottom)
    # Broken upper row. A rectangular gap is visible through the left half.
    if lean:
        block(-94,0,-100,-85)
        block(0,61,-100,-85)
        return
    for a,b,t,h in [(-79,-48,-137,-85),(-48,2,-137,-114),(2,57,-137,-85)]:
        block(a,b,t,h)
        backing(a,t,b,h)
    quad([point(u,v,z) for u,v,z in [(2,-113,13),(2,-113,39),(2,-85,39),(2,-85,13)]],(23,22,10))
    quad([point(u,-114,z) for u,z in [(-48,13),(2,13),(2,39),(-48,39)]],(11,10,7))


def tube(path, color, sides=12, depth_scale=1, light_angle=-1.2):
    """Tapered sweep in screen-oriented sections, with a narrow lit edge."""
    rows = []
    for i,(x,y,d,w,k) in enumerate(path):
        a,b = path[max(0,i-1)],path[min(len(path)-1,i+1)]
        length = max(.001,np.hypot(b[0]-a[0],b[1]-a[1]))
        nx,ny = (b[1]-a[1])/length,(a[0]-b[0])/length
        row = []
        for j in range(sides+1):
            theta = tau*j/sides
            radius = w*(1+.027*sin(j*3.1+i))
            c = cos(theta)*radius
            pos = cast(x+c*nx,y+c*ny,d)
            pos.z += sin(theta)*radius*depth_scale
            h = max(0,cos(theta-light_angle))
            col = tint(color,k*(.23+.51*h+.36*h**8))
            row.append((pos,col,(j/sides,i*.29)))
        rows.append(row)
    grid("grain",rows)


def timber():
    # Shallow sag of the long upper pole. Two hangers pass behind
    # the fighter. The walkable timber spans X 234..372 at the centreline.
    tube([(-44,44,33,6,.45),(134,69,33,4,.75),(229,79,33,4,1),
          (305,81,33,4.6,1.2),(388,80,33,4,.83),(511,74,33,3.5,.61),
          (678,52,33,6,.75)],(18,15,14),10,1,-.7)
    for x,w in [(268,8),(351,11)]:
        tube([(x,79,24,w*.61,.86),(x,91,24,w*.55,1.22),
              (x,143,24,w*.52,1.04),(x,202,24,w*.56,.77)],(17,15,11),8,1,-2.25)
    rows = []
    for i,x in enumerate([234,236,248,269,301,320,350,368,371,372]):
        h = [15,15,14,13,13,15,14,17,17,16][i]
        k = .5 if i in (0,9) else 1
        row = []
        for j,(d,y,c) in enumerate([(19,198.4,(23,18,12)),(0,201,(20,15,11)),
                (-16,201,(17,13,11)),(-18,202,(15,12,10)),(-18,204,(13,10,8)),
                (-18,200+h,(9,8,7)),(-16,201+h,(7,5,5)),(19,201+h,(6,4,3)),
                (19,198.4,(10,8,6))]):
            row.append(((x,y,d),tint(c,k*rand(.85,1.16)),(x/120,j*.12)))
        rows.append(row)
    grid("grain",rows)
    for i in (0,-1):
        cap = rows[i]
        quad([cap[j][0] for j in (0,2,5,7)],(12,10,7))


def stairs():
    # Rear joints, front joints and forward edges of the fan of stone ribs.
    rear = [186,212,243,285,334,384,426,451]
    front = [150,181,228,254,324,399,464,494]
    top = [279,280,280,282,282,281,277,272]
    bottom = [293,298,303,313,322,323,315,302]
    def place(i,t):
        return (rear[i]+(front[i]-rear[i])*t,top[i]+(bottom[i]-top[i])*t,102-t*84)
    def stone(i):
        return tint((43,53,50),[.4,.45,.48,.63,.97,1.06,.88,.45][i])
    for i in range(len(rear)-1):
        for step in range(3):
            rows = []
            for v,dy,k in [(0,0,.23),(.47,-1,.57),(.83,-2,.83),(.91,-1,1.42),
                            (1,1,.57),(1,7,.21)]:
                t = (step+v)/3
                a,b = place(i,t),place(i+1,t)
                row = []
                for u in (0,.06,.37,.74,.94,1):
                    x,y,d = [l+(r-l)*u for l,r in zip(a,b)]
                    y += dy+2.1*sin(pi*u)+rand(-.38,.38)
                    c = tint(stone(i),k*rand(.68,1.14)*(.59+.16*step))
                    if u==0 or u==1:
                        c = tint(c,.33)
                    row.append((cast(x,y,d),c,(x/76,t*1.7)))
                rows.append(row)
            grid("grain",rows)
    for i,w in enumerate([5,5,5,7,7.5,8.5,7,5]):
        rows = []
        for t,dy,k in [(0,-3,1.22),(.05,-4,1),(.46,-6,.92),(.78,-8,.81),
                       (.84,-11,.71),(.87,-8,.31),(.94,10,.12)]:
            x,y,d = place(i,t)
            row = []
            for j,(f,h,factor) in enumerate([(-1,12,.26),(-1,1,.52),(-.77,0,1.23),
                                           (.67,0,1),(.94,1,.59),(1,13,.17)]):
                c = tint(stone(i),k*factor*rand(.77,1.07))
                row.append((cast(x+f*w*(.74+.4*t),y+dy+h,d-2),c,(j*.08,t)))
            rows.append(row)
        grid("grain",rows)


PROFILE = [(140,297),(160,301),(220,317),(264,328),(304,330),(409,330),
           (454,325),(484,317),(515,312)]


def basin():
    # Undergrowth extends beyond the foot line into the dark foreground.
    y,x = np.mgrid[0:1:512j,0:1:512j]
    x,d = x*780-70,y*370-175
    soil = .79+.11*noise(14,11)+.06*noise(48,32)+.07*noise(260,210)
    pools = .95*bell(x,d,215,0,96,69)+.84*bell(x,d,474,9,54,61)
    pools += .55*bell(x,d,355,-14,99,53)
    shade = 1-.84*bell(x,d,330,28,118,27)-.69*bell(x,d,135,7,28,33)
    soil = soil*shade*pools*(.75+.25*bell(x,d,202,4,150,61))
    save("moss",soil[...,None]*[58,65,14]+[7,7,8])
    rows = []
    for d in [-175,-125,-86,-60,-32,0,18,48,80,132,195]:
        row = []
        for x,y in [(-70,297),*PROFILE,(710,312)]:
            y += max(0,-d-40)*.19+max(0,d-48)*.44
            row.append(((x,y,d),WHITE,((x+70)/780,(d+175)/370)))
        rows.append(row)
    grid("moss",rows)
    for x0,x1,h,color in [(-90,92,209,(34,32,16)),(78,140,273,(60,63,19)),
                          (515,765,241,(33,30,14))]:
        # Moss cap meets the exact raised collision profile, with a ragged
        # lip in front of the play plane and dark vertical cut below it.
        rows = []
        for d,dy,k in [(26,6,.21),(18,1,.45),(10,0,.88),(0,0,1),(-10,0,.74),
                       (-14,2,.42),(-16,7,.15),(-12,35,.09),(-27,146,.07)]:
            row = []
            for i in range(17):
                x = x0+(x1-x0)*i/16
                u = x+rand(-2,2) if abs(d)>12 else x
                v = h+dy+(rand(-1.8,1.8) if abs(d)>12 else 0)
                col = tint(color,k*rand(.49,1.25))
                if dy>2:
                    col = tint((14,11,13),.61+rand(-.2,.3))
                row.append(((u,v,d),col,(x/82,d/82)))
            rows.append(row)
        grid("grain",rows)
        for x,i in [(x0,0),(x1,-1)]:
            grid("grain",[[(row[i][0],(11,9,10),row[i][2]),
                           ((x,416,row[i][0][2]),(6,4,8),row[i][2])] for row in rows[:7]])
    # Exposed roots across the edge of the steps.
    for path in [[(124,272,6),(147,284,3),(157,302,-4),(153,309,-10),(169,326,-21)],
                 [(151,297,1),(162,302,1),(183,307,-3)],
                 [(184,297,9),(213,299,7),(228,310,6),(249,312,5),(269,318,3)],
                 [(445,296,9),(454,315,3),(437,324,1),(414,325,-3),(399,339,-14),(374,344,-27)],
                 [(453,317,2),(432,324,1),(390,324,-2)]]:
        tube([(x,y,d,3.8-i*3.6/(len(path)-1),1) for i,(x,y,d) in enumerate(path)],
             (31,28,18),8,1,-.61 if path[0][0]<300 else -2.5)


def boulder(x,y,d,w,h,col):
    rows = []
    for i,(v,k) in enumerate([(-1,.04),(-.92,.41),(-.66,.74),(-.2,1),(.4,1),(.91,.77),(1,.06)]):
        row = []
        for j in range(13):
            theta = tau*j/12
            p = cast(x+w*cos(theta)*k*(1+.06*sin(4*theta+i)),y+v*h,d)
            p.z += sin(theta)*w*k
            c = tint(col,rand(.82,1.1)*(.21+.67*max(0,-v)**3*(1-.51*cos(theta))))
            row.append((p,c,(j/12,i/7)))
        rows.append(row)
    grid("grain",rows)


def background():
    v,u = np.mgrid[-90:430:512j,-135:775:512j]
    haze = 1+.085*noise(27,17)+.08*noise(7,6)+.032*noise(55,61)
    color = np.full((512,512,3),[10.,9.,10.])
    for a,b,w,h,col in [(280,36,91,83,[37,42,9]),(238,162,83,72,[117,106,64]),
                        (152,191,50,60,[60,61,29]),(493,207,58,87,[101,121,50]),
                        (317,138,32,53,[34,44,18]),(65,166,53,30,[31,33,34]),
                        (619,70,38,33,[39,41,13])]:
        color += bell(u,v,a,b,w,h)[...,None]*col
    for a,b,k in [(223,148,1),(236,148,.55),(514,191,.6),(491,206,.42)]:
        color += k*(bell(u,v,a,b,4,5)+.26*bell(u,v,a,b+5,4,25))[...,None]*[55,53,34]
    color *= (1-.65*bell(u,v,317,117,30,39)-.26*bell(u,v,229,153,21,37))[...,None]
    save("haze",color*haze[...,None])
    quad([cast(x,y,545) for x,y in [(-135,-90),(775,-90),(775,430),(-135,430)]],
         WHITE,"haze")
    for b in [(62,235,347,76,86,(39,39,42)),(98,245,309,39,82,(47,43,43)),
              (570,257,295,49,101,(35,34,24)),(494,290,286,48,49,(50,53,30)),
              (485,311,83,33,37,(55,63,54)),(501,304,54,27,36,(37,41,27)),
              (168,293,113,32,17,(42,38,26)),(541,347,-86,35,25,(37,34,35)),
              (501,355,-91,31,20,(41,37,37)),(479,362,-97,14,14,(38,36,34))]:
        boulder(*b)
    for x,w,d,slant,c in [(24,11,155,-44,(14,12,16)),(90,16,119,-88,(16,13,15)),
                         (160,10,119,-10,(52,54,28)),(265,12,104,8,(68,68,33)),
                         (463,11,210,-4,(48,49,19)),(516,10,132,47,(15,15,10)),
                         (587,15,195,76,(21,19,19))]:
        tube([(x-slant*t+2*sin(6*t),294-349*t,d,w*width,k)
              for t,width,k in [(0,1.93,.53),(.04,1.09,.72),(.17,.87,.78),(.33,1,1),
                                (.62,1.05,.98),(.83,1.34,.75),(1,1.69,.46)]],c,14,1,-1.54)
    for path in [[(85,227,16),(98,183,14),(121,140,13),(154,66,19),(176,-43,32)],
                 [(106,151,8),(142,156,5),(170,156,4),(192,164,2)],
                 [(519,171,9),(474,166,8),(440,168,5),(388,163,4)],
                 [(481,166,11),(459,122,16),(444,45,23),(431,-30,32)]]:
        tube([(x,y,74,w,1) for x,y,w in path],(12,10,12),9)
    for x,y,d,w,h in [(88,255,1,9,42),(68,285,-6,14,74),(528,297,-8,19,56)]:
        boulder(x,y,d,w,h,(23,19,17))


def canopy():
    # Sprays overlap in several planes. Individual oval leaves break the
    # outline of each mass against the illuminated gaps.
    im = Image.new("RGBA",(256,256),(128,128,128,0))
    pen = ImageDraw.Draw(im)
    for _ in range(49):
        a = rand(0,tau)
        s = rand(50,109)
        x,y = 128+s*cos(a),128+s*sin(a)
        pen.line((128,128,x,y),(92,92,92,255),3)
        for j in range(18):
            b = rand(0,tau)
            l = rand(0,18)
            u,v = x+cos(b)*l,y+sin(b)*l
            r = rand(3,7)
            k = int(rand(102,149))
            pen.polygon([(u+r*(cos(b)*cos(t)-.61*sin(b)*sin(t)),
                          v+r*(sin(b)*cos(t)+.61*cos(b)*sin(t))) for t in np.arange(0,tau,.7)],
                        (k,k,k,255))
    pen.ellipse((58,58,198,198),(128,128,128,255))
    im.save(TEX/"foliage.png")
    for x,y,w,h,d,c in [
        (0,29,152,97,92,10),(103,13,133,112,90,11),(85,68,62,84,81,10),
        (160,81,77,88,83,11),(199,78,52,62,81,10),(134,22,115,113,52,10),
        (34,28,83,108,42,11),(74,-54,214,150,27,10),(163,46,83,88,31,10),
        (176,110,49,57,32,10),(243,11,58,65,49,21),(299,16,71,62,55,22),
        (393,20,51,69,96,11),(462,34,117,156,91,11),(467,137,63,71,95,10),
        (522,74,108,126,71,11),(594,144,99,78,54,10),(638,123,85,142,82,11),
        (482,1,167,89,43,10),(514,79,126,108,38,11),(576,95,143,117,66,10),
        (436,91,47,72,59,10),(469,144,39,62,52,11),(587,-39,135,87,88,12)]:
        for i in range(4):
            a = rand(-.5,.5)
            k = rand(.75,1.04)
            ox,oy = rand(-.11,.11)*w,rand(-.1,.1)*h
            pts = [cast(x+ox+w*k*(u*cos(a)-v*sin(a)),y+oy+h*k*(u*sin(a)+v*cos(a)),d+i*3)
                   for u,v in [(-1,-1),(1,-1),(1,1),(-1,1)]]
            quad(pts,(c,c-2,c+1) if c<20 else (c,c,10),"foliage")
    for x,y,sign in [(149,122,1),(450,165,-1)]:
        tube([(x+sign*i,y+.3*i,27,4,1) for i in (-10,10)],(30,5,12),8)
        for i in (-8,-2,4):
            tube([(x+sign*i,y+.3*i-3,21,1.6,1),(x+sign*i-.3,y+.3*i+4,21,1.5,.5)],
                 (83,5,25),7)


def flowers():
    for x,y,s in [(119,232,1),(131,251,.72),(581,209,1.12),(563,221,.86)]:
        k = 1 if x<200 else .39
        tube([(x-13*s,y+39*s,31,1,.52),(x-4*s,y+17*s,31,.84,1),(x,y,31,1,1)],
             (22,22,14),6)
        for i in range(5):
            a = i*tau/5+.34
            path = []
            for t,w,f in [(0,.6,.54),(.38,3.4,1),(.79,3.7,.57),(1,.27,.19)]:
                path.append((x+cos(a)*t*s*12,y+sin(a)*t*s*7+5*t*t*s,25-i,w*s,f*k))
            tube(path,(81,62,91),7,1,-.7)


def export():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name,(verts,colors,uvs,tris) in batches.items():
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([((x-320)/METRE,d/METRE,(330-y)/METRE) for x,y,d in verts],[],tris)
        mesh.polygons.foreach_set("use_smooth",np.ones(len(tris),bool))
        uv = mesh.uv_layers.new()
        coords = np.array(uvs,'f')
        coords[:,1] = 1-coords[:,1]
        uv.data.foreach_set("uv",coords[np.ravel(tris)].ravel())
        attr = mesh.color_attributes.new(name="Light",type='FLOAT_COLOR',domain='POINT')
        attr.data.foreach_set("color",np.column_stack([np.asarray(colors,'f')/255,np.ones(len(colors),'f')]).ravel())
        mesh.color_attributes.active_color = attr
        mesh.update()
        bpy.context.collection.objects.link(bpy.data.objects.new(name,mesh))
    bpy.ops.export_scene.gltf(filepath=str(OUT/"staring_forest.glb"),export_format='GLB',
        export_materials='NONE',export_vertex_color='ACTIVE',export_animations=False,
        export_cameras=False,export_lights=False,export_yup=True)


if __name__ == "__main__":
    save("grain",128+8*noise(9,6,256)+7*noise(46,36,256)+9*noise(170,178,256))
    carving(False)
    carving(True)
    background()
    stairs()
    basin()
    timber()
    flowers()
    canopy()
    export()
