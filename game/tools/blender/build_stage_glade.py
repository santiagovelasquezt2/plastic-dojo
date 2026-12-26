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
    bark = (127+11*grain(11, 4)+12*grain(180, 29)+8*noise(480)
            - 74*cracks + 49*np.roll(cracks, 5, 1) - 43*cross)
    # Reference bark is rough and mottled, not long smooth facets: add blotchy pits and
    # cross-grain flakes from a private stream so later textures keep their draws.
    state = np_rng.bit_generator.state
    np_rng.bit_generator.state = np.random.default_rng(777).bit_generator.state
    mottle = (24*noise(13) + 17*noise(37) + 10*noise(83) + 5*noise(211)
              - 26*np.maximum(noise(54)-.9, 0) - 14*np.maximum(noise(150, 40)-1.0, 0))
    np_rng.bit_generator.state = state
    bark = bark + mottle + 22*cracks
    save("bark", 128+.51*(bark-128))
    dapple = noise(5) + .44*noise(17) + .15*noise(52)
    moss = 128 + 11*dapple + 7*noise(39) + 4*noise(118) + 3*noise(400)
    save("moss", np.stack([moss, moss+3*noise(19), moss-8*dapple], axis=2))
    grit = 123 + 15*dapple + 9*noise(35) + 5*noise(180) + 3*noise(500)
    save("dirt", grit - 23*np.maximum(0, noise(118)-1.4))
    lines = np.sin(tau*(x*48 + warp*14 + .3*noise(9, 3)))
    wood = 128+9*lines+14*grain(61, 4)+6*noise(270, 28)+3*noise(503)
    save("timber", wood-37*np.maximum(grain(146, 8)-.92, 0)-12*dapple)
    save("water", 128+3*noise(12, 92)+2*noise(31, 220)+noise(70, 472))
    # Break up the horizontal bands of the swept cliff faces.
    save("stone", 128+13*noise(9,4)+8*noise(27,11)+noise(79))
    # Sky plane spans x +/-60, y +36 to -24, behind the two rock walls.
    u, v = 120*x-60, 36-60*y
    # Luminous golden-cream backlit opening preserving console's warm golden sunset gradient.
    aperture = np.exp(-((u-2.0)/20.5)**2 - ((v-10.2)/22.5)**2)
    glow = 1 - (1-aperture)**2
    glow *= 1-.05*np.exp(-((u+13)/5.5)**2-((v-16.5)/7.5)**2)
    haze = np.exp(-((v-.4)/2.8)**2)
    sky = np.array([130,111,81]) + glow[:,:,None]*np.array([162,145,35])
    # Broad white-gold bloom core above the waterline and up through the canopy gap.
    sun = np.exp(-((u-.8)/11.5)**2 - ((v-4.5)/3.8)**2)
    high = np.exp(-((u-3.2)/9.2)**2 - ((v-15.0)/6.6)**2)
    sky += (sun+high)[:,:,None]*np.array([18,48,148])
    sky += haze[:,:,None]*(np.array([218,180,108])-sky)*.85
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
    sign = Image.new("RGB", (160, 480), (43,33,28))
    draw = ImageDraw.Draw(sign)
    for i in range(260):
        a,b=r(0,160),r(0,480)
        c=int(r(26,60))
        draw.line((a,b,a+1,b+90),fill=(c,c-11,c-17),width=rng.randint(1,3))
    draw.rectangle((1,2,158,478),outline=(27,20,18),width=8)
    # 功夫 in two vertical brush groups.
    glyphs = Image.new("L",(160,480),0)
    gdraw = ImageDraw.Draw(glyphs)
    for points in [[(23,87),(68,82)],[(47,84),(45,151)],[(18,161),(72,141)],
                   [(65,105),(132,99),(123,167),(114,182),(96,172)],
                   [(91,65),(85,117),(74,158),(49,189)],
                   [(37,298),(120,293)],[(19,333),(137,326)],
                   [(81,261),(77,328),(65,356),(42,379),(20,390)],
                   [(80,331),(103,367),(134,385)]]:
        gdraw.line(points,fill=255,width=13,joint="curve")
    # Reference's glyphs are low-contrast and soft: blur the strokes on their own layer.
    sign.paste(Image.new("RGB",(160,480),(96,84,76)),(0,0),glyphs.filter(ImageFilter.GaussianBlur(2.3)).point(lambda v:int(v*.9)))
    for a in (24,136):
        for b in (24,455):
            draw.ellipse((a-6,b-6,a+6,b+6),fill=(22,16,12))
            draw.ellipse((a-4,b-5,a+3,b),fill=(113,92,66))
    wrng = random.Random(9917)  # separate stream: leaves the main rng sequence untouched
    wr = lambda a,b: wrng.uniform(a,b)
    # Weathering: dark rain streaks, pale chipped paint flecks over the glyphs,
    # and soot in the corners so the board reads as old, not freshly painted.
    for i in range(70):
        a,b=wr(4,156),wr(4,440)
        draw.line((a,b,a+wr(-2,2),b+wr(30,150)),fill=(21,15,13),width=wrng.randint(1,4))
    for i in range(120):
        a,b=wr(8,152),wr(8,472)
        w=wrng.randint(1,3)
        draw.rectangle((a,b,a+w,b+wrng.randint(1,3)),fill=(31,24,21))
    for i in range(55):
        a,b=wr(10,150),wr(60,420)
        draw.ellipse((a,b,a+wrng.randint(2,5),b+wrng.randint(2,4)),fill=(43,34,30))
    sign.filter(ImageFilter.GaussianBlur(1.2)).save(TEX/"plaque.png")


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


grit_rng = random.Random(5521)  # private stream: bark grain never shifts the layout draws


def tube(path, col=(53,41,31), mat="bark", sides=10, rough=.075, steps=2, repeat=1, grit=0, lumpy=0):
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
            # Grain: fine per-vertex pits and ridges break up the smooth sweep of the ribs.
            g = grit_rng.uniform(-1,1) if grit else 0
            # lumpy: broad low-frequency swellings (no random draws) for a matte, knobbly mass.
            bulge = lumpy*(sin(2*a+v*2.3+phase)*sin(3*a-v*1.7)+.8*sin(a-v*3.1+phase*2)*cos(4*a+v*2.2))
            pt = p.xyz + n*p.w*(1+bulge+rib*rough+grit*(g+.6*sin(23*a+v*9+phase)))
            shade = .77 + .34*n.y+.17*n.x+.13*sin(3*a+v*2+phase)*min(rough*15,1)
            shade += .17*rib*min(rough*10,1) + .21*max(-n.z,0)
            shade *= 1+(.5*g+.3*sin(31*a-v*13+phase))*min(grit*14,1)
            color = col(pt,n,shade) if callable(col) else tint(col,shade)
            row.append((pt,(j/sides*repeat,v),color))
        rows.append(row)
    grid(mat, rows)


def lump(center, radii, color, mat="moss", rough=.12, count=8, rings=4):
    cx,cy,cz = center
    w,h,d = radii
    phase = r(0,tau)
    rows = []
    for j in range(rings+1):
        b = pi*(j/rings-.5)
        row = []
        for i in range(count+1):
            a = tau*i/count
            dx,dy,dz = sin(a)*cos(b),sin(b),cos(a)*cos(b)
            k = 1+rough*(cos(3*a+b+phase)+.41*sin(6*a+3*b))*cos(b)
            p = (cx+w*dx*k,cy+h*(dy+k-1),cz+d*dz*k)
            value = .65+.47*dy+.18*dx+.75*(k-1)
            row.append((p,(i/count*max(w*2,.5),j/rings*max(h,.5)),tint(color,value)))
        rows.append(row)
    grid(mat, rows)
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
    return .268*exp(-((x+2.08)/.489)**2)


def earth(x,z):
    bank = max(0, z-.43)
    back = max(0, -z-.46)
    waves = .61*sin(3*x+z*5)+.26*sin(11*x-z*7)+.13*cos(19*x+z*13)
    return floor(x) + bank*(-.20+.031*waves) + min(back,1.3)*(.138+.14*waves-saddle(x))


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
                light *= 1-.32*exp(-((a-.02)/1.44)**4-((b+.31)/.34)**2)
                light *= 1-.74*min(1,max(0,(abs(a)-3.18)/.86))
                light *= 1-.36*exp(-((abs(a)-3.92)/.52)**2-((b-.1)/.75)**2)
                if mat=="dirt":
                    edge = abs(2*j/13-1)
                    wear = .93+.105*sin(a*8-b*4)+.068*cos(23*a+13*b)
                    # Carry the ochre into the bank, matching the first moss row.
                    c = tint((147,118,77),light*wear*(1-.54*edge**3)*(.965-.12*b))
                elif z>0:
                    shoulder = exp(-((z-.48)/.31)**2)
                    c = tint((30+19*shoulder,30+14*shoulder,21+8*shoulder),
                             light*(.94+.09*cos(z*5)))
                else:
                    c = tint((51,51,23),light)
                row.append(((a,earth(a,b),b),(a*.65,b*.65),c))
            rows.append(row)
        grid(mat,rows)
    # Narrow broken edge of the dirt strip and taller grass on the rear bank.
    for i in range(4900):
        a = r(-4.25,4.1)
        z = r(.43,.685)+.04*sin(9*a) if i<2600 else r(-1.72,-.29)
        h = r(.013,.056) * (2.35 if z<-.76 else .92)
        b = earth(a,z)-.012
        dx = h*r(-.61,.61)
        w = r(.005,.012)
        c = tint((47,41,25) if z>0 else (39,42,23),r(.76,1.31))
        # Keep the fine grass along the path. The rear blades behind the
        # boulders need less density. Preserve the seeded layout downstream.
        if i < 2600 or i % 4 == 0:
            blade(a,b,z,w,dx,h,c)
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
            y -= saddle(x) + .014
            for lean in (-.56,-.31,0,.18,.39,.64):
                h = tufts(.039,.081)
                tip = x + h*(lean+tufts(-.32,.32))
                blade(x+tufts(-.036,.036),y,d,.012,tip-x,h,tint(tone,tufts(.68,1.11)))
    # Cut back the overlapping shoulders too, so the reflection remains visible.
    for i in range(start,len(bank_verts)):
        a,b,z = bank_verts[i]
        bank_verts[i] = (a,b-saddle(a),z)
    for i in range(36):
        a = r(-6,6)
        z = r(1.1,3.35)
        lump((a,earth(a,z)-.18,z),(r(.4,1.1),r(.12,.3),.57),(30,31,20),count=7,rings=3)


def tree():
    def bole(p,n,s):
        light = .89 + .15*sin(p.y*4+p.x*3)+.21*max(p.x,0)-.05*cos(p.x*17+p.y*3)
        return tint((61,48,40), s*light)
    tube([(-.08,-.09,-1,.74),(.034,.41,-.96,.62),(.06,.78,-.97,.594),
          (-.014,1.14,-.96,.567),(-.004,1.49,-.95,.572),(.013,1.94,-.97,.536),
          (.034,2.24,-1,.458),(-.034,2.61,-1,.44),
          (-.21,3.18,-1,.317),(-.18,3.73,-1.04,.33),(-.48,4.68,-1,.21),
          (-.66,5.28,-1,.095)],bole,sides=64,steps=9,rough=.02,repeat=2,grit=.04,lumpy=.05)
    # Roots in front of and behind the foot of the trunk.
    for a,length in [(-1.65,1.72),(-1.25,1.29),(-.95,1.03),(-.47,.98),(.15,.711),
                     (.66,1.14),(1.06,1.45),(1.55,1.84),(1.94,1.94)]:
        path = []
        for t,h,w in [(.14,1.24,.29),(.33,.72,.25),(.53,.39,.19),
                      (.69,.23,.18),(.89,.15,.12),(1.16,.067,.027)]:
            a1 = a+.21*sin(7*t+a)+.06*cos(15*t-a)
            xx = sin(a1)*length*t
            rise = h*(.93+.19*sin(a*5+t*4))
            path.append((xx,floor(xx)+rise-.055,-1+.79*cos(a1)*t - .32*max(0,sin(a1))*t,w*r(.83,1.25)))
        tube(path,(51,39,31) if a>0 else (40,31,26),sides=15,rough=.055,steps=2)
    for a,b,z,w in [(-1,.05,-.57,.31),(-.67,.12,-.51,.27),(-.89,.048,-.31,.22),
                     (.06,.095,-.18,.213),(.44,.082,-.12,.16),(.85,.16,-.57,.25),
                     (1.09,.24,-.87,.32),(1.37,.26,-.95,.32),(1.99,.31,-.88,.35),
                     (-1.397,.329,-1.87,.345)]:
        lump((a,b,z),(w*1.19,w*.63,w),(49,48,25),rough=.111,count=15)
    limbs = [
        [(-.16,1.31,-1,.108),(-.843,2.57,-1.12,.148),(-.91,3.21,-1.22,.12),
         (-1.19,3.67,-1,.084),(-1.81,4.34,-1.16,.04)],
        [(-.89,3.13,-1.2,.081),(-.69,3.54,-1.3,.073),(-.56,4.26,-1.5,.04)],
        [(.066,2.12,-.95,.33),(.52,2.62,-1.22,.225),(.7,3.3,-1.15,.175),
         (.92,3.98,-1.12,.14),(1.3,4.6,-1.1,.105),(1.78,5.02,-1,.05)],
        [(.14,2.16,-.93,.235),(.7,2.64,-.88,.2),(.97,3.35,-.84,.137),
         (1.32,3.78,-.82,.1),(1.75,4.02,-.95,.075),(2.1,4.13,-1.13,.045)],
        [(-.18,3.14,-.87,.21),(-.5,3.82,-.78,.176),(-1.35,4.27,-.93,.109),
         (-2,4.42,-1.17,.052)],
        [(.12,1.08,-.95,.27),(.6,1.46,-.87,.165),(.8,1.82,-.72,.118),
         (1.05,2.04,-.46,.118),(1.3,2.15,-.22,.12),(1.7,2.2,-.1,.1),
         (2.35,2.3,-.04,.07),(2.59,2.4,-.09,.025)],
        [(-.16,.94,-.75,.225),(-.38,1.14,-.55,.167),(-.54,1.301,-.28,.108),
         (-.85,1.297,-.15,.103),(-1.15,1.272,-.13,.094),
         (-1.42,1.337,-.11,.082),(-1.62,1.372,-.095,.072),
         (-1.76,1.402,-.085,.066),(-1.80,1.408,-.083,.05)],
        [(1.32,2.26,-.046,.064),(1.51,2.10,.03,.045),(1.77,2.12,.04,.031),
         (1.99,2.12,.075,.016),(2.12,2.073,.11,.002)],
        [(1.55,2.11,.037,.029),(1.76,2.04,.076,.017),(1.826,2,.089,.002)]]
    for i,path in enumerate(limbs):
        first = len(batches["bark"][0])
        tube(path,(49,37,28) if i<5 else ((53,41,27) if i==6 else (30,21,18)),sides=14 if i!=6 else 12,
             steps=2 if i!=6 else 5,rough=.075 if i!=6 else .02,grit=.0 if i!=6 else .02)
        if i==6:
            lower_projection("bark",first,rooted=True)
    # Gnarled underside of the plank branch: knuckles hang below the beam so the
    # lower profile is broken, while the top line (and the three sky gaps) stays as it was.
    krng = random.Random(6063)
    for kx,ky,kz,kw in [(-.7,1.2,-.15,.052),(-.98,1.19,-.14,.045),(-1.23,1.205,-.12,.048),
                        (-1.47,1.28,-.11,.04),(-1.66,1.318,-.1,.034)]:
        lump((kx,ky-.01,kz+krng.uniform(-.02,.02)),(kw*1.2,kw*.8,kw*.9),(46,35,27),"bark",.3,9,3)
    # Cut branch ends and the worn pale scar next to the plaque.
    for a,b,z,w in [(-.518,1.54,-.41,.073),(-.26,1.601,-.25,.062),
                     (-.19,1.676,-.315,.043),(.61,1.49,-.61,.111),(-.54,2.85,-.92,.12)]:
        tube([(a*.58,b-.19,-.85,w*1.29),(a,b,z-.02,w),(a,b+.02,z+.036,w*.81)])
        lump((a,b+.027,z+.042),(w*.62,w*.6,.016),(54,41,30),"bark",.24,9,3)
    # The worn pale scar: a wide, lobed, nearly flush patch of tan bark. Its left edge is
    # notched where dark bark intrudes; the right side bulges. Left and right edges differ.
    srng = random.Random(3318)
    # Dark recess collar first (slightly larger), then the tan patch: broad flat base
    # tapering to a pointed arch, nestled between dark ridges.
    for scale,col,dz in [(1.2,(30,23,19),.0),(1.0,(90,73,54),-.008)]:
        wide = 1.3  # reference's patch is a broad belly, not a thin leaf
        rows = []
        # Narrow, tall, irregular patch: round belly low, notched on the left, thin top lobe.
        for b,hl,hr in [(.9,.04,.05),(.94,.07,.085),(1.0,.085,.1),(1.1,.09,.11),(1.18,.07,.115),
                        (1.26,.085,.12),(1.34,.1,.105),(1.42,.075,.08),(1.5,.05,.06),
                        (1.57,.035,.04),(1.62,.015,.018),(1.65,.0,.0)]:
            cx = .08+.01*sin(5*b)-.03*(b-1.2)
            row = []
            for j in range(11):
                t = j/5-1
                half = hl if t<0 else hr
                a = cx+half*wide*scale*t*(1+(.08 if scale==1.0 else .03)*srng.uniform(-1,1))
                edge = min(1,2.4*(1-abs(t)))
                lit = (.74+.26*edge)*(.9+.2*srng.uniform(-1,1)+.1*sin(31*b+9*j))
                row.append(((a,b+.01*sin(19*a+4*b),-.171-.64*a*a-dz),(a,b),tint(col,lit)))
            rows.append(row)
        grid("bark",rows)
    quad("plaque",[(-.269,1.331,-.153),(-.104,1.32,-.119),
                   (-.082,.773,-.119),(-.233,.782,-.146)],white)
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
    # [05] underside silhouette and [11] diagonal end boards. At 35 degrees
    # the outermost front corner (-2.012, 1.60, .15) projects to u=202.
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
                skew = [-.17,-.157,-.116,-.033,.012,.054,.096,.11,.05][i]
                front = [.15,.205,.24,.197,.269,.124,.186,.208,.19][i]
                # Set the middle boards deeper in the crook. Limit the rake
                # at each lip to keep the three central sightlines open.
                b -= [0,.036,.072,.065,.028,.018,.014,.067,.087][i]
                w *= [.92,.76,.78,.80,.73,.76,.765,.94,1][i]
                back = max(back, -.63)
                front += [.0,.055,.015,.06,.035,.06,.063,.018,0][i]
                tilt = max(.01,min(.036,tilt+.012))
                slope += [0,.05,0,-.05,.06,-.04,.05,-.05,.03][i]  # reference's boards rake unevenly
                if i==2:
                    slope,tilt = -.16,.039
                if i==0:
                    back,w,a = -.58,.066,-1.9205
                    b,slope,tilt = 1.581,-.23,-.012
            def board(x,z,dy=0):
                return (a+x+skew*z,b+(x+skew*z)*slope+tilt*z+dy+lift,z)
            # Clipped corners, uneven end grain and a splinter missing from the lip.
            nick = r(-.43,.5)*w
            outline = [(-w,back+.033),(-w*.67,back),(w,back+r(.01,.06)),
                       (w,front-.04),(.73*w,front),(nick+.009,front),
                       (nick,front-r(.012,.067)),(nick-.011,front-.008),
                       (-w,front-r(0,.042 if high or i else 0))]
            depth = r(.028,.038) if high else r(.029,.037)
            # Reference's left branch planks are chunkier, darker blocks with clear
            # gaps and a slight upward curve at the tip. Scale only (no new r() draws).
            lift = 0.0
            if not high:
                depth *= 1.55 if i < 8 else .8
                # Uneven heights and a slight droop mid-span, fixed by index (no r() draws).
                lift = .026*(max(0,3-i)/3)**2 + .008*sin(i*2.7+.6)
            tone = tint((84,66,44) if high else (92,88,56),r(.79,1.12)*(.78 if high else .8))
            if not high and i == 8:
                tone = tint(tone,.74)  # reference's end board next to the trunk is as dark as its neighbours
            # Planar n-gons retain the concave notch when Blender triangulates.
            verts, uvs, colors, faces = batches["timber"]
            for dy,c in [(0,tone),(-depth,(37,29,23) if high else (41,30,22))]:
                indices = list(range(len(verts),len(verts)+len(outline)))
                faces.append(indices if dy==0 else indices[::-1])
                for x,z in outline:
                    verts.append(board(x,z,dy))
                    uvs.append((x,1-z))
                    colors.append((*c,255))
            for j,(x,z) in enumerate(outline):
                nx,nz = outline[(j+1)%len(outline)]
                cut = (63,52,35) if not high and 3 <= j <= 7 else (57,43,32)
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
        return (a+.895*x+lean*y,b+y-lean*x,z+d+.078*y)

    def ring(levels,zaxis=False):
        rows = []
        for t,rad,c in levels:
            row = []
            for i in range(37):
                ang = i*tau/36
                radius = rad*(1+.022*sin(5*ang+t)+.018*cos(7*ang+2*t))
                dx,dz = sin(ang)*radius,cos(ang)*radius
                p = local(dx,.161+dz,t) if zaxis else local(dx,t,dz)
                row.append((p,(i/18,t),tint((66,51,40),c*(.74+.29*sin(ang-.25)+.06*cos(7*ang)))))
            rows.append(row)
        grid("timber",rows)
    ring([(-.531,0,.16),(-.53,.272,.21),(-.503,.295,1.03),(-.466,.283,.7),(-.41,.272,1),
          (.29,.319,1.05),(.434,.348,1.18),(.456,.36,1.54),(.486,.369,.75),(.51,.36,.87),
          (.524,.328,1.78),(.521,.281,.89),(.51,0,.44)])
    ring([(.25,.16,1.12),(.34,.153,1.81),(.368,.135,1.47),(.369,.112,.75),
          (.34,.104,.31),(.321,0,.105)],True)
    for i,ang in enumerate((-.12,pi-.12,.754,pi+.754)):
        yy = .108 if i<2 else -.211
        tube([(*local(cos(ang)*k,yy+(-.04 if i<2 else .13)*k,sin(ang)*k),w)
              for k,w in ((.22,.043),(.86,.037),(.866,.001))],
             (65,48,35),"timber",12,0,1)
    tube([(*local(0,.465,0),.106),(*local(0,.572,0),.076),(*local(0,.592,0),.042),
          (a+lean,9,z,.033)],(64,47,31),"bark",10,.043,1)


def sides():
    for sign in (-1,1):
        def rim(p,n,s):
            shadow = .59+.41*min(1,max(0,p.y))
            return tint((33,26,22), shadow*(.72+.17*s+.59*max(0,-sign*n.x)**6))
        for i,(a,z,w,lean) in enumerate([(4.39,-.37,.512,.018),(5.87,.44,.49,-.025),
                         (6.4,.89,.77,.05),(7.55,1.22,.64,-.11),(8.65,-.72,.89,.16),
                         (9.72,.15,.63,.087),(10.42,1,.94,-.17)]):
            if sign==-1 and i==0:
                a = 4.365
            a *= sign
            path = [(a+sign*(lean*h+.069*sin(h*2+i)),h,z+.061*sin(h),
                     w*(1+.51*exp(-h*2)+.06*sin(h*4))) for h in (-.22,.37,.68,1.2,1.6,2.8,4.1,6,8,11)]
            tube(path,rim,sides=20,steps=3 if i<2 else 2,rough=.05,repeat=2,grit=.035)
            for j in range(4):
                ang = r(-1.4,1.4)
                tube([(a,r(.7,1.31),z,.29),(a+sin(ang)*.53,.43,z+.34,.222),
                      (a+sin(ang)*.85,.14,z+.97,.078)],rim,sides=7,steps=1)
            lump((a,.18,z+.39),(.76,.42,.72),(38,39,21))
        for i in range(2 if sign<0 else 0):
            aa = sign*3.899
            h = .979+i*.236
            lump((aa,h-.039,.035),(.347,.079,.251),(26,21,19),"bark",.067)
            lump((aa+.018*i,h,.035),(.37,.113,.264),(71,58,47),"bark",.063)
        for i in range(2 if sign<0 else 0):
            a = sign*(4.29+i*.32)
            z = .89+.16*i
            tube([(a,.06,z,.034),(a-.04,.79,z,.021),(a+.09,1.56,z,.011)],(38,41,16))
            for j in range(4):
                lump((a+r(-.23,.12),.61+j*.237+r(-.086,.091),z),
                     (r(.18,.29),.049,.167),(28,34,18),rough=.186)
        # Foreground purple daisy blossoms. The right-hand group is right_corner();
        # the old specs still run here, into the void, so the seeded layout
        # downstream keeps its draws.
        kept = {name: [len(part) for part in lists] for name,lists in batches.items()}
        if sign > 0:
            daisy_specs = [
                (3.62, 0.34, 1.58, 0.42),
                (4.06, 0.72, 1.66, 0.48),
                (3.48, 0.68, 1.15, 0.21),
                (4.72, 0.54, 1.56, 0.40),
            ]
        else:
            daisy_specs = [
                (4.93, 0.398, 1.415, 0.36),
                (4.87, 0.82, 1.04, 0.21),
                (5.63, 0.591, 1.493, 0.37),
            ]
        for a,b,z,size in daisy_specs:
            center = V((a*sign,b,z))
            for j in range(21):
                ang = (j+r(-.16,.16))*tau/21
                u = V((sin(ang),cos(ang),r(-.22,.20)))*size
                v = V((cos(ang),-sin(ang),0))*size*r(.095,.150)
                c = tint((104,56,108),r(.85,1.12))
                rows = []
                for rad,w in ((.14,.16),(.48,.96),(.84,.76),(r(.90,1.10),.08)):
                    rows.append([(center+u*rad+v*w*k,(k,rad),tint(c,.34+.50*rad-.20*abs(k)))
                                 for k in (-1,0,1)])
                grid("solid",rows)
            lump(center+V((0,0,.055)),(size*.25,size*.25,size*.16),(104,76,38),"moss",.04)
            lump(center+V((0,0,.080)),(size*.14,size*.14,size*.10),(56,34,26),"moss",.03)
        if sign > 0:
            for name,lists in batches.items():
                for part,count in zip(lists,kept.get(name,(0,0,0,0))):
                    del part[count:]


# Right-hand corner: three daisies, a mossy rock and a toadstool. Centres solved
# together from plates 02, 04 and 10 and 4RphqKqOZOE 9.0 and 9.8 s, which agree
# on one place for each to about 3 px in 640. Yaw is read from the foreshortened
# hearts: the flowers look left, away from the trunk.
corner_rng = random.Random(907)  # private stream, as grit_rng


def daisy(center, size, yaw, glow=1):
    q = corner_rng.uniform
    side,face = V((cos(yaw),0,sin(yaw))),V((-sin(yaw),0,cos(yaw)))
    up = V((0,1,0))
    for j in range(21):
        ang = (j+q(-.14,.14))*tau/21
        length = size*q(.93,1.04)
        u = side*sin(ang)+up*cos(ang)
        v = (side*cos(ang)-up*sin(ang))*size*q(.098,.118)
        lift,c = -q(.18,.36),tint((114,58,100),glow*q(.86,1.12))  # swept back
        rows = []
        # Long parallel petals with blunt, rounded tips.
        for rad,w in ((.14,.34),(.42,.84),(.70,1),(.88,.86),(.97,.52),(1,.14)):
            rows.append([(center+u*length*rad+v*w*k+face*size*lift*rad*rad,(k,rad),
                          tint(c,.42+.58*rad-.16*abs(k))) for k in (-1,0,1)])
        grid("solid",rows)
    rows = []
    for ring in range(5):
        b = ring/4*pi/2
        rows.append([(center+(side*sin(a)+up*cos(a))*size*.25*cos(b)+face*size*(.04+.15*sin(b)),
                      (i/12,ring/4),tint((112,78,34),.62+.4*sin(b)+.1*cos(a)))
                     for i,a in enumerate(k*tau/12 for k in range(13))])
    grid("moss",rows)


def right_corner():
    global r
    shared,r = r,corner_rng.uniform
    daisy(V((3.75,.61,2.51)),.315,.66)
    daisy(V((4.05,1.03,1.60)),.15,.85,1.4)
    daisy(V((4.31,1.20,3.01)),.25,.62)
    lump((4.09,.46,1.36),(.42,.47,.32),(29,29,17),rough=.12,count=16,rings=8)
    # Toadstool: a drooping cone on a stalk that spreads into the moss.
    tube([(4.70,-.2,1.42,.50),(4.68,.35,1.42,.40),(4.65,.80,1.42,.25),(4.64,1.26,1.42,.19)],
         (36,32,22),"moss",16,.06)
    rows = []
    for rad,h in ((.03,1.50),(.13,1.47),(.26,1.37),(.37,1.25),(.43,1.16),(.41,1.13),(.20,1.19)):
        rows.append([((4.64+rad*sin(a)*(1+.04*sin(3*a)),h+.02*sin(2*a+1),1.42+rad*cos(a)),
                      (i/9,h),tint((40,34,30),.70+.9*(h-1.13)+.12*sin(a+2.4)+.05*sin(9*a)))
                     for i,a in enumerate(k*tau/18 for k in range(19))])
    grid("solid",rows)
    r = shared


def details():
    for a,b,z,s in [(-1.61,.078,-.576,.065),(-.56,.264,-.16,.078),
                    (-3.88,.42,.32,.072),(3.54,.29,.02,.082)]:
        tube([(a,b,z,.021),(a+.014,b+s,z,.016)],(87,67,45),"timber")
        lump((a,b+s,z),(s,s*.615,s),(92,65,41),"bark")
    # Small upright groups in the distance and a leaning figure on the right.
    for i,(a,b,z) in enumerate([(-1.176,.468,-1.66),(-1.02,.47,-1.68),(-.735,.655,-.844),
                               (.035,.307,-.021),(1.049,.48,-.52),(1.134,.397,-.49),
                               (1.31,.438,-.57),(1.81,.47,-.67),(2.04,.483,-.605),
                               (2.38,.191,-.542),(.375,1.321,-.223),(-.762,2.622,-1.03)]):
        sign = -1 if a>0 else 1
        scale = .42 if i>9 else (.7 if i in (0,1,2,7,8,9) else .77)
        pecker = i>9
        def part(x,y,z_offset,radii,color):
            lump((a+x*sign*scale,b+y*scale,z+z_offset*scale),
                 tuple(v*scale for v in radii),color,"solid",.045,6,4)
        part(0,.068,0,(.061,.084,.052),(30,23,21) if pecker else (44,33,32))
        part(.012,.071,.046,(.034,.059,.018),(52,45,38) if pecker else (84,77,66))
        h = .044 if i==5 else .132
        part(.023,h,.047,(.05,.048,.044),(82,64,40) if i%3==0 else (64,49,31))
        part(.07,h-.011,.078,(.035,.018,.026),(108,52,34))
        part(.033,h+.009,.088,(.011,.011,.009),(17,14,13))


def coast():
    quad("sky",[(-60,36,-70),(60,36,-70),(60,-24,-70),(-60,-24,-70)],white)
    rows = []
    for j in range(32):
        z = -2-66*(j/31)**2
        row = []
        for i in range(45):
            a = (i-22)*(.314-z*.047)
            # Broad luminous golden-cream reflection merging into the backlit horizon.
            light = exp(-((a-.55)/(1.52-z*.148))**2)
            veil = min(1, max(0,(-z-2.5)/14))
            light = min(1,light*.68+veil*.72+.36*exp(-((a+2.25)/1.65)**2))
            c = (46+168*light,64+148*light,56+104*light)
            row.append(((a,.039,z),(a*.18,z*.15),c))
        rows.append(row)
    grid("water",rows)
    # Warm stratified cliffs and detached stack, foot to crest.
    for sign in (-1,1):
        for i in range(12):
            start = len(batches["stone"][0])
            z = r(-10.8,-7.4)
            a = sign*((5.63 if sign < 0 else 4.33) + 1.38*i)
            w = r(1.28,2.38) if i else 1.77
            height = r(8.1,18)
            def cliff(p,n,s):
                edge = (.6 if sign<0 else 1.07)*max(0,-sign*n.x)**4
                mist = .29*exp(-max(p.y,0)*.53)
                reflected = .44*exp(-((p.y-.04)/.19)**2)
                strata = .069*sin(p.y*2+p.x*1.7)+.083*cos(p.x*5+p.y*.8)
                if sign > 0:
                    # Warm-lit diagonal ledges split by darker clefts, not smooth pillars.
                    ledge = sin(p.y*3.1-p.x*2.3+p.z*.7)+.6*sin(p.y*7.3+p.x*3.9)
                    strata += .1*ledge - .05
                return tint((58,44,31) if sign<0 else (59,47,34),
                            .61+s*.19+edge+mist+reflected+strata)
            path = [(a+sign*(k+r(-.17,.17)),h*height,z+r(-.36,.36),w*scale)
                    for k,h,scale in [(0,-.1,1.13),(0,.04,1.13),(.28,.17,1),
                                      (.41,.25,1.07),(.64,.29,.99),(.88,.43,1.04),
                                      (1.05,.58,.95),(1.68,.67,1.21),(1.56,.92,.82),(2,1,.23)]]
            tube(path,cliff,"stone",10 if i<4 else 6,.057,1,2)
            # Partly embedded buttresses break the faces into sloping planes.
            for j in range(4):
                px = a+sign*r(-.12,1.6)
                ht, width, cap = r(.25,9), r(.86,1.67), r(1.83,3.67)
                profile = [(px,-.8,z+.93,width), (px,.39,z+1.12,width),
                           (px+sign*.23,ht+.8,z+1.29,width*.93),
                           (px+sign*.4,ht+.87,z+1.18,width*1.12),
                           (px+sign*.54,ht+cap,z+.86,width*.76),
                           (px+sign*.74,ht+cap+.29,z+.79,.06)]
                tube(profile, cliff, "stone", 8 if i<4 else 5, .084, 1)
            if sign < 0:
                verts = batches["stone"][0]
                for k in range(start,len(verts)):
                    x,y,d = verts[k]
                    verts[k] = (x-.014+.47*max(0,1-max(0,y)/2.9)+.16*max(0,min(1,(y-1.2)/1.72)),y,d)
    tube([(2.88,-.52,-19,1.1),(2.96,.29,-19,.76),(3.17,.49,-19,.46),
          (3.21,1.53,-19,.42),(3.28,1.72,-19,.34),(3.39,1.84,-19,.17)],
         (105,88,61),"stone",12,.099,2)
    for i in range(5):
        lump((-5.07-i*.74,.24,-23),(1.26,r(.53,1.21),1.27),(93,68,40),"stone")


def accents():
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
        tube([(x0*.65,2.44,z0-.24,.022),(x0+.04,1.89,z0-.14,width*.77),
              (x0-.043,1.36,z0-.112,width),(x0+.053,.78,z0-.016,width*.9),
              (x0*1.47,.39,z0+.046,width*1.27),(x0*2.48,.14,z0+.138,width*.74),
              (x0*2.75,.066,z0+.182,.014)],(47,35,30),sides=15,rough=.055)
    # Reference's upper-right bough carries a bare forked twig that dips below it toward
    # right-centre, plus a spur running on to the right. Stage-local, in front of the bough.
    for path in [[(1.25,2.03,.1,.05),(1.35,1.93,.12,.044),(1.45,1.83,.13,.038),
                  (1.55,1.77,.13,.03),(1.65,1.73,.13,.019),(1.73,1.76,.13,.006)],
                 [(1.53,1.82,.14,.024),(1.68,1.81,.14,.019),(1.81,1.86,.14,.012),(1.95,1.92,.14,.004)],
                 [(1.01,2.04,.1,.034),(1.08,1.94,.12,.024),(1.14,1.88,.12,.012),(1.19,1.85,.12,.004)]]:
        tube(path,(20,14,11),sides=7,steps=3,rough=.16,grit=.02)
    for x,y,z,dx,dy,k in [(.9,3.2,-1.4,.33,-.5,1),(1.42,3.34,-1.4,.3,-.55,1)]:
        tube([(x,y,z,.03),(x+dx*.35,y+dy*.4,z,.024),(x+dx*.55+.05*k,y+dy*.55+.06,z,.018),
              (x+dx*.8,y+dy*1.0-.03*k,z,.011),(x+dx*1.1,y+dy*1.12,z,.003)],
             (36,27,20),sides=7,steps=2,rough=.15)
    # Isolated leaf sprays between the lower right canopy and upper limb.
    for i in range(26):
        a,b,z = r(.96,2.28),r(3.13,3.67),r(-1.4,-.74)
        w = r(.178,.392)
        c = tint((24,27,19),r(.77,1.43))
        quad("leaf",[(a-w,b+w,z),(a+w,b+w,z+.14),(a+w,b-w,z),(a-w,b-w,z-.14)],c)
    # Shoulder of the supporting mound just below the distant pair in [05].
    lump((-1.19,.234,-1.76),(.47,.267,.43),(53,55,28),rough=.075,count=16)
    # Near-bank clumps and slivers interrupt the track edge.
    for i in range(68):
        a = r(-3.7,3.41)
        z = r(.52,.62)+.034*sin(9*a)
        lump((a,earth(a,z)-.024,z),(r(.064,.158),r(.019,.039),.102),
             tint((51,48,28),r(.79,1.14)),rough=.108,count=6,rings=3)
    # Magenta bird leaning between the two upright birds on the right root.
    lump((1.927,.522,-.63),(.042,.05,.034),(40,29,26),"solid")
    lump((1.957,.551,-.614),(.036,.04,.027),(54,38,31),"solid")
    lump((1.909,.536,-.594),(.033,.034,.034),(50,34,27),"solid")
    lump((1.871,.523,-.574),(.019,.01,.014),(96,55,36),"solid")
    lump((1.898,.541,-.553),(.008,.008,.008),(26,15,14),"solid")
    # Broken planes protrude from the coast. Pale facets turn into the opening.
    def rock(p,n,s):
        sun = max(0,-n.x)**2 * (.7+.3*cos(p.y*6+p.x))
        return tuple(c*(.7+.21*s)+sun*gain for c,gain in
                     zip((62,49,34),(86,85,74)))
    for x,y,z,w in [(2.53,.6,-6.79,.42),(2.79,1.53,-6.93,.364),
                    (3.12,2.38,-7.07,.48),(3.43,3.61,-7.16,.547),
                    (3.49,1.86,-6.36,.29),(3.77,2.69,-6.31,.32)]:
        tube([(x-.1,y-.94,z-.46,w*1.16),(x,y-.46,z,w),
              (x+.13,y,z+.02,w*.88),(x+.24,y+.15,z-.05,w*.64),
              (x+.36,y+.28,z-.34,w*.03)],rock,"stone",14,.103,3,grit=.05)
    # Sharper diagonal ledges and clefts across the right-hand cliff: low-poly slabs, lit from
    # the sunward side, from a private stream so the cliff layout draws stay put.
    lrng = random.Random(9917)
    for x,y,w,rise in [(3.55,1.0,.34,.3),(4.05,2.35,.3,.38),(4.3,1.35,.4,.32),(4.9,2.8,.34,.34),
                       (5.15,1.7,.42,.3),(5.7,3.05,.36,.4),(5.9,.95,.4,.28),(6.4,2.2,.4,.34)]:
        z0 = -6.5+lrng.uniform(-.2,.2)
        tube([(x-.6,y-rise,z0,w*.8),(x-.1,y-.1*rise,z0,w),(x+.3,y+.5*rise,z0-.05,w*.9),
              (x+.75,y+rise*1.4,z0-.2,w*.35)],rock,"stone",4,.2,2,grit=.07)
    # The low shoal runs out to the isolated rock at the waterline.
    lump((-4.18,.056,-23),(.995,.582,.433),(143,111,61),"stone")
    tube([(-3.24,-.1,-23,.42),(-3.24,.472,-23,.33),(-3.27,.723,-23,.204),
          (-3.36,.829,-23,.036)],(117,104,54),"stone",9,.12,1)
    # Perch in the upper fork and a ledge on the sunward side of the trunk.
    tube([(-.818,2.41,-1.12,.063),(-.753,2.461,-1.042,.048),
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
    tube([(.151,.91,-.49,.087),(.286,.66,-.338,.112),(.315,.354,-.154,.106),
          (.417,.204,-.086,.131),(.584,.139,-.047,.102),(.686,.071,.028,.026)],
         (51,39,33),sides=16,rough=.095,steps=4)
    tube([(-.43,.788,-.69,.161),(-.65,.433,-.616,.117),(-.943,.256,-.49,.083),
          (-1.143,.097,-.236,.051),(-1.314,.041,-.131,.004)],
         (62,47,34),sides=12,steps=3)

    # Low broken bank beneath the left fighter and the sunlit waterline.
    lump((-3.59,.147,-.246),(.57,.147,.222),(57,51,29),rough=.062,count=12)
    lump((-2.594,.122,-.439),(.354,.107,.208),(59,56,26),rough=.078,count=12)
    tube([(-3.24,.006,-10.3,.63),(-3.25,.377,-10.4,.54),
          (-3.24,.651,-10.37,.442),(-3.49,.747,-10.5,.206)],(114,82,49),"stone",11,.065,2)


def undergrowth():
    # Low branchlets below the main crown. Pair lanceolate leaves along
    # either side of the stems, keeping the woody tips exposed.
    for x,y,z,dx,dy in [(1.28,2.24,.03,.23,-.226),(1.52,2.11,.05,.36,-.087),
                        (1.74,2.27,.03,.45,-.13),(1.02,2.1,-.41,-.304,.172),
                        (1.13,2.18,-.22,-.17,.11),(-.77,2.17,-1,.211,-.132),
                        (-.80,2.26,-1,.215,.128)]:
        tube([(x,y,z,.031),(x+.49*dx,y+.77*dy,z+.03,.016),
              (x+dx,y+dy,z,.005)],(24,16,13),sides=7)
        for j in range(9):
            t = r(.26,1.06)
            a = V((x+t*dx,y+dy*(t+.24*sin(pi*t)),z+.02))
            d = V((r(.049,.124)*(1 if dx>0 else -1),r(.013,.091)*(-1)**j,r(-.057,.064)))
            w = V((-d.y,d.x,.022))*r(.17,.31)
            quad("solid",[a,a+.39*d+w,a+d,a+.55*d-w],tint((22,19,14),r(.61,1.39)))

    # Behind the upper fork the shoulder of the right cliff masks open sky.
    def shoulder(p,n,s):
        # Lit ledges alternate with olive-brown clefts running diagonally up to the right.
        band = sin(p.y*4.1-p.x*3.2)+.7*sin(p.y*9.3+p.x*2.1+n.x*3)
        return tint((135,111,84),.74+.3*s+.15*band+.12*max(0,-n.x))
    tube([(3.45,.8,-8.2,.91),(3.37,2.1,-8.4,1.01),(3.25,3.35,-8.4,1.25),
          (3.64,5.73,-8.5,1.48)],shoulder,"stone",15,.076,3,grit=.04)
    # Rounded stones on either bank catch a little rim light from the inlet.
    for a,b,z,w in [(-2.5,.255,-1.65,.54),(-2.74,.34,-1.91,.46),
                    (-2.26,.225,-1.36,.38),(-1.56,.215,-1.84,.31),
                    (.86,.178,-.36,.315),(1.26,.219,-.49,.35),
                    (1.73,.282,-.53,.33),(1.96,.285,-.51,.32)]:
        mound = lump((a,b,z),(w,w*.51,w*.65),(44,49,25),rough=.106,count=13,rings=6)
        grass = random.Random(int(1000*a)).uniform
        for (x,y,d),_,tone in mound[-3][:-1]+mound[-2][:-1]:
            for j in range(8):
                blade(x+grass(-.054,.054),y-.021,d,.011,grass(-.053,.053),
                      grass(.029,.088),tint(tone,grass(.76,1.33)))
    # Bark rolls over the dark rim of the scar, leaving a jagged hollow.
    tube([(.025,.908,-.21,.012),(.059,1.09,-.213,.02),(-.012,1.28,-.212,.03),
          (-.047,1.315,-.207,.02),(-.033,1.463,-.23,.02),(.012,1.534,-.238,.008)],
         (30,21,17),sides=9,rough=.14,grit=.03)
    # Cluster blades at the crests of the moss cushions on the roots.
    for a,b,z,w in [(-1,.05,-.57,.31),(-.67,.12,-.51,.27),(.06,.095,-.18,.213),
                    (.44,.082,-.12,.16),(.85,.16,-.57,.25),(1.09,.24,-.87,.32),
                    (1.37,.26,-.95,.32),(1.99,.31,-.88,.35),(-1.19,.234,-1.76,.406)]:
        for j in range(36):
            t = r(-.96,.96)
            x = a+w*t
            y = b+w*.58*(1-t*t)**.5-.026
            z0 = z+r(-.21,.38)*w
            for k in range(5):
                blade(x+r(-.028,.028),y,z0,.011,r(-.053,.053),r(.04,.119),
                      tint((46,47,21),r(.62,1.46)))


textures()
basin()
tree()
decks()
dummy(-2.663,2.545,-.58,-.094)
dummy(2.785,3.74,-.06,-.067)
sides()
right_corner()
details()
coast()
accents()
undergrowth()
export()
