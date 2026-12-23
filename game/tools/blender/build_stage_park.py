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
    save('wood', 122 + 14*noise(6, 9) + 12*noise(18, 114) + 9*noise(130, 240))
    save('stone', 126 + 15*noise(6, 7) + 15*noise(23, 19) + 14*noise(120, 110))
    y, x = np.mgrid[:size, :size] / size
    save('paper', 131 - 43*(2*x-1)**8 - 35*(2*y-1)**6 - 6*np.exp(-((x-.49)/.048)**2) + 3*noise(44, 7) + 4*noise(100, 120))

    size = 512
    y, x = np.mgrid[:size, :size] / size
    u, v = x*1100 - 230, y*710 - 235
    cloud = noise(11, 22) + .46*noise(21, 41) + .19*noise(67, 85)
    haze = np.clip((v-77+cloud*12)/109, 0, 1)
    bank = np.exp(-((v-7+cloud*12)/38)**2)
    sky = np.array([10, 12, 16]) + haze[..., None]*[14, 16, 30]
    sky += (bank*np.clip(.65+.38*cloud,0,1.6))[...,None]*[13,16,19]
    silver = np.exp(-((v-6+cloud*13)/33)**2-((u-378)/86)**2)
    sky += silver[...,None]*[10,13,16] + cloud[...,None]*2.45
    # A luminous cloud veil breaks up the lunar core behind the crest.
    moon = np.hypot(u-316, v-13)+cloud*2.8
    sky += np.exp(-(moon/28)**2)[..., None]*[141, 146, 136]
    sky += np.exp(-(moon/48)**2)[..., None]*[49, 60, 69]
    save('night', sky)

    # Flagstone courses with chipped corners, broken joints and varying
    # widths. Bake the grazing key into the relief for the painted ground.
    u, d = x*536+18, y*332-230
    a = u + noise(11,9)*6.3 + noise(58,51)*1.1 + noise(149,127)*.52
    b = d + noise(8,7)*11.2 + noise(47,38)*3.8 + noise(124,133)*.67
    row = np.clip(np.floor((b+249)/63).astype(int),0,7)
    local = (b+249)%63
    # Each joint is shared by both neighbours, including its slant.
    cuts = np.cumsum(noise_rng.uniform(28,69,(8,16)),axis=1)-96
    slopes = noise_rng.uniform(-.43,.43,cuts.shape)
    tone = np.zeros_like(a)
    edge = np.zeros_like(a)
    for i in range(cuts.shape[1]-1):
        left = cuts[row,i]+(local-34)*slopes[row,i]
        right = cuts[row,i+1]+(local-34)*slopes[row,i+1]
        dx = np.minimum(a-left, right-a)
        dy = np.minimum(local,63-local)*.86
        chip = noise_rng.uniform(5,21,8)[row]
        distance = np.minimum(np.minimum(dx,dy),(dx+dy-chip)*.73)
        tone = np.where(distance>edge,noise_rng.uniform(.54,1.23,8)[row],tone)
        edge = np.maximum(edge,distance)
    crown = np.clip((edge-.55)/2.5,0,1)
    grit = noise(28,31)*.43+noise(96,77)*.13+noise(290,210)*.05
    relief = crown*(1.42+grit*.58)
    ny,nx = np.gradient(relief)
    nz = 1/np.sqrt(1+nx*nx+ny*ny)
    roughness = np.clip(.44+grit*.16+.26*(1-crown),.29,.83)
    spec = np.clip((.93-.36*ny-.11*nx)*nz,0,1)**(13/roughness)
    # Narrow reflected pool under the moon, with falloff into the side
    # recesses. Lift the joints without saturating the slate.
    light = np.exp(-((u-284)/141)**2 - ((d-7)/100)**2)
    pool = np.exp(-((u-234)/68)**2 - ((d-14)/59)**2)
    shade = (.22+.69*tone+.09*grit)*(.32+.68*crown)
    lit = (shade+1.91*spec)*light
    rock = np.array([10.,10.,20.])+lit[...,None]*[27,29,35]+pool[...,None]*[9,11,11]
    rock += (shade-.45)[...,None]*[14,14,20]
    rock += (grit*light)[...,None]*[4,4,6]
    rock += (spec*pool)[...,None]*[12,14,15]
    rock += np.exp(-((u-399)/57)**2 - (d/74)**2)[...,None]*[3,3,5]
    # Contact shadows at the houses and beneath the step.
    for seat in (87,490):
        rock *= 1-.41*np.exp(-((u-seat)/29)**2-(d/27)**2)[...,None]
    rock *= 1-.35*np.exp(-((d-49)/12)**2)[...,None]
    save('paving',rock)
    return relief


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
                shine = .56 * max(0, -.88*normal.y-.46*normal.z)**5
                shine *= .65+.35*sin(center.x*.16+center.z*.2)
            if mat == 'bronze':
                shine = max(0, normal.dot(V((.78,-.58,-.23))))**18
                shine += .6*max(0, -.65*normal.y-.72*normal.z)**16
                diffuse += .22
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


def window(center, axis, w, h, color, shade=0, tower=False):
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
    if tower:
        glow(light, w*4.25*facing, h*2.1, tint((36,34,30), facing))
        glow(light+front, w*1.52*facing, h*1.19, tint((27,25,22), facing))
    else:
        glow(light,w*4.52*facing,h*2.34,tint((43,40,36),facing))
        glow(light+front,w*2.2*facing,h*1.48,tint((50,46,40),facing))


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
        front = DOWN.cross(axis)
        grid([[q+DOWN*t*h for q in [left,foot,right]] for t in (0,.23,.54,.86,1)],
             [[tint((25,25,30),v*k) for v in (.45,1.08,.45)] for k in (.29,.67,1,.74,.51)],'stone')
        if upper and j in (-2,-1,0):
            middle = j == -1
            c = foot + DOWN*h*.53 + front - axis*(j+1)*24
            window(c,axis,14 if middle else 10,36,
                   (146,138,119) if middle else (202,190,162),.08 if middle else .21,True)
            if middle:
                for side in [-1,1]:
                    for offset,w,d,col in [(14,2,5,(38,37,41)),(20,6,7,(21,21,27)),
                                            (23,2,9,(43,42,48))]:
                        box(c+axis*side*offset,w,64,d,col,'stone',axis)
                for y,width in [(-29,36),(-34,44),(24,39)]:
                    box(c+DOWN*y, width,3,6,(31,29,31),axis=axis)
                glow(c+front*21,45,60,(19,18,18))
        elif not upper and j in (-1,0):
            c = foot + DOWN*(h*.53-1.6) + front
            window(c+axis*(2 if j==-1 else -2),axis,22,35,(149,144,128),.48 if j == -1 else .08,True)
            # Reflected light on the inner reveals falls off before the
            # adjacent bay and leaves the fluted central post in shadow.
            for side in (-1,1):
                glow(c+axis*side*14+front*16,26,48,(25,24,23))
                glow(c+axis*side*16+front*25,34,54,(22,21,21))
            if j == -1:
                glow(V((cx,241,140)),35,64,(32,32,32))
            box(c+DOWN*22+front*2,33,2.6,5,(43,41,43),axis=axis)
        for dy, w, dep in [(2,6,10),(9,3,5),(h-3,5,10),(h-9,3,5)]:
            box(foot+DOWN*dy,(left-right).length+2,w,dep,(16,15,20),axis=axis)
        upright(left.x,left.z,[(top,10),(top+6,10),(top+9,9.4),(bottom-11,9.3),
            (bottom-9,9),(bottom-6,8),(bottom-4,10),(bottom,10)], (19,19,28),n=16,gloss=1.14)
        if not upper:
            upright(left.x,left.z,[(top+3,11),(top+5,13),(top+12,10),(top+15,11),(top+17,9)],
                    (29,29,42),12,gloss=1.6)
        for dx in [-5,0,5]:
            rod(left+V((dx,10,-8.4)),left+V((dx,h-12,-8.4)),1.55,(24,24,31),gloss=.72)
        if not upper:
            upright(left.x,left.z,[(bottom-14,10),(bottom-13,12),(bottom-11,11),
                    (bottom-6,12),(bottom-3,14),(bottom,14)],(25,25,32),12,gloss=1.1)
        if upper:
            balcony(point(a,radius+9,bottom-3),point(b,radius+9,bottom-3),33,6,(33,32,37))


def finial(tip, outward, size):
    # Model the cheek, upturned muzzle, paired horns and lower jaw
    # in the local ridge frame so the profile reads from either side.
    across = outward.cross(DOWN).normalized()
    def carve(profile,col):
        sweep([tip+size*(outward*u+DOWN*v+across*w) for u,v,w,r in profile],
              [size*r for u,v,w,r in profile],col,10,'slate',gloss=1.8)
    carve([(-11,1,0,3),(-5,-1,0,4),(0,-4,0,5),(5,-5,0,3),(8,-7,0,2)],(24,25,33))
    carve([(0,-2,0,3),(5,-1,0,1.6),(8,-3,0,.5)],(28,29,37))
    for side in [-1,1]:
        carve([(1,-6,side*2,2),(-3,-9,side*4,1.5),(-5,-14,side*5,.18)],(32,33,43))
        carve([(-5,-5,side*3,.1),(1,-7,side*4,1.2),(4,-6,side*3,.3)],(52,54,65))


def pagoda():
    cx, cz = 294, 276
    storey(cx,cz,114,202,289,0)
    storey(cx,cz,90,53,154,.5,True)
    upright(cx,cz,[(-5,1),(2,57),(15,84),(23,97),(28,100),(51,98),(56,99),(61,88),(62,1)],(15,17,25),40,gloss=1.55)
    upright(cx,cz,[(19,99),(21,103),(23,101),(25,99)],(42,44,55),40,gloss=1.3)
    upright(cx,cz,[(150,90),(155,93),(158,91),(163,86)],(19,20,29),32)
    upright(cx,cz,[(153,98),(154,101),(156,102),(157,98)],(28,28,37),40,gloss=1.3)
    upright(cx,cz,[(193,138),(199,130),(205,112),(209,106)],(12,12,17),32)
    upright(cx,cz,[(280,114),(283,120),(285,122),(289,124),(297,125)],(28,28,37),32)
    upright(cx,cz,[(286,124),(288,125),(289,124)],(40,40,48),32,gloss=.8)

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
            corner = (.5+.5*cos(t*8))**7
            f = (radius-80)/64
            r = radius+corner*8*f
            row.append((cx+r*sin(t),y-5*f*wave-4*f*corner+3*f,cz-r*cos(t)))
            light = (1+.22*sin(t*24)+.17*wave+.15*cos(t*5))*(1-.25*sin(t))
            shades.append(tint((25,27,39), k*light))
        rows.append(row)
        colors.append(shades)
    grid(rows,colors,'stone',(16,1))
    sweep(rows[6],[1.42]*len(rows[6]),(36,37,46),8,'slate',gloss=1.72)
    for i in range(24):
        a = tau*i/24
        tip = (.5+.5*cos(a*8))**7
        path = [(cx+(r+tip*8*(r-80)/64)*sin(a),y-(2+4*tip)*(r-80)/64,
                 cz-(r+tip*8*(r-80)/64)*cos(a)) for r,y,k in sections[:7]]
        path.append(V(path[-1])+V((4*sin(a),-tip*3,-4*cos(a))))
        if i % 12 == 0:
            path = [V(p)+DOWN*2.9 for p in path]
        sweep(path,[2.8,3.4,3.8,4.1,4.5,4.6,5.6,.8],(21,24,34),18,'slate',gloss=1.6)
        # The turned ridge is slightly brighter along its moonward edge.
        line = [V(p)+V((-1.5,-h,-.7)) for p,h in zip(path,(2,3,3.25,3.7,4,4.1,4.8))]
        sweep(line,[.1,.36,.81,.95,.7,.4,.1],(70,76,92),7,'slate',gloss=1.25)
        cap = path[-1]
        if i % 12 == 0:
            continue
        if tip>.32:
            finial(cap,V((sin(a),0,-cos(a))),1.12)
        sweep([cap+V((sin(a),0,-cos(a)))*s for s in [-2,0,1,2]],
              [4.8,5.3,3.9,.4],(22,23,29),12,'slate',gloss=2.4)


def ornament():
    # In the wide view the shoulder is silhouetted against the moon.
    # Catmull-Rom interpolation carries the taper through each bend.
    bronze, rim = (21,24,22), (46,48,40)

    # Compress the shoulders toward the cornice. Keep the swept
    # crown against the moon and the lower return behind the drum.
    def seat(u,v,d):
        t = max(0, min(1, (v+46)/45, (104-v)/46))
        return project(300+(u-300)*(1-.075*t), v+t*(7-.116*v), d)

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
    cast([(246,57,211,5),(268,48,207,14),(293,42,204,19),(317,44,210,22),
          (344,51,209,24),(361,64,216,23),(368,82,223,20),(365,104,239,17),
          (354,121,260,14),(338,132,280,10),(316,136,302,4)], (14,16,15),3.35,36)
    cast([(267,53,206,7),(281,37,205,19),(290,18,199,22),(299,0,197,19),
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
    # The eye sits below the brow, between the forked horns and the
    # arched bridge of the snout, clear of the far forelimb in profile.
    cast([(311,-19,150,2),(322,-15,144,5),(331,-7,142,4),
          (339,-3,142,5),(343,2,143,2)],bronze,2.9)
    cast([(315,-13,141,.5),(322,-11,138,1.9),(326,-7,141,.3)],(76,76,55),2,10)
    cast([(311,-23,147,.2),(318,-17,138,3),(328,-14,140,1.5),
          (332,-11,143,.3)],rim,2.2,10)
    for i in range(3):
        u = 331+4*i
        cast([(u,-4+i*2,142,1.35),(u+1,1+i*2,141,.1)],(72,69,52),1.5,8)
    # Overlapping breast plates turn under the shoulder. A dark seam
    # separates each plate from the raised, polished edge of the next.
    for i in range(8):
        y = -4+i*6
        x = 294-i*1.64
        w = 16-abs(i-3)*1.1
        plate = [(x-w,y-2,175,.3),(x-w*.51,y+1,168,2.8),
                 (x,y+2,164,3.5),(x+w*.58,y,166,3),(x+w,y-5,170,.4)]
        cast(plate,(20,23,21),1.75,12)
        cast([(u,v+1,d-r,r*.23) for u,v,d,r in plate],(32,34,29),1.5,8)
    # Short swept scales on the back and a serrated silhouette.
    for i in range(9):
        x,y = 267+i*2,26-i*5.5
        cast([(x+7,y+1,190,4),(x,y,188,3.2),(x-4,y+1,187,1.8),
              (x-5,y+4,186,.1)],(31,32,27),2.8,10)
    # Break up the edge of the reflection with a broader penumbra.
    cast([(331,26,171,.1),(344,27,173,3.1),(361,35,176,2.6),
          (378,54,181,1.95),(386,75,195,1.15),(388,91,213,.1)],(87,91,86),1.8,12)
    for u,v,w,k in [(346,35,19,23),(360,42,15,26),(371,54,12,24),
                    (379,66,9,23),(384,78,7,15)]:
        glow(project(u,v,162),w,w*1.45,(k,k,k))
    # Raised scutes follow the descending coil and narrow in shadow.
    for i in range(10):
        t = i/9
        x = 339+31*sin(2.07*t)
        y = 38+64*t
        d = 175+25*t*t
        k = (.75-.53*t)*(.7+.3*cos(i*2.4))
        cast([(x-9,y+5,d+3,.1),(x-5,y+3,d,1.3),(x+3,y,d-1,1.6),
              (x+9,y+2,d+2,1.1),(x+12,y+5,d+6,.1)],tint((30,35,31),k),2,12)
        cast([(x-3,y+2,d-3,.1),(x+3,y,d-4,.8),(x+9,y+1,d-2,.1)],
             (80,86,77) if i in (6,8) else tint((70,74,62),k),1.7,8)
    # A pair of swept whiskers and a thin lip of moonlight at the jaw.
    cast([(345,16,153,.4),(340,22,150,1.2),(328,20,149,1.5),
          (321,14,148,1.4),(320,6,148,.1)],(55,59,49),1.65,8)
    cast([(347,17,154,.7),(353,21,153,1),(355,26,154,.6),
          (351,28,156,.1)],rim,2,8)
    # A low forearm folds around the lip. Keep the talons close to
    # the knuckle and in shadow, leaving the highlight on the wrist.
    for x,y,d in [(303,0,151),(331,-19,178)]:
        cast([(x-7,-11+y,d+25,9),(x-1,4+y,d,9),(x+2,23+y,d-3,7.6),
              (x+5,38+y,d-7,7),(x+14,47+y,d-12,7),(x+21,51+y,d-14,5)],
             (24,28,24),3.15,24)
        for i in range(3):
            u = x+16+5*i
            v = y-abs(i-1)*2
            cast([(x+12,45+y,d-16,3),(u,49+v,d-20,3.7),
                  (u+3,54+v,d-22,2.3),(u+2,57+v,d-23,1.5)],(36,38,33),3.4,12)
            cast([(u+3,54+v,d-25,1.9),(u+4,58+v,d-27,1.25),
                  (u+2,62+v,d-27,.1)],(61,63,53),2.9,10)
        for i in range(8):
            u,v = x+.55*i,2+i*4.8+y
            cast([(u-7,v-2,d-10,.2),(u-4,v+1,d-14,1.45),
                  (u,v+2,d-16,2),(u+4,v,d-14,.1)],rim,2.6,10)
        cast([(x+6,1+y,d-11,1),(x+8,15+y,d-10,2.2),
              (x+9,30+y,d-12,1.7),(x+6,36+y,d-15,.1)],rim,2.65,10)
        cast([(x,29+y,d-18,.1),(x+5,42+y,d-19,1.7),
              (x+13,47+y,d-21,1.3),(x+19,52+y,d-21,.1)],(94,95,81),1.85,10)
    cast([(271,36,210,8),(258,48,201,6),(249,51,189,5),(245,60,184,1)],
         (29,29,24),2.7)
    for i in range(3):
        x = 243+4*i
        cast([(257,46,181,2),(x+3,50,175,3.1),(x+1,55,172,2),
              (x+2,60,171,.2)],(34,35,28),2.6,10)
    # A low coil in deep shade behind the railing. Leave a small
    # opening between the two arcs for the oblique view.
    cast([(263,143,346,10),(246,164,337,11),(225,161,314,9),(222,148,296,6),
          (228,132,282,5),(235,123,269,5),(241,131,263,4),(246,141,261,.5)],
         (16,17,15),2.1,22)
    cast([(226,136,262,.1),(232,124,259,1.3),(236,121,257,1.4),
          (240,128,258,.3)],(69,68,56),2.3,9)
    cast([(231,125,248,.2),(235,128,249,1.7),(241,139,251,.3)],
         (51,54,49),1.5,9)
    cast([(325,16,143,.1),(334,21,144,.91),(347,23,151,.2)],(81,83,71),1.6,8)
    glow(project(321,14,120),60,56,(21,26,23))
    glow(project(347,31,116),48,37,(37,41,40))
    glow(project(367,46,152),26,27,(22,23,22))
    glow(project(294,27,118),57,46,(27,29,25))
    glow(project(235,123,217),21,15,(27,25,21))
    for i in range(5):
        x,y = 231+i*1.7,119+i*3.2
        cast([(x-4,y+2,239,.1),(x,y,237,1.35),(x+5,y+2,239,.1)],
             (50,52,44),2.9,9)
    glow(project(316,48,106),24,19,(50,51,43))


def houses():
    for sign, x, y, pitch in [(-1,102,204,47/102),(1,475,207,60/165)]:
        a = V((x,y,0))
        axis = V((sign,-pitch,0))
        end = a+axis*190
        wall = x+sign*30
        body = (wall+sign*101,296,0)
        box(body,202,147,116,(9,9,16))
        box((body[0],337,-60),208,12,11,(15,14,22),'stone')
        # Timber jambs and foundation along the inside face.
        for z in [-55,-20,20,55]:
            box((wall,274,z),9,102,7,(14,15,24))
        for height in [231,318]:
            box((wall,height,0),11,8,120,(17,17,26),'stone')
        # Recessed masonry below the shoji sits in the eaves' shadow.
        box((body[0],314,-60),202,50,5,(9,9,15),'stone')
        box((body[0],290,-61),202,4,6,(14,13,18),'stone')
        for j in range(4):
            u = wall+sign*(8+j*52)
            box((u,304,-61),5,44,6,(10,10,16),'stone')
        for u in ([537,594] if sign>0 else [-67]):
            window((u-2,261,-60),RIGHT,16,37,(173,170,144))
            box((u-2,282,-64),27,2,6,(33,30,32))
            box((u-2,281,-67),23,.78,1,(65,67,73))
            glow(V((u,283,-70)),53,27,(13,10,8))
        if sign<0:
            box((26,280,-60),39,83,6,(16,15,21))
            box((26,280,-64),33,78,3,(10,11,16))
            box((26,237,-64),44,3,4,(25,24,30))
        # Fill the end gable under a single pitch.
        for z,offset in [(-57,31),(57,11)]:
            quad(a+axis*29+AWAY*z+DOWN*offset,end+AWAY*z+DOWN*offset,
                 (end.x,225,z),(wall,225,z),(13,12,17),'wood')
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
        # Broad, hollow rolls. Turn each exposed mouth towards the lane
        # and bevel the fired rim around its recessed central medallion.
        for j in range(-3,4):
            z = j*20
            o = a+DOWN*(10.1+max(0,-j)*5.6)+AWAY*z+axis*(.07*abs(z)+max(0,j)*1.6)
            if sign>0:
                o += (axis*7-DOWN*4)*max(0,1-abs(j)*.33)
            else:
                o += DOWN*max(0,j)*1.4
            # Laps and reflective strips share the curvature of the clay.
            def course(t):
                return o+axis*t+DOWN*(2.8-4*exp(-max(t,0)/8))
            path = [course(t) for t in (191,126,79,32,15,7,3,0)]
            sweep(path,[7.5,7.8,7.7,7.6,7.4,7.4,7.8,8.2],(17,17,21),20,'slate',gloss=1.66)
            for t in (26,58,93,128,164):
                sweep([course(t+u) for u in (-3,-1,0,2)],
                      [7.6,7.95,8,7.6],(14,14,18),16,'slate',gloss=1.5)
            # Broken silver arcs along the glazed shoulder of each roll.
            if j<=0:
                high = V((-pitch*sign,-1,0)).normalized()*6.1-AWAY*4.85
                for t in (1,26,58,93,128,164):
                    line = [course(t+u)+high for u in (0,3,12,22,30)]
                    sweep(line,[.12,1.1,.88,.72,.12],
                          tint((87,86,94),.84+.16*cos(t+j)),8,'slate',gloss=.8)
            lip = course(0)
            face = (-axis-AWAY*.65).normalized()
            sweep([lip+face*t for t in (-3,0,1,2,2.6,2,1.3,1.1)],
                  [7.3,8,8.6,8.3,7,6.2,5.9,.1],(32,31,34),24,'slate',gloss=1.9)
            sweep([lip+face*t for t in (1,2,4,5.2,5.5)],
                  [6,6.3,5.9,3.4,.1],(38,37,40),18,'slate',gloss=2.82)
            # A short arc of glaze on the upper shoulder of the end cap.
            top = (face.cross(DOWN)).normalized()
            up = face.cross(top)
            arc = [lip+face*3.5+(top*sin(t)+up*cos(t))*5.6
                   for t in (-1.15,-.75,-.4,0,.4,.75,1.15)]
            sweep(arc,[.15,.69,1.1,1.3,1.1,.69,.15],(69,67,70),7,'slate',gloss=1.34)
            if j in (-3,3):
                # Coiled ridge scroll with the return nested inside the lip.
                scroll = [lip+face*3+axis*u+DOWN*v for u,v in
                          [(19,-3),(11,-5),(4,-7),(-2,-10),(-6,-8),(-7,-4),(-4,-1),(0,-3),(-1,-6)]]
                sweep(scroll,[1,3,3.8,3.6,3.1,2.9,2.4,2,1],(30,29,32),14,'slate',gloss=2.1)
            c = o+DOWN*5
            d = c+AWAY*20-DOWN*(6 if j<0 else 0)
            quad(c,d,d+axis*190,c+axis*190,(10,10,14),'stone')
            sweep([o+DOWN*10+axis*t for t in (2,3,5,28)],
                  [.5,5.5,5,5],(18,16,18),8,gloss=.68)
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


def corner_stones():
    # The level top of each masonry plinth follows the one-way seat.
    for x in (87,490):
        box((x,315,4),29,20,20,(9,9,16),'stone')
        box((x,305,2),30,4,23,(13,13,22),'stone')


def paving(relief):
    # Sample the same stone relief used by the baked normals. Keep
    # the playing surface level at the mean height of the crowns.
    rows = []
    for j in range(65):
        row = []
        for i in range(113):
            h = relief[round(j*511/64),round(i*511/112)]
            row.append((18+536*i/112,325+.42*(1.4-h),332*j/64-230))
        rows.append(row)
    grid(rows,WHITE,'paving')
    # Continuous wet stone. Paint the moon pool across the whole span
    # so it stays continuous at grazing angles and falls into the riser.
    rows, colors = [], []
    variation = Random(731)
    for z in np.linspace(51,164,27):
        k = exp(-((z-91)/91)**2)
        row, shades = [], []
        for x in np.linspace(39,535,97):
            beam = exp(-((x-254)/158)**2)
            light = beam*k*(1+.048*sin(x*.17+z*.07)+variation.uniform(-.092,.092))
            row.append((x,316,z))
            shades.append((10+43*light,10+51*light,19+55*light))
        rows.append(row)
        colors.append(shades)
    grid(rows,colors)
    # The front face is in the shade of the lip.
    box((287,322,94),496,11,85,(10,11,20),'solid')
    glow(V((243,307,44)),190,24,(13,15,19))
    glow(V((335,311,43)),109,15,(12,15,18))
    # Hand-cut blocks with a chipped, bevelled nosing. Recess the
    # backing courses so the cap casts a thin shadow between the stones.
    def coping(l,r,y,z,back,h,light):
        count = 18
        edge = np.linspace(l,r,count)
        wear = [rand(-.22,.42)+rand(0,1.45)*(i%9==2) for i in range(count)]
        rows, colors = [], []
        for dy,d,k in [(0,back,.78),(0,26,1),(0,4,.94),(1,1,1.04),(3,0,.56),(h,0,.41)]:
            rows.append([(x,y+dy+w*min(1,6/(1+d)),z+d+w*1.55) for x,w in zip(edge,wear)])
            colors.append([tint(light(x,z+d),k*rand(.94,1.07)) for x in edge])
        grid(rows,colors,'stone',(.66,.85))
        rod(rows[2][0],rows[0][0],.75,(12,14,22),6)
    box((215,303,197),340,24,116,(14,15,27),'solid')
    box((215,299,195),340,4,116,(9,10,18),'solid')
    box((215,308,194),340,3,116,(19,20,31),'solid')
    box((320,304,134),32,6,14,(22,24,36),'stone')
    box((320,300,132),29,2,18,(31,33,45),'stone')
    def terrace(x,z):
        return tint((47,51,62),.75+.62*exp(-((x-218)/105)**2))
    for i in range(9):
        u = 49+i*37
        coping(u,u+37,288+rand(-.5,.5),135+rand(-1,1),46,8,terrace)
    box((408,311,155),124,15,35,(12,12,26),'stone')
    # Short run of low pavers between the tall gate posts.
    for x in [395,417,438]:
        box((x,312,139),21,7,28,(18,19,33),'stone')
        coping(x-10.6,x+10.6,306+rand(-1,1),124,30,7,
               lambda x,z: (39,42,57))
    for x in [371,455]:
        for y,w,h in [(310,29,5),(294,25,28),(280,31,4),(276,25,4),(272,18,4),(269,11,3)]:
            # Clipped corners and a sloping arris catch a small blue rim.
            profile = [(-.41,-.5),(.41,-.5),(.5,-.41),(.5,.41),(.41,.5),
                       (-.41,.5),(-.5,.41),(-.5,-.41),(-.41,-.5)]
            rows, colors = [], []
            for r,dy,k in [(0,0,1.16),(w-3,0,1.55),(w,1.5,1.07),(w,h,.77)]:
                rows.append([(x+dx*r,y-h/2+dy,140+dz*r) for dx,dz in profile])
                colors.append([tint((15,15,34),k*shade*rand(.87,1.07)*(1.65 if y<=280 else .9))
                               for shade in (1.16,1.12,1.45,.82,.65,.66,1,1.24,1.16)])
            grid(rows,colors,'stone',(1.6,.73))
            if y in (276,280,310):
                rod((x-w*.39,y-h/2,141-w/2),(x+w*.39,y-h/2,141-w/2),
                    .95,(38,42,58),10,mat='slate',gloss=2.4)
        upright(x,140,[(264,1),(266,5),(269,7)],(32,32,44),12,mat='slate',gloss=.9)
        box((x+12.6,294,140),1,28,24,(28,28,44),'stone')
    for x in [347,475]:
        # Low plinth and contact shadow on the shallow step.
        upright(x,115,[(315,2),(315.2,8),(315.7,10)],(18,20,32),16)
        upright(x,115,[(268,1),(274,5),(278,11),(280,11),(282,6),(292,6),(294,8),
                (296,7),(298,3),(309,4),(312,7),(317,8)],(20,21,35),gloss=1.2)
        box((x,288,109),3,4,1,(51,54,60))
        upright(x,115,[(274,5),(277,9),(279,12)],(56,61,78),10,mat='slate',gloss=2.4)


def lanterns():
    pale, pink = (163,183,156),(151,80,143)
    for a,b,y,depth,pendants in [
            (125,270,212,342,[(192,223,pale),(211,225,pink)]),
            (344,485,227,365,[(401,237,pale),(418,241,pink)]),
            (336,392,215,475,[(379,232,(152,98,165))]),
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
                ink = c-AWAY*(radius+2)
                for x,y,dx,dy in [(-4,-3,3,-4),(0,-6,0,5),(-4,1,4,0),
                                  (-1,1,-4,4),(2,1,4,4)]:
                    rod(ink+V((x,y,0)),ink+V((dx,dy,0)),.89,tint(color,.14))
            cast = (42,46,40) if not i else (55,22,53)
            if depth>500:
                cast = tint((65,49,81),.48)
            glow(c-AWAY*12,105,103,tint(cast,.46))
            glow(c-AWAY*13,44,51,tint(cast,1.08))
            if depth<500:
                glow(project(u,v+8,84),81,78,tint(cast,.23))

    # The near-right string casts pink light into the recessed side bay.
    glow(project(377,230,131),26,46,(24,9,30))
    glass = project(378,248,215)
    box(glass,5,6,3,(111,95,116),'paper')
    glow(glass-AWAY*4,18,15,(44,36,46))
    light = project(378,231,248)
    box(light,5,17,4,(87,62,98),'paper')
    glow(light-AWAY*6,24,32,(36,19,42))
    glow(project(225,230,133),25,43,(12,5,15))
    for u,color in [(357,(6,10,17)),(431,(16,4,15)),(183,(6,11,17))]:
        glow(project(u,282,72),62,25,color)


def background():
    quad(project(-230,-235,3460),project(870,-235,3460),project(870,475,3460),
         project(-230,475,3460), WHITE,'night')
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
        x = 85 if sign<0 else 501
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
        for u,v in [(x-38,88),(x+41 if sign>0 else x+43,96 if sign>0 else 88),
                    (x-65 if sign>0 else x+56,220)]:
            if sign > 0 and u == x-38:
                continue
            c = project(u,v,depth-112)
            window(c,RIGHT,21 if sign>0 and v<100 else 11,41 if v<100 else 32,
                   (146,142,123) if sign<0 else (181,173,152),.44 if u<x else .15)
        def rail(a):
            return center+V((106*sin(a),-36,-106*cos(a)))
        for j in range(-3,3):
            balcony(rail(j*.51),rail((j+1)*.51),27,4,(21,21,28))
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
                vy *= (.80 if sign>0 else .9) if vy<0 else 1
                lean = .19*sign
                verts[i] = center + V((scale*(vx+lean*vy),vy-lean*vx,vz*scale))
        if sign>0:
            a,b = project(556,156,210),project(678,110,210)
            for dy,w in [(0,8),(51,6),(57,2)]:
                rod(a-DOWN*dy,b-DOWN*dy,w,(15,15,22),10,gloss=.65)
            for j in range(8):
                base = a+(b-a)*j/7
                if j%4 == 0:
                    box(base-DOWN*32,14,74,14,(13,13,19))
                    box(base-DOWN*70,19,6,19,(19,18,24))
                else:
                    box(base-DOWN*26,7,52,8,(16,16,21))
        # Continuous trunks taper behind the eaves. A narrow cool rim
        # keeps the outer contour legible without streaking the bark.
        x = 100 if sign<0 else 490
        path = [project(x+sign*(y-132)*.166+1.6*sin(y*.036),y,83)
                for y in [-265,-62,15,56,91,137,184,221,239,268,299,321]]
        widths = [34,31,29,29,27,27,29,30,31,32,34,36]
        sweep(path,widths,(12,12,24) if sign<0 else (11,11,21),32,'solid',gloss=.36)
        edge = [p+V((sign*(r-1),0,-6)) for p,r in zip(path,widths)]
        sweep(edge,[.55,1,1.1,1.4,.7,1.9,2.5,1.1,1.4,2,1,.6],(21,23,35),7,'solid')
        # The smaller stems lean back under the eaves, leaving just
        # a narrow glimpse of the lower windows between their trunks.
        inner = 116 if sign < 0 else 463
        stem = [(inner+sign*27,324),(inner+sign*4,271),(inner,239),
                (inner+sign*5,211),(inner+sign*24,192)]
        sweep([project(u,v,62) for u,v in stem],[12,10,8,7,5],(12,13,23),16,'solid')
        # Layered sprays taper to individual leaves at the sky line.
        for branch in range(5):
            root = project(x, -72+branch*8, 230)
            tip_x = x+(branch-2)*58
            tip_y = -32+rand(-16,10)+(64 if sign>0 and branch>=3 else 14)
            if (sign>0 and branch==0) or (sign<0 and branch>=3):
                tip_y -= 52
            tip = project(tip_x,tip_y,230)
            sweep([root,root.lerp(tip,.64)+DOWN*15,tip],[11,6,1],(10,11,17),mat='solid')
            for j in range(18):
                layer = (j%4)*64
                center = tip+V((rand(-70,70),rand(-42,26),rand(-10,10)))
                center += (center-V((320,180,-FOCAL)))*(layer/(FOCAL+230))
                for leaf in range(14):
                    t = rand(0,tau)
                    a = V((cos(t),sin(t),0))
                    b = V((-sin(t),cos(t),0))*rand(3,7)
                    start = center+a*rand(0,15)
                    a *= rand(7,14)
                    hue = tint((13,14,20),rand(.44,.91)+layer*.0007)
                    grid([[start-a,start+b,start+a],[start-a,start-b-AWAY*4,start+a]],
                         [[hue,tint(hue,1.23),hue],[hue,tint(hue,.77),hue]])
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
                    hue = tint((14,15,19),rand(.48,1.24))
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
        box(c,9,22,3,(151,142,134),'paper')
        if u == 422:
            for dy in (-6,1,7):
                rod(c+V((-3,dy,-3)),c+V((3,dy-2,-3)),1.65,(21,17,27))
            box(c-AWAY*3,2.1,16,1,(22,19,23))
        glow(c-AWAY*5,43,53,(35,32,41))
    # A low parapet behind the left pair of lights.
    a,b = project(116,248,438),project(259,234,438)
    quad(a,b,b+DOWN*100,a+DOWN*100,(21,21,40),'stone')
    rod(a,b,4,(24,25,40))
    arch = []
    for j in range(23):
        foot = a+(b-a)*j/22-AWAY*13
        top = foot-DOWN*(44+19*sin(j*pi/22))
        rod(foot,top,3.6,(28,28,52))
        arch.append(top)
    sweep(arch,[5]*len(arch),(19,20,38))
    # A descending rail in front of the lamps catches the spill.
    a,b = project(128,248,303),project(226,238,303)
    quad(a,b,b+DOWN*43,a+DOWN*43,(13,14,27))
    rod(a,b,2.4,(26,27,43))
    for j in range(8):
        foot = a+(b-a)*j/8
        box(foot+DOWN*17,4,35,6,(14,15,29))
    glow(project(166,234,264),79,63,(17,15,37))
    # Narrow sill in front of the left string.
    a,b = project(181,239,297),project(214,236,297)
    quad(a,b,b+DOWN*16,a+DOWN*16,(14,13,24))
    for pt in (a,b):
        rod(pt,pt+DOWN*19,2.6,(12,11,21))
    rod(a,b,2.45,(9,8,14))
    rod(a+DOWN*6,b+DOWN*6,1.7,(19,18,26))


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


relief_map = textures()
background()
pagoda()
ornament()
houses()
corner_stones()
paving(relief_map)
lanterns()
export()
