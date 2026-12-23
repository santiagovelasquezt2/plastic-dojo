"""Staring Forest, Blender 4.3 background build. No external image inputs.

Dimensions are in F1 pixels on the fighting plane. X right, Y down, D away
from the camera. cast() locates a surveyed landmark at its estimated depth.
The relief, canopy cutouts, surface grain and distant haze are procedural.
"""
from collections import defaultdict
from math import cos, sin, pi, exp, ceil, tau, radians
from pathlib import Path
import random

import bpy
from mathutils import Vector
import numpy as np
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[2] / "assets/stages/staring_forest"
TEX = OUT / "textures"
TEX.mkdir(parents=True, exist_ok=True)
F = 180 / np.tan(radians(17.5))
METRE = 45 / 1.7
rng = random.Random(722)
rand = rng.uniform
noise_rng = np.random.default_rng(323)
batches = defaultdict(lambda: ([], [], [], []))
WHITE = (255, 255, 255)


def cast(x, y, d):
    return Vector((320+(x-320)*(1+d/F), 180+(y-180)*(1+d/F), d))


def tint(c, k):
    return tuple(max(0, min(255, a*k)) for a in c)


def grid(name, rows):
    """Shared vertices along a run of rings or a tessellated patch."""
    points, colors, tex, tris = batches[name]
    for j, row in enumerate(rows):
        n = len(row)
        for i, (pt, col, uv) in enumerate(row):
            t = len(points)
            points.append(pt)
            colors.append(col)
            tex.append(uv)
            if i and j:
                tris.extend([(t-n-1,t-n,t), (t-n-1,t,t-1)])


def quad(pts, cols, name="grain", uv=((0,0),(1,0),(1,1),(0,1))):
    if isinstance(cols[0], (int,float)):
        cols = [cols]*4
    v = list(zip(pts,cols,uv))
    grid(name, [v[:2],v[3:1:-1]])


def noise(w, h, size=512):
    a = noise_rng.normal(size=(h,w)).astype('f')
    im = Image.fromarray(np.tile(a, (3,3)))
    return np.asarray(im.resize((size,size),Image.Resampling.BICUBIC,box=(w,h,2*w,2*h)))


def save(name, pixels):
    Image.fromarray(np.clip(pixels,0,255).astype('uint8')).convert("RGB").save(TEX / (name+".png"))


def bell(x, y, a, b, w, h):
    return np.exp(-((x-a)/w)**2-((y-b)/h)**2)


def carving(lean):
    """Sculpt the two heads as courses of individual relief blocks.

    The depth field generates both the chisel work and grazing light. Keep
    fine grooves in the baked map, sample the broad forms into the mesh.
    """
    name = "inclined" if lean else "upright"
    ox,oy,depth,scale,angle = ((221.95,241.7,283,.77,-.191) if lean else (347,221,175,1,0))
    def point(u,v,d):
        x = ox + scale*(u*cos(angle)-v*sin(angle))
        y = oy + scale*(u*sin(angle)+v*cos(angle))
        # The inward turn of the temple foreshortens the far jamb.
        if not lean:
            x -= 1.1*max(0,min(1,(u-58)/48))
        return cast(x,y,depth+scale*d)

    y,x = np.mgrid[-146:76:512j,-119:115:512j]
    grit = noise(235,235)
    wear = noise(48,46)
    x = x+.15*wear+.35*noise(9,8)
    y = y+.14*noise(63,63)+.38*noise(11,12)
    def spot(a,b,w,h):
        return bell(x,y,a,b,w,h)
    def ridge(q,w):
        return np.exp(-(q/w)**2)

    # Broad round cheeks flanking the projecting nose and two-part lip.
    relief = 5 - .0016*x*x + 5*spot(0,4,55,38)
    relief += 8*spot(35,6,21,13)+5*spot(-40,9,24,17)
    relief += 3*ridge(abs(x)-19,4)*ridge(y-16,16)
    relief += 12*spot(0,-5,10,30)+16*spot(0,19,13,12)
    relief += 4*spot(11,23,5,5)+4*spot(-11,23,5,5)
    # Nostrils cut into the flared base, pinched bridge, paired philtrum.
    relief += 5*spot(0,20,8,6)-7*spot(0,29,12,2.6)
    relief -= 8*spot(9,25,4,2.1)+8*spot(-9,25,4,2.1)
    relief += 2*ridge(abs(x)-3,2)*ridge(y-32,5)
    lip = y-43+.11*abs(x)-.6*ridge(x,5)
    relief += (8*ridge(lip+4,3)+10*ridge(lip-4,3.5)-4*ridge(lip,1.5))*ridge(x,23)
    relief += 6*spot(0,59,30,10)
    relief -= 3*ridge(abs(x)-25+.28*(y-37),3)*ridge(y-44,22)
    # Brow ledge, paired concentric rings in the split forehead medallion.
    relief += 13*ridge(y+46-.002*(65-abs(x))**2,6)
    relief -= 8*ridge(y+32+.002*x*x,5)*ridge(x,48)
    relief += 6*ridge(y+34+.002*x*x,4)*ridge(abs(x)-29,17)
    disk = np.hypot(x,y+70)
    relief += 4*ridge(disk-13,2)+6*ridge(disk-7.5,3)
    relief += 3*ridge(y+69,9)
    # One closed eyelid, and the deeply incised circular iris of the open eye.
    eye_light = np.zeros_like(x)
    shadow = np.ones_like(x)
    for side in [-1,1]:
        u = side*x-36
        v = y+23+.145*u
        q = np.hypot(u/16,v/10)
        arch = v+7-.018*u*u
        relief -= 15*ridge(q,1.36)
        relief += 14*ridge(q,.78)+3*ridge(q-1.02,.19)
        relief += 5*ridge(arch,2.1)*ridge(u,16)
        shadow *= 1-.78*ridge(arch+4,4)*ridge(u,20)
        eye_light += 60*ridge(arch,1.4)*ridge(u+3,13)
        if side < 0 and not lean:
            line = v+1-.009*u*u
            relief -= 5*ridge(line,1.45)*ridge(u,17)
            shadow *= 1-.98*ridge(line,2.4)*ridge(u,20)
            eye_light += 100*ridge(line-4,2.15)*ridge(u+3,11)
        else:
            iris = np.hypot(u+1,v*1.05)
            relief += 2*ridge(iris-6.6,.9)-3*ridge(iris,3)
            eye_light += (81 if not lean else 45)*ridge(q,.85)
            eye_light += 50*ridge(v-7+.009*u*u,1.3)*ridge(u,16)
            eye_light += 32*ridge(iris-4.6,1.7)+115*bell(u,v,-3,-2,1.4,1.7)
            shadow *= 1-.76*ridge(iris,3.2)
            shadow *= 1-.52*ridge(iris-6.6,1.1)
            shadow *= 1-.67*ridge(v+5-.014*u*u,1.32)*ridge(u,20)
            shadow *= 1-.67*ridge(v-5+.009*u*u,1.26)*ridge(u,20)
    # Arch around the ear, pierced band at its side, lotus-shaped crown courses.
    ear = np.hypot((abs(x)-76+.04*y)/10,(y+9)/31)
    ear_z = 5*ridge(ear-1,.18)+6*ridge(ear-.68,.17)-5*ridge(ear,.6)
    relief = np.where(abs(x)>62,ear_z-9,relief)
    # The jamb alternates carved buds, split leaves and tiny pearl borders.
    ax = abs(x)
    petal = (y+13+1.3*np.sin(y*.104))%18-9
    curl = ax-96+1.35*np.sin(.35*y)
    jewel = np.hypot(curl,petal*.94)
    band = 3*ridge(jewel-3.3,.81)+2.3*ridge(jewel-1.4,1)
    band += 2*ridge(abs(curl)-6+.15*petal**2,.98)*ridge(petal,7)
    band += 3*ridge(petal+6.4+.34*curl,1.1)*ridge(curl,9)
    band += 2*ridge(ax-105,1)+2*ridge(ax-89,1)
    band += ridge(ax-103,1.65)*np.cos(y*1.54)+.42*wear
    band += 1.7*ridge(abs(curl)-5.1,.67)*np.cos(y*1.27)
    band += 2*ridge(np.hypot(curl-3,petal+4)-1.6,.65)
    relief = np.where(ax>87,band-13,relief)
    # Recessed lotus petals separated by raised strings of beads.
    lotus = np.hypot(((x+5)%10-5)/4.3,(y+86)/10)
    beads = np.hypot((x+3)%6-3,y+115)
    crown = 4*ridge(lotus-1,.19)+2.5*ridge(beads-1.95,.84)
    crown += 3*ridge(lotus-.55,.26)+2*ridge((x+3)%7-3,1.6)*ridge(y+129,7)
    crown += 2*ridge(np.hypot(((x+4)%9-4.5)*1.8,y+105)-4,1.25)
    for course in (-119,-111,-100):
        crown += 4*ridge(y-course,1.55)-2*ridge(y-course-2.1,1)
    if not lean:
        arch = np.hypot((x+48)/21,(y+88)/42)
        scroll = np.arctan2((y+88)/42,(x+48)/21)
        frame = 4*ridge(arch-1,.07)+2*ridge(arch-.62,.05)+.46*wear
        frame += (2+2*np.cos(33*scroll))*ridge(arch-.83,.09)
        frame += 2.6*ridge(arch-1.17,.05)*np.sin(48*scroll)
        crown = np.where(x < -48,frame,crown)
        lintel = (x >= -48) & (x < 2)
        crown = np.where(lintel,1.6*ridge((x+2)%4-2,.93)*ridge(y+126,7),crown)
    relief = np.where(y < -85,crown-13,relief)
    ornament = (y < -85) | (ax > 87)
    relief += .21*wear+.055*grit+ornament*(.16*wear+.04*grit)
    relief -= np.maximum(0,noise(92,89)-1.45)*1.33
    # Pools of filtered light under the canopy. The oblique face catches
    # a brighter streak across the bridge and the right side of the nose.
    light = 9+10*spot(0,0,100,132)+eye_light
    light += 113*spot(37,-8,13,8)+89*spot(29,5,16,8)
    light += 76*spot(3,-44,32,8)+72*spot(5,17,4,11)+36*spot(0,14,14,19)
    light += 94*spot(8,49,8,4)+65*spot(-5,48,8,4)+28*spot(22,60,11,9)
    light += 49*spot(0,-70,15,14)+20*spot(30,-65,21,6)
    light += 38*spot(78,-28,12,40)+26*spot(74,22,13,35)
    light += 53*spot(97,9,12,63)+86*spot(25,-107,25,30)+39*spot(-65,-113,22,34)
    light += 44*spot(-29,-19,27,20)+24*spot(-24,39,6,17)
    if lean:
        light += 68*spot(8,-2,14,32)+20*spot(34,-37,49,47)
        light += 56*spot(19,-83,68,37)+33*spot(10,46,15,9)
        light *= .58+.42/(1+np.exp(-x/19))
        light += 31*spot(-91,-17,11,51)+36*spot(2,14,13,27)
        light *= .65+.35*spot(13,-3,40,70)
    else:
        light += 72*ridge(abs(x)-2.9,1.35)*ridge(y+15,15)
    shadow *= 1-.78*ridge(lip,1.7)*ridge(x,25)
    shadow *= 1-.88*ridge(y-25+.2*(abs(x)-10),2.4)*ridge(abs(x)-9,6)
    shadow *= 1-.66*ridge(ear-.81,.10)*(abs(x)>62)
    dy,dx = np.gradient(relief)
    diffuse = (.48+.8*dx+1.6*dy)/np.sqrt(.32+dx*dx+dy*dy)
    # Bake the wet reflection from two gaps in the canopy. Use normalized
    # half vectors so the sharp lobe peaks at unity even on shallow cuts.
    normal = np.sqrt(.24+dx*dx+dy*dy)
    def reflection(a,b,sharpness):
        return np.clip((np.sqrt(.24)+a*dx+b*dy)/(normal*np.sqrt(1+a*a+b*b)),0,1)**sharpness
    gloss = reflection(.64,1.32,28)
    glint = reflection(-1.27,-.42,42)
    power = light*shadow*np.clip(.59+.43*diffuse+.95*gloss,.11,2.4)
    patina = noise(18,19)
    power *= np.clip(1+.076*wear+.068*grit+.115*patina,.41,1.5)
    # Small bevels catching light from the right-hand opening.
    power += 64*spot(6,17,3.4,10)+57*spot(6,23,5,2)+19*spot(1,12,9,16)
    power += 42*spot(-8,4,6,2)+42*spot(-9,26,2,1.5)+33*spot(6,34,9,2)
    power += 56*ridge(y-36+.19*abs(x),.93)*ridge(x-10,22)
    power += 26*ridge(abs(x)-30+.34*(y-38),3)*ridge(y-45,12)
    power += 35*ridge(ear-1.05,.07)*ridge(y+22,27)*(x>60)
    power += 29*ridge(disk-11,1.4)*spot(-8,-76,10,8)
    if lean:
        power += 28*spot(4,-2,5,32)+34*spot(20,-4,16,17)+24*spot(19,-12,19,38)
        power *= 1-.43*spot(-36,-23,24,22)-.16*spot(15,-5,21,21)
    else:
        power += 18*spot(-68,-109,8,26)+30*spot(26,-102,15,19)
        power += 26*spot(-35,-30,14,6)+17*spot(16,30,5,12)+9*spot(49,15,15,13)
        power += 54*spot(6,-22,1.3,15)+23*spot(2,49,7,3)
        power += 20*spot(35,-26,10,12)+16*spot(6,20,4,7)
    power += (gloss+.83*glint)*shadow*(light*.72+13+ornament*104)
    power *= np.where(ornament,np.clip(.77+.35*diffuse,.19,1.4),1.)
    # Narrow catchlights fall across the lip and the flared tip of the nose.
    power += 52*spot(-10,23,3,1.4)+33*spot(10,27,4,2)
    power *= 1-.38*spot(-7,26,8,4)
    power += 31*spot(-4,31,9,1.5)+23*spot(7,26,7,1.4)
    power += 36*spot(3,2,14,2)+32*spot(4,29,10,2)
    power += 41*ridge(y-49+.16*abs(x),.82)*ridge(x-7,11)
    power += 39*ridge(y+15+.02*(x-37)**2,1)*ridge(x-36,11)
    power += 24*ridge(y+41+.056*abs(x),2)*ridge(x-21,31)
    power += 28*spot(5,-85,55,1)+32*spot(39,-93,29,11)
    if lean:
        power += 34*spot(36,-8,10,22)+22*spot(-34,-22,13,7)
    # Modulate the incoming light separately for the crown and the jamb.
    power *= np.where(y < -85,.67,np.where(ax>87,.64,.91))
    if lean:
        power *= 1-.39*spot(9,9,19,14)-.28*spot(26,-45,49,9)
        power += 47*spot(16,49,15,6)+23*spot(-30,-27,19,6)+18*spot(19,4,8,29)
        # High raking light catches the narrow bridge and the far eyelid.
        power *= 1-.43*spot(12,-7,21,14)-.32*spot(37,-8,11,11)
        power += 67*ridge(x+4,1.6)*ridge(y+14,17)+27*spot(31,-23,12,5)
        power += 22*spot(29,-103,32,18)+12*spot(-41,-46,28,33)
        power *= 1-.42*spot(0,-76,13,10)-.65*spot(4,-46,41,11)
        power *= 1-.31*spot(14,26,19,23)-.35*spot(32,49,29,8)
        power += 57*spot(9,-14,14,15)+37*spot(0,7,6,8)+22*spot(27,4,14,9)
        power += 35*ridge(x-3,1.9)*ridge(y+9,19)
        power += 61*spot(12,38,7,2)+44*spot(23,42,5,2)
    else:
        power *= 1-.23*spot(0,13,13,17)-.21*spot(31,-36,43,19)
        power += 12*spot(74,5,12,53)+23*spot(23,5,16,12)
        power += 103*spot(7,48,5,1.85)+95*spot(-5,48,4,1.8)
        power += 35*spot(-8,21,3,1.4)+21*spot(11,23,2,2)
        power *= 1-.6*spot(-8,25,4,2.6)-.66*spot(9,25,4,2)
        power *= 1-.75*spot(0,46,1.25,13)
        power += 22*ridge((x+3)%7-3,1.5)*spot(30,-85,24,7)
        power *= 1-.57*spot(35,-23,3.1,3.4)-.13*spot(35,-16,15,6)
        open_iris = np.hypot(x-35,(y+23+.145*(x-36))*1.05)
        power += 87*spot(33,-25,1.15,1.4)+31*ridge(open_iris-4.4,.87)*ridge(y+23,6)
        power *= 1-.56*spot(-38,-22,14,6)
        power += 66*ridge(y+20-.16*(x+36)-.009*(x+36)**2,1.25)*ridge(x+32,9)
        power *= 1-.47*spot(33,14,16,9)-.42*spot(12,50,13,7)
        power += 48*spot(27,5,13,5)
        power += 47*ridge(lip+5,1.05)*ridge(x-7,15)
        power *= 1-.78*ridge(lip,1.6)*ridge(x,24)
        power += 51*ridge(x-4.7,1.12)*ridge(y+13,15)
        power += 53*ridge(x+2.7,1.12)*ridge(y+14,16)
        power += 24*spot(74,14,10,39)+12*spot(69,-35,9,25)
        power += 30*ridge(ear-.68,.085)*spot(71,-27,9,18)
        power *= 1-.36*spot(96,-29,14,39)-.24*spot(97,44,13,39)
        # Pick out the bevels of the nose block, the underside of the lip
        # and the two worn ridges that run down to the chin.
        power *= 1-.36*spot(3,4,15,9)-.68*spot(6,24,7,8)-.38*spot(-5,43,10,4)
        power += 92*spot(2,14,1.85,8)+58*spot(-10,18,4,1.7)+49*spot(9,21,2.6,1.7)
        power += 59*spot(1,9,2.3,1.4)+53*spot(15,4,3,1.3)+49*spot(3,19,2.4,3)
        power *= 1-.35*spot(-3,30,13,6)
        power += 33*spot(17,29,1.9,6)+31*spot(26,32,6,1.1)
        power += 17*ridge(ax-26+.36*(y-39),3.6)*ridge(y-41,17)
        power += 34*spot(6,37,7,1.2)+26*spot(3,49,4,1.75)
        # Fine grooves on the underside are nearly lost in the cast shadow.
        power = np.where(lintel & (y < -85),
                         (8+3*wear+19*ridge((x+2)%4-2,1)*ridge(x,25))*ridge(y+130,12),power)
    for course in (-119,-111,-100):
        flutes = ridge(x-26,28)*(x>2) if not lean else ridge(x-29,51)
        power *= 1-.81*ridge(y-course-1.6,1.35)*flutes
        power += 48*ridge(y-course+.3,1.15)*flutes
    if not lean:
        power *= 1-.9*spot(56,-125,19,44)
        power += 47*ridge((x+4)%10-5,1.4)*spot(27,-91,23,7)
    # Keep the specular cores much tighter than the pools of bounced
    # light. Break the reflection where the stone has pitted or oxidised.
    wet = np.clip(.89+.16*wear+.21*patina+.09*grit,.15,1.25)
    if lean:
        power *= 1-.19*spot(11,-14,28,22)-.17*spot(23,-93,52,12)
        power *= 1-.33*spot(4,11,10,15)-.41*spot(-39,-26,14,10)
        power += 33*spot(18,-10,11,6)+18*spot(35,3,16,10)+23*spot(-13,9,4,9)
        gleam = 83*ridge(x+3.4,1.52)*ridge(y+12,18)+54*spot(2,10,2.6,5)
        gleam += 43*spot(30,-14,6,2)+64*spot(-32,-18,4,1.6)
        gleam += 82*spot(15,47,5,1.7)+54*spot(35,-3,6,3)
    else:
        power *= 1-.28*spot(73,2,12,48)-.23*spot(36,-9,16,10)
        power *= 1-.39*spot(-63,-110,23,29)-.19*spot(24,-105,27,20)
        power += 14*spot(96,-2,14,64)+2*spot(-20,21,57,49)
        power += 7*spot(73,11,18,45)+11*spot(39,-121,14,28)
        power += 35*ridge((x+1)%12-6,1.5)*spot(23,-130,19,6)
        power += 9*spot(-66,-106,21,31)+16*spot(2,24,12,6)
        power += 23*spot(11,17,5,9)+17*spot(20,13,7,11)+10*spot(26,9,17,12)
        power *= 1-.32*spot(0,3,18,5)-.24*spot(-9,18,7,6)
        power *= 1-.34*spot(-22,42,10,19)-.17*spot(3,46,14,4)
        power *= 1-.11*spot(2,14,4,8)
        power *= 1-.76*ridge(ax-9,3.5)*ridge(y-25,1.6)
        gleam = 56*spot(3,17,1.3,4.1)+31*spot(2,10,1.9,1.5)+26*spot(-10,21,2.4,1.4)
        gleam += 154*spot(8,49,2.4,1.45)+118*spot(-6,50,3,1.35)+73*spot(10,38,5,1.1)
        gleam += 47*spot(32,4,9,2.6)+87*spot(36,-12,7,1.9)+76*spot(36,-23,1.3,1.5)
        gleam += 66*spot(14,-46,9,2)+63*spot(-28,-18,4,1.45)
        gleam += 59*ridge(x-4.6,1.16)*ridge(y+16,12)+45*spot(32,-94,3.3,5)
        gleam += 70*ridge(open_iris-5.2,.95)*spot(33,-26,5,4)
        gleam += 22*ridge(y+7+.018*(x-35)**2,1.35)*ridge(x-35,11)
        power *= 1-.21*spot(19,-118,24,3)-.16*spot(25,-102,22,4)
        power += 23*spot(19,-108,17,2)+19*spot(15,-92,12,8)
    power += wet*gleam
    # A wide sky reflection follows the raised edges around each recess.
    power += ornament*(10+11*gloss+7*glint)
    if lean:
        power *= 1-.37*spot(29,-8,12,8)-.38*spot(11,45,23,7)
        power *= 1-.18*spot(11,-26,19,11)
        power += 14*spot(-26,0,22,15)+13*spot(5,-50,24,20)
        power += 45*spot(-1,13,6,4)+35*spot(-1,-12,1.8,13)
        power += 43*spot(4,34,6,2)+33*spot(21,36,5,2)
    else:
        # Deep shadow cast by the projecting crown, broken by two narrow
        # patches of light. Let the eyelid catch more sky than the brow.
        power *= 1-.71*spot(25,-78,42,15)-.41*spot(15,-46,15,6)
        power += 49*spot(21,-64,6,4)+41*spot(40,-65,6,3)
        power += 18*spot(33,-48,13,3)+16*spot(28,-35,28,8)
        power *= 1-.38*spot(39,-12,15,6)-.29*spot(30,2,16,4)
        power += 31*spot(35,-20,10,3)+29*spot(27,-5,9,4)
        power += 35*spot(31,9,16,6)+16*spot(20,17,4,19)
        power += 30*ridge(y+13+.012*(x-36)**2,1.1)*ridge(x-38,13)
        power += 21*spot(4,21,4,3)+23*spot(-9,27,6,2)
        power *= 1-.46*spot(1,48,13,4)-.32*spot(-24,41,11,15)
        power += 31*spot(4,38,8,2)+47*spot(-6,51,6,2)+33*spot(8,47,5,2)
        power += 21*spot(27,47,6,13)+19*spot(-12,54,6,7)
        # Split the dark inner arch from the gilded outer moulding.
        power *= 1-.52*ridge(ear-.88,.13)*(x>62)
        power += 24*ridge(ear-1.08,.09)*spot(72,-20,14,24)
        power *= 1-.31*spot(95,6,13,74)
        power += 9*spot(97,3,11,56)+14*spot(41,-28,17,16)+11*spot(-17,7,21,5)
        power *= 1-.23*spot(3,13,11,7)
        power += 25*spot(4,16,1.4,6)+26*spot(-8,8,3,1.5)
        power += 32*ridge(arch-.86,.055)*spot(-62,-112,15,28)
        power *= 1-.27*spot(-61,-114,21,30)-.26*spot(31,-119,27,29)
    # Limit tiny glints, then filter in texture space before mipmapping.
    # Restore contrast at the width of an engraved groove, leaving the
    # sub-pixel pits soft. Keep this local to the ornamental bands.
    def smooth_band(values, stride):
        for axis in (0,1):
            pad = 2*stride
            padded = np.pad(values,[(pad,pad) if i==axis else (0,0) for i in (0,1)],mode='edge')
            index = np.arange(values.shape[axis])
            values = sum(k*np.take(padded,index+stride*i,axis=axis)
                         for i,k in enumerate((1,4,6,4,1)))/16
        return values

    filtered = smooth_band(np.minimum(power,180),1)
    grooves = filtered-smooth_band(filtered,3)
    power = np.where(ornament,.21*power+.79*filtered+.65*grooves,power)
    # Deepen the scrolls and catch the opposite edge with a continuous rim.
    jamb = (ax>87) & (y>-85)
    power *= 1-jamb*(.61*ridge(jewel,2.1)+.49*ridge(ax-88,1.05))
    power += jamb*(29*ridge(jewel-4,.9)*ridge(petal+2,4)+24*ridge(ax-104,.85))
    if not lean:
        power += 49*ridge(lotus-.72,.19)*spot(29,-90,24,8)
        power += 37*ridge(beads-1.9,.72)*spot(26,-115,22,5)
        for course in (-119,-111,-100):
            power += 40*ridge(y-course+.6,.94)*ridge(x-27,26)*(x>2)
        power += 34*ridge(arch-1,.034)*spot(-65,-108,16,32)
        power *= 1-.48*ridge(arch-.68,.048)*spot(-60,-104,16,31)
    else:
        power *= 1-.29*spot(2,12,7,6)-.21*spot(15,38,26,10)
        power += 39*spot(2,16,8,1.5)+38*spot(31,-16,6,2)
        power += 28*ridge(x+5,1.4)*ridge(y+9,13)
        power += 14*spot(-38,17,32,24)+16*spot(18,-5,6,6)
    for joint in (-85,-50,0,35):
        line = y-joint-1.5-1.23*np.sin(.055*x)*cos(joint*.08)
        if joint==35:
            line -= 3.45*ridge(x,17)
        power += wet*ridge(line,.73)*np.maximum(0,1.1+wear)*(6+.23*power)
    # Edge reflections on the polished chisel cuts, interrupted by wear.
    if lean:
        power *= 1-.33*spot(9,13,8,8)-.29*spot(21,-16,20,9)
        power += wet*(53*spot(4,-11,1.5,14)+49*spot(-5,-13,1.1,17))
        power += wet*(48*spot(1,15,7,1.4)+61*spot(14,33,5,1.6)+45*spot(20,45,6,1.3))
        power += 39*ridge(x+85,1.1)*ridge(y-5,34)+14*spot(-82,-19,12,64)
        power *= 1-.34*spot(1,43,21,6)
    else:
        power *= 1-.18*spot(39,-17,15,11)-.35*spot(-29,-27,19,6)
        power += 15*spot(36,-32,11,4)+9*spot(19,-45,11,4)
        power += 44*ridge(ear-.62,.08)*spot(73,-25,10,17)+8*spot(76,-19,11,27)
        power += 14*spot(76,25,11,21)
        power += wet*(64*spot(34,-24,1.3,1.4)+47*spot(33,-5,6,2))
        power += wet*(76*spot(4,17,1.5,4)+40*spot(-11,21,3,1.3)+34*spot(12,21,2.3,1))
        power += wet*(51*spot(-5,50,3,1.1)+54*spot(7,48,3,1.25))
        power += wet*(55*spot(26,37,4,1.3)+34*spot(-23,37,3,1.2))
        power += wet*ridge(abs(curl)-5,.85)*ridge(petal,7)*ridge(y,61)*25
        power += wet*ridge((x+2)%7-3,1.1)*spot(30,-95,27,13)*28
        power *= 1-.13*spot(-29,9,26,23)-.11*spot(8,34,18,12)
    # A chipped upper bevel borders the deep contact shadow between courses.
    # Recover the shoulder of each specular lobe at the carving scale.
    power += np.where(ornament,.10,.25)*(power-smooth_band(power,4))
    for joint in (-85,-50,0,35):
        seam = y-joint-1.23*np.sin(.055*x)*cos(joint*.08)
        if joint == 35:
            seam -= 3.45*ridge(x,17)
        power *= 1-(.34+.09*np.tanh(wear))*ridge(seam,1.35)
        power += wet*ridge(seam-1.75,.64)*(.16*power+8)
    if lean:
        # A narrow stripe of skylight across the inclined brow and lotus tier.
        power += 6*spot(25,-92,29,8)+26*spot(46,-50,22,3)
        power += 33*spot(4,13,6,3)+15*ridge(x+4,1.45)*ridge(y+13,22)
        power *= 1-.58*spot(-6,-63,34,24)-.20*spot(21,-99,37,10)
        power += 28*spot(8,-72,24,21)+23*spot(9,-47,20,3)
        power += 45*spot(10,-18,8,11)+16*spot(6,-91,14,7)
        power *= 1-.34*spot(32,3,12,15)-.32*spot(0,6,8,5)
        power += 47*spot(14,-41,16,2.4)+23*spot(36,-52,7,3)
        power += 39*spot(-31,-22,5,1.9)+48*spot(14,48,5,1.7)
        power += 16*spot(-17,-63,9,9)+22*spot(43,-78,11,2)
        power *= 1-.18*spot(32,5,14,18)-.23*spot(0,10,8,7)
        power += 32*spot(3,16,7,3)+16*spot(22,35,13,4)
        power += 10*spot(34,-8,18,18)+28*spot(-31,-18,6,2)
        power += 37*spot(11,48,5,1.8)+27*spot(32,45,4,6)
    else:
        # Recess the upper band and the mortar above the open eye. Paired
        # bevels on the lower cheek catch light from the gap in the trees.
        power *= 1-.52*spot(-21,-64,43,27)-.23*spot(42,-21,23,4)
        power *= 1-.32*spot(34,44,28,13)-.21*spot(6,47,16,4)
        power += 28*spot(30,-44,25,2)+53*spot(38,-18,6,1.35)
        power += 71*spot(35,-24,1.25,1.35)+54*spot(15,6,7,1.8)
        power += 19*spot(-24,10,6,14)+31*spot(-32,46,5,16)
        power *= 1-.14*spot(5,17,14,18)-.20*spot(33,-20,10,8)
        power *= 1-.36*spot(31,7,14,8)-.16*spot(43,-32,12,10)
        # A bright crescent under the lid borders the dark iris.
        power *= 1-.68*ridge(open_iris-5.8,1.14)*spot(35,-23,10,11)
        power *= 1-.59*ridge(y+19+.012*(x-36)**2,1.18)*ridge(x-38,13)
        power += 72*ridge(y+16+.018*(x-36)**2,1.12)*ridge(x-39,13)
        power += 46*spot(33,-23,2,2)+58*spot(38,-22,2.7,1.25)
        power += 56*ridge(open_iris-4.9,.85)*spot(36,-24,8,9)
        power *= 1-.77*spot(35,-23,2.3,2.6)
        power += 31*ridge(y+29+.02*(x-36)**2,1.2)*spot(35,-29,12,8)
        power += 23*spot(26,-47,14,3)+17*spot(22,-10,6,2)
        # Green bounce on the ear and a cool return inside the recess.
        power += 19*spot(75,-22,13,28)+12*spot(64,18,7,34)
        power *= 1-.35*spot(74,0,7,13)
        power += 22*spot(65,-11,2,11)
        power *= 1-.35*spot(-10,22,5,3)-.34*spot(11,21,5,6)
        power += 11*spot(-7,15,4,11)+65*spot(2,16,1.45,5)
        power += 36*spot(4,19,2,6)+24*spot(11,23,4,1.3)
        power *= 1-.35*spot(3,6,4,3)-.23*spot(-5,25,4,3)
        power += 26*spot(28,38,12,3)+35*spot(10,39,12,1.6)
        power += 31*spot(7,47,3,1.55)+36*spot(-6,49,4,1.4)
        power += 28*spot(6,23,6,1.6)+24*spot(-10,23,5,1.3)
        power += 37*spot(12,48,5,2)+25*spot(-5,51,5,1.5)
        power += 18*spot(22,-65,9,5)+35*spot(39,-63,8,1.8)
        power += wet*(37*spot(-12,4,5,1.4)+53*spot(9,34,9,1.3))
        power += wet*ridge(arch-.81,.12)*spot(-66,-117,16,28)*np.maximum(0,44*grit+21*wear)
        power *= 1-.26*spot(-58,-115,14,24)
        power += 22*ridge(arch-1.06,.027)*spot(-66,-107,13,28)
        power += 26*ridge(y+89,1.2)*spot(-67,-88,16,6)
        power += 31*spot(39,-129,3,5)+29*spot(20,-100,14,6)
        power += 9*spot(20,-118,9,19)+6*spot(26,-92,12,13)
        power *= 1-.27*ridge(y+114,1.46)*spot(22,-112,23,5)
        power += 62*ridge((x+3)%8-4,.87)*spot(26,-90,19,7)
        power += 29*ridge((x+4)%8-4,.82)*spot(29,-129,16,4)
        power = np.where(jamb,.81*power+.19*smooth_band(power,4)+1.3,power)
        power *= 1-.54*spot(43,-109,13,18)
        # Preserve the alternating narrow ridges under the crown shadow.
        trim = (y < -85) & ((x < -48) | (x > 2))
        power += trim*.23*(power-smooth_band(power,4))
        power += 32*ridge((x+3)%7-3,1)*spot(-68,-112,9,24)
        power *= 1-.14*spot(21,-110,22,12)
    # Chips break up the broad reflections at the scale of a chisel mark.
    # Let adjoining facets share light, with isolated bright edges where
    # their normals turn towards the opening in the trees.
    facets = smooth_band(grit,1)*2 + .61*wear
    pits = np.maximum(0,facets-.72)
    cuts = np.maximum(0,facets-np.roll(facets,2,axis=0)-.5)
    face = spot(1,17,47,41)+.82*spot(13,-26,48,22)
    power *= 1+face*(.09*facets-.20*pits)
    power += face*(.28*power+17)*cuts*(.47+gloss+glint)
    if not lean:
        power += wet*(56*spot(6,22,4,1.3)+44*spot(-8,20,1.2,2))
        power += wet*(45*spot(3,10,1.4,3)+43*spot(17,30,1.2,4))
        power += 44*spot(10,49,3,1.3)+32*spot(-3,49,3,1.2)
        power *= 1-.19*spot(2,15,6,8)-.12*spot(31,6,12,12)
    if lean:
        # A recessed course crosses the far brow. The crown and upper
        # cheek get the same low, oblique light from the gap in the leaves.
        power *= 1-.35*spot(12,-61,22,28)-.29*spot(-29,-16,15,22)
        power *= 1-.31*spot(8,16,12,5)-.35*spot(-31,33,33,28)
        power += 19*spot(19,-56,24,24)+21*spot(18,-9,16,8)
        power += 38*spot(17,-5,10,3.4)+39*spot(1,14,6,3)
        power += 43*ridge(disk-10,1.4)*spot(-5,-73,13,9)
        power += 63*spot(-33,-21,6,1.2)+57*spot(6,12,5,1.9)
        power += 53*spot(29,-44,7,1.25)+44*spot(7,42,4,1.3)
        power += .37*(power-smooth_band(power,5))
    else:
        power *= 1-.23*spot(4,7,11,9)-.14*spot(25,6,15,8)
        power *= 1-.22*spot(-49,-18,12,40)-.17*spot(75,-5,16,38)
        power += 31*spot(9,23,2,1.2)+32*spot(4,19,1.7,2)
        power += 45*ridge(lip+4.2,.96)*ridge(x-9,12)
        power += 30*ridge(ax-21+.3*(y-39),1.25)*ridge(y-43,10)
        power += 9*spot(24,-119,24,14)+7*spot(-65,-106,19,25)
        # Reflected leaves in the lower lid and the ridge of the cheek.
        power *= 1-.39*spot(30,-30,17,3.6)-.25*spot(36,-17,14,2)
        power += 33*spot(37,-21,11,2.4)+32*spot(29,-12,13,1.8)
        power += 35*spot(31,6,17,5)+21*spot(15,4,7,2)
        power += 15*spot(6,16,4,6)+16*spot(12,23,1.2,3)
        power *= 1-.18*spot(-7,19,4,5)-.21*spot(-1,46,10,4)
        power += 32*spot(7,49,2.6,1.33)+28*spot(4,17,1.3,4)
        power += 37*spot(38,-26,1.5,1.4)+29*spot(34,-23,1.6,2.2)
        power *= 1-.21*spot(1,47,12,4)-.26*spot(92,39,10,26)
    # Filter the last pass of pearl and dentil highlights too.
    gold = smooth_band(np.minimum(power,176),1)
    gold += .32*(gold-smooth_band(gold,4))
    power = np.where(ornament,.76*gold+.24*power,power)
    # Mossy bronze in half-light with desaturated wet highlights.
    rgb = np.stack([power*.925+7,power*.967+5,power*.366+6],-1)
    rgb += spot(94,-18,18,89)[...,None]*[4,-3,1]
    rgb += np.maximum(power-109,0)[...,None]*[.07,.02,.30]
    if lean:
        rgb += spot(-41,4,53,70)[...,None]*[3,5,6]
    else:
        rgb += spot(-64,-111,18,29)[...,None]*[7,2,7]
        rgb += spot(72,7,13,46)[...,None]*[-2,2,7]
        rgb += spot(-39,14,32,56)[...,None]*[3,3,4]
        rgb += spot(-62,16,20,36)[...,None]*[3,4,4]
        rgb += spot(1,15,11,26)[...,None]*[5,1,1]
        rgb -= spot(31,-20,21,24)[...,None]*[1,0,4]
    rgb += (wet*gleam)[...,None]*[.055,.035,.18]
    rgb = np.minimum(rgb, np.array([183,189,122])+.14*rgb)
    rgb[...,2] += .062*power
    if lean:
        # Diffuse sky reflecting in the mist along the far shoulder.
        veil = .76*spot(-98,-72,62,77)+.20*spot(-75,-5,45,52)
        air = np.array([45,42,33])+np.clip(patina,-2,2)[...,None]*[4,4,3]
        rgb += veil[...,None]*(air-rgb)
    save(name,rgb)

    def block(a,b,top,bottom):
        # Independently bevel each course. Gaps reveal the stone core.
        def divisions(x0,x1):
            return [x0,x0+.75,*np.linspace(x0+1.8,x1-1.8,ceil((x1-x0)/(2.28 if lean else 1.80))),x1-.75,x1]
        xs,ys = divisions(a+.22,b-.22),divisions(top+.32,bottom-.32)
        rows = []
        for j,v in enumerate(ys):
            row = []
            for i,u in enumerate(xs):
                s = min(i,len(xs)-1-i,j,len(ys)-1-j)
                chip = max(0.,sin(u*1.54+v*2.5)*cos(v+u*.4)-.44)
                erosion = .55+.35*cos(v*.22+u*.17)+.22*sin(u*.39-v*.14)
                edge = [3.3,.68,0][min(s,2)]+chip*(4 if s<2 else .09)
                yy = v+.008*(abs(u)-20)+.43*sin(u*.1+v*.015)
                yy += 3.45*exp(-(u/17)**2)*exp(-((v-35)/7)**2)
                yy += 1.23*sin(.055*u)*cos(v*.08)+chip*.89
                yy += (1 if j==0 else -1 if j==len(ys)-1 else 0)*(.84*erosion-.47)
                xx = u+.021*(v-top)*sin(a*.12)+.28*cos(v*.23)+.48*sin(.09*v+u)+.43*chip
                U,V = (xx+119)/234,min(.999,max(.001,(yy+146)/222))
                z = relief[round(V*511),round(U*511)]
                value = .96-chip*.63 if s==1 else 1
                if s==0:
                    value = (.57 if lean else .71)-.32*erosion
                # Vertex tint cannot exceed white. Lift the painted stone
                # itself at the broken upper arris instead of clipping it.
                if s==1 and (j==1 or i==1):
                    value *= 1+.32*cos(v*.67+u*.58)
                row.append((point(xx,yy,edge-z),tint(WHITE,value),(U,V)))
            rows.append(row)
        grid(name,rows)
        edges = [rows[0],rows[-1],[q[0] for q in rows],[q[-1] for q in rows]]
        for border in edges:
            # Continue the adjacent block colour into the recessed joint.
            far = [(Vector((p.x,p.y,depth+40)),(55,53,50),uv) for p,_,uv in border]
            grid(name,[border,far])

    def backing(l,t,r,b):
        quad([point(u,v,39) for u,v in [(l,t),(r,t),(r,b),(l,b)]],(22,21,13))
    left = -98 if lean else -79
    backing(left,-85,109,76)
    for top,bottom,cuts in [
        (-85,-50,[left,-62,-25,0,28,62,109]),
        (-50,0,[left,-62,0,62,109]),
        (0,35,[left,-62,-18,18,62,109]),
        (35,75,[left,-62,0,62,109])]:
        for a,b in zip(cuts,cuts[1:]):
            block(a,b,top,bottom)
    # Broken upper row. A rectangular gap is visible through the left half.
    if lean:
        block(-98,0,-101,-85)
        block(0,61,-101,-85)
        return
    for a,b,t,h in [(-79,-48,-142,-85),(-48,2,-142,-120),(2,61,-142,-85)]:
        block(a,b,t,h)
        backing(a,t,b,h)
    # Return surfaces of the opening cast shade across the recessed lintel.
    quad([point(u,v,41) for u,v in [(-48,-116),(2,-116),(2,-85),(-48,-85)]],
         [(40,38,30),(44,43,31),(65,68,46),(51,52,40)],
         uv=((0,.82),(.35,.82),(.35,.98),(0,.98)))
    for u,offset in [(-48,5),(2,-14)]:
        quad([point(a,b,d) for a,b,d in [(u,-119,10),(u+offset,-113,39),
             (u+offset,-85,39),(u,-85,10)]],[(13,12,10),(21,20,16),(30,28,18),(16,15,9)])
    quad([point(u,v,z) for u,v,z in [(-48,-120,9),(2,-120,9),(-12,-113,39),(-43,-113,39)]],
         [(16,14,11),(13,12,8),(8,7,6),(10,9,7)])



def grain():
    # Tile the stone grain in U. Reserve the lower half for fibrous bark,
    # with long fissures that wander along the length of a trunk.
    y,x = np.mgrid[0:1:512j,0:1:512j]
    fleck = noise(332,301)
    pores = noise(124,97)
    stone = 128+14*noise(17,16)+17*pores+18*fleck-37*np.maximum(0,pores-1)
    warp = .005*noise(17,7)+.002*noise(52,17)
    line = np.sin(tau*37*(x+warp))
    wood = 126+13*noise(54,19)+14*noise(158,68)+14*fleck
    wood += 19*line-31*np.maximum(0,line-.67)**.5
    wood += 16*np.sin(tau*13*(x+warp*2)+pores*.22)+15*pores
    # Reserve a strip of low-contrast bark for the mist-veiled trees.
    wood = np.where(y>.81,128+.28*(wood-128),wood)
    save("grain", np.where(y<.5,stone,wood))


def tube(path, color, sides=12, depth_scale=1, light_angle=-1.2, bark=False, misty=False, matte=False):
    """Tapered sweep in screen-oriented sections, with a narrow lit edge."""
    rows = []
    for i,(x,y,d,w,k) in enumerate(path):
        a,b = path[max(0,i-1)],path[min(len(path)-1,i+1)]
        length = max(.001,np.hypot(b[0]-a[0],b[1]-a[1]))
        nx,ny = (b[1]-a[1])/length,(a[0]-b[0])/length
        row = []
        for j in range(sides+1):
            theta = tau*j/sides
            radius = w*(1+.027*sin(j*3.1+i))
            if bark:
                radius *= 1+.09*sin(5*theta+i*.72)+.043*sin(theta*7-i)
            c = cos(theta)*radius
            pos = cast(x+c*nx,y+c*ny,d)
            pos.z += sin(theta)*radius*depth_scale
            h = max(0,cos(theta-light_angle))
            col = tint(color,k*(.29+.5*h+.31*h**5))
            if bark:
                col = tint(col,.92+.046*cos(theta*7+.3*i)+.058*sin(theta*4-i))
                if w>7:
                    # Streaks of light through the canopy on uneven bark.
                    col = tint(col,1+.09*sin(i*2.6+theta*3)+.08*cos(i+theta*6))
                    if misty:
                        col = tuple(.55*a+.45*b*k*(.48+.49*h) for a,b in zip(col,color))
                v = (.82+.17*i/(len(path)-1)) if misty else (.51+.29*i/(len(path)-1))
                uv = (j/sides+.021*sin(i*1.3+theta),v)
            else:
                uv = (j/sides,.01+.48*i/(len(path)-1))
            if matte:
                # Broad, low-contrast fibres instead of a polished rim.
                col = tint(color,k*(.87+.08*h+.06*cos(4*theta+i*2)))
            row.append((pos,col,uv))
        rows.append(row)
    grid("grain",rows)


def timber():
    # Shallow sag of the long upper pole. Two hangers pass behind
    # the fighter. The walkable timber spans X 234..372 at the centreline.
    tube([(x,80.6-.000218*(x-319)**2+.56*sin(x*.033),33,4.4+.000013*(x-314)**2,
           .31+.67*exp(-((x-305)/145)**2)) for x in range(-46,699,24)],
         (24,22,21),12,1,-.7,True)
    for x,w in [(269,7.3),(350.5,9.0)]:
        tube([(x+.26*sin(t*8),81+121*t,24,w*(.57+.014*sin(34*t)),.94+.07*t)
              for t in np.linspace(0,1,35)],(19,19,11),12,1,-2.25,True,True,matte=True)
    rows = []
    timber_rng = random.Random(91)
    for x in [234,*range(237,369,3),372]:
        h = 12.7+.94*sin(x*.087)+3*exp(-((x-364)/11)**2)+timber_rng.uniform(-.96,.96)
        k = .52 if x in (234,372) else 1
        row = []
        for j,(d,y,c) in enumerate([(19,197.8,(22,19,14)),(0,201,(20,15,11)),
                (-16,201,(17,13,11)),(-18,202,(15,12,10)),(-18,204,(13,10,8)),
                (-18,200.5+h,(11,9,7)),(-16,201.5+h,(7,5,5)),(19,201+h,(6,4,3)),
                (19,197.8,(10,8,6))]):
            if j>=3:
                y += 1.06*sin(.21*x+j*.5)+.49*cos(.39*x)+.42*sin(x*1.7+j)
            # Ragged split ends stop at the surveyed top corners.
            cut = [2,0,2,0,1,2,1,1,2][j] if x in (234,372) else 0
            if x>=363 and j in (5,6,7):
                cut += (x-362)*.41
            if j>=3:
                c = tint((c[0],c[1]*1.26,c[2]),.85+.52*abs(x-293)/79)
            light = (1.02 if j<3 else 1.06)*k*timber_rng.uniform(.71,1.18)
            # Keep the front and back sections in order around the chipped end.
            u = x+cut*(1 if x==234 else -1)
            if d<0:
                u += (u-320)*d/F
            row.append(((u,y,d),tint(c,light),(j*.083,.51+.47*(x-234)/138)))
        rows.append(row)
    grid("grain",rows)
    for i in (0,-1):
        cap = rows[i]
        quad([cap[j][0] for j in (0,2,5,7)],(12,10,7))
    # Split fibres on the front of the plank.
    for x,y,length in [(236,206,39),(305,208,32),(365,212,-41),(369,205,-28)]:
        tube([(x+length*t,y+sin(7*t+x),-20,.85-.65*t,1)
              for t in (0,.23,.5,.75,1)],(11,10,7),7)


def stairs():
    # Rear joints, front joints and forward edges of the fan of stone ribs.
    rear = [185,208,238,288,334,384,422,448]
    front = [149,177,229,247,319,409,477,495]
    top = [279,281,282,282,284,285,278,274]
    bottom = [291,294,304,311,317,320,312,297]
    def place(i,t):
        return (rear[i]+(front[i]-rear[i])*t,top[i]+(bottom[i]-top[i])*t,76-t*39)
    def stone(i):
        return tint((51,59,52),[.44,.5,.56,.65,.89,.99,.86,.61][i])
    for i in range(len(rear)-1):
        for step in range(3):
            rows = []
            for v,dy,k in [(0,0,.29),(.43,-1,.61),(.74,-1,1.03),(.91,-1,1.43),
                            (1,1,.34),(1,5,.17)]:
                t = (step+v)/3
                a,b = place(i,t),place(i+1,t)
                row = []
                for u in (0,.10,.37,.74,.9,1):
                    x,y,d = [l+(r-l)*u for l,r in zip(a,b)]
                    y += dy+1.56*sin(pi*u)+rand(-.52,.52)+.34*cos(13*u+step*4+i)-.9*t
                    if i == 4:
                        y += 1.8*sin(pi*t)*sin(pi*u)
                    c = tint(stone(i),k*rand(.68,1.14)*(.88-.013*step))
                    # Moss mottles the troughs. The exposed lower arris stays wet.
                    algae = .5+.24*sin(x*.23+step)+.26*cos(x*.07-3*t)
                    c = (c[0]*(1.06-.15*algae),c[1],c[2]*(.99-.14*algae))
                    if i == 3:
                        c = tint(c,1.15-.14*t)
                    if i in (3,4,5):
                        bounce = (.58+.42*sin(pi*u))*(1-.85*v)
                        c = tuple(a+b*bounce for a,b in zip(c,(8,8,9)))
                    if v==1:
                        c = (c[0]*.88,c[1],c[2]*1.04)
                    if v==.91:
                        c = tint(c,1.05+.20*cos(17*u+i+step*2))
                        if i==4:
                            c = (c[0]*.95,c[1]*1.02,c[2]*1.12)
                    # The final tier turns down into the moss, away from
                    # the skylight. Catch a warmer glint midway down the left.
                    if i in (4,5):
                        c = tint(c, (.84,1.02,.79)[step])
                    if i==3 and step==1:
                        c = tint(c,1.16)
                    if u==0 or u==1:
                        c = tint(c,.33)
                    row.append((cast(x,y,d),c,(x/92,.06+t*.28+.047*sin(x*.31))))
                rows.append(row)
            grid("grain",rows)
    for i,w in enumerate([3.8,4.1,5.2,6.8,6.8,7.2,6.4,4]):
        rows = []
        for t,dy,k in [(0,-4,1.12),(.05,-5,1),(.46,-6,1),(.72,-6,.93),
                       (.78,-7,1.03),(.82,-6,.23),(.98,5,.15)]:
            x,y,d = place(i,t)
            row = []
            for j,(f,h,factor) in enumerate([(-1,12,.19),(-1,1,.41),(-.84,0,1.32),
                                           (.82,0,.94),(.98,1,.48),(1,13,.11)]):
                c = tint(stone(i),k*factor*rand(.79,1.08)*(.93+.09*sin(14*t+i)))
                if i in (2,3,4,5,6) and j in (2,3):
                    c = tint(c,1.08+.13*cos(8*t+i))
                row.append((cast(x+f*w*(.72+.47*t)+rand(-.71,.71),y+dy+h+rand(-.58,.58),d-2),c,(j*.08,.01+t*.47)))
            rows.append(row)
        grid("grain",rows)


PROFILE = [(140,297),(160,301),(220,317),(264,328),(304,330),(409,330),
           (454,325),(484,317),(515,312)]


def basin():
    # Undergrowth extends beyond the foot line into the dark foreground.
    y,x = np.mgrid[0:1:512j,0:1:512j]
    x,d = x*780-70,y*370-175
    soil = .77+.095*noise(14,11)+.088*noise(48,32)+.15*noise(260,210)
    pools = 1.04*bell(x,d,220,-6,101,49)+1.67*bell(x,d,479,12,57,39)
    pools += .59*bell(x,d,343,9,99,44)
    pools *= 1-.46*bell(x,d,162,-58,86,30)
    shade = 1-.48*bell(x,d,340,38,97,20)-.12*bell(x,d,135,7,28,33)
    soil = (.82*soil+.14)*shade*pools*(.75+.25*bell(x,d,202,4,150,61))
    soil *= 1-.47*bell(x,d,130,-36,66,42)-.22*bell(x,d,268,24,78,26)
    soil += .20*bell(x,d,260,6,41,12)+.48*bell(x,d,149,-9,17,23)+.12*bell(x,d,397,-17,54,26)
    soil += .095*bell(x,d,207,-23,69,29)+.085*bell(x,d,318,8,68,14)
    soil *= 1-.21*bell(x,d,263,19,54,26)-.17*bell(x,d,184,43,54,12)
    soil += .29*bell(x,d,189,33,46,15)+.31*bell(x,d,294,33,34,11)
    save("moss",soil[...,None]*[55,58,23]+[7,7,6])
    rows = []
    for d in [-175,-125,-86,-60,-32,0,18,48,80,132,195]:
        row = []
        for x,y in [(-70,297),*PROFILE,(710,312)]:
            y += max(0,-d-40)*.19+max(0,d-48)*.44
            row.append(((x,y,d),WHITE,((x+70)/780,(d+175)/370)))
        rows.append(row)
    grid("moss",rows)
    for x0,x1,h,color in [(-90,92,209,(39,39,20)),(78,140,273,(73,74,42)),
                          (515,765,241,(24,24,20))]:
        # Moss cap meets the exact raised collision profile, with a ragged
        # lip in front of the play plane and dark vertical cut below it.
        rows = []
        for d,dy,k in [(26,6,.21),(18,1,.45),(10,0,.88),(0,0,1),(-8,0,.82),
                       (-10,1,.68),(-12,4,.14),(-12,35,.09),(-19,146,.07)]:
            row = []
            for i in range(25):
                x = x0+(x1-x0)*i/24
                u = x+rand(-2,2) if abs(d)>12 else x
                v = h+dy+(rand(-1.8,1.8) if abs(d)>12 else 0)
                if x0==515 and d!=0:
                    v += .68*cos(x*.087)+.48*sin(x*.16)
                col = tint(color,k*rand(.49,1.25))
                if dy>2:
                    # Broken vertical facets along the outer faces.
                    facet = .52+.15*cos(1.64*i+d*.14+dy*.095)+rand(-.11,.11)
                    col = tint((11,10,10),facet)
                if d<0:
                    # Keep the front cut plumb beneath the playing edge.
                    u += (x-320)*d/F
                row.append(((u,v,d),col,(x/82,.25+d/135)))
            rows.append(row)
        grid("grain",rows)
        for x,i in [(x0,0),(x1,-1)]:
            grid("grain",[[(row[i][0],(11,9,10),row[i][2]),
                           ((x,416,row[i][0][2]),(6,4,8),row[i][2])] for row in rows[:7]])
    # Chipped stone faces with a narrow skylit arris and a broad dark
    # fracture plane. Each profile runs from the shelf down the riser.
    for x,y,side,profile in [
            (92,209,-1,[(29,-2),(8,0),(-1,3),(-3,8),(-1,15),(-2,22),(0,44),(5,64)]),
            (140,273,-1,[(28,-2),(8,-1),(0,0),(1,6),(-1,15),(1,28)]),
            (515,241,1,[(34,-2),(16,-2),(7,1),(2,7),(-1,16),(1,23),(0,54),(1,73)])]:
        rows = []
        for i,(u,v) in enumerate(profile):
            row = []
            for j,(dx,z,c) in enumerate([(4,-5,(17,15,14)),(0,-14,(62,60,55)),
                    (1.7,-16,(21,20,23)),(7,-18,(13,11,12)),(23,-21,(7,7,7))]):
                f = .77+.23*cos(i*2.7+j)
                if x==92 and i in (2,4,5):
                    f *= 1.71
                if x==515 and i>3:
                    f *= .88
                if i==0 or i==len(profile)-1:
                    f *= .41
                row.append((cast(x+side*(u+dx),y+v,z),tint(c,f),(.12*j,.06*i)))
            rows.append(row)
        grid("grain",rows)
    # Thin irregular wet edges across the two visible shelf tops.
    for x,y,n in [(8,209,74),(90,271,49),(531,241,94)]:
        tube([(x+n*t,y+sin(t*6),-17,.85+.34*cos(t*16),.63+.35*sin(t*14))
              for t in np.linspace(0,1,15)], (64,68,40),7)
    # Interlocking fracture planes step forward from the near cliff faces.
    # The upper ridge lights the moss while the lower shelves fall into shade.
    for x,y,w,h,d,k in [(65,212,7,39,-37,.71),(81,212,10,48,-35,.93),
                         (115,276,14,24,-34,.56),(133,274,8,20,-29,.63),
                         (520,245,6,35,-33,.87),(531,243,13,43,-37,.52),
                         (572,242,27,23,-49,.41)]:
        rows = []
        for i,(v,width,light) in enumerate([(0,.41,1),(.06,.79,.56),(.26,1,.54),
                                           (.44,.84,.38),(.56,.96,.39),(1,.72,.1)]):
            row = []
            for j in range(7):
                u = (j-3)/3
                a = x+w*(width*u+.09*sin(x+2*i+j))
                b = y+h*v+1.3*cos(x+4*j+2*i)
                z = d+12*abs(u)+3*cos(x+i+j)
                glint = max(0,cos(6*u+2*i+x))**6
                c = tint((41,39,35),light*k*(.55+.46*u**4+.39*glint))
                row.append((cast(a,b,z),c,(a/42,.03+v*.36)))
            rows.append(row)
        grid("grain",rows)
    # A low bank of dark moss seats the blossoms above the ledge.
    for x,y,w,h in [(106,269,21,16),(126,270,16,8),(555,239,23,3)]:
        rows = []
        for v in (0,.25,.6,1):
            row = []
            for u in np.linspace(-1,1,13):
                tuft = .82+.12*sin(u*24+x)+.1*cos(43*u)
                p = cast(x+w*u,y-h*tuft*(1-u*u)+v*h,6)
                row.append((p,tint((21,20,14),tuft*(.91-.71*v)),(.3*u,.24*v)))
            rows.append(row)
        grid("grain",rows)
    # Broken end grain under the root at the right end of the fan.
    quad([cast(x,y,d) for x,y,d in [(435,322,23),(449,307,22),(456,316,18),(456,324,16)]],
         [(24,22,19),(40,39,33),(16,14,11),(11,10,9)])
    # Exposed roots across the edge of the steps.
    for path in [[(133,276,6),(145,280,-5),(151,287,-11),(156,290,-16),(158,296,-20),
                  (155,302,-23),(152,304,-30),(155,309,-33),(164,313,-38),(167,318,-42)],
                 [(157,291,-15),(159,295,-16),(164,298,-21),(175,301,-24),(181,305,-25)],
                 [(149,283,9),(159,288,8),(177,289,8),(190,292,7),(209,292,6),(217,295,6),
                  (224,302,5),(231,305,4),(237,308,4),(247,309,5),(257,312,3),(263,312,3)],
                 [(156,287,7),(162,285,6),(175,278,4),(182,276,3),(190,277,2),(197,280,1)],
                 [(194,295,6),(201,298,3),(211,301,2),(222,302,1),(230,306,0),(243,307,0)],
                 [(437,294,10),(445,299,7),(448,302,3),(450,309,1),(453,314,0),(455,323,0)],
                 [(451,309,-5),(446,318,-7),(438,322,-9),(415,323,-10),(408,325,-15),
                  (403,329,-18),(402,332,-23),(399,335,-27),(380,337,-29)],
                 [(412,325,-15),(403,324,-13),(396,322,-13),(387,320,-13),(380,321,-12)],
                 [(402,331,-18),(398,331,-18),(394,334,-21),(389,334,-23)],
                 [(228,305,2),(236,305,1),(239,301,1),(243,300,1),(247,307,0),(261,310,-1)]]:
        width = 1.62 if path[0][0]<300 else 2.08
        if path[0][0]==133:
            width = 2.0
        if len(path)<=6 and path[0][0]!=438:
            width = 1.46
        # Short forks wind between the slats. Vary the girth at each bend.
        smooth = [path[0]]
        for a,b in zip(path,path[1:]):
            smooth.extend(tuple(u+t*(v-u) for u,v in zip(a,b)) for t in (.12,.84))
        smooth.append(path[-1])
        for under in [True,False]:
            tube([(x+.39*sin(i*4),y+under*2+.42*cos(i*2),d+under*2,
                   width*(1-.79*i/(len(smooth)-1))*(1+.31*under+.29*sin(i*1.3)),.88+.33*cos(i))
                  for i,(x,y,d) in enumerate(smooth)], (7,6,4) if under else (41,40,31),
                 8,1,-.61 if path[0][0]<300 else -2.5,True)


def boulder(x,y,d,w,h,col,rim=0):
    rows = []
    fractured = d>270 or d<0
    widths = [.16,.64,.85,1,.92,.83,.16] if fractured else [.04,.41,.74,1,1,.77,.06]
    for i,(v,k) in enumerate(zip([-1,-.92,-.66,-.2,.4,.91,1],widths)):
        row = []
        for j in range(13):
            theta = tau*j/12
            if fractured:
                # Fractured rock with planar shoulders and broken ridgelines.
                shear = .11*sin(3*theta+x)+.065*cos(i*3+theta*5)
                p = cast(x+w*(cos(theta)*k*(1+shear)+v*.13),y+h*(v+shear*.57),d)
            else:
                p = cast(x+w*cos(theta)*k*(1+.06*sin(4*theta+i)),y+v*h,d)
            p.z += sin(theta)*w*k
            if rim:
                # Broken angular shoulders and a cold, narrow sky reflection.
                p.y += h*rand(-.06,.06)
                p.x += w*rand(-.09,.09)
            c = tint(col,rand(.82,1.1)*(.21+.67*max(0,-v)**3*(1-.51*cos(theta))))
            if d==347:
                c = tuple(a+b*exp(-((v+.2)/.29)**2) for a,b in zip(c,(24,25,26)))
                c = tint(c,.83+.32*sin(theta*5+i*1.8))
            if d==309:
                # Haze behind the flowers separates the stems from the cliff.
                c = tuple(.53*a+b*exp(-((p.y-265)/79)**2) for a,b in zip(c,(24,22,20)))
            if rim:
                glint = max(0,cos(theta)*rim)**4*(.6 if i==1 else 1 if i==2 else .28 if i==3 else .06)
                c = tuple(a+b*glint*rand(.66,1.12) for a,b in zip(c,(34,34,34)))
            if d < -80:
                # A fractured, matte face beneath the thin upward-facing edge.
                lip = max(0,-v)**12
                c = tint(col,(.25+.1*max(0,-v)+.69*lip)*(.88+.18*cos(theta*4+i)))
                if i == 1:
                    c = tint(c,1+.34*max(0,-cos(theta*2+x)))
                if i==0:
                    c = tint(c,1.61)
            if d==295:
                # Green airlight along the broken, receding rock edge.
                veil = max(0,-cos(theta))**4*exp(-((v+.57)/.44)**2)
                c = tuple(a+b*veil for a,b in zip(c,(24,30,15)))
            if d==32:
                c = tuple(a+b*exp(-((v+.5)/.51)**2) for a,b in zip(c,(6,8,7)))
            if d in (309,347):
                c = tint(c,.94+.26*sin(theta*3+i*2.5))
                if d==309:
                    c = tuple(a+b*exp(-((v-.14)/.54)**2) for a,b in zip(c,(14,13,10)))
                uv = (p.x/104,.02+.45*i/6)
            else:
                uv = (j/5 if d>270 else j/12,.01+i/14)
            row.append((p,c,uv))
        rows.append(row)
    grid("grain",rows)


def background():
    v,u = np.mgrid[-90:430:512j,-135:775:512j]
    eddies,bank,detail = noise(27,17),noise(7,6),noise(55,61)
    haze = 1+.13*eddies+.08*bank+.071*detail
    color = np.full((512,512,3),[10.,9.,10.])
    for a,b,w,h,col in [(280,36,91,83,[12,13,5]),(232,160,71,69,[71,63,48]),
                        (152,191,50,60,[36,38,21]),(484,214,59,73,[93,108,53]),
                        (317,138,32,53,[34,44,18]),(65,166,60,40,[38,44,44]),
                        (521,182,21,31,[32,35,18]),(618,65,38,32,[57,56,38])]:
        color += bell(u,v,a,b,w,h)[...,None]*col
    for a,b,k in [(223,148,1.16),(237,146,.36),(514,191,.39),(491,206,.42),
                  (239,124,.67),(211,139,.64),(227,130,.72)]:
        color += k*(bell(u,v,a,b,2.9,4.1)+.25*bell(u,v,a,b+5,5,19))[...,None]*[55,53,34]
    color *= (1-.65*bell(u,v,317,117,30,39)-.46*bell(u,v,233,137,21,32))[...,None]
    color *= (1-.47*bell(u,v,526,238,17,27))[...,None]
    color += bell(u,v,505,232,31,33)[...,None]*[6,7,8]
    for x,y in [(223,147),(238,143),(225,131),(212,140)]:
        color += (bell(u,v,x,y,1.65,2.6)+.2*bell(u,v,x,y+2,4,12))[...,None]*[39,37,25]
    color *= (1-.21*bell(u,v,520,180,24,29)-.16*bell(u,v,488,230,14,16))[...,None]
    color += bell(u,v,478,215,12,32)[...,None]*[5,5,4]
    color += bell(u,v,315,69,69,18)[...,None]*[12,13,7]
    color *= (1-.16*bell(u,v,225,140,28,18))[...,None]
    color += bell(u,v,278,28,79,41)[...,None]*[12,13,5]
    # Two sheared layers of rolling mist catch the green light. Use the
    # broad bank to warp the fine wisps so their outlines coil together.
    clearing = bell(u,v,498,209,57,51)
    plume = np.sin(.20*v-.07*u+2.2*eddies+.8*detail)
    curls = np.tanh(1.45*detail+plume+.85*bank)
    haze += clearing*(.071*curls+.044*plume+.036*np.sin(.38*v+.18*u+detail+2*eddies)-.043)
    color += (bell(u,v,521,215,16,32)-.26*clearing)[...,None]*[18,20,12]
    color += (bell(u,v,483,215,17,18)-.9*bell(u,v,518,191,24,14))[...,None]*[14,16,9]
    save("haze",color*haze[...,None])
    quad([cast(x,y,545) for x,y in [(-135,-90),(775,-90),(775,430),(-135,430)]],
         WHITE,"haze")
    for b in [(58,195,347,41,91,(34,32,37),.54),(106,245,309,36,82,(57,56,59),1),
              (581,265,295,54,94,(36,36,33)),(494,294,286,48,49,(50,53,30)),
              (485,307,83,26,41,(66,73,71),1),(501,304,54,27,36,(37,41,27)),
              (168,293,113,32,17,(42,38,26)),(544,334,-86,33,18,(29,29,28),-.85),
              (506,345,-91,22,13,(31,31,30),-.85),(479,350,-97,15,14,(31,31,30),-.85)]:
        boulder(*b)
    # Overlapping scree breaks up the cool mist behind the left trunks.
    for x,y,d,w,h in [(51,151,302,17,43),(61,164,294,17,33),(42,186,270,25,19),
                      (79,180,286,19,28),(115,199,249,14,31),(125,222,243,13,30)]:
        rows = []
        for i in range(12):
            t = i/11
            row = []
            for j in range(9):
                u = (j-4)/4
                v = y+h*(2*t-1+.09*cos(j*7.4+x)+.05*sin(i*2-j*3))
                a = x+w*(u*(.24+.85*sin(pi*t*.77))+.16*sin(i*1.3+j*3))
                p = cast(a,v,d+w*(abs(u)+.23*sin(j*8+i)))
                rough = .86+.38*cos(j*3.7+x)+.32*sin(i*2.3-j*4.5)
                fog = exp(-((v-169+2*sin(a*.11))/10)**2-((a-59)/28)**2)
                c = tint((28+22*fog,27+30*fog,27+26*fog),(.36+.64*rough)*(1-.33*t))
                if x>100:
                    c = tuple(.88*a+b*t for a,b in zip(c,(22,19,14)))
                row.append((p,c,(a/51,.02+.47*t)))
            rows.append(row)
        grid("grain",rows)
    for x,w,d,slant,c in [(9,10,155,-35,(7,6,7)),(78,8,119,-59,(8,7,7)),
                         (162,9.6,119,-7,(55,56,35)),(261,10.6,104,10,(74,75,50)),
                         (461,10,210,-2,(51,51,29)),
                         (592,15,195,76,(21,19,19))]:
        tube([(x-slant*t+2*sin(6*t),294-349*t,d,w*width,k*(.23 if d==104 and t>.64 else 1))
              for t,width,k in [(0,1.93,.53),(.04,1.09,.72),(.11,.98,.81),(.17,.91,.78),
                                (.24,1,.94),(.33,1,1),(.46,.92,1.13),(.56,.94,1.04),
                                (.62,1.05,.64),(.66,1.13,.26),(.7,1.22,.15),(.83,1.34,.19),(1,1.69,.46)]],c,18,1,-2.04 if d==104 else -1.54,True,misty=True)
    # Offset boles twist toward the clearing. The knuckle and two buttress
    # roots interrupt the vertical grain where the trunk meets the mist.
    tube([(511,294,130,16,.46),(511,269,130,11,.52),(510,255,132,9,.57),
          (509,241,132,9,.71),(505,220,133,8.6,1.14),(503,205,132,9.4,1.16),
          (500,193,130,9,1.03),(498,182,129,10,.89),(487,159,129,10,.77),
          (480,145,129,13,.67),(464,94,131,13,.5),(445,7,132,18,.24)],
         (22,25,13),21,1,-1.52,True,misty=True,matte=True)
    for path in [[(477,287,2),(493,269,3),(504,257,6),(508,240,4),(505,221,1)],
                 [(512,268,3),(510,238,2),(506,215,1.5),(503,196,2),(486,164,2)],
                 [(497,209,1),(497,191,4),(498,177,4),(502,155,2)]]:
        tube([(x,y,117,w,.86) for x,y,w in path],(22,24,13),9,1,-1.21,True,True,matte=True)
    for path in [[(88,227,10),(91,201,10),(95,184,10),(101,167,10),(108,157,12),
                  (113,147,10),(127,126,11),(154,66,19),(176,-43,32)],
                 [(105,150,5),(121,153,5),(132,155,4),(140,157,5),(152,156,3),
                  (166,158,4),(173,163,2),(184,165,1),(192,167,.5)],
                 [(110,146,7),(118,155,5),(126,158,4),(132,156,2)],
                 [(91,191,2),(100,171,4),(114,161,3),(121,154,1)],
                 [(481,166,11),(459,122,16),(444,45,23),(431,-30,32)]]:
        tube([(x,y,74,w,1) for x,y,w in path],(8,7,8),11)
    tube([(101,237,45,1.3,.45),(101,219,45,2.3,.86),(102,207,45,1.4,.47),
          (106,193,78,.2,.2)],(106,77,50),8)
    # Moss and a cool rim climbing out of the hollow on the right.
    for x,y,w,h in [(498,290,20,21),(506,278,10,18),(484,294,14,15)]:
        boulder(x,y,32,w,h,(27,33,26),-.98)
    tube([(478,278,20,.4,.3),(486,272,21,2.6,.53),(492,266,21,1.8,1),
          (494,259,21,.45,.39)],(104,109,99),8)
    # Two out-of-focus lights peeping through the right canopy.
    for x,y,d,w,h,shade in [(629,99,36,10,8,(94,94,97)),
                             (614,99,35,7,6,(60,60,64))]:
        rows = []
        for i in range(9):
            row = []
            for j in range(9):
                u,v = (j-4)/4,(i-4)/4
                k = exp(-3*(u*u+v*v))
                c = tuple(10+(a-10)*k for a in shade)
                row.append((cast(x+u*w,y+v*h,d),c,(j*.035,i*.035)))
            rows.append(row)
        grid("grain",rows)


def canopy():
    # Sprays overlap in several planes. Individual oval leaves break the
    # outline of each mass against the illuminated gaps.
    im = Image.new("RGBA",(256,256),(128,128,128,0))
    pen = ImageDraw.Draw(im)
    for _ in range(25):
        a = rand(0,tau)
        s = rand(50,109)
        x,y = 128+s*cos(a),128+s*sin(a)
        pen.line((128,128,x,y),(92,92,92,255),3)
        for j in range(9):
            b = rand(0,tau)
            l = rand(0,18)
            u,v = x+cos(b)*l,y+sin(b)*l
            r = rand(5.5,11.5)
            k = int(rand(95,174))
            pen.polygon([(u+r*(cos(b)*cos(t)-.61*sin(b)*sin(t)),
                          v+r*(sin(b)*cos(t)+.61*cos(b)*sin(t))) for t in np.arange(0,tau,.7)],
                        (k,k,k,255))
        if s>91:
            b = a+.52*sin(a*4)
            pen.polygon([(x,y),(x+7*cos(b)-2*sin(b),y+7*sin(b)+2*cos(b)),
                         (x+23*cos(b),y+23*sin(b))],(170,170,170,255))
    # Clustered inner leaves close most gaps without an opaque oval core.
    leaves = random.Random(625)
    for _ in range(111):
        a = leaves.uniform(0,tau)
        r = leaves.uniform(0,66)
        x,y = 128+r*cos(a),128+r*sin(a)
        k = leaves.randint(80,148)
        pen.polygon([(x+11*cos(t)*cos(a)-5*sin(t)*sin(a),
                      y+11*cos(t)*sin(a)+5*sin(t)*cos(a)) for t in np.arange(0,tau,.7)],
                    (k,k,k,255))
    im.save(TEX/"foliage.png")
    for x,y,w,h,d,c in [
        (0,29,152,97,92,10),(103,13,133,112,90,11),(91,65,57,78,81,10),
        (154,75,73,69,83,11),(199,89,51,56,81,10),(134,22,115,113,52,10),
        (29,26,83,89,42,11),(74,-54,214,150,27,10),(163,46,83,88,31,10),
        (181,114,36,40,32,10),(249,7,43,46,49,26),(297,4,68,64,55,26),
        (390,20,47,58,96,11),(427,66,42,49,89,10),(481,34,98,145,91,11),(469,122,60,59,95,10),
        (510,73,70,92,71,11),(594,145,71,69,54,10),(660,149,60,96,82,11),
        (479,-3,146,73,43,10),(505,80,87,102,38,11),(568,104,62,89,66,10),
        (441,85,48,75,59,10),(474,142,31,53,52,11),(595,-34,124,89,88,12)]:
        for i in range(2 if x in (154,199,178,594,475,390) else 3):
            a = rand(-.5,.5)
            k = rand(.75,1.04)
            ox,oy = rand(-.11,.11)*w,rand(-.1,.1)*h
            pts = [cast(x+ox+w*k*(u*cos(a)-v*sin(a)),y+oy+h*k*(u*sin(a)+v*cos(a)),d+i*3)
                   for u,v in [(-1,-1),(1,-1),(1,1),(-1,1)]]
            if c<15:
                # Olive scattered light on the rear sprays, cool on the front.
                shade = [(5,5,5),(8,8,7),(16,17,12)][i]
                quad(pts,[tint(shade,rand(.84,1.13)*(.56 if i and j<2 else 1))
                          for j in range(4)],"foliage")
            else:
                quad(pts,(c,c+1,14),"foliage")
    # Backlit sprays between the pole and the crown. Small bright gaps
    # between two layers of leaves keep the pale bole in canopy shadow.
    for x,y,w,h,d,c in [
            (249,47,36,26,48,(15,16,10)),(272,54,30,20,44,(17,18,10)),
            (307,41,28,22,43,(20,21,12)),(330,65,24,17,44,(21,22,13)),
            (297,68,10,9,39,(30,32,18)),(262,68,16,11,41,(7,7,5)),
            (278,49,10,15,42,(21,20,10)),(368,59,17,23,42,(40,42,25)),
            (316,38,38,30,47,(22,23,12)),(345,38,21,23,44,(20,22,9)),
            (357,49,26,32,45,(6,6,5)),(374,41,19,37,40,(9,9,6)),
            (385,60,11,14,41,(30,33,16)),(361,51,14,19,39,(7,7,5)),
            (220,102,27,29,43,(5,5,4)),(190,131,16,14,39,(5,5,4)),
            (42,86,26,19,47,(6,6,6)),(84,111,20,29,41,(6,6,6)),
            (458,167,30,28,37,(7,7,6)),(481,177,14,18,41,(7,7,6)),
            (529,167,23,22,39,(7,7,6)),(188,144,21,14,40,(7,6,6)),
            (407,101,14,18,50,(7,6,6))]:
        pts = [cast(x+w*u,y+h*v,d) for u,v in [(-1,-1),(1,-1),(1,1),(-1,1)]]
        quad(pts,[tint(c,k) for k in (.69,.78,1.37,.95)],"foliage")
    # Smaller pendant sprays break up the bright margins of the crowns.
    for x,y,w,h,d in [(168,145,15,14,33),(201,132,15,19,36),(237,98,18,23,34),
                      (470,175,21,22,41),(495,163,11,22,43),(550,177,27,24,44),
                      (585,190,29,21,45),(598,45,19,10,49),(378,51,22,22,44)]:
        pts = [cast(x+w*u,y+h*v,d) for u,v in [(-1,-1),(1,-1),(1,1),(-1,1)]]
        quad(pts,[(6,6,6),(8,7,7),(15,16,11),(8,9,7)],"foliage")
    # Detached leaves along the edge of the openings, seen edge-on.
    edge_rng = random.Random(62)
    for a,b,w,h,count in [(199,146,15,15,19),(225,122,16,11,13),(242,97,9,14,11),
                          (375,58,18,14,20),(481,188,15,11,12),(543,181,11,10,9)]:
        for _ in range(count):
            x,y = a+edge_rng.uniform(-w,w),b+edge_rng.uniform(-h,h)
            r = edge_rng.uniform(1.7,3.8)
            angle = edge_rng.uniform(0,pi)
            rows = []
            for v in (-1,-.45,.36,1):
                row = []
                for u in (-.65,0,.65):
                    s = u*(1-v*v)
                    p = cast(x+r*(s*cos(angle)-v*sin(angle)),y+r*(s*sin(angle)+v*cos(angle)),39)
                    row.append((p,tint((13,14,8),1+.6*u+.4*v),(.1*u,.06*v)))
                rows.append(row)
            grid("grain",rows)
    for x,y,w,h in [(140,135,9,9),(153,138,9,11),(520,180,13,9)]:
        pts = [cast(x+w*u,y+h*v,46) for u,v in [(-1,-1),(1,-1),(1,1),(-1,1)]]
        quad(pts,(9,9,7),"foliage")
    # Recessed shade behind the leaves by the red glints.
    for x,y,w,h in [(151,105,53,26),(451,128,38,35),(580,123,65,34)]:
        pts = [cast(x+w*u,y+h*v,35) for u,v in [(-1,-1),(1,-1),(1,1),(-1,1)]]
        quad(pts,(5,5,5),"foliage")
    # Diagonal branch against the far opening, behind the suspension pole.
    tube([(568,122,63,19,.53),(601,100,63,13,.67),(621,90,63,11,1),
          (650,60,63,15,.82),(677,12,63,28,.74)],(12,12,10),12,1,-1.6,True)
    tube([(589,89,66,4,.52),(610,80,66,2.5,.67),(631,64,66,1,.89)],(72,79,26),9)
    for x,y,slope in [(150,123,.32),(451,164,-.24)]:
        tube([(x+i,y+slope*i,27,3.5,k) for i,k in [(-9,.77),(-4,1),(9,.39)]],(48,7,16),8)
        for offset,strength in [(-6,1),(-2,.77),(4,.78)]:
            if slope < 0:
                strength *= 1.17 if offset < 0 else .38
            a,b = x+offset,y+slope*offset
            tube([(a+.6,b-3,21,1.38,strength),(a,b,21,1.88,strength),
                  (a-.84,b+3.8,21,1.25,strength*.38)],(85,13,29),9)


def flowers():
    # The caps under the right ledge have longer stems and catch only
    # diffuse violet light. Leave gaps between their hanging lobes.
    for x,y,s,k,stem in [(116,234,.92,1.21,-11),(131,249,.64,1.10,-8),
                         (575,207,.86,.60,14),(565,224,.87,.57,6)]:
        base = 273 if x<200 else 241
        tube([(x+stem*t,y+(base-y)*t,32,1.13-.49*sin(pi*t),.94)
              for t in (0,.21,.46,.83,1)],(34,32,24),7)
        for i,(cx,cy,w,h) in enumerate([(-5,-6,5,5),(5,-4,6,5),(-9,2,5,5),
                                        (10,6,5,6),(-2,2,5,5),(1,8,4,5)]):
            if x<200:
                if i == 5:
                    continue
                cx,cy = [(-4,-5),(7,-3),(-10,3),(12,7),(0,2)][i]
                if s<.7:
                    cy += 1.5
                    cx *= 1.13
                if i>=2:
                    tube([(x+s*cx,y+s*cy,31,.55,1),(x+stem*.32,y+13,33,.4,1)],
                         (29,26,19),6)
            else:
                if i in (2,4) or (s<.87 and i==5):
                    continue
                cx,cy = [(-3,-7),(4,-3),(0,0),(10,6),(0,0),(1,9)][i]
                w,h = .9*w,1.19*h
                tube([(x+s*cx,y+s*cy,31,.8,1),(x+stem*.47,y+15,33,.53,1)],
                     (23,22,23),6)
            rows = []
            for j in range(10):
                v = -cos(pi*j/9)
                row = []
                for u in np.linspace(-1,1,9):
                    px = cx+u*w*sin(pi*j/9)+v*sin(i*2+x)*1.4
                    py = cy+v*h+.12*cx+.13*u*w
                    if x<200:
                        # Flared lower cap, angled underside and a narrow
                        # highlight along the rolled lip.
                        px += .15*v*h+.24*u*w*v
                        py -= (.045+.24*v)*u*w+.19*h*u*u
                    z = 29-i*2.5+2*u*u+2*v*v
                    sky = max(0,.46*u-.87*v)
                    rim = sky**2*(.51+.49*u*u)
                    if x<200:
                        side = u*sin(pi*j/9)
                        rim = .68*exp(-((v+.78-.78*side**2)/.31)**2)*(.6+.4*side)
                        rim += .29*max(0,side-.35*v)**2
                        base_color,light = (11,7,13),(115,111,136)
                    else:
                        base_color,light = (14,13,18),(54,50,58)
                    c = tuple(k*(a*(1-.42*v)+b*rim)*(1.12 if i<2 else 1)
                              for a,b in zip(base_color,light))
                    row.append((cast(x+s*px,y+s*py,z),c,((1+u)*.1,.03*j)))
                rows.append(row)
            grid("grain",rows)


def export():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name,(verts,colors,uvs,tris) in batches.items():
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([((x-320)/METRE,d/METRE,(330-y)/METRE) for x,y,d in verts],[],tris)
        mesh.polygons.foreach_set("use_smooth",np.ones(len(tris),bool))
        uv = mesh.uv_layers.new()
        coords = np.array(uvs,'f')
        coords[:,1] = 1-coords[:,1]
        uv.data.foreach_set("uv",coords[np.ravel(tris)].ravel())
        attr = mesh.color_attributes.new(name="Light",type='FLOAT_COLOR',domain='POINT')
        attr.data.foreach_set("color",np.column_stack([np.asarray(colors,'f')/255,np.ones(len(colors),'f')]).ravel())
        mesh.color_attributes.active_color = attr
        mesh.update()
        bpy.context.collection.objects.link(bpy.data.objects.new(name,mesh))
    bpy.ops.export_scene.gltf(filepath=str(OUT/"staring_forest.glb"),export_format='GLB',
        export_materials='NONE',export_vertex_color='ACTIVE',export_animations=False,
        export_cameras=False,export_lights=False,export_yup=True)


if __name__ == "__main__":
    grain()
    carving(False)
    carving(True)
    background()
    stairs()
    basin()
    timber()
    flowers()
    canopy()
    export()
