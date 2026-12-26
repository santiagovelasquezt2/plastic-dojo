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
WIDE_STRIDE = int(__import__('os').environ.get('WIDE_STRIDE', 8))
LEAN_GAIN = float(__import__('os').environ.get('LEAN_GAIN', .6))
LEAN_LIFT = float(__import__('os').environ.get('LEAN_LIFT', .20))
FAN_FLAT = float(__import__('os').environ.get('FAN_FLAT', .6))
FACE_STRIDE = int(__import__('os').environ.get('FACE_STRIDE', 16))
FACE_GAIN = float(__import__('os').environ.get('FACE_GAIN', .3))
LEAN_DEPTH = float(__import__('os').environ.get('LEAN_DEPTH', 215))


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
    if lean and LEAN_DEPTH != depth:
        # v17: re-seat the tilted head nearer the plane while keeping its F1 projection
        # (cast scales about the view centre by 1+d/F), so the close F3 camera sees it larger.
        k = (1+depth/F)/(1+LEAN_DEPTH/F)
        ox, oy, scale, depth = 320+(ox-320)*k, 180+(oy-180)*k, scale*k, LEAN_DEPTH
    def point(u,v,d):
        if lean:
            u *= .95  # v18: reference's tilted head is narrower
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

    # Broad round cheeks flanking the projecting nose and heavy solemn Khmer lips.
    relief = 5 - .0016*x*x + 5*spot(0,4,55,38)
    relief += 8*spot(35,6,21,13)+5*spot(-40,9,24,17)
    relief += 3*ridge(abs(x)-19,4)*ridge(y-16,16)
    relief += 13*spot(0,-5,10.5,30)+19*spot(0,19.5,14,11.5)
    relief += 6*spot(11.5,23.5,5.5,5)+6*spot(-11.5,23.5,5.5,5)
    # Deeply undercut nostrils, broad tip, sculpted philtrum.
    relief += 7*spot(0,20.5,9,6.5)-10*spot(0,29.5,13,2.9)
    relief -= 11*spot(9.5,25.5,4.4,2.4)+11*spot(-9.5,25.5,4.4,2.4)
    relief += 2.5*ridge(abs(x)-3.2,2.2)*ridge(y-32.5,5)
    # Thick solemn horizontal Khmer lips (avoid upward smile curve) + bold chin boss.
    lip = y-44.2+(.032 if not lean else .055)*abs(x)-1.0*ridge(x,6)
    relief += (11*ridge(lip+5.2,3.6)+14*ridge(lip-5.0,4.2)-7*ridge(lip,2.1))*ridge(x,25)
    relief -= 5*ridge(lip-11.5,3.2)*ridge(x,20)
    relief += 11*spot(0,60.5,26,10.5)
    relief -= 4*ridge(abs(x)-27+.22*(y-38),3.4)*ridge(y-45,22)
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
    # Tall Khmer double-ring ear with a deeply shadowed inner recess.
    ear = np.hypot((abs(x)-74.5+.035*y)/8.8,(y+9)/30.5)
    ear_z = 6.5*ridge(ear-1,.16)+5.5*ridge(ear-.66,.15)-9*ridge(ear,.56)
    relief = np.where(abs(x)>62,ear_z-9,relief)
    # Dense baroque/Khmer temple scrollwork along the vertical jamb:
    # interlocking gilded S-volutes, foliate curls and twin beaded borders.
    ax = abs(x)
    sc_u = ax - 97.5
    vine = sc_u - 4.4*np.sin(y*.36)
    vine2 = sc_u + 4.4*np.sin(y*.36 + 1.55)
    scroll_y = (y + 6) % 13.0 - 6.5
    spiral_a = np.hypot(sc_u - 2.8*np.sign(np.sin(y*.24 + .3)), scroll_y)
    spiral_b = np.hypot(sc_u + 3.2*np.cos(y*.48), ((y + 12.5) % 13.0) - 6.5)
    band = 4.6*ridge(vine, 1.55) + 3.8*ridge(vine2, 1.45)
    band += 4.2*ridge(spiral_a - 2.6, .85) + 3.4*ridge(spiral_a - .9, .75)
    band += 3.5*ridge(spiral_b - 2.3, .82)
    band += 2.6*ridge(np.sin(y*.72 + sc_u*.38), .35)*ridge(sc_u, 6.8)
    band += 3.0*ridge(ax - 88.5, 1.0) + 3.2*ridge(ax - 106.5, 1.05)
    band += 1.9*ridge(ax - 90.2, 1.1)*np.cos(y*1.45) + 2.0*ridge(ax - 104.8, 1.1)*np.cos(y*1.45)
    band += .55*wear
    relief = np.where(ax>87,band-12,relief)
    # Recessed lotus petals separated by raised strings of beads.
    lotus = np.hypot(((x+5)%10-5)/4.3,(y+86)/10)
    beads = np.hypot((x+3)%6-3,y+115)
    crown = 4*ridge(lotus-1,.19)+2.5*ridge(beads-1.95,.84)
    crown += 3*ridge(lotus-.55,.26)+2*ridge((x+3)%7-3,1.6)*ridge(y+129,7)
    crown += 2*ridge(np.hypot(((x+4)%9-4.5)*1.8,y+105)-4,1.25)
    for course in (-119,-111,-100):
        crown += 4*ridge(y-course,1.55)-2*ridge(y-course-2.1,1)
    if lean:
        # Compact two-row carved frieze fitting inside the reference exact height (-104..-85):
        # lower vertical lotus-dentil row (-94..-85) + upper carved glyph cartouche row (-104..-94.5).
        dentil = 4.2*ridge(((x+3)%5.8)-2.9, 1.05)*ridge(y+89.5, 3.6)
        dentil += 3.0*ridge(y+85.8, 1.1) + 3.4*ridge(y+94.2, 1.15)
        cart_x = ((x+6)%11.5) - 5.75
        cart_y = y + 99.0
        cart_box = np.maximum(abs(cart_x)/4.1, abs(cart_y)/3.6)
        glyph = 3.8*ridge(cart_box - 1.0, .18) + 3.4*ridge(np.hypot(cart_x, cart_y) - 1.8, .85)
        glyph += 2.4*ridge(cart_x, 0.95)*ridge(cart_y, 2.5)
        glyph += 3.6*ridge(y+103.5, 1.2)
        crown = np.where(y < -94.2, glyph, dentil) + .45*wear
    if not lean:
        arch = np.hypot((x+48)/21,(y+88)/42)
        scroll = np.arctan2((y+88)/42,(x+48)/21)
        frame = 3.2*ridge(arch-1,.075)+1.8*ridge(arch-.64,.055)+.65*wear
        frame += (1.8+1.8*np.cos(44*scroll))*ridge(arch-.83,.095)
        frame += 2.2*ridge(arch-1.15,.055)*np.sin(56*scroll)
        frame += 1.6*ridge(arch-.74,.05)*np.cos(28*scroll)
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
        # v12: the reference centre face has deeper relief shadow than flat key light gives:
        # stretch local contrast about the face's mid-tone and drop the flanks of the
        # nose and the underside of the lower lip into shade.
        power *= 1-.30*spot(-17,12,7,17)-.26*spot(18,10,8,15)-.40*ridge(lip-9.5,2.4)*ridge(x,20)
        power = 36+(power-36)*(1+.45*spot(0,24,62,52))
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
    # Deepen the dense baroque scrolls and match the reference warm bronze luminance (p95 ~78).
    jamb = (ax>87) & (y>-85)
    power *= 1-jamb*(.58*ridge(np.abs(sc_u)-2.5,1.8)*ridge(np.sin(y*.36),0.32)+.55*ridge(ax-88,1.2))
    jamb_scroll = (31*ridge(vine,1.35) + 25*ridge(vine2,1.25)
                   + 30*ridge(spiral_a-2.5,.85) + 23*ridge(spiral_b-2.2,.85)
                   + 19*ridge(ax-105.5,1.0) + 15*ridge(ax-89.5,1.0))
    power = np.where(jamb, power*0.86 + jamb_scroll*(.78+.22*patina), power)
    if not lean:
        # Deepen the shadowed inner ear recess while preserving the weathered outer lobe rim.
        ear_in = (x > 62) & (x < 87) & (ear < 0.78)
        power = np.where(ear_in, power*(0.40 + 0.34*ridge(ear-.66,.12)), power)
        # Weather & darken the left archway scroll to match the reference dimmer warmer bronze.
        left_arch = (x < -48) & (y < -85)
        power = np.where(left_arch, power*0.74*(0.88 + 0.18*patina), power)
        # Sculpted thick lower lip & protruding chin boss catchlights (balanced, not white-hot).
        power += 22*ridge(lip-5.0, 2.4)*ridge(x, 22)*(.85+.18*wear)
        power += 19*ridge(lip+5.2, 2.1)*ridge(x, 20)*(.85+.18*wear)
        power *= 1 - 0.45*ridge(lip-11.2, 2.4)*ridge(x, 19)
        power += 18*spot(0, 61, 18, 6.5)*(.85+.18*patina)
        power += 44*ridge(lotus-.72,.19)*spot(29,-90,24,8)
        power += 33*ridge(beads-1.9,.72)*spot(26,-115,22,5)
        for course in (-119,-111,-100):
            power += 36*ridge(y-course+.6,.94)*ridge(x-27,26)*(x>2)
        power += 18*ridge(arch-1,.034)*spot(-65,-108,16,32)
        power *= 1-.52*ridge(arch-.68,.048)*spot(-60,-104,16,31)
    else:
        power *= 1-.29*spot(2,12,7,6)-.21*spot(15,38,26,10)
        power += 39*spot(2,16,8,1.5)+38*spot(31,-16,6,2)
        power += 28*ridge(x+5,1.4)*ridge(y+9,13)
        power += 14*spot(-38,17,32,24)+16*spot(18,-5,6,6)
        # Light both compact rows of the tilted statue's upper frieze (-104..-85).
        upper_row = (y < -94.2) & (y > -105.0)
        power = np.where(upper_row,
                         power*1.02 + 24*ridge(cart_box-1.0,.20) + 20*ridge(np.hypot(cart_x, cart_y)-1.8,0.9),
                         power)
        power *= 1 - .48*ridge(y+94.2, 1.15)
        power += 18*ridge(y+103.4, 1.1)*spot(15,-103,70,4)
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
        power += wet*(ridge(vine,1.15)+.8*ridge(spiral_a-2.5,.8))*ridge(y,65)*24
        power += wet*ridge((x+2)%7-3,1.1)*spot(30,-95,27,13)*28
        power *= 1-.13*spot(-29,9,26,23)-.11*spot(8,34,18,12)
    # Eroded beveled masonry grooves replace razor-thin drawn grid lines.
    # Use a dedicated local RNG for stone grunge so downstream noise_rng seeds stay unchanged.
    power += np.where(ornament,.10,.25)*(power-smooth_band(power,4))
    local_rng = np.random.default_rng(771 if not lean else 772)
    def lnoise(w, h):
        a = local_rng.normal(size=(h,w)).astype('f')
        im = Image.fromarray(np.tile(a, (3,3)))
        return np.asarray(im.resize((512,512),Image.Resampling.BICUBIC,box=(w,h,2*w,2*h)))
    grunge = lnoise(28,28)*0.09 + lnoise(84,84)*0.06 + patina*0.07
    power *= np.clip(1.03 + grunge, 0.78, 1.26)
    for joint in (-85,-50,0,35):
        seam = y-joint-1.23*np.sin(.055*x)*cos(joint*.08) + 0.45*wear
        if joint == 35:
            seam -= 3.45*ridge(x,17)
        # Wider, softer beveled groove instead of razor-thin black pencil line.
        power *= 1-(.37+.09*np.tanh(wear)+(.15 if not lean else 0))*ridge(seam,2.25)  # v18: deeper reference block seams
        power += wet*ridge(seam-2.3,1.05)*(.17*power+7)
        power += wet*ridge(seam+2.5,1.05)*(.08*power+3)
    # Soft eroded vertical masonry grooves (matching block joints without darkening the brow).
    for vx, vy0, vy1 in [(-62,-85,75),(62,-85,75),(0,-85,-50),(0,35,75),(-18,0,35),(18,0,35)]:
        vseam = x - vx + 0.40*wear
        vmask = ((y >= vy0) & (y <= vy1)).astype('f')
        power *= 1 - vmask*(.30+.08*np.tanh(patina)+(.12 if not lean else 0))*ridge(vseam, 2.05)
        power += vmask*wet*ridge(vseam-2.0, 0.95)*(.10*power+3)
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
    power += face*(.28*power+17)*cuts*(.47+gloss+glint)*(.42 if lean else 1)  # v18: tilted face is soft, not glittery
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
        # v14: the reference tilted face is greener with crisper carving; ours was already as bright.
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
    if not lean:
        # v13: the reference centre face is soft, low-resolution relief. Blend the
        # pitted grit toward a wide-filtered copy so the nose block, cheeks
        # and lips read as rounded forms, and lift the mouth slit so the lips
        # separate by light as two lumps rather than one black bar.
        soft = smooth_band(smooth_band(power,2),3)
        face_zone = np.clip(spot(0,24,66,44)*1.4,0,1)
        power = power*(1-.72*face_zone)+soft*.72*face_zone
        power += 20*ridge(lip,3.4)*ridge(x,20)*spot(0,24,30,20)
        # v14: keep the carved block seams/eye lids crisp inside the soft relief
        # and give brow, nose and cheek ridges brighter gold glints; lift the
        # muddy lower-right cheek.
        power += .3*face_zone*(power-smooth_band(power,3))
        power += 26*spot(7,-26,10,2.2)+22*spot(36,-20,9,2.4)+24*spot(2,17,2.4,5)
        power += 18*spot(31,21,13,9)
        # v15: the lower-right cheek is an evenly lit gold-olive block; lift the
        # dark smudge toward its wide-filtered mean so no blotch remains.
        cheek = np.clip(1.25*spot(48,39,17,9),0,1)
        wide = smooth_band(smooth_band(power,4),4)
        power = power*(1-.8*cheek)+np.maximum(power,wide+10)*.8*cheek
        # v18: reference's nostril and mouth crevices are deep shadow; the carved ear scroll on
        # the right edge is soft, warm-lit relief rather than a starker concentric oval ring.
        power *= 1-.50*spot(9.5,25.5,4.6,2.6)-.50*spot(-9.5,25.5,4.6,2.6)
        power *= 1-.30*ridge(lip,1.5)*ridge(x,15)
        ear_zone = np.clip(1.3*spot(73,-4,13,48),0,1)
        power = power*(1-.62*ear_zone)+smooth_band(smooth_band(power,2),3)*.62*ear_zone
        power += 10*ear_zone
    # Filter the last pass of pearl and dentil highlights too.
    gold = smooth_band(np.minimum(power,176),1)
    gold += .32*(gold-smooth_band(gold,4))
    power = np.where(ornament,.76*gold+.24*power,power)
    # v19: block-scale local contrast. Reference's stone faces swing from near-black crevices to
    # yellow-green planes (F1 face std 24.8, F3 tilted brow 26.1); ours were evenly lit. Unsharp
    # against a wide blur (mean preserving), then restore the tilted brow's lost luminance.
    wide_mid = smooth_band(smooth_band(power,WIDE_STRIDE),WIDE_STRIDE)
    if lean:
        brow = ridge(y+85,38)*(abs(x)<120)
        power = power+LEAN_GAIN*brow*(power-wide_mid)
        power *= 1+LEAN_LIFT*brow
    else:
        zone = np.clip(1.2*spot(0,-32,95,30),0,1)
        wide_face = smooth_band(smooth_band(power,FACE_STRIDE),FACE_STRIDE)
        power = power+FACE_GAIN*zone*(power-wide_face)
    # Mossy bronze in half-light with desaturated wet highlights.
    rgb = np.stack([power*.925+7,power*.967+5,power*.366+6],-1)
    rgb += spot(94,-18,18,89)[...,None]*[4,-3,1]
    rgb += np.maximum(power-109,0)[...,None]*[.07,.02,.30]
    if lean:
        rgb += spot(-41,4,53,70)[...,None]*[3,5,6]
        # v15: F3 shows the tilted face brightly lit yellow-green; lift highlights.
        rgb += (.15*np.maximum(power-58,0))[...,None]*[.95,1.0,.38]
        rgb *= (.935-.17*np.clip(spot(-34,34,62,52)+.6*spot(60,30,40,60),0,1))[...,None]  # v18 deeper shadow; v17: head is larger in F3 (nearer seat) so less dark gap; trim to reference mean
    else:
        rgb += spot(-64,-111,18,29)[...,None]*[7,2,7]
        rgb += spot(72,7,13,46)[...,None]*[5,2,-4]  # v18: warm-lit ear scroll (was cool)
        rgb += spot(-39,14,32,56)[...,None]*[3,3,4]
        rgb += spot(-62,16,20,36)[...,None]*[3,4,4]
        rgb += spot(1,15,11,26)[...,None]*[5,1,1]
        rgb -= spot(31,-20,21,24)[...,None]*[1,0,4]
        rgb *= (1+.15*(1-np.clip(1.5*spot(38,19,36,26),0,1)))[...,None]  # v17: wide-plate face was ~5 points dim; close-camera lift moved to the other pieces
    rgb += (wet*gleam)[...,None]*[.055,.035,.18]
    rgb = np.minimum(rgb, np.array([183,189,122])+.14*rgb)
    rgb[...,2] += .062*power
    if lean:
        # Diffuse sky reflecting in the mist along the far shoulder.
        veil = .54*spot(-98,-72,62,77)+.14*spot(-75,-5,45,52)
        air = np.array([45,42,33])+np.clip(patina,-2,2)[...,None]*[4,4,3]
        rgb += veil[...,None]*(air-rgb)
    save(name,rgb)

    def block(a,b,top,bottom):
        # Independently bevel each course with broader eroded stone chamfers
        # so seams read as weathered mortar grooves instead of razor-thin ink lines.
        def divisions(x0,x1):
            return [x0,x0+1.45,*np.linspace(x0+3.0,x1-3.0,max(3,ceil((x1-x0)/(2.4 if lean else 1.9)))),x1-1.45,x1]
        xs,ys = divisions(a+.15,b-.15),divisions(top+.22,bottom-.22)
        rows = []
        for j,v in enumerate(ys):
            row = []
            for i,u in enumerate(xs):
                s = min(i,len(xs)-1-i,j,len(ys)-1-j)
                chip = max(0.,sin(u*1.54+v*2.5)*cos(v+u*.4)-.38)
                erosion = .55+.35*cos(v*.22+u*.17)+.22*sin(u*.39-v*.14)
                edge = [3.9,1.15,0][min(s,2)]+chip*(3.6 if s<2 else .14)
                yy = v+.008*(abs(u)-20)+.43*sin(u*.1+v*.015)
                yy += 3.45*exp(-(u/17)**2)*exp(-((v-35)/7)**2)
                yy += 1.23*sin(.055*u)*cos(v*.08)+chip*.95
                yy += (1 if j==0 else -1 if j==len(ys)-1 else 0)*(.84*erosion-.47)
                xx = u+.021*(v-top)*sin(a*.12)+.28*cos(v*.23)+.48*sin(.09*v+u)+.45*chip
                U,V = (xx+119)/234,min(.999,max(.001,(yy+146)/222))
                z = relief[round(V*511),round(U*511)]
                value = .94-chip*.42 if s==1 else 1
                if s==0:
                    value = (.64 if lean else .74)-.24*erosion
                # Vertex tint cannot exceed white. Lift the painted stone
                # itself at the broken upper arris instead of clipping it.
                if s==1 and (j==1 or i==1):
                    value *= 1+.26*cos(v*.67+u*.58)
                row.append((point(xx,yy,edge-z),tint(WHITE,value),(U,V)))
            rows.append(row)
        grid(name,rows)
        edges = [rows[0],rows[-1],[q[0] for q in rows],[q[-1] for q in rows]]
        for border in edges:
            # Continue warm mossy olive-stone tone into the recessed mortar joint.
            far = [(Vector((p.x,p.y,depth+36)),(44,46,32),uv) for p,_,uv in border]
            grid(name,[border,far])

    def backing(l,t,r,b):
        quad([point(u,v,39) for u,v in [(l,t),(r,t),(r,b),(l,b)]],(26,27,16))
    left = -98 if lean else -79
    backing(left,-85,109,76)
    for top,bottom,cuts in [
        (-85,-50,[left,-62,-25,0,28,62,109]),
        (-50,0,[left,-62,0,62,109]),
        (0,35,[left,-62,-18,18,62,109]),
        (35,75,[left,-62,0,62,109])]:
        for a,b in zip(cuts,cuts[1:]):
            block(a,b,top,bottom)
    # Broken upper row. On the tilted head, keep the reference exact top silhouette (-104)
    # with both compact frieze rows (lower dentils + upper glyph cartouches) inside -104..-85.
    if lean:
        block(-98,0,-104,-85)
        block(0,61,-104,-85)
        return
    for a,b,t,h in [(-79,-48,-142,-85),(-48,2,-142,-120),(2,61,-142,-85)]:
        block(a,b,t,h)
        backing(a,t,b,h)
    # Return surfaces of the opening cast shade across the recessed lintel.
    # Sample stone half (v < 0.45) of grain.png so the cutout interior stays smooth stone.
    quad([point(u,v,41) for u,v in [(-48,-116),(2,-116),(2,-85),(-48,-85)]],
         [(40,38,30),(44,43,31),(65,68,46),(51,52,40)],
         uv=((0,.04),(.35,.04),(.35,.38),(0,.38)))
    for u,offset in [(-48,5),(2,-14)]:
        quad([point(a,b,d) for a,b,d in [(u,-119,10),(u+offset,-113,39),
             (u+offset,-85,39),(u,-85,10)]],[(13,12,10),(21,20,16),(30,28,18),(16,15,9)])
    quad([point(u,v,z) for u,v,z in [(-48,-120,9),(2,-120,9),(-12,-113,39),(-43,-113,39)]],
         [(16,14,11),(13,12,8),(8,7,6),(10,9,7)])



def grain():
    # Tile weathered stone grunge in U (top half). Reserve lower half for
    # rich vertical-fissure bark + mottled mossy bark for midground trunks.
    y,x = np.mgrid[0:1:512j,0:1:512j]
    fleck = noise(332,301)
    pores = noise(124,97)
    mottle = noise(17,16)
    stone = 127+15*mottle+18*pores+19*fleck-39*np.maximum(0,pores-.95)
    warp = .0055*noise(17,7)+.0022*noise(52,17)
    line = np.sin(tau*37*(x+warp))
    wood = 125+14*noise(54,19)+15*noise(158,68)+14*fleck
    wood += 21*line-34*np.maximum(0,line-.64)**.5
    wood += 17*np.sin(tau*14*(x+warp*2)+pores*.24)+15*pores
    # Midground pale trunks keep organic vertical bark crevices + dark mossy blotches
    # using a local RNG so downstream noise_rng sequences stay deterministic.
    moss_rng = np.random.default_rng(881)
    def mnoise(w, h):
        a = moss_rng.normal(size=(h,w)).astype('f')
        im = Image.fromarray(np.tile(a, (3,3)))
        return np.asarray(im.resize((512,512),Image.Resampling.BICUBIC,box=(w,h,2*w,2*h)))
    moss_blotch = np.clip(mnoise(14,10)*0.65 + mnoise(34,26)*0.35, -1.6, 1.6)
    misty_bark = 127 + .54*(wood - 126) - 15*np.maximum(0, moss_blotch - .12)
    wood = np.where(y>.81, misty_bark, wood)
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
            radius = w*(1+.032*sin(j*3.1+i))
            if bark:
                radius *= 1+.095*sin(5*theta+i*.78)+.048*sin(theta*7-i*1.1)+.03*cos(3*theta+i*.45)
            c = cos(theta)*radius
            pos = cast(x+c*nx,y+c*ny,d)
            pos.z += sin(theta)*radius*depth_scale
            h = max(0,cos(theta-light_angle))
            col = tint(color,k*(.29+.5*h+(.14 if bark else .31)*h**5))
            if bark:
                col = tint(col,.91+.055*cos(theta*7+.35*i)+.065*sin(theta*4-i*.9))
                if w>7:
                    # Organic mossy bark mottling & dappled canopy streaks along trunk.
                    mottle = .90+.11*sin(i*1.7+theta*2.5)+.09*cos(i*2.9-theta*5)
                    col = tint(col, mottle)
                    if misty:
                        # Subtle mossy olive blotches on pale midground trunks.
                        patch = max(0.0, sin(i*1.35+theta*2.1)*cos(i*.65-theta*1.4) - .10)
                        col = (col[0]*(1-.24*patch), col[1]*(1-.12*patch), col[2]*(1-.28*patch))
                        col = tuple(.68*a+.32*b*k*(.48+.46*h) for a,b in zip(col,color))
                v = (.82+.17*i/(len(path)-1)) if misty else (.51+.29*i/(len(path)-1))
                uv = (j/sides+.022*sin(i*1.3+theta),v)
            else:
                uv = (j/sides,.01+.48*i/(len(path)-1))
            if matte:
                # Broad, low-contrast fibres instead of a polished rim.
                col = tint(color,k*(.84+.10*h+.08*cos(4*theta+i*2)))
            row.append((pos,col,uv))
        rows.append(row)
    grid("grain",rows)


def timber():
    # Shallow sag of the long upper pole. Two thinner shadowed hangers pass behind
    # the fighter. The walkable timber spans X 234..372 at the centreline.
    tube([(x,80.6-.000218*(x-319)**2+.56*sin(x*.033),33,4.4+.000013*(x-314)**2,
           .31+.67*exp(-((x-305)/145)**2)) for x in range(-46,699,24)],
         (21,20,18),12,1,-.7,True)
    for x,w in [(269,5.8),(350.5,7.0)]:
        tube([(x+.26*sin(t*8),81+121*t,24,w*(.55+.015*sin(34*t)),.90+.07*t)
              for t in np.linspace(0,1,35)],(15,16,10),12,1,-2.25,True,True,matte=True)
    # v19: +d is farther from the camera and cast() keeps the F1 screen position fixed, so the
    # far underside edge (never seen from the wide cameras) only moves the close F3 view. Pull it
    # nearer so the F3 camera sees ~reference's thin underside band instead of a 12 px slab.
    FAR_BOTTOM = 7
    rows = []
    timber_rng = random.Random(91)
    for x in [234,*range(237,369,3),372]:
        h = 12.6+.65*sin(x*.087)+2.6*exp(-((x-364)/11)**2)+timber_rng.uniform(-.58,.58)
        k = .48 if x in (234,372) else 1
        row = []
        # Darker, desaturated weathered olive-charcoal timber (less warm red-brown).
        for j,(d,y,c) in enumerate([(19,197.8,(16,16,12)),(0,201,(15,14,10)),
                (-16,201,(13,13,10)),(-18,202,(11,11,9)),(-18,204,(9,9,7)),
                (-18,200.5+h,(8,8,6)),(-16,201.5+h,(5,5,4)),(FAR_BOTTOM,201+h,(4,4,3)),
                (19,197.8,(8,8,6))]):
            if j>=3:
                y += .62*sin(.21*x+j*.5)+.34*cos(.39*x)+.28*sin(x*1.7+j)
            # Ragged chipped ends stop cleanly at the surveyed top corners (j=1: 234 & 372, y=201, d=0).
            cut = [3,0,2,1,2,3.2,2.2,2,3][j] if x in (234,372) else 0
            if x<=242 and j in (4,5,6,7):
                cut += (243-x)*.32*max(0,sin(x*.9+j))
            if x>=363 and j in (5,6,7):
                cut += (x-362)*.42
            if j>=3:
                c = tint((c[0]*.92,c[1]*1.14,c[2]*.96),.84+.42*abs(x-293)/79)
                if j in (3,4,5):
                    # v11b: lift the visible front face to the reference dull warm brown.
                    c = (c[0]*2.25,c[1]*1.75,c[2]*1.55)
            light = (0.94 if j<3 else 0.96)*k*timber_rng.uniform(.74,1.12)
            # Keep the front and back sections in order around the chipped end.
            u = x+cut*(1 if x==234 else -1)
            if d<0:
                u += (u-320)*d/F
            row.append(((u,y,d),tint(c,light),(j*.083,.835+.13*(x-234)/138)))
        rows.append(row)
    grid("grain",rows)
    for i in (0,-1):
        cap = rows[i]
        quad([cap[j][0] for j in (0,2,5,7)],(9,9,7))
    # v15: reference shows a thin lit stone ledge just under the beam's lower edge.
    ledge_rng = random.Random(15)
    xs = list(range(264,368,6))
    rows = []
    for yy,col in [(213.6,(62,60,28)),(216.4,(40,39,18)),(218.6,(18,18,9))]:
        rows.append([(cast(x,yy+ledge_rng.uniform(-.45,.45)+.5*sin(x*.21),-8),
                      tint(col,ledge_rng.uniform(.82,1.12)*(1-.45*abs(x-318)/60)),
                      ((x-262)/116*.4,.12+.02*(yy-213))) for x in xs])
    grid("grain",rows)
    # Split fibres on the front of the plank.
    for x,y,length in [(236,206,39),(305,208,32),(365,212,-41),(369,205,-28)]:
        tube([(x+length*t,y+sin(7*t+x),-20,.85-.65*t,1)
              for t in (0,.23,.5,.75,1)],(9,9,6),7)


def stairs():
    # Rear joints, front joints and forward edges of the fan of weathered slate ribs.
    rear = [185,208,238,288,334,384,422,448]
    front = [149,177,229,247,319,409,477,495]
    top = [279,281,282,282,284,285,278,274]
    bottom = [295,297,306,312,317,320,314,301]
    # v19: the fan's front edge was lifted at the ends purely in screen space (295..320), which the
    # low F3 camera reads as a bowed bowl. cast() keeps the F1/F2-visible screen position fixed for
    # any depth, so trade part of that height bow for plan depth (ends sit farther back, centre
    # nearer): a true plan-view arc that stays near-straight from eye level.
    ref = bottom[3]-180
    fan = [FAN_FLAT*F*(ref/(b-180)-1) for b in bottom]
    def place(i,t):
        return (rear[i]+(front[i]-rear[i])*t,top[i]+(bottom[i]-top[i])*t,76-t*39+fan[i])
    def stone(i):
        # Grungy, weathered desaturated greenish-slate matching the reference luminance (p95 ~56).
        return tint((53,61,51),[.46,.52,.59,.68,.92,1.02,.88,.63][i])
    for i in range(len(rear)-1):
        for step in range(3):
            rows = []
            for v,dy,k in [(0,0,.29),(.43,-1,.65),(.74,-1,1.05),(.91,-1,1.38),
                            (1,1,.34),(1,5,.16)]:
                t = (step+v)/3
                a,b = place(i,t),place(i+1,t)
                row = []
                for u in (0,.10,.37,.74,.9,1):
                    x,y,d = [l+(r-l)*u for l,r in zip(a,b)]
                    y += dy+1.56*sin(pi*u)+rand(-.68,.68)+.42*cos(13*u+step*4+i)-.9*t
                    if i == 4:
                        y += 1.8*sin(pi*t)*sin(pi*u)
                    grunge = rand(.68,1.16)*(.93+.14*sin(x*.17+step*2.1)*cos(t*9+i))
                    c = tint(stone(i),k*grunge*(.89-.016*step))
                    # Mossy grime mottles the troughs and front edge where slats sink into moss.
                    algae = .5+.26*sin(x*.23+step)+.26*cos(x*.07-3*t)
                    c = (c[0]*(1.04-.17*algae),c[1]*(1.02-.05*algae),c[2]*(.96-.16*algae))
                    if i == 3:
                        c = tint(c,1.13-.14*t)
                    if i in (3,4,5):
                        bounce = (.56+.42*sin(pi*u))*(1-.85*v)
                        c = tuple(a+b*bounce for a,b in zip(c,(7,8,6)))
                    if v==1:
                        c = (c[0]*.90,c[1]*.98,c[2]*.97)
                    if v==.91:
                        c = tint(c,1.04+.18*cos(17*u+i+step*2))
                    # Final tier sinks into patchy olive moss crevices.
                    if step==2 and v>=.74:
                        c = (c[0]*.88,c[1]*.95,c[2]*.80)
                    if i in (4,5):
                        c = tint(c, (.86,1.02,.81)[step])
                    if i==3 and step==1:
                        c = tint(c,1.15)
                    if u==0 or u==1:
                        c = tint(c,.32)
                    row.append((cast(x,y,d),c,(x/84,.06+t*.28+.058*sin(x*.31))))
                rows.append(row)
            grid("grain",rows)
    for i,w in enumerate([3.2,3.5,4.4,5.5,5.5,5.8,5.2,3.4]):  # v18: compact curb rails
        rows = []
        for t,dy,k in [(0,-3,1.06),(.05,-4,.98),(.46,-4.6,.96),(.72,-4.6,.90),
                       (.78,-5.4,.98),(.82,-4.6,.23),(.98,5,.15)]:
            x,y,d = place(i,t)
            row = []
            for j,(f,h,factor) in enumerate([(-1,12,.18),(-1,1,.43),(-.84,.15,1.16),
                                           (.82,.15,.92),(.98,1,.46),(1,13,.11)]):
                wear_rib = .90+.14*sin(17*t+i*2.3)+.08*cos(9*t-j)
                c = tint(stone(i),k*factor*rand(.78,1.08)*wear_rib)
                if i in (2,3,4,5,6) and j in (2,3):
                    c = tint(c,1.05+.12*cos(8*t+i))
                if t > 0.75:
                    c = (c[0]*.86, c[1]*.93, c[2]*.78)
                # v14: cool cyan-white specular on the flat top edge, deeper side risers.
                if j in (2,3):
                    spec = (.6+.4*sin(11*t+i*1.9))*(1-.45*t)
                    c = tuple(a+b*spec for a,b in zip(tint(c,1.12),(13,23,25)))
                elif j in (1,4):
                    c = tint(c,.52)
                row.append((cast(x+f*w*(.72+.47*t)+rand(-.85,.85),y+dy+h+rand(-.68,.68),d-2),c,(j*.09,.01+t*.47)))
            rows.append(row)
        grid("grain",rows)


PROFILE = [(140,297),(160,301),(220,317),(264,328),(304,330),(409,330),
           (454,325),(484,317),(515,312)]


def basin():
    # Undergrowth with patchy mottled moss clumps and fine grass micro-texture.
    y,x = np.mgrid[0:1:512j,0:1:512j]
    x,d = x*780-70,y*370-175
    soil = .77+.095*noise(14,11)+.088*noise(48,32)+.15*noise(260,210)
    # Local RNG for patchy organic moss clumps & earthy breaks (preserves global noise_rng).
    m_rng = np.random.default_rng(912)
    def mn(w, h):
        a = m_rng.normal(size=(h,w)).astype('f')
        im = Image.fromarray(np.tile(a, (3,3)))
        return np.asarray(im.resize((512,512),Image.Resampling.BICUBIC,box=(w,h,2*w,2*h)))
    soil += .12*mn(24,18) + .11*mn(86,64) + .12*mn(240,180)
    pools = 1.04*bell(x,d,220,-6,101,49)+1.64*bell(x,d,479,12,57,39)
    pools += .59*bell(x,d,343,9,99,44)
    pools *= 1-.46*bell(x,d,162,-58,86,30)
    shade = 1-.48*bell(x,d,340,38,97,20)-.12*bell(x,d,135,7,28,33)
    earth_gaps = 1 - .32*np.maximum(0, mn(18,14) - .35)
    soil = (.84*soil+.12)*shade*pools*earth_gaps*(.75+.25*bell(x,d,202,4,150,61))
    soil *= 1-.47*bell(x,d,130,-36,66,42)-.22*bell(x,d,268,24,78,26)
    soil += .20*bell(x,d,260,6,41,12)+.48*bell(x,d,149,-9,17,23)+.12*bell(x,d,397,-17,54,26)
    soil += .095*bell(x,d,207,-23,69,29)+.085*bell(x,d,318,8,68,14)
    soil *= 1-.21*bell(x,d,263,19,54,26)-.17*bell(x,d,184,43,54,12)
    soil += .29*bell(x,d,189,33,46,15)+.31*bell(x,d,294,33,34,11)
    moss_hue = np.clip(mn(32,24), -1.5, 1.5)
    moss_rgb = np.stack([
        soil*(55 + 5*moss_hue) + 7,
        soil*(59 + 4*moss_hue) + 7,
        soil*(23 - 2*moss_hue) + 6,
    ], axis=-1)
    save("moss", moss_rgb)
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
    # Broken end grain under the thick stubby root at the right end of the fan.
    quad([cast(x,y,d) for x,y,d in [(432,324,23),(449,304,22),(460,315,17),(458,327,15)]],
         [(18,17,13),(32,31,25),(12,11,8),(8,8,6)])
    # Thick, heavily shadowed gnarled roots hugging the deck and moss bank.
    # Includes the reference broad stubby dark root curling onto the right edge of the deck.
    root_specs = [
        (3.4, [(131,277,6),(144,282,-5),(151,289,-11),(157,294,-16),(158,300,-21),
               (155,305,-25),(154,310,-31),(160,315,-36),(168,320,-42)]),
        (2.4, [(155,292,-15),(160,297,-17),(168,301,-22),(178,305,-25),(186,309,-26)]),
        (2.9, [(147,284,9),(161,289,8),(179,291,8),(194,295,7),(211,297,6),
               (223,303,5),(234,307,4),(247,310,4),(260,313,3)]),
        (2.2, [(156,287,7),(165,284,6),(177,278,4),(187,277,3),(198,280,1)]),
        (2.3, [(194,296,6),(204,300,3),(216,303,2),(228,306,1),(244,308,0)]),
        # Prominent broad stubby dark root curling leftward across the right deck & moss.
        (6.4, [(468,303,10),(459,309,5),(451,316,-2),(442,322,-8),(431,326,-13),
               (418,328,-17),(406,331,-21),(395,335,-25),(382,337,-28)]),
        (4.2, [(446,317,-5),(437,320,-8),(424,321,-11),(411,322,-13),(396,321,-13),(384,322,-12)]),
        (3.1, [(436,295,10),(445,301,7),(449,307,3),(452,314,0),(455,323,0)]),
        (2.4, [(409,329,-17),(401,331,-19),(394,334,-21),(388,335,-23)]),
        (2.2, [(228,305,2),(236,305,1),(242,302,1),(249,308,0),(263,311,-1)]),
    ]
    for width, path in root_specs:
        # v13: the reference right-hand root is a thin, dark matte grey-brown stub with a
        # pointed tip lying at the deck foot, not a broad lit olive limb.
        right_root = path[0][0] > 300
        if right_root:
            width *= .36
        smooth = [path[0]]
        for a,b in zip(path,path[1:]):
            smooth.extend(tuple(u+t*(v-u) for u,v in zip(a,b)) for t in (.15,.82))
        smooth.append(path[-1])
        for under in [True,False]:
            tube([(x+.45*sin(i*3.4),y+under*2.6+.48*cos(i*2.1),d+under*2.5,
                   width*(1-.72*i/(len(smooth)-1))*(1+.42*under+.24*sin(i*1.4)),.85+.30*cos(i))
                  for i,(x,y,d) in enumerate(smooth)], ((4,4,3) if under else (23,23,16)) if not right_root else ((4,4,3) if under else (17,19,10)),
                 10,1,-.65 if path[0][0]<300 else -2.35,True)


def boulder(x,y,d,w,h,col,rim=0):
    rows = []
    fractured = d>270 or d<0
    if d < -80:
        # Crisp angular planar faceted dark-grey foreground boulders (bottom-right corner).
        # Build as tilted faceted rock slabs (no pinched dome pole on top).
        ring_pts = [
            (-1.05, .30, .18), (-.82, -.55, .34), (-.18, -.92, .42),
            (.52, -.78, .28), (1.02, -.15, .14), (.88, .62, .10),
            (.10, .92, .08), (-.78, .76, .10), (-1.05, .30, .18),
        ]
        # Four faceted vertical bands: flat slanted upper plane -> bevel ridge -> steep dark face -> base
        rows = []
        for i, (sc, y_off, z_off, shade) in enumerate([
            (.02, -.74, .10, .78),
            (.58, -.68, .12, .88),
            (.96, -.20, .02, .48),
            (1.04, .48, -.08, .16),
            (.82, .96, -.12, .08),
        ]):
            row = []
            for j, (rx, rz, lift) in enumerate(ring_pts):
                # Tilt the upper ridge down-right like the reference faceted bottom-right slabs.
                px = x + w * rx * sc + h * (0.14 if i >= 2 else -0.08)
                py = y + h * (y_off + 0.14 * rx - 0.18 * lift * (1.0 - i / 4.0))
                p = cast(px, py, d)
                p.z += w * rz * sc * 0.75 + z_off * w
                # Sharp cool-grey upper-left facet catchlight vs dark charcoal side faces.
                facing = max(0.0, -0.72 * rx - 0.55 * rz + 0.25)
                if i <= 1:
                    c = tint(col, shade * (0.72 + 0.55 * facing))
                    # v14: the reference rocks are rounder purple-grey with a warm top rim-light.
                    # v15: neutral cool charcoal (not lavender) with a crisp pale top rim.
                    c = (c[0]*.88, c[1]*.88, c[2]*.88)
                    top = max(0.0, -rz) ** 2.4 * (1.7 if i == 1 else .8)
                    c = tuple(a + b * top for a, b in zip(c, (13, 15, 16)))
                elif i == 2:
                    c = tint(col, shade * (0.45 + 0.65 * facing))
                    c = (c[0]*.82, c[1]*.88, c[2]*.90)
                else:
                    c = tint(col, shade * (0.55 + 0.30 * facing))
                    c = (c[0]*.80, c[1]*.86, c[2]*.88)
                row.append((p, c, (j / 4.0, .03 + i / 10.0)))
            rows.append(row)
        grid("grain", rows)
        return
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
                c = tuple(a+b*exp(-((v+.2)/.29)**2) for a,b in zip(c,(22,25,29)))
                c = tint(c,.86+.20*sin(theta*5+i*1.8))
            if d==309:
                # Haze behind the flowers separates the stems from the cliff.
                c = tuple(.53*a+b*exp(-((p.y-265)/79)**2) for a,b in zip(c,(22,22,22)))
            if rim:
                glint = max(0,cos(theta)*rim)**4*(.6 if i==1 else 1 if i==2 else .28 if i==3 else .06)
                c = tuple(a+b*glint*rand(.66,1.12) for a,b in zip(c,(34,34,34)))
            if d==295 and v < -.6:
                # v15: take the hard lit rim off the foreground cliff-top slab edge.
                c = tint(c, .72+.28*(v+1)/.4)
            if d==295:
                # Green airlight along the broken, receding rock edge.
                veil = max(0,-cos(theta))**4*exp(-((v+.57)/.44)**2)
                c = tuple(a+b*veil for a,b in zip(c,(24,30,15)))
            if d==32:
                c = tuple(a+b*exp(-((v+.5)/.51)**2) for a,b in zip(c,(6,8,7)))
            if d in (309,347):
                c = tint(c,.94+.20*sin(theta*3+i*2.5))
                if d==309:
                    c = tuple(a+b*exp(-((v-.14)/.54)**2) for a,b in zip(c,(14,14,13)))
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
    color = np.full((512,512,3),[10.,10.,10.])
    # Keep nocturnal dark sky backdrop; neutral olive-taupe valley & muted cool grey-blue left crag.
    for a,b,w,h,col in [(280,36,88,78,[11,12,5]),(232,160,71,69,[63,60,44]),
                        (152,191,50,60,[35,38,22]),(484,214,59,73,[93,108,53]),
                        (317,138,32,53,[34,44,18]),(58,166,64,44,[34,34,34]),
                        (521,182,21,31,[32,35,18]),(618,65,42,34,[62,63,43])]:
        color += bell(u,v,a,b,w,h)[...,None]*col
    # Tighter warm bokeh glows behind the left statue (broken up by lacy canopy).
    for a,b,k in [(223,148,1.15),(237,146,.42),(514,191,.39),(491,206,.42),
                  (239,124,.64),(211,139,.62),(227,130,.70)]:
        color += k*(bell(u,v,a,b,2.1,3.0)+.22*bell(u,v,a,b+4,3.8,13))[...,None]*[54,53,33]
    color *= (1-.65*bell(u,v,317,117,30,39)-.46*bell(u,v,233,137,21,32))[...,None]
    color *= (1-.47*bell(u,v,526,238,17,27))[...,None]
    color += bell(u,v,505,232,31,33)[...,None]*[6,7,8]
    for x,y in [(223,147),(238,143),(225,131),(212,140)]:
        color += (bell(u,v,x,y,1.3,2.0)+.16*bell(u,v,x,y+2,3.0,9))[...,None]*[42,40,26]
    color *= (1-.21*bell(u,v,520,180,24,29)-.16*bell(u,v,488,230,14,16))[...,None]
    color += bell(u,v,478,215,12,32)[...,None]*[5,5,4]
    color += bell(u,v,315,69,69,18)[...,None]*[10,11,6]
    color *= (1-.16*bell(u,v,225,140,28,18))[...,None]
    color += bell(u,v,278,28,79,41)[...,None]*[10,11,5]
    # v11b: kill the flat pale glow wall above the beam and the valley glow's upward tail
    # left of the pale trunk (reference L~9 at x 210-238, L~15-25 at x 270-350, y 55-75).
    color *= (1-.60*bell(u,v,305,63,82,15)-.66*bell(u,v,222,64,20,15))[...,None]
    # Two narrow backlit streaks glimpsed through the leaves (reference L~35-42).
    color += (bell(u,v,292,70,13,3.5)+.8*bell(u,v,311,59,5,4))[...,None]*[15,16,8]
    # Two sheared layers of rolling mist catch the green light. Use the
    # broad bank to warp the fine wisps so their outlines coil together.
    clearing = bell(u,v,498,209,57,51)
    plume = np.sin(.20*v-.07*u+2.2*eddies+.8*detail)
    curls = np.tanh(1.45*detail+plume+.85*bank)
    haze += clearing*(.071*curls+.044*plume+.036*np.sin(.38*v+.18*u+detail+2*eddies)-.043)
    color += (bell(u,v,521,215,16,32)-.26*clearing)[...,None]*[18,20,12]
    color += (bell(u,v,483,215,17,18)-.9*bell(u,v,518,191,24,14))[...,None]*[14,16,9]
    # Subtle pale milky ground-fog glow at right deck corner/trunk base in backing.
    color += bell(u,v,488,284,26,22)[...,None]*[18,20,19]
    # v14: warm golden-green sunlit trunks glimpsed behind the right edge of the face.
    color += (bell(u,v,462,225,10,34)+.8*bell(u,v,481,215,7,30))[...,None]*[15,15,4]
    # v15: warm sunlit golden-green trunks and a brighter clearing for F3.
    color += (bell(u,v,455,200,6,60)+.7*bell(u,v,472,205,5,55)+.6*bell(u,v,540,215,6,50))[...,None]*[52,47,10]
    color += bell(u,v,515,170,45,60)[...,None]*[30,34,12]
    # v16: the tight F3 camera sees the clearing as pale warm olive (R ~ G) and the
    # upper-left canopy gap as sunlit gold; both sit in haze rows F1 barely shows.
    color += bell(u,v,525,155,38,52)[...,None]*[62,40,38]
    color += bell(u,v,175,124,52,26)[...,None]*[48,48,26]
    save("haze",color*haze[...,None])
    quad([cast(x,y,545) for x,y in [(-135,-90),(775,-90),(775,430),(-135,430)]],
         WHITE,"haze")
    for b in [(58,195,347,41,91,(28,30,34),.36),(106,245,309,36,82,(50,52,55),.85),
              (581,265,295,54,94,(36,36,33)),(494,294,286,48,49,(50,53,30)),
              (485,307,83,26,41,(66,73,71),.8),(501,304,54,27,36,(37,41,27)),
              (168,293,113,32,17,(42,38,26)),
              # Crisp faceted dark-grey bottom-right foreground boulder slabs.
              (532,338,-86,32,17,(25,26,28),-.85),
              (493,346,-91,22,12,(27,28,30),-.85),
              (469,352,-97,15,12,(26,27,29),-.85)]:
        boulder(*b)
    # Softened cool slate-grey mist-veiled far-left mountain crag (no harsh vertical striations).
    for x,y,d,w,h in [(51,151,302,17,43),(61,164,294,17,33),(42,186,270,25,19),
                      (79,180,286,19,28),(115,199,249,14,31),(125,222,243,13,30)]:
        rows = []
        for i in range(12):
            t = i/11
            row = []
            for j in range(9):
                u = (j-4)/4
                v = y+h*(2*t-1+.07*cos(j*6.4+x)+.04*sin(i*2-j*3))
                a = x+w*(u*(.24+.85*sin(pi*t*.77))+.13*sin(i*1.3+j*3))
                p = cast(a,v,d+w*(abs(u)+.18*sin(j*7+i)))
                # Mute vertical contrast and blend a subtle cool slate-grey mist veil.
                rough = .92+.14*cos(j*3.7+x)+.12*sin(i*2.3-j*4.5)
                fog = exp(-((v-169+2*sin(a*.11))/16)**2-((a-59)/36)**2)
                c = tint((24+16*fog,24+17*fog,24+17*fog),(.64+.36*rough)*(.80+.30*sin(pi*min(1,t*1.4))-.12*t))
                if x < 95:
                    veil_k = 0.28 + 0.18*fog
                    c = tuple((1-veil_k)*ch + veil_k*m for ch, m in zip(c, (25, 25, 26)))
                if x>100:
                    c = tuple(.88*a+b*t for a,b in zip(c,(21,19,16)))
                row.append((p,c,(a/51,.02+.47*t)))
            rows.append(row)
        grid("grain",rows)
    for x,w,d,slant,c in [(9,10,155,-35,(7,6,7)),(78,8,119,-59,(8,7,7)),
                         (162,9.6,119,-7,(61,63,39)),(261,10.6,104,10,(86,88,60)),
                         (461,10,210,-2,(51,51,29)),
                         (592,15,195,76,(21,19,19))]:
        tube([(x-slant*t+2.0*sin(6*t)+(.55*cos(13*t) if d in (104,119) else 0),
               294-349*t,d,w*width,k*(.23 if d==104 and t>.64 else 1))
              for t,width,k in [(0,1.82,.48),(.04,1.12,.70),(.11,.99,.82),(.17,.92,.79),
                                (.24,1.02,.94),(.33,.98,1),(.46,.93,1.12),(.56,.96,1.02),
                                (.62,1.05,.64),(.66,1.13,.26),(.7,1.22,.15),(.83,1.34,.19),(1,1.69,.46)]],c,18,1,-2.04 if d==104 else -1.54,True,misty=True)
    # Gnarled mossy buttress roots grounding the two pale vertical midground trunks.
    for bx, bd, bc in [(162, 114, (43, 45, 27)), (261, 99, (56, 58, 37))]:
        for side, reach in [(-1, 13), (0.35, 10), (1, 14)]:
            tube([(bx + side*reach*t, 270 + 29*t + 2.2*sin(t*4), bd - 5*t,
                   3.5*(1 - .62*t), .82 - .32*t) for t in (0, .25, .55, .8, 1.0)],
                 bc, 9, 1, -1.6, True, misty=True)
    # Right mist-gap trunk: exact reference X alignment (center x=505 at y=215, gentle leftward lean)
    # with textured dark mossy bark (no harsh specular highlight shifting its silhouette).
    tube([(512,294,130,15.5,.44),(512,269,130,11.0,.50),(511,255,131,9.5,.56),
          (510,240,131,9.4,.68),(507,220,131,9.3,.92),(505,205,131,9.6,.94),
          (502,191,130,9.5,.86),(498,176,130,10.0,.76),(489,156,130,10.8,.66),
          (480,141,130,12.8,.58),(464,94,131,13.2,.46),(445,7,132,18,.24)],
         (18,21,11),21,1,-1.52,True,misty=False,matte=True)
    for path in [[(478,287,2.2),(494,270,3.4),(505,257,5.5),(509,240,3.8),(506,221,1.3)],
                 [(512,268,2.8),(511,238,2.2),(508,215,1.8),(504,195,2.0),(488,164,2.0)],
                 [(498,209,1.2),(499,191,3.5),(499,177,3.4),(502,155,2.0)]]:
        tube([(x,y,117,w,.80) for x,y,w in path],(17,20,11),9,1,-1.25,True,False,matte=True)
    for path in [[(88,227,10),(91,201,10),(95,184,10),(101,167,10),(108,157,12),
                  (113,147,10),(127,126,11),(154,66,19),(176,-43,32)],
                 [(105,150,7.2),(121,153,6.6),(132,155,6.0),(140,157,6.2),(152,156,5.2),
                  (166,158,4.6),(173,163,3.6),(184,165,2.4),(192,167,1.2)],
                 [(110,146,7),(118,155,5),(126,158,4),(132,156,2)],
                 [(91,191,2),(100,171,4),(114,161,3),(121,154,1)],
                 [(481,166,11),(459,122,16),(444,45,23),(431,-30,32)]]:
        tube([(x,y,74,w,1) for x,y,w in path],(9,9,8),11,1,-1.2,True)
    tube([(101,237,45,1.3,.45),(101,219,45,2.3,.86),(102,207,45,1.4,.47),
          (106,193,78,.2,.2)],(106,77,50),8)
    # Recessed dark rock base behind the translucent right ground-fog wisp
    # (removed the bulky foreground dark blobs that hid the reference pale milky fog curl).
    boulder(512,288,48,14,14,(22,26,20),-.6)
    # Two glowing white eyes peeping through the right canopy (crisper & brighter)
    # beneath a dimly lit diagonal branch ridge.
    for x,y,d,w,h,shade in [(629,99,36,8.5,6.8,(116,116,120)),
                             (614,99,35,6.5,5.5,(78,78,84))]:
        rows = []
        for i in range(9):
            row = []
            for j in range(9):
                u,v = (j-4)/4,(i-4)/4
                k = exp(-3.4*(u*u+v*v))
                c = tuple(12+(a-12)*k for a in shade)
                row.append((cast(x+u*w,y+v*h,d),c,(j*.035,i*.035)))
            rows.append(row)
        grid("grain",rows)


def canopy():
    # 512x512 2x2 atlas of crisp lacy alpha-masked leaf clusters & fine protruding twigs:
    # Tiles 0,1,2: airy lacy clusters (~40% open sky perforations) for canopy margins & overhangs.
    # Tile 3: semi-dense interior leaf cluster (~18% tiny sky pinholes, NO solid oval core)
    # so the deep canopy stays authentically dark (~38% <10L globally) with lacy edges & pinholes.
    im = Image.new("RGBA",(512,512),(128,128,128,0))
    pen = ImageDraw.Draw(im)
    leaf_rng = random.Random(1107)
    for ty in range(2):
        for tx in range(2):
            cx, cy = tx*256 + 128, ty*256 + 128
            dense_tile = (tx == 1 and ty == 1)
            n_twigs = 28 if dense_tile else (18 if (tx + ty) % 2 == 0 else 15)
            for _ in range(n_twigs):
                a = leaf_rng.uniform(0, tau)
                s = leaf_rng.uniform(42, 114)
                x1, y1 = cx + s*cos(a), cy + s*sin(a)
                mx, my = cx + s*.52*cos(a + leaf_rng.uniform(-.22,.22)), cy + s*.52*sin(a + leaf_rng.uniform(-.22,.22))
                pen.line((cx, cy, mx, my, x1, y1), (78, 80, 74, 255), 2)
                for t_pos in (0.30, 0.56, 0.80, 1.0):
                    bx = cx + (x1 - cx)*t_pos + leaf_rng.uniform(-7, 7)
                    by = cy + (y1 - cy)*t_pos + leaf_rng.uniform(-7, 7)
                    n_leaves = 6 if dense_tile else (4 if t_pos < 0.9 else 5)
                    for _ in range(n_leaves):
                        la = a + leaf_rng.uniform(-1.35, 1.35)
                        ll = leaf_rng.uniform(8.5, 16.5) if dense_tile else leaf_rng.uniform(7.5, 15.0)
                        lw = ll * leaf_rng.uniform(0.30, 0.46)
                        lx = bx + cos(la)*leaf_rng.uniform(2, 10)
                        ly = by + sin(la)*leaf_rng.uniform(2, 10)
                        tone = int(leaf_rng.uniform(82, 178))
                        pts = []
                        for s_u, s_v in [(0,0),(.28,.85),(.52,1.0),(.76,.72),(1.0,0),(.76,-.72),(.52,-1.0),(.28,-.85)]:
                            px = lx + ll*s_u*cos(la) - lw*s_v*sin(la)
                            py = ly + ll*s_u*sin(la) + lw*s_v*cos(la)
                            pts.append((max(tx*256+1, min(tx*256+254, px)),
                                        max(ty*256+1, min(ty*256+254, py))))
                        pen.polygon(pts, (tone, int(min(255, tone*1.04)), int(tone*0.92), 255))
                if s > 84:
                    b = a + leaf_rng.uniform(-.42, .42)
                    tx2, ty2 = x1 + 16*cos(b), y1 + 16*sin(b)
                    pen.line((x1, y1,
                              max(tx*256+1, min(tx*256+254, tx2)),
                              max(ty*256+1, min(ty*256+254, ty2))), (96, 100, 88, 255), 1)
            n_inner = 135 if dense_tile else 42
            for _ in range(n_inner):
                a = leaf_rng.uniform(0, tau)
                r = leaf_rng.uniform(4, 78 if dense_tile else 62)
                lx, ly = cx + r*cos(a), cy + r*sin(a)
                la = leaf_rng.uniform(0, tau)
                ll = leaf_rng.uniform(9.5, 17.5) if dense_tile else leaf_rng.uniform(8.0, 14.5)
                lw = ll * 0.40
                tone = int(leaf_rng.uniform(74, 152))
                pts = []
                for s_u, s_v in [(0,0),(.32,.95),(.72,.80),(1.0,0),(.72,-.80),(.32,-.95)]:
                    px = lx + ll*s_u*cos(la) - lw*s_v*sin(la)
                    py = ly + ll*s_u*sin(la) + lw*s_v*cos(la)
                    pts.append((max(tx*256+1, min(tx*256+254, px)),
                                max(ty*256+1, min(ty*256+254, py))))
                pen.polygon(pts, (tone, int(min(255, tone*1.03)), int(tone*0.92), 255))
    im.save(TEX/"foliage.png")

    tile_idx = 0
    def tile_uv(dense=False):
        nonlocal tile_idx
        if dense:
            return ((0.5, 0.5), (1.0, 0.5), (1.0, 1.0), (0.5, 1.0))
        t = tile_idx % 3
        tile_idx += 1
        u0, v0 = (t % 2) * 0.5, (t // 2) * 0.5
        return ((u0, v0), (u0+0.5, v0), (u0+0.5, v0+0.5), (u0, v0+0.5))

    # Main canopy masses:
    # - Semi-dense dark interior cores matching the reference ~38% <10L pixel floor + subtle olive interior depth.
    # - Airy lacy alpha-masked leaf clusters strictly along outer margins/overhangs (left valley, crown, right clearing).
    for x,y,w,h,d,c,layers,dense in [
        # Left canopy interior core (dense dark with subtle olive depth) + lacy outer edge over misty valley
        (0,28,150,96,92,6,2,True),(102,14,132,108,90,6,2,True),(88,65,58,76,81,6,2,True),
        (150,74,68,66,83,6,2,True),(188,84,44,48,81,7,1,False),(132,22,112,108,52,6,2,True),
        (28,26,84,88,42,6,2,True),(74,-54,212,148,27,5,2,True),(160,46,78,82,31,6,2,True),
        (182,110,34,36,34,6,1,False),
        # Upper-center continuous lacy backlit dark-olive canopy framing top edge
        (238,10,46,44,49,14,1,False),(288,8,52,46,53,15,1,False),(342,12,50,46,54,14,1,False),
        (396,18,46,52,86,9,1,False),
        # Right canopy: uncovers gilded crown (x=356..412) while framing right red eyes & right clearing edge
        (434,64,42,48,89,6,1,False),(490,32,96,138,91,6,2,True),(474,124,58,58,95,6,2,True),
        (518,74,72,92,71,6,2,True),(596,144,72,68,54,6,2,True),(660,149,60,96,82,6,2,True),
        (486,-3,146,72,43,5,2,True),(512,80,86,100,38,6,2,True),(572,104,62,88,66,6,2,True),
        (456,90,46,68,59,6,2,True),(476,146,36,52,52,6,2,True),(598,-32,124,86,88,7,2,True),
        # Dense overhanging shelf just above right green clearing (lacy fringe hangs below)
        (524,158,36,24,44,6,2,True),(558,166,34,24,44,6,2,True),
    ]:
        for i in range(layers):
            a = rand(-.65,.65)
            k = rand(.78,1.02)
            ox,oy = rand(-.09,.09)*w,rand(-.08,.08)*h
            pts = [cast(x+ox+w*k*(u*cos(a)-v*sin(a)),y+oy+h*k*(u*sin(a)+v*cos(a)),d+i*3)
                   for u,v in [(-1,-1),(1,-1),(1,1),(-1,1)]]
            if c < 10:
                shade = [(5.2,5.6,4.5),(10.5,11.8,7.4)][min(i, 1)]
                quad(pts,[tint(shade,rand(.86,1.15)*(.74 if i and j<2 else 1))
                          for j in range(4)],"foliage",uv=tile_uv(dense=(dense and i==0)))
            else:
                quad(pts,[tint((c, c+1.5, int(c*.52)), rand(.82, 1.15)) for _ in range(4)],"foliage",uv=tile_uv(False))

    # Delicate lacy leaf-card clusters along canopy openings + subtle dark-olive interior depth.
    for x,y,w,h,d,c in [
            # Organic backlit dark-olive framing across top edge.
            (204,34,30,24,46,(9,10,5.5)),(250,42,32,22,48,(11,12,6.5)),
            (288,46,30,20,44,(12,13,7)),(326,38,32,22,43,(13,15,7.5)),
            (366,46,30,24,42,(15,17,8.5)),(404,44,24,26,44,(11,12,6.5)),
            (246,52,22,16,47,(15,17,8)),(282,60,24,14,46,(17,19,9)),
            (322,58,22,14,45,(16,18,8.5)),(350,66,18,12,45,(13,14,7)),
            (436,36,28,26,45,(9,10,5.5)),(480,28,34,26,46,(9,10,5.5)),
            (536,34,38,28,46,(10,11,6.5)),(586,42,36,26,47,(11,12,6.5)),
            # Airy lacy sprays strictly edging the misty valley & bokeh behind left statue.
            (172,138,22,20,38,(5.5,6,4.5)),(202,126,24,20,39,(5.5,6,4.5)),
            (228,104,22,22,41,(6,6.5,4.8)),(238,84,20,20,42,(7.5,8.5,5.2)),
            (150,124,22,18,40,(5,5.5,4.2)),(42,86,28,22,47,(6,6.5,5.2)),
            (84,111,22,28,41,(5.5,6,4.8)),
            # Lacy right canopy perimeter: crisp leaves edge crown, red eyes, and right green clearing.
            (418,92,18,22,42,(6,6.5,4.8)),(436,122,20,24,41,(5.5,6,4.5)),
            (450,156,26,24,36,(4.8,5.2,4.2)),(474,174,24,22,40,(5.5,6,4.5)),
            (516,170,26,22,39,(5.5,6,4.5)),(556,178,28,22,42,(5.5,6,4.5)),
            (592,186,28,22,44,(5.5,6,4.5)),(600,58,24,18,47,(10,11,6.5)),
            # Subtle dark-olive interior leaf highlights (right canopy p95 ~17-20).
            (490,82,36,32,42,(10.5,12,7)),(544,74,38,32,42,(11,12.5,7.5)),
            (524,126,36,30,42,(9,10,6)),(104,68,34,28,42,(8.5,9,6.5)),
            (54,48,34,28,42,(8,8.5,6)),
            # v15: dense dark leaf clusters wrapped around the left red eye and branch.
            (134,101,22,10,37,(5,5.5,4.2)),(168,103,20,10,36,(5,5.5,4.2)),
            (150,134,24,14,38,(5.2,5.6,4.4)),(124,128,16,14,38,(5,5.5,4.2)),
            (176,130,18,14,36,(5.5,6,4.5)),(196,118,22,18,35,(5.5,6,4.5)),
            (214,104,20,18,36,(6,6.5,4.8)),(232,114,18,16,35,(6,6.5,4.8)),
            (206,140,20,14,35,(5.5,6,4.5)),(240,128,16,14,36,(6,6.5,4.8)),
            (110,136,18,14,38,(5,5.5,4.2))]:
        pts = [cast(x+w*u,y+h*v,d) for u,v in [(-1,-1),(1,-1),(1,1),(-1,1)]]
        quad(pts,[tint(c,k) for k in (.76,.86,1.22,.96)],"foliage",uv=tile_uv(False))

    # Fine detached protruding leaves & twig silhouettes edging every mist/crown opening.
    edge_rng = random.Random(62)
    for a,b,w,h,count in [(186,144,24,18,44),(224,120,26,18,40),(248,92,16,18,26),(160,120,26,16,30),
                          (386,62,24,18,24),(414,104,16,22,18),(444,148,18,18,18),
                          (484,184,20,16,16),(548,180,18,14,14),(594,74,24,18,14)]:
        for _ in range(count):
            x,y = a+edge_rng.uniform(-w,w),b+edge_rng.uniform(-h,h)
            r = edge_rng.uniform(1.5,3.2)
            angle = edge_rng.uniform(0,pi)
            rows = []
            for v in (-1,-.45,.36,1):
                row = []
                for u in (-.55,0,.55):
                    s = u*(1-v*v)
                    p = cast(x+r*(s*cos(angle)-v*sin(angle)),y+r*(s*sin(angle)+v*cos(angle)),39)
                    row.append((p,tint((9,10,6),1+.50*u+.30*v),(.1*u,.06*v)))
                rows.append(row)
            grid("grain",rows)

    # Diagonal branch against the far-right opening, with a clearer dimly-lit upper rim.
    tube([(568,122,63,18,.58),(601,98,63,12,.76),(621,87,63,10,1.08),
          (650,58,63,14,.88),(677,12,63,26,.76)],(12,13,10),12,1,-1.6,True)
    tube([(586,88,65,3.8,.62),(609,77,65,2.6,.82),(633,61,65,1.4,1.05)],(72,78,30),9)

    # v15: reference's red eyes are a soft, blurred crimson glow sunk inside dense
    # foliage. Smooth radial vertex falloff (no hard slit edges), set behind the
    # near leaf cards (d 36..47) so the foliage occludes parts of the glow.
    for x,y,slope,hw,hh,bars,amp in [(149,122,.25,11.5,4.2,5,1.25),(446,163.5,-.18,8.0,4.2,4,1.1)]:
        rows = []
        for i in range(11):
            row = []
            for j in range(19):
                u,v = (j-9)/9,(i-5)/5
                k = exp(-2.6*(u*u+v*v))
                bar = .62+.38*cos(tau*bars*u/2*.92)**2
                c = (10+88*amp*k*bar, 9+7*amp*k*bar, 9+15*amp*k*bar)
                row.append((cast(x+u*hw,y+slope*u*hw+v*hh,33),c,(j*.03,i*.03)))
            rows.append(row)
        grid("grain",rows)


def flowers():
    # Matte, dusty-violet woodland blossom clusters (no glossy white specular dots).
    for x,y,s,k,stem in [(116,239,.80,0.78,-11),(131,252,.58,0.74,-8),
                         (581,208,.78,.42,24),(571,224,.76,.40,30)]:  # v19: smaller, dimmer, stems lean down-right like reference F1/F2
        base = 273 if x<200 else 241
        tube([(x+stem*t,y+(base-y)*t,32,1.13-.49*sin(pi*t),.88)
              for t in (0,.21,.46,.83,1)],(29,28,21),7)
        for i,(cx,cy,w,h) in enumerate([(-5,-6,5.3,5.2),(5,-4,6.2,5.2),(-9,2,5.2,5.2),
                                        (10,6,5.2,6.0),(-2,2,5.2,5.2),(1,8,4.4,5.2)]):
            if x<200:
                if i == 5:
                    continue
                cx,cy = [(-4,-5),(7,-3),(-10,3),(12,7),(0,2)][i]
                if s<.7:
                    cy += 1.5
                    cx *= 1.13
                if i>=2:
                    tube([(x+s*cx,y+s*cy,31,.55,1),(x+stem*.32,y+13,33,.4,1)],
                         (24,22,17),6)
            else:
                if i in (2,4) or (s<.90 and i==5):
                    continue
                cx,cy = [(-3,-7),(4,-3),(0,0),(10,6),(0,0),(1,9)][i]
                w,h = .95*w,1.18*h
                tube([(x+s*cx,y+s*cy,31,.8,1),(x+stem*.47,y+15,33,.53,1)],
                     (20,19,21),6)
            rows = []
            for j in range(10):
                v = -cos(pi*j/9)
                row = []
                for u in np.linspace(-1,1,9):
                    px = cx+u*w*sin(pi*j/9)+v*sin(i*2+x)*1.4
                    py = cy+v*h+.12*cx+.13*u*w
                    if x<200:
                        px += .07*v*h+.08*u*w*v
                        py -= (.045+.09*v)*u*w+.07*h*u*u
                    z = 29-i*2.5+2*u*u+2*v*v
                    sky = max(0,.35*u-.75*v)
                    if x<200:
                        # Rich dark plum core with subtle matte dusty-violet top sheen.
                        matte_wrap = 0.14 + 0.56*max(0, -v*0.70 + 0.25) + 0.25*sky
                        base_color,light = (11,9,14),(44,36,48)
                        c = tuple(k*(a*(1-.30*v)+b*matte_wrap)*(1.06 if i<2 else .92)
                                  for a,b in zip(base_color,light))
                        # v15: bright warm-white rim on the upper edge, dark undersides.
                        rim = max(0,-v-.2)*(1+v)*2.4*(.55+.45*max(0,-u*.4+.6))
                        c = tuple(a*(1-.35*max(0,v))+b*rim*k for a,b in zip(c,(165,146,138)))
                    else:
                        matte_wrap = 0.14 + 0.50*max(0, -v*0.65 + 0.25) + 0.22*sky
                        base_color,light = (11,11,15),(34,31,39)
                        c = tuple(k*(a*(1-.30*v)+b*matte_wrap)*(1.06 if i<2 else .92)
                                  for a,b in zip(base_color,light))
                        rim = max(0,-v-.25)*(1+v)*2.2
                        c = tuple(a*(1-.3*max(0,v))+b*rim*k for a,b in zip(c,(105,98,102)))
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
