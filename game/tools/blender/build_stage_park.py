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
    save('wood', 128 + 7*noise(6, 80) + 7*noise(18, 184) + 6*noise(130, 240))
    save('stone', 128 + 10*noise(8, 9) + 10*noise(43, 39) + 10*noise(200, 190))
    y, x = np.mgrid[:size, :size] / size
    save('paper', 130 - 34*(2*x-1)**4 - 33*(2*y-1)**4 + 3*noise(44, 7) + 4*noise(100, 120))

    size = 512
    y, x = np.mgrid[:size, :size] / size
    u, v = x*1100 - 230, y*710 - 235
    cloud = noise(12, 14) + .42*noise(25, 26) + .18*noise(68, 52)
    haze = np.clip((v-84+cloud*15)/102, 0, 1)
    sky = np.array([16, 18, 23]) + haze[..., None]*[21, 24, 37] + cloud[..., None]*2.65
    moon = np.maximum(0,np.hypot(u-306, v-14)+cloud*1.8)
    glow = np.exp(-(moon/48)**2)
    sky += (glow*.46 + np.exp(-(moon/32)**3)*.85)[..., None]*[250, 252, 214]
    sky += np.exp(-(moon/75)**2)[..., None]*[17, 19, 28]
    save('night', sky)

    # Warped cells with separate bevel, grout and shallow pits. The moon
    # catches the high points behind the centre of the fighting strip.
    u, d = x*536+18, y*332-230
    a = u + noise(12, 10)*2.6 + noise(61, 54)*1.65 + noise(140, 125)*.7
    b = d + noise(17, 13)*3.0 + noise(62, 49)*2.35 + noise(240, 200)*.4
    gx, gy = np.floor(a/41).astype(int), np.floor(b/54).astype(int)
    centers = noise_rng.uniform(.08, .92, (20, 20, 3))
    first, second, tone = (np.full_like(x, 1000.) for _ in range(3))
    for i in range(-1, 2):
        for j in range(-1, 2):
            ix, iy = gx+i, gy+j
            cx, cy, lum = centers[ix, iy].transpose(2, 0, 1)
            dist = np.hypot(a/41-ix-cx, b/54-iy-cy)
            tone = np.where(dist < first, lum, tone)
            second = np.minimum(second, np.maximum(dist, first))
            first = np.minimum(first, dist)
    rim = np.clip((second-first)*8.5, 0, 1)
    bevel = np.gradient(rim)[0]
    light = np.exp(-((u-265)/168)**2 - ((d-14)/156)**2)
    pool = np.exp(-((u-245)/80)**2 - ((d-25)/65)**2)
    rock = np.array([15., 15., 24.]) + light[..., None]*[31, 34, 37] + pool[..., None]*[13, 16, 11]
    variation = .78 + tone*.36 + .061*noise(28, 20) + .067*noise(180, 140)
    rock *= (variation*(.61+.39*rim+.62*bevel))[..., None]
    rock *= np.clip((d+170)/115, .54, 1)[..., None]
    save('paving', rock)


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
    glow(light,w*4.5,h*2.1,(32,29,26))
    glow(light+front,w*1.75,h*1.16,(32,30,26))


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
             [[tint((34,31,31),v*k) for v in (.72,1.25,.72)] for k in (.52,1,.79)],'stone')
        if -pi*.56 < (a+b)/2 < pi*.56:
            c = foot + DOWN*h*.53 + DOWN.cross(axis)
            window(c,axis,13 if upper else 20,31 if upper else 36,
                   (131,130,121) if upper else (149,146,131), .48 if j == -1 and not upper else .08)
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
            shades.append(tint((28,30,40), k*light*.88))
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
        sweep(path,[2.6,3,3.3,3.6,4,4,5.2,.8],(29,31,39),10,gloss=2.45)
        cap = path[-1]
        if tip>.4:
            finial(cap,V((sin(a),0,-cos(a))),1.22)
        sweep([cap+V((sin(a),0,-cos(a)))*s for s in [-2,0,1,2]],
              [4.8,5.3,3.9,.4],(30,30,36),8,gloss=2.1)


def ornament():
    # The silhouette is visible in P4 and 4FBm7_KmQbI f_00437.
    bronze = (31,31,22)
    rim = (45,44,31)

    def cast(path, col=bronze, gloss=3.6, n=14):
        sweep([project(u,v,d) for u,v,d,w in path],
              [w*(1+d/FOCAL) for u,v,d,w in path],col,n,gloss=gloss)

    # The body follows the dome. The return narrows and slips behind the drum.
    coil = [(248,54,238,1),(258,48,234,7),(273,38,228,13),(292,35,231,18),
          (316,32,234,16),(340,39,240,14),(359,51,249,11),(371,67,256,9),
          (378,84,277,6),(376,96,299,4),(365,107,323,2),(355,108,334,.4)]
    cast(coil)
    cast([(260,49,216,3),(274,35,216,15),(283,20,217,19),(292,4,216,18),
          (300,-13,209,18),(316,-23,200,16),(327,-18,190,14),
          (334,-5,185,12),(344,3,177,8),(349,1,171,2)])
    cast([(309,-6,169,4),(322,8,159,5),(335,12,159,5),(343,10,160,1)])
    # Broken raised scutes along the exposed sweep catch a narrow gold rim.
    for j in range(4,9):
        start,end = coil[j:j+2]
        dx,dy = end[0]-start[0],end[1]-start[1]
        span = (dx*dx+dy*dy)**.5
        for t in (.12,.39,.68,.9):
            u,v,d,radius = [a+(b-a)*t for a,b in zip(start,end)]
            radius *= 1.12
            def scale_point(a,offset,w):
                # Wrap each raised edge around the section toward the viewer.
                across = radius*sin(a)
                return (u+(across*dy+offset*dx)/span, v+(offset*dy-across*dx)/span,
                        d-radius*(1+d/FOCAL)*cos(a)-3, w)
            cast([scale_point(.03,0,.25),scale_point(.56,-2,1.55),
                  scale_point(1.06,-1,1.1),scale_point(1.47,0,.16)],
                 (64,65,46),2.85,7)
    cast([(319,17,211,.3),(340,25,216,1.7),(363,40,228,1.7),
          (378,62,240,1.35),(383,80,268,.15)],(98,99,88),1.95,8)
    cast([(274,40,193,.2),(283,31,190,1.3),(294,24,191,.5)],rim,2.4,7)
    for x,d in [(305,169),(324,208)]:
        cast([(x-6,-4,d,6),(x,13,d,6),(x+3,30,d-9,4.6),(x+7,41,d-16,5.5),
              (x+14,48,d-19,5),(x+20,51,d-21,1.2)],rim)
        for i in range(3):
            u = x+12+i*3
            cast([(u,45,d-28,1.8),(u+3,49,d-29,1.6),(u+4,54,d-30,.18)],rim,3,7)
        cast([(x-4,7,d-9,.2),(x+1,25,d-10,1.15),(x+6,40,d-24,.9),
              (x+13,46,d-27,.2)],(85,88,67),2.5,7)
        for i in range(8):
            cast([(x-5+i*.9,5+i*3,d-10,.5),(x-2+i*.9,6+i*3,d-12,1.4),
                  (x+1+i*.9,5+i*3,d-10,.4)],rim,2.2,6)
    for x,d in [(322,155),(333,190)]:
        cast([(x,-14,d,5),(x+9,-24,d,5),(x+19,-46,d,1)])
        cast([(x+1,-10,d,1),(x+6,-8,d-3,4),(x+10,-7,d,1)],rim)
    for i in range(11):
        t = i/10
        x,y = 278+41*t,-4-27*sin(t*1.85)
        cast([(x,y,204,4),(x-5,y-7,204,3),(x+1,y-11,204,.3)],rim,1.4,6)
    # Return curl rises just outside the balcony on the left.
    cast([(254,141,307,5),(247,154,288,7),(236,162,264,8),(226,161,250,7),
          (220,151,227,6),(222,138,216,5),(227,127,210,3.5),(234,121,208,4),
          (237,122,205,3),(241,130,208,1.7),(245,137,209,.3)])
    for i in range(8):
        cast([(219+i*.9,147-i*3,202,.5),(221+i*.9,146-i*3,199,1.3),
              (225+i*.9,149-i*3,202,.2)],rim,2,6)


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
            window((u,261,-60),RIGHT,15.5,35,(169,162,128))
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
            o = a+DOWN*(5.2+max(0,-j)*5.6)+AWAY*(j*15)+axis*(.08*abs(j*15))
            if j in (-4,0,4):
                finial(o,-axis.normalized(),.78)
            path = [o+axis*s+DOWN*b for s,b in [
                (191,0),(80,2.4),(28,2.1),(9,.9),(3,0),(1,-.8),(0,-1),(-.5,-1)]]
            sweep(path,[5,5,5,5,5,6.1,4.1,.1],(26,25,30),12,gloss=1.12)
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
        return (12+32*k,12+41*k,23+41*k)
    for l,r in zip(xs,xs[1:]):
        grid([[(l,316.8,z),(r,316.8,z)] for z in (52,100,147)],
             [[pool(x,z) for x in (l,r)] for z in (52,100,147)],'stone')
    # Individually worn coping stones interrupt the straight edge of the step.
    for x in range(54,522,24):
        z = rand(46,51)
        y = rand(316,318)
        c = tint(pool(x,z),rand(.64,.94))
        grid([[(x+dx,y+dy+rand(-.65,.65),z+dz+rand(-1,1)) for dx in (0,12,24)]
              for dy,dz in [(0,16),(0,1),(1,-1),(7,-1)]],
             [[tint(c,k*rand(.84,1.11)) for _ in range(3)] for k in (1,1.2,.76,.33)],'stone')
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
    pale, pink = (115,122,99),(96,56,93)
    for a,b,y,depth,style in [(125,270,212,342,0),(344,485,227,365,1),
                               (335,456,215,548,2),(150,283,208,580,3)]:
        points = [project(u,y+9*sin(pi*(u-a)/(b-a)),depth) for u in np.linspace(a,b,11)]
        sweep(points,[.51]*11,(24,25,32),4)
        for i in range(2):
            u,v = [[(192,223),(211,225)],[(401,237),(418,241)],
                   [(376,232),(416,217)],[(226,221),(237,223)]][style][i]
            c = project(u,v,depth)
            color = (94,88,96) if style==2 else [pale,pink][i]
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
            glow(c-AWAY*12,64,72,tint(cast,.85))
            glow(c-AWAY*13,29,32,tint(cast,.51))
            if style<2:
                glow(project(u,v+8,84),43,46,tint(cast,.19))


def background():
    quad(project(-230,-235,2250),project(870,-235,2250),project(870,475,2250),
         project(-230,475,2250), WHITE,'night')
    for depth,base,c in [(1400,169,(23,27,39)), (970,199,(18,22,32))]:
        for u in range(-210,830,84):
            v = base+rand(-24,19)
            p = project(u,v,depth)
            k = 1+depth/FOCAL
            box(p+DOWN*k*60,k*76,k*120,90,c)
            for sign in [-1,1]:
                edge = p+RIGHT*sign*54*k-AWAY*54
                quad(p-AWAY*54-DOWN*21*k,edge-DOWN*3*k,edge+DOWN*5*k,p-AWAY*54+DOWN*4*k,c)
                quad(edge-DOWN*3*k, edge+RIGHT*sign*5*k-DOWN*11*k,
                     edge+RIGHT*sign*3*k+DOWN*2*k,edge+DOWN*5*k,c)
            for j in range(9):
                x = u+rand(-43,43)
                y = v+rand(-14,17)
                upright(project(x,y,depth).x,depth-67,[(project(x,y,depth).y,12),
                    (project(x,y+13,depth).y,rand(23,43)), (project(x,y+56,depth).y,50)],tint(c,rand(.84,1.07)),8)

    # Two leaning drums stand behind the trunks. Their light is much
    # weaker than the warm panes of the huts in the foreground.
    for sign in [-1,1]:
        x = 89 if sign<0 else 502
        first = {name:len(group[0]) for name,group in batches.items()}
        depth = 221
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
            c = project(u,v,126)
            window(c,RIGHT,13,31,(136,132,118),.29 if u<x else .1)
        def rail(a):
            return center+V((106*sin(a),-36,-106*cos(a)))
        for j in range(-3,3):
            balcony(rail(j*.51),rail((j+1)*.51),27,4)
            column = rail(j*.51)*.94 + center*.06
            rod(column,column-DOWN*112,4,(17,16,21))
        for y in [62,142,182]:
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
                verts[i] = center + V((vx+.155*sign*vy,vy-.155*sign*vx,vz))
        # The large blue-black trunks and their buttress roots.
        x = 105 if sign<0 else 481
        path = [project(x+sign*(y-132)*.15,y,83) for y in [-265,-62,91,184,239,266,295]]
        sweep(path,[44,36,31,35,38,44,52],(17,18,29),24,gloss=1.62)
        for i in [-1,1]:
            sweep([path[4],path[5]+RIGHT*i*34,path[6]+RIGHT*i*51],
                  [26,18,12],(16,17,30))
        for j in range(52):
            u = x+rand(-92,97)
            v = -88+rand(-36,16)+25*sin(u*.034)
            if sign>0 and u > 500:
                v += 46
            p = project(u,v,73)
            r = rand(16,42)
            upright(p.x,73,[(p.y-r,r*.6),(p.y,r),(p.y+r*.87,r*.56),(p.y+r,1)],(10,12,16),6)
    # Leaf clusters beneath the right branch.
    sweep([project(x,y,72) for x,y in [(485,-54),(513,-31),(563,-13),(616,-23)]],
          [14,10,7,3],(11,12,16))
    for j in range(29):
        u,v = rand(485,626),rand(-52,-12)
        p = project(u,v,71)
        upright(p.x,71,[(p.y-16,13),(p.y,22),(p.y+19,7)],(11,12,16),7)
    # Leaves interrupt the lower edge of the canopy in the high view.
    for x,y in [(187,-43),(218,-57),(487,-46),(534,1),(581,4),(606,-16)]:
        center = project(x,y,69)
        for j in range(64):
            start = center + V((rand(-36,36),rand(-14,9),rand(-9,10)))
            t = rand(0,tau)
            a = V((cos(t),sin(t),0))*rand(5,13)
            b = V((-sin(t),cos(t),0))*rand(2,5)
            quad(start-a,start+b,start+a,start-b,tint((11,13,17),rand(.7,1.1)))
    # A low parapet behind the left pair of lights.
    a,b = project(116,248,438),project(259,234,438)
    quad(a,b,b+DOWN*100,a+DOWN*100,(21,21,40),'stone')
    rod(a,b,4,(32,33,52))
    for j in range(12):
        foot = a+(b-a)*j/12+AWAY*10
        rod(foot,foot-DOWN*58,4,(24,23,44))
    glow(project(171,236,416),82,64,(12,13,37))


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
            rgb += np.maximum(0,1-rgb/62)*[5,5,6]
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
