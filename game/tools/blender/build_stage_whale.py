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
    save('timber', 128+.48*(wood-128)+5*np.sin(210*g)-19*knot+22*np.maximum(0,noise(58,13)-1.12))
    save('rock', 128+11*noise(5)+10*noise(17)+9*noise(48)+8*noise(220))
    # Worn lacquer with patches of chalky oxidation and chips.
    enamel = 128+2*noise(8)+2*noise(24)+2.2*noise(140)
    chips = noise(69,45)+.7*noise(168)
    save('enamel', enamel+9*np.maximum(0,chips-1.55)-8*np.maximum(0,-chips-1.54))
    # Channels encode long swells, short wavelets and the broken light on crests.
    chop = noise(19,67)
    save('water', np.stack([128+51*noise(12,33), 128+57*chop,
                            161*np.maximum(0, chop+.56*noise(57,115)-1.16)], 2))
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
    save('sky', sky+1.2*haze[:,:,None])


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
    grid('sky',[[((u,v,0),i,j,(128,128,128)) for i,u in enumerate((-180,820))]
                for j,v in enumerate((-260,260))])
    # Horizontal surface from the horizon to well beyond the near pilings.
    layer(0)
    rows = []
    for j in range(79):
        v = 195+j*3
        k = 131/(v-180)
        row = []
        for i in range(121):
            u = i*12-380
            z = (1-k)*38*D
            x = (u-320)*k
            gleam = .96*exp(-((u-136)/82)**2-((v-219)/41)**2)
            sun = .94*exp(-((u-476)/83)**2-((v-348)/28)**2)+.58*exp(-((u-240)/78)**2-((v-342)/23)**2)
            sun += .38*exp(-((u-361)/62)**2-((v-336)/15)**2)
            sun += .40*exp(-((u-536)/42)**2-((v-354)/33)**2)
            sun += .23*exp(-((u-165)/39)**2-((v-327)/17)**2)
            sun += .36*exp(-((u-266)/48)**2-((v-331)/15)**2)
            shade = .68*exp(-((u-305)/233)**8-((v-307)/18)**2)
            fade = exp(-(v-195)/59)
            bounce = exp(-((u-49)/77)**2-((v-286)/33)**2)
            bounce += 1.62*exp(-((u-119)/35)**2-((v-252)/26)**2)
            # Broken reflection of the vat and dark bank beyond the last post.
            shade += .56*exp(-((u-84)/39)**2-((v-320)/14)**2)
            shade += .53*exp(-((u-539)/43)**2-((v-317)/35)**2)
            # Reeds of broken reflected shadow below the deck and pilings.
            for post in (142,234,301,401,488):
                shade += .21*exp(-((u-post-3*sin(v*1.3))/8)**2-((v-326)/18)**2)
            shade += .32*exp(-((u-310)/204)**8-((v-323)/7)**2)
            shade += .34*exp(-((u-80)/42)**2-((v-317)/12)**2)
            gold = exp(-((u-318)/149)**2-((v-346)/23)**2)
            rgb = (36+38*fade+99*gleam+70*sun+19*bounce+9*gold,
                   58+36*fade+97*gleam+68*sun+20*bounce+7*gold,
                   49+6*fade+39*gleam+24*sun+6*bounce-1*gold)
            row.append(((320+x,311,z),x/320,z/310,scale(rgb,1-.68*min(1.25,shade))))
        rows.append(row)
    grid('water',rows)


def flower(x,y,r,z,focus=1):
    rod((x+2,y+r*2.7,z-2),(x,y+r*.54,z-3),r*.054,(41,45,20))
    # The petal edges and defocus are evaluated in flower-local UVs.
    grid('flowers', [[((x+(i-.5)*r*2.8,y+(j-.5)*r*2.8,z),i,j,(r*10*focus,0,0))
                      for i in range(2)] for j in range(2)])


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
    profile = [(507,212),(542,179),(572,156),(590,142),(609,127),
               (625,118),(642,111),(655,97),(685,92),(744,124)]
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
            color = scale((39+6*moss,35+7*moss,29-4*moss),light)
            row.append(((x+5+4*sin(j*.6+i*.19),y+step+rand(-1.4,1.4),z),i/16,j/12,color))
        rows.append(row)
    grid('rock',rows)


def cobble(center,radii,tilt,c):
    # Hewn slate. Split the vertices at each fracture so adjacent planes
    # keep separate baked normals along the broken edge of the block.
    w,h,d = radii
    outline = [(-.95,-.48),(-.63,-.96),(.37,-1),(.87,-.75),
               (1,.38),(.61,.91),(-.57,1),(-.97,.64)]
    rings = []
    for reach,z in ((.77,-.86),(1,.39),(.81,.84),(.54,1)):
        ring = []
        for x,y in outline:
            u = w*(x*reach+rand(-.085,.085))
            v = h*(y*reach+rand(-.12,.12))
            p = V(center)+V((u*cos(tilt)-v*sin(tilt),v*cos(tilt)+u*sin(tilt),d*(z+rand(-.10,.10))))
            ring.append(p)
        rings.append(ring)

    def facet(a,b,e,f):
        normal = (b-a).cross(e-a).normalized()
        key = max(0,-.82*normal.y-.43*normal.x+.37*normal.z)
        light = rand(.87,1.12)*(.36-.27*normal.y+.18*normal.z+.51*key**4)
        def vertex(p):
            tint = scale(c,light*(.91+.14*(p.z-center[2])/d))
            return p,p.x/38+p.z/83,p.y/38,tint
        grid('rock',[[vertex(a),vertex(b)],[vertex(e),vertex(f)]])

    for rear,front in zip(rings,rings[1:]):
        for i in range(len(front)):
            facet(rear[i-1],rear[i],front[i-1],front[i])
    for ring in (rings[0],rings[-1]):
        for i in range(3):
            facet(ring[i],ring[i+1],ring[7-i],ring[6-i])


def retaining_wall():
    layer(1.85)
    # Recess the backing into the bank. Interlock stones across the courses.
    oval((454,273,-13),(82,40,15),(14,12,13),tilt=-.19,rough=.05)
    for x,y,w,h,z,angle in [
        (389,278,12,17,6,-.32),(417,277,19,8,5,.13),(445,276,16,9,9,-.07),
        (477,274,13,11,7,-.17),(496,268,11,16,4,-.15),
        (405,258,19,9,7,-.40),(426,256,16,9,11,-.19),(452,254,17,10,6,.35),
        (488,249,14,10,6,-.21),(404,245,20,7,8,-.24),(430,236,10,7,6,.12),
        (454,235,17,8,8,-.07),(481,231,15,9,6,-.08),(499,230,10,12,4,.18)]:
        light = rand(.88,1.12)*(.48+.53*exp(-((x-422)/36)**2))
        cobble((x,y,z),(w,h,rand(7,10)),angle,scale((88,81,73),light))
    # Exposed lip and a fallen block at the foot of the bank.
    cobble((438,274,17),(16,10,8),-.11,(86,79,69))
    beam((428,242,18),(455,251,19),2.6,3,(98,91,82),'rock')
    cobble((459,268,10),(15,12,10),-.32,(65,59,52))
    cobble((432,252,13),(15,9,8),-.26,(85,78,69))
    # Split timbers lean across the masonry below the landing.
    for x,y,dx in [(390,241,13),(414,235,9),(463,240,6),(484,232,4)]:
        beam((x,y,17),(x+dx,284,18),3,3,worn((27,23,21)))


def guardian():
    # Crouched stone lion. Set the snout and brows forward of the mane.
    layer(-1.78)
    stone = worn((89,81,65))
    dark = worn((49,44,36))
    cobble((92,318,0),(21,5,9),-.09,(84,75,56))
    oval((90,306,1),(13,11,8),dark,rough=.064)
    oval((94,295,3),(10.3,10,7),stone,rough=.055)
    for side in (-1,1):
        x = 94+side*8
        oval((x,289,6),(3.25,4,3),stone,tilt=side*.51)
        oval((x,291,8),(1.65,2,2),dark)
        for i in range(3):
            oval((x+side*(1+i%2),295+4*i,6),(3.3,3.4,3.5),stone,rough=.11)
        oval((x,309,6),(3.5,6.5,4),stone,tilt=-side*.37)
        oval((x+side,314,9),(5,2.6,4),stone,rough=.074)
        oval((95+side*4.8,296,10),(2.9,2.6,1.5),(17,15,12))
        rod((95+side,294,11),(95+side*7,292,10),1.69,worn((122,108,83)),'rock')
        oval((95+side*3,300,11),(4.1,2.85,3),worn((108,99,83)),rough=.06)
    oval((95,304,10),(6.5,2.3,2),(21,16,14))
    oval((95,305.5,11),(5.8,1.5,2),stone)
    oval((96,299,14),(2.63,1.74,1.43),(39,33,28))


def shores():
    layer(10)
    # Sun haze clings to the upper slope behind the lantern.
    def far_bank(p,n):
        edge = exp(-((p.y-162)/5.2)**2-((p.x-409)/68)**2)
        return tuple(a+b*edge for a,b in zip(paint((58,52,39),p,n),(43,34,22)))
    oval((465,211.5,-7),(182,49,26),far_bank,rough=.086,sides=48,rings=22)
    sweep([(119,226,0,2),(128,225,0,8),(143,217,0,16),(174,215,0,22),
           (205,213,0,24),(250,217,0,22)],(72,67,36),rough=.19,sides=22)
    # Fluted karst outcrop. Keep the sunny broken crown above the platform
    # and let the shaded clefts run down behind the masonry.
    oval((515,224,9),(64,110,38),(52,45,28),rough=.078,sides=32,rings=21)
    for i in range(12):
        x = 470+i*8.35
        y = 107+(.008 if x<517 else .019)*(x-517)**2+rand(-1.4,1.4)
        z = 25+rand(0,9)
        c = scale((69,63,41),rand(.77,1.12))
        def moss(p,n):
            rim = .23*exp(-((p.y-y)/8)**2)
            fade = 1.10+rim-.64*min(1,(p.y-y)/105)
            tone = .87-.33*n.y-.28*n.x+.19*sin(p.x*.43)+.22*cos(.19*p.y+.04*p.x)
            return scale(c,(.77 if x>537 else 1)*fade*tone)
        sweep([(x,y,z,1),(x,y+6,z,7),(x-2,y+31,z,13),
               (x-8,193,z,11),(x-16,251,z,19)],moss,rough=.083)
    # Weathered crossbeams of the landing recede in the haze.
    for y in (132,162,194):
        beam((463,y,75),(510,y+1,75),5,5,(48,42,31))
    for x in (481,493,507):
        beam((x-12,132,75),(x-21,216,75),4,4,(39,34,26))
    oval((537,106,14),(6,6,3),(125,79,61),'enamel')
    oval((515,102,11),(6,5,3),(126,73,56),'enamel')
    layer(6)
    oval((178,265,3),(36,37,20),(44,44,25),rough=.1)
    # This distant bloom is largely eclipsed by the awning in W1.
    oval((176,195,4),(8,6,4),(118,68,72),'enamel')
    bluff()
    layer(4.5)
    flower(646,190,16,0,.31)
    layer(4.8)
    flower(450,198,14,0,.67)
    retaining_wall()
    layer(-.94)
    # Broken olive strata behind the mooring, with a damp dark foot.
    sweep([(86,252,0,.3),(86,254,0,22),(85,260,0,26),(85,280,0,29),
           (84,298,0,31),(85,316,0,33)],(43,39,28),sides=10,rough=.06)
    for x,y,w,h,z,a in [(87,264,22,10,15,-.14),(74,280,12,21,19,.28),
                         (98,279,13,14,15,-.44),(70,301,15,13,15,.15),
                         (97,306,21,14,14,.23),(91,285,11,12,20,-.15)]:
        cobble((x,y,z),(w,h,10),a,scale((86,78,48),1-.009*(y-263)))
    beam((60,255,12),(108,253,12),2,11,worn((94,80,51)),'rock')
    beam((61,302,26),(71,257,23),5,4,(34,29,22))
    beam((66,257,22),(109,253,21),2.4,4,worn((103,91,59)))
    beam((106,260,22),(110,286,25),3,3,worn((56,46,34)))
    guardian()
    layer(.15)
    # Shadowed, overlapping spurs, stepping back from the right deck.
    oval((542,278,-31),(32,47,18),(25,24,21),rough=.12)
    def bank(p,n):
        moss = max(0,sin(.11*p.x+.06*p.y)+.5*sin(.31*p.z))
        light = .61-.31*n.y-.17*n.x+.25*sin(.24*p.x+.11*p.y)+.13*cos(.35*p.z)
        light += .14*cos(.63*p.x-.15*p.y)*sin(p.z*.54)
        return scale((32+8*moss,30+7*moss,28-4*moss),light+.01)
    for x,y,w,h,angle in [(548,302,35,32,.35),(581,306,35,42,-.27),
                          (618,311,36,60,.42),(650,277,43,65,.41),
                          (661,335,58,46,.31)]:
        # The near bank bends toward the lens along the shoreline.
        layer(-2.38-.017*(x-546))
        oval((x,y,0),(w,h,21),bank,tilt=angle,rough=.056,sides=22,rings=12)
    layer(-2.21)
    # Overlapping petals carry soft reflected light under the translucent disc.
    for i in range(19):
        a = i*tau/19+.02*sin(i*11)
        oval((562+15.1*cos(a),235+13.8*sin(a),-2),(rand(6.3,8.6),1.63,1.27),
             scale((164,136,118),rand(.8,1.15)),'enamel',a,sides=8,rings=4)
    flower(562,235,20.4,0,1.03)
    layer(-4.55)
    for x,y,w,h in [(108,357,23,16),(128,360,18,18),(152,367,25,14),(144,350,4,11)]:
        oval((x,y,0),(w,h,14),worn((40,37,28)),rough=.16)


def dock():
    layer(0)
    beam((117,296,18),(503,296,18),12,14,(27,20,19))
    beam((108,286,-24),(511,286,-24),3.5,4,(66,47,33))
    cuts = [111+i*395/35+.88*sin(1.44*i)*sin(i*pi/35) for i in range(36)]
    for i,(left,right) in enumerate(zip(cuts,cuts[1:])):
        x = (left+right)/2
        def board(p,n):
            key = 1+.14*cos((p.x-169)/63)-.16*exp(-((p.x-495)/42)**2)
            seam = abs(p.x-x)/5.24
            edge = max(0,-.68*n.x-.73*n.y)**10
            light = .40-.66*n.y-.14*n.z+.58*edge
            return scale((107,83,61),key*t*light*(1-.20*seam))
        t = rand(.86,1.11)
        end = V((x+rand(-.96,.96),289+rand(-.79,.79),rand(37,43)))
        width = right-left-rand(.52,1.19)
        beam((x,289,-25),end,width,4,board,bevel=rand(.70,1.44))
        # Broken strips of raw wood on the leading bevel.
        for j in range(i%3):
            start = end+V((rand(-.43,.08)*width,-1.98,-.51))
            rod(start,start+V((rand(.14,.39)*width,.05,-.16)),.30,
                scale((155,123,88),rand(.67,1.04)),end=.11,sides=5)
    # Anchor each irregular span behind the pilings at the brace depth.
    for x,y,u,v,bow in [(137,304,239,299,-1),(232,299,306,303,.7),
                         (297,301,406,305,.9),(395,305,492,302,-.69)]:
        path = []
        for j in range(8):
            t = j/7
            path.append((320+(x+(u-x)*t-320)*.94,y+(v-y)*t+bow*sin(pi*t)+rand(-.38,.38),
                         34+sin(5*t),rand(1.84,2.45)))
        sweep(path,worn((52,45,38)),'timber',8,rough=.09)
    for x,lean,top in [(142,-4,278),(234,-.8,280),(301,-1,278),(401,1.7,281),(488,1,281)]:
        # Tuck posts against the lip to shorten their projected waterline.
        u = 320+(x-320)*.937
        # A dark wet foot narrows into its reflection.
        beam((u+lean,308,36),(u+lean,315,36),7.8,8,(20,19,16))
        beam((u,top,36),(u+lean,310,36),8.1,9,worn((39,33,26)))
        beam((u-3,top+3,41),(u+lean-3,309,41),1.1,1,worn((70,57,42)))
        beam((u-4.5,top+2,36),(u+4.5,top+2,36),3,10,worn((46,35,26)))
    # Suspended boards. Leave the exact standing plane through each centre.
    pole_depth = .78
    right_pole = (528,49,502,293)
    shelves = [(10,87,151,6,(162,126,69),.05),
               (259,383,187,8,(110,91,61),.19),
               (463,532,215,6,(92,73,48),.22),
               (466,536,112,6,(83,60,41),.04)]
    for a,b,y,count,wood,tilt in shelves:
        right = a > 450
        lower = right and y == 215
        slope = .05 if lower else (-.044 if y in (151,112) else 0)
        if lower:
            # Overhang the uphill edge and keep the midpoint at lane height.
            a -= 1
            b -= 2
            beam((b-12,y+3,-4),(b+5,y+4,-4),4,11,worn(wood))
        if y == 151:
            a += 7
            b -= 5
        if y == 112:
            a += 3
            b -= 4
        w = (b-a)/count
        under = (93,72,40) if y==151 else (40,32,24)
        beam((a+8,y+4-26*slope,-6),(b-8,y+4+26*slope,-6),3 if right else 5,13,worn(under))
        if right:
            # Convert the post anchor from its projected layer to dock units.
            x0,y0,x1,y1 = right_pole
            joint = y+(16 if lower else 11)
            post = x0+(x1-x0)*(joint-y0)/(y1-y0)
            k = 1+pole_depth/D
            anchor = (320+(post-320)*k,180+(joint-180)*k,-38*pole_depth)
            for tip in (a+11,b-7):
                beam(anchor,(tip,y+4,-9),3 if lower else 2.1,4,worn((61,48,31)))
            beam((a+4,y+4-29*slope,1),(b-4,y+4+29*slope,1),3,4,worn((48,36,24)))
        for i in range(count):
            x = a+(i+.5)*w
            t = rand(.81,1.12)
            front = rand(9,16)
            color = scale(wood,t*(.75 if lower else 1))
            row = y+1.7+slope*(x-(a+b)/2) - (1.8 if y == 151 else 0)
            gap = 2.38 if lower else 1.28
            beam((x,row-15*tilt,-15),(x+rand(-1.3,1.3),row+front*tilt+rand(-.39,.39),front),
                 w-gap,2.39 if right else 3.4,worn(color) if right else color)
    layer(pole_depth)
    for x,y,u,v,c,r in [(16,73,63,295,(82,63,35),5.57),(*right_pole,(54,43,29),6.3)]:
        def pole(p,n):
            g = .92-.29*n.x+.17*n.z-.44*(p.y-y)/(v-y)
            if x>450:
                g *= 1-.56*min(1,max(0,(p.y-90)/45))
                g += .19*max(0,-.78*n.x+.62*n.z)**18
            return scale(c,g+.36*max(0,-.93*n.x+.36*n.z)**12)
        sweep([(x+(u-x)*t+.49*sin(11*t),y+(v-y)*t,0,r+.52*t+.2*cos(14*t))
               for t in (0,.14,.25,.39,.6,.81,1)],pole,'timber',18,rough=.042)
        oval((x,y,0),(r,1.8,r),c,'timber',.2)
    rod((521,115,0),(518,142,0),6.3,(14,13,15),end=6.5)
    for y in (128,145,162,255):
        x = 16+(y-73)*.212
        rod((x-1,y-3,0),(x,y+2,0),10,worn((89,65,38)))
    # Overlapping turns around the leaning mast and its taut guy line.
    for i,y in enumerate((132,135,138,141,251,254,257)):
        x = 16+(y-73)*.212
        sweep([(x+8*cos(t),y-1.5*cos(t)+.6*sin(t+i),8*sin(t),1.23+.22*sin(2*t+4*i))
               for t in (j*tau/20 for j in range(21))],
              worn((140,119,78) if i<4 else (91,69,39)),'timber',8)
    # Terminate the port line on the projecting tip of the roof.
    k = (1+2.8/D)/(1+pole_depth/D)
    rod((31,143,7),(320-108*k,180-94*k,(pole_depth-2.8)/unit),1.36,lambda p,n: scale((247,209,121),.67-.84*n.y+.12*n.z))
    layer(2.8)
    # Attach the far end to the leaning pole in its own depth plane.
    post_x = 528-26*(171-49)/244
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
    layer(1.93)
    cx,cy = 327,248
    def point(a,r,z):
        return (cx+r*cos(a),cy+r*sin(a),z)
    def wet_oak(p,n):
        glint = max(0,-.65*n.y+.74*n.x+.25*n.z)**19
        edge = max(0,-.56*n.x-.79*n.y+.25*n.z)**12
        # Balcony occlusion tapers down the spokes. A second cast shadow
        # follows the cracked strut crossing the wheel.
        shade = min(1,max(0,(p.y-202+.1*(p.x-cx))/37))
        ao = (.64+.37*shade)*(1-.40*exp(-((p.y-260+.31*(p.x-295))/10)**2))
        return scale((57,49,43),ao*(.81-.26*n.y+.13*n.z+glint*1.52+edge*1.21))
    for radius,thick,z in [(46,5.5,0),(12,2.6,6)]:
        sweep([(*point(tau*i/64,radius,z),thick) for i in range(65)],
              lambda p,n: scale(wet_oak(p,n),.78),'timber',10,rough=.025)
    for i in range(10):
        a = .30+i*tau/10
        beam(point(a,8,0),point(a,45,0),7.1,7,wet_oak,bevel=1.65)
        beam(point(a-.27,46,4),point(a+.27,46,4),8,3,lambda p,n: scale(wet_oak(p,n),.75),bevel=1.1)
        oval(point(a,45,5.7),(1.25,1.25,1),wet_oak,'enamel')
        oval(point(a,16,4),(1,1,1),worn(scale((79,74,61),.73+.26*sin(4*a))),'enamel')
    oval((cx,cy,4),(11,11,5),wet_oak,'timber')
    # A thin wet catchlight on the exposed shoulder of the rim in W3.
    sweep([(*point(-.92+i*.041,51,8),.51*sin(i*pi/13)+.04) for i in range(14)],
          (87,79,66),'enamel',7)
    for i in range(9):
        oval((297+rand(0,64),rand(261,282),5),(12,9,6),(37,31,29),rough=.21)
    # Angular scree spilling below the wheel between the frame legs.
    for x,y,w,h in [(295,277,9,12),(305,269,10,13),(314,278,8,11),(329,274,9,10),(342,270,10,9),(354,266,7,10),
                    (345,283,12,6),(362,276,8,12),(328,284,8,7)]:
        cobble((x,y,15),(w,h,7),.42*sin(x),(61,54,49))
    # Splintered crossbar with a dark underside, split grain and iron dogs.
    for i in range(7):
        x,y = rand(304,359),rand(270,280)
        cobble((x,y,10),(rand(6,12),8,6),rand(-.7,.7),(49,43,37))
    beam((295,266,14),(371,241,15),19,12,worn((38,32,28)),bevel=1.8)
    beam((297,258,18),(331,249,17),12,11,worn((54,47,42)),bevel=1.6)
    beam((329,249,17),(368,236,18),13,11,worn((49,43,38)),bevel=1.9)
    for i in range(14):
        x = rand(300,353)
        y = 262-.32*(x-300)+rand(-8,7)
        sweep([(x,y,22,.08),(x+6,y-2,22.7,rand(.22,.85)),
               (x+rand(9,16),y-4,22,.12)],(21,17,15) if i%3 else (85,68,49),'timber',5)
    for x,y,dx in [(300,254,10),(367,228,12)]:
        beam((x,y,23),(x+dx,290,23),9.7,8,worn((52,44,37)),bevel=1.5)
        beam((x-3,y+5,26),(x+dx-2,284,27),2,2,worn((68,56,45)))
        beam((x-4,y+8,27),(x+6,y+5,27),3.6,2,(28,24,23),'enamel')
        oval((x+1,y+7,28),(1.25,1.25,1),(121,106,84),'enamel')
    layer(.55)
    beam((259,189,0),(385,189,0),8,12,worn((42,34,22)))
    for x in (267,375):
        beam((x,188,0),(x+rand(-3,3),288,0),4,5,(38,26,21))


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
            stain = .09*cos(37*u+5*v)+.08*sin(23*v-19*u)+.19*grit
            wear = max(0,grit-.87)*2.2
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
    def emboss(p,n):
        # Distress the gold without losing the stems on the shadow side.
        flake = sin(1.81*p.x+1.3*p.y)*cos(3.8*p.y-.4*p.x)
        west = exp(-((p.x-184)/20)**2)
        return scale((147,122,89),.86+.23*west-.19*n.y+.32*flake)
    for i,letter in enumerate('RESTAURANT'):
        for line in strokes[letter]:
            path = []
            for j in range(0,len(line),2):
                u = 180+i*7.24+int(line[j])*.79
                v = 151.4+int(line[j+1])*1.08-(u-178)*.054+.11*sin(u*2.4)
                path.append(V((u,v,10,rand(.70,.85))))
            # Abraded enamel and short patches of exposed base metal.
            strokes_3d = []
            for a,b in zip(path,path[1:]):
                steps = max(1,round((b.xyz-a.xyz).length))
                for k in range(steps):
                    point = a.lerp(b,k/steps)
                    point.w *= rand(.76,1.14)
                    strokes_3d.append(point)
            strokes_3d.append(path[-1])
            sweep([(x+.22,y+.70,9,r*1.37) for x,y,z,r in path],(42,29,20),'enamel',7)
            sweep(strokes_3d,emboss,'enamel',7)


def store():
    layer(3.35)
    beam((175,230,-14),(272,230,-14),115,20,(26,19,17))
    for i in range(12):
        x = 179+i*7.7
        plank = scale((74,58,47),rand(.68,1.06))
        def wall(p,n):
            shade = .27+.73*min(1,max(0,(p.y-190)/24))
            if p.x>239:
                shade *= 1-.46*exp(-((p.y-225+(p.x-248)*1.4)/13)**2)
            return scale(plank,shade*(.8+.24*n.z))
        lean = rand(-1,1)
        for a,b in [(186,192),(192,211),(211,236),(236,266)]:
            beam((x+lean*(a-186)/80,a,0),(x+lean*(b-186)/80,b,0),7.35,5,wall)
    # One solid recessed door leaf. The top lintel shades the panel.
    def door(p,n):
        light = .58+.38*min(1,max(0,(p.y-202)/15))
        return scale((76,55,41),light*(.81+.17*n.z-.16*n.x))
    for a,b in [(199,213),(213,244)]:
        beam((220,a,5),(220,b,5),27,4,door)
    for x in (207,234):
        beam((x,198,8),(x,245,8),3.1,3,(63,44,32))
    beam((206,202,9),(236,202,9),4,3,(37,26,21))
    beam((225,222,9),(225,227,9),2,2,(45,35,26),'enamel')
    oval((224,224,11),(1.42,1.18,1),worn((81,65,45)),'enamel')
    for y in (242,250,278):
        beam((176,y,9),(265,y,9),6,6,(48,34,27))
    beam((137,263,-1),(193,263,-1),12,20,(117,92,56))
    for x in (163,177,263):
        beam((x,203,4),(x,275,4),3,3,(34,23,16))
    beam((157,208,4),(183,205,4),3,13,(79,59,32))
    for x in [197,241]:
        beam((x-22,267,14),(x+21,266,14),18,8,worn((72,57,47)),'rock',2)
    # Low chest behind the step. Uneven bands wrap the curved lid.
    beam((204,253,22),(233,252,22),10,8,worn((64,42,31)))
    beam((202,249,22),(234,248,22),3.1,9,worn((89,63,44)))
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
    # Olive glass with a short neck and a white shoulder glint.
    def bottle(p,n):
        band = max(0,.38*n.x+.92*n.z)**21
        edge = max(0,-n.x)**8
        through = .46+.17*n.z+.46*band+.35*edge+.11*sin(.64*p.y)
        return scale((113,111,77),through*(.72+.28*min(1,(242-p.y)/7)))
    sweep([(197,241,14,4),(197,239,14,5),(197,232,14,5.25),(197,229,14,4.25),
           (197,226,14,2.4),(197,219,14,2.1),(197,217,14,2.6)],bottle,'enamel',18)
    oval((198,229,18.5),(.98,2.1,.8),(255,252,223),'enamel',-.28)
    rod((197,217,14),(197,219,14),2.6,(88,81,48),'enamel')
    rod((196,242,13),(196,244,13),7.96,worn((70,57,43)),'timber')
    # Battered pot with a flared rim, loop handle and pale chipped glaze.
    def ceramic(p,n):
        wear = .20*cos(p.x*1.9-p.y)*sin(p.z*2.3)+.18*sin(p.y*3.4+p.x)
        return scale((107,90,67),.80-.29*n.y+.33*n.x+wear)
    sweep([(247,243,16,4.6),(247,240,16,6.35),(247,235,16,6.75),
           (247,233.5,16,7.7),(247,233.5,16,6.1),(247,236,16,5.7)],ceramic,'enamel',16,.05)
    for x,a in [(242,-.68),(252,.81)]:
        oval((x,234,20),(1.95,4.65,2.23),worn((143,130,109)),'enamel',a)
    rod((242,236,22),(248,239,23),.58,(203,190,150),'enamel')
    sweep([(252,237,17,.87),(256,236,17,.96),(257,240,17,.93),
           (251,242,17,.84)],(145,126,91),'enamel')
    rod((246,242,16),(246,244,16),8.2,worn((101,83,65)),'timber')
    for x,y,w in [(155,245,7),(178,241,8)]:
        sweep([(x,257,11,w-.5),(x+1,y+6,11,w+1),(x-2,y-4,11,w-.5)],
              worn((52,41,27)),'timber',13,rough=.11)
        oval((x-2,y-4,11),(w-.5,1.5,w),(36,27,18),'timber')
        for row in (y-3,y+2,253):
            rod((x-1,row,11),(x-1,row+1.34,11),w+.78,worn((49,42,35)),'enamel')
    beam((161,253,18),(173,253,18),8,6,worn((88,67,44)))
    beam((202,253,17),(237,253,17),2.5,6,worn((71,55,38)))
    beam((218,237,12),(219,245,12),4,4,worn((68,47,32)))
    # Closely spaced glazed tiles with hollow ends and a narrow drip edge.
    beam((173,188,6),(263,188,6),2,15,(28,19,17))
    for i in range(16):
        x = 177+i*5.5
        tip = 185+rand(-1.22,1.22)
        rod((x+6,168,-4),(x,tip,14),3.42,scale((55,45,39),rand(.71,1.21)),end=2.84)
        oval((x,tip,14.8),(2.42,1.69,1.58),(22,17,16),'timber')
        rod((x+2,tip-2,15),(x+4,tip-7,10),.43,worn((60,48,39)))
    beam((174,188,17),(262,187,17),1.64,2,(62,44,34))
    beam((173,175,-10),(260,175,-10),21,6,(30,20,13))
    layer(2.95)
    # Layer the convex wooden arch behind the lip of the inset sign.
    def dome(p,n):
        spec = max(0,.89*n.z-.39*n.x-.26*n.y)**42
        glare = exp(-((p.x-205)/10)**4)
        return scale((105,86,62),.59-.49*n.x-.14*n.y+.39*spec+.52*glare)
    oval((215,144,0),(26,17.9,5),dome,'enamel',sides=48,rings=20)
    for i in range(19):
        a = (i+.5+.31*sin(i*19.7))*pi/19
        rod((215-20*cos(a),144-14*sin(a),2),(215-24*cos(a),144-17.5*sin(a),4),
            .44+.24*sin(i*2),dome,'enamel',end=.64+.35*cos(i*4))
    for radius,z,c in [(1.8,4,(94,73,49)),(1.03,6.14,(158,134,98))]:
        sweep([(215-24*cos(t),144-17.5*sin(t)+.25*sin(17*t),z,radius*(.91+.29*sin(21*t)))
               for t in (j*pi/28 for j in range(29))],
              lambda p,n: scale(c,.77-.48*(p.x-215)/24-.17*n.y+.28*cos(p.x*1.2)*sin(p.y*3)),'enamel',8)
    # Continuous brushed face across the three supporting planks.
    def fascia(u,v):
        wash = .80+.80*exp(-(u/.42)**2)-.15*v
        glint = .39*exp(-((u-.58)/.24)**2-((v-.14)/.24)**2)
        glint += .19*exp(-((v-.48+.27*(u-.51))/.094)**2-((u-.66)/.27)**2)
        return scale((83,66,50),wash+glint+.023*sin(v*77))
    for y in (148,156,164):
        beam((173,y,4),(256,y-5,4),8,7,(59,44,34))
    stained_face((173,144.6,7.65),(83,-5,0),(0,23.4,0),62,44,fascia,.48)
    for y in (145,168):
        beam((174,y,8),(256,y-5,8),1.32,2,worn((167,143,104)))
    for x in (175,254):
        y = 145-(x-174)*.060
        beam((x,y,8),(x+.8,y+24,8),1.8,2,worn((115,93,66)))
    # Flat iron straps wrap over the top and continue onto the roof tiles.
    for x in (186.05,243.9):
        y = 144-.06*(x-174)
        steel = (126,100,67) if x<200 else (83,65,46)
        beam((x-.6,y-6,12),(x+.5,175,12),2.18,2,worn(steel),'enamel')
        beam((x-.6,y-6,12),(x-1,y-5,2),2.6,1.7,worn(steel),'enamel')
        beam((x+.5,175,12),(x,180,-2),2.2,2,worn(steel),'enamel')
        rod((x-1.35,y-5,13),(x-.4,174,13),.49,(205,174,119),'enamel')
        for v in (y-3,y+2,y+22,173):
            oval((x,v,13),(1.25,1.21,.92),worn((178,153,116)),'enamel')
    sweep([(230,134,3,.61),(236,128,1,.6),(245,113,-1,.7)],(77,59,40),'enamel')
    # Bright chips catch the sun across the crest and right mounting strap.
    for i in range(46):
        x = rand(191,238) if i<24 else rand(181,252)
        y = rand(144-15*(max(0,1-((x-215)/24)**2)**.5),144) if i<24 else rand(142,166)
        z = 8.1 if 146<y<161 and i%5 else 10.8
        tint = (232,215,174) if i%4 else (37,26,20)
        beam((x,y,z),(x+rand(.4,3),y+rand(-.8,.5),z),rand(.32,.87),.4,
             scale(tint,rand(.51,1.34)*(.68 if x<225 else 1.04)),'enamel')
    for i in range(18):
        x = rand(192,249)
        y = rand(140,148) if i%3 else rand(149,157)
        rod((x,y,11),(x+rand(.6,2.65),y-.48,11),rand(.22,.55),
            scale((221,198,157),rand(.70,1.10)),'enamel')
    letters()


def tower():
    layer(2.8)
    # Warm reflected light behind the spokes underneath the balcony.
    def wheel_recess(p,n):
        return scale((26,23,21),.82+.30*max(0,(p.y-199)/85))
    beam((260,190,-17),(388,190,-17),187,19,wheel_recess)
    beam((321,83,-15),(384,58,-15),42,21,(24,16,13))
    for i in range(13):
        x = 265+9.55*i
        y = 88-max(0,x-288)*.54
        k = .93+.19*cos(1.8*i)-.25*exp(-((x-367)/17)**2)
        def siding(p,n):
            # Sweep the eave shadow across the siding and under the sill.
            shadow_edge = 137-.36*(p.x-265)
            glow = min(1,max(0,(p.y-shadow_edge+13)/58))
            light = (.37+.73*glow)*(.50+.50*k)*(.74 if p.x<282 else 1.0)
            light *= (1+.10*exp(-((p.x-293)/14)**2)*glow)*(.84+.15*n.z-.11*n.x)
            if 303<p.x<350 and 146<p.y<181:
                light *= .42 if p.y<169 else .73
            light *= 1+.035*sin(.56*p.x+.04*p.y)-.11*exp(-((p.x-348)/7)**2)
            return scale((57+57*glow,38+68*glow,26+35*glow),light)
        def peeling(u,v):
            p = V((x+(185-y-(186-y)*v)*.041+9*(u-.5),y+(186-y)*v,2.1))
            sun = exp(-((p.y-174+.32*(p.x-295))/22)**2)
            graze = exp(-((u-.88)/.12)**2)*(.45+.55*cos(34*v+2.1*x))
            dirt = .30*exp(-((u-.12)/.27)**2)*(.54+.46*sin(13*v+x))
            streak = .07*sin(16*u+sin(5*v)+x)+.06*cos(7*v+x)
            base = scale(siding(p,V((0,0,1))),1+streak-dirt)
            return tuple(a+b*sun*(.09+graze*.65) for a,b in zip(base,(69,48,22)))
        stained_face((x-4.48+(185-y)*.041,y,2.1),(8.96,0,0),
                     ((y-186)*.041,186-y,0),9,65,peeling,.32)
        for a,b in [(y,112),(112,138),(138,153),(153,168),(168,186)]:
            beam((x+(185-a)*.041,a,0),(x+(185-b)*.041,b,0),9.09,4,siding,'enamel',.45)
    # The timbers at the stall corner sit in the eaves' shadow.
    beam((257,135,1),(258,188,1),6,9,(39,24,18))
    beam((271,119,5),(272,155,5),12,6,worn((70,52,39)))
    for x in (265,383):
        beam((x+1,100 if x==265 else 40,3),(x,278,3),10,11,(54,37,26))
    beam((388,177,-1),(431,226,-1),6,7,(40,27,19))
    beam((260,188,0),(386,188,0),11,20,(29,21,15))
    beam((260,192,9),(386,192,9),22,13,(24,18,15))
    # Four recessed lights with a timber sill and cantilevered slats.
    beam((327,97,5),(327,147,5),39,6,(32,20,15))
    # Smoky reflective glazing with the sunset reflected along the bevels.
    for x in (315,328):
        for y in (102,122):
            rows = []
            for j in range(9):
                row = []
                for i in range(6):
                    px,py = x+i*2.6, y+j*2.5
                    haze = exp(-((px-326+.42*(py-141))/7)**2)
                    value = .45+.27*j/8+.85*haze+.08*sin(i+j*2)
                    row.append(((px,py,12.2),i/7,j/10,scale((23,18,17),value)))
                rows.append(row)
            grid('enamel',rows)
    for x in (315,328,341):
        beam((x+1,102,13),(x,143,13),1.54,1.9,worn((89,75,57)))
    for y in (102,122,142):
        beam((314,y,13),(342,y+.7,13),1.55,1.9,worn((94,81,63)))
    # Inset shutter beneath the little awning, with a sun-bleached foot.
    def shutter(u,v):
        light = .35+.88*v+.08*sin(16*u+v)+.06*cos(8*v+u)
        return scale((61,55,35),light)
    beam((327,154,4),(327,181,4),27,3,(31,23,18))
    stained_face((315,155,5.65),(24,.5,0),(-.7,24,0),22,23,shutter,.34)
    beam((314,179,6),(339,180,6),1.95,2,worn((84,72,44)))
    beam((306,153,7),(349,153,7),7,6,(31,22,15))
    for i in range(5):
        x = 310+i*8.6
        z = 24+1.8*sin(2*i)
        beam((x,150.8,6),(x-2,157+.51*cos(i),z),8.06,2.7,(129,106,74))
        beam((x-5.84,155.4,z),(x+1.9,155.5+.47*cos(i),z),.64,1,(103,84,59))
    beam((314,144,13),(343,144.5,13),4.8,2,worn((94,78,55)))
    for x in (310,344):
        beam((x,156,17),(x,170,4),3,4,(42,29,19))
    # Gouged timber board reading 功夫 beside the window.
    beam((369,74,7),(366,136,7),21.7,5,worn((74,55,39)))
    def plaque(u,v):
        shade = .34+.74*min(1,1.8*v)+.15*cos(7*u+2*v)+.06*sin(21*u-v)
        return scale((89,70,45),shade)
    stained_face((359,74,9.6),(20,.7,0),(-3,61,0),18,56,plaque,.37)
    for x in (359,379):
        beam((x,74,10),(x-3,136,10),1,1.6,worn((88,63,42)))
    for y,x in ((75,369),(135,366)):
        beam((x-10,y,10),(x+10,y+1,10),1.12,2,worn((58,43,31) if y==75 else (136,105,68)))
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
        ink = []
        for a,b in zip(stroke,stroke[1:]):
            steps = max(1,round((V(b)-V(a)).length))
            for j in range(steps):
                x,y,r = V(a).lerp(V(b),j/steps)
                ink.append((369-.05*(y-74)+.92*(x-366.5)+.31*sin(y*1.8),
                            y+1,10.2,r*(.83+.32*sin(3*x+y))))
        x,y,r = stroke[-1]
        ink.append((369-.05*(y-74)+.92*(x-366.5),y+1,10.2,r))
        def pigment(p,n):
            drag = .12*cos(1.4*p.x+.6*p.y)+.095*sin(3.1*p.y-p.x)
            return scale((156,129,87),.61+.24*min(1,(p.y-79)/34)+drag)
        sweep(ink,pigment,
              'enamel',9,rough=.025,flatten=.46)
    # Bracket and tapered glass street lamp.
    sweep([(386,104,0,1.8),(394,100,0,1.5),(401,101,0,1.5),(403,105,0,1)],(55,39,22))
    sweep([(402,76,0,.3),(402,81,0,7.3),(402,85,0,7)],(69,51,30),'enamel')
    sweep([(402,95,0,5.6),(402,97,0,4.4),(402,101,0,1.6)],(69,51,30),'enamel')
    rod((402,85,0),(402,95,0),6.55,(149,126,79),'glass',end=5.4,sides=6)
    for i in range(6):
        a = tau*i/6
        rod((402+7*cos(a),83,7*sin(a)),(402+6*cos(a),96,6*sin(a)),.60,(49,36,25))
    # Tilting mug on the near balcony, open end facing out.
    layer(0)
    sweep([(370,177,2,3),(371,179,5,5.1),(374,183,11,4.3),
           (374.4,183.5,12,3.6),(373,182,10,2.9)],worn((98,79,52)),'enamel')
    oval((374,183,11),(3,2.6,1.1),(40,29,19),'enamel')
    sweep([(376,179,7,.8),(379,179,7,.94),(379,182,8,.8),
           (377,183,9,.64)],(122,104,75),'enamel')
    # Rolled tin lip and the short sharp reflection above the handle.
    sweep([(374.4+3.95*cos(t),183.3+3.73*sin(t),13-.64*sin(t),.61)
           for t in (i*tau/28 for i in range(29))],
          lambda p,n: scale((195,173,131),.87-.36*n.y+.26*cos(1.8*p.x)),'enamel',8)
    rod((368.6,176.4,5),(373,179,11),.62,(222,202,152),'enamel')
    layer(2.8)
    rod((279,105,11),(279,119,11),3.34,(129,91,60),'enamel')
    for y in (105,117):
        rod((279,y,11),(279,y+1.8,11),3.7,(61,44,36),'enamel')
    oval((278,111,14),(.7,2,.8),(229,183,108),'enamel')
    for i in range(6):
        beam((223+5.8*i,102+5.6*i,1),(275,102+5.6*i,1),11,12,(41,30,21))
    # Sweep the deep curved roof and fascia along the W1 eave.
    def roof_point(i):
        return 217+184*i,86+20*i-88*i*i+3*sin(5*i),12
    for i in range(27):
        x,y,z = roof_point(i/27)
        u,v,_ = roof_point((i+1)/27)
        inset = 6*max(0,1-i/4)
        beam((x+inset,y+10,0),(u+.4+inset,v+10,0),22,22,(21,18,17))
        beam((x+inset,y+5,11),(x+3+inset,y+15,11),2.4,3,(37,33,28))
        beam((x+inset,y+20,10),(u+.6+inset,v+20,10),6,7,(34,30,26))
        beam((x,y-1,-16),(x,y+1,14),8.2,4,(68,50,32))
    beam((211,80,0),(213,87,0),2.4,4,(117,93,52))
    for i in range(3):
        x = 224+i*6
        beam((x+4,105+6*i,4),(x+8,115+6*i,4),5.7,14,(45,35,28))
    # Set the lower rail back to follow the inset end of the fascia.
    for start,delta,r,c in [(0,2,4,(38,34,31)),(0,-1.9,2.2,(164,150,124)),(2,15,1.2,(46,38,29))]:
        rail = [roof_point(i/40) for i in range(start,41)]
        sweep([(x,y+delta,15,r) for x,y,z in rail],c,'timber')


def whale():
    layer(4.0)
    beam((325,49,1),(373,28,1),10,10,(47,34,25))
    for x in (253,320):
        beam((x,40,0),(x,92,0),9,10,(44,32,20))
    beam((248,54,0),(338,54,0),14,19,(46,38,24))
    for y in (57,67,74):
        beam((249,y,0),(335,y-.6,0),5,7,worn((109,90,58) if y==67 else (43,35,23)))
    def glaze(p,n):
        # Broken skylight across the lacquered olive shoulder. Retain the
        # reflected sunset on the throat and a dark contact band on the belly.
        light = .74-.16*n.y+.23*n.z-.36*max(0,n.y)
        # The painted lip follows the upturned snout into the hinge.
        lip = 36+.15*(p.x-150)
        if p.x < 226 and p.y > lip:
            light *= .37+.63*exp(-((p.y-lip)/2.0)**2)
        socket = exp(-((p.x-218)/12)**2-((p.y-41)/8.5)**2)
        light *= 1-.48*socket
        light *= 1-.24*exp(-((p.x-217)/36)**2-((p.y-31)/6)**2)
        light += .24*exp(-((p.x-208)/25)**2-((p.y-49)/6)**2)
        glow = .78*exp(-((p.x-252)/43)**2-((p.y-43)/15)**2)
        # Warm bounce just above the darker saddle.
        glow += .68*exp(-((p.x-267)/36)**2-((p.y-52)/5.4)**2)
        # A broken reflection of the sky follows the convex shoulder.
        u = p.x-293-.22*(p.y-33)
        v = p.y-35+.08*u
        # Distort the reflected band over small pits in the glaze.
        pit = sin(2.13*p.x+p.y)*cos(1.56*p.y-.48*p.x)
        sheen = .53*exp(-((u+pit*2)/12.5)**4-((v+pit*2)/12)**4)
        sheen += .26*exp(-(u/31)**2-(v/19)**2)
        sheen += .83*exp(-((p.x-348)/23)**2-((p.y-39)/9)**2)
        sheen += .95*exp(-((p.x-401)/16)**2-((p.y+2)/11)**2)
        sheen *= .98+.08*sin(p.x*.84+p.y*.42)+.18*pit
        sheen *= 1-.44*exp(-((v-.64*u-4)/1.48)**2-(u/11)**2)
        rim = max(0,-n.y)**18 + .66*exp(-((p.x-369)/42)**2-((p.y-32)/5)**2)
        ridge = exp(-((v-.64*u-6.1+pit)/1.25)**2-(u/11)**2)
        return tuple(min(255, a*light+b*glow+c*sheen+d*rim+ridge*34) for a,b,c,d in
                     [(116,76,65,69),(106,72,106,66),(66,28,162,56)])
    # Keep the belly in the saddle and the fluke at the eave.
    path = [(153,16,.2),(153,16,17),(155,17,24),(159,18,28),(174,21,30),
            (203,23,32),(232,24,34),(259,24,35),(273,24,35),(283,24,34),
            (291,24,33),(302,25,31),(322,28,24),(344,29,20),(363,24,14),
            (380,15,10),(394,3,8),(401,-6,2)]
    rows = []
    # Extra samples along the shoulder break up the painted reflection.
    profile = []
    for a,b in zip(path,path[1:]):
        steps = max(1,round((b[0]-a[0])/1.15))
        profile.extend(V(a).lerp(V(b),i/steps) for i in range(steps))
    for x,y,r in profile+[path[-1]]:
        row = []
        for j in range(97):
            a = j*tau/96
            n = V((min(0,(x-158)/11),sin(a),cos(a))).normalized()
            p = V((x,y+r*sin(a),r*.87*cos(a)))
            p.z -= 5.5*exp(-((x-218)/9)**2-((p.y-42)/6)**2)*max(0,n.z)
            row.append((p,x/85,j/96,glaze(p,n)))
        rows.append(row)
    grid('lacquer',rows)
    for x,y,w,h,a in [(391,-10,17,6,1.1),(406,6,19,5.7,.27)]:
        oval((x,y,1),(w,h,8),glaze,'enamel',a,sides=28,rings=14)
    sweep([(391,10,6,.27),(399,8,7,1.8),(408,3,8,2.5),(410,-1,8,1.2)],
          (77,73,54),'enamel',12)
    sweep([(403,6,8,.38),(409,4,9,1.02),(415,6,9,1.25),(421,10,9,.41)],
          (159,158,132),'enamel',9)
    # Eye set into the flank, lower jaw and small teeth along its edge.
    def lid(p,n):
        return scale((83,72,40),.73+.18*n.z-.43*n.y+.11*n.x)
    # Sink the eyeball inside a recessed orbital ring. A thin inner lid
    # catches bounced amber light under the projecting brow.
    oval((218,42,21),(7.6,4.6,2.4),(47,36,22),'enamel',-.13)
    oval((218,42,22),(4.6,3.45,1.9),(88,76,52),'enamel',-.15)
    oval((218,42,23.5),(2.6,2.6,1.5),(25,20,16),'enamel')
    oval((218.6,41.5,25),(.88,1,.55),(238,234,210),'enamel')
    oval((221.6,41.8,23.6),(1.37,.88,.8),(153,139,100),'enamel')
    sweep([(208,44,24,.28),(212,38,25,1.53),(218,36.6,26,2.14),
           (224,38,26,2.07),(227,42,24,.46)],lid,'enamel')
    sweep([(210,43,24,.24),(214,45,24,.98),(218,46,23,.91),(224,44,24,.18)],
          (114,103,64),'enamel',9)
    def jaw(p,n):
        glint = exp(-((p.x-198)/19)**2)*max(0,-n.y+.34*n.z)**6
        ridge = exp(-((p.y-64+.22*(p.x-184))/2.5)**2-((p.x-190)/24)**2)
        return scale((137,111,73),.62-.29*n.y-.19*n.z+.54*ridge+.3*glint)
    sweep([(165,68,0,1),(169,68,0,2.35),(187,67,0,4),(201,65,0,4.7),(218,61,0,6.8),(227,60,0,6.7),
           (249,51,0,8)],jaw,'enamel',24,flatten=1.65)
    sweep([(166,68,2,.15),(175,66,6,.59),(201,61.8,6,.57),
           (217,56,8,1.55),(236,54,8,.67)],(61,39,22),'enamel',9)
    sweep([(166,68,1,.1),(178,65.9,6,.55),(191,63.6,7,.84),
           (205,60.4,9,.93),(216,57.7,10,.13)],(184,151,97),'enamel',8)
    for i in range(10):
        x = 175+3.85*i+.31*sin(i)
        y = 65.1-.17*(x-175)-.095*max(0,x-200)
        sweep([(x,y+.52,4,1.26),(x+.12,y-1,4,.90),(x+.63,y-2.43+.34*cos(i),4,.19)],
              lambda p,n: scale((245,228,186),.68+.20*n.z-.24*n.x-.12*n.y),'enamel',9)
    # The pectoral fin curls down at the tip over a charcoal contact edge.
    def fin(p,n):
        shadow = max(0,n.y+.31*n.x)
        light = .92-.27*n.x-.23*n.y-.73*shadow+.06*sin(.44*p.x+.81*p.y)
        return scale((132,119,65),light)
    sweep([(235,54,24,.25),(237,54,25,3.3),(243,54,27,5.9),(251,55,27,7.9),
           (257,55,27,9.6),(260,54,26,9.4),(262,51,25,5),(264,49,24,1)],
          fin,'enamel',20,flatten=.79)
    sweep([(236,55,26,.18),(243,60,29,1.07),(255,65,28,1.28),
           (260,63,27,1.04),(263,52,26,.1)],(44,33,18),'enamel',8)

    # Arched saddle opening with a recessed back, inner reveal and brass grille.
    rows = []
    for z,rx,ry,tint in [(20,0,0,(28,23,17)),(21,15,14,(32,28,20)),
                         (26,15.5,14.8,(47,39,25)),(26,16.7,16,(80,67,39)),
                         (20,17,16.4,(39,31,17))]:
        row = []
        for i in range(33):
            a = pi*i/32
            row.append(((316-rx*cos(a),55-ry*sin(a),z),i/32,z/10,scale(tint,.73+.35*cos(a))))
        rows.append(row)
    grid('timber',rows)
    for y,w in [(52,15.2),(59,15.6)]:
        beam((316-w,y,26),(316+w,y-.42,26),1.3,1.8,worn((166,155,120)),'enamel',.25)
        beam((316-w,y+.83,25),(316+w,y+.41,25),.84,1,(48,38,24))
    beam((316,55,27),(314,69,27),4,4,(73,64,44))
    oval((326,42,27),(1.84,1.5,1.1),worn((149,140,111)),'enamel')
    beam((306,47,23),(309,38,21),.84,2,(45,37,25))
    beam((245,57,0),(254,69,2),5,8,(49,37,27))


def basket():
    # W1 and W2 goal. Kept separate from the permanent stage for other modes.
    layer(0)
    def glaze(p,n):
        spot = exp(-((p.x-130)/14)**2-((p.y-274)/12)**2)
        rim = max(0,-n.y-.2*n.x)**9
        ao = 1-.52*max(0,(p.y-279)/8)
        patina = .04*sin(.6*p.x+.7*p.z)*cos(p.y*.75)
        patina += .12*max(0,.94*n.z-.34*n.x)**24-.15*max(0,n.x)**2
        # Crazed glaze catches a narrow reflection just below the lip.
        fleck = max(0,sin(2*p.x+.4*p.z)*cos(3*p.y))**5
        return scale((179,141,88),ao*(.66+.40*spot+.53*rim-.12*n.x+patina+.12*fleck))
    rows = []
    # A slightly skewed body keeps the lip centered over the foot in W1.
    def bowl_point(y,r,a):
        return V((138+r*(cos(a)+.32*sin(a)),y,1.37*r*sin(a)))
    outer = [(287,0),(287,15),(284,20),(278,24.8),(274,26.2),(270,27),(267,27.5),(264,27.7)]
    inner = [(264,25),(269,24),(276,21),(283,14),(283,0)]
    for y,r in outer+inner:
        row = []
        for i in range(49):
            a = i*tau/48
            p = bowl_point(y,r,a)
            shade = glaze(p,V((cos(a),.2,sin(a))))
            if len(rows) >= len(outer):
                shade = scale(shade,.73+.44*min(1,(y-265)/7))
            row.append((p,i/48,(y-266)/24,shade))
        rows.append(row)
    grid('basket',rows)
    for y,radius,rim in [(264,27.7,1.25),(267,27.5,.54),(285,17,1.35)]:
        sweep([(*bowl_point(y,radius,i*tau/48),rim) for i in range(49)],glaze,'basket',12)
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
    for x in (270,281,291,301,310,321,330,339,349,359,369,378):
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
    beam((147,258,15),(180,258,17),5.6,12,worn((144,113,68)))
    beam((169,227,16),(169,259,16),4.5,4,worn((70,59,48)))
    for x,y in [(157,238),(170,245),(179,235)]:
        beam((x-1,y,19),(x+3,y+3,19),1.25,1,worn((138,135,109)),'enamel')
    # Set the blocks back from the posts. Small fractures catch grazing light.
    layer(1.85)
    cobble((480,273,8),(14,11,10),-.19,(43,40,39))
    cobble((414,264,11),(14,7,9),-.28,(62,56,51))
    for x,y,w in [(416,248,6),(432,233,4),(453,272,6),(471,262,7),(483,242,4)]:
        rod((x,y,19),(x+w,y-1,19),.58,(117,108,88),'rock',end=.12)
    layer(1.93)
    for i in range(5,10):
        a = .30+i*tau/10
        for radius in (24,35):
            rod((327+radius*cos(a),248+radius*sin(a),4),
                (327+(radius+6)*cos(a),248+(radius+6)*sin(a),4),
                .51,worn((78,71,63)),'enamel',end=.13)
    # Close the underside between the projecting balcony and the siding.
    # The low W3 sightline otherwise sees sunlit boards above the wheel.
    layer(2.8)
    beam((268,185,42),(378,185,42),6,62,(23,17,15))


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
