"""Blender 4.3 -b --python game/tools/blender/build_stage_glade.py

Survey coordinates throughout are in fighter heights, Y up. The only
conversion to Blender space is in export(). No source images are read.
"""
from collections import defaultdict
from math import sin, cos, pi, exp, tau
from pathlib import Path
import random
import bpy
import numpy as np
from mathutils import Vector
from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[2] / "assets/stages/glade"
TEX = OUT / "textures"
TEX.mkdir(parents=True, exist_ok=True)
rng = random.Random(14021)
r = rng.uniform
V = Vector
N = 1024
np_rng = np.random.default_rng(242)
y, x = np.mgrid[:N, :N] / N


def noise(w, h=None):
    """Periodic value noise. The centre tile is sampled after interpolation."""
    a = np_rng.normal(size=(h or w, w)).astype('f')
    return np.array(Image.fromarray(np.tile(a, (3, 3))).resize(
        (N, N), Image.Resampling.BICUBIC, box=(w, h or w, 2*w, 2*(h or w))))


def save(name, values):
    # Supersample narrow bark checks and plank grain before mip generation.
    im = Image.fromarray(np.clip(values, 0, 255).astype('uint8'))
    im.resize((512, 512), Image.Resampling.LANCZOS).save(TEX / (name + ".png"))


def textures():
    # Grey 128 is unity. Grain and fissures follow the long axis of the limb.
    warp = .018*noise(6, 3) + .005*noise(23, 7) + .0016*noise(89, 43)
    def grain(w, h):
        a = noise(w, h)
        return a[np.arange(N)[:, None], ((x + warp)*N).astype(int) % N]
    grooves = grain(49, 8) + .37*grain(110, 19)
    cracks = np.maximum(grooves-.68, 0)
    cross = np.maximum(0, noise(37, 80)-1.5)
    bark = (127+16*grain(11, 4)+16*grain(180, 29)+8*noise(480)
            - 92*cracks + 49*np.roll(cracks, 5, 1) - 43*cross)
    # Broken plates of cambium with a chipped, light-catching edge.
    # Offset the checks across the grain and break their long runs with pits.
    chips = np.roll(cross, 2, 0) - cross
    plates = np.tanh(1.8*(grooves+.56*np.roll(grooves, 51, 0)))
    fissure = np.maximum(0, plates-np.roll(plates, 7, 1))
    save("bark", 129 + .7*(bark-128) + 13*chips - 22*fissure
         + 15*np.roll(fissure, 6, 1) + 12*plates)
    dapple = noise(5) + .44*noise(17) + .15*noise(52)
    moss = 127 + 18*dapple + 11*noise(39) + 12*noise(118) + 9*noise(400)
    save("moss", np.stack([moss, moss+3*noise(19), moss-8*dapple], axis=2))
    grit = 124 + 17*dapple + 15*noise(35) + 10*noise(180) + 6*noise(500)
    save("dirt", grit - 23*np.maximum(0, noise(118)-1.4))
    lines = np.sin(tau*(x*48 + warp*14 + .3*noise(9, 3)))
    wood = 128+4*lines+9*grain(61, 4)+4*noise(270, 28)+2*noise(503)
    save("timber", wood-20*np.maximum(grain(146, 8)-.92, 0)-8*dapple)
    save("water", 128+3*noise(12, 92)+2*noise(31, 220)+noise(70, 472))
    # Break up the horizontal bands of the swept cliff faces.
    save("stone", 128+13*noise(9,4)+8*noise(27,11)+noise(79))
    # Sky plane spans x +/-60, y +36 to -24, behind the two rock walls.
    u, v = 120*x-60, 36-60*y
    # Diffuse opening, with the brightest cream just above the horizon.
    aperture = np.exp(-((u-1)/15)**2 - ((v-10)/21)**2)
    glow = 1 - (1-aperture)**2
    glow *= 1-.19*np.exp(-((u+12)/5)**2-((v-16)/7)**2)
    haze = np.exp(-((v-.36)/1.38)**2)
    sky = np.array([118,101,78]) + glow[:,:,None]*np.array([165,143,12])
    # Two glimpses of the same white-gold opening on either side of the deck.
    sun = np.exp(-((u-.35)/8.02)**2 - ((v-4.02)/3.48)**2)
    high = np.exp(-((u-3.27)/5.82)**2 - ((v-13.34)/4.67)**2)
    sky += (sun+high)[:,:,None]*np.array([10,41,151])
    # Golden transmission through the left wall and above the water.
    amber = np.exp(-((u+11.3)/5.7)**2 - ((v-15)/5.7)**2)
    amber += .76*np.exp(-((u+8)/6.7)**2-((v-2.32)/2.6)**2)
    sky -= amber[:,:,None]*np.array([9,30,74])
    # The high opening is amber except at the sunward edge. A lower
    # shelf of mist warms the waterline beneath the slats.
    crown = np.exp(-((u+8)/11)**2-((v-21)/6.76)**2)
    inlet = np.exp(-((u+9.4)/5.77)**2-((v-2.49)/1.86)**2)
    sky -= crown[:,:,None]*np.array([14,24,67])
    sky -= inlet[:,:,None]*np.array([62,97,77])
    sky += haze[:,:,None]*(np.array([194,156,86])-sky)*.88
    save("sky", sky+(3*noise(13)+1.3*noise(48))[:,:,None])
    # Angular sprays on transparent cards. Keep the silhouettes broken at the tips.
    im = Image.new("RGBA", (N, N), (100,100,100,0))
    draw = ImageDraw.Draw(im)
    for i in range(52):
        a, radius = r(0, tau), r(0, 428)
        cx, cy = 512+radius*cos(a), 512+radius*sin(a)
        for sign in (-1, 1):
            b = a+sign*r(.32, 1.31)
            length = r(56, 104)
            c = int(r(97, 158))
            draw.polygon([(cx+length*(s*cos(b)-t*sin(b)), cy+length*(s*sin(b)+t*cos(b)))
                          for s,t in [(0,0),(.3,.31),(.71,.32),(1,0),(.72,-.30),(.24,-.21)]],
                         (c,c,c,255))
    im.resize((192,192),Image.Resampling.LANCZOS).filter(ImageFilter.GaussianBlur(1.45)).save(TEX/"leaf.png")
    sign = Image.new("RGB", (160, 480), (57,43,37))
    draw = ImageDraw.Draw(sign)
    for i in range(260):
        a,b=r(0,160),r(0,480)
        c=int(r(38,77))
        draw.line((a,b,a+1,b+90),fill=(c,c-12,c-19),width=rng.randint(1,3))
    draw.rectangle((1,2,158,478),outline=(27,20,18),width=8)
    # 功夫 in two vertical brush groups.
    for points in [[(23,87),(68,82)],[(47,84),(45,151)],[(18,161),(72,141)],
                   [(65,105),(132,99),(123,167),(114,182),(96,172)],
                   [(91,65),(85,117),(74,158),(49,189)],
                   [(37,298),(120,293)],[(19,333),(137,326)],
                   [(81,261),(77,328),(65,356),(42,379),(20,390)],
                   [(80,331),(103,367),(134,385)]]:
        # Load the heel of the brush, then drag out a dry, tapering tip.
        for j,(start,end) in enumerate(zip(points,points[1:])):
            for step in range(45):
                t = step/44
                f = (j+t)/(len(points)-1)
                px = 80+.81*(start[0]*(1-t)+end[0]*t-80)+2*sin(f*6)
                py = 240+.82*(start[1]*(1-t)+end[1]*t-240)
                radius = (3+5*sin(pi*f**.68))*(1-.22*f)
                ink = int(94+18*cos(step*1.3)+11*sin(f*9))
                draw.ellipse((px-radius,py-.71*radius,px+radius,py+.71*radius),
                             fill=(ink,ink-12,ink-19))
    for a in (24,136):
        for b in (24,455):
            draw.ellipse((a-6,b-6,a+6,b+6),fill=(22,16,12))
            draw.ellipse((a-4,b-5,a+3,b),fill=(113,92,66))
    sign.filter(ImageFilter.GaussianBlur(1.88)).save(TEX/"plaque.png")


# Batches share a map. Vertex channels carry the painted bounce colour and
# occlusion, encoded as raw byte values for the same transfer on both renderers.
batches = defaultdict(lambda: ([], [], [], []))
white = (128,128,128)


def tint(c, s):
    return tuple(min(255, max(0, k*s)) for k in c)


def grid(mat, rows):
    verts, uvs, colors, faces = batches[mat]
    w = len(rows[0])
    for j, row in enumerate(rows):
        for i,(p,uv,col) in enumerate(row):
            k = len(verts)
            verts.append(tuple(p))
            uvs.append((uv[0], 1-uv[1]))
            colors.append((*col,255))
            if i and j:
                faces.append((k-w-1,k-w,k,k-1))


def quad(mat, pts, color, scale=(1,1)):
    u,v = scale
    grid(mat,[[(pts[0],(0,0),color),(pts[1],(u,0),color)],
              [(pts[3],(0,v),color),(pts[2],(u,v),color)]])


def tube(path, col=(53,41,31), mat="bark", sides=10, rough=.075, steps=2, repeat=1):
    """Sweep a fluted, varying cross section along a cardinal spline."""
    path = [V(p) for p in path]
    samples = []
    for i in range(len(path)-1):
        a,b,c,d = path[max(i-1,0)],path[i],path[i+1],path[min(i+2,len(path)-1)]
        for j in range(steps):
            t = j/steps
            samples.append(b+.5*t*((c-a)+t*((2*a-5*b+4*c-d)+t*(3*(b-c)+d-a))))
    samples.append(path[-1])
    phase = r(0,tau)
    v = r(0,1)
    prev = V((0,0,1))
    rows = []
    for i,p in enumerate(samples):
        before, after = samples[max(i-1,0)],samples[min(i+1,len(samples)-1)]
        if i:
            v += (p.xyz-before.xyz).length / 1.43
        axis = (after.xyz-before.xyz).normalized()
        if abs(axis.dot(prev))>.999:
            prev = V((1,0,0))
        right = axis.cross(prev).normalized()
        prev = right.cross(axis).normalized()
        row = []
        for j in range(sides+1):
            a = tau*j/sides
            n = prev*cos(a) + right*sin(a)
            rib = (sin(5*a+phase+v)+.6*sin(9*a+v*2)+.38*cos(13*a-phase+v*4))
            if mat == "bark":
                # Broad longitudinal growth flutes with a soft shoulder.
                rib = .74*rib + .16*sin(6*a+3*v+phase)
            pt = p.xyz + n*p.w*(1+rib*rough)
            shade = .77 + .34*n.y+.17*n.x+.13*sin(3*a+v*2+phase)*min(rough*15,1)
            shade += .17*rib*min(rough*10,1) + .21*max(-n.z,0)
            if mat == "bark":
                shade = .19 + .76*shade + .045*sin(8*a+3*v)
            color = col(pt,n,shade) if callable(col) else tint(col,shade)
            row.append((pt,(j/sides*repeat,v),color))
        rows.append(row)
    grid(mat, rows)


def lump(center, radii, color, mat="moss", rough=.12, count=8, rings=4):
    cx,cy,cz = center
    w,h,d = radii
    phase = r(0,tau)
    moss = mat == "moss" and w>.12 and h>.054 and cz<.51
    if moss:
        count, rings = max(count,16), max(rings,8)
    rows = []
    for j in range(rings+1):
        b = pi*(j/rings-.5)
        row = []
        for i in range(count+1):
            a = tau*i/count
            dx,dy,dz = sin(a)*cos(b),sin(b),cos(a)*cos(b)
            k = 1+rough*(cos(3*a+b+phase)+.41*sin(6*a+3*b))*cos(b)
            value = .65+.47*dy+.18*dx+.75*(k-1)
            if moss:
                # Broken planes, two eroded joints and a raised moss lip.
                seam = cos(4*dx+2.1*dy+phase+sin(4*dz))
                crack = exp(-23*seam*seam)
                rock = sin(11*dx+phase)*sin(7*dz+4*dy)
                k += .093*rock - .136*crack + .088*cos(5*dz+phase)*cos(b)
                value *= .94+.18*rock-.37*crack+.07*sin(7*dy+phase)
            p = (cx+w*dx*k,cy+h*(dy+k-1),cz+d*dz*k)
            row.append((p,(i/count*max(w*2,.5),j/rings*max(h,.5)),tint(color,value)))
        rows.append(row)
    grid(mat, rows)
    if moss:
        # Feather the edges and bases, following each deformed surface.
        grass = random.Random(int(1e4*phase)).uniform
        for ring in rows[rings//2:-1]:
            for (x,y,z),_,tone in ring[:-1]:
                if z < cz or grass(0,1) < .52:
                    continue
                for n in range(4):
                    height = grass(.026,.078)
                    blade(x+grass(-.026,.026), y-.014,z+.009,.006,
                          height*grass(-.74,.74),height,tint(tone,grass(.8,1.23)))
    return rows


def export():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name,(verts,uvs,colors,faces) in batches.items():
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([(a,-c,b) for a,b,c in verts],[],faces)
        uv = mesh.uv_layers.new()
        uv.data.foreach_set('uv',np.asarray(uvs,'f')[np.fromiter(
            (vertex for face in faces for vertex in face),dtype=np.int32)].ravel())
        attr = mesh.color_attributes.new(name='Bounce',type='FLOAT_COLOR',domain='POINT')
        attr.data.foreach_set("color",(np.asarray(colors,'f')/255).ravel())
        mesh.color_attributes.active_color = attr
        mesh.shade_smooth()
        mesh.update()
        obj = bpy.data.objects.new(name,mesh)
        bpy.context.collection.objects.link(obj)
    bpy.ops.export_scene.gltf(filepath=str(OUT/"glade.glb"), export_format='GLB',
        export_materials='NONE', export_vertex_color='ACTIVE', export_animations=False,
        export_cameras=False, export_lights=False, export_yup=True)


track = [(-4,.35),(-3.33,.25),(-2.5,.1),(-1.67,.03),(-.75,.02),
         (0,0),(.75,.08),(1.5,.17),(2.67,.18),(3.67,.22)]


def floor(x):
    for (a,b),(c,d) in zip(track,track[1:]):
        if a<=x<=c:
            return b+(d-b)*(x-a)/(c-a)
    return .35 if x<0 else .22


def saddle(x):
    # Low saddle between the left shoulder and the pair on the rear mound.
    return .293*exp(-((x+2.08)/.533)**2)


def earth(x,z):
    bank = max(0, z-.43)
    back = max(0, -z-.46)
    waves = .61*sin(3*x+z*5)+.26*sin(11*x-z*7)+.13*cos(19*x+z*13)
    return floor(x) + bank*(-.20+.031*waves) + min(back,1.3)*(.138+.14*waves-.724*saddle(x))


def blade(a,b,z,w,dx,h,c):
    verts, uvs, colors, faces = batches["solid"]
    k = len(verts)
    verts.extend([(a-w,b,z),(a+w,b,z),(a+dx,b+h,z+.01)])
    uvs.extend([(0,0),(1,0),(.5,1)])
    colors.extend([(*c,255),(*c,255),(*tint(c,1.38),255)])
    faces.append((k,k+1,k+2))


def basin():
    for mat,z0,z1 in [('moss',-3.4,-.51), ('dirt',-.51,.51), ('moss',.51,5.8)]:
        rows = []
        for j in range(14):
            z = z1+(z0-z1)*j/13
            row = []
            # Retain the full path resolution, sparsely sample beyond the side trees.
            for a in [-12,-8,-6,*[i*.1 for i in range(-45,46)],6,8,12]:
                b = z + .047*sin(6*a)+.024*sin(14*a)+.013*sin(37*a)
                light = .95+.08*sin(a*5+z)+.04*sin(a*15+z*5)
                light *= 1-.29*exp(-((a-.02)/1.44)**4-((b+.31)/.34)**2)
                light *= 1-.74*min(1,max(0,(abs(a)-3.18)/.86))
                light *= 1-.36*exp(-((abs(a)-3.92)/.52)**2-((b-.1)/.75)**2)
                if mat=="dirt":
                    edge = abs(2*j/13-1)
                    wear = .99+.063*sin(a*8-b*4)+.033*cos(23*a+13*b)
                    wear *= 1-.23*exp(-((a+2.32)/.34)**2)
                    # Carry the ochre into the bank, matching the first moss row.
                    c = tint((139,105,67),light*wear*(1-.54*edge**3)*(.965-.12*b))
                elif z>0:
                    shoulder = exp(-((z-.48)/.31)**2)
                    c = tint((30+19*shoulder,30+14*shoulder,21+8*shoulder),
                             light*(.842+.066*cos(z*5)))
                else:
                    c = tint((51,51,23),light)
                row.append(((a,earth(a,b),b),(a*.65,b*.65),c))
            rows.append(row)
        grid(mat,rows)
    # Narrow broken edge of the dirt strip and taller grass on the rear bank.
    for i in range(4900):
        a = r(-4.25,4.1)
        z = r(.43,.685)+.04*sin(9*a) if i<2600 else r(-1.72,-.29)
        h = r(.013,.056) * (1.74 if z<-.76 else .92)
        b = earth(a,z)-.012
        dx = h*r(-.61,.61)
        w = r(.005,.012)
        c = tint((47,41,25) if z>0 else (39,42,23),r(.76,1.31))
        blade(a,b,z,w*.76,dx,h,c)
    bank_verts = batches["moss"][0]
    start = len(bank_verts)
    tufts = random.Random(608).uniform
    for i in range(84):
        a = r(-5,5)
        z = r(-3.2,-1.06)
        mound = lump((a,earth(a,z)-.06,z),(r(.41,.98),r(.07,.335),r(.38,.71)),
                     tint((53,57,30),r(.7,1.16)),rough=.085,count=7,rings=4)
        # A few short blades on each lit shoulder break the smooth outline.
        # Sample the mesh itself and follow the cut in the bank below.
        for (x,y,d),_,tone in mound[-2][:-1] + mound[-1][:2]:
            y -= .724*saddle(x) + .014
            for lean in (-.56,-.31,0,.18,.39,.64):
                h = tufts(.039,.081)
                tip = x + h*(lean+tufts(-.32,.32))
                blade(x+tufts(-.036,.036),y,d,.012,tip-x,h,tint(tone,tufts(.68,1.11)))
    # Cut back the overlapping shoulders too, so the reflection remains visible.
    for i in range(start,len(bank_verts)):
        a,b,z = bank_verts[i]
        bank_verts[i] = (a,b-.724*saddle(a),z)
    for i in range(36):
        a = r(-6,6)
        z = r(1.1,3.35)
        lump((a,earth(a,z)-.25,z),(r(.4,1.1),r(.1,.21),.57),(30,31,20),count=7,rings=3)


def tree():
    def bole(p,n,s):
        light = .85 + .09*sin(p.y*4+p.x*3)+.18*max(p.x,0)-.067*cos(p.x*15+p.y*2)
        return tint((63,49,40), s*light)
    tube([(-.08,-.09,-1,.74),(.024,.41,-.96,.59),(-.01,.78,-.97,.545),
          (-.053,1.14,-.96,.508),(-.044,1.49,-.95,.526),(-.041,1.94,-.97,.495),
          (.006,2.24,-1,.448),(-.034,2.61,-1,.44),
          (-.21,3.18,-1,.317),(-.18,3.73,-1.04,.33),(-.48,4.68,-1,.21),
          (-.66,5.28,-1,.095)],bole,sides=80,steps=8,rough=.046,repeat=2)
    # Roots in front of and behind the foot of the trunk.
    for a,length in [(-1.65,1.72),(-1.25,1.29),(-.95,1.03),(-.47,.98),(.15,.711),
                     (.66,.955),(1.06,1.45),(1.55,1.84),(1.94,1.94)]:
        path = []
        for t,h,w in [(.14,1.24,.29),(.33,.72,.25),(.53,.36,.208),
                      (.69,.19,.18),(.89,.126,.12),(1.16,.067,.027)]:
            a1 = a+.21*sin(7*t+a)+.06*cos(15*t-a)
            xx = sin(a1)*length*t
            rise = h*(.93+.19*sin(a*5+t*4))
            if a < -.7:
                xx += .115*exp(-((t-.54)/.34)**2)
                rise *= .87
                w *= .85
            path.append((xx,floor(xx)+rise-.055,-1+.79*cos(a1)*t - .32*max(0,sin(a1))*t,w*r(.83,1.25)))
        tube(path,(59,47,36) if a>0 else (42,34,29),sides=24,rough=.119,steps=6)
    for a,b,z,w in [(-1,.05,-.57,.31),(-.67,.12,-.51,.27),(-.89,.048,-.31,.22),
                     (.06,.079,-.25,.181),(.44,.082,-.12,.16),(.85,.16,-.57,.25),
                     (1.09,.24,-.87,.32),(1.37,.26,-.95,.32),(1.99,.31,-.88,.35),
                     (-1.397,.329,-1.87,.345)]:
        lump((a,b,z),(w*1.19,w*.63,w),(49,48,25),rough=.111,count=15)
    limbs = [
        [(-.16,1.31,-1,.108),(-.751,2.57,-1.12,.109),(-.91,3.21,-1.22,.12),
         (-1.19,3.67,-1,.084),(-1.81,4.34,-1.16,.04)],
        [(-.89,3.13,-1.2,.081),(-.69,3.54,-1.3,.073),(-.56,4.26,-1.5,.04)],
        [(.066,2.12,-.95,.39),(.618,2.687,-1.25,.314),(.68,3.78,-1.1,.25),
         (1.03,4.51,-1.18,.16),(1.71,5.03,-1,.07)],
        [(.14,2.16,-.93,.271),(.73,2.642,-.86,.254),(.97,3.53,-.83,.144),
         (1.39,3.68,-.8,.104),(2.05,4.11,-1.13,.053)],
        [(-.18,3.14,-.87,.21),(-.5,3.82,-.78,.176),(-1.35,4.27,-.93,.109),
         (-2,4.42,-1.17,.052)],
        [(.12,.963,-.95,.265),(.583,1.357,-.85,.151),(.766,1.77,-.8,.139),
         (.985,1.976,-.53,.134),(1.143,2.064,-.21,.145),(1.407,2.073,-.08,.106),
         (1.637,2.156,-.04,.067),(2.39,2.239,-.04,.046),(2.59,2.416,-.09,.031)],
        [(-.16,.94,-.75,.225),(-.38,1.14,-.55,.167),(-.54,1.301,-.28,.108),
         (-.85,1.292,-.15,.098),(-1.15,1.268,-.13,.097),
         (-1.49,1.303,-.11,.071),(-1.67,1.358,-.09,.071),
         (-1.921,1.431,-.075,.073),(-1.986,1.431,-.07,.067)],
        [(1.265,2.098,-.046,.052),(1.421,1.934,.03,.039),(1.63,1.942,.04,.026),
         (1.881,1.979,.075,.018),(2.108,1.888,.11,.002)],
        [(1.421,1.934,.037,.029),(1.577,1.915,.076,.017),(1.684,1.822,.089,.002)]]
    for i,path in enumerate(limbs):
        first = len(batches["bark"][0])
        tube(path,(49,37,28) if i<5 else ((53,41,27) if i==6 else (38,27,23)),sides=14,steps=2)
        if i==6:
            lower_projection("bark",first,rooted=True)
    # Cut branch ends and the worn pale scar next to the plaque.
    for a,b,z,w in [(-.52,1.625,-.48,.052),(-.249,1.664,-.46,.057),(.60,1.18,-.6,.092),(-.54,2.85,-.92,.12)]:
        tube([(a*.58,b-.19,-.85,w*1.29),(a,b,z-.02,w),(a,b+.02,z+.036,w*.81)])
        lump((a,b+.027,z+.042),(w*.76,w*.79,.021),(94,74,52),"timber")
    rows = []
    # Recessed sapwood inside a rolled lip. Keep the centre free of
    # raised bark so the tan surface is visible from either deck.
    for b,mid,w in [(.88,.065,.021),(.91,.082,.079),(.96,.11,.129),
                    (1.024,.102,.124),(1.104,.089,.139),(1.18,.082,.148),
                    (1.26,.067,.146),(1.34,.032,.126),(1.389,.013,.092),
                    (1.462,.007,.076),(1.493,.004,.057),(1.519,.004,.018)]:
        row = []
        for j in range(15):
            u = j/7-1
            a = mid+w*u
            depth = -.217 + .038*u*u - .4*a*a
            tone = (.875+.085*sin(b*15+a*7))*(1-.79*abs(u)**5)
            row.append(((a,b+.009*sin(19*a+4*b),depth),(a,b),tint((78,59,39),tone)))
        rows.append(row)
    grid("timber",rows)
    # Dark chamfered backing beneath the weathered sign.
    quad("timber",[(-.284,1.326,-.176),(-.096,1.315,-.148),
                   (-.087,.754,-.148),(-.273,.761,-.167)],(28,18,14))
    quad("plaque",[(-.271,1.308,-.153),(-.112,1.30,-.119),
                   (-.102,.764,-.119),(-.259,.775,-.146)],white)
    # Irregular crown, sparse lower lobes and two fork openings.
    clusters = [(-2.04,3.76,.63),(-1.47,3.94,.53),(-1.91,4.64,.84),
                (-1.26,4.716,.81),(-.74,4.21,.52),(-.06,4.09,.99),
                (.66,4.67,.89),(1.12,4.46,.71),(1.86,4.65,.844),
                (1.68,3.69,.661),(2.27,3.86,.74),(1.35,3.48,.46),
                (-1.41,5.39,1.24),(.22,5.71,1.54),(1.91,5.21,.84)]
    for a,b,w in clusters:
        tube([(a*.45,4.29,-1,.09),(a*.85,b+.24,-1,.059),(a,b-.16,-1,.012)])
        for i in range(32):
            ang, rad = r(0,tau),w*r(.13,1)
            center = V((a+rad*cos(ang), b+rad*.83*sin(ang), r(-1.72,-.42)))
            size = r(.235,.447)
            # Give each lobe a shared light pool, with backlight at its lower edge.
            lit = max(0, cos(center.x*6 + center.y*4.5 + a))
            rim = max(0, -sin(ang))*(rad/w)**3
            tone = .72+.26*lit+.68*rim
            c = tint((21,23,16),tone*r(.78,1.25))
            if center.z>-.87 and lit>.62:
                c = tint((44,49,32),tone*r(.81,1.23))
            h = V((cos(ang),sin(ang),r(-.4,.4)))*size
            v = V((-sin(ang),cos(ang),r(-.42,.42)))*size
            # The outward half of a spray catches the sun, leaving a dark core.
            lip = tint(c,1+.85*rim)
            grid('leaf',[[(center-h+v,(0,0),c),(center-h-v,(1,0),c)],
                         [(center+h+v,(0,1),lip),(center+h-v,(1,1),lip)]])


def lower_projection(material, first, rooted=False):
    """Store the survey mesh and the difference to its low-angle silhouette.

    At z=0 the survey's x=-2.45 projects to u=158 in [05]. The two
    measured silhouettes cannot share a single pinhole projection. Use the
    unused vertex alpha for the horizontal correction in the underside view.
    """
    verts, _, colors, _ = batches[material]
    for i in range(first,len(verts)):
        x,y,z = verts[i]
        weight = min(1,max(0,(-x-.21)/.44)) if rooted else 1
        offset = (.24-.099*x)*weight
        verts[i] = (x-offset,y,z)
        colors[i] = (*colors[i][:3],255*(1-offset))


def decks():
    # [05] underside silhouette and [11] diagonal end boards. The
    # outermost front corner projects near column 202 at spawn.
    lower = [-2.012,-1.85,-1.638,-1.42,-1.236,-1.024,-.807,-.608,-.39,-.209]
    upper = [.45,.652,.835,1.022,1.242,1.471,1.695,1.93,2.13,2.341,2.47]
    for high,marks in enumerate((lower,upper)):
        first = {m:len(batches[m][0]) for m in ("timber","solid")}
        for i,(left,right) in enumerate(zip(marks,marks[1:])):
            a = (left+right)*.5
            w = (right-left)*r(.355,.456)
            if high:
                b,slope = 2.28+.24*(a-.45)/2.02,.119
            else:
                slope = -.13 if a<-1.18 else -.04
                b = 1.504+slope*(a+1.18)
            slope += r(-.121,.121)
            b += r(-.013,.013)
            skew = r(-.129,.129)
            back,front = r(-.84,-.58),r(.23,.51)
            tilt = r(-.049,.033)
            if high and i==0:
                skew = -.233
            elif high and i==9:
                back,front = -.28,.27
            elif not high:
                # Independent stagger, roll and rake on each cross-board.
                # The front four fan outward. The last two overlap the bole.
                a,b,w,front,skew,slope,tilt = [
                    (-1.908,1.551,.062,.27,-.061,-.24,.046),
                    (-1.729,1.51,.061,.245,-.079,-.145,.038),
                    (-1.534,1.476,.071,.227,-.112,-.208,.047),
                    (-1.313,1.464,.069,.254,-.071,-.106,.045),
                    (-1.126,1.44,.077,.256,-.012,-.098,.101),
                    (-.919,1.458,.075,.214,.117,.065,.07),
                    (-.722,1.457,.074,.236,.13,-.119,.079),
                    (-.566,1.373,.084,.248,.104,-.049,.057),
                    (-.356,1.394,.082,.174,.212,.091,.016)][i]
                back = [-.52,-.509,-.535,-.588,-.62,-.568,-.49,-.56,-.57][i]
            if high:
                # Short rear ends nestled in the fork. The walking surface
                # and leading lip remain continuous in the high camera.
                back = max(back, -.34 + .09*sin(2.4*i))
                front = max(front,.51+.09*cos(i*3))
            def board(x,z,dy=0):
                return (a+x+skew*z,b+(x+skew*z)*slope+tilt*z+dy,z)
            # Clipped corners, uneven end grain and a splinter missing from the lip.
            nick = r(-.43,.5)*w
            outline = [(-w,back+.033),(-w*.67,back),(w,back+r(.01,.06)),
                       (w,front-.04),(.73*w,front),(nick+.009,front),
                       (nick,front-r(.012,.067)),(nick-.011,front-.008),
                       (-w,front-r(0,.042 if high or i else 0))]
            depth = r(.028,.038) if high else r(.029,.037)
            tone = tint((112,89,58) if high else (115,95,72),r(.79,1.12))
            # Planar n-gons retain the concave notch when Blender triangulates.
            verts, uvs, colors, faces = batches["timber"]
            for dy,c in [(0,tone),(-depth,(22,15,12) if high else (36,27,19))]:
                indices = list(range(len(verts),len(verts)+len(outline)))
                faces.append(indices if dy==0 else indices[::-1])
                for x,z in outline:
                    verts.append(board(x,z,dy))
                    uvs.append((x,1-z))
                    colors.append((*c,255))
            for j,(x,z) in enumerate(outline):
                nx,nz = outline[(j+1)%len(outline)]
                cut = tint((131,105,74),.85+.24*sin(i*2+j)) if not high and 3 <= j <= 7 else ((35,25,19) if high else (88,71,49))
                quad("timber",[board(x,z),board(nx,nz),board(nx,nz,-depth),
                               board(x,z,-depth)],cut,(.19,.035))
            for pos in (-.105,.137):
                lump(board(r(-.027,.027),pos,.004),(.015,.0045,.015),(47,35,23),"solid",0,6,2)
        if not high:
            for material,index in first.items():
                lower_projection(material,index)
    for x,y,z,dx,dy in [(2.19,2.44,-.31,.43,.091),(2.31,2.439,.06,.25,.035),
                        (1.71,2.13,.08,.36,-.1),(1.35,2.21,.04,.23,-.165)]:
        tube([(x,y,z,.041),(x+dx*.63,y+dy*.34,z-.04,.028),
              (x+dx,y+dy,z-.022,.005)],(45,34,25),"timber",8,.121,1)


def dummy(a,b,z,lean):
    # A turned tapered cylinder, a flared lip, two tiers of dowels and a socket.
    def local(x,y,d):
        return (a+.871*x+lean*y,b+.929*y-lean*x+.11*d,z+d+.078*y)

    def ring(levels,zaxis=False):
        rows = []
        for t,rad,c in levels:
            row = []
            for i in range(37):
                ang = i*tau/36
                radius = rad*(1+.022*sin(5*ang+t)+.018*cos(7*ang+2*t))
                dx,dz = sin(ang)*radius,cos(ang)*radius
                p = local(dx,.161+dz,t) if zaxis else local(dx,t,dz)
                row.append((p,(i/28,t),tint((70,53,40),c*(.81+.28*sin(ang-.25)+.012*cos(7*ang)))))
            rows.append(row)
        grid("timber",rows)
    ring([(-.531,0,.16),(-.53,.272,.21),(-.503,.295,1.03),(-.466,.283,.7),(-.41,.272,1),
          (.29,.319,1.05),(.434,.348,1.18),(.456,.36,1.54),(.486,.369,.75),(.51,.36,.87),
          (.524,.328,1.78),(.521,.281,.89),(.51,0,.44)])
    ring([(.25,.16,1.12),(.34,.153,1.81),(.368,.135,1.47),(.369,.112,.75),
          (.34,.104,.31),(.321,0,.105)],True)
    for i,ang in enumerate((-.12,pi-.12,.754,pi+.754)):
        yy = .108 if i<2 else -.258
        tube([(*local(cos(ang)*k,yy+(-.04 if i<2 else .133)*k,sin(ang)*k),w)
              for k,w in ((.22,.043),(.765,.037),(.77,.001))],
             (65,48,35),"timber",12,0,1)
    tube([(*local(0,.465,0),.106),(*local(0,.572,0),.076),(*local(0,.592,0),.042),
          (a+lean,9,z,.033)],(64,47,31),"bark",10,.043,1)


def sides():
    for sign in (-1,1):
        def rim(p,n,s):
            shadow = .59+.41*min(1,max(0,p.y))
            return tint((40,30,22), shadow*(.67+.19*s+1.74*max(0,-sign*n.x)**8))
        for i,(a,z,w,lean) in enumerate([(4.39,-.37,.512,.018),(5.87,.44,.49,-.025),
                         (6.4,.89,.77,.05),(7.55,1.22,.64,-.11),(8.65,-.72,.89,.16),
                         (9.72,.15,.63,.087),(10.42,1,.94,-.17)]):
            if sign==-1 and i==0:
                a,lean = 4.122,.087
            a *= sign
            path = [(a+sign*(lean*h+.069*sin(h*2+i)),h,z+.061*sin(h),
                     w*(1+.44*exp(-h*2)+.102*sin(h*4))) for h in (-.22,.37,.68,1.2,1.6,2.8,4.1,6,8,11)]
            tube(path,rim,sides=12,steps=2 if i<2 else 1,rough=.036,repeat=2)
            for j in range(4):
                ang = r(-1.4,1.4)
                tube([(a,r(.7,1.31),z,.29),(a+sin(ang)*.53,.43,z+.34,.222),
                      (a+sin(ang)*.85,.14,z+.97,.078)],rim,sides=7,steps=1)
            lump((a,.18,z+.39),(.76,.42,.72),(38,39,21))
        for i in range(2 if sign<0 else 1):
            aa = sign*(3.749 if sign<0 else 3.76)
            h = .981+i*.231
            lump((aa,h-.063,.028),(.184,.047,.184),(33,25,22),"bark",.054,19,6)
            start = len(batches["timber"][0])
            lump((aa+.018*i,h,.035),(.216,.072,.176),(85,63,45),"timber",.076,21,7)
            verts = batches["timber"][0]
            for k in range(start,len(verts)):
                x,y,z = verts[k]
                lip = (x-aa)/.275
                verts[k] = (x,y-.067*lip*lip-.017*lip,z)
        for i in range(2 if sign<0 else 0):
            a = sign*(4.29+i*.32)
            z = .89+.16*i
            tube([(a,.06,z,.034),(a-.04,.79,z,.021),(a+.09,1.56,z,.011)],(38,41,16))
            for j in range(4):
                lump((a+r(-.23,.12),.61+j*.237+r(-.086,.091),z),
                     (r(.18,.29),.049,.167),(28,34,18),rough=.186)
        for a,b,z,size in [(4.3,.398,1.415,.365),(4.24,.82,1.04,.217),(4.997,.591,1.493,.37)]:
            if sign<0:
                a += .63
            center = V((a*sign,b,z))
            for j in range(19):
                ang = (j+r(-.19,.19))*tau/19
                u = V((sin(ang),cos(ang),r(-.26,.23)))*size
                v = V((cos(ang),-sin(ang),0))*size*r(.086,.148)
                c = tint((153,86,152),r(.83,1.13))
                rows = []
                for rad,w in ((.1,.1),(.48,.93),(.84,.77),(r(.86,1.13),.06)):
                    rows.append([(center+u*rad+v*w*k,(k,rad),tint(c,.41+.48*rad-.18*abs(k)))
                                 for k in (-1,0,1)])
                grid("solid",rows)
            lump(center+V((0,0,.066)),(size*.29,size*.29,size*.22),(148,113,45),"moss",.04)


def details():
    for a,b,z,s in [(-1.491,.09,-.231,.063),(-.437,.283,.123,.077),
                    (-3.88,.42,.32,.072),(3.54,.29,.02,.082)]:
        tube([(a,b,z,.021),(a+.014,b+s,z,.016)],(87,67,45),"timber")
        lump((a,b+s,z),(s,s*.57,s),(98,67,47),"bark",.08,15,5)
    # Small upright groups in the distance and a leaning figure on the right.
    for i,(a,b,z) in enumerate([(-1.174,.55,-1.66),(-1.003,.538,-1.321),(-.728,.693,-.844),
                               (.055,.321,-.021),(1.025,.363,-.52),(1.198,.365,-.49),
                               (1.35,.404,-.57),(1.852,.456,-.619),(1.978,.452,-.597),
                               (2.38,.191,-.542),(.395,1.307,-.223),(-.535,2.372,-1.03)]):
        sign = -1 if a>0 else 1
        scale = .65 if i in (0,1,2,7,8,9) else .674
        def part(x,y,z_offset,radii,color):
            lump((a+(x+.26*y)*sign*scale,b+y*scale,z+z_offset*scale),
                 tuple(v*scale for v in radii),color,"timber",.1,9,5)
        part(0,.057,0,(.055,.099,.052),(74,39,31))
        part(.012,.067,.046,(.03,.063,.018),(141,117,98))
        h = .044 if i==5 else .132
        part(.023,h,.047,(.044,.039,.04),(133,98,70) if i%3==0 else (99,79,58))
        part(.07,h-.011,.078,(.026,.014,.023),(125,62,42))
        part(.033,h+.009,.088,(.011,.011,.009),(17,14,13))


def coast():
    quad("sky",[(-60,36,-70),(60,36,-70),(60,-24,-70),(-60,-24,-70)],white)
    rows = []
    for j in range(32):
        z = -2-66*(j/31)**2
        row = []
        for i in range(45):
            a = (i-22)*(.314-z*.047)
            # The broad reflection fades into cooler water under the cliff faces.
            light = exp(-((a-.38)/(1.22-z*.127))**2)
            veil = min(1, max(0,(-z-3)/16))
            light = min(1,light*.61+veil*.64+.31*exp(-((a+2.36)/1.47)**2))
            c = (45+115*light,61+100*light,62+76*light)
            row.append(((a,.039+.316*min(1,(-2-z)/7),z),(a*.18,z*.15),c))
        rows.append(row)
    grid("water",rows)
    # Broad weathered faces on the two shores. Each step runs along
    # the wall, with a narrow return plane picking up the amber skylight.
    for side in (-1,1):
        rows = []
        for j in range(76):
            h = j*.19-.66
            row = []
            for i in range(83):
                u = i*.225
                ledge = .055*sin(2.64*h+u) + .043*sin(4.43*h-1.3*u)
                strata = .11*cos(1.7*u-1.19*h)+.045*sin(4.61*u+2.86*h)
                if side < 0:
                    edge = -3.218 - .298*h + .037*sin(2.45*h)
                    roll = .21*sin(u*2.1-h*.29)
                    light = .778+.50*strata+.88*exp(-((u-.12)/.14)**2)
                    light += .076*sin(4.6*h + sin(u*1.2))+.079*cos(h*2.8+sin(u*2))
                    light += .22*exp(-((h-2.6)/.11)**2) * exp(-u*.78)
                    light += .14*exp(-((u-1.7)/1.36)**2)
                    c = (61,46,35)
                else:
                    edge = 2.215+.143*h+.13*cos(2.15*h)
                    roll = .26*cos(u*2.67-.85*h)
                    sun = .36+.64*max(0,cos(u*4.45-1.44*h))**4
                    light = .82+.53*strata+.36*sun*exp(-u/1.8)
                    # Sun catches the rounded steps of the distant right face.
                    for dx,dy,sx,sy in [(.493,1.001,.16,.283),(.717,1.566,.175,.288),
                                        (1.09,2.506,.238,.161),(1.405,3.23,.223,.393),
                                        (2.13,3.52,.25,.147),(2.00,2.82,.165,.185)]:
                        light += .98*exp(-((u-dx-(h-dy)*.34)/sx)**2-((h-dy)/sy)**2)
                    light += (.58+.68*exp(-u*u/.91))*exp(-((h-4.88)/1.67)**2)
                    c = (62,50,34)
                z = -7.87 + roll + ledge + min(1,u)*.64 - 1.13*exp(-u*11)
                a = edge + side*u + ledge
                light += .18*exp(-((h-.05)/.39)**2)
                row.append(((a,h+strata*.48,z),(u*.24,h*.18),tint(c,light)))
            rows.append(row)
        grid("stone",rows)
    # A single low, receding shoreline on the left of the lake.
    for i in range(5):
        lump((-5.43-i*.74,.24,-23),(1.42,r(.63,1.22),1.27),(93,68,40),"stone")


def accents():
    rng.seed(941)
    # Smaller bough behind the right cluster and twists on the central bole.
    tube([(.5,2.76,-1.32,.11),(.82,3.22,-1.44,.099),(1.51,3.36,-1.41,.062),
          (2.15,3.665,-1.19,.022)],(55,41,28))
    tube([(-.46,.22,-.546,.154),(-.349,.63,-.467,.147),(-.407,1.15,-.499,.078),
          (-.37,1.78,-.601,.11),(-.43,2.31,-.57,.047),(-.37,2.92,-.69,.019)],
         (48,35,25),sides=12)
    tube([(.76,.24,-.326,.16),(.415,.641,-.441,.118),(.39,1.04,-.52,.077),
          (.44,1.497,-.56,.095),(.38,2.1,-.681,.051),(.393,2.687,-.728,.022)],
         (64,48,34),sides=12)
    # Raised folds follow the turn of the front buttress and split at its toe.
    for x0, z0, width in [(-.33,-.41,.095),(.23,-.36,.124),(.34,-.44,.073)]:
        tube([(x0*.65,2.44,z0-.24,.022),(x0+.04,1.89,z0-.22,width*.48),
              (x0-.043,1.36,z0-.151,width*.65),(x0+.053,.78,z0-.016,width*.76),
              (x0*1.47,.39,z0+.046,width*1.27),(x0*2.48,.14,z0+.138,width*.74),
              (x0*2.75,.066,z0+.182,.014)],(55,43,34),sides=19,rough=.122,steps=5)
    # Isolated leaf sprays between the lower right canopy and upper limb.
    for i in range(26):
        a,b,z = r(.96,2.28),r(3.13,3.67),r(-1.4,-.74)
        w = r(.178,.392)
        c = tint((24,27,19),r(.77,1.43))
        quad("leaf",[(a-w,b+w,z),(a+w,b+w,z+.14),(a+w,b-w,z),(a-w,b-w,z-.14)],c)
    # Shoulder of the supporting mound just below the distant pair in [05].
    lump((-1.19,.26,-1.76),(.453,.317,.43),(53,55,28),rough=.075,count=16)
    # Near-bank clumps and slivers interrupt the track edge.
    for i in range(68):
        a = r(-3.7,3.41)
        z = r(.52,.62)+.034*sin(9*a)
        lump((a,earth(a,z)-.024,z),(r(.064,.158),r(.019,.039),.102),
             tint((51,48,28),r(.79,1.14)),rough=.108,count=6,rings=3)
    # Exposed stones below the paired birds catch reflected sky on the crest.
    for x,y,z,w in [(1.652,.289,-.338,.109),(1.756,.32,-.32,.121),
                    (1.82,.36,-.396,.109),(1.97,.331,-.351,.124),(2.156,.346,-.403,.147)]:
        lump((x,y,z),(w,w*.64,w*.74),(59,57,35),rough=.11,count=12)
    # Perch in the upper fork and a ledge on the sunward side of the trunk.
    tube([(-.725,2.41,-1.12,.056),(-.693,2.461,-1.042,.046),
          (-.568,2.505,-1.015,.014)],(41,31,27),"bark",8,.08,1)
    tube([(-.46,.42,-.92,.142),(-.706,.61,-.883,.066),
          (-.778,.674,-.917,.021)],(51,36,26),"bark",8,.1,1)
    # Short grasses follow the near lip of the path and the root shoulders.
    for i in range(520):
        x = r(-3.74,3.45)
        z = .51+.047*sin(6*x)+.024*sin(14*x)+.013*sin(37*x)+r(-.045,.042)
        h = r(.022,.062)
        blade(x,earth(x,z)-.004,z,.006,r(-.027,.027),h,
              tint((55,48,29),r(.65,1.32)))
    for x,y,z,w in [(-1.33,.11,-.5,.34),(-.33,.079,-.155,.16),(.65,.117,-.28,.191),
                    (1.766,.346,-.834,.317),(-2.64,.264,-1.265,.419)]:
        mound = lump((x,y,z),(w,w*.44,w*.79),(53,54,26),count=12)
        for (a,b,d),_,c in mound[-2][:-1]:
            for i in range(4):
                blade(a,b-.013,d,.007,r(-.036,.036),r(.049,.095),tint(c,r(.8,1.32)))

    # Shadowed roots split around the front stones. The lower forks
    # flatten out into the path just beyond the cap of the small mushroom.
    tube([(-.247,.65,-.604,.084),(-.381,.476,-.444,.079),(-.46,.29,-.159,.079),
          (-.372,.145,-.095,.077),(-.57,.102,.017,.067),(-.691,.074,.063,.052),
          (-.89,.046,.082,.021)],(52,39,31),sides=18,rough=.089,steps=4)
    tube([(-.461,.157,-.037,.057),(-.612,.154,.023,.05),(-.737,.111,.079,.035),
          (-.786,.042,.137,.022),(-.914,.05,.124,.012)],(63,50,35),sides=12,steps=3)
    tube([(.151,.91,-.49,.094),(.236,.66,-.338,.142),(.315,.354,-.154,.131),
          (.417,.204,-.086,.131),(.487,.128,-.047,.098),(.566,.071,.028,.026)],
         (72,56,43),sides=24,rough=.146,steps=5)
    tube([(-.43,.788,-.69,.161),(-.65,.433,-.616,.117),(-.943,.256,-.49,.083),
          (-1.143,.097,-.236,.051),(-1.314,.041,-.131,.004)],
         (62,47,34),sides=12,steps=3)

    # Low broken bank beneath the left fighter and the sunlit waterline.
    lump((-3.59,.145,.033),(.57,.159,.214),(57,51,29),rough=.062,count=12)
    lump((-2.594,.122,-.439),(.354,.107,.208),(59,56,26),rough=.078,count=12)
    tube([(-3.146,.006,-10.3,.645),(-3.21,.377,-10.4,.591),
          (-3.24,.687,-10.37,.496),(-3.49,.845,-10.5,.32)],(114,82,49),"stone",11,.065,2)


def undergrowth():
    # Low branchlets below the main crown. Pair lanceolate leaves along
    # either side of the stems, keeping the woody tips exposed.
    for x,y,z,dx,dy in [(1.28,2.11,.03,.15,-.131),(1.52,2.14,.05,.282,.037),
                        (1.74,2.27,.03,.45,-.13),(1.02,2.1,-.41,-.304,.172),
                        (1.13,2.18,-.22,-.17,.11),(-.566,2.17,-1,.113,-.149),
                        (-.631,2.26,-1,.129,.107)]:
        tube([(x,y,z,.031),(x+.49*dx,y+.77*dy,z+.03,.016),
              (x+dx,y+dy,z,.005)],(24,16,13),sides=7)
        for j in range(9):
            t = r(.26,1.06)
            a = V((x+t*dx,y+dy*(t+.24*sin(pi*t)),z+.02))
            d = V((r(.019,.069)*(1 if dx>0 else -1),r(.013,.091)*(-1)**j,r(-.057,.064)))
            w = V((-d.y,d.x,.022))*r(.11,.19)
            quad("solid",[a,a+.39*d+w,a+d,a+.55*d-w],tint((22,19,14),r(.61,1.39)))

    # Rounded stones on either bank catch a little rim light from the inlet.
    for a,b,z,w in [(-2.5,.255,-1.65,.54),(-2.74,.34,-1.91,.46),
                    (-2.26,.225,-1.36,.38),(-1.485,.214,-1.84,.307),
                    (.86,.178,-.36,.315),(1.26,.219,-.49,.35),
                    (1.73,.282,-.53,.33),(1.96,.285,-.51,.32)]:
        mound = lump((a,b,z),(w,w*.51,w*.65),(44,49,25),rough=.106,count=13,rings=6)
        grass = random.Random(int(1000*a)).uniform
        for (x,y,d),_,tone in mound[-3][:-1]+mound[-2][:-1]:
            for j in range(8):
                blade(x+grass(-.054,.054),y-.021,d,.011,grass(-.053,.053),
                      grass(.017,.055),tint(tone,grass(.76,1.33)))
    # Cluster blades at the crests of the moss cushions on the roots.
    for a,b,z,w in [(-1,.05,-.57,.31),(-.67,.12,-.51,.27),(.06,.079,-.25,.181),
                    (.44,.082,-.12,.16),(.85,.16,-.57,.25),(1.09,.24,-.87,.32),
                    (1.37,.26,-.95,.32),(1.99,.31,-.88,.35),(-1.19,.234,-1.76,.406)]:
        for j in range(36):
            t = r(-.96,.96)
            x = a+w*t
            y = b+w*.58*(1-t*t)**.5-.026
            z0 = z+r(-.21,.38)*w
            for k in range(5):
                blade(x+r(-.028,.028),y,z0,.011,r(-.053,.053),r(.017,.079),
                      tint((46,47,21),r(.62,1.46)))


def weathering():
    # Split root reaching across the low bank, with a strip of exposed sapwood.
    path = [(-.312,.349,-.287,.094),(-.361,.222,-.141,.067),
            (-.39,.149,.022,.065),(-.591,.112,.101,.085),(-.73,.092,.142,.057),
            (-.902,.083,.14,.037),(-1.031,.064,.091,.009)]
    tube(path,(69,54,40),sides=21,rough=.16,steps=6)
    tube([(-.372,.198,-.015,.042),(-.449,.147,.111,.032),(-.604,.136,.17,.018),
          (-.695,.089,.176,.007)],(89,70,49),rough=.163,steps=4)
    tube([(-.614,.548,-.743,.088),(-.782,.344,-.622,.083),(-1.064,.196,-.343,.061),
          (-1.218,.116,-.227,.058),(-1.404,.094,-.187,.01)],(76,58,42),rough=.191,steps=4)
    # Dark undercaps and pale scales are visible below the two low perches.
    for x,y,z,w in [(-.437,.36,.123,.077),(-1.491,.153,-.231,.063)]:
        lump((x,y-.018,z),(w*1.18,.019,w*1.12),(33,21,19),"timber",.086,12)
        lump((x,y+.019,z+.033),(.021,.009,.02),(122,87,58),"solid")
    lump((.049,.197,-.1),(.149,.114,.103),(48,46,26),rough=.11,count=13)
    # At the fork the dark low roots disappear into the reflected light.
    lump((-1.773,.092,-1.42),(.343,.19,.421),(43,44,27),rough=.092,count=13)
    lump((-2.188,.22,-1.35),(.398,.237,.417),(54,54,29),rough=.09,count=16)
    tube([(-.542,.752,-.599,.036),(-.652,.552,-.637,.024),
          (-.727,.449,-.667,.009)],(97,77,47),sides=9)
    # Bent saplings below the upper planks and the shadow over the arch.
    tube([(1.187,2.07,-.154,.089),(1.378,2.165,-.092,.08),
          (1.66,2.229,-.079,.065),(1.89,2.325,-.086,.035)],(36,24,18),sides=11)
    # Stepped moss around the shallow ends of the roots and the crest of the lane.
    for x,y,z,w,h in [(-.97,.084,-.231,.261,.138),(-.72,.169,-.249,.253,.12),
                      (.553,.123,.036,.16,.123),(.177,.118,-.033,.181,.083),
                      (-2.088,.075,-.51,.329,.123),(1.828,.206,-.396,.41,.188)]:
        lump((x,y,z),(w,h,w*.72),(53,50,29),rough=.116,count=15,rings=6)
    # Flattened knots with a dark centre and a broken raised lip.
    for x,y,z,w in [(-.38,1.72,-.563,.043),(-.347,.54,-.342,.026),
                    (.215,.682,-.292,.039),(.305,1.723,-.628,.031),
                    (-.416,.199,.065,.026),(.376,.349,-.129,.032)]:
        ring = [(x+w*sin(a), y+1.36*w*cos(a),z+.01*sin(a*3),w*(.28+.12*sin(a*3)))
                for a in np.linspace(-.55,5.7,13)]
        tube(ring,(76,57,40),sides=8,rough=.15)
        lump((x,y,z),(w,.06,.018),(33,23,18),"bark",.13,12)
    # Fine, crooked tips between the high deck and its supporting branch.
    for x,y,dx,dy in [(1.47,1.923,.202,-.102),(1.73,1.962,.295,.091),
                      (1.549,2.14,.318,.051),(1.141,2.051,-.173,.132),
                      (1.873,1.994,.152,-.133),(.99,2.003,.063,.169)]:
        tube([(x,y,.04,.017),(x+.36*dx,y+.08*dy,.06,.013),
              (x+.66*dx,y+.68*dy,.054,.01),(x+.93*dx,y+.77*dy,.058,.006),
              (x+dx,y+dy,.063,.002)],(31,22,18),sides=7,rough=.18)
    # Tapering woody toes cover the shear ends of the buttresses.
    tube([(.258,.667,-.433,.128),(.316,.429,-.29,.131),(.476,.273,-.224,.102),
          (.676,.189,-.184,.063),(.794,.144,-.138,.006)],(68,54,39),
         sides=18,steps=6,rough=.153)
    tube([(-.455,.396,-.492,.066),(-.487,.251,-.307,.052),(-.598,.174,-.032,.039),
          (-.769,.128,.146,.024),(-.941,.097,.181,.008)],(64,48,36),
         sides=13,steps=5,rough=.161)
    # Interlocking hummocks beyond the near verge catch a narrow strip of sky.
    for x,y,z,w,h in [(-1.51,-.388,1.68,.84,.273),(-1.16,-.31,1.692,.646,.265),
                      (-.522,-.29,1.547,.731,.211),(.387,-.322,1.323,.789,.24)]:
        lump((x,y,z),(w,h,.48),(32,31,21),rough=.086,count=19,rings=8)


def fork():
    # Three darker stones sit in the shadow beneath the bird perches.
    for x,y,z,w in [(.872,.221,-.181,.188),(1.06,.313,-.329,.166),(1.24,.211,-.219,.16)]:
        lump((x,y,z),(w,w*.68,w*.9),(47,43,29),rough=.118,count=15,rings=8)
    # A sunlit fold down the inner side tree and a grassy ridge running
    # beneath its root, behind the left spawn.
    tube([(-3.784,.173,-.204,.096),(-3.874,.714,-.183,.057),
          (-3.898,1.222,-.286,.041),(-3.945,1.74,-.345,.039),
          (-3.947,2.34,-.365,.017)], (66,49,34),sides=12,steps=3)
    lump((-3.12,.232,-.82),(.411,.261,.272),(58,52,31),count=16)
    # The lower edge of the crown overlaps the timber in the low lens.
    # Keep the twigs and leaf sprays below the playable upper surface.
    rng.seed(127)
    tube([(.83,1.952,-.56,.062),(1.135,2.08,.02,.102),
          (1.38,2.161,.086,.111),(1.65,2.179,.12,.087),
          (1.892,2.197,.124,.054),(2.173,2.31,.208,.011)],(26,17,12),sides=19,steps=4)
    for x,y,dx,dy in [(1.18,2.138,-.183,.094),(1.47,2.13,-.32,.14),
                      (1.5,2.13,.246,.12),(1.64,2.206,.34,.123),
                      (1.42,2.116,.24,-.178),(1.84,2.189,.28,-.068)]:
        tube([(x,y,.14,.035),(x+.36*dx,y+.44*dy,.179,.023),
              (x+.76*dx,y+.67*dy,.165,.014),(x+dx,y+dy,.182,.003)],
             (24,16,12),sides=9,steps=4)
        for j in range(7):
            t = r(.22,1.08)
            a = x+dx*t
            b = y+dy*t + r(-.025,.051)
            z = r(.18,.277)
            size = r(.062,.135) if dy>0 else r(.031,.047)
            tone = tint((31,29,20),r(.6,1.45))
            quad("leaf",[(a-size,b+size,z),(a+size,b+size,z+.026),
                         (a+size,b-size,z),(a-size,b-size,z-.026)],tone)


textures()
basin()
tree()
decks()
dummy(-2.609,2.522,-.58,.046)
dummy(2.785,3.74,-.06,-.067)
sides()
details()
coast()
accents()
undergrowth()
weathering()
fork()
export()
