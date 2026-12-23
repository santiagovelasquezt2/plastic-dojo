"""City Park. Run in Blender 4.3 with NumPy and Pillow. No image inputs.

Draft in P1 pixels (right, down, away). One fighter spans 64 units at d=0.
All meshes share a pivot at the lane. Paint stores display RGB as data.
"""
from collections import defaultdict
from math import cos, sin, exp, pi, tau
from pathlib import Path
from random import Random

import bpy
from mathutils import Vector as V
import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parents[2] / 'assets/stages/city_park'
TEX = OUT / 'textures'
TEX.mkdir(exist_ok=True, parents=True)
FOCAL = 570.887
rng = Random(726)
rand = rng.uniform
batches = defaultdict(lambda: ([], [], [], []))
WHITE = (128, 128, 128)
DOWN = V((0, 1, 0))
RIGHT = V((1, 0, 0))
AWAY = V((0, 0, 1))


def textures():
    noise_rng = np.random.default_rng(36)

    def noise(w, h):
        grid = noise_rng.normal(size=(h, w)).astype('f')
        return np.asarray(Image.fromarray(np.tile(grid, (3, 3))).resize(
            (size, size), Image.Resampling.BICUBIC, box=(w, h, w*2, h*2)))

    def save(name, rgb):
        Image.fromarray(np.clip(rgb, 0, 255).astype('uint8')).convert('RGB').save(TEX/(name+'.png'))

    size = 256
    save('wood', 125 + 21*noise(6, 43) + 15*noise(18, 184) + 11*noise(130, 240))
    save('stone', 127 + 16*noise(8, 9) + 18*noise(43, 39) + 15*noise(200, 190))
    y, x = np.mgrid[:size, :size] / size
    save('paper', 128 - 47*(2*x-1)**4 - 45*(2*y-1)**4 - 17*np.exp(-((x-.49)/.048)**2) + 3*noise(44, 7) + 4*noise(100, 120))

    size = 512
    y, x = np.mgrid[:size, :size] / size
    u, v = x*1100 - 230, y*710 - 235
    cloud = noise(12, 14) + .42*noise(25, 26) + .18*noise(68, 52)
    haze = np.clip((v-84+cloud*15)/102, 0, 1)
    sky = np.array([21, 24, 28]) + haze[..., None]*[10, 12, 19] + cloud[..., None]*3.4
    moon = np.hypot(u-311, v-8)+cloud*3.5
    sky += np.exp(-(moon/43)**2)[..., None]*[138, 134, 112]
    sky += np.exp(-(moon/83)**2)[..., None]*[20, 22, 29]
    save('night', sky)

    # Flagstone courses with chipped corners, broken joints and varying
    # widths. Bake the grazing key into the relief for the painted ground.
    u, d = x*536+18, y*332-230
    a = u + noise(11, 9)*4.3 + noise(58, 51)*1.4 + noise(149, 127)*.83
    b = d + noise(8, 7)*8.5 + noise(47, 38)*2.8 + noise(124, 133)*.85
    row = np.floor((b+248)/53).astype(int)
    local = (b+248)%53
    cuts = np.cumsum(noise_rng.uniform(22,58,(10,20)),axis=1)-64
    tone = np.zeros_like(a)
    edge = np.zeros_like(a)
    for i in range(cuts.shape[1]-1):
        left, right = cuts[row,i], cuts[row,i+1]
        skew = noise_rng.uniform(-.21,.21,10)[row]
        dx = np.minimum(a-left, right-a)+(local-26)*skew
        dy = np.minimum(local,53-local)*.82
        chip = noise_rng.uniform(3,13,10)[row]
        distance = np.minimum(np.minimum(dx,dy),(dx+dy-chip)*.73)
        tone = np.where(distance>edge,noise_rng.uniform(.68,1.17,10)[row],tone)
        edge = np.maximum(edge,distance)
    crown = np.minimum(1,edge/5.8)**.52
    grit = noise(28,31)*.46+noise(96,77)*.16+noise(290,210)*.09
    relief = crown*(2.5+grit)
    ny,nx = np.gradient(relief)
    nz = 1/np.sqrt(1+nx*nx+ny*ny)
    roughness = np.clip(.44+grit*.16+.26*(1-crown),.29,.83)
    spec = np.clip((.92-.39*ny-.05*nx)*nz,0,1)**(10/roughness)
    light = np.exp(-((u-288)/182)**2 - ((d-13)/158)**2)
    pool = np.exp(-((u-234)/83)**2 - ((d-18)/66)**2)
    shade = (.23+.66*tone+.13*grit)*(.48+.52*crown)
    lit = (shade+.39*spec)*light
    rock = np.array([14.,14.,18.])+lit[...,None]*[31,32,36]+pool[...,None]*[10,11,7]
    rock += (shade-.45)[...,None]*[10,10,13]
    rock += np.exp(-((u-469)/64)**2)[...,None]*[5,3,1]
    save('paving',rock)


def project(x, y, depth):
    k = 1+depth/FOCAL
    return V((320+(x-320)*k, 180+(y-180)*k, depth))


def tint(rgb, k):
    return tuple(v*k for v in rgb)


def grid(rows, colors, mat='solid', repeat=(1, 1)):
    verts, rgb, uv, faces = batches[mat]
    n, m = len(rows[0]), len(rows)
    for j, row in enumerate(rows):
        for i, point in enumerate(row):
            k = len(verts)
            verts.append(point)
            rgb.append(colors[j][i] if isinstance(colors, list) else colors)
            uv.append((repeat[0]*i/(n-1), repeat[1]*j/(m-1)))
            if i and j:
                faces.extend([(k-n-1, k-n, k), (k-n-1, k, k-1)])


def quad(a, b, c, d, color, mat='solid', repeat=(1, 1)):
    grid([[a,b], [d,c]], color, mat, repeat)


def box(center, width, height, depth, color, mat='wood', axis=RIGHT):
    x = axis*width*.5
    z = axis.cross(DOWN)*depth*.5
    y = DOWN*height*.5
    c = V(center)
    for a,b,h,k in [(x,y,z,1), (z,y,x,.66), (x,z,y,1.48)]:
        for side in [-1, 1]:
            o = c+side*h
            quad(o-a-b, o+a-b, o+a+b, o-a+b, tint(color,k if side < 0 else .58), mat)


def sweep(points, radii, color, n=8, mat='stone', gloss=0):
    """Joined circular sections. Rims face the moon, behind the ornament."""
    rows, paint = [], []
    points = list(map(V, points))
    ref = AWAY if abs((points[1]-points[0]).normalized().z) < .89 else DOWN
    for j, (center, radius) in enumerate(zip(points, radii)):
        tangent = (points[min(j+1,len(points)-1)]-points[max(j-1,0)]).normalized()
        x = tangent.cross(ref).normalized()
        ref = x.cross(tangent).normalized()
        row, shades = [], []
        for i in range(n+1):
            t = tau*i/n
            normal = x*cos(t)+ref*sin(t)
            row.append(center+normal*radius)
            diffuse = .85-.34*normal.y-.21*normal.x+.29*normal.z
            shine = max(0,normal.dot(V((-.5,-.72,-.48))))**10
            shine += 1.1*max(0,normal.dot(V((.95,-.30,-.08))))**16
            shades.append(tint(color, diffuse+gloss*shine))
        rows.append(row)
        paint.append(shades)
    grid(rows, paint, mat)


def rod(a, b, radius, color, n=6, **kwargs):
    sweep([a,b], [radius,radius], color, n, **kwargs)


def upright(x, z, levels, color, n=8, **kwargs):
    sweep([(x,y,z) for y,r in levels], [r for y,r in levels], color, n, **kwargs)


def glow(c, w, h, rgb):
    x,y = RIGHT*w, DOWN*h
    quad(c-x-y,c+x-y,c+x+y,c-x+y,rgb,'halo')


def window(center, axis, w, h, color, shade=0):
    # Recessed sash, sill, lintel, thin rebate and the pulled shade at left.
    c = V(center)
    front = DOWN.cross(axis)
    for i in [-1,1]:
        box(c+axis*i*(w/2+1.55), 3.1, h+6, 2, (33,30,32), axis=axis)
        box(c+DOWN*i*(h/2+2), w+8, 3.8, 2.5, (27,24,26), axis=axis)
        box(c+DOWN*i*(h/2+5), w+13, 1.9, 3.8, (36,33,36), axis=axis)
        box(c+front*1.4+axis*i*(w/2+.22), .78, h+2, .5, (82,73,64), axis=axis)
    a = c-axis*w*.5-DOWN*h*.5+front*.28
    if shade:
        quad(a,a+axis*w,a+axis*w+DOWN*h*shade,a+DOWN*h*shade,(53,50,54),'wood')
    quad(a+DOWN*h*shade,a+axis*w+DOWN*h*shade,a+axis*w+DOWN*h,a+DOWN*h,color,'paper')
    # Glazing catches more light along the edges facing the paper.
    for side in [-1,1]:
        box(c+front*2+axis*side*(w/2+.7),1.1,h,1,(93,78,61),axis=axis)
    light = c+front*8+DOWN*h*shade*.45
    glow(light,w*4.7,h*2.2,(43,40,37))
    glow(light+front,w*1.75,h*1.16,(47,43,35))


def balcony(a, b, h, count, base=(15,15,21)):
    line = b-a
    for dy, radius in [(0,2.8),(h,1.8),(h-5,.85)]:
        rod(a-DOWN*dy,b-DOWN*dy,radius,base,gloss=.85)
    for j in range(count+1):
        foot = a+line*j/count
        heavy = j in (0,count)
        rod(foot, foot-DOWN*(h+3*heavy), 2.65 if heavy else 1.32,base,gloss=.75)
        if heavy:
            box(foot-DOWN*(h+3),6,2,6,(19,20,26))


def storey(cx, cz, radius, top, bottom, phase, upper=False):
    # Faceted round drum. The two storeys are offset by half a bay.
    def point(angle, r, y):
        return V((cx+r*sin(angle),y,cz-r*cos(angle)))

    for j in range(-3, 3):
        a = (j+phase)*tau/8
        b = a+tau/8
        left, right = point(a,radius,top), point(b,radius,top)
        axis = (right-left).normalized()
        foot = (left+right)*.5
        h = bottom-top
        grid([[q+DOWN*t*h for q in [left,foot,right]] for t in (0,.53,1)],
             [[tint((38,36,35),v*k) for v in (.72,1.25,.72)] for k in (.52,1,.79)],'stone')
        if -pi*.56 < (a+b)/2 < pi*.56:
            c = foot + DOWN*h*.53 + DOWN.cross(axis)
            if upper:
                middle = j == -1
                window(c,axis,16 if middle else 10,31,
                       (131,125,113) if middle else (102,100,92),.09)
                if middle:
                    for side in [-1,1]:
                        box(c+axis*side*13,2,45,4,(37,35,37),axis=axis)
            else:
                window(c,axis,20,36,(138,134,121),.48 if j == -1 else .08)
        for dy, w, dep in [(2,6,10),(9,3,5),(h-3,5,10),(h-9,3,5)]:
            box(foot+DOWN*dy,(left-right).length+2,w,dep,(16,15,20),axis=axis)
        upright(left.x,left.z,[(top,10),(top+6,10),(top+9,7.6),(bottom-11,7.5),
            (bottom-9,9),(bottom-6,8),(bottom-4,10),(bottom,10)], (28,27,32),n=10,gloss=.72)
        if upper:
            balcony(point(a,radius+9,bottom-3),point(b,radius+9,bottom-3),29,5,(26,25,30))


def finial(tip, outward, size):
    # A swept ceramic hook with a narrow highlight on its raised edge.
    path = [tip+size*(outward*u+DOWN*v) for u,v in
            [(-9,2),(-3,0),(2,-2),(4,-6),(3,-9),(.5,-10),(-1,-8)]]
    sweep(path,[size*w for w in (3,4,3.6,3,2.3,1.8,.55)],(29,30,39),9,gloss=1.6)
    sweep([p-DOWN*size*2.7 for p in path[:4]],[size*w for w in (.4,.85,1,.1)],
          (53,58,66),6,gloss=.92)


def pagoda():
    cx, cz = 290, 276
    storey(cx,cz,108,201,287,0)
    storey(cx,cz,85,47,154,.5,True)
    upright(cx,cz,[(-19,1),(-15,56),(-4,80),(12,91),(26,95),(48,93),(51,96),(55,87),(56,1)],(20,21,27),32,gloss=.8)
    upright(cx,cz,[(150,90),(155,93),(158,91),(163,86)],(19,20,29),32)
    upright(cx,cz,[(193,138),(199,130),(205,112),(209,106)],(12,12,17),32)
    upright(cx,cz,[(277,110),(287,115),(290,115)],(19,19,25),32)

    # Scalloped eave, swept out along curved tile courses. Each low point
    # joins two raised half-round tiles. Projecting corner caps turn up.
    rows, colors = [], []
    sections = [(80,158,.49),(88,165,.79),(94,174,.72),(106,183,.95),
                (124,190,1.13),(140,193,1.2),(144,193,1.7),(144,196,.67),(141,201,.45)]
    for radius,y,k in sections:
        row, shades = [], []
        for i in range(161):
            t = tau*i/160
            wave = (.5+.5*cos(t*20))
            corner = (.5+.5*cos(t*8+pi))**7
            f = (radius-80)/64
            r = radius+corner*8*f
            row.append((cx+r*sin(t),y-5*f*wave-8*f*corner,cz-r*cos(t)))
            light = (1+.22*sin(t*20)+.17*wave+.15*cos(t*5))*(1-.25*sin(t))
            shades.append(tint((28,29,34), k*light*.83))
        rows.append(row)
        colors.append(shades)
    grid(rows,colors,'stone',(16,1))
    sweep(rows[6],[1.1]*len(rows[6]),(39,39,43),5,gloss=.93)
    for i in range(20):
        a = tau*i/20
        tip = (.5+.5*cos(a*8+pi))**7
        path = [(cx+(r+tip*8*(r-80)/64)*sin(a),y-(5+8*tip)*(r-80)/64,
                 cz-(r+tip*8*(r-80)/64)*cos(a)) for r,y,k in sections[:7]]
        path.append(V(path[-1])+V((4*sin(a),-tip*3,-4*cos(a))))
        sweep(path,[2.6,3,3.3,3.6,4,4,5.2,.8],(27,28,33),10,gloss=2.12)
        cap = path[-1]
        if tip>.32 or i in (5,15):
            finial(cap,V((sin(a),0,-cos(a))),1.22)
        sweep([cap+V((sin(a),0,-cos(a)))*s for s in [-2,0,1,2]],
              [4.8,5.3,3.9,.4],(30,30,36),8,gloss=2.1)


def ornament():
    # The silhouette is visible in P4 and 4FBm7_KmQbI f_00437.
    bronze = (40,43,37)
    rim = (59,61,50)

    def cast(path, col=bronze, gloss=3.9, n=20):
        sweep([project(u,v,d) for u,v,d,w in path],
              [w*(1+d/FOCAL) for u,v,d,w in path],col,n,gloss=gloss)

    # The body follows the dome. The return narrows and slips behind the drum.
    coil = [(244,57,238,1),(255,51,231,8),(273,43,224,14),(293,41,219,17),
            (315,38,216,19),(334,42,216,19),(352,53,221,17),(366,70,225,14),
            (374,88,238,12),(374,103,253,10),(365,114,273,8),(350,119,304,5),
            (338,115,320,1)]
    cast(coil)
    cast([(254,53,212,5),(269,45,207,17),(278,29,201,21),(285,13,199,22),
          (295,-2,194,19),(314,-12,194,16),(328,-7,186,14),
          (336,6,180,12),(345,14,174,7),(351,14,172,2)])
    cast([(309,5,164,4),(322,17,159,5),(335,21,159,5),(345,21,160,1)])
    # Broken raised scutes along the exposed sweep catch a narrow gold rim.
    for j in range(4,10):
        start,end = coil[j:j+2]
        dx,dy = end[0]-start[0],end[1]-start[1]
        span = (dx*dx+dy*dy)**.5
        for t in (.12,.39,.68,.9):
            u,v,d,radius = [a+(b-a)*t for a,b in zip(start,end)]
            radius *= 1.03
            def scale_point(a,offset,w):
                # Wrap each raised edge around the section toward the viewer.
                across = radius*sin(a)
                return (u+(across*dy+offset*dx)/span, v+(offset*dy-across*dx)/span,
                        d-radius*(1+d/FOCAL)*cos(a)-3, w)
            cast([scale_point(.03,0,.25),scale_point(.56,-2,1.55),
                  scale_point(1.06,-1,1.1),scale_point(1.47,0,.16)],
                 (48,52,45),1.75,7)
    cast([(316,19,183,.2),(337,24,190,1.3),(362,40,201,1.7),
          (377,62,210,1.25),(385,87,229,.15)],(110,112,99),1.3,8)
    # Raised wrist plates and hooked talons clasp the front cornice.
    for x,d in [(303,160),(319,192)]:
        cast([(x-8,-6,d,9),(x-2,14,d,7),(x+2,31,d-9,6),(x+6,44,d-16,7),
              (x+12,50,d-19,6),(x+17,52,d-21,3)],rim,2.15)
        for i in range(3):
            u = x+10+i*3.6
            cast([(u,47,d-27,2),(u+4,50,d-29,2),(u+5,54,d-30,1.3),
                  (u+4,57,d-31,.15)],rim,2.1,8)
        for i in range(10):
            u,v = x-3+i*.85,5+i*3.5
            cast([(u-4,v-2,d-15,.4),(u,v,d-21,1.5),(u+4,v-2,d-16,.55)],rim,2.65,7)
    for i in range(9):
        u,v = 259+i*5,44-32*sin(i*.23)
        cast([(u,v,180,3),(u-4,v-5,175,2.6),(u-3,v-10,171,.25)],rim,2,7)
    for x,d in [(322,155),(333,190)]:
        cast([(x,-14,d,5),(x+9,-24,d,5),(x+19,-46,d,1)])
        cast([(x+1,-10,d,1),(x+6,-8,d-3,4),(x+10,-7,d,1)],rim)
    for i in range(11):
        t = i/10
        x,y = 278+41*t,-4-27*sin(t*1.85)
        cast([(x,y,204,4),(x-5,y-7,204,3),(x+1,y-11,204,.3)],rim,1.4,6)
    # Return curl rises just outside the balcony on the left.
    cast([(254,141,327,7),(247,155,313,10),(236,162,305,11),(226,160,294,10),
          (221,150,289,8),(223,136,275,7),(228,126,269,6),(234,121,258,6),
          (237,124,255,4),(241,132,258,2),(245,137,259,.3)],(32,35,31),2.5)
    for i in range(8):
        cast([(217+i*1.3,146-i*3,268,.5),(221+i*1.3,146-i*3,264,1.3),
              (226+i*1.3,149-i*3,262,.2)],rim,2,6)


def houses():
    for sign, x, y, pitch in [(-1,102,204,47/102),(1,475,207,60/165)]:
        a = V((x,y,0))
        axis = V((sign,-pitch,0))
        end = a+axis*190
        wall = x+sign*30
        body = (wall+sign*101,286,0)
        box(body,202,167,116,(14,13,19))
        box((body[0],337,-60),208,12,11,(15,14,22),'stone')
        # Timber jambs and foundation along the inside face.
        for z in [-55,-20,20,55]:
            box((wall,266,z),9,118,7,(14,15,24))
        for height in [226,318]:
            box((wall,height,0),11,8,120,(17,17,26),'stone')
        box((body[0],311,-59),202,8,6,(15,15,22))
        for u in ([537,594] if sign>0 else [-67]):
            window((u,261,-60),RIGHT,15.5,35,(141,135,111))
        if sign<0:
            box((26,280,-60),39,83,6,(16,15,21))
            box((26,280,-64),33,78,3,(10,11,16))
            box((26,237,-64),44,3,4,(25,24,30))
        # Fill the end gable under a single pitch.
        quad(a+axis*29-AWAY*57+DOWN*31,end-AWAY*57+DOWN*31,(end.x,224,-57),(wall,224,-57),(13,12,17),'wood')
        for z in [-60,-27,26,57]:
            beam = AWAY*z + DOWN*(16+max(0,-z)*.37)
            rod(a+axis*10+beam,end+beam,6,(14,14,18))
        rod(a+axis*7+DOWN*42-AWAY*56,a+axis*7+DOWN*21+AWAY*56,6,(18,16,17))
        for z in [-60,60]:
            rail = AWAY*z+DOWN*(10+max(0,-z)*.37)
            rod(a+axis*7+rail,end+rail,4,(27,26,32),gloss=.85)
        # Roll tiles run downhill to the lane, with a returned lip and a
        # smaller concentric disc at the exposed end of each roll.
        for j in range(-4,5):
            o = a+DOWN*(5.2+max(0,-j)*5.6)+AWAY*(j*15)+axis*(.08*abs(j*15)-max(0,j)*6.4)
            if j in (-4,0,4):
                finial(o,-axis.normalized(),1.12 if j!=4 else 1.6)
            path = [o+axis*s+DOWN*b for s,b in [
                (191,0),(80,2.4),(28,2.1),(9,.9),(3,0),(1,-.8),(0,-1),(-.5,-1)]]
            sweep(path,[5,5,5,5,5,6.1,4.1,.1],(26,25,30),12,gloss=1.12)
            for t in (27,59,94,128,164):
                sweep([o+axis*(t+u)+DOWN*1.9 for u in [-2,0,3]],
                      [5,5.65,5],(27,26,30),8,gloss=1.35)
            lip = o-axis*.65
            sweep([lip+axis*t for t in [2,0,-.6,-1,-1.5]],
                  [5.9,6.3,4.3,3,.5],(36,36,42),10,gloss=1.63)
            c = o+DOWN*4
            d = c+AWAY*15-DOWN*(5.6 if j<0 else 0)
            quad(c,d,d+axis*190,c+axis*190,(11,10,16),'stone')
            if j%2 == 0:
                sweep([o+DOWN*10+axis*t for t in [2,3,5,28]],
                      [.5,5.5,5,5],(26,23,21),8,gloss=.9)
        balcony(end+AWAY*74,end-AWAY*77,52,5,(32,32,39))
        rod(end+AWAY*74+DOWN*9,end+AWAY*74-DOWN*57,6,(26,25,34),gloss=.7)
        box(end+AWAY*74-DOWN*57,16,4,16,(30,30,37))
        box(end+DOWN*20,13,44,127,(14,14,19))
        # Outer trunks close the image in the wide view.
        upright(end.x+sign*58,-65, [(-270,57),(120,46),(245,43),(440,58)],(11,12,18),12)


def paving():
    quad((18,325,-230),(554,325,-230),(554,325,102),(18,325,102),WHITE,'paving')
    # Shallow step, then the raised terrace. A lower return to the right
    # of the steps is flanked by two square finials and short stone lamps.
    box((287,325,94),489,16,84,(16,16,26),'stone')
    xs = [49,109,155,210,253,306,363,405,464,530]
    def pool(x,z):
        k = exp(-((x-245)/168)**2-((z-94)/82)**2)
        return (15+39*k,15+46*k,23+53*k)
    for l,r in zip(xs,xs[1:]):
        grid([[(l,316.8,z),(r,316.8,z)] for z in (52,100,147)],
             [[pool(x,z) for x in (l,r)] for z in (52,100,147)],'stone')
    # Individually worn coping stones interrupt the straight edge of the step.
    for x in range(54,522,24):
        z = rand(39,50)
        y = rand(315,319)
        c = tint(pool(x,z),rand(.64,.94))
        grid([[(x+dx,y+dy+rand(-.65,.65),z+dz+rand(-1,1)) for dx in (0,12,24)]
              for dy,dz in [(0,16),(0,1),(1,-1),(7,-1)]],
             [[tint(c,k*rand(.84,1.11)) for _ in range(3)] for k in (1,1.2,.76,.33)],'stone')
    # Thin chips break up the shadow at the foot of the curb.
    for i in range(54):
        x,z = rand(105,470),rand(14,47)
        w = rand(1.5,9)
        upright(x,z,[(325-w*.42,.32*w),(324,w),(326,w*1.03)],
                tint(pool(x,z),rand(.51,1.09)),6,gloss=.58)
    box((218,306,197),318,26,116,(15,16,28),'stone')
    box((216,299,139),318,4,8,(23,24,37),'stone')
    for i in range(9):
        u = 65+i*36
        box((u,293,164),35.2,7,40,tint((34,38,47),rand(.72,1.05)),'stone')
    box((324,301,144),51,6,13,(24,25,34),'stone')
    box((399,313,151),157,10,22,(18,19,28),'stone')
    for x in [371,455]:
        for y,w,h in [(310,29,5),(294,25,28),(280,31,4),(276,25,4),(272,18,4),(269,11,3)]:
            box((x+rand(-.6,.6),y,140),w,h,w,tint((27,27,37),rand(.78,1.16)),'stone')
            box((x,y-h/2,140-w/2),w*.96,1.2,1.4,(44,45,55),'stone')
        upright(x,140,[(264,1),(266,5),(269,7)],(39,41,61))
        box((x+12.6,294,140),1,28,24,(54,54,78),'stone')
    for x in [344,475]:
        upright(x,115,[(273,1),(278,6),(279,11),(281,11),(283,6),(294,6),(296,9),
                (300,8),(302,4),(314,6),(315,11),(319,11)],(24,25,39),gloss=.9)
        box((x,288,109),3,4,1,(51,54,60))


def lanterns():
    pale, pink = (123,152,132),(157,75,143)
    for a,b,y,depth,style in [(125,270,212,342,0),(344,485,227,365,1),
                               (335,456,215,548,2),(150,283,208,580,3)]:
        points = [project(u,y+9*sin(pi*(u-a)/(b-a)),depth) for u in np.linspace(a,b,11)]
        sweep(points,[.31]*11,(24,25,32),4)
        for i in range(2):
            u,v = [[(192,223),(211,225)],[(401,237),(418,241)],
                   [(376,232),(416,217)],[(226,221),(237,223)]][style][i]
            c = project(u,v,depth)
            color = (138,153,172) if style==2 else [pale,pink][i]
            radius = [6.7,7.0,6.7,6.8][style]
            rod(project(u,y+9*sin(pi*(u-a)/(b-a)),depth),c,.65,(25,24,32))
            upright(c.x,depth,[(c.y+dy,radius*k) for dy,k in
                [(-9,.29),(-6,.85),(-2,1),(3,.98),(7,.81),(9,.32)]],color,10,mat='paper')
            for s in [-1,1]:
                rod(c+DOWN*s*9,c+DOWN*s*12,radius*.85,(48,42,48),8)
            if i==1:
                for k in [-3,0,3]:
                    box(c-AWAY*radius+DOWN*k,7,1.3,1,tint(color,.46))
            cast = (46,59,47) if not i else (57,24,59)
            if style>=2:
                cast = tint((65,49,81),.48)
            glow(c-AWAY*12,72,81,tint(cast,.93))
            glow(c-AWAY*13,32,37,tint(cast,.85))
            if style<2:
                glow(project(u,v+8,84),53,57,tint(cast,.29))


def background():
    quad(project(-230,-235,2250),project(870,-235,2250),project(870,475,2250),
         project(-230,475,2250), WHITE,'night')
    # Two banks of rounded treetops recede behind the pavilions.
    for depth,base in [(1250,156),(790,178)]:
        for u in range(-130,790,30):
            v = base+rand(-14,18)
            p = project(u,v,depth)
            k = 1+depth/FOCAL
            w = rand(21,39)*k
            upright(p.x,depth,[(p.y,.12*w),(p.y+.15*w,.57*w),(p.y+.45*w,.83*w),
                              (p.y+w,w),(p.y+5*w,w)],(12,13,22),10)

    # Two leaning drums stand behind the trunks. Their light is much
    # weaker than the warm panes of the huts in the foreground.
    for sign in [-1,1]:
        x = 89 if sign<0 else 506
        first = {name:len(group[0]) for name,group in batches.items()}
        depth = 300 if sign>0 else 253
        k = 1+depth/FOCAL
        center = project(x,175,depth)
        for y,w,h,col in [(105,87,60,(17,17,22)),(160,89,34,(13,14,21)),
                          (187,103,26,(18,18,26)),(247,87,112,(17,17,23))]:
            p = project(x,y,depth)
            upright(p.x,depth,[(p.y-h*k/2,w),(p.y+h*k/2,w)],col,12)
        for y,w in [(52,106),(58,101),(68,94),(144,99),(153,92),(185,100),(192,108),(201,97)]:
            p = project(x,y,depth)
            upright(p.x,depth,[(p.y-5,w-5),(p.y,w),(p.y+7,w-4)],(19,19,27),16)
        for u,v in [(x-38,111),(x+32 if sign>0 else x+43,111),(x-sign*49,229)]:
            if sign > 0 and u == x-38:
                continue
            c = project(u,v,depth-112)
            window(c,RIGHT,13,31,(136,132,118),.29 if u<x else .1)
        def rail(a):
            return center+V((106*sin(a),-36,-106*cos(a)))
        for j in range(-3,3):
            balcony(rail(j*.51),rail((j+1)*.51),27,4)
            column = rail(j*.51)*.94 + center*.06
            rod(column,column-DOWN*91,5.3,(17,16,21))
        for y in [62,142,171,182]:
            c = project(x,y,depth)
            upright(c.x,depth,[(c.y-4,94),(c.y,109),(c.y+6,102)],(15,15,25),20)
        for y in (87,107,127,216,236):
            p = project(x,y,depth)
            upright(p.x,depth,[(p.y,87),(p.y+2,89),(p.y+5,87)],(24,24,30),12)
        # Lean the entire building, including its sash and railing.
        for name,(verts,colors,_,_) in batches.items():
            for i in range(first.get(name,0),len(verts)):
                if name not in ('halo','paper'):
                    colors[i] = tuple(v+b for v,b in zip(colors[i], (6,7,9)))
                vx,vy,vz = V(verts[i])-center
                scale = .78 if sign>0 else 1
                vy *= (.72 if sign>0 else .85) if vy<0 else 1
                verts[i] = center + V((scale*(vx+.155*sign*vy),vy-.155*sign*vx,vz*scale))
        if sign>0:
            balcony(project(557,151,102),project(675,106,102),54,8,(23,23,29))
            for u in [558,614,669]:
                box(project(u,148-(u-558)*.38,104),10,84,11,(17,18,22))
        # The large blue-black trunks and their buttress roots.
        x = 105 if sign<0 else 489
        path = [project(x+sign*(y-132)*.15,y,83) for y in [-265,-62,91,184,239,266,295]]
        sweep(path,[36,29,26,29,33,39,49],(18,19,26),24,gloss=1.35)
        for i in [-1,1]:
            sweep([path[4],path[5]+RIGHT*i*34,path[6]+RIGHT*i*51],
                  [26,18,12],(16,17,30))
        for j in range(52):
            u = x+rand(-92,97)
            v = -38+rand(-28,18)+18*sin(u*.034)
            if sign>0 and u > 500:
                v += 41
            p = project(u,v,73)
            r = rand(16,42)
            upright(p.x,73,[(p.y-r,r*.6),(p.y,r),(p.y+r*.87,r*.56),(p.y+r,1)],(10,12,16),6)
    # Leaf clusters beneath the right branch.
    sweep([project(x,y,72) for x,y in [(485,-14),(513,38),(563,24),(616,-8)]],
          [14,10,7,3],(11,12,16))
    for j in range(29):
        u,v = rand(485,626),rand(-24,31)
        p = project(u,v,71)
        upright(p.x,71,[(p.y-16,13),(p.y,22),(p.y+19,7)],(11,12,16),7)
    # Leaves interrupt the lower edge of the canopy in the high view.
    for x,y in [(21,19),(63,-1),(487,9),(531,52),(568,39),(606,18)]:
        center = project(x,y,69)
        for j in range(64):
            start = center + V((rand(-36,36),rand(-14,9),rand(-9,10)))
            t = rand(0,tau)
            a = V((cos(t),sin(t),0))*rand(5,13)
            b = V((-sin(t),cos(t),0))*rand(2,5)
            quad(start-a,start+b,start+a,start-b,tint((19,20,24),rand(.54,1.29)))
    for u in range(388,446,8):
        c = project(u,218,565)
        box(c,11,28,6,(30,27,33))
        for h in (-6,4):
            box(c-AWAY*4+DOWN*h,6,8,2,(61,54,53))
    # A low parapet behind the left pair of lights.
    a,b = project(116,248,438),project(259,234,438)
    quad(a,b,b+DOWN*100,a+DOWN*100,(21,21,40),'stone')
    rod(a,b,4,(24,25,40))
    for j in range(12):
        foot = a+(b-a)*j/12+AWAY*10
        rod(foot,foot-DOWN*58,4,(24,23,44))
    glow(project(171,236,416),82,64,(9,10,23))


def export():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name,(verts,colors,uvs,faces) in batches.items():
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([((x-320)/64,d/64,(325-y)/64) for x,y,d in verts],[],faces)
        uv = mesh.uv_layers.new()
        values = np.array(uvs,'f')
        values[:,1] = 1-values[:,1]
        uv.data.foreach_set('uv', values[np.ravel(faces)].ravel())
        attr = mesh.color_attributes.new(name='Paint',type='FLOAT_COLOR',domain='POINT')
        rgb = np.asarray(colors,'f')
        # Give painted recesses a cool sky contribution that falls off on lit faces.
        if name in ('wood','stone','solid'):
            rgb += np.maximum(0,1-rgb/62)*[4,4,3]
            # Exponential aerial perspective in world depth. The unlit
            # distant forms share the cloud bank's low-contrast slate.
            depth = np.asarray(verts)[:,2:3]
            fog = 1-np.exp(-np.maximum(depth-279,0)/412)
            rgb = rgb*(1-fog)+fog*[24,27,37]
        paint = np.clip(rgb/255,0,1)
        attr.data.foreach_set('color',np.column_stack([paint,np.ones(len(verts),'f')]).ravel())
        mesh.color_attributes.active_color = attr
        mesh.update()
        bpy.context.collection.objects.link(bpy.data.objects.new(name,mesh))
        print(name,len(verts),'vertices,',len(faces),'triangles')
    bpy.ops.export_scene.gltf(filepath=str(OUT/'city_park.glb'),export_format='GLB',
        export_materials='NONE',export_vertex_color='ACTIVE',export_normals=False,
        export_animations=False,export_cameras=False,export_lights=False,export_yup=True)


textures()
background()
pagoda()
ornament()
houses()
paving()
lanterns()
export()
