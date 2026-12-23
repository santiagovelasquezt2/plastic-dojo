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
    wood = 128 + 13*noise(14,4) + 13*noise(210,50) + 14*fibres - 45*np.maximum(0, fibres-1)
    save('timber', 128+.72*(wood-128)+8*np.sin(210*g)-27*knot
         +44*np.maximum(0,noise(58,13)-1.12)-37*np.maximum(0,-fibres-1.25))
    save('rock', 128+11*noise(5)+10*noise(17)+9*noise(48)+8*noise(220))
    # Worn lacquer with patches of chalky oxidation and chips.
    enamel = 128+2*noise(8)+2*noise(24)+2.2*noise(140)
    chips = noise(69,45)+.7*noise(168)
    save('enamel', enamel+31*np.maximum(0,chips-1.35)-24*np.maximum(0,-chips-1.36))
    # Broad swells and sparse short glints, with soft transitions on all
    # three channels. The plane already foreshortens these toward the horizon.
    chop = noise(15,24)
    save('water', np.stack([128+50*noise(11,12), 128+48*chop,
                            95*np.maximum(0, chop+.64*noise(37,52)-.92)], 2))
    u, v = x*1000-180, y*520-260
    haze = noise(12,7)*3+noise(27)*1.9+noise(180)*.6
    stops = [-260,-15,65,104,150,174,194,260]
    rgb = [(68,54,24),(153,113,41),(162,122,38),(158,122,41),(205,174,100),
           (230,210,144),(212,196,123),(171,161,89)]
    sky = np.stack([np.interp(v, stops, c) for c in zip(*rgb)], 2)
    sun = np.exp(-((u-370)/140)**2-((v-128)/102)**2)
    right = np.clip((u-410)/163,0,1)
    sky += sun[:,:,None]*[52,65,91] + right[:,:,None]*[-14,-8,-4]
    sky += np.exp(-((u-143)/95)**2-((v-178)/33)**2)[:,:,None]*[16,18,14]
    sky += np.exp(-((u-225)/42)**2-((v-132)/28)**2)[:,:,None]*[-86,-90,-62]
    sky += np.exp(-((u-194)/86)**2-((v-129)/64)**2)[:,:,None]*[9,7,3]
    sky += np.exp(-((u-232)/88)**2-((v-77)/70)**2)[:,:,None]*[37,40,34]
    sky += np.exp(-((u-45)/76)**2-((v-7)/40)**2)[:,:,None]*[10,4,0]
    sky += np.exp(-((u-95)/123)**2-((v-61)/57)**2)[:,:,None]*[-4,-4,-4]
    sky += np.exp(-((u-397)/42)**2-((v-147)/15)**2)[:,:,None]*[6,5,8]
    # Amber falloff over the shaded saddle between the two eastern ridges.
    dusk = np.exp(-((u-565)/115)**2-((v-144)/44)**2)
    sky -= dusk[:,:,None]*[41,28,34]
    sky -= np.exp(-((u-512)/144)**2-((v+6)/22)**2)[:,:,None]*[16,7,6]
    sky += np.exp(-((u-100)/94)**2-((v-172)/21)**2)[:,:,None]*[4,6,5]
    sky += np.exp(-((u-39)/55)**2-((v-150)/12)**2)[:,:,None]*[17,21,17]
    sky += np.exp(-((u-120)/84)**2-((v-118)/44)**2)[:,:,None]*[12,8,4]
    sky -= np.exp(-((u-30)/58)**2-((v-141)/24)**2)[:,:,None]*[21,15,6]
    sky += np.exp(-((u-397)/41)**2-((v-125)/62)**2)[:,:,None]*[3,6,10]
    sky += np.exp(-((u-56)/78)**2-((v-92)/41)**2)[:,:,None]*[6,5,2]
    sky -= np.exp(-((u-155)/84)**2-((v-184)/41)**2)[:,:,None]*[11,11,6]
    sky -= np.exp(-((u-215)/67)**2-((v-66)/23)**2)[:,:,None]*[17,14,9]
    sky += np.exp(-((u-575)/122)**2-((v-78)/127)**2)[:,:,None]*[6,5,3]
    # Amber falloff behind the lamp. Roll off the overexposed lower sky.
    sky -= np.exp(-((u-430)/68)**2-((v-148)/47)**2)[:,:,None]*[12,14,18]
    glow = np.exp(-((u-424)/24)**2-((v-139)/17)**2)
    low = np.exp(-((u-410)/68)**2-((v-166+.06*(u-410))/10)**2)
    sky += glow[:,:,None]*[9,14,14] - low[:,:,None]*[43,42,30]
    # Side light grazes the mast and fades under the whale's jaw.
    sky += np.exp(-((u+3)/26)**2-((v-153)/46)**2)[:,:,None]*[32,33,26]
    sky += np.exp(-((u-210)/45)**2-((v-91)/26)**2)[:,:,None]*[13,16,13]
    sky -= np.exp(-((u-180)/46)**2-((v-57)/14)**2)[:,:,None]*[20,22,13]
    sky -= np.exp(-((u-464)/27)**2-((v-136)/40)**2)[:,:,None]*[16,16,14]
    sky += np.exp(-((u-397)/49)**2-((v-100)/57)**2)[:,:,None]*[6,9,11]
    sky -= np.exp(-((u-139)/45)**2-((v-77)/32)**2)[:,:,None]*[6,9,6]
    sky += np.exp(-((u-87)/111)**2-((v-142)/74)**2)[:,:,None]*[-1,4,2]
    sky += np.exp(-((u-549)/135)**2-((v-32)/73)**2)[:,:,None]*[-6,-2,2]
    sky += np.exp(-((u-567)/96)**2-((v-123)/38)**2)[:,:,None]*[6,8,1]
    sky += np.exp(-((u-593)/128)**2-((v-9)/20)**2)[:,:,None]*[24,17,7]
    sky -= np.exp(-((u-514)/49)**2-((v-76)/43)**2)[:,:,None]*[14,11,5]
    sky -= np.exp(-((u-152)/61)**2-((v-71)/38)**2)[:,:,None]*[9,7,4]
    sky -= np.exp(-((u-116)/92)**2-((v-185)/15)**2)[:,:,None]*[5,6,7]
    sky -= np.exp(-((u-498)/83)**2-((v-92)/54)**2)[:,:,None]*[12,9,5]
    sky += np.exp(-((u-604)/58)**2-((v-89)/36)**2)[:,:,None]*[8,7,5]
    sky -= np.exp(-((u-75)/36)**2-((v-147)/19)**2)[:,:,None]*[6,7,4]
    save('sky', sky+1.05*haze[:,:,None])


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
    # Continue the sunset around the oblique match camera at the dock edge.
    sky = [(-1470,.13),(-180,0),(820,1),(2100,.85)]
    grid('sky',[[((u,v,0),tex,j,(128,128,128)) for u,tex in sky]
                for j,v in enumerate((-260,260))])
    # Horizontal surface from the horizon to well beyond the near pilings.
    layer(0)
    rows = []
    for j in range(79):
        v = 194.46+j*3
        row = []
        # Beyond the light pools the colour is constant along each row.
        for u in (-1440, -380, -220, -136, *range(-92, 761, 12), 872, 1072, 2080):
            shore = (.26*sin(.023*u)+.28*cos(.041*u))*exp(-j*.6)
            k = 131/(v+shore-180)
            z = (1-k)*38*D
            x = (u-320)*k
            gleam = .96*exp(-((u-136)/82)**2-((v-219)/41)**2)
            sun = .98*exp(-((u-477)/83)**2-((v-348)/24)**2)+.53*exp(-((u-240)/81)**2-((v-342)/26)**2)
            sun += .38*exp(-((u-361)/62)**2-((v-336)/15)**2)
            sun += .52*exp(-((u-536)/42)**2-((v-354)/33)**2)
            sun += .23*exp(-((u-165)/39)**2-((v-327)/17)**2)
            sun += .24*exp(-((u-107)/48)**2-((v-331)/13)**2)
            sun += .36*exp(-((u-266)/48)**2-((v-331)/15)**2)
            shade = .65*exp(-((u-305)/233)**8-((v-307)/18)**2)
            fade = exp(-(v-195)/59)
            bounce = exp(-((u-49)/77)**2-((v-286)/33)**2)
            bounce += 1.62*exp(-((u-119)/35)**2-((v-252)/26)**2)
            # Cool occlusion under the dock, with the golden reflection
            # growing wider toward the viewer. Posts and banks use live rays.
            shade += .21*exp(-((u-314)/204)**8-((v-320)/9)**2)
            gold = exp(-((u-318)/149)**2-((v-346)/23)**2)
            rgb = (38+37*fade+103*gleam+71*sun+21*bounce+11*gold,
                   59+36*fade+95*gleam+68*sun+23*bounce+6*gold,
                   47+6*fade+38*gleam+23*sun+5*bounce)
            color = tuple(a*(1-k*shade) for a,k in zip(rgb,(.82,.78,.52)))
            row.append(((320+x,311,z),x/320,z/310,color))
        rows.append(row)
    grid('water',rows)


def flower(x,y,r,z,brightness):
    # Two interleaved whorls. Each spoon-shaped petal bends away from the
    # disk before cupping forward, so the back row shows between the lobes.
    rod((x+2,y+r*2.7,z-2),(x,y+r*.54,z-3),r*.054,(41,45,20))
    oval((x,y,z-1),(.72*r,.69*r,.16*r),(105,54,65),'enamel',rough=.08)
    count = 19
    for i in range(count):
        a = i*tau/count+.15+.012*sin(i*7.4)
        front = i%2
        reach = r*(1.045+.018*sin(i*4.4)+.016*cos(i*11)-.018*front)
        width = r*(.126+.009*sin(i*8.4))
        shade = brightness*(.94+.055*front+.075*cos(i*4.1))
        curl = r*(.021*sin(i*5.7)+.015)
        rows = []
        for j in range(8):
            t = .5-.5*cos(pi*j/7)
            length = r*.12+(reach-r*.12)*t
            half = width*(.49+.65*t)*sin(pi*t)**.48
            row = []
            for v in range(5):
                q = v*.5-1
                side = q*half+curl*t*t
                lift = .082*front+.076*sin(pi*t)+.081*q*q+.11*t*t
                p = (x+length*cos(a)-side*sin(a), y+.95*length*sin(a)+side*cos(a), z+r*lift)
                light = (.66+.35*t+.20*sin(pi*t)-.14*q*q+.066*q)*shade
                row.append((p,t,v/4,scale((137,81,96),light)))
            rows.append(row)
        grid('enamel',rows)
    def pollen(p,n):
        return scale((161,124,42),brightness*(.94-.17*n.y+.15*n.z+.09*sin(p.x*3+p.y*2)))
    oval((x-.46,y+.25,z+.14*r),(.247*r,.25*r,.16*r),pollen,'enamel',rough=.055,sides=22,rings=9)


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
    layer(6.75)
    profile = [(507,210),(542,181),(572,160),(590,144),(609,128),
               (625,117),(642,106),(655,97),(685,92),(744,124)]
    rows = []
    for j in range(27):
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
            light = (.74+.14*cleft+.13*ledge+rand(-.05,.05))
            light *= .58+.62*exp(-(step/26)**2)
            color = scale((43+6*moss,39+7*moss,30-4*moss),light)
            row.append(((x+5+4*sin(j*.6+i*.19),y+step+rand(-1.4,1.4),z),i/16,j/12,color))
        rows.append(row)
    grid('rock',rows)


def boulder(center,radii,tilt,c,erosion=.076,exponent=.63):
    """Rounded courses of split stone with seams eroded along the bedding."""
    w,h,d = radii
    phase = rand(0,tau)
    rows = []
    def rounded(t):
        return (1 if t>0 else -1)*abs(t)**exponent
    # Reserve the dense contour for large stones on the playing plane.
    sides, rings = (22,11) if max(w,h)>14 and depth> -2 else (14,7)
    for j in range(rings+1):
        b = pi*(j/rings-.5)
        row = []
        for i in range(sides+1):
            a = tau*i/sides
            x,y,z = sin(a)*cos(b),sin(b),cos(a)*cos(b)
            chip = (sin(3*a+phase+2*b)+.79*cos(6*a+phase-4*b)+.47*sin(9*a+6*b))*cos(b)
            ridge = sin(8*b+phase+1.6*x)
            r = 1+erosion*(chip+.43*ridge)
            u = w*(rounded(x)*r+.086*y)
            v = h*(rounded(y)*r+.064*sin(4*x+phase)+.052*chip)
            p = V(center)+V((u*cos(tilt)-v*sin(tilt),v*cos(tilt)+u*sin(tilt),d*rounded(z)*r))
            # Occlusion toward the bed and neighbouring stones, interrupted
            # by lichen along the damp lip and the occasional exposed shard.
            edge = max(0,-y+.16*cos(a)-.22*x)
            moss = max(0,cos(p.x*.28+p.y*.13)+.56*sin(p.z*.75))*edge
            light = (.44+.18*z-.16*x-.28*y+.25*edge**3+.079*chip+.083*ridge)
            light *= .61+.39*max(0,z)**.44
            tint = tuple(vv+moss*k for vv,k in zip(c,(8,11,-4)))
            row.append((p,p.x/34+p.z/87,p.y/28+p.z/74,scale(tint,light)))
        rows.append(row)
    grid('rock',rows)


def slab(outline,z,c,tilt=0):
    """Split slate with a chamfered, chipped edge and an uneven fracture plane."""
    center = sum(map(V,outline), V((0,0)))/len(outline)
    contour = []
    for a,b in zip(outline,outline[1:]+outline[:1]):
        a,b = V(a),V(b)
        side = b-a
        outward = V((side.y,-side.x)).normalized()
        key = max(0,-.85*outward.y-.45*outward.x)
        for t in (0,.33,.71):
            p = a.lerp(b,t)
            contour.append((p+outward*rand(-.42,.42),key,rand(.74,1.21)))
    rows = []
    for inset,d,light in [(0,-10,.28),(0,-2,.53),(.095,-.6,.91),(.17,0,.94),(.72,.54,.83),(1,1,.74)]:
        row = []
        for p,key,flake in contour:
            x,y = p.lerp(center,inset)
            front = z+d+tilt*(x-center.x)
            # Work from the projected break lines at each stone's own depth.
            k = 1-front/(38*D)
            pos = (320+(x-320)*k,180+(y-180)*k,front)
            edge = (1.27 if d==-.6 else .38 if d==0 else .15)*key*flake
            face = .9+.19*(center.y-y)/8+.13*sin(x*.36-y*.17)
            color = scale(c,(light*face+edge)*(.89+.11*flake))
            row.append((pos,x/31+front/80,y/26,color))
        rows.append(row+[row[0]])
    grid('rock',rows)


def retaining_wall():
    layer(1.85)
    # The cap is broken over a pair of tilted courses. The pale slab on the
    # bottom is almost vertical, and the right end beds into dark pilings.
    oval((449,272,-16),(71,40,13),(17,15,14),tilt=-.16,rough=.03)
    for z,level,shape in [
        (2,31,[(382,261),(410,246),(442,253),(462,275),(457,289),(383,290)]),
        (3,29,[(442,236),(483,232),(491,270),(455,277),(434,257)]),
        (5,27,[(443,222),(469,220),(480,225),(473,235),(448,239),(441,232)]),
        (6,39,[(490,222),(508,221),(508,236),(495,240),(490,237)]),
        (7,28,[(475,224),(494,222),(492,245),(482,251),(474,245)]),
        (7,33,[(487,248),(506,242),(505,257),(489,263)]),
        (8,44,[(450,242),(477,237),(475,248),(460,259),(451,255)]),
        (8,35,[(441,263),(454,257),(469,265),(465,278),(448,277)]),
        (8,42,[(387,270),(406,267),(418,281),(394,287),(384,282)]),
        (9,56,[(381,254),(404,243),(410,249),(395,255),(384,263)]),
        (9,68,[(427,230),(441,229),(444,236),(440,243),(431,241)]),
        (11,53,[(394,256),(405,249),(410,263),(402,270),(392,272)]),
        (12,52,[(410,255),(431,249),(437,257),(429,263),(415,266)]),
        (13,76,[(416,268),(438,263),(445,268),(447,280),(421,284)]),
        (14,56,[(429,242),(451,247),(451,256),(435,252)]),
        (16,67,[(406,243),(425,236),(430,247),(427,251),(411,255)]),
        (17,53,[(403,282),(406,278),(415,280),(417,285)])]:
        slab(shape,z,(level,level*.93,level*.86),.13*sin(z))
    for x,y,dx in [(382,254,11),(403,241,13),(447,232,6),(484,225,4)]:
        beam((x,y,18),(x+dx,284,18),2.6,3,worn((22,19,17)))
    for x in (465,471,477):
        beam((x,265,19),(x+.2,283,19),4.4,3,worn((53,43,34)))
    beam((464,264,19),(477,261,19),2.1,3,worn((73,67,59)))
    for x,y,w in [(429,230,8),(411,245,13),(433,243,13),(420,265,14),(487,225,8),(469,261,7)]:
        rod((x,y,20),(x+w,y-1.7,20),.51,(105,96,82),'rock',end=.12,sides=5)


def guardian():
    # The lion faces out to starboard. Keep both front paws on a projecting
    # plinth clear of the rock, including from the oblique water-entry view.
    layer(-1.82)
    def stone(p,n):
        lichen = .10*sin(.65*p.x+.26*p.y)+.063*cos(1.06*p.z-p.y*.71)
        light = .72-.28*n.y+.21*n.z+.20*n.x+lichen
        shade = .44+.49*exp(-((p.y-291)/11)**2)
        return scale((91,82,67),light*shade)
    dark = (27,24,21)
    boulder((89,321,-3),(25,6.5,11),-.055,(67,59,45))
    sweep([(89,322,1,20),(89,317,1,23),(90,314,1,22),(90,312,1,17)],
          (84,74,58),sides=20,rough=.056,flatten=.46)
    oval((87,305,0),(14,11,8),dark,rough=.096)
    oval((94,296,3),(10.7,10.1,8),stone,rough=.062)
    for side in (-1,1):
        x = 94+side*8
        oval((x,290,5),(3.1,3.5,3),stone,tilt=side*.55)
        for i in range(3):
            oval((x+side*(1+i%2),295+4*i,5),(3.3,3.4,3.5),stone,rough=.11)
        oval((x,309,6),(3.5,6.5,4),stone,tilt=-side*.37)
        oval((x+side,313,8),(5,2.6,4),stone,rough=.074)
        oval((97+side*4.7,296,11),(2.73,1.89,1.4),dark)
        rod((96+side,294,11),(96+side*7,292,10),1.95,stone,'rock')
        oval((99+side*3,300,11),(4.8,3.1,3.6),worn((68,62,52)),rough=.08)
    oval((99,304,11),(7,2.2,3),(19,16,14))
    oval((98,306,11),(6.1,1.8,2),stone)
    oval((101,299,14),(2.63,1.74,1.43),dark)


def shores():
    layer(10)
    # Sun haze clings to the upper slope behind the lantern.
    def far_bank(p,n):
        edge = exp(-((p.y-162)/5.2)**2-((p.x-409)/68)**2)
        return tuple(a+b*edge for a,b in zip(paint((56,47,36),p,n),(43,34,22)))
    oval((465,211.4,-7),(182,49,26),far_bank,rough=.086,sides=48,rings=22)
    sweep([(118,223,0,.44),(125,222,0,5),(135,219,0,9),(141,215,0,13),
           (162,211,0,15),(184,206,0,19),(205,209,0,22),(250,217,0,22)],
          (75,67,39),rough=.119,sides=20)
    # A continuous crest, mottled ledges and a recessed landing. Keep the
    # timber inside the mountain silhouette as the camera moves along the lane.
    rows = []
    for j in range(27):
        row = []
        for i in range(64):
            x = 443+i*2.39
            top = 107+(.0149 if x<510 else .014)*(x-510)**2
            top += 3.7*exp(-((x-451)/15)**2)
            top += .83*sin(x*.156)+.46*cos(x*.41)
            y = top+j*6
            flute = sin(x*.35+y*.068)+.55*sin(x*.96-y*.02)+.36*sin(.61*y-.43*x)
            relief = 4.1*flute+2*sin(y*.43)+2*sin(y*.15-x*.17)
            z = 24+.24*j+min(1,j*.5)*relief
            edge = (1-.41*min(j/14,1))*(1-.46*max(0,min(1,(x-520)/32)))
            rim = .21*exp(-((y-top)/11)**2)
            tone = .97+rim+.153*flute+.133*cos(.19*y+.04*x)+rand(-.17,.17)
            tone *= 1-.15*exp(-((x-488)/16)**2-((y-171)/26)**2)
            row.append(((x-1.7*sin(j*.28),y,z),i/26,j/9,scale((80,72,47),edge*tone)))
        rows.append(row)
    grid('rock',rows)
    for y in (159,196):
        beam((462,y,39),(510,y+2,39),4,4,(35,30,24))
    for x in (469,484,500):
        beam((x,148+.36*(500-x),38),(x-3,209,38),4.1,4,(31,27,22))
    for x in (469,485):
        sweep([(x-3,176,39,1.4),(x,162,39,1.9),(x+7,157,39,2.1),
               (x+13,162,39,2),(x+14,181,39,1.6)],(43,35,27),'timber')
    beam((463,154,42),(482,135,42),3,4,(53,46,31))
    oval((537,106,14),(5.7,5.8,3),(101,62,59),'enamel')
    oval((515,102,11),(6,5,3),(126,73,56),'enamel')
    layer(6)
    oval((171,252,3),(35,33,20),(53,48,26),rough=.1)
    # This distant bloom is largely eclipsed by the awning in W1.
    oval((176,195,4),(8,6,4),(118,68,72),'enamel')
    bluff()
    layer(5.69)
    flower(642,190,15,0,.63)
    layer(6.55)
    flower(450,198,13.5,0,.78)
    retaining_wall()
    layer(-.94)
    # A weathered rock cap on the left. Broken strata continue down to the
    # water instead of ending in a straight beam over the guardian.
    boulder((80,287,-2),(28,29,21),.02,(66,59,39),.05)
    for x,y,w,h,z,a in [(86,262,22,10,10,-.08),(69,279,14,22,17,.28),
                         (98,278,10,16,13,-.26),(72,303,14,15,16,.15),
                         (98,305,19,15,14,.22),(92,284,13,16,19,-.15)]:
        boulder((x,y,z),(w,h,10),a,scale((98,84,56),1-.011*(y-263)))
    sweep([(62,256,15,.5),(74,253,15,1.5),(89,252,15,1.7),
           (101,251,14,1.4),(108,254,14,.43)],worn((130,112,72)),'rock',rough=.11)
    slab([(54,270),(62,259),(74,257),(65,280),(55,293)],28,(48,46,27))
    slab([(68,263),(103,258),(99,262),(91,273),(71,279)],27,(63,54,36))
    slab([(78,275),(98,271),(91,294),(73,297)],28,(45,43,26))
    beam((61,302,26),(71,257,23),3,4,(33,27,22))
    beam((108,262,22),(117,287,25),2.5,4,worn((71,56,36)))
    guardian()
    layer(.15)
    oval((542,278,-31),(32,47,18),(25,24,21),rough=.12)
    # Flooded ledges and dark moving parallax on the front bank. Overlap
    # the low skirts so the relief breaks up the crest, not the waterline.
    for x,y,w,h,angle in [(562,308,34,37,.3),(586,306,36,40,-.28),
                          (619,316,38,56,.37),(653,277,43,66,.41),
                          (662,337,58,50,.25)]:
        layer(-2.55-.014*(x-546))
        boulder((x,y,0),(w,h,23),angle,(39,37,32),.096,.72)
        boulder((x+1,y+13,-17),(w+1,h-6,17),.31,(34,32,27),.045)
        for i in range(3):
            boulder((x+rand(-w*.71,w*.63),y-h+rand(0,13),6),
                    (rand(6,14),rand(9,18),12),angle,(48,45,36),.113)
    # A separate rounded toe submerges beneath the east piling. Its mossy
    # rim catches the sky while the lower skirt lies in the pier shadow.
    layer(-2.63)
    boulder((546,306,0),(35,39,15),.29,(34,33,26),.046,.90)
    boulder((549,316,-8),(36,30,17),.30,(31,29,23),.03,.81)
    layer(-2.03)
    flower(561.5,235,22.9,0,.995)
    layer(-4.55)
    for x,y,w,h in [(107,359,21,15),(124,358,14,16),(147,368,26,15),(144,348,3,9)]:
        boulder((x,y,0),(w,h,12),.17,(52,48,33),.16)
    for i in range(8):
        boulder((rand(94,137),rand(348,359),9),(rand(3,9),rand(3,9),6),
                rand(-.54,.63),scale((78,68,47),rand(.54,1.3)),.15)


def dock():
    layer(0)
    beam((117,296,18),(503,296,18),12,14,(35,26,23))
    beam((108,286,-24),(511,286,-24),3.5,4,(66,47,33))
    cuts = [111+i*395/35+(1.64*sin(1.44*i)+1.48)*sin(i*pi/35) for i in range(36)]
    for i,(left,right) in enumerate(zip(cuts,cuts[1:])):
        x = (left+right)/2
        def board(p,n):
            key = 1+.14*cos((p.x-169)/63)-.16*exp(-((p.x-495)/42)**2)
            seam = abs(p.x-x)/5.24
            edge = max(0,-.68*n.x-.73*n.y)**10
            light = .40-.66*n.y-.13*n.z+.48*edge
            return scale((108,84,61),key*t*light*(1-.16*seam)*(.96+.133*sin(.46*p.x+.15*p.z)))
        t = rand(.86,1.11)
        end = V((x+rand(-1.48,1.48),289+rand(-.61,.61),rand(36,43)))
        width = right-left-rand(.68,1.23)
        # A shallow camber, varying mitres and small gaps between boards.
        start = V((x,289,-25))
        middle = start.lerp(end,.63)+V((.31*sin(i*3.7),-.41-.26*sin(i),0))
        bevel = rand(.93,1.73)
        beam(start,middle,width,4,board,bevel=bevel)
        beam(middle,end,width,4,board,bevel=bevel)
        # Broken strips of raw wood on the leading bevel.
        for j in range(i%3):
            start = end+V((rand(-.43,.08)*width,-1.98,-.51))
            rod(start,start+V((rand(.14,.39)*width,.05,-.16)),.30,
                scale((155,123,88),rand(.67,1.04)),end=.11,sides=5)
    # Anchor each irregular span behind the pilings at the brace depth.
    for x,y,u,v,bow in [(107,304,239,301,-.29),(230,303,309,306,.37),
                         (297,300,406,304,.79),(395,304,492,302,-.69)]:
        path = []
        for j in range(8):
            t = j/7
            path.append((320+(x+(u-x)*t-320)*.94,y+(v-y)*t+bow*sin(pi*t)+rand(-.38,.38),
                         34+sin(5*t),rand(2.07,2.7)))
        sweep(path,worn((58,46,36)),'timber',8,rough=.09)
    for x,lean,top in [(143,-3.5,274),(235,-1.2,279),(302,-1.6,278),(402,1.8,281),(490,1,280)]:
        u = 320+(x-320)*.937
        def pile(p,n):
            # Wet timber darkens and picks up the water colour near the base.
            fade = max(0,min(1,(p.y-300)/11))
            light = 1.0-.26*n.x+.16*n.z+.08*sin(1.7*p.x+.38*p.y)
            return tuple(a*light*(1-fade)+b*fade for a,b in zip((37,28,23),(20,25,20)))
        sweep([(u-.4,top,36,4.7),(u,top+3,36,5.15),(u+.68*lean,294,36,4.45),
               (u+lean,303,36,4.5),(u+lean,312,36,4.2)],pile,'timber',9,rough=.065)
        oval((u-.4,top,36),(4.7,.9,4.6),worn((56,42,31)),'timber',.08,rough=.054)
        sweep([(u-3,top+3,40,.76),(u+lean-3,302,40,.51),(u+lean-2,308,40,.1)],
              worn((63,49,34)),'timber',6)
    # Suspended boards. Leave the exact standing plane through each centre.
    pole_depth = .78
    right_pole = (528.4,49,501.4,293)
    shelves = [(10,87,151,6,(162,126,69),.05),
               (259,383,187,6,(113,93,59),.134),
               (463,532,215,6,(92,73,48),.22),
               (466,536,112,6,(83,60,41),.04)]
    for a,b,y,count,wood,tilt in shelves:
        right = a > 450
        lower = right and y == 215
        balcony = y == 187
        slope = .061 if lower else (.037 if balcony else -.044)
        if lower:
            # The lower board ends hang below the standing line.
            a += 2
            b -= 3
            y += .32
            beam((b-12,y+3,-4),(b+5,y+4,-4),4,11,worn(wood))
        left = y == 151
        if left:
            a += 6
            b -= 6
            y -= 1.1
        if y == 112:
            a += 4
            b -= 4
        w = (b-a)/count
        under = (93,72,40) if left else (40,32,24)
        if balcony:
            y += .93
        if not balcony:
            beam((a+8,y+4-26*slope,-6),(b-8,y+4+26*slope,-6),2.6 if right else 4,12,worn(under))
        if right:
            # Convert the post anchor from its projected layer to dock units.
            x0,y0,x1,y1 = right_pole
            joint = y+(12 if lower else 10)
            post = x0+(x1-x0)*(joint-y0)/(y1-y0)
            k = 1+pole_depth/D
            anchor = (320+(post-320)*k,180+(joint-180)*k,-38*pole_depth)
            for tip in (a+11,b-7):
                beam(anchor,(tip,y+4,-9),2.8 if lower else 2.1,4,worn((37,30,21)))
            beam((a+4,y+4-29*slope,1),(b-4,y+4+29*slope,1),3,4,worn((48,36,24)))
        for i in range(count):
            x = a+(i+.5)*w
            t = rand(.9,1.12)
            front = rand(9,16)
            color = scale(wood,t*(.74 if lower else .99 if balcony else 1))
            row = y+1.7+slope*(x-(a+b)/2) - (1.8 if left else 0)
            gap = 2.71 if lower else (.76 if balcony else 1.28)
            beam((x,row-15*tilt,-15),(x+rand(-1.3,1.3),row+front*tilt+rand(-.39,.39),front),
                 w-gap,2.39 if right or left else 3.2,worn(color) if right else color)
    layer(pole_depth)
    for x,y,u,v,c,r in [(16,73,63,295,(74,60,33),6.02),(*right_pole,(60,47,32),5.76)]:
        def pole(p,n):
            g = .91-.33*n.x+.15*n.z-.42*(p.y-y)/(v-y)+.085*sin(1.47*p.x-.21*p.y)
            if x>450:
                g *= 1-.56*min(1,max(0,(p.y-90)/45))
                g += .32*max(0,-.78*n.x+.62*n.z)**18
            return scale(c,g+.36*max(0,-.93*n.x+.36*n.z)**12)
        sweep([(x+(u-x)*t+.49*sin(11*t),y+(v-y)*t,0,r+.52*t+.2*cos(14*t))
               for t in (0,.14,.25,.39,.6,.81,1)],pole,'timber',18,rough=.042)
        oval((x,y,0),(r,1.8,r),c,'timber',.2)
    rod((521.5,115,0),(518.5,142,0),6.3,(14,13,15),end=6.5)
    for y in (128,145,162,255):
        x = 16+(y-73)*.212
        r = 10.6 if y<150 else 7.45
        rod((x-1,y-3,0),(x,y+2,0),r,worn((84,63,35)))
    # Two heavy, loose turns take the strain of the projecting guy.
    for i,y in enumerate((133,140,255)):
        x = 16+(y-73)*.212
        sweep([(x+8.4*cos(t),y-1.3*cos(t)+1.52*sin(t+i),8.3*sin(t),1.62+.18*sin(2*t+4*i))
               for t in (j*tau/22 for j in range(23))],
              worn((146,124,75) if i<2 else (72,56,32)),'timber',9)
    # Terminate the port line on the projecting tip of the roof.
    k = (1+2.8/D)/(1+pole_depth/D)
    rod((31,141.5,7),(320-108*k,180-94*k,(pole_depth-2.8)/unit),1.36,lambda p,n: scale((247,209,121),.67-.84*n.y+.12*n.z))
    layer(2.8)
    # Attach the far end to the leaning pole in its own depth plane.
    post_x = right_pole[0]-27*(171-49)/244
    k = (1+pole_depth/D)/(1+depth/D)
    start = V((402,101,0))
    end = V((320+(post_x-320)*k,180-9*k,(depth-pole_depth)/unit))
    wire = []
    for i in range(13):
        t = i/12
        p = start.lerp(end,t)
        p.y += 1.2*sin(pi*t)
        wire.append((*p,1.42-.83*t))
    # Haze lets the background show through the distant cable.
    sweep(wire,(107,90,55),'wire',7)


def wheel():
    # Behind the balcony the upper rim recedes into the overhang. Use
    # segmented cambers so the wet catchlight breaks at the timber joints.
    layer(2.13)
    cx,cy = 328,247
    def point(a,r,z):
        return (cx+.938*r*cos(a),cy+.938*r*sin(a),z)
    def wet_oak(p,n):
        glint = max(0,-.65*n.y+.74*n.x+.25*n.z)**19
        edge = max(0,-.56*n.x-.79*n.y+.25*n.z)**12
        light = min(1,max(0,(p.y-202+.07*(p.x-cx))/34))
        ao = (.30+.70*light)*(1-.40*exp(-((p.y-260+.31*(p.x-295))/11)**2))
        grain = .10*sin(p.y*.62+p.x*.49)+.11*cos(p.x*2.1-.66*p.y)
        return scale((50,45,40),ao*(.75-.21*n.y+.11*n.z+grain+glint*.94+edge*.58))
    for radius,thick,z in [(53.4,6.2,0),(12.4,2.9,6)]:
        sweep([(*point(tau*i/88,radius,z),thick) for i in range(89)],
              lambda p,n: scale(wet_oak(p,n),.81),'timber',12,rough=.028)
    for i in range(10):
        a = .015+i*tau/10
        sweep([(*point(a,r,0),w) for r,w in [(7,5.6),(18,4.52),(36,4.9),(52,5.34)]],
              wet_oak,'timber',9,rough=.075)
        beam(point(a-.28,54,4),point(a+.28,54,4),9.6,3,wet_oak,bevel=1.19)
        oval(point(a,52,5.79),(1.26,1.28,1),worn((64,57,50)),'enamel')
        oval(point(a,16,4),(1.18,1.18,1.2),worn(scale((86,81,67),.73+.26*sin(4*a))),'enamel')
        for r in (26,37):
            rod(point(a,r,4),point(a+.014,r+7,4),.47,wet_oak,'timber',end=.12)
    oval((cx,cy,4),(10.1,10.1,4),wet_oak,'timber')
    sweep([(*point(-.89+i*.033,58,7),.49*sin(i*pi/13)+.04) for i in range(14)],
          (139,130,108),'enamel',7)
    layer(1.93)
    for i in range(9):
        oval((297+rand(0,64),rand(261,282),5),(12,9,6),(44,37,33),rough=.21)
    # Fallen scree spilling below the wheel between the frame legs.
    for x,y,w,h in [(295,277,9,12),(305,269,10,13),(314,278,8,11),(329,274,9,10),(342,270,10,9),(354,266,7,10),
                    (345,283,12,6),(362,276,8,12),(328,284,8,7)]:
        boulder((x,y,15),(w,h,7),.42*sin(x),(68,62,56))
    # Splintered crossbar with a dark underside, split grain and iron dogs.
    for i in range(7):
        x,y = rand(304,359),rand(270,280)
        boulder((x,y,10),(rand(6,12),8,6),rand(-.7,.7),(49,43,37))
    beam((296,263,20),(369,242,21),18,12,worn((41,33,29)),bevel=1.8)
    beam((298,257,22),(331,248,21),12,11,worn((55,47,41)),bevel=1.6)
    beam((329,248,21),(368,237,22),13,11,worn((50,42,37)),bevel=1.9)
    for i in range(14):
        x = rand(300,353)
        y = 262-.32*(x-300)+rand(-8,7)
        sweep([(x,y,27.8,.08),(x+6,y-2,28,rand(.22,.65)),
               (x+rand(9,16),y-4,27.8,.12)],(21,17,15) if i%3 else (85,68,49),'timber',5)
    sweep([(298,251,27,.18),(316,246,27,.53),(336,240,27,.68),(352,236,27,.3),
           (365,232,27,.13)],worn((93,77,65)),'timber',6)
    for x,y,dx in [(300,254,9),(366,228,11)]:
        beam((x,y,23),(x+dx,290,23),8.2,8,worn((43,36,32)),bevel=1.5)
        beam((x-3,y+5,26),(x+dx-2,284,27),1.6,2,worn((53,45,39)))
        beam((x-4,y+8,27),(x+6,y+5,27),3.6,2,(28,24,23),'enamel')
        oval((x+1,y+7,28),(1.25,1.25,1),(88,76,62),'enamel')
    layer(.55)
    beam((262,188,-3),(382,192,-3),2,9,worn((43,34,23)))
    for x in (267,375):
        beam((x,188,0),(x+rand(-3,3),288,0),4.4,5,(40,28,22))


def stained_face(origin,across,down,nx,ny,finish,weathering=.6):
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
            stain = .105*cos(37*u+5*v)+.10*sin(23*v-19*u)+.24*grit
            wear = max(0,grit-.87)*4.4
            row.append((p,u,v,scale(finish(u,v),1+weathering*(stain+wear))))
        rows.append(row)
    grid('enamel',rows)


def letters():
    # Raised strokes on the weathered fascia.
    strokes = {
        'R': ['08005061635404','3468'],
        'E': ['60000868','0454'], 'S':['601001031454676808'],
        'T':['0060','3038'], 'A':['083068','1555'],
        'U':['000628486660'],'N':['08006860']
    }
    # The two fine U-straps cross the wider spaces after R and before T.
    # Give the cast face a broken rolled edge above a very shallow shadow.
    starts = (180.8,189.0,195.6,202.1,208.4,215.1,221.8,228.5,235.0,243.0)
    for i,letter in enumerate('RESTAURANT'):
        def emboss(p,n):
            flake = sin(.99*p.x+.76*p.y)*cos(1.8*p.y-.37*p.x)
            west = exp(-((p.x-184)/22)**2)
            worn_end = .157*exp(-((p.x-242)/11)**2)
            return scale((146,122,94),.74+.12*west-.37*n.y+.35*flake+.067*sin(i*8)-worn_end)
        for line in strokes[letter]:
            path = []
            for j in range(0,len(line),2):
                u = starts[i]+int(line[j])*.81+.43*(.5-int(line[j+1])/8)
                v = 152.1+int(line[j+1])*.91-(u-178)*.048+.53*sin(i*2.5)
                path.append(V((u,v,9.24,rand(.74,.96))))
            raised = []
            for a,b in zip(path,path[1:]):
                steps = max(1,round((b.xyz-a.xyz).length/.8))
                for k in range(steps):
                    point = a.lerp(b,k/steps)
                    point.w *= rand(.68,1.13)
                    point.y += .19*sin(point.x*1.53+point.y*.8)
                    raised.append(point)
            raised.append(path[-1])
            sweep([(x+.19,y+.51,8.5,r*1.19) for x,y,z,r in raised],
                  (78,62,46),'enamel',5,flatten=.63)
            sweep(raised,emboss,'enamel',6,flatten=.72)


def store():
    layer(3.35)
    beam((175,230,-14),(272,230,-14),115,20,(26,19,17))
    for i in range(12):
        x = 179+i*7.7
        plank = scale((79,59,46),rand(.68,1.06))
        def wall(p,n):
            shade = .27+.73*min(1,max(0,(p.y-190)/24))
            if p.x>239:
                shade *= 1-.46*exp(-((p.y-225+(p.x-248)*1.4)/13)**2)
            return scale(plank,shade*(.82+.21*n.z))
        lean = rand(-1,1)
        for a,b in [(186,192),(192,211),(211,236),(236,266)]:
            beam((x+lean*(a-186)/80,a,0),(x+lean*(b-186)/80,b,0),7.35,5,wall)
    # One solid recessed door leaf. The top lintel shades the panel.
    def door(p,n):
        light = .58+.38*min(1,max(0,(p.y-202)/15))
        return scale((63,46,35),light*(.81+.17*n.z-.16*n.x))
    for a,b in [(199,213),(213,244)]:
        beam((220,a,5),(220,b,5),27,4,door)
    for x in (207,234):
        beam((x,198,8),(x,245,8),3.1,3,(63,44,32))
    beam((206,202,9),(236,202,9),4,3,(37,26,21))
    for x in (210,220,230):
        beam((x,205,8),(x-.4,241,8),1.1,1.2,worn((48,34,26)))
    for y in (206,235):
        beam((210,y,8),(230,y,8),1.5,1.5,worn((53,39,29)))
    beam((225,222,9),(225,227,9),2,2,(45,35,26),'enamel')
    oval((224,224,11),(1.42,1.18,1),worn((81,65,45)),'enamel')
    for y in (242,250,278):
        beam((176,y,9),(265,y,9),6,6,(48,34,27))
    # Through the gap on the port side, W3 shows a slim post and canopy.
    beam((166,207,10),(167,257,10),3.6,3,worn((45,31,20)))
    beam((164,206,9),(184,202,8),2.4,4,worn((51,40,27)))
    beam((172,215,12),(172,250,12),2.4,3,(34,26,17))
    for i in range(5):
        x = 154+4.3*sin(i*1.36)
        sweep([(158,243,16,.38),(x,235+sin(i)*3,17,1.35),(x+2*cos(i),231+i,18,.13)],
              worn((74,77,43)),'rock',6)
    beam((137,263,-1),(193,263,-1),12,20,(117,92,56))
    for x in (177,263):
        beam((x,203,4),(x,275,4),3,3,(34,23,16))
    for x,y,grade in [(197,267,.91),(241,265,1)]:
        def step(p,n):
            t = .67-.22*n.y+.19*n.z+.14*cos(p.x*.12)-.27*max(0,(p.y-y)/10)
            return scale((87,69,53),t*grade)
        beam((x-22,y,18),(x+21,y-.6,18),19,11,step,'rock',2)
        beam((x-22,y+7,23),(x+21,y+6,23),3,2,(47,36,29))
    # Low chest behind the step. Uneven bands wrap the curved lid.
    beam((204,253,22),(233,252,22),10,8,worn((64,42,31)))
    beam((202,249,22),(234,248,22),3.1,9,worn((75,54,39)))
    for x in (206,230):
        sweep([(x,247,18,.84),(x,247,26,1.31),(x+.35,256,27,1)],
              worn((39,32,27)),'enamel')
    beam((218,249,27),(218,253,27),3.7,1,worn((87,72,49)),'enamel')
    for i in range(6):
        oval((191+i*9,257+sin(i),18),(4,1.6,3),worn((49,39,31)),rough=.24)
    for i in range(7):
        rod((161+4*i,251,3),(161+4*i,256,3),2,(56,43,26))
    # Two tubs and the pale green bottle by the door (W3).
    for x in (196,245):
        sweep([(x,256,13,6),(x-.6,249,13,7.5),(x+.2,243,13,8)],
              worn((72,55,42)),'timber',12,rough=.09)
        for y in (246,253):
            rod((x,y,13),(x,y+1.6,13),8,(36,29,26),'enamel')
    for x,y,a in [(207,252,-.31),(218,252,.03),(252,253,-.67),(171,250,-.61)]:
        oval((x,y,25),(3.8,1.22,1.5),worn((109,98,73)),tilt=a,rough=.14,sides=8,rings=4)
    # Olive glass with a short neck and a white shoulder glint.
    def bottle(p,n):
        band = max(0,.38*n.x+.92*n.z)**21
        edge = max(0,-n.x)**8
        through = .43+.18*n.z+.83*band+.47*edge+.11*sin(.64*p.y)
        return scale((113,111,77),through*(.72+.28*min(1,(242-p.y)/7)))
    sweep([(197,241,14,4),(197,239,14,5.9),(197,232,14,6.25),(197,229,14,4.85),
           (197,226,14,2.4),(197,219,14,2.1),(197,217,14,2.6)],bottle,'enamel',18)
    oval((198.8,230,19.7),(1.06,2.5,.93),(255,252,223),'enamel',-.28)
    rod((197,217,14),(197,219,14),2.6,(88,81,48),'enamel')
    rod((196,242,13),(196,244,13),7.96,worn((70,57,43)),'timber')
    # Battered pot with a flared rim, loop handle and pale chipped glaze.
    def ceramic(p,n):
        wear = .20*cos(p.x*1.9-p.y)*sin(p.z*2.3)+.18*sin(p.y*3.4+p.x)
        return scale((107,90,67),.80-.29*n.y+.33*n.x+wear)
    sweep([(247,243,16,4.6),(247,240,16,6.35),(247,235,16,6.75),
           (247,233.5,16,7.7),(247,233.5,16,6.1),(247,236,16,5.7)],ceramic,'enamel',16,.05)
    for x,a in [(242,-.68),(252,.81)]:
        oval((x,234,20),(1.95,4.65,2.23),worn((101,94,74)),'enamel',a)
    rod((242,236,22),(248,239,23),.58,(157,147,111),'enamel')
    sweep([(252,237,17,.87),(256,236,17,.96),(257,240,17,.93),
           (251,242,17,.84)],(110,91,74),'enamel')
    rod((246,242,16),(246,244,16),8.2,worn((101,83,65)),'timber')
    for x,y,w in [(159,247,5),(178,245,6)]:
        sweep([(x,257,11,w-.5),(x+1,y+6,11,w+1),(x-2,y-4,11,w-.5)],
              worn((52,41,27)),'timber',13,rough=.11)
        oval((x-2,y-4,11),(w-.5,1.5,w),(36,27,18),'timber')
        for row in (y-3,y+2,253):
            rod((x-1,row,11),(x-1,row+1.34,11),w+.78,worn((49,42,35)),'enamel')
    beam((163,254,18),(175,254,18),6,6,worn((70,57,39)))
    beam((202,253,17),(237,253,17),2.5,6,worn((71,55,38)))
    beam((218,237,12),(219,245,12),4,4,worn((68,47,32)))
    # Closely spaced glazed tiles with hollow ends and a narrow drip edge.
    beam((173,188,6),(263,188,6),3,15,(28,19,17))
    for i in range(12):
        x = 179+i*7.18+rand(-.48,.48)
        tip = 185.5+rand(-1.31,1.31)
        rod((x+6,170,-4),(x,tip,14),4.15,scale((44,36,32),rand(.73,1.24)),end=3.61)
        sweep([(x-2.8,tip,15,.27),(x-1,tip+1,16,.68),(x+1.5,tip+.7,16,.61),
               (x+2.7,tip-.24,15,.21)],worn((111,93,63)),'timber',5)
        oval((x,tip,14.8),(2.65,1.48,1.51),(22,17,16),'timber')
        rod((x+1,tip-2,17),(x+4,tip-7,12),.87,worn((84,67,53)),end=.35)
    beam((174,188,17),(262,187,17),2.1,2,(61,43,34))
    beam((173,172,-10),(260,172,-10),25,6,(30,20,13))
    layer(2.95)
    # An oxidised plate and worn relief, with a half-round crest above it.
    def dome(p,n):
        spec = max(0,.89*n.z-.39*n.x-.26*n.y)**42
        glare = exp(-((p.x-205)/10)**4)
        return scale((109,88,62),.55-.48*n.x-.12*n.y+.33*spec+.43*glare+.13*sin(p.x*1.21-p.y)*sin(2.19*p.y))
    oval((215,144,0),(26,17.9,5),dome,'enamel',sides=48,rings=20)
    for radius,z,c in [(1.8,4,(91,72,49)),(.95,6.14,(165,141,104))]:
        sweep([(215-24*cos(t),144-17.5*sin(t)+.22*sin(17*t),z,radius*(.91+.22*sin(21*t)))
               for t in (j*pi/28 for j in range(29))],
              lambda p,n: scale(c,.77-.45*(p.x-215)/24-.17*n.y+.18*cos(p.x*1.2)*sin(p.y*3)),'enamel',8)
    # Faded fish and curling waves in the arch above the lettering.
    def crest(p,n):
        return scale((138,111,76),.83-.26*(p.x-213)/23+.31*cos(p.x*1.5-p.y*.68))
    for path in [[(207,139,.2),(211,135,.77),(215,134,.74),(221,136,.58),(225,133,.13)],
                 [(207,139,.13),(211,140,.64),(217,139,.83),(221,136,.38),(225,138,.13)],
                 [(212,135,.23),(214,131,.78),(219,134,.09)]]:
        sweep([(x,y,5.4,r) for x,y,r in path],crest,'enamel',8,flatten=.47)
    oval((214.5,136.7,5.35),(5.1,1.9,.56),crest,'enamel',-.31,rough=.16,sides=15)
    oval((211,137,6.1),(.9,.76,.37),(82,62,41),'enamel')
    for x in (195,206,217,228,239,250):
        sweep([(x-4,144-.05*(x-190),8.5,.41),(x,142-.05*(x-190),8.5,.63),
               (x+4,144-.05*(x-190),8.5,.28)],crest,'enamel',7)
    def fascia(u,v):
        wash = .87+.65*exp(-(u/.32)**2)-.18*v
        glint = .27*exp(-((u-.52)/.24)**2-((v-.14)/.24)**2)
        stain = .06*sin(17*u+4*v)*cos(7*v-4*u)+.061*cos(12*u+3*v)
        return scale((87,68,51),wash+glint+stain+.049*sin(v*71))
    for y in (148,156,164):
        beam((173,y,4),(256,y-4,4),8,7,(59,44,34))
    stained_face((173,144,7.65),(83,-4,0),(0,24.8,0),63,24,fascia,.51)
    # Scalloped chips of pale primer cluster along the upper edge and
    # on the crest. Vary the position independently of the dock grain.
    chip = random.Random(27).uniform
    for i in range(86):
        x = chip(190,253)
        y = 144-.049*(x-174)+chip(-.74,3.51)
        z = 8.6
        if i%4==0:
            x = chip(201,224)
            y = chip(131,140)
            z = 6.3
        if i%5==0:
            y,z = chip(148,161),8.7
        width = chip(.15,1.06)
        grid('enamel',[[((x+u*width,y+v*width*.68+u*.24,z),u,v,
                         scale((199,178,137),chip(.43,1.03))) for u in (-1,1)] for v in (-1,1)])
    for y in (144,167.1):
        beam((174,y,8),(256,y-4,8),1.21,1.55,worn((148,124,89)))
    for x in (175,254):
        y = 144-(x-174)*.048
        beam((x,y,8),(x+.8,y+25,8),1.28,1.63,worn((112,90,61)))
    beam((174,169,7),(255,165,7),1.8,2,(63,47,32),'enamel')
    rod((177,167.1,9),(252,163.6,9),.76,(193,170,131),'enamel')
    for x in (187.0,241.3):
        y = 144-.048*(x-174)
        steel = (187,155,108) if x<200 else (62,48,34)
        sweep([(x-1,y-4,4,.79),(x-.5,y-5,10,.73),(x,y-3,11,.88),
               (x+.33,y+27,11,.84),(x+1,y+31,8,.76),(x+1.25,y+33,4,.55)],
              worn(steel),'enamel',9)
        for v in (y-3,y+1,y+24):
            oval((x,v,11),(.91,.87,.71),worn(steel),'enamel')
    sweep([(230,134,3,.61),(236,128,1,.6),(245,113,-1,.7)],(77,59,40),'enamel')
    # Flaked patches follow the rim where the original paint has lifted.
    for i in range(21):
        x = rand(192,253)
        y = (144 if i%3 else 166)-.048*(x-174)+rand(-1.2,2.1)
        rod((x,y,9),(x+rand(.6,3.6),y-.28,9),rand(.23,.56),
            scale((170,143,103),rand(.62,1.07)),'enamel')
    letters()


def tower():
    layer(2.8)
    beam((260,190,-17),(388,190,-17),187,19,(18,14,13))
    beam((305,91,-15),(384,56,-15),42,21,(24,16,13))
    # Diffuse amber reflected up the wall of the recess between the spokes.
    def recess(u,v):
        bounce = .44*exp(-((u-.31)/.27)**2-((v-.71)/.47)**2)
        return scale((24,20,17),.56+.19*v+.45*exp(-(v/.23)**2)+bounce+.085*cos(47*u+v))
    stained_face((263,190,-6),(123,4,0),(0,90,0),32,23,recess,.24)
    # Eight wide boards. The eave shadow runs across them as a single
    # gradient, with a second softer pool of shade under the shutter.
    joins = [269,282,293,305,321,341,354,366,379]
    for i,(left,right) in enumerate(zip(joins,joins[1:])):
        x = (left+right)/2
        y = 88-max(0,x-288)*.54
        w = right-left-.81
        lean = (185-y)*.038
        tint = (.84,1.04,1.0,1.04,.93,.86,1.02,.92)[i]
        def siding(u,v):
            px = x+w*(u-.5)+lean*(1-v)
            py = y+(185-y)*v
            sun = min(1,max(0,(py-125+.39*(px-276))/51))
            shade = exp(-((px-326)/23)**6-((py-154)/20)**2)
            stain = .072*sin(10*u+2*v+x)+.061*cos(19*u+.7*sin(6*v)+x)
            stain -= .16*exp(-((u-.22)/.27)**2-((py-142+6*sin(x))/23)**2)
            edge = .18*exp(-((u-.01)/.12)**2)*(.56+.44*sin(10*v+x))
            patina = .88+.12*min(1,max(0,(py-139)/28))
            if px<353:
                patina = 1
            light = (.38+.62*sun)*(1-.71*shade)*tint*(1+stain-edge)*patina
            return scale((68+53*sun,43+64*sun-.11*max(0,px-309),30+30*sun),light)
        beam((x+lean,y,-.5),(x,185,-.5),w,4,(43,32,22),'enamel',.58)
        stained_face((x-w*.5+lean,y,1.61),(w,0,0),(-lean,185-y,0),12,43,siding,.52)
    # The timbers at the stall corner sit in the eaves' shadow.
    beam((257,135,1),(258,188,1),6,9,(39,24,18))
    beam((271,119,5),(272,155,5),12,6,worn((70,52,39)))
    for x in (265,383):
        beam((x+1,100 if x==265 else 40,3),(x,278,3),10,11,(54,37,26))
    beam((386,176,-1),(446,246,-1),6,7,(34,26,21))
    beam((260,183,4),(385,187,4),3.2,15,(29,21,15))
    beam((260,191,9),(385,195,9),10,13,(25,19,16))
    # Mortised frame set behind the glass bevel. Low reflected light picks
    # out the bottom of the panes, leaving depth behind the upper sash.
    beam((326,98,5),(325,147,5),38,6,(42,29,20))
    for x in (314,327):
        for y in (103,122):
            def pane(u,v):
                haze = exp(-((x+u*13-321+.55*(y+v*19-137))/8)**2)
                glow = .72+.18*v+.55*haze+.77*max(0,(y+v*19-131)/10)
                return scale((22,16,15),glow)
            stained_face((x+.6,y,9.2),(13,.31,0),(-.57,19,0),6,8,pane,.15)
    def frame(p,n):
        return scale((90,79,61),(.60+.38*min(1,max(0,(p.y-105)/30)))*(.88-.13*n.y+.17*n.z))
    for x in (314,327,340):
        beam((x+1,102,10),(x-.35,142,10),1.53,1.76,frame)
    for y in (103,122,141):
        beam((314,y,10),(340,y+.48,10),1.49,1.76,frame)
    for x in (311,343):
        beam((x+1,99,8),(x-.8,145,8),3.19,3.6,worn((53,38,25)))
    # Inset shutter beneath the little awning, with a sun-bleached foot.
    def shutter(u,v):
        light = .35+.88*v+.08*sin(16*u+v)+.06*cos(8*v+u)
        return scale((61,55,35),light)
    beam((327,154,4),(327,181,4),27,3,(31,23,18))
    stained_face((315,155,5.65),(24,.5,0),(-.7,24,0),22,23,shutter,.34)
    beam((314,179,6),(339,180,6),1.95,2,worn((84,72,44)))
    beam((306,153,7),(349,153,7),7,6,(31,22,15))
    for i in range(4):
        x = 311.5+i*10.45
        z = 24+1.8*sin(2*i)
        beam((x,150.8,6),(x-2,158+.51*cos(i),z),9.94,2.7,(113,93,62))
        beam((x-6.84,157.4,z),(x+2.9,157.5+.47*cos(i),z),.64,1,(103,84,59))
    beam((312,144,11),(341,144.5,11),3.8,2,worn((70,55,38)))
    # Gouged timber board reading 功夫 beside the window.
    beam((369,75,7),(366,136,7),21.1,5,worn((74,55,39)))
    def plaque(u,v):
        shade = .33+.71*min(1,1.8*v)+.105*cos(7*u+2*v)+.07*sin(21*u-v)+.18*exp(-((v-.19)/.067)**2)
        return scale((89,70,45),shade)
    stained_face((359,74,9.6),(20,.7,0),(-3,61,0),18,56,plaque,.53)
    for x in (359,379):
        beam((x,74,10),(x-3,136,10),1,1.6,worn((88,63,42)))
    for y,x in ((75,369),(135,366)):
        beam((x-10,y,10),(x+10,y+1,10),1.12,2,worn((58,43,31) if y==75 else (157,129,88)))
        for offset in (-6,6):
            oval((x+offset,y+2 if y==75 else y-2,11),(.83,.83,.8),(107,83,55) if y==75 else (190,157,105),'enamel')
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
        # A painted ribbon gives each taper a continuous edge. Vary
        # pressure across corners and drag a little gold into the grain.
        path = list(map(V,stroke))
        rows = []
        for j,(x,y,r) in enumerate(path):
            direction = path[min(j+1,len(path)-1)]-path[max(0,j-1)]
            across = V((-direction.y,direction.x)).normalized()
            px = 369-.05*(y-74)+.88*(x-366.5)
            py = y+1.72
            row = []
            for s in (-1,0,1):
                offset = across*(s*r*.71)
                pigment = (.66+.32*min(1,(y-79)/34)+.14*sin(y*1.83+x)
                           -.12*s+.15*cos(x*3.4-y))
                row.append(((px+offset.x,py+offset.y,10.2),s*.2,py/28,scale((153,126,83),pigment)))
            rows.append(row)
        grid('enamel',rows)
    # Bracket and tapered glass street lamp.
    sweep([(388,104,3,1.04),(391,102,3,1.2),(390,99,3,.79),
           (388,100,3,.83),(389,102,3,.54)],(59,45,26),'timber',8)
    rod((402,94,0),(402,95,0),5.47,worn((56,43,29)),'enamel')
    sweep([(386,104,0,1.45),(394,100,0,1.2),(401,101,0,1.12),(403,105,0,1)],(55,39,22))
    sweep([(402,76,0,.3),(402,81,0,7.3),(402,85,0,7)],(69,51,30),'enamel')
    sweep([(402,93,0,5),(402,97,0,3.9),(402,101,0,1.6)],(69,51,30),'enamel')
    rod((402,85,0),(402,93,0),6.21,(155,131,85),'glass',end=4.52,sides=6)
    for i in range(6):
        a = tau*i/6
        rod((402+7*cos(a),83,7*sin(a)),(402+4.55*cos(a),94,4.55*sin(a)),.79,(49,36,25))
    # Tilting mug on the near balcony, open end facing out.
    layer(0)
    sweep([(370,177,2,3),(371,179,5,5.1),(374,183,11,4.3),
           (374.4,183.5,12,3.6),(373,182,10,2.9)],worn((98,79,52)),'enamel')
    oval((374,183,11),(3.1,2.56,1.1),(76,57,35),'enamel')
    sweep([(376,179,7,.8),(379,179,7,.94),(379,182,8,.8),
           (377,183,9,.64)],(122,104,75),'enamel')
    # Rolled tin lip and the short sharp reflection above the handle.
    sweep([(374.4+3.95*cos(t),183.3+3.73*sin(t),13-.64*sin(t),.61)
           for t in (i*tau/28 for i in range(29))],
          lambda p,n: scale((156,136,101),.87-.36*n.y+.26*cos(1.8*p.x)),'enamel',8)
    rod((368.6,176.4,5),(373,179,11),.62,(182,156,116),'enamel')
    layer(2.8)
    rod((279,105,11),(279,119,11),3.7,(124,101,73),'enamel')
    for y in (105,117):
        rod((279,y,11),(279,y+1.8,11),3.7,(61,44,36),'enamel')
    oval((278,111,14),(.94,2.5,.8),(210,177,119),'enamel')
    for i in range(6):
        beam((223+5.8*i,102+5.6*i,1),(275,102+5.6*i,1),11,12,(41,30,21))
    # Sweep the deep curved roof and fascia along the W1 eave.
    fall = [87.6,89.1,89.4,87.2,82.6,75.7,67.6,59.3,51.2,42.4,33.3,24.1,14.1]
    def roof_point(i):
        u = i*(len(fall)-1)
        j = min(int(u),len(fall)-2)
        return 217+184*i,fall[j]+(u-j)*(fall[j+1]-fall[j])+.94*i-1.63*(1-i)**45,12
    for i in range(27):
        x,y,z = roof_point(i/27)
        u,v,_ = roof_point((i+1)/27)
        inset = 6*max(0,1-i/4)
        beam((x+inset,y+10,0),(u+.4+inset,v+10,0),22,22,(21,18,17))
        beam((x+inset,y+5,11),(x+3+inset,y+15,11),2.4,3,(42,37,32))
        beam((x+inset,y+20,10),(u+.6+inset,v+20,10),6,7,(34,30,26))
        beam((x,y-1,-16),(x,y+1,14),8.2,4,(68,50,32))
    beam((211,80,0),(213,87,0),2.4,4,(117,93,52))
    for i in range(3):
        x = 224+i*6
        beam((x+4,105+6*i,4),(x+8,115+6*i,4),5.7,14,(45,35,28))
    # Set the lower rail back to follow the inset end of the fascia.
    for start,delta,r,c in [(0,2,3.87,(43,39,32)),(0,-1.9,2.06,(179,163,132)),(2,15,1.2,(54,44,32))]:
        rail = [roof_point(i/40) for i in range(start,41)]
        sweep([(x,y+delta,15,r*(1+.088*sin(x*.19)-.55*exp(-((x-217)/7)**2))) for x,y,z in rail],
              lambda p,n: scale(paint(c,p,n),.98+.09*sin(p.x*.14)),'timber')


def whale():
    layer(4.0)
    beam((325,49,1),(373,28,1),10,10,(47,34,25))
    for x in (253,320):
        beam((x,40,0),(x,92,0),9,10,(44,32,20))
    beam((248,54,0),(338,54,0),14,19,(46,38,24))
    beam((255,70,-5),(326,70,-5),15,4,(33,26,19))
    for y in (57,68,76):
        beam((249,y,0),(335,y-1.4,0),6.2,7,worn((106,86,59) if y==68 else (41,34,21)))
    beam((256,65,5),(287,64,5),1.15,2,worn((135,111,73)))
    beam((267,61,6),(280,61,6),3.1,3,(39,30,20))
    beam((251,60,6),(252,83,6),4.8,5,worn((43,32,22)))
    def glaze(p,n):
        # Broken skylight across the lacquered olive shoulder. Retain the
        # reflected sunset on the throat and a dark contact band on the belly.
        light = .74-.16*n.y+.23*n.z-.36*max(0,n.y)
        light *= 1-.25*exp(-((p.y-8)/13)**2-((p.x-220)/85)**4)
        # The painted lip follows the upturned snout into the hinge.
        lip = 37+.19*(p.x-150)
        if p.x < 226 and p.y > lip:
            light *= .38+.62*exp(-((p.y-lip)/2.3)**2)
        light *= 1-.29*max(0,min(1,(p.y-52)/3.5))
        socket = exp(-((p.x-218)/13)**2-((p.y-39)/8.9)**2)
        light *= 1-.42*socket
        light *= 1-.30*exp(-((p.x-217)/36)**2-((p.y-31)/6)**2)
        light += .24*exp(-((p.x-208)/25)**2-((p.y-49)/6)**2)
        glow = .72*exp(-((p.x-252)/43)**2-((p.y-43)/15)**2)
        # Warm bounce just above the darker saddle.
        glow += .61*exp(-((p.x-267)/36)**2-((p.y-52)/5.4)**2)
        # A broken pale catchlight on the shoulder, with a separate
        # diffuse amber reflection following the bend into the tail.
        u = p.x-293-.22*(p.y-34)
        v = p.y-36+.08*u
        pit = sin(2.13*p.x+p.y)*cos(1.56*p.y-.48*p.x)
        sheen = .69*exp(-((u+pit*2.3)/11.9)**4-((v+pit*2.7)/12.6)**4)
        sheen += .21*exp(-(u/29)**2-(v/18)**2)
        sheen *= 1+.066*sin(p.x*.84+p.y*.42)+.41*pit
        sheen *= 1-.35*exp(-((v-.64*u-4)/1.68)**2-(u/11)**2)
        wax = .78*exp(-((p.x-348)/22)**2-((p.y-36+.18*(p.x-348))/7.6)**2)
        wax += .92*exp(-((p.x-400)/16)**2-((p.y+2)/11)**2)
        wax *= 1+.097*pit+.058*sin(.43*p.x+.28*p.y)
        rim = max(0,-n.y)**18 + .56*exp(-((p.x-369)/42)**2-((p.y-32)/5)**2)
        ridge = exp(-((v-.64*u-6.1+pit)/1.25)**2-(u/11)**2)
        return tuple(min(255,a*light+b*glow+c*sheen+d*rim+e*wax+ridge*46) for a,b,c,d,e in
                     [(123,71,57,66,89),(111,69,97,65,105),(69,26,147,51,123)])
    # Keep the belly in the saddle and the fluke at the eave.
    path = [(154,16,.2),(154,16,17),(155,17,24),(160,18,28),(174,21,29),
            (202,23,30.5),(232,24,34),(259,24,35),(273,24,35),(283,24,34),
            (291,24,33),(302,25,31),(322,29,24),(340,30,21),(353,30,19),(363,27,15),
            (375,21,12),(384,13,10),(394,4,8),(401,-6,2)]
    rows = []
    # Extra samples along the shoulder break up the painted reflection.
    profile = []
    for a,b in zip(path,path[1:]):
        steps = max(1,round((b[0]-a[0])/1.15))
        profile.extend(V(a).lerp(V(b),i/steps) for i in range(steps))
    # Full angular sampling over the lacquer facing the lane. Keep the
    # back closed with a coarser arc between the two silhouette tangents.
    angles = [*range(29), *range(32,68,4), *range(68,97)]
    for x,y,r in profile+[path[-1]]:
        row = []
        for j in angles:
            a = j*tau/96
            n = V((min(0,(x-158)/11),sin(a),cos(a))).normalized()
            p = V((x,y+r*sin(a),r*.87*cos(a)))
            p.z -= 7.3*exp(-((x-218)/10)**2-((p.y-41)/6.1)**2)*max(0,n.z)
            # Scallops behind the sunlit shoulder form a stepped dorsal ridge.
            if 305 < x < 360:
                p.y -= 3*max(0,-n.y)**6*max(0,sin((x-311)*.2))
            row.append((p,x/85,j/96,glaze(p,n)))
        rows.append(row)
    grid('lacquer',rows)
    for x,y,w,h,a in [(391,-10,18,6,1.1),(406,3.7,18.7,6.7,.26)]:
        oval((x,y,1),(w,h,8),glaze,'enamel',a,sides=28,rings=14)
    sweep([(391,10,6,.27),(399,8,7,1.8),(408,3,8,2.5),(410,-1,8,1.2)],
          (77,73,54),'enamel',12)
    sweep([(403,6,8,.38),(409,4,9,1.02),(415,6,9,1.25),(421,10,9,.41)],
          (202,199,162),'enamel',9)
    # The lower blade catches the same skylight as the raised fluke in W2.
    sweep([(409,3,10,.43),(414,5,10,2.1),(421,9,8,1.03),(424,10,6,.14)],
          (188,182,146),'enamel',9)
    # Nest the glass eye between the overhanging brow and the lower fold.
    def lid(p,n):
        return scale((94,85,55),.71+.15*n.z-.25*n.y+.15*n.x)
    oval((218,39,21.4),(8.21,4.3,3.3),(60,54,34),'enamel',-.11)
    oval((218,40.1,23.9),(5.25,2.5,1.96),(96,89,66),'enamel',-.08)
    oval((218.2,40.3,25.2),(2.27,2.32,1.45),(33,25,18),'enamel')
    oval((218.7,39.95,26.7),(.83,1.19,.59),(249,246,211),'enamel')
    oval((221.9,40.4,25.6),(1.32,1.15,.84),(177,166,142),'enamel')
    sweep([(207,42,24,.24),(211,38,25,1.46),(216,36.5,26,2.13),
           (222,36.5,26,1.99),(226,39.4,25,1.49),(227,41,24,.25)],lid,'enamel')
    sweep([(208,42,25,.24),(214,43.5,25,1.18),(219,43.3,25,1.04),(225,41,25,.1)],
          (104,93,63),'enamel',9)
    oval((210,42,26),(.65,.73,.44),(154,142,111),'enamel')
    def jaw(p,n):
        glint = exp(-((p.x-198)/19)**2)*max(0,-n.y+.34*n.z)**6
        ridge = exp(-((p.y-64+.22*(p.x-184))/2.5)**2-((p.x-190)/24)**2)
        return scale((137,111,73),.60-.28*n.y-.24*n.z+.85*ridge+.43*glint)
    sweep([(164,66.7,0,1.2),(169,67.7,0,2.37),(187,66.7,0,3.45),(201,64.1,0,4.87),(218,61,0,6.2),(227,59,0,6.1),
           (249,51,0,7)],jaw,'enamel',24,flatten=1.65)
    sweep([(166,68,2,.15),(175,66,6,.59),(201,61.8,6,.57),
           (217,56,8,1.55),(236,54,8,.67)],(61,39,22),'enamel',9)
    sweep([(166,68,1,.1),(178,65.9,6,.86),(191,63.6,7,1.10),
           (205,60.4,9,.93),(216,57.7,10,.13)],(176,143,87),'enamel',8)
    for i in range(10):
        x = 175+3.85*i+.31*sin(i)
        y = 64.5-.20*(x-175)-.095*max(0,x-200)
        sweep([(x,y+.65,3,1.13),(x+.12,y-.55,3,.78),(x+.56,y-1.57+.31*cos(i),3,.36)],
              lambda p,n: scale((121,95,57),.67+.20*n.z-.20*n.x-.13*n.y),'enamel',9)
    # The flipper folds down over the lit belly. The trailing corner falls
    # into the shadow of the cradle just below the jaw hinge.
    def fin(p,n):
        shadow = max(0,n.y+.24*n.x)
        light = .926-.12*n.x-.16*n.y-.39*shadow+.035*sin(.44*p.x+.81*p.y)
        return scale((120,106,55),light)
    sweep([(235,54,24,.43),(237,54,25,3.2),(243,54,26,5.35),
           (249,54.4,26,7.5),(254,55.7,26,9.06),(258,56.4,26,10),
           (261,52.8,27,7.4),(262,47.8,26,3.1),(263,46,24,.38)],
          fin,'enamel',24,flatten=.83)
    sweep([(236,54,29,.26),(244,60,30,.66),(254,65,31,1.16),
           (258,66,27,.86),(261,50,26,.66)],(43,35,18),'enamel',8)

    # Arched saddle opening with a recessed back, inner reveal and brass grille.
    rows = []
    for z,rx,ry,tint in [(20,0,0,(39,34,23)),(21,15,14,(39,34,25)),
                         (26,15.5,14.8,(56,47,35)),(26,16.7,16,(85,72,43)),
                         (20,17,16.4,(39,31,17))]:
        row = []
        for i in range(33):
            a = pi*i/32
            row.append(((316-rx*cos(a)+.67*sin(11*a),56-ry*sin(a)+.61*cos(9*a),z),i/32,z/10,scale(tint,.73+.35*cos(a))))
        rows.append(row)
    grid('timber',rows)
    for y,w in [(53,15.2),(60,15.6)]:
        beam((316-w,y,26),(316+w,y-.42,26),1.3,1.8,worn((166,155,120)),'enamel',.25)
        beam((316-w,y+.83,25),(316+w,y+.41,25),.84,1,(48,38,24))
    beam((320,55,27),(318,69,27),6,4,worn((87,75,49)))
    oval((326,43,27),(1.92,1.67,1.3),worn((195,185,157)),'enamel')
    beam((306,47,23),(309,38,21),.84,2,(45,37,25))
    beam((245,57,0),(254,69,2),5,8,(49,37,27))


def basket():
    # W1 and W2 goal. Kept separate from the permanent stage for other modes.
    layer(0)
    def glaze(p,n):
        spot = exp(-((p.x-131)/21)**2-((p.y-274)/15)**2)
        rim = max(0,-n.y-.2*n.x)**9
        ao = 1-.46*max(0,(p.y-277)/10)
        streak = sin(.79*p.x+.46*p.z+.07*p.y)*cos(p.z*1.01)
        ring = cos((p.y-265)*2.72+.39*streak)
        patina = .047*streak+.037*ring-.16*max(0,n.x)**2
        patina += .12*max(0,.97*n.z-.26*n.x)**17
        return scale((193,149,89),ao*(.68+.32*spot+.29*rim-.08*n.x+patina))
    rows = []
    # Flaring foot, continuous curved side, a rolled lip and a shallow
    # recess under the rim. The front of the bowl catches the amber sky.
    def bowl_point(y,r,a):
        return V((136.5+r*(cos(a)+.35*sin(a)),y+.053*r*cos(a),1.49*r*sin(a)))
    outer = [(287,0),(287,14),(285,16),(284,18.3),(282,21.3),(280,23.2),
             (278,24.7),(276,25.7),(274,26.43),(272,26.96),(270,27.28),
             (268,27.54),(266,27.72),(264.6,28.5)]
    inner = [(264.6,26.65),(266,25.94),(268,25.45),(272,24.4),
             (276,22),(280,18),(282,11),(282,0)]
    for y,r in outer+inner:
        row = []
        for i in range(65):
            a = i*tau/64
            p = bowl_point(y,r,a)
            shade = glaze(p,V((cos(a),.2,sin(a))))
            if len(rows) >= len(outer):
                shade = scale(shade,.68+.22*min(1,(y-264.6)/5))
            row.append((p,i/64,(y-266)/24,shade))
        rows.append(row)
    grid('basket',rows)
    def lip(p,n):
        dirt = max(0,sin(.81*p.x+.32*p.z)+.32*cos(1.7*p.x))
        return scale(glaze(p,n),1.10-.22*dirt-.05*n.z)
    for y,radius,rim in [(264.6,28.5,1.08),(266,27.83,.53),(285,16,1.21)]:
        sweep([(*bowl_point(y,radius,i*tau/48),rim) for i in range(49)],lip,'basket',12)
    for y,r,tone in [(266.9,27.81,(144,104,62)),(269,27.58,(184,133,73))]:
        sweep([(*bowl_point(y,r,i*tau/48),.31) for i in range(49)],tone,'basket',6)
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
    for x in (274,289,301,315,337,351,363,376):
        oval((x,177+rand(-1,1),2.2),(.57,.64,.53),worn((72,58,35)),'enamel',sides=7,rings=4)
    layer(3.35)
    for x in (156,178,196,245):
        beam((x-6,256,21),(x+7,256,21),1.62,2,(37,31,22))
    for x in (191,197,200):
        rod((x,245,21),(x+.3,251,21),.5,worn((79,63,44)),'timber')
    for x in range(178,259,11):
        rod((x,189,16),(x+.6,rand(189,191),16),.9,(48,34,24))
    layer(10)
    for x,y,z in [(537,106,14),(515,102,11)]:
        rod((x,y,z-2),(x-4,141,z-1),.87,(74,66,32))
    # Loose timber and a broken paling beside the two weathered tubs.
    layer(3.35)
    beam((138,260,15),(180,260,17),9,12,worn((127,99,66)))
    beam((169,227,16),(169,259,16),4.5,4,worn((70,59,48)))
    for x,y in [(157,238),(170,245),(179,235)]:
        beam((x-1,y,19),(x+3,y+3,19),1.25,1,worn((138,135,109)),'enamel')
    # Close the underside between the projecting balcony and the siding.
    # The low W3 sightline otherwise sees sunlit boards above the wheel.
    layer(2.8)
    beam((265,185,42),(380,189,42),4,62,(23,17,15))
    # Anchor the left mooring behind the removable bowl, and bridge the
    # waterline between the lion and the boulder with a curved stone lip.
    layer(.16)
    beam((102,284,1),(143,285,2),9,8,(72,55,35))
    beam((106,264,0),(116,290,0),8,13,worn((62,52,34)))
    layer(-.92)
    boulder((101,288,4),(11,24,9),-.15,(72,68,44),.065)
    beam((106,260,18),(117,292,22),2.2,3,worn((80,64,39)))
    layer(-1.82)
    sweep([(73,315,6,.8),(81,317,10,2.1),(96,316,11,2.4),(108,312,8,1.4)],
          worn((75,68,56)),'rock',rough=.08)
    # A narrow, worn light on the jaw above its darker lower edge.
    layer(4.0)
    sweep([(167,67,4,.14),(178,65.6,6,.62),(193,62.9,8,1.12),
           (205,60.3,10,1.7),(213,58.2,11,.48)],(162,133,85),'enamel',9)
    # Weathered bevels on the plate and a few short highlights where the
    # raised paint remains. Chips follow the strokes and the curled straps.
    layer(2.95)
    for x,y,w in [(181,152,2),(189,152,3),(196,151,2),(203,151,2),(211,150,1.3),
                  (222,150,2),(229,150,1.8),(235,150,1),(243,149,2)]:
        rod((x,y,10),(x+w,y-.32,10),.46,scale((179,154,119),rand(.64,1.17)),'enamel',end=.28)
    rod((186.6,139,11.6),(187,171,11.6),.34,(200,168,123),'enamel')
    rod((240.9,138,11.6),(241.3,169,11.6),.38,(94,79,57),'enamel')
    # Thin, interrupted bands of glaze across the porch tiles.
    layer(3.35)
    for i in range(12):
        x = 179+7.18*i
        rod((x-.6,184,17),(x+1.8,180,13),1.16,scale((87,70,55),rand(.63,1.16)),end=.44)

    # The dark shelf brackets leave a pool of bounced amber light above
    # the wheel. Pick out a few metal dogs and the leading edges of slats.
    layer(.55)
    beam((266,212,3),(267,284,3),5,5,worn((55,40,31)))
    beam((266,197,-3),(376,200,-3),9.2,7,(32,25,21))
    for x,y in [(281,198),(304,199),(314,196),(350,201),(371,199)]:
        oval((x,y,1),(.52,.63,.41),worn((70,64,56)),'enamel',sides=7,rings=4)
    layer(1.93)
    for x,y,l in [(302,254,14),(322,247,9),(334,241,14),(352,236,8)]:
        rod((x,y,28),(x+l,y-.32*l,28),.41,worn((87,75,62)),'timber',end=.11,sides=5)
    # In the close view two more boards form a shallow shelf behind the
    # buckets. Band the tub and scatter a few pale ceramic chips below it.
    layer(3.35)
    for y in (251,256):
        beam((178,y,23),(191,y+.4,23),2.8,5,worn((60,48,39)))
    for x in (196,245):
        for y in (246,252):
            sweep([(x-7,y,18,.52),(x-4,y+1,21,.85),(x+4,y+.68,22,.73),
                   (x+7,y,17,.45)],worn((57,50,46)),'enamel',6)
    for x,y in [(166,252),(208,251),(253,253),(255,251)]:
        oval((x,y,26),(2.19,.92,1.34),worn((139,133,102)),'enamel',-.64,sides=8,rings=4)
    # Slivers of brighter wood interrupt the long bevel at the front of the
    # dock. Keep the tops of the walking boards on the surveyed plane.
    layer(0)
    for x in (155,172,185,217,261,284,316,322,351,382,409,438,475):
        rod((x,286.92,36),(x+rand(1.9,5.1),286.81,38),rand(.27,.47),
            scale((165,134,91),rand(.73,1.04)),'timber',end=.08,sides=5)
    layer(2.8)
    # Recessed bronze fasteners and chipped paint on the sill and lintel.
    for x,y in [(315,104),(337,104),(315,139),(337,139),(365,78),(374,78)]:
        oval((x,y,11),(.72,.59,.43),worn((112,99,79)),'enamel',sides=7,rings=4)
    beam((314,142,11),(340,142.5,11),1.46,1.18,worn((97,77,50)))
    for x in (308,319,328,338):
        rod((x,156.58,24),(x+rand(4,7),156.7,24),.37,(128,102,76),'timber',end=.17,sides=5)
    # Thin breaks along the shaft and the end grain under the bindings.
    layer(.78)
    for y in (151,160,182,235):
        x = 528.4-27*(y-49)/244
        rod((x-4,y,5),(x-5,y+rand(4,10),4),.42,(79,65,47),'timber',end=.13,sides=6)
    rod((14,73,4),(22,112,4),.61,(105,78,41),'timber',end=.32,sides=6)

    # Tie the pier to the rock at the left end and bury the foot of the
    # mast. Both connections are visible just beyond the water in W2.
    beam((49,280,4),(89,281,3),5.1,7,worn((48,38,27)))
    rod((62,293,0),(67,326,0),6.7,(43,40,26),end=7.4)
    layer(-.75)
    boulder((72,309,-4),(20,13,14),-.16,(53,52,39),.067)
    # Striations across the front bank. The shadowed face falls away
    # sharply from the rounded stone, with a few seams continuing below.
    layer(-2.35)
    for i in range(6):
        x = 558+11*i
        y = 268+10*sin(i*.9)
        sweep([(x,y+49,8,6),(x-3,y+26,6,11),(x+3,y+9,8,7),(x+11,y,6,.4)],
              (29,26,22),'rock',8,rough=.14)
    # Finish the split upper edge of the slate under the platform.
    layer(1.85)
    for x,y,w in [(393,248,9),(408,243,14),(431,240,14),(435,242,10),(416,264,16),
                  (481,252,8),(475,239,6),(490,224,6)]:
        v = 3.3 if x in (431,435) else -2.6
        sweep([(x,y,22,.18),(x+.31*w,y+.26*v,22,.69),
               (x+w,y+v,22,.21)],worn((95,90,79)),'rock',6,rough=.13)
    # Chipped, dark lower edge of the wheel brace.
    layer(1.93)
    beam((300,270,26),(366,250,26),2,2.4,worn((31,25,22)))
    beam((329,245,28),(334,244,28),2.5,1.2,worn((24,21,19)))
    oval((302,260,28),(1.32,1.35,.63),worn((93,81,64)),'enamel',sides=8,rings=5)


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
            colors[i] = (*scale(colors[i][:3],1-.52*blocked/len(rays)),255)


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
