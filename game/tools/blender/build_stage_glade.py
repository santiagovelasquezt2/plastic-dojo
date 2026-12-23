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
    Image.fromarray(np.clip(values, 0, 255).astype('uint8')).save(TEX / (name + ".png"))


def textures():
    # Grey 128 is unity. Grain and fissures follow the long axis of the limb.
    warp = .018*noise(6, 3) + .005*noise(23, 7) + .0016*noise(89, 43)
    def grain(w, h):
        a = noise(w, h)
        return a[np.arange(N)[:, None], ((x + warp)*N).astype(int) % N]
    grooves = grain(49, 8) + .37*grain(110, 19)
    cracks = np.maximum(grooves-.68, 0)
    cross = np.maximum(0, noise(37, 80)-1.5)
    bark = (128+15*grain(11, 4)+10*grain(180, 29)+8*noise(480)
            - 66*cracks + 34*np.roll(cracks, 3, 1) - 37*cross)
    save("bark", bark)
    dapple = noise(5) + .44*noise(17) + .15*noise(52)
    moss = 124 + 18*dapple + 12*noise(39) + 11*noise(118) + 9*noise(400)
    save("moss", np.stack([moss, moss+3*noise(19), moss-8*dapple], axis=2))
    grit = 126 + 10*dapple + 7*noise(35) + 10*noise(180) + 6*noise(500)
    save("dirt", grit - 23*np.maximum(0, noise(118)-1.4))
    lines = np.sin(tau*(x*48 + warp*14 + .3*noise(9, 3)))
    wood = 130+7*lines+10*grain(61, 4)+6*noise(270, 28)+5*noise(503)
    save("timber", wood-29*np.maximum(grain(146, 8)-1.1, 0))
    save("water", 128+6*noise(12, 92)+4*noise(31, 220)+3*noise(70, 472))
    save("stone", 128+10*noise(7)+7*noise(20)+4*noise(79))
    # Sky plane spans x +/-60, y +36 to -24, behind the two rock walls.
    u, v = 120*x-60, 36-60*y
    glow = np.exp(-((u+3)/10)**2-((v-10)/19)**2)
    glow += 1.15*np.exp(-((u-10)/7)**2-((v-10)/19)**2)
    glow += .52*np.exp(-((u+4)/10)**2-((v-21)/11)**2)
    haze = np.exp(-((v-1)/2.8)**2)
    base = np.clip((v-9)/21, 0, 1)
    sky = np.stack([199-52*base+99*glow+14*haze,
                    126-40*base+159*glow+47*haze,
                    56-6*base+122*glow+52*haze],axis=2)
    save("sky", sky+(4*noise(13)+2*noise(48))[:,:,None])
    # Angular sprays on transparent cards. Keep the silhouettes broken at the tips.
    im = Image.new("RGBA", (N, N), (100,100,100,0))
    draw = ImageDraw.Draw(im)
    for i in range(86):
        a, radius = r(0, tau), r(0, 428)
        cx, cy = 512+radius*cos(a), 512+radius*sin(a)
        for sign in (-1, 1):
            b = a+sign*r(.32, 1.31)
            length = r(36, 80)
            c = int(r(77, 170))
            draw.polygon([(cx+length*(s*cos(b)-t*sin(b)), cy+length*(s*sin(b)+t*cos(b)))
                          for s,t in [(0,0),(.3,.31),(.71,.32),(1,0),(.72,-.30),(.24,-.21)]],
                         (c,c,c,255))
    im.resize((512,512),Image.Resampling.LANCZOS).save(TEX/"leaf.png")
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
        draw.line(points,fill=(123,106,89),width=9,joint="curve")
    for a in (24,136):
        for b in (24,455):
            draw.ellipse((a-6,b-6,a+6,b+6),fill=(22,16,12))
            draw.ellipse((a-4,b-5,a+3,b),fill=(113,92,66))
    sign.filter(ImageFilter.GaussianBlur(1.4)).save(TEX/"plaque.png")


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


def tube(path, col=(53,41,31), mat="bark", sides=12, rough=.075, steps=3, repeat=1):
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
            pt = p.xyz + n*p.w*(1+rib*rough)
            shade = .77 + .34*n.y+.17*n.x+.13*sin(3*a+v*2+phase)*min(rough*15,1)
            shade += .17*rib*min(rough*10,1) + .21*max(-n.z,0)
            color = col(pt,n,shade) if callable(col) else tint(col,shade)
            row.append((pt,(j/sides*repeat,v),color))
        rows.append(row)
    grid(mat, rows)


def lump(center, radii, color, mat="moss", rough=.12, count=10, rings=6):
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


def export():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name,(verts,uvs,colors,faces) in batches.items():
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([(a,-c,b) for a,b,c in verts],[],faces)
        uv = mesh.uv_layers.new()
        uv.data.foreach_set('uv',np.asarray(uvs,'f')[np.ravel(faces)].ravel())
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


def earth(x,z):
    bank = max(0, z-.43)
    back = max(0, -z-.46)
    waves = .61*sin(3*x+z*5)+.26*sin(11*x-z*7)+.13*cos(19*x+z*13)
    return floor(x) + bank*(-.20+.057*waves) + min(back,1.3)*(.138+.14*waves)


def basin():
    for mat,z0,z1 in [('moss',-3.4,-.51), ('dirt',-.51,.51), ('moss',.51,5.8)]:
        rows = []
        for j in range(24):
            z = z1+(z0-z1)*j/23
            row = []
            for i in range(241):
                a = i*.1-12
                b = z + .049*sin(6*a)+.028*sin(14*a)+.018*sin(37*a)
                light = .95+.08*sin(a*5+z)+.04*sin(a*15+z*5)
                light *= 1-.49*exp(-((a-.02)/1.44)**4-((b+.31)/.34)**2)
                light *= 1-.64*min(1,max(0,(abs(a)-3.3)/.9))
                if mat=="dirt":
                    c = tint((134,100,63),light*(1-.53*(abs(2*j/23-1)**2)))
                elif z>0:
                    c = tint((31,32,18),light*(.81+.19*cos(z*5)))
                else:
                    c = tint((51,51,23),light)
                row.append(((a,earth(a,b),b),(a*.65,b*.65),c))
            rows.append(row)
        grid(mat,rows)
    # Narrow broken edge of the dirt strip and taller grass on the rear bank.
    for i in range(4900):
        a = r(-4.25,4.1)
        z = r(.34,.82) if i<2600 else r(-1.72,-.4)
        h = r(.014,.069) * (2 if z<-.76 else 1)
        b = earth(a,z)-.012
        dx = h*r(-.61,.61)
        w = r(.002,.007)
        c = tint((31,32,17) if z>0 else (45,45,20),r(.58,1.46))
        quad("solid",[(a-w,b,z),(a+w,b,z),(a+dx+.0008,b+h,z+.01),
                      (a+dx,b+h,z+.01)],c)
    for i in range(84):
        a = r(-5,5)
        z = r(-3.2,-1.06)
        lump((a,earth(a,z)-.06,z),(r(.29,.85),r(.06,.349),r(.3,.6)),
             tint((49,51,22),r(.57,1.11)))
    for i in range(36):
        a = r(-6,6)
        z = r(1.1,3.35)
        lump((a,earth(a,z)-.18,z),(r(.4,1.1),r(.12,.3),.57),(28,29,17))


def tree():
    def bole(p,n,s):
        light = .84 + .18*sin(p.y*4+p.x*3)+.23*max(p.x,0)
        return tint((61,46,35), s*light)
    tube([(0,-.09,-1,.84),(.036,.41,-.96,.65),(-.033,.98,-.94,.55),
          (.01,1.46,-.92,.57),(.026,1.94,-.95,.52),(-.06,2.61,-1,.49),
          (-.21,3.18,-1,.317),(-.18,3.73,-1.04,.33),(-.48,4.68,-1,.21),
          (-.66,5.28,-1,.095)],bole,sides=44,steps=5,repeat=2)
    # Roots in front of and behind the foot of the trunk.
    for a,length in [(-1.65,1.93),(-1.25,1.51),(-.95,1.23),(-.47,.98),(.15,.711),
                     (.66,1.14),(1.06,1.45),(1.55,1.84),(1.94,1.94)]:
        path = []
        for t,h,w in [(.14,1.24,.29),(.33,.72,.25),(.53,.39,.19),
                      (.69,.23,.18),(.89,.15,.12),(1.16,.067,.027)]:
            a1 = a+.13*sin(7*t+a)
            xx = sin(a1)*length*t
            path.append((xx,floor(xx)+h-.07,-1+.92*cos(a1)*t,w*r(.87,1.11)))
        tube(path,(74,58,43),sides=16,rough=.097)
    for a,b,z,w in [(-1,.05,-.57,.31),(-.67,.12,-.51,.27),(-.89,.048,-.31,.22),
                     (.06,.095,-.18,.213),(.44,.082,-.12,.16),(.85,.16,-.25,.29),
                     (1.09,.24,-.72,.32),(1.37,.26,-.79,.32),(1.99,.31,-.88,.35),
                     (-1.53,.34,-1.87,.42)]:
        lump((a,b,z),(w,w*.71,w*.91),(68,65,30),rough=.17,count=15)
    limbs = [
        [(-.13,1.94,-1,.28),(-.63,2.7,-1.12,.18),(-.91,3.21,-1.22,.12),
         (-1.19,3.67,-1,.084),(-1.81,4.34,-1.16,.04)],
        [(-.89,3.13,-1.2,.081),(-.69,3.54,-1.3,.073),(-.56,4.26,-1.5,.04)],
        [(.04,2.43,-.95,.39),(.46,3.18,-1.25,.26),(.68,3.78,-1.1,.25),
         (1.03,4.51,-1.18,.16),(1.71,5.03,-1,.07)],
        [(.14,2.26,-.93,.26),(.59,2.99,-.86,.19),(.97,3.53,-.83,.144),
         (1.39,3.68,-.8,.104),(2.05,4.11,-1.13,.053)],
        [(-.18,3.14,-.87,.21),(-.5,3.82,-.78,.176),(-1.35,4.27,-.93,.109),
         (-2,4.42,-1.17,.052)],
        [(.12,1.08,-.95,.32),(.62,1.43,-.85,.232),(.76,1.84,-.8,.158),
         (.91,2.077,-.53,.109),(1.066,2.258,-.21,.101),(1.53,2.26,-.08,.088),
         (2.35,2.39,-.04,.075),(2.59,2.46,-.09,.031)],
        [(-.16,.94,-.75,.225),(-.42,1.17,-.55,.173),(-.64,1.34,-.28,.134),
         (-1.21,1.328,-.066,.103),(-1.71,1.363,-.04,.108),
         (-2.14,1.49,-.01,.084),(-2.42,1.556,-.02,.058)],
        [(1.32,2.26,-.046,.064),(1.51,2.10,.03,.045),(1.77,2.12,.04,.031),
         (1.99,2.12,.075,.016),(2.12,2.073,.11,.002)],
        [(1.55,2.11,.037,.029),(1.76,2.04,.076,.017),(1.826,2,.089,.002)]]
    for i,path in enumerate(limbs):
        tube(path,(49,37,28) if i<5 else (39,29,23),sides=18)
    # Cut branch ends and the worn pale scar next to the plaque.
    for a,b,z,w in [(-.49,1.79,-.41,.104),(-.22,1.749,-.25,.082),
                     (-.18,1.897,-.315,.056),(.61,1.49,-.61,.111),(-.54,2.85,-.92,.12)]:
        tube([(a*.58,b-.19,-.85,w*1.29),(a,b,z-.02,w),(a,b+.02,z+.036,w*.81)])
        lump((a,b+.027,z+.042),(w*.76,w*.79,.021),(94,74,52),"timber")
    rows = []
    for b,mid,w in [(.91,.24,.01),(1.04,.19,.08),(1.02,.28,.107),(1.19,.21,.164),
                    (1.36,.234,.113),(1.49,.16,.09),(1.63,.147,.03),(1.65,.143,.008)]:
        row = []
        for j in range(7):
            a = mid+w*(j/3-1)
            row.append(((a,b+.012*sin(19*a+4*b),-.296-1.13*a*a),
                       (a,b),tint((81,61,43),.81+.16*sin(j*.51))))
        rows.append(row)
    grid("bark",rows)
    quad("plaque",[(-.251,1.421,-.21),(-.073,1.414,-.169),
                   (-.081,.813,-.169),(-.251,.825,-.206)],white)
    # Irregular crown, sparse lower lobes and two fork openings.
    clusters = [(-2.04,3.76,.63),(-1.47,3.94,.53),(-1.91,4.64,.84),
                (-1.26,4.716,.81),(-.74,4.21,.52),(-.06,4.39,.92),
                (.66,4.67,.89),(1.12,4.46,.71),(1.86,4.65,.844),
                (1.68,3.69,.661),(2.27,3.86,.74),(1.35,3.48,.46),
                (-1.41,5.39,1.24),(.22,5.71,1.54),(1.91,5.21,.84)]
    for a,b,w in clusters:
        tube([(a*.45,4.29,-1,.09),(a*.85,b+.24,-1,.059),(a,b-.16,-1,.012)])
        for i in range(48):
            ang, rad = r(0,tau),w*r(.13,1)
            center = V((a+rad*cos(ang), b+rad*.83*sin(ang), r(-1.72,-.42)))
            size = r(.257,.466)
            tone = .88+.38*cos(ang*2+a*4)+.21*cos(center.x*9+center.y*5)
            c = tint((32,35,19),tone*r(.62,1.61))
            if i%5==0:
                c = tint((69,76,40),r(.68,1.3))
            if center.z<-.74 or (abs(center.x)<1.55 and i%5):
                c = tint((17,17,14),r(.65,1.35))
            h = V((cos(ang),sin(ang),r(-.4,.4)))*size
            v = V((-sin(ang),cos(ang),r(-.42,.42)))*size
            quad('leaf',[center-h+v,center-h-v,center+h-v,center+h+v],c)


def decks():
    lower = [0,.184,.406,.629,.865,1.086,1.312,1.549,1.78,1.97]
    upper = [0,.202,.385,.572,.792,1.021,1.245,1.48,1.68,1.891,2.02]
    for high,marks in enumerate((lower,upper)):
        for i,(left,right) in enumerate(zip(marks,marks[1:])):
            a = (.45 if high else -2.45)+(left+right)*.5
            w = (right-left)*r(.384,.469)
            if high:
                b,slope = 2.28+.24*(a-.45)/2.02,.119
            else:
                slope = -.13/.985 if a<-1.465 else -.04/.985
                b = 1.52+slope*(a+1.465)
            slope += r(-.092,.092)
            b += r(-.011,.011)
            skew = r(-.104,.104)
            if (high and i==0) or (not high and i==8):
                skew = -.216 if high else .204
            back,front = r(-.731,-.611),r(.303,.548)
            if high and i==9:
                back,front = -.28,.27
            tilt = r(-.044,.037)
            def board(x,z,dy=0):
                return (a+x+skew*z,b+(x+skew*z)*slope+tilt*z+dy,z)
            if i==0 and not high:
                front,back,skew = .139,-.818,.012
            top = [board(-w,back),board(w,back+.01),board(w,front),board(-w,front-.012)]
            bottom = [(xx,yy-.044,zz) for xx,yy,zz in top]
            quad("timber",top,tint((118,94,59) if high else (121,99,73),r(.83,1.11)))
            quad("timber",bottom,(34,27,21))
            for j in range(4):
                k = (j+1)%4
                quad("timber",[top[j],top[k],bottom[k],bottom[j]],(52,39,27),(1,.15))
            for pos in (-.105,.137):
                lump(board(r(-.027,.027),pos,.004),(.015,.0045,.015),(47,35,23),"solid",0,7,3)


def dummy(a,b):
    # A turned tapered cylinder, a flared lip, two tiers of dowels and a socket.
    def ring(levels,zaxis=False):
        rows = []
        for t,rad,c in levels:
            row = []
            for i in range(37):
                ang = i*tau/36
                dx,dz = sin(ang)*rad,cos(ang)*rad
                p = (a+dx,b+.197+dz,t) if zaxis else (a+dx,b+t,dz)
                row.append((p,(i/18,t),tint((70,52,39),c*(.74+.25*sin(ang-.25)))))
            rows.append(row)
        grid("timber",rows)
    ring([(-.531,0,.39),(-.53,.272,.42),(-.503,.29,.78),(-.41,.272,1),
          (.29,.319,1.05),(.434,.348,1.18),(.456,.36,1.54),(.51,.36,1.11),
          (.524,.328,1.78),(.521,.281,.89),(.51,0,.44)])
    ring([(.25,.157,1.12),(.34,.138,1.55),(.368,.116,1.3),(.369,.1,.72),
          (.34,.089,.4),(.331,0,.235)],True)
    for i,ang in enumerate((-.12,pi-.12,.754,pi+.754)):
        yy = b+(.078 if i<2 else -.211)
        tube([(a+cos(ang)*k,yy+(-.04 if i<2 else .13)*k,sin(ang)*k,w)
              for k,w in ((.22,.043),(.79,.042),(.793,.001))],
             (65,48,35),"timber",12,0,1)
    tube([(a,b+.465,0,.106),(a,b+.572,0,.079),(a,b+.592,0,.042),
          (a,9,0,.033)],(64,47,31),"bark",10,.043,1)


def sides():
    for sign in (-1,1):
        def rim(p,n,s):
            return tint((33,25,22), .45+.28*s+.86*max(0,-sign*n.x)**6)
        for i,(a,z,w,lean) in enumerate([(4.29,-.37,.569,.038),(5.39,.44,.55,-.12),
                         (6.4,.89,.77,.05),(7.55,1.22,.64,-.11),(8.65,-.72,.89,.16),
                         (9.72,.15,.63,.087),(10.42,1,.94,-.17)]):
            if sign==-1 and i==0:
                a = 4.293
            a *= sign
            path = [(a+sign*(lean*h+.069*sin(h*2+i)),h,z+.061*sin(h),
                     w*(1+.51*exp(-h*2)+.06*sin(h*4))) for h in (-.22,.37,.68,1.2,1.6,2.8,4.1,6,8,11)]
            tube(path,rim,sides=24,rough=.036,repeat=2)
            for j in range(4):
                ang = r(-1.4,1.4)
                tube([(a,r(.7,1.31),z,.29),(a+sin(ang)*.53,.43,z+.34,.222),
                      (a+sin(ang)*.85,.14,z+.97,.078)],rim)
            lump((a,.18,z+.39),(.76,.42,.72),(51,49,24))
        for i in range(2 if sign<0 else 1):
            aa = sign*(3.899 if sign<0 else 3.76)
            h = .979+i*.236
            lump((aa,h,.035),(.318,.115,.243),(67,48,37),"bark",.051)
        for i in range(2 if sign<0 else 0):
            a = sign*(4.29+i*.32)
            z = .89+.16*i
            tube([(a,.06,z,.034),(a-.04,.79,z,.021),(a+.09,1.56,z,.011)],(38,41,16))
            for j in range(6):
                lump((a+r(-.18,.18),.58+j*.17,z),(.28,.052,.197),(44,52,21))
        for a,b,z,size in [(4.23,.38,1.11,.389),(4.12,.82,1.04,.217),(4.997,.591,1.493,.37)]:
            if sign<0:
                a += .54
            center = V((a*sign,b,z))
            for j in range(19):
                ang = j*tau/19
                u = V((sin(ang),cos(ang),r(-.26,.23)))*size
                v = V((cos(ang),-sin(ang),0))*size*.116
                c = tint((126,70,117),r(.83,1.13))
                rows = []
                for rad,w in ((.1,.1),(.48,.93),(.84,.77),(r(.94,1.09),.06)):
                    rows.append([(center+u*rad+v*w*k,(k,rad),tint(c,.41+.48*rad-.18*abs(k)))
                                 for k in (-1,0,1)])
                grid("solid",rows)
            lump(center+V((0,0,.066)),(size*.29,size*.29,size*.22),(115,78,32),"moss",.04)


def details():
    for a,b,z,s in [(-1.61,.078,-.576,.065),(-.56,.264,-.16,.078),
                    (-3.88,.42,.32,.072),(3.54,.29,.02,.082)]:
        tube([(a,b,z,.021),(a+.014,b+s,z,.016)],(87,67,45),"timber")
        lump((a,b+s,z),(s,s*.615,s),(92,65,41),"bark")
    for i,(a,b,z) in enumerate([(-1.335,.537,-1.66),(-1.18,.49,-1.68),(-.925,.54,-1.11),
                             (.019,.192,-.021),(.96,.381,-.52),(1.137,.361,-.491),
                             (1.31,.436,-.57),(1.925,.51,-.79),(2.08,.502,-.71),
                             (2.38,.191,-.542),(.54,1.58,-.494),(-.681,2.648,-.95)]):
        sign = -1 if a>0 else 1
        bent = i==5
        lump((a,b+.068,z),(.061,.084,.052),(129,24,67) if bent else (48,32,31),"solid",.04)
        lump((a,b+.062,z+.039),(.034,.059,.018),(132,115,92),"solid",.05)
        h = b+(.044 if bent else .132)
        lump((a+.023*sign,h,z+.047),(.047,.047,.044),(151,123,69),"solid",.03)
        lump((a+.061*sign,h-.011,z+.078),(.031,.017,.026),(183,47,33),"solid",.02)
        lump((a+.033*sign,h+.009,z+.088),(.009,.009,.009),(17,14,13),"solid",0,6,3)


def coast():
    quad("sky",[(-60,36,-70),(60,36,-70),(60,-24,-70),(-60,-24,-70)],white)
    rows = []
    for j in range(100):
        z = -2-66*(j/99)**2
        row = []
        for i in range(121):
            a = (i-60)*(.115-z*.017)
            light = min(1,exp(-((a-.42)/(.7-z*.106))**2)*.57+min(.85,-z*.011))
            c = (23+190*light,40+166*light,40+107*light)
            row.append(((a,-.19,z),(a*.18,z*.15),c))
        rows.append(row)
    grid("water",rows)
    # Warm stratified cliffs and detached stack, foot to crest.
    for sign in (-1,1):
        for i in range(12):
            z = r(-10.8,-7.4)
            a = sign*((5.17 if sign < 0 else 4.81) + 1.38*i)
            w = r(1.28,2.38) if i else 1.77
            height = r(8.1,18)
            def cliff(p,n,s):
                edge = .74*max(0,-sign*n.x)**3
                return tint((67,52,32),.58+s*.31+edge+.14*sin(p.y*3+p.x))
            path = [(a+sign*(k+r(-.17,.17)),h*height,z+r(-.36,.36),w*scale)
                    for k,h,scale in [(0,-.1,1.13),(0,.04,1.13),(.28,.17,1),
                                      (.41,.25,1.07),(.64,.29,.99),(.88,.43,1.04),
                                      (1.05,.58,.95),(1.68,.67,1.21),(1.56,.92,.82),(2,1,.23)]]
            tube(path,cliff,"stone",11,.057,2,2)
            # Partly embedded buttresses break the faces into sloping planes.
            for j in range(4):
                px = a+sign*r(-.12,1.6)
                ht, width, cap = r(.25,9), r(.86,1.67), r(1.83,3.67)
                profile = [(px,-.8,z+.93,width), (px,.39,z+1.12,width),
                           (px+sign*.23,ht+.8,z+1.29,width*.93),
                           (px+sign*.4,ht+.87,z+1.18,width*1.12),
                           (px+sign*.54,ht+cap,z+.86,width*.76),
                           (px+sign*.74,ht+cap+.29,z+.79,.06)]
                tube(profile, (78,61,39), "stone", 9, .129, 1)
    tube([(2.88,-.52,-19,1.1),(2.96,.29,-19,.76),(3.17,.49,-19,.46),
          (3.21,1.53,-19,.42),(3.28,1.72,-19,.34),(3.39,1.84,-19,.17)],
         (166,138,82),"stone",12,.099,2)
    for i in range(5):
        lump((-4.43-i*.74,-.176,-23),(1.18,r(.73,1.62),1.27),(151,111,58),"stone")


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
    # Isolated leaf sprays between the lower right canopy and upper limb.
    for i in range(53):
        a,b,z = r(.96,2.28),r(3.13,3.67),r(-1.4,-.74)
        w = r(.178,.392)
        c = tint((28,31,17),r(.59,1.89))
        quad("leaf",[(a-w,b+w,z),(a+w,b+w,z+.14),(a+w,b-w,z),(a-w,b-w,z-.14)],c)
    # Near-bank clumps and slivers interrupt the track edge.
    for i in range(68):
        a = r(-3.7,3.41)
        z = r(.382,.637)
        lump((a,earth(a,z)-.024,z),(r(.035,.18),r(.014,.048),.089),
             tint((42,39,21),r(.7,1.24)),rough=.108,count=8,rings=4)


textures()
basin()
tree()
decks()
dummy(-2.75,2.77)
dummy(2.72,3.75)
sides()
details()
coast()
accents()
export()
