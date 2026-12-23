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
    save('stone', 127 + 9*noise(6, 7) + 8*noise(23, 19) + 11*noise(120, 110))
    y, x = np.mgrid[:size, :size] / size
    # Smoky paper. Thin vertical supports and patches of soot near the rebate.
    border = (2*x-1)**8 + .79*(2*y-1)**6
    supports = sum(np.exp(-((x-u)/.024)**2) for u in (.18,.82))
    save('paper', 131 - (44+10*noise(9,12))*border - 19*supports
         + 3*noise(44,7) + 4*noise(100,120))
    grain = x + .014*noise(9,4) + .003*noise(38,12)
    grooves = np.maximum(0,np.sin(175*grain+1.3*noise(20,7)))**3
    save('bark', 133 + 9*noise(18,8) + 7*noise(73,55) - 24*grooves + 7*noise(133,134))

    size = 512
    y, x = np.mgrid[:size, :size] / size
    u, v = x*1100 - 230, y*710 - 235
    cloud = noise(11, 22) + .46*noise(21, 41) + .19*noise(67, 85)
    haze = np.clip((v-77+cloud*12)/109, 0, 1)
    bank = np.exp(-((v-7+cloud*12)/38)**2)
    shadow = np.exp(-((u-432)/98)**2-((v-87)/73)**2)
    sky = np.array([9, 11, 15]) + haze[..., None]*[16, 17, 34]
    sky -= shadow[..., None]*[3, 4, 6]
    sky += (bank*np.clip(.65+.38*cloud,0,1.6))[...,None]*[9,11,14]
    silver = np.exp(-((v-6+cloud*13)/33)**2-((u-378)/86)**2)
    sky += silver[...,None]*[10,13,16] + cloud[...,None]*2.45
    sky += np.exp(-((u-20)/86)**2-((v-46)/38)**2)[...,None]*[12,14,17]
    # A luminous cloud veil breaks up the lunar core behind the crest.
    moon = np.hypot(u-317, v-12)+cloud*1.7
    sky += np.exp(-(moon/32)**6)[..., None]*[177, 182, 158]
    sky += np.exp(-(moon/46)**2)[..., None]*[49, 56, 60]
    sky += np.exp(-((u-582)/98)**2-((v-49)/56)**2)[...,None]*[12,12,11]
    sky += np.exp(-((u-209)/76)**2-((v-20)/40)**2)[...,None]*[9,10,12]
    save('night', sky)

    # Hand-set beds in lane coordinates. Each joint leans between successive
    # rows. The front course has several small stones wedged between larger ones.
    u, d = x*536+18, y*332-230
    a = u + noise(13,9)*3.1 + noise(58,51)*.86 + noise(149,127)*.39
    b = d + noise(11,8)*8.2 + noise(47,38)*1.94 + noise(124,133)*.6
    beds = [
        (-275, -185, [0,64,106,160,207,251,299,365,402,480,522,589]),
        (-185, -126, [0,55,127,178,231,270,318,371,440,491,552,591]),
        (-126, -83, [0,68,121,175,211,248,293,322,365,398,445,490,556,592]),
        (-83, -49, [0,72,129,178,207,239,276,314,342,372,399,446,490,575]),
        (-49, -11, [0,65,112,157,182,216,244,281,319,365,392,427,469,531,585]),
        (-11, 48, [0,61,99,148,187,214,254,283,319,359,398,432,490,583]),
        (48, 138, [0,80,164,211,275,329,410,454,510,582])]
    # Split and skew the beds locally where the small shims meet the lane.
    b += 9*np.sin((a-164)*.076)*np.exp(-((d+35)/58)**2)
    edge = np.zeros_like(a)
    tone = np.zeros_like(a)
    for z0,z1,cuts in beds:
        band = (b>=z0)&(b<z1)
        local = b[band]-(z0+z1)*.5
        half_depth = (z1-z0)*.5
        joints = [cut + noise_rng.uniform(-.39,.39)*local for cut in cuts]
        for left,right in zip(joints,joints[1:]):
            dx = np.minimum(a[band]-left, right-a[band])
            dy = (half_depth-np.abs(local))*.85
            r = noise_rng.uniform(7,14)
            dist = np.maximum(r,np.minimum(dx,dy)) - np.hypot(
                np.maximum(0,r-dx),np.maximum(0,r-dy))
            tone[band] = np.where(dist>0,noise_rng.uniform(.73,1.24),tone[band])
            edge[band] = np.maximum(edge[band],dist)
    grit = noise(26,25)*.48+noise(96,77)*.15+noise(290,210)*.076
    crown = np.clip((edge-.23)/3.8,0,1)
    crown = 1-(1-crown)**2
    relief = crown*(1.8+grit*.37+.4*(tone-1))
    # Occlusion falls off more slowly than the bevel. Leave room for the
    # moving reflection, computed from the height in the alpha channel.
    shade = (.72+.28*tone+.085*grit)*(.395+.605*crown)
    light = np.exp(-((u-262)/144)**2 - ((d-1)/93)**2)
    pool = np.exp(-((u-231)/48)**2 - ((d-11)/30)**2)
    rock = np.array([4.,4.,9.])+shade[...,None]*[7,7,14]
    rock += (shade*light)[...,None]*[23,24,32]
    rock += (shade*pool)[...,None]*[19,22,20]
    rock += (shade*np.exp(-((u-370)/73)**2-((d+32)/72)**2))[...,None]*[6,6,11]
    # The broad stone shoulders reflect the sky either side of the hot spot.
    for x0,z0,w,h in [(188,-13,64,48),(343,7,57,38),(414,-71,41,47),(301,-109,60,25)]:
        beam = np.exp(-((u-x0)/w)**2-((d-z0)/h)**2)
        rock += (beam*shade)[...,None]*[8,8,10]
    for seat in (87,490):
        rock *= 1-.48*np.exp(-((u-seat)/34)**2-(d/34)**2)[...,None]
    rock *= 1-.34*np.exp(-((d-48)/12)**2)[...,None]
    rock *= 1-.17*np.exp(-((d-24)/14)**2-((u-244)/69)**2)[...,None]
    rock *= 1-.19*np.exp(-((d+115)/55)**2-((u-146)/64)**2)[...,None]
    # Soften the boundary where the paving runs under the side foundations.
    margin = np.clip(np.minimum(u-18,554-u)/60,0,1)
    rock = rock*margin[...,None] + (1-margin[...,None])*[8,8,15]
    rgba = np.dstack((rock,1+relief*108))
    Image.fromarray(np.clip(rgba,1,255).astype('uint8')).save(TEX/'paving.png')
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
            if mat == 'clay':
                # Broken highlights from the high sky on weathered clay.
                shoulder = max(0, -.78*normal.y-.56*normal.z+.27*abs(normal.x))
                shine = shoulder**24 * (.78+.22*sin(.07*center.x+center.z))
                diffuse = .89-.18*normal.y+.32*normal.z
            if mat == 'slate':
                # Diffuse moon reflection across each weathered roll.
                shine = .56 * max(0, -.88*normal.y-.46*normal.z)**5
                shine *= .65+.35*sin(center.x*.16+center.z*.2)
            if mat == 'bronze':
                shine = .44*max(0, normal.dot(V((.78,-.58,-.23))))**24
                diffuse = .94-.33*normal.y-.13*normal.x+.25*normal.z
            shades.append(tint(color, diffuse+gloss*shine))
        rows.append(row)
        paint.append(shades)
    # Rings advance clockwise about the tangent. Reverse to export
    # outward normals for the view-dependent sky reflections.
    if mat in ('bronze','slate'):
        rows.reverse()
        paint.reverse()
    grid(rows, paint, 'stone' if mat == 'clay' else mat)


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
        box(c+front*2.2+axis*i*(w/2+.22), .78, h+2, .5, (31,29,29) if tower else (60,55,48), axis=axis)
    a = c-axis*w*.5-DOWN*h*.5+front*.28
    if shade:
        quad(a,a+axis*w,a+axis*w+DOWN*h*shade,a+DOWN*h*shade,(53,50,54),'wood')
    quad(a+DOWN*h*shade,a+axis*w+DOWN*h*shade,a+axis*w+DOWN*h,a+DOWN*h,color,'paper')
    # Glazing catches more light along the edges facing the paper.
    for side in [-1,1]:
        box(c+front*2.6+axis*side*(w/2+.7),.74,h,1,(45,40,38) if tower else (70,62,53),axis=axis)
    light = c+front*8+DOWN*h*shade*.45
    facing = max(.22, abs(axis.x))
    if tower and facing < .8:
        facing *= .61
    if tower:
        glow(light, w*3.85*facing, h*2, tint((30,29,26), facing))
        glow(light+front, w*1.62*facing, h*1.29, tint((35,33,29), facing))
    else:
        glow(light,w*4.8*facing,h*2.25,tint((39,36,33),facing))
        glow(light+front,w*2.43*facing,h*1.34,tint((58,53,45),facing))


def balcony(a, b, h, count, base=(15,15,21)):
    line = b-a
    for dy, radius in [(0,2.8),(h,2.1),(h-5,1.12)]:
        rod(a-DOWN*dy,b-DOWN*dy,radius,base,gloss=.85)
    for j in range(count+1):
        foot = a+line*j/count
        heavy = j in (0,count)
        rod(foot, foot-DOWN*(h+3*heavy), 3.25 if heavy else (2.55 if h>30 else 1.65),base,gloss=.75)
        if h > 30:
            upright(foot.x,foot.z,[(foot.y-d,w) for d,w in [(6,2.6),(11,3.45),(16,2.9),(21,2.35)]],
                    (22,21,25),gloss=.75)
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
             [[tint((25,25,30),v*k) for v in (.45,1.08,.45)] for k in (.26,.67,1,.74,.51)],'stone')
        if upper and j in (-2,-1,0):
            middle = j == -1
            c = foot + DOWN*h*.53 + front - axis*(j+1)*(30.1 if j==0 else 26.75) - DOWN*(1 if middle else 2)
            window(c if middle else c+front*2,axis,13.4 if middle else 13.5,36,
                   (134,129,112) if middle else (194,187,168),.03 if middle else (.12 if j<0 else .55),True)
            if middle:
                for side in [-1,1]:
                    for offset,w,d,col in [(14,2,5,(23,23,26)),(20,6,7,(10,11,16)),
                                            (23,2,9,(31,32,37))]:
                        box(c+axis*side*offset,w,64,d,col,'stone',axis)
                for y,width in [(-29,36),(-34,44),(24,39)]:
                    box(c+DOWN*y,width,3,6,(20,19,22),axis=axis)
                # Dentil course in shade under the lip of the bronze seat.
                for i in range(-4,5):
                    box(c+axis*7.4*i+front*6-DOWN*42,5,3,7,(22,21,26),axis=axis)
                    box(c+axis*7.4*i+front*9-DOWN*41,5,1,2,(45,44,47),axis=axis)
                for side in [-1,1]:
                    pilaster = c+axis*side*27+front*5
                    for y in [4,10,14]:
                        box(pilaster+DOWN*y,9,2,9,(32,32,39),axis=axis)
                glow(c+front*21,58,69,(28,27,25))
                glow(c+front*30+DOWN*12,78,49,(20,20,19))
        elif not upper and j in (-1,0):
            c = foot + DOWN*(h*.53-1.93) + front
            c += axis*(5.65 if j==-1 else -1.28)
            window(c,axis,21.5,35,(132,127,115) if j==-1 else (149,146,131),
                   .452 if j==-1 else .056,True)
            # Paint the warm return on the bevels, leaving the post in shadow.
            for side in (-1,1):
                box(c+axis*side*15+front*2,2.4,45,3,(39,36,35),'stone',axis)
                glow(c+axis*side*12+front*10,26,46,(18,17,16))
            glow(c+front*20+axis*(10 if j==-1 else -10),66,65,(29,28,25))
            glow(c+front*16+DOWN*22,51,16,(19,18,16))
            box(c+DOWN*22+front*2,33,2.6,5,(43,41,43),axis=axis)
        for dy, w, dep in [(2,6,10),(9,3,5),(h-3,5,10),(h-9,3,5)]:
            box(foot+DOWN*dy,(left-right).length+2,w,dep,(16,15,20),axis=axis)
        # Recess the narrow post between the two illuminated bays.
        column = .58 if upper else (.73 if j==0 else .79)

        def post(profile, color, n=12, gloss=1.1):
            upright(left.x,left.z,[(y,r*column) for y,r in profile],
                    color,n,gloss=gloss)

        post([(top,10),(top+6,10),(top+9,9.4),(bottom-11,9.3),
            (bottom-9,9),(bottom-6,8),(bottom-4,10),(bottom,10)], (19,19,28) if upper else (23,24,35),n=18,gloss=1.54)
        if not upper:
            if j == 0:
                glow(left+DOWN*43-AWAY*18,47,75,(14,14,17))
            post([(bottom-9,11),(bottom-7,13),(bottom-5,11)],(47,46,53),12,gloss=1.21)
            post([(top+12,11),(top+13,12),(top+14,11)],(41,43,56),12)
            post([(top+6,9),(top+9,11),(top+12,11),(top+14,9)],
                    (32,33,45),18,gloss=1.18)
            post([(bottom-14,10),(bottom-13,12),(bottom-11,11),
                    (bottom-6,12),(bottom-3,14),(bottom,14)],(34,34,41),12,gloss=1.1)
        if upper:
            balcony(point(a,radius+9,bottom-3),point(b,radius+9,bottom-3),32,5,(19,19,25))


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
    cx, cz = 293, 276
    storey(cx,cz,114,202,289,0)
    storey(cx,cz,90,53,154,.5,True)
    upright(cx,cz,[(-5,1),(2,57),(15,84),(23,97),(28,100),(51,98),(56,99),(61,88),(62,1)],(11,13,18),40,mat='solid',gloss=1.08)
    upright(cx,cz,[(19,99),(21,103),(23,101),(25,99)],(25,27,41),40,mat='solid',gloss=1.45)
    upright(cx,cz,[(150,90),(155,93),(158,91),(163,86)],(19,20,29),32)
    upright(cx,cz,[(151,99),(152,101),(154,102),(156,98)],(34,34,45),40,gloss=1.37)
    upright(cx,cz,[(151,100),(153,102),(154,99)],(47,45,52),40,gloss=1.1)
    upright(cx,cz,[(193,138),(199,130),(205,112),(209,106)],(10,11,16),32)
    upright(cx,cz,[(280,114),(283,120),(285,122),(289,124),(297,125)],(28,28,37),32)
    upright(cx,cz,[(286,124),(288,125),(289,124)],(40,40,48),32,gloss=.8)

    # Scalloped eave, swept out along curved tile courses. Each low point
    # joins two raised half-round tiles. Projecting corner caps turn up.
    rows, colors = [], []
    sections = [(80,158,.36),(88,165,.62),(94,174,.81),(106,183,.94),
                (121,190,.91),(136,193,.96),(140,193,1.3),(140,196,.59),(137,200,.31)]
    for radius,y,k in sections:
        row, shades = [], []
        for i in range(193):
            t = tau*i/192
            wave = (.5+.5*cos(t*24))
            corner = (.5+.5*cos(t*8))**7
            f = (radius-80)/64
            r = radius+corner*5*f
            row.append((cx+r*sin(t),y-5*f*wave-4*f*corner+3*f,cz-r*cos(t)))
            light = (1+.22*sin(t*24)+.17*wave+.15*cos(t*5))*(1-.25*sin(t))
            shades.append(tint((27,31,48), k*light))
        rows.append(row)
        colors.append(shades)
    grid(rows,colors,'valleys',(16,1))
    sweep(rows[6],[1.32]*len(rows[6]),(54,54,66),8,'slate',gloss=1.72)
    # Narrow glazed ribs rise out of the troughs between the broad
    # ridge caps. They follow the same pitch and scallop as the deck.
    for i in range(24):
        for offset in (-.33,.33):
            a = tau*(i+offset)/24
            rib = []
            for r,y,_ in sections[:7]:
                rise = (r-80)/64
                corner = (.5+.5*cos(a*8))**7
                radius = r+corner*5*rise
                height = y+rise*(.5-2.5*cos(a*24)-4*corner)
                rib.append(V((cx+radius*sin(a),height,cz-radius*cos(a))))
            sweep(rib,[.44,.86,1.16,1.35,1.46,1.55,.91],(16,18,32),8,'slate',gloss=1.11)
        a = tau*i/24
        tip = (.5+.5*cos(a*8))**7
        path = [(cx+(r+tip*5*(r-80)/64)*sin(a),y-(2+4*tip)*(r-80)/64,
                 cz-(r+tip*5*(r-80)/64)*cos(a)) for r,y,k in sections[:7]]
        path.append(V(path[-1])+V((4*sin(a),-tip*3,-4*cos(a))))
        if i % 12 == 0:
            path = [V(p)+DOWN*3.9 for p in path]
        sweep(path,[1.8,2.2,2.5,2.8,3.1,3.4,4.5,.6],(21,24,37),16,'slate',gloss=1.21)
        # The turned ridge is slightly brighter along its moonward edge.
        line = [V(p)+V((-.85,-.74*h,-.7)) for p,h in zip(path,(2,3,3.25,3.7,4,4.1,4.8))]
        sweep(line,[.1,.41,.65,.7,.63,.44,.1],tint((86,91,104),.73-.25*sin(7*a+.65)),8,'slate',gloss=.82)
        cap = path[-1]
        if i % 12 == 0:
            continue
        if i in (2,22,5,19,8,16):
            # The paired front beasts project below the scallop, unlike
            # the swept-up side horns on the ends of the roof.
            front = i in (2,22)
            seat = V(cap) + (V((-8,6,-1)) if front else V((0,2,0)))
            finial(seat,V((sin(a),0,-cos(a))),1.38 if front else 1.48)
        sweep([cap+V((sin(a),0,-cos(a)))*s for s in [-2,0,1,2]],
              [3.6,4.2,3.4,.4],(22,23,29),12,'slate',gloss=2.4)


def ornament():
    # In the wide view the shoulder is silhouetted against the moon.
    # Catmull-Rom interpolation carries the taper through each bend.
    bronze, rim = (17,22,21), (37,42,38)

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

    # Low haunch, continuous arched back, lower jaw and swept crest.
    cast([(259,57,211,2),(272,49,207,10),(293,43,204,18),(317,41,210,21),
          (343,57,209,20.5),(357,68,216,21.5),(369,89,227,20),(364,105,245,16),
          (352,118,269,14),(338,132,280,10),(316,136,302,4)], (18,20,21),1.5,64)
    cast([(267,53,206,6),(280,37,201,18),(290,18,191,21),(300,0,190,19),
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
    # A continuous breast rolls under the near shoulder. Two shallow
    # folds follow its length, disappearing into the dark haunch.
    cast([(270,45,192,5),(279,34,179,11),(288,15,177,13),
          (297,-4,179,12),(302,-16,182,4)],(23,25,20),1.9,32)
    cast([(277,41,168,.2),(284,27,163,1.6),(290,14,160,1.2),
          (295,2,165,.2)],(46,47,38),1.6,12)
    cast([(255,49,181,.1),(262,40,175,1.2),(272,25,170,2.5),
          (284,12,166,1.3),(292,-3,164,.1)],(31,34,27),1.5,12)
    for i in range(6):
        u,v = 263+3*i,33-5*i
        cast([(u,v,163,.1),(u+8,v+4,159,1.4),(u+18,v+5,158,.12)],
             (36,36,29),1.7,10)
    # Short swept scales on the back and a serrated silhouette.
    for i in range(9):
        x,y = 267+i*2,26-i*5.5
        cast([(x+7,y+1,190,4),(x,y,188,3.2),(x-4,y+1,187,1.8),
              (x-5,y+4,186,.1)],(24,26,22),1.9,10)
    # Thin reflecting lips on the dark return, seen against the shadow
    # below the continuous outer silhouette of the coil.
    for i in range(3):
        u,v = 366+.4*i,78+6.3*i
        cast([(u-5,v+3,184,.1),(u-2,v-1,182,1.95),(u+3,v,181,1.1),
              (u+7,v+1.4,182,.03)],(9,12,12),1,10)
        cast([(u-4,v-.9,178,.04),(u,v,177,.55),(u+6,v+1.6,178,.06)],
             tint((162,170,151),(.12,.45,1.18)[i]),1.1,8)
    # A pair of swept whiskers and a thin lip of moonlight at the jaw.
    cast([(345,16,153,.4),(340,22,150,1.2),(328,20,149,1.5),
          (321,14,148,1.4),(320,6,148,.1)],(55,59,49),1.65,8)
    cast([(347,17,154,.7),(353,21,153,1),(355,26,154,.6),
          (351,28,156,.1)],rim,2,8)
    # A low forearm folds around the lip. Keep the talons close to
    # the knuckle and in shadow, leaving the highlight on the wrist.
    for x,y,d in [(309,-1,151),(339,-22,178)]:
        cast([(x-7,-11+y,d+25,9),(x-1,4+y,d,9),(x+2,23+y,d-3,7.6),
              (x+5,38+y,d-7,7),(x+14,47+y,d-12,6.4),(x+21,51+y,d-14,4.8)],
             (22,26,21),2.7,28)
        for i in range(3):
            u = x+17+3.9*i
            v = y-abs(i-1)*2
            cast([(x+12,45+y,d-16,2.65),(u,49+v,d-20,2.1),
                  (u+3,54+v,d-22,2.3),(u+2,57+v,d-23,1.5)],(27,30,25),2.65,12)
            cast([(u+3,54+v,d-25,1.25),(u+4,58+v,d-27,.86),
                  (u+2,61+v,d-27,.1)],(78,81,73),2.25,10)
        # Subtle tendon on the inside of the wrist.
        cast([(x-6,2+y,d-7,.1),(x-5,15+y,d-9,1.25),
              (x-3,28+y,d-11,.9),(x+1,37+y,d-12,.1)],(44,47,37),1.7,10)
        cast([(x+6,1+y,d-11,1),(x+8,15+y,d-10,2.2),
              (x+9,30+y,d-12,1.7),(x+6,36+y,d-15,.1)],rim,2.65,10)
        cast([(x,29+y,d-18,.1),(x+5,42+y,d-19,1.38),
              (x+13,47+y,d-21,1.3),(x+19,52+y,d-21,.1)],(85,91,79),1.85,10)
        for i in range(10):
            u,v = x-9+.62*i,1+3.75*i+y
            cast([(u-4,v+1,d-14,.12),(u-1,v-1,d-15,1.1),(u+3,v-2,d-15,.14)],
                 (119,123,104),2.1,9)
        for j in range(2):
            cast([(x+14+j*4,y+42,d-23,.05),(x+19+j*4,y+47,d-24,1.03),
                  (x+24+j*4,y+54,d-24,.46)],(188,196,178),1.6,9)
    # Far paw hooks back under the haunch, with the outer thumb
    # visible in profile and the other claws curled into the lip.
    cast([(277,30,209,8),(268,39,202,7),(260,47,192,4),
          (253,49,181,3.1),(247,53,179,1.4),(246,58,179,.12)],bronze,2.5)
    for i in range(3):
        u = 243+3.6*i
        cast([(259,47,182,1.6),(u+2,49+i,175,2.1),(u,53+i,172,1.7),
              (u-.4,57+i,173,.2)],(33,36,30),2.4,12)
        cast([(u+4,48+i,169,.12),(u+1,50+i,168,.78),(u-.4,54+i,169,.1)],
             (93,97,86),1.8,8)
    cast([(257,45,166,.1),(260,50,165,1),(261,55,164,1.5),
          (258,58,163,.2)],(104,111,101),1.6,12)
    # A low coil in deep shade behind the railing. Leave a small
    # opening between the two arcs for the oblique view.
    cast([(263,143,346,10),(246,164,337,11),(225,161,314,9),(222,148,296,6),
          (228,132,282,5),(235,123,269,5),(239,131,263,4),(242,141,261,.5)],
         (16,17,15),2.1,22)
    cast([(226,136,262,.1),(232,124,259,1.3),(236,121,257,1.4),
          (240,128,258,.3)],(69,68,56),2.3,9)
    cast([(231,125,220,.2),(235,131,220,.9),(239,140,220,.15)],
         (146,150,137),1.5,9)
    cast([(325,16,143,.1),(334,21,144,1.32),(347,23,151,.2)],(81,83,71),1.6,8)
    glow(project(321,14,120),57,52,(20,24,21))
    glow(project(338,31,116),25,17,(60,63,55))
    glow(project(359,49,152),37,32,(16,18,19))
    glow(project(282,23,118),88,63,(22,22,24))
    glow(project(235,123,217),21,15,(27,25,21))
    for i in range(5):
        x,y = 231+i*1.7,119+i*3.2
        cast([(x-4,y+2,239,.1),(x,y,237,1.35),(x+5,y+2,239,.1)],
             (72,76,66),2.9,9)
    glow(project(311,46,106),11,9,(114,116,91))
    glow(project(326,50,104),28,15,(25,26,23))
    glow(project(299,55,112),62,13,(12,12,13))
    glow(project(351,18,107),41,42,(27,32,36))
    glow(project(303,36,108),51,46,(31,30,25))
    glow(project(296,6,114),37,48,(24,25,21))
    glow(project(371,61,183),40,46,(18,18,18))
    glow(project(350,41,146),49,38,(22,22,20))


def houses():
    for sign, x, y, pitch in [(-1,102,204,47/102),(1,475,207,60/165)]:
        a = V((x,y,0))
        axis = V((sign,-pitch,0))
        end = a+axis*190
        wall = x+sign*30
        body = (wall+sign*101,296,0)
        box(body,202,147,116,(11,11,17))
        box((wall,275,0),6,92,111,(18,19,29))
        box((body[0],337,-60),208,12,11,(15,14,22),'stone')
        # Timber jambs and foundation along the inside face.
        for z in [-55,-20,20,55]:
            box((wall,274,z),9,102,8,(12,13,22))
        for height in [231,318]:
            box((wall,height,0),11,8,120,(17,17,26),'stone')
        # Recessed masonry below the shoji sits in the eaves' shadow.
        box((body[0],314,-60),202,50,5,(9,9,15),'stone')
        box((body[0],290,-61),202,4,6,(14,13,18),'stone')
        box((body[0],306,-64),203,5,8,(10,10,16),'stone')
        for u in ([537,594] if sign>0 else [-67]):
            window((u-1.65,261.14,-60),RIGHT,16.2,36.75,(172,170,146))
            box((u-2,282,-64),27,2,6,(25,23,27))
            box((u-2,281,-67),23,.78,1,(39,39,42))
            glow(V((u,283,-70)),53,27,(8,7,6))
        if sign<0:
            box((26,280,-60),39,83,6,(16,15,21))
            box((26,280,-64),33,78,3,(10,11,16))
            box((26,237,-64),44,3,4,(14,14,19))
        # Fill the end gable under a single pitch.
        lift = 9 if sign > 0 else 3
        for z,offset in [(-57,31-lift),(57,11)]:
            quad(a+axis*29+AWAY*z+DOWN*offset,end+AWAY*z+DOWN*offset,
                 (end.x,225,z),(wall,225,z),(13,12,17),'wood')
        for z in [-60,-27,26,57]:
            beam = AWAY*z + DOWN*(16+max(0,-z)*(.37-lift/60))
            rod(a+axis*(12+max(0,-z)*.38)+beam,end+beam,6,(14,14,18))
        rod(a+axis*32+DOWN*(46-lift)-AWAY*56,a+axis*9+DOWN*19+AWAY*56,4.5,(12,11,15))
        for z in [-60,60]:
            rail = AWAY*z+DOWN*(10+max(0,-z)*(.37-lift/60))
            rod(a+axis*(33 if z<0 else 7)+rail,end+rail,4,(17,16,22),gloss=.95)
        # A continuous timber backing closes the slots between rolls.
        inside = a+axis*4+DOWN*12
        quad(inside+axis*24-AWAY*60+DOWN*(31-lift),inside+AWAY*60,
             inside+AWAY*60+axis*188,inside-AWAY*60+DOWN*(20-lift)+axis*188,(12,11,17))
        # Broad, hollow rolls. Turn each exposed mouth towards the lane
        # and bevel the fired rim around its recessed central medallion.
        for j in range(-3,4):
            z = j*20
            o = a+DOWN*(10.1+max(0,-j)*(5.6-lift/3))+AWAY*z+axis*(.07*abs(z)+max(0,j)*1.6)
            if sign>0:
                o += axis*2-DOWN*max(0,3-abs(j))
            else:
                o += DOWN*max(0,j)*1.4
            setback = max(0, 1-j)**2*1.38
            o += axis*setback + DOWN*(setback*pitch*.84 + max(0,-j)*.45)
            # Use diffuse stone grain on the fired clay. The exposed
            # ends retain small polished patches around the medallion.
            def course(t):
                return o+axis*t+DOWN*(2.8-4*exp(-max(t,0)/8))
            path = [course(t)+DOWN*(.6*cos(.1*t+j)+.42*sin(t*.24+j*4))
                    for t in (191,166,126,101,79,52,32,15,7,3,0)]
            sheen = (1.1,3.7,4.4,3.25,1.45,.85,.72)[j+3]
            sweep(path,[7.5,7.3,7.9,7.8,7.7,7.45,7.6,7.4,7.4,7.8,8.2],(11,11,14),18,'clay',gloss=sheen*1.14)
            for i,t in enumerate((26,58,93,128,164)):
                t += 4.3*sin(j*6.9+i)
                sweep([course(t+u) for u in (-3,-1,0,2)],
                      [7.4,7.78,8.23,7.73],(11,11,16),14,'clay',gloss=sheen*.84)
            lip = course(0)
            face = (-axis-AWAY*.65).normalized()
            # A flat fired ring around a concave, dark socket. Retain a
            # small broken glaze reflection on the side facing the moon.
            sweep([lip+face*t for t in (-3,0,1,1.65,1.85,1.21,-.21,-.37)],
                  [7,8.4,8.6,8.3,6.4,5.3,4.8,.1],(17,16,20),16,'slate',gloss=.94)
            cap = tint((38,36,35),.68 if j in (-3,1) else .88)
            sweep([lip+face*t for t in (-.6,.5,1.45,1.75,1.56)],
                  [5,5.5,5.3,4,.1],cap,14,'clay',gloss=1.2)
            top = (face.cross(DOWN)).normalized()
            up = face.cross(top)
            arc = [lip+face*2+(top*sin(t)+up*cos(t))*6.4
                   for t in (-1.15,-.75,-.4,0,.4,.75,1.15)]
            sweep(arc,[.15,.69,1.1,1.5,1.1,.69,.15],tint(cap,2.52),7,'slate',gloss=1.25)
            if j in (-3,3):
                # Scroll, lower jaw and turned horn on either side of the rake.
                def bracket(path, radii, col):
                    sweep([lip+face*4+RIGHT*sign*u+DOWN*v-AWAY*d for u,v,d in path],
                          radii,col,12,'slate',gloss=1.21)
                bracket([(20,-4,-1),(12,-3,1),(4,-6,2),(-5,-8,3),(-13,-11,3),
                         (-18,-14,4),(-21,-11,4),(-20,-6,4),(-16,-7,4)],
                        [2,3,4.3,5.1,5.5,3.9,2.5,2,1],(19,18,21))
                bracket([(-10,-9,1),(-14,-14,1),(-17,-18,3),(-19,-21,4)],
                        [3,2.6,1.6,.3],(11,12,16))
                bracket([(-15,-6,6),(-9,1,6),(-2,5,6),(4,3,6),(1,-1,7),(-3,1,7)],
                        [1,4.3,3,2.65,2.2,.6],(26,23,24))
                bracket([(-17,-10,8),(-13,-13,8),(-10,-12,8)],
                        [.1,1.5,.3],(58,54,51))
            c = o+DOWN*5
            d = c+AWAY*20-DOWN*(6 if j<0 else 0)
            quad(c,d,d+axis*190,c+axis*190,(10,10,14),'stone')
            sweep([o+DOWN*10+axis*t for t in (2,3,5,28)],
                  [.5,5.5,5,5],(18,16,18),8,gloss=.68)
        outer_rail = (13,14,19) if sign > 0 else (23,24,31)
        for dy in [0,52]:
            rod(end+AWAY*74-DOWN*dy,end-AWAY*77-DOWN*dy,4,outer_rail)
        for j in range(6):
            foot = end+AWAY*(74-j*30)
            box(foot-DOWN*26,6,52,6,(19,19,25))
        rod(end+AWAY*74+DOWN*9,end+AWAY*74-DOWN*57,6,outer_rail,gloss=.47)
        box(end+AWAY*74-DOWN*57,16,4,16,outer_rail)
        box(end+DOWN*20,13,44,127,(14,14,19))
        # Outer trunks close the image in the wide view.
        upright(end.x+sign*58,-65, [(-270,57),(120,46),(245,43),(440,58)],(11,12,18),12)


def tree(sign):
    # The shaded limb widens below the window, then forks behind the jamb.
    # Sections follow the two distinct silhouettes seen during the zoom out.
    if sign < 0:
        profile = [(172,-270,38),(140,-50,25),(128,10,25),(120,50,25),
                   (111,97,25),(104,139,26),(95,182,28),(90,221,31),
                   (88,255,33),(91,275,40),(80,324,49)]
        foot = 103
    else:
        profile = [(417,-270,51),(461,-47,35),(470,4,34),(476,39,33),
                   (480,77,32),(485,111,32),(492,144,33),(501,189,34),
                   (502,225,34),(502,266,40),(509,324,48)]
        foot = 477
    rows, paint = [], []
    for x,y,r in profile:
        ring, shades = [], []
        for j in range(37):
            t = tau*j/36
            flute = sin(t*7+y*.008)+.54*sin(t*13-y*.023)
            radius = r*(1+.018*flute)
            p = project(x,y,86)
            ring.append(p + V((cos(t)*radius*1.15,0,sin(t)*radius*.94)))
            exposure = .83-.21*cos(t)+.041*flute
            exposure *= 1-.58*max(0,min(1,(y-160)/94))
            edge = max(0,sign*cos(t))**52
            shades.append(tint((15,16,29) if sign<0 else (11,11,20),
                               exposure+edge*(1.3 if sign<0 else 2.2)))
        rows.append(ring)
        paint.append(shades)
    grid(rows,paint,'bark',(2,3))
    # Descending buttress, then several knotted roots over the stone edge.
    for offset,z,width in [(0,55,14),(9,67,9),(-8,45,7)]:
        stem = [(14,192),(4,216),(0,228),(-3,240),(-9,254),(-16,271),
                (-20,283),(-25,292),(-33,295)]
        path = [project(foot+sign*(u+offset+2*sin(j*1.8+offset)),y,z+j*.3)
                for j,(u,y) in enumerate(stem)]
        sweep(path,[width*f for f in (1,1.12,1.01,.86,.8,.8,.92,.84,.2)],
              (15,16,26),14,'bark',gloss=.58)
    for j in range(4):
        start = project(foot-sign*15,261,45)
        end = V((foot+sign*(15-j*6),325,27-j*6))
        sweep([start,start.lerp(end,.55)+RIGHT*(j*3-5),
               end-DOWN*(7+j),end,end+RIGHT*sign*(17-j*11)],
              [5,6,6.5,6,.3],(8,9,15),10,'bark',gloss=.37)
    glow(project(foot-sign*4,244,31),27,48,(19,20,24))
    glow(project(foot+sign*4,302,4),43,26,(10,11,18))
    # Shadowed foot bridges the flare to the roots beside the threshold.
    for j in (-1,1):
        curve = [project(foot+sign*u,v,z) for u,v,z in
                 [(-16,274,78),(-18,284,69),(-11,293,52),(-1,303,38),
                  (j*13,310,26),(j*22,315,22)]]
        sweep(curve,[6,8,8,6,4,.25],(10,11,18),11,'bark',gloss=.41)


def canopy(x,y,depth,w,h,seed):
    # Lobed crowns at several depths. Overlapping rosettes leave small
    # gaps to the sky, with the lit side of each leaf turned to the moon.
    pick = Random(seed).uniform
    for j in range(42):
        a = j*2.4
        radius = (j/42)**.5
        u = x+w*cos(a)*radius
        v = y+h*(sin(a)*radius-.32*(u-x)/w)
        z = depth+pick(-28,28)
        center = project(u,v,z)
        tone = pick(.6,1.18)
        hue = tint((9,11,10) if depth<270 else (11,14,15),tone)
        rim = []
        for i in range(13):
            angle = tau*i/12
            r = 1.0+.17*sin(angle*5+j)
            rim.append(center+V((r*14*cos(angle),r*11*sin(angle),0)))
        grid([rim,[center-AWAY*7]*len(rim)],hue)
        for i in range(9):
            theta = i*2.4+pick(-.3,.3)
            axis = RIGHT*cos(theta)+DOWN*sin(theta)
            side = V((-axis.y,axis.x,0))*pick(2.2,5.3)
            p = center+axis*pick(7,16)-AWAY*pick(6,12)
            tip = p+axis*pick(6,12)+DOWN*3
            mid = p.lerp(tip,.55)
            grid([[p,mid+side,tip],[p,mid-side,tip]],
                 [[hue,tint(hue,1.45),hue],[hue,tint(hue,.78),hue]])


def paving(relief):
    # Sample the same stone relief used by the baked normals. Keep
    # the playing surface level at the mean height of the crowns.
    rows = []
    for j in range(65):
        row = []
        for i in range(113):
            h = relief[round(j*511/64),round(i*511/112)]
            row.append((18+536*i/112,325+.61*(1.8-h),332*j/64-230))
        rows.append(row)
    grid(rows,WHITE,'paving')
    box((295,332,-95),920,7,430,(8,8,15),'stone')
    # Continuous wet stone. Paint the moon pool across the whole span
    # so it stays continuous at grazing angles and falls into the riser.
    rows, colors = [], []
    variation = Random(731)
    for z in np.linspace(47,164,27):
        k = exp(-((z-85)/104)**2)
        row, shades = [], []
        for x in np.linspace(39,535,97):
            beam = exp(-((x-251)/136)**2) * (1-.62/(1+exp(-(x-385)/9)))
            wear = .043*sin(x*.17+z*.07)+variation.uniform(-.09,.09)
            light = beam*k*(1+wear)
            row.append((x,316+.48*sin(x*.065)+wear*3,z+1.5*cos(x*.085)))
            shades.append((10+42*light,10+51*light,18+57*light))
        rows.append(row)
        colors.append(shades)
    grid(rows,colors,'stone',(1.48,.62))
    # The front face is in the shade of the lip.
    rows, colors = [], []
    for y,z,k in [(317.5,61,1.15),(317,47,.93),(319,46,.69),(328,46,.5)]:
        row, shades = [], []
        for x in np.linspace(39,535,97):
            wear = variation.uniform(-.43,.43)
            row.append((x,y+.48*sin(x*.065)+wear,z+1.5*cos(x*.085)))
            key = exp(-((x-235)/137)**2)
            shades.append(tint((15,16,26),k*(.66+.83*key+.32*wear)))
        rows.append(row)
        colors.append(shades)
    grid(rows,colors,'stone',(3,.53))
    glow(V((243,307,44)),190,24,(13,15,19))
    glow(V((326,311,43)),111,17,(11,12,16))
    glow(V((254,317,39)),210,11,(15,18,18))
    # Loose chips, especially the three overlapping the lip in the moon pool.
    for x,z,w,d in [(144,37,14,11),(246,31,12,12),(265,39,11,6),
                    (282,24,18,9),(295,39,14,9),(374,38,16,11),(402,37,6,7)]:
        rim = [V((x+w*cos(t),325,z+d*sin(t)+.22*w*cos(t)))
               for t in np.linspace(.46,tau+.46,9)]
        cap = [V((x+.93*(p.x-x),323.6+.34*sin(p.x),z+.83*(p.z-z))) for p in rim]
        peak = V((x,322.9,z))
        grid([rim,cap],(23,25,35),'stone')
        grid([cap,[peak]*len(cap)],(38,42,58) if 210<x<360 else (17,18,31),'stone')
        sweep(cap[:5],[.37,.54,.54,.44,.21],(37,40,53))
    # Hand-cut blocks with a chipped, bevelled nosing. Recess the
    # backing courses so the cap casts a thin shadow between the stones.
    def coping(l,r,y,z,back,h,light):
        count = 18
        edge = np.linspace(l,r,count)
        wear = [rand(-.22,.42)+rand(0,1.8)*(i%7==2) for i in range(count)]
        rows, colors = [], []
        for dy,d,k in [(0,back,.9),(0,26,1),(0,4,.94),(1,1,.87),(3,0,.36),(h,0,.21)]:
            rows.append([(x,y+dy+w*min(1,6/(1+d)),z+d+w*1.55) for x,w in zip(edge,wear)])
            colors.append([tint(light(x,z+d),k*rand(.97,1.04)) for x in edge])
        grid(rows,colors,'stone',(.66,.85))
        rod(rows[2][0],rows[0][0],.5,(26,28,39),6)
    box((215,303,197),340,24,116,(14,15,27),'solid')
    box((215,299,195),340,4,116,(9,10,18),'solid')
    box((215,306,194),340,3,116,(15,16,26),'solid')
    box((320,304,134),32,6,14,(22,24,36),'stone')
    box((320,300,132),29,2,18,(40,42,54),'stone')
    def terrace(x,z):
        return tint((49,54,70),.46+.9*exp(-((x-241)/120)**2)+.07*cos(x*.12))
    for i in range(9):
        u = 49+i*37
        coping(u,u+37,288+rand(-.45,.45),136+rand(-1.3,1.3),46,8,terrace)
    box((408,311,155),124,15,35,(12,12,26),'stone')
    # Short run of low pavers between the tall gate posts.
    for x in [395,417,438]:
        box((x,312,139),21,7,28,(18,19,33),'stone')
        coping(x-10.6,x+10.6,306+rand(-1,1),124,30,7,
               lambda x,z: (39,42,57))
    for x in [373,451]:
        for y,w,h in [(310,27,5),(294,24,28),(280,28,4),(276,23,4),(272,16,4),(269,10,3)]:
            # Clipped corners and a sloping arris catch a small blue rim.
            profile = [(-.41,-.5),(.41,-.5),(.5,-.41),(.5,.41),(.41,.5),
                       (-.41,.5),(-.5,.41),(-.5,-.41),(-.41,-.5)]
            rows, colors = [], []
            for r,dy,k in [(0,0,1.16),(w-3,0,1.55),(w,1.5,1.07),(w,h,.77)]:
                rows.append([(x+dx*r,y-h/2+dy,140+dz*r) for dx,dz in profile])
                colors.append([tint((17,18,41),k*shade*rand(.94,1.06)*(1.52 if y<=280 else .79))
                               for shade in (1.16,1.12,1.45,.82,.65,.66,1,1.24,1.16)])
            grid(rows,colors,'solid')
            if y in (276,280,310):
                rod((x-w*.39,y-h/2,141-w/2),(x+w*.39,y-h/2,141-w/2),
                    1.1,(53,58,80),10,gloss=1.55)
        # Hipped lid above a square, overhanging lip.
        lift = 4 if x>400 else 0
        for h,w,col in [(272,6,(61,68,87)),(276,11,(55,60,86)),(280,15,(36,38,61))]:
            row = [V((x+w*dx,h+lift*.5,140+w*dz))
                   for dx,dz in [(-1,-1),(1,-1),(1,1),(-1,1),(-1,-1)]]
            if w != 6:
                grid([previous,row],[[tint(col,v) for v in (.83,1.13,.62,.51,.71)],
                                    [tint(col,v) for v in (.84,.69,.43,.49,.75)]],'stone')
                rod(row[0],row[1],.91,(58,63,85),7)
            previous = row
        upright(x,140,[(268+lift*.5,.2),(270+lift*.5,5),(273+lift*.5,8)],
                (58,62,81),8,mat='stone',gloss=1.05)
        rod((x-8,274+lift*.5,129),(x+8,274+lift*.5,129),1.1,(53,58,82),8,gloss=1.2)
        rod((x+11.6,282,127),(x+11.6,307,127),1.27,(62,65,91),8)
        box((x+12,294,140),1,28,23,(40,42,65),'stone')
    for x in [348,467]:
        # Low plinth and contact shadow on the shallow step.
        upright(x,115,[(315,2),(315.2,8),(315.7,10)],(18,20,32),16)
        upright(x,115,[(271,1),(274,5),(278,12),(280,12),(282,7),(292,7),(294,9),
                (296,8),(298,4),(309,5),(312,8),(317,10)],(20,22,34),gloss=1.35)
        box((x,288,107),4,4,1,(49,52,61))
        rod((x-10,279,108),(x+8,279,108),1.25,(49,55,74),7)
        upright(x,115,[(274,5),(277,9),(279,12)],(56,61,78),10,mat='slate',gloss=2.4)


def lanterns():
    pale, pink = (170,187,148),(158,102,155)
    for a,b,y,depth,pendants in [
            (125,270,212,342,[(192,222,pale),(211,224,pink)]),
            (344,485,222,365,[(401,237,pale),(418,241,pink)]),
            (336,392,215,475,[(379,232,(152,98,165))]),
            (150,283,208,580,[(226,221,pale),(237,223,pink)])]:
        points = [project(u,y+9*sin(pi*(u-a)/(b-a)),depth) for u in np.linspace(a,b,11)]
        sweep(points,[.58]*11,(28,28,35),5)
        if depth == 365:
            cable = [project(u,228+2*sin(pi*(u-375)/75),depth-25)
                     for u in np.linspace(375,450,12)]
            sweep(cable,[.46]*12,(38,34,44),5)
        for i,(u,v,color) in enumerate(pendants):
            c = project(u,v,depth)
            radius = 6.8 if i else 5.3
            rod(project(u,y+9*sin(pi*(u-a)/(b-a)),depth),c,.65,(25,24,32))
            upright(c.x,depth,[(c.y+dy,radius*k) for dy,k in
                [(-11,.65),(-9,.92),(-6,1),(6,1),(9,.92),(11,.65)]],color,10,mat='paper')
            for s in [-1,1]:
                rod(c+DOWN*s*11,c+DOWN*s*14,radius*.76,(48,42,48),8)
            for k in [-9,-6,-3,0,3,6,9]:
                box(c-AWAY*radius+DOWN*k,10,.72,1,tint(color,.72))
            if i==1:
                ink = c-AWAY*(radius+2)
                # Offset ink strokes on the two different paper pendants.
                strokes = [(-3,-4,3,-5),(0,-6,-1,1),(-3,2,2,1),(-2,4,3,5)]
                if depth == 365:
                    strokes = [(-3,-3,2,-3),(1,-4,2,1),(-2,1,-1,4),(-2,4,2,3)]
                for x,dy,ex,ey in strokes:
                    rod(ink+V((x,dy,0)),ink+V((ex,ey,0)),1.2,tint(color,.4),mat='ink')
            cast = (45,51,41) if not i else (57,21,56)
            if not i:
                glow(c-AWAY*14,31,36,(18,19,16))
            else:
                glow(c-AWAY*15,18,28,(30,22,26))
            if depth==342:
                glow(c-AWAY*15,48,54,(7,16,13))
            if depth>500:
                cast = tint((65,49,81),.48)
            glow(c-AWAY*12,100,93,tint(cast,.32))
            glow(c-AWAY*13,45,53,tint(cast,1.08 if depth==342 else .95))
            if depth<500:
                glow(project(u,v+8,84),78,65,tint(cast,.2 if depth==342 else .16))

    # The near-right string casts pink light into the recessed side bay.
    glow(project(377,230,131),25,46,(27,12,32))
    glass = project(378,248,215)
    box(glass,5,6,3,(111,95,116),'paper')
    glow(glass-AWAY*4,18,15,(44,36,46))
    light = project(378,231,248)
    box(light,5,17,4,(87,62,98),'paper')
    glow(light-AWAY*6,24,32,(36,19,42))
    glow(project(225,230,133),25,43,(15,8,20))
    for u,color in [(357,(6,10,17)),(431,(5,3,5)),(183,(6,11,17))]:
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
        x = 85 if sign<0 else 489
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
        windows = ([(x+49,98),(x-46,222)] if sign>0
                   else [(x-36,88),(x+42,90),(x+53,216)])
        for u,v in windows:
            c = project(u,v,depth-112)
            width = (21 if sign>0 else 8.6) if u>x and v<100 else 10
            window(c,RIGHT,width,41 if v<100 else 31,
                   (169,165,145) if sign<0 else (200,190,169),.44 if sign>0 and u<x else (.59 if u<x else .21))
            if v<100 and sign<0:
                box(c+AWAY*6,37,52,5,(41,40,44),'stone')
                for side in [-1,1]:
                    box(c+RIGHT*side*17,4,56,8,(15,15,19))
                    box(c+RIGHT*side*14,2,52,4,(45,44,50))
                glow(c-AWAY*9-DOWN*9,53,56,(26,25,24))
        def rail(a):
            return center+V((106*sin(a),-36,-106*cos(a)))
        for j in range(-3,3):
            balcony(rail(j*.51),rail((j+1)*.51),29,4,(12,13,20))
            column = rail(j*.51)*.94 + center*.06
            rod(column,column-DOWN*91,5.3,(17,16,21))
        for y in [62,142,171,182]:
            c = project(x,y,depth)
            upright(c.x,depth,[(c.y-4,94),(c.y,109),(c.y+6,102)],(15,15,25),20)
        for y in (87,107,127,216,236):
            p = project(x,y,depth)
            upright(p.x,depth,[(p.y,87),(p.y+2,89),(p.y+5,87)],(24,24,30),12)
        if sign < 0:
            dormer = project(123,27,222)
            box(dormer,51,48,34,(12,13,19))
            for j in range(4):
                box(dormer+RIGHT*(j*10-15)-AWAY*18,4,31,4,(28,28,37))
            box(dormer-DOWN*20,63,9,44,(13,14,20))
            box(dormer-DOWN*26,54,5,39,(15,16,23))
            # An upswept ceramic cornice across the near arc of the drum.
            eave = project(x-4,60,depth)
            upright(eave.x,depth,[(eave.y,101),(eave.y+24,95),(eave.y+42,88)],
                    (10,11,18),20)
            def tile(t, reach):
                radius = 86+reach*(17+8*sin(t))
                lift = (18+5*max(0,-sin(t)))*abs(sin(t))**5*reach**2
                return eave+V((radius*sin(t),10*reach-lift-1.27*cos(22*t),-radius*cos(t)))
            runs = (0,.32,.58,.83,1)
            grid([[tile(t,r) for t in np.linspace(-1.8,1.8,101)] for r in runs],
                 (12,14,20),'stone',(9,1))
            for i in range(-6,7):
                t = tau*i/22
                sweep([tile(t,r) for r in runs],[2,3,4,5,6],(16,18,25),10,gloss=.92)
            sweep([tile(t,1) for t in np.linspace(-1.8,1.8,101)],
                  [2.2]*101,(27,30,43),8,gloss=1.2)
        # Lean the entire building, including its sash and railing.
        for name,(verts,colors,_,_) in batches.items():
            for i in range(first.get(name,0),len(verts)):
                if name in ('halo','paper'):
                    colors[i] = tint(colors[i], .86 if name == 'paper' else .62)
                else:
                    colors[i] = tuple(.63*v+b for v,b in zip(colors[i], (2,2,3)))
                vx,vy,vz = V(verts[i])-center
                scale = .78 if sign>0 else 1
                vy *= (.80 if sign>0 else .9) if vy<0 else 1
                lean = .083 if sign>0 else -.19
                verts[i] = center + V((scale*(vx+lean*vy),vy-lean*vx,vz*scale))
        if sign>0:
            glow(project(523,114,65),65,60,(37,33,31))
            # The upper balustrade is backed by a dark gable in the distance.
            left = project(532,148,432)
            right = project(649,97,432)
            quad(left,right,right+DOWN*163,left+DOWN*163,(9,10,16),'wood')
            rod(left,right,4,(15,15,19))
            a,b = project(598,150,210),project(717,106,210)
            quad(a,b,b+DOWN*39,a+DOWN*39,(8,9,15),'wood')
            for dy,w in [(0,6),(58,5),(62,2)]:
                rod(a-DOWN*dy,b-DOWN*dy,w,(10,10,14),10,gloss=.32)
            for j in range(8):
                base = a+(b-a)*j/7
                if j%4 == 0:
                    box(base-DOWN*30,19,96,18,(8,8,13))
                    box(base-DOWN*78,21,6,21,(11,10,16))
                    box(base-DOWN*71,21,4,19,(17,16,21))
                else:
                    box(base-DOWN*28,8,57,8,(12,12,17))
        tree(sign)
    # The drooping branch behind the right tower is just visible through
    # the canopy. Keep the low crowns behind the lamp wires.
    sweep([project(u,v,331) for u,v in [(531,121),(545,72),(569,42),(592,6)]],
          [7,7,5,1],(9,10,13),mat='bark')
    for i,params in enumerate([(96,-69,148,126,51),(503,-43,139,108,44),
                               (556,9,181,73,40),(600,-12,206,57,32),
                               (179,202,371,32,19),(438,175,507,29,33)]):
        canopy(*params,631+i)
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
    # Two shop panes. Only broken strokes resolve on the outer pane.
    for u in (416,423):
        c = project(u,217,467)
        box(c,10 if u==416 else 13,22,3,(133,126,123),'paper')
        if u==423:
            for dx,dy,w,h in [(-2,-7,4,5),(1,-1,4,4),(-2,4,3,6),(3,7,3,4)]:
                box(c+V((dx,dy,-3)),w,h,1,(7,6,10),'ink')
        glow(c-AWAY*5,39,51,(25,25,32))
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
    a,b = project(128,251,303),project(226,239,303)
    quad(a,b,b+DOWN*43,a+DOWN*43,(13,14,27))
    rod(a,b,2.4,(26,27,43))
    for j in range(8):
        foot = a+(b-a)*j/8
        box(foot+DOWN*17,4,35,6,(14,15,29))
    glow(project(174,232,264),71,55,(16,19,35))
    glow(project(186,222,263),47,54,(12,19,18))
    glow(project(173,240,258),46,13,(10,11,26))
    # The rails recede behind the lanterns, including their spill.
    for u in range(151,184,6):
        rod(project(u,216,366),project(u+3,245-.1*(u-151),366),2.1,(24,25,47),6)
    rod(project(150,215,363),project(184,217,363),3,(19,20,35),7)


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
paving(relief_map)
lanterns()
export()
