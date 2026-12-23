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
    save('wood', 125 + 11*noise(6, 43) + 8*noise(18, 184) + 6*noise(130, 240))
    save('stone', 127 + 7*noise(8, 9) + 6*noise(43, 39) + 6*noise(200, 190))
    y, x = np.mgrid[:size, :size] / size
    save('paper', 128 - 47*(2*x-1)**4 - 45*(2*y-1)**4 - 9*np.exp(-((x-.49)/.048)**2) + 3*noise(44, 7) + 4*noise(100, 120))

    size = 512
    y, x = np.mgrid[:size, :size] / size
    u, v = x*1100 - 230, y*710 - 235
    cloud = noise(12, 14) + .42*noise(25, 26) + .18*noise(68, 52)
    haze = np.clip((v-84+cloud*15)/102, 0, 1)
    sky = np.array([8, 9, 14]) + haze[..., None]*[13, 15, 26] + cloud[..., None]*2.4
    moon = np.hypot(u-309, v-21)+cloud*2.65
    sky += np.exp(-(moon/37)**3)[..., None]*[198, 207, 212]
    sky += np.exp(-(moon/56)**2)[..., None]*[66, 69, 70]
    # Broken cloud bank lit from behind. The soft outer glow continues
    # across the right-hand canopy when the moon moves out of frame.
    cloud_light = np.exp(-((u-367)/153)**2-((v+9+cloud*8)/54)**2)
    sky += (cloud_light * (1+.14*cloud))[..., None]*[12, 15, 18]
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
    crown = np.minimum(1,edge/3.7)**.46
    grit = noise(28,31)*.46+noise(96,77)*.16+noise(290,210)*.09
    relief = crown*(2.5+grit)
    ny,nx = np.gradient(relief)
    nz = 1/np.sqrt(1+nx*nx+ny*ny)
    roughness = np.clip(.44+grit*.16+.26*(1-crown),.29,.83)
    spec = np.clip((.92-.39*ny-.05*nx)*nz,0,1)**(10/roughness)
    # Narrow reflected pool under the moon, with falloff into the side
    # recesses. Lift the joints without saturating the slate.
    light = np.exp(-((u-278)/142)**2 - ((d-13)/110)**2)
    pool = np.exp(-((u-234)/68)**2 - ((d-14)/59)**2)
    shade = (.28+.59*tone+.14*grit)*(.59+.41*crown)
    lit = (shade+.77*spec)*light
    rock = np.array([10.,10.,20.])+lit[...,None]*[30,32,39]+pool[...,None]*[12,15,13]
    rock += (shade-.45)[...,None]*[14,14,20]
    rock += (grit*light)[...,None]*[4,4,6]
    # Contact shadows at the bench feet and beneath the step.
    for seat in (87,490):
        rock *= 1-.41*np.exp(-((u-seat)/29)**2-(d/27)**2)[...,None]
    rock *= 1-.35*np.exp(-((d-49)/12)**2)[...,None]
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
            if mat == 'slate':
                # Diffuse moon reflection across each weathered roll.
                shine = .38 * max(0, -.88*normal.y-.46*normal.z)**5
                shine *= .78+.22*sin(center.x*.16+center.z*.2)
            if mat == 'bronze':
                shine = max(0, normal.dot(V((-.52,-.78,-.35))))**29
                shine += .7*max(0, normal.dot(V((.96,-.23,-.15))))**39
                sky = max(0, -normal.y*.62-normal.z*.75+.23*normal.x)
                shine += .35*sky**12 + 1.1*sky**96
                diffuse += .45
            shades.append(tint(color, diffuse+gloss*shine))
        rows.append(row)
        paint.append(shades)
    # Rings advance clockwise about the tangent. Reverse to export
    # outward normals for the view-dependent sky reflections.
    if mat in ('bronze','slate'):
        rows.reverse()
        paint.reverse()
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
        box(c+axis*i*(w/2+2.5), 5, h+9, 4, (13,12,17), axis=axis)
        box(c+DOWN*i*(h/2+2), w+10, 5, 4, (12,11,16), axis=axis)
        box(c+DOWN*i*(h/2+5), w+13, 2.4, 5, (25,23,27), axis=axis)
        box(c+front*2.2+axis*i*(w/2+.22), .78, h+2, .5, (82,73,64), axis=axis)
    a = c-axis*w*.5-DOWN*h*.5+front*.28
    if shade:
        quad(a,a+axis*w,a+axis*w+DOWN*h*shade,a+DOWN*h*shade,(53,50,54),'wood')
    quad(a+DOWN*h*shade,a+axis*w+DOWN*h*shade,a+axis*w+DOWN*h,a+DOWN*h,color,'paper')
    # Glazing catches more light along the edges facing the paper.
    for side in [-1,1]:
        box(c+front*2.6+axis*side*(w/2+.7),1.1,h,1,(93,78,61),axis=axis)
    light = c+front*8+DOWN*h*shade*.45
    facing = max(.22, abs(axis.x))
    glow(light,w*5.0*facing,h*2.14,tint((43,40,36),facing))
    glow(light+front,w*2.14*facing,h*1.32,tint((48,45,39),facing))


def balcony(a, b, h, count, base=(15,15,21)):
    line = b-a
    for dy, radius in [(0,2.8),(h,1.8),(h-5,.85)]:
        rod(a-DOWN*dy,b-DOWN*dy,radius,base,gloss=.85)
    for j in range(count+1):
        foot = a+line*j/count
        heavy = j in (0,count)
        rod(foot, foot-DOWN*(h+3*heavy), 2.9 if heavy else 1.65,base,gloss=.75)
        if h > 30:
            upright(foot.x,foot.z,[(foot.y-d,w) for d,w in [(7,1.8),(12,2.4),(17,2.1),(20,1.7)]],
                    (39,37,40),gloss=.85)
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
             [[tint((28,28,32),v*k) for v in (.76,1.03,.76)] for k in (.52,1,.79)],'stone')
        if -pi*.56 < (a+b)/2 < pi*.56:
            c = foot + DOWN*h*.53 + DOWN.cross(axis)
            if upper:
                middle = j == -1
                window(c,axis,16 if middle else 10,31,
                       (109,103,92) if middle else (134,128,115),.09)
                if middle:
                    for side in [-1,1]:
                        box(c+axis*side*13,2,45,4,(37,35,37),axis=axis)
            else:
                window(c,axis,22,37,(142,136,117),.48 if j == -1 else .08)
                box(c+DOWN*22+DOWN.cross(axis)*2,33,2.6,5,(42,39,39),axis=axis)
        for dy, w, dep in [(2,6,10),(9,3,5),(h-3,5,10),(h-9,3,5)]:
            box(foot+DOWN*dy,(left-right).length+2,w,dep,(16,15,20),axis=axis)
        upright(left.x,left.z,[(top,10),(top+6,10),(top+9,9.4),(bottom-11,9.3),
            (bottom-9,9),(bottom-6,8),(bottom-4,10),(bottom,10)], (27,26,32),n=14,gloss=1.28)
        if not upper:
            upright(left.x,left.z,[(bottom-14,10),(bottom-13,12),(bottom-11,11),
                    (bottom-6,12),(bottom-3,14),(bottom,14)],(25,25,32),12,gloss=1.1)
        if upper:
            balcony(point(a,radius+9,bottom-3),point(b,radius+9,bottom-3),33,7,(37,36,40))


def finial(tip, outward, size):
    # A swept ceramic hook with a narrow highlight on its raised edge.
    path = [tip+size*(outward*u+DOWN*v) for u,v in
            [(-9,2),(-3,0),(2,-2),(4,-6),(3,-9),(.5,-10),(-1,-8)]]
    sweep(path,[size*w for w in (3,4,3.6,3,2.3,1.8,.55)],(23,23,30),12,'slate',gloss=2.3)
    sweep([p-DOWN*size*2.7 for p in path[:4]],[size*w for w in (.4,.85,1,.1)],
          (53,58,66),6,gloss=.92)


def pagoda():
    cx, cz = 294, 276
    storey(cx,cz,114,202,289,0)
    storey(cx,cz,90,53,154,.5,True)
    upright(cx,cz,[(-5,1),(2,57),(15,84),(23,97),(28,100),(51,98),(56,99),(61,88),(62,1)],(15,17,25),40,gloss=1.55)
    upright(cx,cz,[(25,99),(27,103),(29,101),(31,99)],(42,44,55),40,gloss=1.3)
    upright(cx,cz,[(150,90),(155,93),(158,91),(163,86)],(19,20,29),32)
    upright(cx,cz,[(193,138),(199,130),(205,112),(209,106)],(12,12,17),32)
    upright(cx,cz,[(280,114),(283,120),(285,122),(289,124)],(33,33,41),32)

    # Scalloped eave, swept out along curved tile courses. Each low point
    # joins two raised half-round tiles. Projecting corner caps turn up.
    rows, colors = [], []
    sections = [(80,158,.49),(88,165,.79),(94,174,.72),(106,183,.95),
                (124,190,1.13),(140,193,1.2),(144,193,1.7),(144,196,.67),(141,201,.45)]
    for radius,y,k in sections:
        row, shades = [], []
        for i in range(193):
            t = tau*i/192
            wave = (.5+.5*cos(t*24))
            corner = (.5+.5*cos(t*8+pi))**7
            f = (radius-80)/64
            r = radius+corner*8*f
            row.append((cx+r*sin(t),y-5*f*wave-8*f*corner,cz-r*cos(t)))
            light = (1+.22*sin(t*24)+.17*wave+.15*cos(t*5))*(1-.25*sin(t))
            shades.append(tint((22,24,35), k*light))
        rows.append(row)
        colors.append(shades)
    grid(rows,colors,'stone',(16,1))
    sweep(rows[6],[1.1]*len(rows[6]),(27,28,36),6,gloss=1.35)
    for i in range(24):
        a = tau*i/24
        tip = (.5+.5*cos(a*8+pi))**7
        path = [(cx+(r+tip*8*(r-80)/64)*sin(a),y-(5+8*tip)*(r-80)/64,
                 cz-(r+tip*8*(r-80)/64)*cos(a)) for r,y,k in sections[:7]]
        path.append(V(path[-1])+V((4*sin(a),-tip*3,-4*cos(a))))
        sweep(path,[2.6,3,3.3,3.6,4,4,5.2,.8],(22,24,34),16,'slate',gloss=2.65)
        # The turned ridge is slightly brighter along its moonward edge.
        line = [V(p)+V((-1.5,-h,-.7)) for p,h in zip(path,(2,3,3.25,3.7,4,4.1,4.8))]
        sweep(line,[.2,.53,.68,.86,.9,.64,.15],(75,77,89),6,gloss=.85)
        cap = path[-1]
        if tip>.32 or i in (6,18):
            finial(cap,V((sin(a),0,-cos(a))),1.12)
        sweep([cap+V((sin(a),0,-cos(a)))*s for s in [-2,0,1,2]],
              [4.8,5.3,3.9,.4],(22,23,29),12,'slate',gloss=2.4)


def ornament():
    # In the wide view the shoulder is silhouetted against the moon.
    # Catmull-Rom interpolation carries the taper through each bend.
    bronze, rim = (30,31,27), (49,50,42)

    # Compress the shoulders toward the cornice. Keep the swept
    # crown against the moon and the lower return behind the drum.
    def seat(u,v,d):
        t = max(0, min(1, (v+46)/45, (104-v)/46))
        return project(300+(u-300)*(1-.075*t), v+t*(12-.16*v), d)

    def cast(path, col=bronze, gloss=2.8, n=18):
        curve = []
        controls = [V(p) for p in [path[0], *path, path[-1]]]
        for a,b,c,d in zip(controls,controls[1:],controls[2:],controls[3:]):
            for t in (0,.333,.667):
                curve.append(b+.5*t*((c-a)+t*((2*a-5*b+4*c-d)+t*(3*(b-c)+d-a))))
        curve.append(controls[-1])
        sweep([seat(u,v,d) for u,v,d,w in curve],
              [max(.05,w)*(1+d/FOCAL) for u,v,d,w in curve],col,n,'bronze',gloss)

    # Low heavy haunch, continuous arched back, lower jaw and swept crest.
    cast([(247,57,232,2),(265,50,225,12),(285,42,221,18),(313,39,224,21),
          (342,41,227,22),(357,51,232,22),(368,66,242,18),(370,80,265,16),
          (363,97,285,12),(345,110,308,3)], (17,18,16),3.2,32)
    cast([(267,53,206,7),(281,36,205,21),(290,15,199,22),(299,0,197,19),
          (313,-8,193,16),(327,-5,189,13),(335,6,183,11),(339,13,178,7),
          (347,18,170,5),(351,17,168,1.6)],bronze,2.65,28)
    cast([(319,4,161,6),(326,15,160,4),(335,21,157,3),(346,23,158,.4)])
    cast([(329,5,164,3),(333,4,164,3.5),(338,8,165,.6)],rim,3)
    cast([(343,15,165,1.7),(349,14,164,1.4),(351,16,164,.3)],rim,3,10)
    for x,d in [(319,155),(330,190)]:
        cast([(x,-5,d,5),(x+8,-17,d,4),(x+17,-27,d,3),(x+20,-39,d,.3)])
    for i in range(10):
        t = i/9
        x,y = 269+48*t,17-39*sin(t*1.7)
        cast([(x,y,201,4),(x-5,y-9,201,3),(x-1,y-15,201,.3)],rim,1.6,8)
    # Raised brow, flared snout and a backlit crest in the wide view.
    cast([(293,-5,176,10),(304,-23,175,12),(319,-26,177,10),(329,-18,167,7),
          (333,-9,164,4)],bronze,2.9)
    cast([(312,-21,162,.1),(323,-24,158,3),(328,-20,157,1.4),
          (333,-21,156,.1)],rim,3,10)
    for i in range(5):
        x,y = 280+i*8,-14-i*4
        cast([(x,y,189,4),(x-3,y-9,187,3),(x+2,y-14,185,.2)],rim,1.6,8)
    # Crescent reflections break at the belly where it curls behind the cap.
    cast([(329,18,181,.1),(351,22,188,1.45),(369,35,199,1.25),
          (381,56,211,1.5),(386,86,232,.1)],(118,120,112),1.3,9)
    for i in range(3):
        cast([(359,68+7*i,191,.1),(365,69+7*i,190,1),
              (370,72+7*i,190,.1)],rim,1.5,8)
    # A pair of swept whiskers and a thin lip of moonlight at the jaw.
    cast([(345,16,153,.4),(340,22,150,1.2),(328,20,149,1.5),
          (321,14,148,1.4),(320,6,148,.1)],(55,59,49),1.65,8)
    cast([(347,17,154,.7),(353,21,153,1),(355,26,154,.6),
          (351,28,156,.1)],rim,2,8)
    # Staggered scale edges follow the curve of the shoulder.
    for row in range(5):
        for j in range(3):
            x,y = 275+7*j-2*row,9+6*row+(j%2)*3
            z = 171+row*1.4-j*1.5
            cast([(x-3,y-1,z,.1),(x,y+1.6,z-1,.8),(x+3,y,z,.1)],
                 (39,40,34),2.2,7)
    # Bent wrists over the cornice, separate knuckles and hooked claws.
    def paw(arm):
        cast(arm, (32,35,31),4.3)
        u,v,z,_ = arm[-1]
        for i in range(3):
            offset = (i-1)*4
            cast([(u+offset,v-2,z-5,3),(u+offset+5,v+1,z-8,3.1),
                  (u+offset+8,v+5,z-10,1.9),(u+offset+8,v+9,z-11,.2)],rim,3,10)

    paw([(272,38,214,7),(256,47,210,6),(246,49,202,4)])
    for x,d,y in [(306,155,4),(327,190,-19)]:
        paw([(x-9,-12,d+22,6),(x-3,-7,d,11),(x+1,9,d,9),(x+3,24+y*.5,d-4,6),
             (x+7,41+y,d-14,6),(x+14,48+y,d-17,7)])
        for i in range(6):
            u,v = x+1+.67*i,7+i*4+y*.5
            cast([(u-5,v-2,d-13,.35),(u,v,d-16,1.25),
                  (u+4,v-3,d-14,.2)],rim,2.6,8)

    cast([(305,22,131,.2),(307,37,129,1.6),(313,48,125,2.1),
          (320,52,125,.15)],(82,88,77),2.2,9)
    # Tuck the return into the shade behind the left side of the drum.
    cast([(261,142,345,8),(245,160,325,12),(228,158,310,10),(224,145,300,7),
          (229,128,288,5),(235,121,277,4),(241,133,271,2),(246,137,270,.3)],
         (21,22,19),2.5)
    cast([(222,137,265,.2),(229,123,259,1.25),(235,119,257,1.4),
          (238,123,258,.3)],(69,68,55),2.4,8)
    # Scalloped bronze plates catch the outer edge of the moon.
    for i in range(7):
        u,v = 341+7*i-.36*i*i, 24+3*i+.56*i*i
        cast([(u-6,v+2,192,.1),(u-1,v,194,1.15),(u+3,v+4,196,.1)],rim,2,8)
    # Narrow exposed edges on the instep, jaw and returning tail.
    for x,y,d in [(306,4,129),(327,-19,159)]:
        cast([(x+4,27+y,d,.1),(x+8,39+y,d,.94),(x+14,43+y,d,1.15),
              (x+19,49+y,d,.1)],(110,111,96),1.9,8)
    cast([(226,133,249,.1),(234,123,248,1.4),(239,131,248,1.2),
          (243,135,247,.1)],(94,99,84),2.3,8)
    cast([(325,16,143,.1),(334,21,144,.91),(347,23,151,.2)],(117,117,105),1.6,8)
    glow(project(307,14,120),89,65,(25,30,31))


def houses():
    for sign, x, y, pitch in [(-1,102,204,47/102),(1,475,207,60/165)]:
        a = V((x,y,0))
        axis = V((sign,-pitch,0))
        end = a+axis*190
        wall = x+sign*30
        body = (wall+sign*101,286,0)
        box(body,202,167,116,(9,9,16))
        box((body[0],337,-60),208,12,11,(15,14,22),'stone')
        # Timber jambs and foundation along the inside face.
        for z in [-55,-20,20,55]:
            box((wall,266,z),9,118,7,(14,15,24))
        for height in [226,318]:
            box((wall,height,0),11,8,120,(17,17,26),'stone')
        box((body[0],311,-59),202,8,6,(15,15,22))
        for u in ([537,594] if sign>0 else [-67]):
            window((u,263,-60),RIGHT,16,37,(164,161,138))
            box((u,284,-64),27,2,6,(49,39,33))
            glow(V((u,283,-70)),53,27,(13,10,8))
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
            rod(a+axis*7+rail,end+rail,4,(17,16,22),gloss=.95)
        # A continuous timber backing closes the slots between rolls.
        inside = a+axis*4+DOWN*12
        quad(inside-AWAY*60+DOWN*20,inside+AWAY*60,
             inside+AWAY*60+axis*188,inside-AWAY*60+DOWN*20+axis*188,(12,11,17))
        # Roll tiles run downhill to the lane, with a returned lip and a
        # smaller concentric disc at the exposed end of each roll.
        for j in range(-4,5):
            o = a+DOWN*(5.2+max(0,-j)*4.7)+AWAY*(j*15)+axis*(.07*abs(j*15)+max(0,j)*1.4)
            if j in (-4,0,4):
                finial(o,-axis.normalized(),1.38 if j!=4 else 1.8)
            path = [o+axis*s+DOWN*b for s,b in [
                (191,0),(80,2.4),(28,2.1),(9,.9),(3,0),(1,-.8),(0,-1),(-.5,-1)]]
            sweep(path,[5,5,5,5,5,6.1,4.1,.1],(15,15,19),16,'slate',gloss=2.6)
            for t in (27,59,94,128,164):
                sweep([o+axis*(t+u)+DOWN*1.9 for u in [-2,0,3]],
                      [5,5.65,5],(15,15,19),12,'slate',gloss=2.1)
            lip = o-axis*.65
            sweep([lip+axis*t for t in [2,0,-.6,-1,-1.5]],
                  [6.3,7.1,5,3,.5],(40,39,43),12,'slate',gloss=2.6)
            # A raised ring of exposed clay on the end of the tile.
            cross = axis.cross(AWAY).normalized()
            ring = [lip-axis*1.4+4.8*(cross*sin(a)+AWAY*cos(a)) for a in np.linspace(0,tau,13)]
            sweep(ring,[.87]*13,(60,59,60),6,gloss=.9)
            if j%2==0:
                sweep([lip+V((0,-4.4,-3.7))+axis*t for t in (0,2,6,10)],
                      [.15,1.45,.7,.12],(46,46,54),7,gloss=1.45)
            c = o+DOWN*4
            d = c+AWAY*15-DOWN*(5.6 if j<0 else 0)
            quad(c,d,d+axis*190,c+axis*190,(11,10,16),'stone')
            if j%2 == 0:
                sweep([o+DOWN*10+axis*t for t in [2,3,5,28]],
                      [.5,5.5,5,5],(26,23,21),8,gloss=.9)
        for dy in [0,52]:
            rod(end+AWAY*74-DOWN*dy,end-AWAY*77-DOWN*dy,4,(25,26,33))
        for j in range(6):
            foot = end+AWAY*(74-j*30)
            box(foot-DOWN*26,6,52,6,(19,19,25))
        rod(end+AWAY*74+DOWN*9,end+AWAY*74-DOWN*57,6,(26,25,34),gloss=.7)
        box(end+AWAY*74-DOWN*57,16,4,16,(30,30,37))
        box(end+DOWN*20,13,44,127,(14,14,19))
        # Outer trunks close the image in the wide view.
        upright(end.x+sign*58,-65, [(-270,57),(120,46),(245,43),(440,58)],(11,12,18),12)


def benches():
    # Keep the full 30 px landing surface. Separate boards, staggered
    # grain and iron pegs catch light along the worn front edge.
    for x, k in [(87,1), (490,.52)]:
        for j in [-1,0,1]:
            z = j*9
            box((x,305,z),30,3.9,8.6,tint((28,19,17),k*(1+.18*j)))
            box((x,303.5,z-4.4),29,.8,.6,tint((58,40,29),k))
        for side in [-1,1]:
            u = x+side*10
            for z in [-9,9]:
                box((u,316,z),4.4,18,5,tint((22,15,16),k))
                box((u,322,z),5,3,6,(10,10,16))
                upright(u,z,[(302.9,.7),(303.2,1)],(16,15,18))
            box((u,308,0),6,2.5,25,tint((33,22,18),k))
        box((x,316,0),19,3,3,tint((17,13,15),k))


def paving():
    quad((18,325,-230),(554,325,-230),(554,325,102),(18,325,102),WHITE,'paving')
    # Shallow step, then the raised terrace. A lower return to the right
    # of the steps is flanked by two square finials and short stone lamps.
    box((287,326,94),489,16,84,(16,16,26),'stone')
    xs = [49,109,155,210,253,306,363,405,464,530]
    def pool(x,z):
        k = exp(-((x-245)/168)**2-((z-94)/82)**2)
        return (12+49*k,13+59*k,21+68*k)
    # Hand-cut blocks with a chipped, bevelled nosing. Recess the
    # backing courses so the cap casts a thin shadow between the stones.
    def coping(l,r,y,z,back,h,light):
        edge = [l+.12,l+1.2,(l+r)*.5,r-1.2,r-.12]
        wear = [rand(.3,.75),rand(.1,.4),0,rand(.1,.4),rand(.3,.75)]
        rows, colors = [], []
        for dy,d,k in [(0,back,.72),(0,31,1),(0,3,.86),(1,1,1.12),(3,0,.6),(h,0,.37)]:
            rows.append([(x,y+dy+w,z+d+w) for x,w in zip(edge,wear)])
            colors.append([tint(light(x,z+d),k*rand(.89,1.1)) for x in edge])
        grid(rows,colors,'stone',(1.7,1.9))
    for l,r in zip(xs,xs[1:]):
        coping(l,r,316+rand(-.45,.45),51+rand(-2,2),96,9,pool)
    box((287,323,58),489,9,5,(11,11,20),'stone')
    box((224,308,199),330,26,116,(14,15,28),'stone')
    def terrace(x,z):
        return tint((46,49,61),.72+.49*exp(-((x-218)/105)**2))
    for i in range(9):
        u = 49+i*37
        coping(u,u+37,288+rand(-.5,.5),135+rand(-1,1),46,8,terrace)
    box((408,307,155),124,21,35,(12,12,26),'stone')
    for x in [371,455]:
        for y,w,h in [(310,29,5),(294,25,28),(280,31,4),(276,25,4),(272,18,4),(269,11,3)]:
            box((x+rand(-.6,.6),y,140),w,h,w,tint((13,14,36),rand(.79,1.02)),'stone')
            box((x,y-h/2,140-w/2),w*.96,1.2,1.4,(33,35,53),'stone')
            if y in (280, 310):
                rod((x-w*.48,y-h/2,140-w/2),(x+w*.48,y-h/2,140-w/2),
                    1.25,(34,37,57),10,mat='slate',gloss=1.85)
        upright(x,140,[(264,1),(266,5),(269,7)],(38,40,59),12,mat='slate',gloss=.9)
        box((x+12.6,294,140),1,28,24,(27,28,51),'stone')
    for x in [344,475]:
        # Low plinth and contact shadow on the shallow step.
        upright(x,115,[(315,2),(315.2,11),(315.7,16)],(11,11,21),16)
        upright(x,115,[(273,1),(278,6),(279,11),(281,11),(283,6),(294,6),(296,9),
                (300,8),(302,4),(314,6),(315,11),(319,11)],(20,21,35),gloss=1.2)
        box((x,288,109),3,4,1,(51,54,60))
        upright(x,115,[(278,6),(279,10),(280,11)],(44,47,67),10,gloss=1.28)


def lanterns():
    pale, pink = (146,162,137),(146,85,137)
    for a,b,y,depth,pendants in [
            (125,270,212,342,[(192,223,pale),(211,225,pink)]),
            (344,485,227,365,[(401,237,pale),(418,241,pink)]),
            (335,390,215,548,[(376,232,(130,117,134))]),
            (150,283,208,580,[(226,221,pale),(237,223,pink)])]:
        points = [project(u,y+9*sin(pi*(u-a)/(b-a)),depth) for u in np.linspace(a,b,11)]
        sweep(points,[.31]*11,(24,25,32),4)
        for i,(u,v,color) in enumerate(pendants):
            c = project(u,v,depth)
            radius = 7.8 if i else 6.7
            rod(project(u,y+9*sin(pi*(u-a)/(b-a)),depth),c,.65,(25,24,32))
            upright(c.x,depth,[(c.y+dy,radius*k) for dy,k in
                [(-10,.54),(-8,.88),(-4,1),(4,1),(8,.88),(10,.54)]],color,10,mat='paper')
            for s in [-1,1]:
                rod(c+DOWN*s*9,c+DOWN*s*12,radius*.85,(48,42,48),8)
            for k in [-6,-3,0,3,6]:
                box(c-AWAY*radius+DOWN*k,10,1.1,1,tint(color,.54))
            if i==1:
                box(c-AWAY*(radius+1),2.4,8,1,tint(color,.26))
                box(c-AWAY*(radius+1),7,1.8,1,tint(color,.26))
            cast = (40,52,40) if not i else (59,23,56)
            if depth>500:
                cast = tint((65,49,81),.48)
            glow(c-AWAY*12,87,93,tint(cast,.57))
            glow(c-AWAY*13,37,43,tint(cast,.94))
            if depth<500:
                glow(project(u,v+8,84),78,76,tint(cast,.24))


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
                              (p.y+w,w),(p.y+5*w,w)],(12,13,22),10,mat='solid')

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
        for u,v in [(x-38,96),(x+32 if sign>0 else x+43,101),(x-sign*49,229)]:
            if sign > 0 and u == x-38:
                continue
            c = project(u,v,depth-112)
            window(c,RIGHT,13,31,(147,141,127),.29 if u<x else .1)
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
                if name in ('halo','paper'):
                    colors[i] = tint(colors[i], .83 if name == 'paper' else .64)
                else:
                    colors[i] = tuple(.68*v+b for v,b in zip(colors[i], (3,4,8)))
                vx,vy,vz = V(verts[i])-center
                scale = .78 if sign>0 else 1
                vy *= (.72 if sign>0 else .85) if vy<0 else 1
                verts[i] = center + V((scale*(vx+.155*sign*vy),vy-.155*sign*vx,vz*scale))
        if sign>0:
            a,b = project(556,156,102),project(678,110,102)
            for dy,w in [(0,8),(51,6),(57,2)]:
                rod(a-DOWN*dy,b-DOWN*dy,w,(15,15,22),10,gloss=.65)
            for j in range(8):
                base = a+(b-a)*j/7
                if j%4 == 0:
                    box(base-DOWN*32,14,74,14,(13,13,19))
                    box(base-DOWN*70,19,6,19,(19,18,24))
                else:
                    box(base-DOWN*26,7,52,8,(16,16,21))
        # The large blue-black trunks and their buttress roots.
        x = 108 if sign<0 else 492
        path = [project(x+sign*(y-132)*.15,y,83) for y in [-265,-62,91,184,239,266,295]]
        sweep(path,[34,29,26,28,32,39,47],(14,14,25) if sign<0 else (11,11,22),28,'solid',gloss=1.18)
        for i in [-1,1]:
            sweep([path[4],path[5]+RIGHT*i*34,path[6]+RIGHT*i*51],
                  [26,18,12],(16,17,30))
        # Layered sprays taper to individual leaves at the sky line.
        for branch in range(5):
            root = project(x, -72+branch*8, 73)
            tip_x = x+(branch-2)*58
            tip_y = -32+rand(-16,10)+(64 if sign>0 and branch>=3 else 14)
            if (sign>0 and branch==0) or (sign<0 and branch>=3):
                tip_y -= 52
            tip = project(tip_x,tip_y,74)
            sweep([root,root.lerp(tip,.64)+DOWN*15,tip],[11,6,1],(10,11,17),mat='solid')
            for j in range(18):
                center = tip+V((rand(-43,43),rand(-38,20),rand(-10,10)))
                for leaf in range(14):
                    t = rand(0,tau)
                    a = V((cos(t),sin(t),0))
                    b = V((-sin(t),cos(t),0))*rand(3,7)
                    start = center+a*rand(0,15)
                    a *= rand(9,18)
                    quad(start-a,start+b,start+a,start-b,tint((12,13,17),rand(.49,1.38)))
    # Smaller trees behind the lantern wires break up the silhouette
    # of the far roofs. One branch dips in front of the right tower.
    for u,v,depth,spread in [(176,183,372,28),(212,174,394,19),(415,163,449,36),
                              (448,182,361,27),(552,51,178,55),(44,46,224,41)]:
        # Keep the lower forks behind the clerestory and parapet.
        root = project(u+(26 if u>320 else -20),v+100,depth+145)
        for j in range(6):
            tip = project(u+spread*rand(-1,1),v+rand(-19,19),depth+rand(-4,4))
            sweep([root,root.lerp(tip,.56)+RIGHT*rand(-12,12),tip],[2.8,1.6,.5],
                  (9,10,14),mat='solid')
            for k in range(10):
                c = tip+V((rand(-22,22),rand(-17,17),rand(-7,7)))
                for leaf in range(7):
                    angle = rand(0,tau)
                    a = V((cos(angle),sin(angle),0))
                    b = V((-a.y,a.x,0))*rand(3,7)
                    hue = tint((13,15,18),rand(.51,1.44))
                    quad(c,c+a*7+b,c+a*rand(12,23),c+a*9-b,hue)
    # Low dark eaves frame the two lantern strings. Only a few dim
    # clerestory lights show through the mist above the right pair.
    for u,v,sign in [(135,202,1),(465,198,-1)]:
        start = project(u,v,493)
        end = project(u+54*sign,v-20,493)
        quad(start,end,end+DOWN*178,start+DOWN*178,(9,10,23))
        rod(start,end,5,(15,17,26))
        rod(end,end-DOWN*18,3,(12,15,26))
        for j in range(4):
            c = start.lerp(end,j/4)
            rod(c,c+DOWN*147,6,(16,17,28))
    for u in range(388,446,8):
        c = project(u,218,565)
        box(c,11,28,6,(13,15,23))
        for h in (-6,4):
            box(c-AWAY*4+DOWN*h,6,8,2,(28,27,31))
    for u in (416,422):
        c = project(u,217,467)
        box(c,8,21,3,(108,102,97),'paper')
        if u == 422:
            for dy in (-7,0,6):
                box(c-AWAY*3+DOWN*dy,5,3,2,(23,20,30))
        glow(c-AWAY*5,38,50,(30,27,35))
    # A low parapet behind the left pair of lights.
    a,b = project(116,248,438),project(259,234,438)
    quad(a,b,b+DOWN*100,a+DOWN*100,(21,21,40),'stone')
    rod(a,b,4,(24,25,40))
    for j in range(12):
        foot = a+(b-a)*j/12+AWAY*10
        rod(foot,foot-DOWN*58,4,(24,23,44))
    # A descending rail in front of the lamps catches the spill.
    a,b = project(128,248,303),project(226,238,303)
    quad(a,b,b+DOWN*43,a+DOWN*43,(13,14,27))
    rod(a,b,2.4,(26,27,43))
    for j in range(8):
        foot = a+(b-a)*j/8
        box(foot+DOWN*17,4,35,6,(14,15,29))
    glow(project(171,236,284),82,64,(11,12,24))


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
            rgb += np.maximum(0,1-rgb/62)*[2,2,3]
            # Exponential aerial perspective in world depth. The unlit
            # distant forms share the cloud bank's low-contrast slate.
            depth = np.asarray(verts)[:,2:3]
            fog = 1-np.exp(-np.maximum(depth-320,0)/355)
            rgb = rgb*(1-fog)+fog*[12,13,22]
        paint = np.clip(rgb/255,0,1)
        attr.data.foreach_set('color',np.column_stack([paint,np.ones(len(verts),'f')]).ravel())
        mesh.color_attributes.active_color = attr
        mesh.polygons.foreach_set('use_smooth', np.ones(len(faces), dtype=bool))
        mesh.update()
        bpy.context.collection.objects.link(bpy.data.objects.new(name,mesh))
        print(name,len(verts),'vertices,',len(faces),'triangles')
    bpy.ops.export_scene.gltf(filepath=str(OUT/'city_park.glb'),export_format='GLB',
        export_materials='NONE',export_vertex_color='ACTIVE',export_normals=True,
        export_animations=False,export_cameras=False,export_lights=False,export_yup=True)


textures()
background()
pagoda()
ornament()
houses()
benches()
paving()
lanterns()
export()
