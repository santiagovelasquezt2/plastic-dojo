"""Hand props, breakables and pickups, in local collider coordinates."""
from forms import *

brass=mat('Chased brass','F8B94F',.27,.73,.18)
red=mat('Cinnabar','B01F21',.235,coat=.54)
scarlet=mat('Red silk','E33724',.33,coat=.18)
ebony=mat('Oxide','222131',.37,.3)
walnut=mat('Oiled walnut','542B20',.32,coat=.36)
steel=mat('Pewter','859CAA',.34,.83)
edge=mat('Honed edges','DBEAF2',.225,.87)
teal=mat('Jade','1C8378',.21,.26,.37)
ivory=mat('Porcelain','FFE7B1',.38,coat=.13)
front=rot(90,'X')

def save(name):
    export('weapons',name)

def staff():
    cylinder(red,(0,-.84,0),(0,.84,0),.038,32)
    for s in [-1,1]:
        for y,h,r,m in [(.792,.116,.045,brass),(.798,.042,.045,ebony),
                       (.716,.011,.041,brass),(.692,.007,.04,brass),(.605,.012,.041,ebony),
                       (.214,.014,.041,brass),(.199,.01,.041,ebony)]:
            if y==.792:
                for t,b in [(.755,.042),(.835,.03)]:
                    band(m,t*s,r,b,n=32)
                continue
            band(m,y*s,r,h,n=32)
        for j in range(8):
            c,sn=circle(8)[j]
            ball(brass,(.042*c,.798*s,.042*sn),(.0029,.011,.0029),8)
    cylinder(ebony,(0,-.197,0),(0,.197,0),.04,24)
    for i in range(17):
        lathe(walnut,(0,-.175+.0217*i,0),[(-.009,.04),(-.007,.042),(.008,.042),(.01,.04)],24,rot(12))
    save('staff')

def handle():
    lathe(walnut,(0,0,0),[(-.17,.029),(-.166,.036),(-.14,.038),(-.113,.034),
        (.057,.029),(.082,.032),(.103,.031)],32)
    for j in range(6):
        band(ebony,-.112+.031*j,.034-.00075*j,.0035)
    band(steel,-.153,.038,.016, n=32)
    for y in [-.132,.059,.068]:
        band(brass,y,.035,.005)
    band(steel,.101,.036,.054,n=32)
    for j in range(22):
        for k in [-1,1]:
            t=tau*j/22
            cylinder(edge,(.036*cos(t),.084,.036*sin(t)),
                     (.036*cos(t+.36*k),.113,.036*sin(t+.36*k)),.0018,6)
    band(edge,.12,.038,.01)
    band(edge,.08,.038,.01)
    band(ebony,.13,.019,.01)
    hoop(edge,(0,.148,0),.017,.005,front,32)
    save('nunchaku_handle')

def star():
    # A single continuous double bevel from the centre bore to the four blades.
    outline=[]
    sector=[(.14,0),(.099,.012),(.071,.021),(.054,.028),(.042,.035),(.036,.042),
            (.031,.051),(.025,.066),(.019,.087),(.012,.112)]
    for q in range(4):
        for x,y in sector:
            outline.append(rot(90*q)@V((x,y,0)))
    directions=[v.normalized() for v in outline]
    n=len(outline)
    rings=[]
    for r,z in [(.021,-.008),(.024,-.0125),(.037,-.0125),(.044,-.009),
                (.0,-.007),(-1,0),(.0,.007),(.044,.009),(.037,.0125),(.024,.0125),(.021,.008)]:
        rings.append([(v*(1 if r<0 else .842) if r<=0 else d*r)+Z*z
                      for d,v in zip(directions,outline)])
    skin(steel,rings,closed=True)
    for j,m in enumerate([edge,steel,ebony,steel,edge,edge,steel,ebony,steel,edge,steel]):
        if m not in batch.mats:
            batch.mats.append(m)
        a=len(batch.indices)-len(rings)*n+n*j
        batch.indices[a:a+n]=[batch.mats.index(m)]*n
    for s in [-1,1]:
        hoop(brass,(0,0,s*.0113),.031,.0012,front,40)
    save('shuriken')

def pot():
    clay=mat('Fired umber','AB4526',.35,coat=.26)
    glaze=mat('Persimmon slip','E0753D',.28,coat=.33)
    dark=mat('Sienna','6A2D23',.4)
    lathe(clay,(0,0,0),[(-.225,.099),(-.219,.119),(-.202,.124),(-.181,.144),
        (-.149,.167),(-.097,.201),(-.048,.216),(.004,.22),(.041,.215),
        (.086,.194),(.128,.156),(.154,.122),(.18,.118),(.205,.133),
        (.205,.108),(.171,.099),(.147,.099),(.108,.148),(.041,.19),
        (.002,.196),(-.078,.18),(-.168,.112),(-.19,.087)],48)
    hoop(glaze,(0,.202,0),.132,.023,n=48,k=12)
    hoop(dark,(0,.171,0),.119,.006,n=48)
    hoop(ivory,(0,.163,0),.119,.003,n=48)
    hoop(dark,(0,-.207,0),.123,.006,n=48)
    lathe(teal,(0,0,0),[(.039,.216),(.043,.216),(.086,.196),(.108,.177),
        (.108,.165),(.04,.207)],48,closed=True)
    for y,r in [(.042,.215),(.099,.183),(.028,.216),(-.162,.158)]:
        hoop(ivory,(0,y,0),r,.0032,n=48)
    for j in range(24):
        R=rot(15*j,'Y')
        box(ivory,R@V((0,.072,.204)),(.026,.026,.003),.001,
            R@rot(-29,'X')@rot(45),1)
    for j in range(3):
        hoop(glaze,(0,-.072-.012*j,0),.21-j*.004,.0024,n=48)
    save('clay_pot')

def crest(center,scale,depth,m,back):
    # Golden crane with swept wings within a round seal. Front faces +Z.
    x,y,z=center
    cylinder(back,(x,y,z-depth),(x,y,z),scale,48,bevel=depth*.28)
    hoop(m,(x,y,z),scale*.885,scale*.039,front,48)
    for j,points in enumerate([[(-.68,.29),(-.12,.085),(.0,-.24),(-.39,-.133)],
                   [(-.45,.52),(.04,.234),(.22,-.037),(-.04,-.175)],
                   [(.018,-.32),(.275,.39),(.586,.45),(.678,.271),(.396,.282),(.235,-.245),(-.315,-.637)],
                   [(.35,-.19),(.704,.107),(.492,-.244),(.178,-.421)]]):
        slab(m,[(x+scale*a,y+scale*b) for a,b in points],z+.00045+j*.0002,.001+j*.0004)
def crate():
    wood=[mat('Cedar '+str(j),v,.53) for j,v in enumerate(['C87532','AD5229','DC883B','B15B28'])]
    trim=mat('Maple','E9A453',.43)
    iron=mat('Forged iron','404552',.39,.68)
    box(walnut,(0,0,0),(.492,)*3,.01)
    for i in range(6):
        R=rot(i*90,'Y') if i<4 else rot(90 if i==4 else -90,'X')
        for j in range(5):
            u=(j-2)*.08
            box(wood[(i+j)%4],R@V((u,0,.244)),(.079,.402,.016),.003,R,2)
            for k in [-1,1]:
                path=[R@V((u+k*(.019+.004*sin(a*2+j)),a*.053,.2521)) for a in range(-3,4)]
                tube(wood[(i+j+1)%4],path,[.0003,.001,.0014,.0018,.0013,.001,.0003],5)
        for s in [-1,1]:
            for q in range(2):
                T=R@rot(q*90)
                box(trim,T@V((0,s*.232,.241)),(.404,.063,.048),.005,T,2)
                for h in [-1,1]:
                    box(iron,T@V((h*.197,s*.234,.267)),(.112,.046,.012),.004,T,2)
                    cylinder(steel,T@V((h*.162,s*.234,.27)),T@V((h*.162,s*.234,.275)),.01,10,bevel=.002)
        if i:
            box(wood[2],R@V((0,0,.256)),(.485,.056,.019),.004,R@rot(45),2)
    for x in (-.232,.232):
        for y in (-.232,.232):
            for z in (-.232,.232):
                box(iron,(x,y,z),(.086,)*3,.009)
    crest((0,0,.259),.154,.009,ivory,red)
    save('weapon_crate')

def takeout():
    paper=mat('Folding paper','FFF3CF',.51)
    broth=mat('Chilli oil','BD4621',.22,coat=.48)
    egg=mat('Egg noodles','FFBD43',.28,coat=.25)
    leaf=mat('Chives','429843',.43)
    for i in range(4):
        R=rot(i*90,'Y')
        rings=[]
        for side in [-.002,.002]:
            rings.append([R@V((x,y,z+side)) for x,y,z in [
                (-.09,-.15,.09),(.09,-.15,.09),(.116,.065,.116),(-.116,.065,.116)]])
        skin(paper,rings)
        box(scarlet,R@V((0,-.126,.095)),(.187,.013,.0038),.001,R@rot(7,'X'))
        box(scarlet,R@V((0,.047,.116)),(.228,.007,.005),.001,R@rot(7,'X'))
        if i%2:
            for s in [-1,1]:
                skin(ivory,[[R@V((-.088*s,-.147,.09+z)),R@V((-.114*s,.063,.116+z)),R@V((.007*s,.028,.112+z))] for z in [.002,.005]])
        # The front and rear flaps stay folded down to show the contents.
        lift=.021 if i%2 else -.017
        skin(paper,[[R@V((x,y+off,z)) for x,y,z in [
             (-.116,.065,.116),(.116,.065,.116),(.091,.065+lift,.13),(-.091,.065+lift,.13)]] for off in [-.002,.002]])
    box(paper,(0,-.147,0),(.18,.006,.18),.002)
    box(broth,(0,.047,0),(.221,.025,.221),.012)
    # Tilt both the seal and its artwork to sit flush against the carton.
    start=len(batch.points)
    crest((0,0,0),.069,.004,scarlet,paper)
    for i in range(start,len(batch.points)):
        batch.points[i]=rot(7,'X')@V(batch.points[i])+V((0,-.043,.108))
    for j in range(14):
        tube(egg,[(.09*cos(t)*(.83+.145*sin(3*t+j)),.065+.008*sin(t*3+j)+.0025*j,
                   .085*sin(t)*(.834+.135*sin(3*t+j)+.064*cos(4*t+j))) for t in
                  [j+i*.22 for i in range(23)]],.0047,8)
    for i in range(11):
        x=.063*cos(i*3.48)
        z=.063*sin(i*3.48)
        hoop(leaf,(x,.093,z),.01,.003,rot(22*i),12,5)
    for s in [-1,1]:
        y=.1452 if s==1 else .131
        cylinder(walnut,(-.075*s,.069,.048),(.116*s,y,-.112),.0029,10,.005)
        cylinder(scarlet,(.086*s,y-.011,-.087),(.116*s,y,-.112),.005,10)
    save('noodle_box')

def idol():
    gilt=mat('Temple gold','FFBC36',.245,.69,.23,.075)
    amber=mat('Antique recess','A54810',.31,.57)
    pale=mat('Gold leaf','FFDF79',.25,.64,.23,.08)
    lathe(gilt,(0,0,0),[(-.19,.112),(-.184,.135),(-.178,.14),(-.16,.14),
          (-.154,.121),(-.141,.095),(-.123,.119),(-.112,.119)],40)
    hoop(amber,(0,-.16,0),.133,.006,n=40)
    for j in range(16):
        R=rot(j*22.5,'Y')
        ball(pale,R@V((0,-.135,.106)),(.022,.016,.033),12,R@rot(22,'X'))
    ball(gilt,(0,-.049,-.01),(.084,.105,.079),24)
    ball(pale,(0,-.056,.035),(.061,.068,.055),20)
    for s in [-1,1]:
        ball(gilt,(s*.073,-.081,.012),(.046,.05,.066),20)
        ball(gilt,(s*.043,-.054,.076),(.029,.061,.026),16,rot(s*14))
        for i in [-1,0,1]:
            ball(pale,(s*.048+i*.014,-.094,.087),(.01,.018,.02))
    hoop(amber,(0,-.016,0),.084,.01)
    ball(teal,(0,-.023,.096),.02)
    for j in range(12):
        R=rot(j*30)
        pos=R@V((0,.089,0))+V((0,.063,-.013))
        ball(brass,pos,(.037,.037,.057),16,R)
        hoop(gilt,pos+Z*.046,.016,.005,front,16)
    ball(gilt,(0,.067,.021),(.102,.09,.084),28)
    for s in [-1,1]:
        ball(gilt,(s*.081,.141,.02),(.037,.039,.019),20)
        ball(amber,(s*.081,.141,.033),(.022,.024,.009))
        ball(amber,(s*.042,.077,.094),(.025,.029,.012))
        ball(ebony,(s*.042,.076,.103),(.013,.019,.009))
        ball(ivory,(s*.046,.082,.111),.005,10)
        ball(pale,(s*.027,.041,.099),(.036,.024,.028),20)
        tube(pale,[(.008*s,.092,.102),(.031*s,.111,.101),(.061*s,.116,.087),
              (.083*s,.107,.065),(.073*s,.089,.076)],[.006,.014,.014,.01,.004])
    ball(amber,(0,.055,.123),(.017,.01,.011))
    ball(teal,(0,.132,.081),(.011,.016,.008))
    lathe(pale,(0,.143,0),[(0,.046),(.016,.049),(.024,.029),(.038,.021),(.047,.005)],24)
    save('chi_idol')

def build():
    staff()
    handle()
    star()
    pot()
    crate()
    takeout()
    idol()
