"""Blender background build for Ninja Hideout. No input images or meshes.

Draft in N1 screen coordinates and depth away from the fighting plane.
p() inverts the perspective projection. Depth changes for flat decks and
stairs are projected explicitly so their walking surfaces stay level.
"""
from collections import defaultdict
from math import cos, sin, pi, tau, radians, tan
from pathlib import Path
import random

import bpy
import numpy as np
from PIL import Image
from mathutils import Vector as V

OUT = Path(__file__).resolve().parents[2] / 'assets/stages/ninja_hideout'
TEX = OUT / 'textures'
TEX.mkdir(exist_ok=True, parents=True)
FOCAL = 180/tan(radians(17.5))
rng = random.Random(713)
r = rng.uniform
batches = defaultdict(lambda: ([], [], [], []))


def textures():
    source = np.random.default_rng(109)
    size = 256

    def noise(w, h):
        grid = source.standard_normal((h, w)).astype('f')
        return np.array(Image.fromarray(np.tile(grid, (3, 3))).resize(
            (size, size), Image.Resampling.BICUBIC, box=(w, h, 2*w, 2*h)))

    def save(name, values):
        im = Image.fromarray(np.clip(values, 0, 255).astype('uint8'))
        im.convert('RGB').save(TEX / (name + '.png'))

    y, x = np.mgrid[:size, :size]/size
    grain = 128+17*noise(6, 20)+17*noise(7, 113)+10*noise(90, 256)
    grain += 10*np.sin(tau*(y*29+noise(4, 7)*.37))
    save('wood', grain)
    save('stone', 128+11*noise(8, 9)+10*noise(19, 24)+11*noise(52, 49)+8*noise(214, 246))

    # Sky and cloud bank. The distant plane is wider than the fall camera.
    size = 512
    y, x = np.mgrid[:size, :size]*2.
    y -= 332
    x -= 192

    def ramp(t, stops):
        return np.stack([np.interp(t, [k for k, c in stops], [c[i] for k, c in stops])
                         for i in range(3)], axis=-1)

    cloud = noise(13, 16)*5+noise(39, 45)*2.7+noise(123, 111)
    sky = ramp(y+cloud*.7-.045*(x-80), [
        (218, (6, 7, 9)), (248, (20, 32, 41)), (310, (49, 70, 79)), (369, (82, 97, 98))])
    stars = (noise(512, 512) > 2.62)[..., None]*8
    # N1 has a low diagonal cloud bank and a much fainter return on the right.
    bank = np.minimum(286+.38*x, 357-.23*(x-530))
    drift = y-bank+cloud*.68
    mist = ramp(drift, [(-21,(0,0,0)), (0,(22,23,21)), (16,(36,29,18)), (88,(10,9,3))])
    sky += mist*np.clip(1+cloud[..., None]*.027,.7,1.2)

    # Diffuse penumbra. Retain a sliver of bright limb on the right (N4).
    radius = np.hypot(x-397, y-118)
    grain = noise(20, 17)*6+noise(49, 38)*2
    haze = ramp(radius+grain*.32, [(63,(235,228,186)), (84,(177,177,158)),
                (101,(113,117,111)), (122,(26,27,27)), (149,(0,0,0))])
    inner = np.hypot(x-409, y-118)+grain*.58
    width = np.interp(x, [320,355,460], [31,24,10])
    alpha = np.clip(.5+(81-inner)/width, 0, 1)[..., None]
    gold = ramp(x+grain, [(314,(250,206,102)), (340,(255,250,160)),
                          (392,(255,255,221)), (468,(255,255,255))])
    save('sky', sky+stars*(radius > 126)[..., None]+haze*(1-alpha)+gold*alpha)


def tint(c, factor):
    return tuple(v*factor for v in c)


def face(points, color, mat='wood', uv=None):
    verts, colors, coords, faces = batches[mat]
    n = len(verts)
    if uv is None:
        uv = [(0, 0), (1, 0), (1, .33), (0, .33)]
    verts.extend(points)
    coords.extend(uv[:len(points)])
    colors.extend(color if isinstance(color, list) else [color]*len(points))
    for k in range(2, len(points)):
        faces.append((n, n+k-1, n+k))


def strip(a, b, c, mat='wood', factors=(1,), closed=True):
    for i in range(len(a) if closed else len(a)-1):
        j = (i+1) % len(a)
        face([a[i], a[j], b[j], b[i]], tint(c, factors[i % len(factors)]), mat)


def beam(a, b, w, c, depth=None, mat='wood'):
    """Square-section joinery with separate highlights along the top arris."""
    a, b = V(a), V(b)
    delta = (b-a).normalized()
    normal = V((0, 0, 1)) if abs(delta.z) < .97 else V((0, -1, 0))
    side = delta.cross(normal).normalized()
    front = side.cross(delta).normalized()
    corners = [side*s*w*.5+front*t*(depth or w)*.5 for s, t in [(1,-1),(-1,-1),(-1,1),(1,1)]]
    u, v = [[p+d for d in corners] for p in [a,b]]
    strip(u, v, c, mat, (1, .6, .72, 1.6))
    face(u, tint(c, .77), mat)
    face(v, tint(c, .9), mat)


def ring(x, y, d, radius, n=8, aspect=1, phase=0):
    return [V((x+sin(phase+i*tau/n)*radius, y, d-cos(phase+i*tau/n)*aspect*radius))
            for i in range(n)]


def turned(x, y, d, path, c, n=8, mat='stone', lean=0):
    prev = None
    for h, rad, k in path:
        row = ring(x+lean*h, y+h, d, rad, n)
        if prev:
            strip(prev, row, tint(c, k), mat, (1, .65, .52, .45, .4, .46, .68, 1.27))
        prev = row


def rock(x, y, d, width, depth, height, light, shift=0):
    """Split granite. Carry the fractures through the lip into the cliff face."""
    n = 11
    angles = [i*tau/n+r(-.14,.14) for i in range(n)]
    lobes = [r(.83,1.14) for _ in angles]
    faults = [r(-1,1) for _ in angles]
    # The shoulder narrows below a chipped edge and breaks again lower down.
    profile = [(.4,.73,1.96),(2,1,1.73),(7,.94,.79),
               (.36*height,.99,.85),(.44*height,.89,.55),(height,1,.42)]
    prev = [V((x,screen_y(y,d),d))]*n
    for h, radius, value in profile:
        row = []
        for a, lobe, fault in zip(angles,lobes,faults):
            f = radius*lobe*(1+fault*min(h/85,.25)+r(-.07,.07))
            u = x+shift*h/height+width*f*sin(a)
            z = d-depth*f*cos(a)
            v = screen_y(y,z)+h+fault*min(h*.6+1,11)-.085*(z-d)
            row.append(V((u,v,z)))
        for i in range(n):
            j = (i+1)%n
            edge = row[j]-row[i]
            rim = max(0,edge.z/edge.length * (-1 if x<320 else 1))
            side = .41+.98*rim if h>2 else 1
            if 398 < x < 450 and 299 < row[i].y < 321:
                # Light the stone directly behind the lower balusters.
                side *= 1.6
            k = light*side*value*r(.69,1.18)
            c = tint((1,.99,1.015), 7+k)
            points = [prev[i],prev[j],row[j],row[i]]
            colors = [tint(c,v) for v in (1.21,1.03,.74,.89)]
            if h < 1:
                points, colors = points[1:], colors[1:]
            face(points,colors,'stone',[(0,0),(.4,0),(.4,.65),(0,.65)])
        prev = row


def screen_y(y, d):
    return 180+(y-180)*FOCAL/(FOCAL+d)


def cliffs():
    # Interlock the full-height standing faces instead of laying discs on top.
    for params in [
        (195,247,62,75,40,298,23,12),(160,250,15,45,33,187,29,-3),
        (136,249,1,22,27,122,42,-6),(169,249,3,27,26,153,32,7),
        (199,249,6,15,26,177,27,-4),(226,253,45,28,21,164,16,5),
        (258,312,85,43,28,216,18,-16),(246,321,7,47,19,178,15,-6),
        (226,318,3,24,27,120,31,3),(264,318,3,24,27,146,35,8),
        (444,271,57,99,50,224,24,13),(392,269,31,53,24,133,34,9),
        (362,268,19,21,15,104,37,4),(480,282,21,70,40,219,21,5),
        (494,224,14,43,40,192,36,7),(516,227,13,20,37,115,39,3),
        (410,313,4,51,21,163,17,1),(374,310,0,20,25,137,40,7),
        (399,310,1,17,26,103,28,-4),(436,309,2,31,29,167,31,2)]:
        rock(*params)


def post(x, y, d, height=27):
    beam((x,y,d),(x,y-height,d),4.2,(23,19,17))
    for h, w in [(2,5.5),(height-4,5.2),(height,6)]:
        beam((x,y-h,d),(x,y-h-2,d),w,(31,26,23))


def lamp(x, y, d, size=1, hanging=False, lean=0):
    path = [(-1, 6, 0), (-3, 6, 1), (-4, 4, 1.5), (-5, 4, .88), (-7, 2, 1.3),
            (-11, 1.5, .74), (-16, 4, .65), (-17, 5, 1.6), (-19, 5, .68)]
    if hanging:
        path = [(-13, .2, 0), (-17, 4, 1), (-19, 5, .78)]
    path.extend([(-20, 4, 1.3), (-26, 4, .4), (-27, 7.8, .72), (-29, 4.4, 1.35),
                 (-30, 3, .75), (-32, 4, .8), (-34, 2.9, 1.68), (-35, .1, 2.2)])
    size *= .83
    turned(x, y, d, [(h*size,w*size*.82,k) for h,w,k in path], (31,30,32), lean=lean)
    for i in [-1,0,1]:
        a = i*.94
        u, z = x-23*size*lean+sin(a)*4.3*size, d-cos(a)*4.3*size
        face([(u+(cos(a)*s+t*lean)*size, y+(t-23)*size, z+sin(a)*s*size)
              for s,t in [(-1.1,-1.55),(1.1,-1.55),(1.1,1.55),(-1.1,1.55)]],
             tint((215,202,188), 1-.5*abs(i)), 'plain')


def line(a, b, sag):
    prev = V(a)
    for i in range(1,17):
        t = i/16
        p = V(a).lerp(V(b), t)+V((0,4*t*(1-t)*sag,0))
        beam(prev, p, .91, (27, 20, 18))
        prev = p


def crossing():
    def pt(x,d):
        return (x, screen_y(316-(x-282)*5/77,d), d)
    for d in [-11,11]:
        a,b = V(pt(279,d)),V(pt(363,d))
        beam(a+V((0,1,0)),b+V((0,1,0)),4.2,(25,22,24),4.8)
        beam(a,b,2.9,(34,30,33),2.8)
        beam(a-V((0,1.5,0)),b-V((0,1.5,0)),1.15,(106,101,99))
    for i in range(11):
        x = 283+i*7.5
        beam(pt(x,-11),pt(x,11),3.2,(74,70,68),2.6)
    # Bend around the front of the terrace, clear of the granite in depth.
    def fence(t,h):
        return (402+65*t,311+4*sin(t*pi)+2*t-h,-34-9*sin(t*pi))
    for i in range(13):
        t = i/12
        if i%6 == 0:
            post(*fence(t,0),21)
        else:
            beam(fence(t,0),fence(t,16),3.1,(21,17,16))
        if i:
            for h,w,c in [(2,3,(21,17,16)),(16,3.5,(28,25,23)),(18,1,(54,51,49))]:
                beam(fence(t,h),fence(t-1/12,h),w,c)
    lamp(141,249,17,1.23)
    lamp(509,224,21,1.28)
    lamp(358,310,-3,1.24,lean=.09)
    line((299,101,39),(356,113,40),1.6)
    line((248,209,131),(368,188,127),10)


def steps():
    # The flight turns away behind the leaning tower. Draw the stone curbs
    # along both edges of the same curve as the risers.
    def edge(t, s, lift=0):
        x = 272+23*(.5-.5*cos(pi*t))+11*t**4-42*t**13
        d = 18+114*t+s*14*t**6
        return V((x+s*(18-6*t**5), 309-138*t+lift+s*(5*t**6+.65*sin(41*t)), d))

    for i in range(26):
        a, b = i/26, (i+1)/26
        k = (.31+.69*a**2)*r(.46,1.27)
        p, q = edge(a,-1), edge(a,1)
        u, v = edge(b,-1,3.2+.41*sin(i)), edge(b,1,3.1+.5*cos(i))
        face([p,q,v,u],tint((107,102,99),k),'stone')
        face([u,v,edge(b,1),edge(b,-1)],tint((19,16,18),k+.33),'stone')
        if i%2 == 0:
            rock(p.x-9,p.y-3,p.z-1,8,6,30,r(22,44),-4)
        for s in [-1,1]:
            inner = [edge(a,s,-4),edge(b,s,-4)]
            outer = [p+V((s*7,0,0)) for p in inner]
            face(inner+outer[::-1],tint((83,80,76),k),'stone')
            for row, c in [(inner,(39,34,33)),(outer,(43,40,40))]:
                face(row+[p+V((0,34,0)) for p in reversed(row)],tint(c,k),'stone')
    face([edge(0,-1),edge(0,1),edge(0,1,15),edge(0,-1,15)],(12,10,10),'stone')
    for x in [250,294]:
        beam((x,314,12),(x,300,12),9,(26,23,23))
        post(x,303,12,7)


def deck(left, right, ya, yb, n):
    def point(t, d):
        x = left+(right-left)*t
        return V((320+(x-320)*FOCAL/(FOCAL+d), screen_y(ya+(yb-ya)*t, d), d))
    for i in range(n):
        a, b = i/n, (i+.96)/n
        front, back = -10+r(-.8,.8), 35
        top = [point(a,front), point(a,back), point(b,back), point(b,front)]
        c = tint((85,78,74),r(.86,1.23))
        bottom = [p+V((0,3,0)) for p in top]
        face(top,c)
        strip(top,bottom,c,factors=(.55,.24,.31,.53))
        face(bottom,tint(c,.21))
    beam(point(0,-8)+V((0,4,0)),point(1,-8)+V((0,4,0)),3.5,(26,21,20),6)
    for t in [.12,.85]:
        beam(point(t,-6)+V((0,5,0)),point(t,33)+V((0,21,0)),5,(19,15,13))


def tower(left):
    # Inclination is visible in both post and sill directions in N2.
    base = 176 if left else 217
    middle = 77 if left else 130
    crown = -45 if left else 45
    tilt = .132 if left else -.018
    d = 88 if left else 82
    radius = 59 if left else 49
    phase = .11 if left else -.26

    def locate(y, dx, dz):
        x = (207 if left else 421)+(base-y)*tilt
        return V((x+dx, y+tilt*dx, d+dz))

    def corners(y, rad):
        return [locate(y, p.x, p.z) for p in ring(0,0,0,rad,8,1,phase)]

    def band(y, rad, h, col, top=False):
        a, b = corners(y,rad), corners(y+h,rad)
        strip(a,b,col,factors=(1,1.18,.78,.68,.7,.8,1.3,1.12))
        if top:
            for i in range(8):
                j = (i+1)%8
                face([locate(y,0,0),a[i],a[j]],tint(col,2))
                face([locate(y+h,0,0),b[i],b[j]],tint(col,.4))

    first_wood = len(batches["wood"][1])
    first_stone = len(batches["stone"][1])
    # Masonry courses recessed behind the timber frame.
    for j in range(7):
        y = base+9+j*11
        a = corners(y, radius+1)
        b = corners(y+11,radius+1)
        for i in [0,1,2,5,6,7]:
            k = (i+1)%8
            face([a[i],a[k],b[k],b[i]],(10,8,7),'stone')
            offset = V(((a[i].x+a[k].x)*.5-locate(y,0,0).x,0,
                        (a[i].z+a[k].z)*.5-d)).normalized()
            split = r(.2,.8)
            for l,u in [(0,split-.01),(split+.01,1)]:
                frame = [a[i].lerp(a[k],l),a[i].lerp(a[k],u),
                         b[i].lerp(b[k],u),b[i].lerp(b[k],l)]
                ctr = sum(frame,V())*.25
                block = [v.lerp(ctr,r(.10,.22))+offset*r(1.1,2.5) for v in frame]
                light = 1.65 if (left and i in [1,6]) or (not left and i==7) else 1
                c = tint((20,16,15),r(.55,1.12)*light)
                strip(frame,block,c,'stone',(1.4,.65,.52,.87))
                face(block,c,'stone')
            if j==0:
                beam(a[i]+offset,corners(y+77,radius+3)[i],8,(22,17,15))

    # Eight bays. A recessed paper panel, sill and two stepped surrounds.
    for floor, ceiling in [(base,middle+10),(middle-1,crown)]:
        lower, upper = corners(floor,radius),corners(ceiling,radius)
        for i in range(8):
            j = (i+1)%8
            normal = V(((lower[i].x+lower[j].x)*.5-locate(floor,0,0).x,0,
                        (lower[i].z+lower[j].z)*.5-d)).normalized()
            def frame(w, h, depth):
                l, u = .5-w, .5+w
                return [lower[i].lerp(lower[j],x).lerp(upper[i].lerp(upper[j],x),t)+normal*depth
                        for x,t in [(l,.5+h),(u,.5+h),(u,.5-h),(l,.5-h)]]
            value = (1.08 if left else .8)*(.97 if floor==base else .84)
            prev = frame(.5,.5,0)
            for w,h,z,col in [(.37,.36,0,(19,17,16)),(.34,.34,2,(29,25,23)),
                              (.31,.32,2,(22,20,19)),(.285,.29,0,(15,12,12)),
                              (.235,.26,0,(26,23,22)),(.21,.24,-3,(36,32,30))]:
                row = frame(w,h,z)
                strip(prev,row,tint(col,value),factors=(.54,.93,1.57,1.17))
                prev = row
            c = (15,16,18) if left else (26,24,22)
            face(prev,[tint(c,v) for v in [.35,.47,1.19,.93]])
            beam(prev[0].lerp(prev[1],.47),prev[3].lerp(prev[2],.47),1.5,(17,16,16))
            beam(lower[i],upper[i],9,(29,27,26) if left else (20,16,14))
            if left and i in (1,2):
                beam(lower[i]+V((4,0,-4)),upper[i]+V((4,0,-4)),1.9,(55,54,52))
            for t in [.08,.93]:
                beam(lower[i].lerp(upper[i],t),lower[i].lerp(upper[i],t+3/(floor-ceiling)),10,(25,22,21))

    for y in [base,middle]:
        rad = (67 if y==base else 71) if left else 77
        band(y-8,radius+5,9,(22,18,17))
        band(y,rad+2,10,(22,19,19),True)
        band(y,rad+2.5,2.4,(49,46,45))
        band(y+8,rad-2,3,(15,13,13))
        band(y+11,radius+6,3,(10,9,9))
        if y == base and left:
            continue

        def rail(t, h):
            rise = h*(1.38 if left else 1.12)
            return locate(y-rise, (rad-6)*sin(t), -(rad-6)*cos(t))

        # N1 and N2 show the upper-right rail behind the projecting lip.
        spans = [(-1.86,-.93),(-.08,1.86)] if left or y==base else [(-1.86,1.86)]
        for start,end in spans:
            n = round((end-start)*9)
            for i in range(n+1):
                t = start+(end-start)*i/n
                main = i%8==0 or i==n
                beam(rail(t,0),rail(t,28 if main else 23),4.3 if main else 2.7,tint((22,19,18),r(.7,1.15)))
                if main:
                    for h in [3,23,27]:
                        beam(rail(t,h),rail(t,h+2),6,(36,31,27))
                if i:
                    beam(rail(t,21.5),rail(t-(end-start)/n,21.5),3.2,(43,39,35))
    if not left:
        for x in [353,488]:
            beam((x,216,60),(x,136,60),7.5,(30,24,17))
            for y,w in [(142,11),(146,9),(211,10)]:
                beam((x,y,60),(x,y+4,60),w,(32,25,18))
        for x,c in [(398,(81,78,73)),(430,(28,29,39)),(462,(137,69,64))]:
            beam((x,136,14),(x,144,14),.9,(16,12,10))
            turned(x,142,14,[(0,1,0),(1,2,.32),(2,2.5,.9),(5,2.7,1.12),
                             (8,2.5,.82),(9,1.8,.61),(10,.4,.26)],c,mat='plain')
    else:
        for x,y in [(151,76),(299,97)]:
            anchor = (160,68,49) if x < 200 else (285,91,49)
            beam(anchor,(x,y+4,39),2.7,(35,28,23))
            beam((x-9,y+4,39),(x+7,y+4,39),2.6,(23,19,16))
            lamp(x,y+14,39,.62,True)
        stone = batches['stone'][1]
        for i in range(first_stone,len(stone)):
            red,green,blue = stone[i]
            stone[i] = (red*.83,green,blue*1.08)
        paint = batches['wood'][1]
        for i in range(first_wood,len(paint)):
            red,green,blue = paint[i]
            paint[i] = (red*.76,green*.91,blue*.99)

    # Folded roof planes with pronounced hip ridges and upturned tips.
    band(crown-3,radius+5,13,(15,12,9),True)
    band(crown+8,radius+9,4,(20,16,13))
    for i in range(8):
        angle = i*pi/4
        def tile(t, rad, h):
            a,b = angle,angle+pi/4
            rise = abs(2*t-1)**3
            return locate(crown+h-rise*12*(rad/76)**3,
                          rad*((1-t)*sin(a)+t*sin(b)), -rad*((1-t)*cos(a)+t*cos(b)))
        for j in range(7):
            t,u = j/7,(j+1)/7
            col = tint((18,18,21),r(.68,1.25))
            for rad,h,rad2,h2 in [(15,-49,39,-35),(39,-35,59,-8),(59,-8,76,1)]:
                a,b = tile(t,rad,h),tile(u,rad,h)
                v,w = tile(t,rad2,h2),tile(u,rad2,h2)
                face([a,b,w,v],col)
                beam(a,v,5 if j==0 else 1.8,tint(col,1.96 if j==0 else 1.4))
            a,b = tile(t,76,1),tile(u,76,1)
            beam(a,b,3.6,(32,31,30))
            face([a,b,tile(u,59,11),tile(t,59,11)],(9,8,9))
        beam(tile(0,69,1),tile(0,79,-4),5,(41,38,33))
        beam(tile(0,75,-4),tile(0,80,-8),2.4,(83,80,68))
        beam(tile(0,70,8),tile(0,59,21),4,(26,22,20))
        if i in [2,6]:
            beam(tile(0,70,7),tile(0,70,17),1.2,(24,18,16))
            lamp(*tile(0,70,28),.54,True)
    band(crown-43,33,6,(28,26,23),True)
    band(crown-50,18,7,(30,29,26),True)


def export():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name,(verts,colors,uvs,tris) in batches.items():
        def p(x,y,d):
            k = 1+d/FOCAL
            return ((x-320)*k/34,d/34,(134+(180-y)*k)/34)
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([p(*v) for v in verts],[],tris)
        uv = mesh.uv_layers.new()
        coords = np.array(uvs,'f')
        coords[:,1] = 1-coords[:,1]
        uv.data.foreach_set('uv',coords[np.ravel(tris)].ravel())
        attr = mesh.color_attributes.new(name='Light',type='FLOAT_COLOR',domain='POINT')
        attr.data.foreach_set('color',np.column_stack([np.asarray(colors,'f')/255,
                                                      np.ones(len(colors),'f')]).ravel())
        mesh.color_attributes.active_color = attr
        mesh.update()
        obj = bpy.data.objects.new(name,mesh)
        bpy.context.collection.objects.link(obj)
    bpy.ops.export_scene.gltf(filepath=str(OUT/'ninja_hideout.glb'),export_format='GLB',
        export_materials='NONE',export_vertex_color='ACTIVE',export_normals=False,
        export_animations=False,
        export_cameras=False,export_lights=False,export_yup=True)


textures()
cliffs()
steps()
crossing()
tower(True)
tower(False)
deck(210,281,179,183,9)
deck(208,292,74,80,11)
deck(379,481,224,224,16)
deck(363,439,134,134,10)
face([(-192,-332,1440),(832,-332,1440),(832,692,1440),(-192,692,1440)],
     (128,128,128),'sky',[(0,0),(1,0),(1,1),(0,1)])
export()
