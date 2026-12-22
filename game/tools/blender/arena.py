"""Lantern Cliff Courtyard. Named play surfaces have exact collider bounds."""
from forms import *
from random import Random
rng=Random(1987)
u=rng.uniform
pick=rng.choice
front=rot(90,'X')
stone=[mat('Sandstone '+str(i),c,.7) for i,c in enumerate(('B48059','CB9765','D3A16F','BD865A','DAAF7B'))]
basalt=[mat('Basalt '+str(i),c,.82) for i,c in enumerate(('554049','413443','675152','75504B'))]
wood=[mat('Cypress '+str(i),c,.53) for i,c in enumerate(('975132','AB552D','CE7535','DD893A','E2974B'))]
umber=mat('Smoked cedar','4B2224',.54)
teak=mat('Red cedar','743126',.5)
red=mat('Blood orange lacquer','AB301E',.395,coat=.12)
cherry=mat('Painted rope','F03118',.47,light=.25)
ochre=mat('Horsehair cord','D3914B',.6)
gold=mat('Gilt bronze','EDAB3B',.35,.43)
trim=mat('Warm gilt','FFCB61',.34,.38)
iron=mat('Cast iron','2E2937',.5,.5)
roof=mat('Oil blue clay','253644',.46)
ridge=mat('Patinated clay','37606A',.4)
tile=mat('Verdigris','3A7273',.46)
wall=mat('Earth plaster','C57A45',.75)
paper=mat('Translucent paper','FEA445',.56,light=.38)
flame=mat('Butter light','FFB443',.41,light=3.2)
lamp=mat('Poppy silk','FF3711',.43,light=1.62)
lamp2=mat('Silk ribs','BD2011',.42,light=.47)
moss=[mat('Cloud pine '+str(i),c,.83) for i,c in enumerate(('173A37','285241','3D6141','718639','9D9F3A'))]
grass=[mat('Sedge '+str(i),c,.73) for i,c in enumerate(('4B512A','8A7321','B08729','D9972D','EFB542','FFCA53'))]

def deck():
    box(basalt[1],(.75,-.614,0),(21.48,1.142,3.82),.045,steps=2)
    # Large pavers and a continuous stepped cornice around the cliff edge.
    for i in range(20):
        x=-10+(i+.5)*1.075
        for j in range(4):
            box(pick(stone[1:]),(x,-.098,j-1.5),(1.075,.196,1),.019,steps=2)
        box(stone[0],(x,-.226,0),(1.075,.074,3.96),.018,steps=2)
        box(pick(basalt[2:]),(x,-.66,1.898),(1.069,.693,.13),.04,steps=2)
        # Recessed paired fretwork.
        for s in [-1,1]:
            x1=x+.232*s
            for y in [-.46,-.86]:
                box(stone[0],(x1,y,1.964),(.397,.049,.035),.008,steps=1)
            box(stone[0],(x1+.176*s,-.66,1.964),(.05,.38,.035),.008,steps=1)
            box(stone[0],(x1+.002*s,-.66,1.964),(.16,.17,.034),.01,rot(45),1)
        if i%4==1:
            box(basalt[0],(x,-.657,1.961),(.48,.48,.045),.022,rot(45),2)
            box(gold,(x,-.657,1.986),(.31,.31,.022),.008,rot(45),1)
            box(teak,(x,-.657,1.997),(.21,.21,.006),.002,rot(45),1)
        box(basalt[3],(x,-1.105,0),(1.075,.19,3.94),.035,steps=2)
    for y in [-.292,-1.008]:
        box(wood[1],(.75,y,1.944),(21.49,.065,.065),.017,steps=2)
    finish('MainDeck')
    # Rocks stay on the safe side of the vertical kill edge and below the slab.
    for j in range(2):
        for i in range(20):
            x=-9.04+i*1.035
            r=u(.58,.91)
            d=u(4.2,8.4)
            lathe(pick(basalt),(x,-1.18,.84-1.66*j),
                [(-d,r*.69,.46,.47),(-d*.58,r,.75,.39),(-1.45,r*.88,.83,.07),
                 (-.42,r,.9),(-.096,r*.94,.86),(0,r*.73,.78)],7,power=.8)
    finish('Undercliff')
    # Cap the rock strata with rough facets and small seams of hanging moss.
    detail=Random(102)
    for j in range(77):
        x=detail.uniform(-9.508,11.035)
        width=detail.uniform(.091,.463)
        h=detail.uniform(.24,1.452)
        lathe(detail.choice(basalt),(x,-1.19,1.492),[(-h,width*.29,.14,-.07),(-h*.39,width,.336),
              (-.053,width*.816,.342),(0,width*.813,.237)],6)
        if j%4==0:
            for k in range(4):
                p=V((x+detail.uniform(-.25,.25),-1.165,1.782))
                t=V((detail.uniform(-.061,.063),detail.uniform(-.437,-.125),.028))
                tube(moss[detail.randrange(1,4)],[p,p+.476*t+.093*Z,p+t],[.056,.061,.003],6)
    finish('CliffStrata')

def walkway(name,x,y,w):
    count=round(w/.335)
    box(umber,(x,y-.149,0),(w,.202,2.33),.019,steps=2)
    for j in range(count):
        a=x-w/2+w*(j+.5)/count
        box(pick(wood[2:]),(a,y-.052,0),(w/count,.104,2.4),.01,steps=2)
    for s in [-1,1]:
        box(teak,(x,y-.165,s*1.147),(w,.153,.105),.014,steps=2)
        box(gold,(x,y-.214,s*1.191),(w-.04,.019,.018),.004,steps=1)
        for i in range(7):
            a=x+(i/6-.5)*(w-.29)
            cylinder(gold,(a,y-.145,1.19*s),(a,y-.145,1.2*s),.028,8)
    for sx in [-1,1]:
        a=x+sx*(w/2-.124)
        box(iron,(a,y-.16,0),(.22,.177,2.398),.011,steps=2)
        for dx in [-.066,0,.066]:
            box(ochre,(a+dx,y-.149,0),(.035,.184,2.4),.008,steps=1)
    finish(name)
    # Receding brackets leave a clear path for jumps through the platform.
    for s in [-1,1]:
        a=x+s*(w/2-.41)
        for j in range(3):
            box([red,teak,wood[1]][j],(a-s*j*.093,y-.31-.114*j,-.34-j*.3),
                (.79-.205*j,.123,2.14-.56*j),.02,steps=2)
        for z in [.729,.154,-.434]:
            box(gold,(a,y-.31-(.729-z)*.198,z),(.109,.086,.032),.01,steps=1)
        bar(teak,(a,y-.24,.35),(a-s*.22,y-.68,-1.59),.142,.15,.023)
        tube(ochre,[(a-.176*s,y-.31,.39),(a-.084*s,y-.52,-.27),(a-.172*s,y-.62,-1.44)],.026,7)
    finish(name+'Brackets')

def swings():
    for x in [-5.8,5.8]:
        p=V((x,5.4,0))
        cylinder(wood[1],p-1.049*Z,p+1.049*Z,.134,24,bevel=.014)
        for s in [-1,1]:
            cylinder(iron,p+Z*.87*s,p+Z*1.097*s,.153,24,bevel=.011)
            for a in [.9,1.068]:
                cylinder(trim,p+Z*a*s,p+Z*(a+.026)*s,.16,24,bevel=.005)
            for i in range(8):
                hoop(cherry,p+Z*s*(.376+.064*i),.13,.03,front,24,8)
            cylinder(red,p+Z*1.091*s,p+Z*1.099*s,.133,24)
            hoop(trim,p+Z*1.09*s,.11,.01,front,24)
            cylinder(trim,p+Z*1.098*s,p+Z*1.1*s,.067,8)
        finish('SwingBeamLeft' if x<0 else 'SwingBeamRight')
        # Short tied ends and a hanging eye at the rear of the beam.
        hoop(ochre,p-.854*Z,.181,.024,front,20)
        for s in [-1,1]:
            tube(cherry,[p+V((.094*s,-.133,-.86)),p+V((.068*s,-.213,-.865)),
                  p+V((.143*s,-.33-.055*s,-.88))],[.036,.038,.016],8)
        a=p-.84*Z
        for s in [-1,1]:
            b=V((x+.32*s,7.05,-3.16))
            cylinder(ochre,a+.136*s*X,b,.031,8)
        finish('HangingRopes'+('Left' if x<0 else 'Right'))

def temple_wall():
    box(teak,(12.05,6,0),(.9,12,5),.014,steps=1)
    for j in range(6):
        box(basalt[3],(12.036,.09+2.126*j,2.43),(.928,.18,.14),.017,steps=2)
    for y,h in [(.32,.64),(.72,.16),(5.03,.5),(9.39,.58),(11.69,.62)]:
        box(basalt[3] if y<1 else red,(12.034 if y<.65 else 12.0,y,0),(.93 if y<.65 else 1,h,5),.03,steps=2)
    for i in range(5):
        z=i-2
        box(basalt[2],(11.613,.342,z),(.226,.681,.991),.026,steps=2)
        for a,b in [(.86,4.76),(5.319,9.031),(9.728,11.33)]:
            h=b-a
            y=(a+b)/2
            box(umber,(11.598,y,z),(.11,h,1))
            box(paper,(11.556,y+.177,z),(.036,h-.537,.847))
            for side in [-1,1]:
                box(red,(11.547,y,z+.439*side),(.091,h,.117),.011,steps=1)
                box(teak,(11.527,y+.177,z+.131*side),(.038,h-.509,.042))
            for j in range(9):
                box(teak,(11.527,y+.177+(j/8-.5)*(h-.551),z),(.043,.049,.823))
            box(red,(11.53,a+.203,z),(.054,.405,.811),.014,steps=1)
            box(gold,(11.502,a+.207,z),(.004,.191,.191),0,rot(45,'X'))
            if h>2:
                for j in range(3):
                    box(wood[0],(11.519,a+1.031+j*1.051,z),(.029,.539,.539),.006,rot(45,'X'),1)
                    box(paper,(11.503,a+1.031+j*1.051,z),(.005,.398,.398),0,rot(45,'X'))
    for j in range(6):
        z=-2.381+.9524*j
        cylinder(red,(11.57,.796,z),(11.57,11.59,z),.063,12)
        for h in [.924,4.682,5.448,8.933,9.825]:
            band(gold,h,.067,.072,(11.57,0,z),12)
    finish('RightTempleWall')
    # Rigid wall stays at X=11.5. The facade extends away from play.
    for j in range(4):
        a=11.97+j*.917
        box(wood[0],(a,.465,2.46),(.902,.925,.28),.047,steps=2)
        for y in (2.871,7.337,10.622):
            h=3.65 if y<10 else 1.76
            box(umber,(a,y,2.44),(.932,h+.185,.18),.018,steps=1)
            box(paper,(a,y+.23,2.54),(.786,h-.618,.057))
            for s in [-1,1]:
                box(red,(a+s*.416,y,2.566),(.089,h+.11,.116),.014,steps=2)
                box(teak,(a+s*.154,y+.23,2.593),(.038,h-.581,.063))
            for k in range(10 if y<10 else 5):
                box(teak,(a,y+.23+(k/(9 if y<10 else 4)-.5)*(h-.586),2.594),(.816,.045,.066))
            if y<10:
                box(red,(a,y-1.435,2.554),(.81,.719,.098),.018,steps=1)
                box(wood[0],(a,y-1.435,2.613),(.41,.41,.035),.008,rot(45),1)
                box(gold,(a,y-1.435,2.64),(.19,.19,.037),.008,rot(45),1)
    # Square coffered pilasters, framed with gilded caps.
    for a in [11.67,14.91]:
        cylinder(red,(a,.8,2.55),(a,11.8,2.55),.164,16)
        for y in [1,4.7,5.32,9.02,9.69,11.42]:
            band(gold,y,.169,.085,(a,0,2.55),16)
    for y in [1,4.85,5.12,9.19,9.53,11.59]:
        box(teak,(13.298,y,2.63),(3.583,.172,.235),.027,steps=2)
        box(gold,(13.298,y+.046,2.752),(3.562,.024,.032),.006,steps=1)
    finish('LatticeDoors')

def canopy(cx,cy,cz,w,d,rise):
    """Curved hip roof with a thick shell, roll tiles and upswept finials."""
    base=V((cx,cy,cz))
    def surface(a,t,s):
        return base+V((w*a*(1-.62*t),rise*(t**1.75+.39*a**6*(1-t)**1.65),
                       s*(d*(1-t)+.034*t)))
    cols=round(w*6)
    for s in [-1,1]:
        # Each cross-section returns along the underside.
        sections=[]
        for j in range(cols+1):
            a=2*j/cols-1
            pts=[surface(a,k/8,s) for k in range(9)]
            sections.append(pts+[p-.176*Y for p in reversed(pts)])
            if s==1 or j in [0,cols]:
                tube(ridge if j%2 else tile,pts,.082 if j not in [0,cols] else .11,8)
                p=pts[0]
                cylinder(roof,p,p+.121*Z*s,.106,12,bevel=.018)
                cylinder(gold,p+.116*Z*s,p+.131*Z*s,.049,8)
        skin(roof,sections)
        edge=[surface(2*j/cols-1,0,s) for j in range(cols+1)]
        for h,r,m in [(-.11,.098,teak),(-.192,.036,gold),(-.258,.065,red)]:
            tube(m,[p+Y*h for p in edge],r,8)
        for j in [-1,1]:
            corner=surface(j,0,s)
            tube(gold,[corner-.18*X*j,corner,corner+.24*Y+.24*X*j,
                 corner+.59*Y+.33*X*j],[.052,.078,.066,.009],9)
            # Side fans fill each gable.
            pts=[surface(j,t/8,s) for t in range(9)]
            skin(roof,[[p,p-.17*Y,p-.18*Y-Z*s*(abs(p.z-cz)-.016),p-Z*s*(abs(p.z-cz)-.016)] for p in pts])
    for s in [-1,1]:
        a=base+Y*rise+.38*w*s*X
        tube(ridge,[a-X*s*.26,a+.1*X*s,a+.31*X*s+.18*Y,a+.32*X*s+.44*Y],
             [.128,.143,.104,.035],10)
        ball(gold,a+.29*X*s+.23*Y,.097,12)
    cylinder(roof,base+rise*Y-.39*w*X,base+rise*Y+.39*w*X,.145,12)
    cylinder(gold,base+(rise+.113)*Y-.4*w*X,base+(rise+.113)*Y+.4*w*X,.047,10)
    fin=base+Y*(rise+.103)
    lathe(gold,fin,[(0,.167),(.103,.189),(.147,.104),(.246,.062),(.314,.082),(.535,.009)],12)
    box(umber,(cx,cy-.28,cz),(w*1.6,.24,d*1.72),.05,steps=2)
    for j in range(13):
        a=cx+w*(j/6-1)*.799
        box(teak,(a,cy-.36,cz+d*.843),(.164,.212,.601),.025,steps=1)
        box(wood[1],(a,cy-.453,cz+d*.807),(.232,.105,.452),.01,steps=1)
        if j%3==0:
            for k in range(3):
                box([red,teak,red][k],(a,cy-.552-.109*k,cz+.703*d),
                    (.937-.27*k,.117,.781-.106*k),.018,steps=1)

def lantern(p,scale=1,cord=.42):
    x,y,z=p
    cylinder(umber,(x,y+scale*.376,z),(x,y+scale*(.39+cord),z),.017*scale,7)
    lathe(lamp,p,[(h*scale,r*scale) for h,r in [
        (-.382,.155),(-.333,.249),(-.251,.312),(-.131,.348),(0,.357),
        (.131,.348),(.251,.312),(.333,.249),(.382,.155)]],20)
    for j in range(-3,4):
        h=j*.091
        r=.36-.8*h*h
        cylinder(lamp2,V(p)+Y*(h-.011)*scale,V(p)+Y*(h+.011)*scale,scale*r,20)
    for j in [-1,1]:
        cylinder(umber,V(p)+Y*.356*j*scale,V(p)+Y*.433*j*scale,.185*scale,16)
        cylinder(gold,V(p)+Y*.363*j*scale,V(p)+Y*.384*j*scale,.194*scale,16)
    cylinder(cherry,V(p)-Y*.43*scale,V(p)-Y*.661*scale,.033*scale,8,.059*scale)
    ball(trim,V(p)-Y*.478*scale,.059*scale,10)

def pavilion():
    x,z=8.81,-8.24
    # Open sides keep the gap between the bridge and the lower walkways legible.
    for j in [-1,1]:
        for a in [-3.12,-1.08,1.08,3.12] if j==1 else [-3.12,3.12]:
            p=V((x+a,0,z+j*1.95))
            cylinder(red,p-Y*.7,p+Y*5.936,.184,20)
            for h,r,k,m in [(.17,.304,.42,basalt[2]),(.537,.238,.33,teak),(.764,.198,.097,gold),
                            (4.84,.191,.083,gold),(5.03,.24,.281,teak),(5.217,.28,.155,red)]:
                band(m,h,r,k,p,16)
            for s in [-1,1]:
                bar(teak,p+Y*4.53,p+Y*5.42+X*s*.95,.117,.149,.016)
    for h,w,d,m in [(-.105,8.51,5.36,basalt[1]),(.11,8.69,5.51,basalt[2]),(5.4,7.92,4.52,red),
                    (5.64,8.27,4.74,teak),(7.36,5.96,3.77,red),(8.96,6.06,3.8,teak)]:
        box(m,(x,h,z),(w,.271,d),.034,steps=2)
    for j in range(4):
        a=x+(j-1.5)*1.271
        box(paper,(a,8.105,z),(1.24,1.85,2.832))
        box(red,(a-.633,8.105,z+1.438),(.142,1.81,.152),.011,steps=1)
        for i in range(1,6):
            box(umber,(a-.633+i*.21,8.105,z+1.44),(.047,1.7,.1))
    for h in [7.61,7.96,8.434,8.708]:
        box(teak,(x,h,z+1.476),(5.27,.071,.134))
    canopy(x,6.04,z,5.613,3.308,1.558)
    canopy(x,9.355,z,4.174,2.536,1.882)
    for a in [-1,1]:
        lantern((x+a*4.51,5.354,z+3.07),.934,.553)
        lantern((x+a*3.293,8.728,z+2.278),.847,.631)
    finish('TeaPavilion')
    canopy(15.372,10.264,-.05,4.83,3.056,1.843)
    for a in [12.35,14.17]:
        lantern((a,9.046,2.911),1.251,.516)
    finish('TempleCrown')

def garden_lamp(x,y,z,s):
    p=V((x,y,z))
    lathe(basalt[2],p,[(h*s,r*s) for h,r in [(0,.4),(.11,.428),(.205,.314),(.246,.28),
        (.446,.149),(.748,.119),(.929,.211),(1.031,.414),(1.141,.444),
        (1.209,.266)]],8)
    box(flame,p+1.421*s*Y,(.392*s,.481*s,.392*s))
    for i in [-1,1]:
        for j in [-1,1]:
            box(basalt[0],p+s*V((i*.215,1.422,j*.215)),(.091*s,.518*s,.091*s))
    lathe(basalt[2],p,[(h*s,r*s) for h,r in [(1.653,.354),(1.701,.565),
        (1.769,.595),(1.922,.28),(2.027,.114)]],8)
    ball(basalt[0],p+Y*2.092*s,.127*s,12)

def rail():
    for i in range(16):
        x=-9.44+i*1.375
        box(teak,(x,.428,-2.746),(.156,1.273,.169),.017,steps=1)
        box(gold,(x,1.021,-2.746),(.177,.112,.187),.019,steps=1)
        if i%3==0:
            ball(gold,(x,1.157,-2.746),(.082,.11,.082),10)
    for h,m in [(.208,teak),(.847,red),(.93,teak)]:
        box(m,(.856,h,-2.746),(20.915,.082,.148),.015,steps=1)
    for x,s in [(-9.231,.851),(-3.111,.761),(3.232,.76),(10.682,.97)]:
        garden_lamp(x,0,-3.248,s)
    for s in [-1,1]:
        p=V((s*5.8,7.05,-3.16))
        cylinder(teak,p-Y*7.28,p,.129,16)
        for y in [.173,5.76,6.732,6.942]:
            band(gold,y,.153,.081,(p.x,0,p.z),16)
        box(teak,p-Y*.08,(1.334,.168,.31),.024,steps=2)
        for j in [-1,1]:
            bar(red,p-Y*.726,p-Y*.17+X*.524*j,.115,.116,.011)
        ball(gold,p+Y*.086,.145,14)
    box(basalt[0],(.956,-.264,-3.613),(21.416,.514,2.641),.065,steps=2)
    finish('BackRailAndStoneLamps')
    # Lanterns follow two draped ropes between the tree and temple.
    for a,b,k,h,sag,z in [(-12.43,-5.8,3,7.015,1.061,-3.498),
                           (-5.8,5.8,7,7.043,.696,-3.248),
                           (5.8,12.21,3,7.041,1.052,-3.41)]:
        def point(t):
            return V((a+(b-a)*t,h-sag*4*t*(1-t),z-.344*sin(pi*t)))
        tube(umber,[point(i/26) for i in range(27)],.024,7)
        for j in range(k):
            # Leave the projected space around both hanging grip ends clear.
            if k==3 and ((a<0 and j==2) or (a>0 and j==0)):
                continue
            scale=.685+.11*(j%2)
            lantern(point((j+.5)/k)-Y*.645*scale,scale,.319)
    finish('FestivalLights')

def pine():
    bark=mat('Pine bark','412627',.76)
    rim=mat('Sunlit bark','7C4634',.79)
    def cloud(x,y,z,w):
        for i in range(3):
            for j in range(7-i*2):
                a=tau*j/(7-i*2)+i
                r=w*(.71-.232*i)
                span=w*u(.348,.587)
                pos=(x+r*cos(a),y+.18*w*i+u(-.09,.08)*w,z+.579*r*sin(a))
                ball(moss[pick([i,i,i+1])],pos,(span,span*u(.39,.72),span*.68),10,steps=5)
                if j%2==0:
                    ball(moss[i+2],V(pos)+V((span*.12,span*.29,.045)),(span*.795,span*.276,span*.66),9,steps=4)
    def branch(points,radii):
        tube(bark,points,radii,12)
        for i in [-.64,.22]:
            path=[V(p)+V((i*r,0,r*(1-i*i)**.5*.96)) for p,r in zip(points,radii)]
            tube(rim,path,[r*.094 for r in radii],6)
    branch([(-9.5,-.82,-4.18),(-10.21,.448,-4.38),(-10.78,1.59,-4.41),(-10.63,2.26,-4.38),
            (-11.66,3.23,-4.451),(-11.74,4.18,-4.35),(-11.11,5.14,-4.37),
            (-11.468,6.23,-4.38),(-12.44,6.969,-4.241),(-12.15,7.95,-4.268)],
           [.925,.654,.49,.412,.368,.316,.271,.216,.152,.088])
    for i in range(6):
        p=V((-10,.709,-4.292))
        a=i*1.144
        t=V((cos(a),0,.53*sin(a)))
        branch([p,p+t*.791-Y*.5,p+t*1.66-Y*.92],[.206,.186,.021])
    for points,width in [
      ([(-10.66,2.05,-4.35),(-11.81,2.25,-4.55),(-12.6,3.012,-4.618),(-14,3.307,-4.498),(-14.87,3.81,-4.342)],1.934),
      ([(-11.72,3.64,-4.451),(-13.14,4.084,-4.531),(-13.97,4.976,-4.51),(-15.81,5.46,-4.358)],1.886),
      ([(-11.45,3.122,-4.27),(-10.16,3.34,-4.397),(-9.534,4.038,-4.373),(-8.46,4.36,-4.239)],1.306),
      ([(-11.36,5.34,-4.376),(-10.131,5.674,-4.261),(-9.23,6.45,-4.34),(-8.721,6.72,-4.18)],1.639),
      ([(-11.39,5.615,-4.38),(-12.656,5.47,-4.485),(-13.413,6.46,-4.423),(-14.871,6.46,-4.434)],1.512),
      ([(-12.47,7.032,-4.221),(-11.946,7.681,-4.44),(-10.684,8.064,-4.45)],1.454),
      ([(-12.38,7.086,-4.248),(-12.315,7.866,-4.381),(-13.317,8.736,-4.398)],2.119)]:
        branch(points,[.196*(1-j/len(points)) for j in range(len(points))])
        cloud(*points[-1],width)
        fork=V(points[-2])+V((u(-1,1),.57,-.124))
        branch([points[-2],fork],[.115,.04])
        cloud(*fork,width*.623)
    for i in range(11):
        x=-10.1+i*.87
        cloud(x,u(-.19,.446),-4.942,u(.563,1.116))
    lathe(basalt[2],(-9.344,0,-4.613),[(-5.48,1.151,.94),(-1.32,1.736,1.363),
             (-.707,2.019,1.529),(-.017,1.682,1.217),(.192,1.415,1.237)],9)
    finish('WindPine')

def vista():
    # Receding rock layers have lighter, less saturated pigments.
    for i,(z,c,h) in enumerate([(-35.41,'C68A79',15.852),(-28.7,'946F75',10.42),(-20.91,'615863',5.9)]):
        paints=[mat('Mountain '+str(i)+' '+str(j),color,.97,light=.85)
                 for j,color in enumerate([c,['DE9E7A','AE7C74','70636D'][i]])]
        # Pigmented mountain flats should barely catch near-set cast shadows.
        for m in paints:
            inp=m.node_tree.nodes['Principled BSDF'].inputs
            inp['Base Color'].default_value=tuple(v*.095 for v in inp['Base Color'].default_value[:3])+(1,)
            inp['Specular IOR Level'].default_value=.075
        x=-47
        while x<46:
            r=u(2.3,5.09)
            a=u(.45,1.26)*h
            if -16<x<-5:
                a*=.59
            elif abs(x)>17:
                a*=1.31
            depth=z+u(-.432,.464)
            for k in range(3):
                size=r if k==0 else r*u(.35,.85)
                px=x if k==0 else x+size*u(-1.32,1.32)
                summit=a*(1 if k==0 else u(.63,1.03))
                slope=u(-.664,.664)
                profile=[]
                for t,b in [(0,1.67),(.42,1.29),(.56,1.156),(.69,.962),(.82,.792),
                             (.885,.739),(.941,.528),(.975,.417),(.991,.347),(1,.128)]:
                    profile.append((-14+(summit+14)*t,size*b*u(.88,1.141),
                        b*1.23,size*slope*(1-t)+u(-.116,.116)))
                lathe(pick(paints),(px,0,depth),profile,10,power=.76)
            x+=r*u(.771,1.53)
        finish('KarstRange'+str(i+1))
    haze=mat('Silk clouds','FFC991',.86,light=.44)
    for i in range(19):
        x=u(-38,38)
        y=u(-6.44,16.724)
        z=u(-34,-22)
        w=u(1.57,5.25)
        for j in range(4):
            r=u(.19,.635)*w
            ball(haze,(x+(j-1.5)*w*.443,y+u(-.211,.22),z),
                 (r,r*u(.071,.221),.19),12,steps=5)
    sun=mat('Sun disk','FFCE6E',.91,light=3.5)
    cylinder(sun,(-10.5,12.86,-38.88),(-10.5,12.86,-38.77),3.06,72)
    bird=mat('Distant swifts','5C4141',.87)
    for i in range(8):
        x=-7.63+i*.814
        y=9.58+abs(i-4)*.246+u(-.26,.329)
        size=u(.29,.62)
        for s in [-1,1]:
            tube(bird,[(x,y,-26),(x+s*size*.53,y+.34*size,-26),(x+s*size,y+.341*size,-26)],
                [.038,.066,.008],5)
    finish('CloudCards')

def reeds():
    for s in [-1,1]:
        for j in range(26):
            x=s*u(6.969,12.53)
            y=-u(2.193,3.821)
            z=u(3.39,3.823)
            height=u(.971,2.252)
            for k in range(7):
                t=u(-.576,.576)
                h=height*u(.28,1.032)
                off=u(-.29,.29)
                tube(pick(grass),[(x+off,-6.1,z),(x+off,y,z),(x+off+t*h*.209,y+.463*h,z+.063),
                   (x+t*h*.6,y+.839*h,z+.126),(x+t*h,y+h,z+.228)],
                   [.042,.041,.069,.053,.004],5,.734)
            if j%3==0:
                a=V((x,y,z))
                t=V((u(-.79,.72),height,0))
                cylinder(grass[3],a,a+t,.021,6)
                tube(grass[5],[a+t,a+1.103*t+.035*X,a+1.206*t+.13*X],[.049,.087,.006],7)
        for j in range(5):
            x=s*(9.576+j*.636)
            p=V((x,-3.92,3.527))
            axis=V((u(-.57,.291),u(.794,1.091),.021))
            for k in range(4):
                q=p+k*axis
                cylinder(moss[1],q,q+axis,.081,8,.073)
                cylinder(moss[3],q,q+.059*axis,.087,8)
                for i in [-1,1]:
                    tube(pick(moss),[q,q+V((i*.433,.346,.116)),q+V((i*.888,.425,.159))],
                        [.014,.087,.004],6)
    finish('ForegroundReeds')

def build():
    deck()
    walkway('MidLeftPlatform',-6.25,2.6,4.5)
    walkway('MidRightPlatform',6.25,2.6,4.5)
    walkway('HighBridge',0,5,6.4)
    swings()
    temple_wall()
    pavilion()
    rail()
    pine()
    vista()
    reeds()
    export('arena','lantern_cliff_courtyard')
