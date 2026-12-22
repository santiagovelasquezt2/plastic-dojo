"""Snap-fit toy parts. Hats share the head origin. Only PlayerColor takes a team tint."""
from forms import *
import numpy as np

team=mat('PlayerColor','2FC44F',.245,coat=.43)
ink=mat('Indigo enamel','182134',.26,coat=.35)
rubber=mat('Socket','302537',.34)
skin_tone='FFB574'
peach=mat('Apricot vinyl',skin_tone,.32,coat=.18)
ear=mat('Warm blush','E97756',.32)
cream=mat('Ivory tape','FFF0C8',.29,coat=.22)
gold=mat('Butter brass','FFBB40',.24,.53,.3)
black=mat('Black plum','201932',.22,coat=.36)
chestnut=mat('Plum highlights','432442',.25,coat=.38)
red=mat('Vermilion silk','E3392E',.265,coat=.31)
darkred=mat('Raspberry piping','8F223A',.305)
straw=mat('Honey cane','E99C36',.41,coat=.2)
straw2=mat('Split cane','FFCF67',.35)
blue=mat('Cobalt ribbon','2E86F5',.25,coat=.32)
yellow=mat('Marigold ribbon','F5C724',.26,coat=.4)
def save(name):
    obj=finish(name)
    if team.name in obj.data.materials:
        # The gameplay loader overrides the entire mesh with one ShaderMaterial.
        # White permits the player tint. Colored vertices retain their pad print.
        mesh=obj.data
        colors=mesh.color_attributes.new(name='Enamel', type='FLOAT_COLOR', domain='CORNER')
        palette=[]
        for i,m in enumerate(list(mesh.materials)):
            if m==team:
                palette.append((1,1,1,1))
            else:
                inp=m.node_tree.nodes['Principled BSDF'].inputs
                palette.append(tuple(inp['Base Color'].default_value))
                white=m.copy()
                white.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(1,1,1,1)
                white.diffuse_color=(1,1,1,1)
                mesh.materials[i]=white
        for face in mesh.polygons:
            for loop in face.loop_indices:
                colors.data[loop].color=palette[face.material_index]
    export('fighter_parts',name)

def print_face():
    w,h=2048,768
    x,y=np.meshgrid(((np.arange(w)+.5)/w-.5)*tau,((np.arange(h)+.5)/h-.5)*.4)
    pixels=np.zeros((h,w,4),dtype=np.float32)
    pixels[:]=linear(skin_tone)
    def oval(cx,cy,a,b,col,t=0):
        xx=x-cx
        yy=y-cy-t*xx
        pixels[(xx/a)**2+(yy/b)**2<1]=linear(col)
    def polygon(points,col):
        mask=np.zeros_like(x,dtype=bool)
        for (a,b),(c,d) in zip(points,points[1:]+points[:1]):
            if b!=d:
                mask^=((y>b)!=(y>d))&(x<a+(c-a)*(y-b)/(d-b))
        pixels[mask]=linear(col)
    for s in [-1,1]:
        oval(.93*s,-.057,.235,.017,'FA7959',.015*s)
        for j in range(2):
            oval((.88+j*.096)*s,-.056,.027,.008,'FFB987',.047*s)
        oval(.605*s,-.0005,.309,.043,'311A2F',.041*s)
        oval(.605*s,-.004,.274,.039,'FFF6DE',.041*s)
        oval(.534*s,-.006,.172,.037,'2A172B')
        oval(.539*s,-.017,.128,.023,'A44728')
        oval(.522*s,-.003,.12,.028,'231428')
        oval(.532*s-.07,.008,.057,.0107,'FFFFFF')
        oval(.55*s+.055,-.019,.026,.0048,'FFDA89')
        polygon([(s*a,b) for a,b in [(.254,.023),(.312,.017),(.866,.046),(.998,.045),(.892,.059),(.361,.034)]],'251528')
        polygon([(s*a,b) for a,b in [(.187,.047),(.249,.035),(.84,.072),(1.098,.063),(.853,.094),(.67,.094),(.257,.062)]],'26162C')
        polygon([(s*a,b) for a,b in [(.28,.017),(.345,.014),(.84,.040),(.968,.042),(.882,.055),(.45,.035)]],'2C1626')
    polygon([(-.40,-.077),(-.24,-.082),(.035,-.081),(.31,-.069),(.465,-.056),(.393,-.082),(.232,-.098),(-.008,-.102),(-.261,-.094)],'431831')
    polygon([(-.213,-.087),(.058,-.086),(.355,-.071),(.262,-.085),(.075,-.093),(-.102,-.092)],'FFF9DE')
    oval(.448,-.059,.056,.005,'44182B',-.05)
    oval(.021,-.114,.116,.0033,'D46747')
    img=bpy.data.images.new('Tiger grin',width=w,height=h,alpha=False)
    img.pixels.foreach_set(pixels.ravel())
    path=HERE/'tiger_grin.png'
    img.filepath_raw=str(path)
    img.file_format='PNG'
    img.save()
    img.pack()
    path.unlink()
    m=mat('Pad printed face','FFFFFF',.36,coat=.15)
    tree=m.node_tree
    tex=tree.nodes.new('ShaderNodeTexImage')
    tex.image=img
    tree.links.new(tex.outputs['Color'],tree.nodes['Principled BSDF'].inputs['Base Color'])
    return m

def head():
    lathe(print_face(),(0,0,0),[(-.199,.035,.041,.033),(-.193,.085,.079,.028),
        (-.177,.126,.125,.019),(-.149,.155,.161,.01),(-.11,.178,.185,.004),
        (-.066,.19,.195),(-.02,.196,.2),(.047,.195,.198),(.104,.181,.189),
        (.149,.148,.156),(.176,.107,.119),(.194,.062),(.2,.022)],64,printed=True)
    for s in [-1,1]:
        ball(peach,(-.018,-.033,s*.192),(.039,.052,.028),20)
        ball(ear,(-.014,-.033,s*.212),(.021,.032,.011))
        ball(peach,(.001,-.045,s*.217),(.011,.013,.008))
    ball(peach,(.188,-.039,0),(.023,.021,.025),24)
    save('head')

def cap(m):
    rings=[]
    for j,(h,r) in enumerate([(.11,.157),(.115,.206),(.143,.212),(.181,.201),(.209,.158),(.225,.108),(.231,.035)]):
        rings.append([(-.009+r*c,h-(1-c)*(.1,.101,.072,.047,.018,.005,0)[j],r*s)
                      for c,s in circle(48)])
    skin(m,rings)
def hats():
    cap(black)
    # Curved, fluted locks sweep back from the hairline.
    for i in [-2,-1,0,1,2]:
        z=i*.061
        h=.194-.014*abs(i)
        tube(black,[(.106,h-.081,z),(.083,h-.013,z),(.041,h+.042,z*1.14),
             (-.024,h+.105-.017*abs(i),z*1.33),(-.105,h+.145-.034*abs(i),z*1.57)],
             [.054,.069,.061,.03,.002],12)
        tube(black,[(-.016,.108,z),(-.079,.161,z),(-.18,.217,z*1.18),
                    (-.274,.254-.04*abs(i),z*1.45)],[.082,.083,.059,.002],12)
    for s in [-1,1]:
        for j in range(3):
            z=s*(.158-.019*j)
            tube(black,[(.075-.054*j,.102-.04*j,z),(-.017-.058*j,.103-.043*j,z*1.1),
                        (-.15-.065*j,.131-.061*j,z*1.29)],[.053,.066,.002],12)
        tube(black,[(.103,.139,s*.117),(.117,.113,s*.096),(.139,.061,s*.12)],[.046,.034,.002])
    tube(black,[(.08,.174,-.045),(.17,.151,.006),(.199,.093,.052)],[.055,.043,.002])
    save('hat_p1_spiky')
    cap(black)
    lathe(straw,(0,0,0),[(.125,.094),(.104,.32),(.112,.34),(.122,.34),(.285,.051),(.295,.022)],48)
    hoop(blue,(0,.116,0),.338,.009,n=48)
    for j in range(1,13):
        r=.341-.023*j
        hoop(straw2,(0,.122+(.34-r)*.564,0),r,.0036,n=48,k=6)
    for c,s in circle(32):
        cylinder(straw2,(c*.045,.29,s*.045),(c*.338,.122,s*.338),.0038,6)
    band(blue,.288,.055,.022)
    ball(gold,(0,.304,0),(.033,.019,.033))
    save('hat_p2_conical')
    cap(chestnut)
    for i in [-1,1]:
        ball(black,(-.071,.111,.098*i),(.121,.104,.091),24)
        tube(chestnut,[(.041,.168,.119*i),(.105,.113,.144*i),(.043,.027,.19*i),
              (.02,-.093,.18*i)],[.057,.047,.032,.006],14)
        tube(yellow,[(-.118,.197,0),(-.18,.159,.062*i),(-.242,.21,.142*i)],
             [.03,.034,.004],10,.52)
    ball(chestnut,(-.078,.271,0),(.118,.107,.118),32)
    for j in range(7):
        a=tau*j/7
        ball(chestnut,(-.078+.067*cos(a),.266,.067*sin(a)),(.056,.093,.056))
    band(yellow,.195,.114,.027,(-.077,0,0))
    cylinder(gold,(-.098,.186,-.181),(-.098,.262,.182),.008,12)
    ball(red,(-.098,.262,.182),.027)
    ball(gold,(-.098,.268,.202),.013)
    save('hat_p3_bun')
    cap(black)
    lathe(red,(-.009,0,0),[(.097,.2),(.1,.219),(.106,.224),(.159,.221),(.165,.209)],48,rot(0))
    for h,r in [(.107,.223),(.155,.221)]:
        hoop(darkred,Y*h-X*.009,r,.003,None,48)
    ball(red,(-.205,.081,0),(.052,.046,.064))
    for s in [-1,1]:
        tube(red,[(-.21,.086,0),(-.289,.119+s*.039,.042*s),(-.397,.123+.064*s,.048*s),
             (-.483,.135+.078*s,.065*s),(-.547+.043*s,.184+.102*s,.081*s)],
             [.024,.033,.032,.029,.023],10,1.38)
    cylinder(gold,(.195,.13,0),(.221,.13,0),.024,20,bevel=.003)
    save('hat_p4_headband')

def joint(y,r):
    ball(rubber,(0,y,0),r,20)
    for s in [-1,1]:
        cylinder(ink,(0,y,.75*r*s),(0,y,1.022*r*s),r*.623,18,bevel=r*.11)
        cylinder(gold,(0,y,.984*r*s),(0,y,1.064*r*s),r*.32,12,bevel=r*.07)

def body():
    lathe(team,(0,0,0),[(-.183,.092,.131),(-.171,.111,.152),(-.139,.105,.144),
        (-.094,.094,.133),(-.04,.112,.152),(.041,.129,.172),(.105,.125,.177),
        (.135,.102,.158),(.153,.084,.111),(.157,.071,.077)],32,power=.83)
    band(ink,.155,.089,.024)
    ball(peach,(0,.167,0),(.071,.055,.071),20)
    for s in [-1,1]:
        cylinder(rubber,(0,.094,.128*s),(0,.094,.178*s),.069,24,bevel=.01)
        cylinder(gold,(0,.094,.16*s),(0,.094,.171*s),.071,24,bevel=.002)
        for j in range(2):
            tube(team,[(-.06,-.06-j*.034,.104*s),(.019,-.077-j*.03,.138*s),
                    (.081,-.105-j*.03,.071*s)],[.004,.013,.004],10)
    # Crossing lapels and welt follow the barrel of the chest.
    for s in [-1,1]:
        path=[(-.038,.149,.094*s),(.055,.14,.093*s),(.102,.104,.068*s),
              (.131,.04,.016*s),(.126,.008,-.015*s)]
        if s>0:
            path.extend([(.102,-.052,-.07),(.057,-.119,-.124)])
        tube(ink,path,.029,12,.74)
        tube(cream,[(a+.015,b,c+.005*s) for a,b,c in path],.012,10)
    for y in [-.04,-.079]:
        cylinder(gold,(.1,y,.038),(.118,y,.038),.011,12,bevel=.003)
    save('torso')
    lathe(ink,(0,0,0),[(-.095,.064,.094),(-.08,.087,.13),(-.032,.105,.148),
         (.037,.103,.145),(.074,.09,.134),(.101,.072,.098)],28,power=.77)
    for s in [-1,1]:
        ball(rubber,(0,-.052,.086*s),(.063,.061,.063),20)
    lathe(black,(0,0,0),[(.015,.109,.148),(.022,.12,.156),(.09,.116,.155),(.099,.101,.143)],32,power=.82)
    for y in [.028,.079]:
        lathe(gold,(0,0,0),[(y,.12,.158),(y+.008,.12,.158)],32,power=.82)
    for s in [-1,1]:
        box(ink,(.122,-.027,.059*s),(.033,.158,.058),.01,rot(-32*s,'X'))
        box(gold,(.123,-.077,.09*s),(.034,.015,.059),.004,rot(-32*s,'X'))
    box(black,(.134,.047,0),(.062,.077,.083),.02,rot(19,'X'))
    box(gold,(.167,.048,0),(.012,.043,.043),.005,rot(45,'X'))
    band(ink,.109,.084,.058)
    save('pelvis')

def limbs():
    joint(.091,.056)
    joint(-.103,.042)
    lathe(team,(0,0,0),[(-.083,.041),(-.073,.063),(-.038,.061),(-.019,.068),
              (.003,.066),(.017,.063),(.038,.072),(.066,.066),(.08,.054)],24)
    band(ink,-.065,.067,.035)
    band(gold,-.051,.068,.009)
    band(team,.038,.073,.01)
    save('upper_arm')
    joint(.112,.043)
    lathe(cream,(0,0,0),[(-.009,.046),(.012,.055),(.081,.052),(.094,.042)])
    for j in range(4):
        lathe(cream,(0,.017+j*.017,0),[(-.006,.054),(-.004,.057),(.006,.056),(.009,.053)],24,rot(7*(-1)**j))
    band(ink,.004,.06,.033)
    band(gold,.011,.061,.009)
    joint(-.025,.041)
    # Rolled fingers, palm pad, thumb and folded thumb tip.
    box(peach,(-.019,-.092,0),(.138,.122,.164),.047,steps=5)
    for j in range(4):
        z=(j-1.5)*.042
        box(peach,(.035,-.1+abs(z)*.13,z),(.104,.11-abs(z)*.25,.047),.022,rot(-9),5)
        box(peach,(.014,-.137+abs(z)*.12,z),(.082,.046,.046),.02,rot(8),4)
    box(peach,(.022,-.061,.066),(.122,.058,.059),.028,rot(-24),5)
    box(peach,(.067,-.084,.052),(.052,.055,.08),.025,rot(-28,'X'),5)
    save('lower_arm')
    joint(.125,.063)
    joint(-.136,.049)
    lathe(team,(0,0,0),[(-.137,.05),(-.122,.072),(-.095,.074),(-.077,.069),
         (-.06,.083),(-.021,.081),(.055,.091),(.094,.085),(.116,.072)],24)
    for j in [-1,1]:
        lathe(team,(0,-.066+j*.027,0),[(-.009,.074),(.003,.082),(.018,.075)],24,rot(9*j))
    band(ink,-.126,.071,.027)
    band(gold,-.119,.073,.008)
    save('upper_leg')
    joint(.145,.05)
    lathe(ink,(0,0,0),[(-.074,.045),(-.057,.055),(.037,.066),(.095,.073),(.117,.06)],24)
    for j in range(6):
        lathe(cream,(0,-.037+j*.021,0),[(-.011,.055+j*.003),(-.006,.06+j*.003),
             (.008,.06+j*.003),(.01,.055+j*.003)],24,rot((-1)**j*6))
    band(ink,.092,.075,.034)
    band(gold,.103,.076,.008)
    joint(-.08,.048)
    lathe(ink,(0,0,0),[(-.18,.133,.086,.052),(-.162,.143,.092,.055),
        (-.135,.144,.09,.054),(-.11,.121,.085,.045),(-.093,.087,.078,.015),
        (-.078,.063,.068)],28,power=.71)
    lathe(cream,(0,0,0),[(-.19,.132,.082,.054),(-.186,.144,.094,.054),
        (-.165,.146,.095,.054),(-.159,.142,.092,.054)],28,power=.71)
    tube(gold,[(.066,-.153,-.09),(.082,-.111,-.073),(.088,-.095,0),
               (.082,-.111,.073),(.066,-.153,.09)],.013,12)
    save('lower_leg')

def build():
    head()
    hats()
    body()
    limbs()
