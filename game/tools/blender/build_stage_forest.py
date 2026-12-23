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
    ox,oy,depth,scale,angle = ((217,242,275,.77,-.177) if lean else (347,221,175,1,0))
    def point(u,v,d):
        x = ox + scale*(u*cos(angle)-v*sin(angle))
        y = oy + scale*(u*sin(angle)+v*cos(angle))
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
    petal = (y+9+1.3*np.sin(y*.104))%18-9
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
    relief += .21*wear+.055*grit+ornament*(.38*wear+.18*grit)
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
    gloss = reflection(.64,1.32,19)
    glint = reflection(-1.27,-.42,30)
    power = light*shadow*np.clip(.59+.43*diffuse+.71*gloss,.11,2.4)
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
    power += (gloss+.83*glint)*shadow*(light*.57+10+ornament*104)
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
                         (12+4*wear+18*ridge((x+2)%4-2,1)*ridge(x,25))*ridge(y+130,12),power)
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
    power += wet*(gloss**2+glint**2)*ornament*(21+26*(ax>87))
    for joint in (-85,-50,0,35):
        line = y-joint-1.5-1.23*np.sin(.055*x)*cos(joint*.08)
        if joint==35:
            line -= 3.45*ridge(x,17)
        power += wet*ridge(line,.73)*np.maximum(0,1.1+wear)*(6+.23*power)
    # Warm stone in half-light with pale, desaturated pinpoints.
    rgb = np.stack([power*.92+8,power*.98+5,power*.37+6],-1)
    rgb += spot(94,-18,18,89)[...,None]*[2,-2,1]
    rgb += np.maximum(power-109,0)[...,None]*[.07,.02,.30]
    if lean:
        rgb += spot(-41,4,53,70)[...,None]*[3,5,6]
    else:
        rgb += spot(-64,-111,18,29)[...,None]*[5,0,6]
        rgb += spot(72,7,13,46)[...,None]*[-2,2,7]
        rgb += spot(-35,14,44,70)[...,None]*[4,1,5]
    rgb += (wet*gleam)[...,None]*[.07,.04,.24]
    rgb = np.minimum(rgb, np.array([183,189,122])+.14*rgb)
    rgb[...,2] += .058*power
    save(name,rgb)

    def block(a,b,top,bottom):
        # Independently bevel each course. Gaps reveal the stone core.
        def divisions(x0,x1):
            return [x0,x0+.75,*np.linspace(x0+1.8,x1-1.8,ceil((x1-x0)/(2.28 if lean else 1.80))),x1-.75,x1]
        xs,ys = divisions(a+.38,b-.38),divisions(top+.43,bottom-.43)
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
                value = (.45-.39*erosion if not s else (.88-chip*.87 if s==1 else 1))
                # Vertex tint cannot exceed white. Lift the painted stone
                # itself at the broken upper arris instead of clipping it.
                if s==1 and (j==1 or i==1):
                    value *= 1+.46*cos(v*.67+u*.58)
                row.append((point(xx,yy,edge-z),tint(WHITE,value),(U,V)))
            rows.append(row)
        grid(name,rows)
        edges = [rows[0],rows[-1],[q[0] for q in rows],[q[-1] for q in rows]]
        for border in edges:
            far = [(Vector((p.x,p.y,depth+40)),(14,12,7),uv) for p,_,uv in border]
            grid("grain",[[(p,(24,22,11),uv) for p,_,uv in border],far])

    def backing(l,t,r,b):
        quad([point(u,v,39) for u,v in [(l,t),(r,t),(r,b),(l,b)]],(8,7,4))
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
    for a,b,t,h in [(-79,-48,-142,-85),(-48,2,-142,-114),(2,61,-142,-85)]:
        block(a,b,t,h)
        backing(a,t,b,h)
    # Return surfaces of the opening cast shade across the recessed lintel.
    quad([point(u,v,41) for u,v in [(-48,-116),(2,-116),(2,-85),(-48,-85)]],
         [(30,29,19),(33,34,19),(52,56,35),(47,48,36)],
         uv=((0,0),(.35,0),(.35,.32),(0,.32)))
    for u,offset in [(-48,5),(2,-7)]:
        quad([point(a,b,d) for a,b,d in [(u,-116,10),(u+offset,-116,39),
             (u+offset,-85,39),(u,-85,10)]],[(13,12,10),(21,20,16),(30,28,18),(16,15,9)])
    quad([point(u,v,z) for u,v,z in [(-48,-116,14),(2,-116,14),(-5,-114,39),(-43,-114,39)]],(23,22,10))



def grain():
    # Tile the stone grain in U. Reserve the lower half for fibrous bark,
    # with long fissures that wander along the length of a trunk.
    y,x = np.mgrid[0:1:512j,0:1:512j]
    fleck = noise(332,301)
    pores = noise(124,97)
    stone = 128+13*noise(17,16)+15*pores+18*fleck-37*np.maximum(0,pores-1)
    warp = .005*noise(17,7)+.002*noise(52,17)
    line = np.sin(tau*37*(x+warp))
    wood = 126+13*noise(54,19)+14*noise(158,68)+14*fleck
    wood += 19*line-31*np.maximum(0,line-.67)**.5
    wood += 16*np.sin(tau*13*(x+warp*2)+pores*.22)+15*pores
    save("grain", np.where(y<.5,stone,wood))


def tube(path, color, sides=12, depth_scale=1, light_angle=-1.2, bark=False):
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
                    col = tint(col,1+.19*sin(i*2.6+theta*3)+.16*cos(i+theta*6))
                uv = (j/sides+.021*sin(i*1.3+theta),.51+.48*i/(len(path)-1))
            else:
                uv = (j/sides,.01+.48*i/(len(path)-1))
            row.append((pos,col,uv))
        rows.append(row)
    grid("grain",rows)


def timber():
    # Shallow sag of the long upper pole. Two hangers pass behind
    # the fighter. The walkable timber spans X 234..372 at the centreline.
    tube([(x,81-.00019*(x-314)**2,33,4+.000012*(x-314)**2,
           .52+.61*exp(-((x-292)/142)**2)) for x in range(-46,699,24)],
         (25,23,21),12,1,-.7,True)
    for x,w in [(268,7.7),(351,9.9)]:
        tube([(x,78,24,w*.6,.83),(x,91,24,w*.52,.89),
              (x+.43,143,24,w*.54,.87),(x-.36,195,24,w*.55,.94),
              (x-.25,203,24,w*.8,.7)],(24,22,15),12,1,-2.25,True)
        for y in (81,84,196,199):
            tube([(x-w*.61,y+.6,23,1.3,.72),(x,y,16,1.45,.95),
                  (x+w*.61,y-.8,23,1.4,.65)],(24,22,18),8)
    rows = []
    for i,x in enumerate([234,236,248,269,301,320,350,368,371,372]):
        h = [14,15,14,13,13,14,15,17,18,17][i]
        k = .5 if i in (0,9) else 1
        row = []
        for j,(d,y,c) in enumerate([(19,198.4,(23,18,12)),(0,201,(20,15,11)),
                (-16,201,(17,13,11)),(-18,202,(15,12,10)),(-18,204,(13,10,8)),
                (-18,200+h,(9,8,7)),(-16,201+h,(7,5,5)),(19,201+h,(6,4,3)),
                (19,198.4,(10,8,6))]):
            if j>=3:
                y += .77*sin(.21*x+j*.5)+.38*cos(.39*x)
            # Ragged split ends stop at the surveyed top corners.
            cut = [2,0,2,0,1,4,2,1,2][j] if i in (0,9) else 0
            row.append(((x+cut*(1 if i==0 else -1),y,d),tint(c,1.23*k*rand(.64,1.37)),(j*.083,.51+.47*(x-234)/138)))
        rows.append(row)
    grid("grain",rows)
    for i in (0,-1):
        cap = rows[i]
        quad([cap[j][0] for j in (0,2,5,7)],(12,10,7))
    # Split fibres on the front of the plank.
    for x,y,length in [(234,206,39),(305,208,32),(371,213,-46),(370,205,-28)]:
        tube([(x+length*t,y+sin(7*t+x),-20,.85-.65*t,1)
              for t in (0,.23,.5,.75,1)],(34,30,17),7)
    # The runtime stepping branches have cylindrical cores. Wrap each
    # in tapering bark with an uneven underside and a fork at the root.
    for x,y,end,dy in [(168,259,222,-3),(436,259,391,-2)]:
        side = 1 if end>x else -1
        path = [(x-15*side,y+7,0,5,.6)]
        for t in (0,.12,.28,.45,.63,.82,1):
            # Keep bark around the thicker end of either oriented core.
            r = 4.5-.87*t
            path.append((x+(end-x)*t,y+t*dy+r-.55,-.65,r+.58,1+.19*sin(t*13)))
        path.extend([(end+side*3,y+dy+3.5,-1,3.8,.94),(end+side*6,y+dy+2,-1,.8,.75)])
        tube(path,(45,44,27),16,1,-.96 if side>0 else -2.18,True)
        tube([(x-10*side,y+8,-5,3,.7),(x+3*side,y+7,-5,1.9,1),
              (x+16*side,y+2,-6,1.3,1),(x+26*side,y,-6,.4,.75)],(61,55,32),9)


def stairs():
    # Rear joints, front joints and forward edges of the fan of stone ribs.
    rear = [185,208,238,285,335,383,422,448]
    front = [149,177,229,254,319,406,472,497]
    top = [279,281,282,283,282,283,278,274]
    bottom = [291,294,304,309,318,318,311,297]
    def place(i,t):
        return (rear[i]+(front[i]-rear[i])*t,top[i]+(bottom[i]-top[i])*t,102-t*65)
    def stone(i):
        return tint((52,60,51),[.44,.5,.56,.65,.89,.99,.86,.61][i])
    for i in range(len(rear)-1):
        for step in range(3):
            rows = []
            for v,dy,k in [(0,0,.15),(.47,-1,.73),(.79,-1,.93),(.94,-1,1.64),
                            (1,1,.31),(1,5,.11)]:
                t = (step+v)/3
                a,b = place(i,t),place(i+1,t)
                row = []
                for u in (0,.10,.37,.74,.9,1):
                    x,y,d = [l+(r-l)*u for l,r in zip(a,b)]
                    y += dy+1.9*sin(pi*u)+rand(-.34,.34)
                    c = tint(stone(i),k*rand(.68,1.14)*(.68+.15*step))
                    if v==1:
                        c = (c[0]*.65,c[1],c[2]*1.12)
                    if v==.94:
                        c = tint(c,.94+.21*cos(17*u+i+step*2))
                    if u==0 or u==1:
                        c = tint(c,.33)
                    row.append((cast(x,y,d),c,(x/44,.01+t*.47)))
                rows.append(row)
            grid("grain",rows)
    for i,w in enumerate([3.8,4.1,5.2,6.8,7.4,7.9,6.4,4]):
        rows = []
        for t,dy,k in [(0,-4,1.12),(.05,-5,1),(.46,-6,1),(.78,-6,.93),
                       (.83,-6,.88),(.85,-5,.31),(.94,6,.12)]:
            x,y,d = place(i,t)
            row = []
            for j,(f,h,factor) in enumerate([(-1,12,.19),(-1,1,.41),(-.84,0,1.38),
                                           (.82,0,1.02),(.98,1,.48),(1,13,.11)]):
                c = tint(stone(i),k*factor*rand(.87,1.08))
                row.append((cast(x+f*w*(.72+.47*t)+rand(-.43,.43),y+dy+h+rand(-.28,.28),d-2),c,(j*.08,.01+t*.47)))
            rows.append(row)
        grid("grain",rows)


PROFILE = [(140,297),(160,301),(220,317),(264,328),(304,330),(409,330),
           (454,325),(484,317),(515,312)]


def basin():
    # Undergrowth extends beyond the foot line into the dark foreground.
    y,x = np.mgrid[0:1:512j,0:1:512j]
    x,d = x*780-70,y*370-175
    soil = .77+.095*noise(14,11)+.088*noise(48,32)+.15*noise(260,210)
    pools = 1.09*bell(x,d,223,-3,98,55)+1.57*bell(x,d,477,6,53,46)
    pools += .75*bell(x,d,352,4,102,48)
    pools *= 1-.46*bell(x,d,162,-58,86,30)
    shade = 1-.48*bell(x,d,340,38,97,20)-.69*bell(x,d,135,7,28,33)
    soil = soil*shade*pools*(.75+.25*bell(x,d,202,4,150,61))
    save("moss",soil[...,None]*[56,59,24]+[6,6,6])
    rows = []
    for d in [-175,-125,-86,-60,-32,0,18,48,80,132,195]:
        row = []
        for x,y in [(-70,297),*PROFILE,(710,312)]:
            y += max(0,-d-40)*.19+max(0,d-48)*.44
            row.append(((x,y,d),WHITE,((x+70)/780,(d+175)/370)))
        rows.append(row)
    grid("moss",rows)
    for x0,x1,h,color in [(-90,92,209,(34,32,18)),(78,140,273,(55,56,32)),
                          (515,765,241,(22,21,15))]:
        # Moss cap meets the exact raised collision profile, with a ragged
        # lip in front of the play plane and dark vertical cut below it.
        rows = []
        for d,dy,k in [(26,6,.21),(18,1,.45),(10,0,.88),(0,0,1),(-10,0,.74),
                       (-14,2,.42),(-16,7,.15),(-12,35,.09),(-27,146,.07)]:
            row = []
            for i in range(25):
                x = x0+(x1-x0)*i/24
                u = x+rand(-2,2) if abs(d)>12 else x
                v = h+dy+(rand(-1.8,1.8) if abs(d)>12 else 0)
                if x0==515 and d!=0:
                    v += 1.8*cos(x*.087)+.9*sin(x*.16)
                col = tint(color,k*rand(.49,1.25))
                if dy>2:
                    col = tint((14,11,13),.61+rand(-.2,.3))
                row.append(((u,v,d),col,(x/82,.25+d/135)))
            rows.append(row)
        grid("grain",rows)
        for x,i in [(x0,0),(x1,-1)]:
            grid("grain",[[(row[i][0],(11,9,10),row[i][2]),
                           ((x,416,row[i][0][2]),(6,4,8),row[i][2])] for row in rows[:7]])
    # Broken lips of rock follow the risers. Vary the overhang along each
    # fracture, leaving the crossing at the play plane unchanged.
    for x,y,d,side,profile in [
            (92,209,-14,-1,[(18,-1),(5,2),(1,6),(3,17),(-1,25),(0,54),(7,62)]),
            (140,273,-9,-1,[(26,-2),(6,-2),(0,2),(2,9),(-1,13),(4,28)]),
            (515,241,-14,1,[(34,-1),(9,-1),(4,3),(-1,12),(2,16),(0,28),(2,69)])]:
        rows = []
        for i,(u,v) in enumerate(profile):
            row = []
            for j,(dx,z,c) in enumerate([(6,7,(22,20,16)),(0,0,(45,43,39)),(3,-3,(20,19,21)),
                                          (13,-4,(11,10,11)),(37,-5,(9,8,9))]):
                f = .77+.23*cos(i*2.7+j)
                if i<=1 and x==140:
                    f *= 1.55
                if x==92:
                    f *= 1.68
                if i>3:
                    f *= .56
                row.append((cast(x+side*(u+dx),y+v,d+z),tint(c,f),(.12*j,.062*i)))
            rows.append(row)
        grid("grain",rows)
    # Exposed roots across the edge of the steps.
    for path in [[(125,272,6),(144,285,3),(154,295,-4),(155,300,-6),(153,306,-10),(158,311,-14),(171,317,-19)],
                 [(148,295,1),(156,300,1),(167,301,-2),(183,307,-3)],
                 [(154,289,9),(166,292,8),(178,294,8),(192,294,7),(201,297,6),(212,298,6),
                  (219,304,5),(228,309,4),(239,310,4),(247,313,5),(269,317,3)],
                 [(159,288,7),(167,285,6),(175,281,4),(180,281,3),(186,285,2),(198,288,1)],
                 [(194,295,6),(201,298,3),(211,301,2),(222,302,1),(230,306,0),(243,307,0)],
                 [(444,298,10),(445,303,7),(450,307,3),(452,312,1),(455,323,0)],
                 [(454,314,1),(448,317,0),(445,321,-1),(433,323,-2),(420,323,-2),(408,326,-5),
                  (402,331,-7),(403,333,-9),(396,336,-12),(380,338,-18)],
                 [(411,326,-6),(404,325,-6),(399,322,-4),(391,321,-2),(384,322,-2)],
                 [(402,331,-9),(398,331,-9),(394,334,-10),(389,334,-12)],
                 [(229,307,2),(236,310,1),(242,303,1),(248,302,1),(251,309,0),(262,313,-1)]]:
        width = 2.23 if path[0][0]<300 else 2.85
        if path[0][0] in (411,402,229,159,194):
            width = 1.46
        # Round the corners of the sweep, including its contact shadow.
        smooth = [path[0]]
        for a,b in zip(path,path[1:]):
            smooth.extend(tuple(u+t*(v-u) for u,v in zip(a,b)) for t in (.21,.79))
        smooth.append(path[-1])
        for under in [True,False]:
            tube([(x,y+under*2,d+under*2,width*(1-.92*i/(len(smooth)-1))*(1+.28*under+.17*sin(i*1.3)),.94+.26*cos(i))
                  for i,(x,y,d) in enumerate(smooth)], (9,8,7) if under else (46,45,39),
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
                c = tuple(.53*a+b*exp(-((p.y-265)/79)**2) for a,b in zip(c,(24,20,19)))
            if rim:
                glint = max(0,cos(theta)*rim)**4*(.6 if i==1 else 1 if i==2 else .28 if i==3 else .06)
                c = tuple(a+b*glint*rand(.66,1.12) for a,b in zip(c,(34,34,34)))
            if d < -80 and i==1:
                c = tint(c,1.57)
            if d in (309,347):
                c = tint(c,.94+.26*sin(theta*3+i*2.5))
                if d==309:
                    c = tuple(a+b*exp(-((v-.14)/.54)**2) for a,b in zip(c,(19,17,13)))
                uv = (p.x/104,.02+.45*i/6)
            else:
                uv = (j/5 if d>270 else j/12,.01+i/14)
            row.append((p,c,uv))
        rows.append(row)
    grid("grain",rows)


def background():
    v,u = np.mgrid[-90:430:512j,-135:775:512j]
    haze = 1+.13*noise(27,17)+.08*noise(7,6)+.071*noise(55,61)
    color = np.full((512,512,3),[10.,9.,10.])
    for a,b,w,h,col in [(280,36,91,83,[12,13,5]),(232,160,71,69,[68,61,46]),
                        (152,191,50,60,[46,47,27]),(492,209,56,70,[95,114,55]),
                        (317,138,32,53,[34,44,18]),(65,166,60,40,[44,47,51]),
                        (520,182,21,31,[24,25,17]),(619,70,38,33,[46,46,23])]:
        color += bell(u,v,a,b,w,h)[...,None]*col
    for a,b,k in [(223,148,1.88),(237,146,.65),(514,191,.39),(491,206,.42),
                  (239,124,.88),(211,139,.64),(227,130,.72)]:
        color += k*(bell(u,v,a,b,2.4,3.1)+.26*bell(u,v,a,b+5,4,25))[...,None]*[55,53,34]
    color *= (1-.65*bell(u,v,317,117,30,39)-.38*bell(u,v,233,137,21,32))[...,None]
    color *= (1-.51*bell(u,v,526,238,17,27))[...,None]
    color *= (1-.22*bell(u,v,520,182,28,29))[...,None]
    save("haze",color*haze[...,None])
    quad([cast(x,y,545) for x,y in [(-135,-90),(775,-90),(775,430),(-135,430)]],
         WHITE,"haze")
    for b in [(57,195,347,45,91,(34,32,37),.54),(106,245,309,36,82,(57,56,59),1),
              (580,257,295,48,97,(35,34,24)),(494,294,286,48,49,(50,53,30)),
              (485,307,83,26,41,(66,73,71),1),(501,304,54,27,36,(37,41,27)),
              (168,293,113,32,17,(42,38,26)),(539,337,-86,30,16,(27,27,27),-.71),
              (501,345,-91,23,13,(29,28,27),-.75),(479,350,-97,15,12,(32,31,30),-.78)]:
        boulder(*b)
    # Overlapping scree breaks up the cool mist behind the left trunks.
    for x,y,d,w,h in [(43,153,302,15,44),(63,165,294,17,33),(39,183,270,25,18),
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
                rough = .88+.21*cos(j*3.7+x)+.23*sin(i*2.3-j*4.5)
                fog = exp(-((v-171)/17)**2)
                c = tint((24+12*fog,23+16*fog,26+16*fog),rough*(1-.35*t))
                if x>100:
                    c = tuple(a+b*t for a,b in zip(c,(22,19,15)))
                row.append((p,c,(a/51,.02+.47*t)))
            rows.append(row)
        grid("grain",rows)
    for x,w,d,slant,c in [(18,10,155,-37,(14,12,16)),(78,11,119,-66,(16,13,15)),
                         (161,9,119,-9,(49,52,34)),(262,11,104,8,(61,63,42)),
                         (463,10,210,-4,(52,53,29)),(514,9.5,132,53,(30,30,23)),
                         (592,15,195,76,(21,19,19))]:
        tube([(x-slant*t+2*sin(6*t)+(1.2*sin(11*t) if x==514 else 0),294-349*t,d,w*width,k)
              for t,width,k in [(0,1.93,.53),(.04,1.09,.72),(.11,.98,.81),(.17,.91,.78),
                                (.24,1,.94),(.33,1,1),(.46,.92,1.13),(.56,.94,.91),
                                (.62,1.05,.64),(.66,1.13,.26),(.7,1.22,.15),(.83,1.34,.19),(1,1.69,.46)]],c,18,1,-1.54,True)
    for path in [[(84,227,11),(96,181,11),(110,154,14),(129,127,12),(154,66,19),(176,-43,32)],
                 [(106,151,6),(134,157,4),(153,156,3),(166,160,2),(187,167,.75)],
                 [(481,166,11),(459,122,16),(444,45,23),(431,-30,32)]]:
        tube([(x,y,74,w,1) for x,y,w in path],(12,10,12),9)
    for x,y,d,w,h,rim in [(67,240,-9,20,26,.75),(93,247,-8,8,22,1.),
                          (114,298,-5,24,22,.53),(535,282,-6,23,32,-.8),
                          (559,279,-7,33,31,-.52),(497,288,28,14,24,-1)]:
        boulder(x,y,d,w,h,(25,23,25),rim)
    # Two out-of-focus lights peeping through the right canopy.
    for x,y,d,w,h,shade in [(629,99,36,10,8,(121,113,99)),
                             (614,99,35,7,6,(76,72,67))]:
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
    for _ in range(42):
        a = rand(0,tau)
        s = rand(50,109)
        x,y = 128+s*cos(a),128+s*sin(a)
        pen.line((128,128,x,y),(92,92,92,255),3)
        for j in range(14):
            b = rand(0,tau)
            l = rand(0,18)
            u,v = x+cos(b)*l,y+sin(b)*l
            r = rand(3,7.7)
            k = int(rand(95,174))
            pen.polygon([(u+r*(cos(b)*cos(t)-.61*sin(b)*sin(t)),
                          v+r*(sin(b)*cos(t)+.61*cos(b)*sin(t))) for t in np.arange(0,tau,.7)],
                        (k,k,k,255))
        if s>91:
            b = a+.52*sin(a*4)
            pen.polygon([(x,y),(x+7*cos(b)-2*sin(b),y+7*sin(b)+2*cos(b)),
                         (x+23*cos(b),y+23*sin(b))],(170,170,170,255))
    pen.ellipse((68,68,188,188),(128,128,128,255))
    im.save(TEX/"foliage.png")
    for x,y,w,h,d,c in [
        (0,29,152,97,92,10),(103,13,133,112,90,11),(85,68,62,84,81,10),
        (160,81,77,88,83,11),(197,94,56,64,81,10),(134,22,115,113,52,10),
        (34,28,83,108,42,11),(74,-54,214,150,27,10),(163,46,83,88,31,10),
        (176,122,45,46,32,10),(243,11,58,65,49,15),(299,9,71,65,55,16),
        (393,20,51,69,96,11),(427,66,42,49,89,10),(481,34,98,145,91,11),(469,122,60,65,95,10),
        (522,74,108,119,71,11),(596,139,92,78,54,10),(649,123,76,142,82,11),
        (482,1,167,89,43,10),(519,83,115,108,38,11),(576,92,134,111,66,10),
        (444,82,42,73,59,10),(475,143,37,60,52,11),(587,-39,135,87,88,12)]:
        for i in range(3):
            a = rand(-.5,.5)
            k = rand(.75,1.04)
            ox,oy = rand(-.11,.11)*w,rand(-.1,.1)*h
            pts = [cast(x+ox+w*k*(u*cos(a)-v*sin(a)),y+oy+h*k*(u*sin(a)+v*cos(a)),d+i*3)
                   for u,v in [(-1,-1),(1,-1),(1,1),(-1,1)]]
            if c<15:
                # Olive scattered light on the rear sprays, cool on the front.
                shade = [(7,7,7),(10,10,8),(16,17,11)][i]
                quad(pts,[tint(shade,rand(.84,1.13)*(.56 if i and j<2 else 1))
                          for j in range(4)],"foliage")
            else:
                quad(pts,(c,c,10),"foliage")
    # Recessed shade behind the leaves by the red glints.
    for x,y,w,h in [(151,105,53,26),(451,128,38,35),(580,123,65,34)]:
        pts = [cast(x+w*u,y+h*v,35) for u,v in [(-1,-1),(1,-1),(1,1),(-1,1)]]
        quad(pts,(10,9,10),"foliage")
    for x,y,sign in [(149,122,1),(450,165,-1)]:
        tube([(x+sign*i,y+.3*i,27,4.1,1) for i in (-9,9)],(32,5,12),8)
        for i in (-7,-2,3):
            tube([(x+sign*i,y+.3*i-3,21,1.6,1),(x+sign*i-.7,y+.3*i+4,21,1.5,.5)],
                 (84 if sign>0 else 90,6,22),7)


def flowers():
    for x,y,s in [(117,233,1.25),(131,249,.96),(581,209,1.12),(563,221,.86),
                  (112,246,.71),(128,239,.65)]:
        k = (1.03 if s>.9 else .42) if x<200 else .32
        tube([(x-13*s,y+45*s,31,1.7,.72),(x-7*s,y+24*s,31,1.13,1),
              (x-5*s,y+11*s,31,1.31,1),(x,y,31,1,1)],(36,33,20),7)
        # Fold each petal around a raised midrib and curl its tip down.
        # The rear lobes catch sky light, the forward lobes shade the throat.
        for i,(a,length,droop) in enumerate([(-2.22,10,2),(-.76,11,3),(-3.12,9,5),(.13,10,6),(1.31,8,5)]):
            rows = []
            for t,w,rim in [(0,.3,.52),(.32,2.7,1),(.59,3.5,1.35),(.83,3,1),(1,.46,.38)]:
                row = []
                for j,u in enumerate([-1,-.7,0,.7,1]):
                    edge = u*u
                    r = t*length
                    px = r*cos(a)-w*u*sin(a)
                    py = r*sin(a)*.62+w*u*cos(a)+droop*t*t-2.4*sin(t*pi)-edge*1.25
                    py += px*.31*sin(x*.18)+sin(2*a+x)*t*2
                    z = 27-i*3-2*sin(pi*t)+2.1*edge
                    c = tint((33,22,44),k*rim*(.33+.31*edge+.15*sin(a)))
                    if j==(0 if cos(a)>0 else 4):
                        c = tint((169,158,184),k*rim*(1.08 if i<2 else .74))
                    row.append((cast(x+s*px,y+s*py,z),c,(j*.06,.45*t)))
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
