"""Box-modelled quad-cage fist, one Catmull-Clark level. Deterministic, numpy only.
Hand frame (before YAW): d = dorsal(+)/palm(-), w = index(+)/little(-), z = up. Left hand, hanging.
The cage is authored as SURFACE points; the control cage is solved so the subdivided surface passes near them."""
import numpy as np
YAW=19.0          # deg: back of the hand turned from straight outward (+X) toward the front (-Y)
SKIN='#cd9f7a'; ROUGH=.29
BALL_R=9.0
SOLVE=2           # interpolation passes: more = tighter, squarer forms

# --- palm rows: dorsal (d,z), palmar (d,z), w index side, w little side, dorsal crown, valley depth
ROWS=[((7.9,-3.0),(-7.9,-3.0),  7.9, -7.9,0.0,0.0),
      ((8.0,-8.3),(-8.0,-8.3),  8.1, -8.0,0.0,0.0),
      ((10.4,-14.),(-8.8,-14.), 11.6,-11.0,0.3,0.0),
      ((13.2,-20.5),(-9.8,-20.5),17.2,-14.8,0.8,0.0),
      ((14.8,-27.5),(-8.8,-30.),18.4,-17.6,1.1,0.1),
      ((16.4,-39.5),(-1.4,-33.5),18.6,-18.4,0.9,.3)]
# --- fingers: index, middle, ring, little:  w centre, half width, size scale, dorsal shift, bottom shift
FING=[(13.0,5.0,.99,-.5,.9),(4.3,5.0,1.03,.3,-.6),(-4.5,4.9,.98,-.3,.6),(-12.7,4.6,.85,-2.2,2.4)]
# sideways spread of each finger down the knuckle face, reference 4FB / cOZ 50.0
FAN=[.9,.3,-.5,-1.6]
# finger rings in (d,z): outer point, inner point (surface), width factor
RINGS=[((15.3,-43.0),(7.0,-35.0),1.07),
       ((14.6,-44.9),(6.2,-37.6),1.09),
       ((9.8,-46.2),(6.0,-38.4),1.0),
       ((-1.0,-46.3),(1.2,-38.4),1.0),
       ((-6.2,-45.0),(.2,-38.0),1.0),
       ((-7.2,-41.0),(.6,-37.6),1.0),
       ((-7.0,-36.0),(1.0,-37.4),1.0),
       ((-3.6,-31.4),(1.7,-37.4),1.0),
       ((2.2,-31.2),(3.2,-37.7),.97)]
TIP=(7.0,-35.2)
TAPER=0.17
CONV=0.08
# --- thumb: centre (d,w,z), half thickness normal to palm, half height, tangent (d,w,z)
THUMB=[((-7.4,12.0,-25.2),6.3,7.4,(-.70,.03,-.71)),
       ((-7.9,11.8,-32.0),4.9,6.9,(-.16,-.12,-.98)),
       ((-7.7,9.4,-35.4),4.6,5.9,(-.02,-.8,-.6)),
       ((-7.9,5.4,-36.8),4.4,5.2,(-.02,-.96,-.27)),
       ((-7.9,1.0,-37.8),4.2,4.9,(0,-.97,-.24)),
       ((-7.6,-3.2,-38.7),3.8,4.4,(.05,-.97,-.24))]
THUMB_TIP=(-7.2,-7.4,-39.6)
# thumb-base mass: hand-placed (d,w,z) for palm points (row, column from the index side)
THENAR={(2,0):(-4.4,13.2,-13.6),(2,1):(-7.8,10.2,-13.6),(2,2):(-9.4,6.4,-13.6),(2,3):(-9.6,3.2,-13.6),(2,4):(-9.4,-.2,-13.8),
        (3,0):(-4.0,18.0,-21.0),(3,2):(-9.4,3.4,-21.0),(3,3):(-9.3,.4,-21.0),(3,4):(-9.2,-2.4,-20.8),
        (4,0):(-3.0,18.8,-31.4),(4,1):(-4.4,11.4,-33.0),(4,2):(-7.6,3.8,-31.0),(4,3):(-8.0,.2,-29.6),(4,4):(-7.4,-4.0,-29.2),(4,5):(-6.8,-7.6,-29.2)}
WEB=[(-1.5,-1.6,.4),(.3,2.6,-.1)]   # (d,z,w) offset of the index-side web points on the last two palm rows
SQ=.72            # corner fraction: .707 round, 1 square

DBG=0
def cage():
    V=[];F=[]
    def add(p): V.append(np.array(p,float)); return len(V)-1
    nc=8
    edges=[FING[0][0]+FING[0][1]]
    for i in range(3): edges.append((FING[i][0]-FING[i][1]+FING[i+1][0]+FING[i+1][1])/2)
    edges.append(FING[3][0]-FING[3][1])
    cols=[]
    for i in range(4): cols+=[edges[i],(edges[i]+edges[i+1])/2]
    cols.append(edges[4]); mid=(cols[0]+cols[-1])/2; half=(cols[0]-cols[-1])/2
    u=[(c-mid)/half for c in cols]                       # +1 index .. -1 little
    grid=[]                                              # grid[row][depth 0 dorsal,1 mid,2 palmar][col]
    for r,(D,P,wi,wl,crown,val) in enumerate(ROWS):
        D=np.array(D);P=np.array(P);g=[[],[],[]]
        blend=np.clip((r-3)/2,0,1)
        for k in range(3):
            for c in range(nc+1):
                uu=u[c]; w=(wi+wl)/2+(wi-wl)/2*uu
                t=k/2; q=D*(1-t)+P*t
                rnd=abs(uu)**3
                if k!=1:
                    w=(wi+wl)/2+(w-(wi+wl)/2)*(1-.13*rnd)
                    s=1 if k==0 else -1
                    dd=(crown*(1-uu*uu)-(2.6-.6*blend)*rnd)*s*(1 if k==0 else .7)
                    if k==0:
                        f=min(c//2,3) if c%2 else None
                        if c%2==0 and 0<c<nc: dd-=val
                        dd+=blend*np.interp(-w,[-14.6,-4.6,5.4,14.8],[-.2,.6,.1,-1.6])
                    if k==2: dd-=[0,.4,1.6,2.6,1.6,0][r]*np.exp(-((uu-.55)/.4)**2)   # thumb-base mass
                    if k==2 and r in(3,4): dd+=np.interp(-uu,[0,1],[0,2.6])   # little-finger edge of the palm rolls away
                    q=q+np.array([dd,0])
                    if k==2 and r==4: q[1]-=np.interp(uu,[.5,1],[0,2.])   # web hangs low over the index curl
                    if k==2 and r==5: q+=np.interp(uu,[.5,1],[0,1])*np.array([-1.0,1.6])
                    ro=[1,1,1,.92,.75,.4][r]; t0=np.radians([20,20,22,27,33,38][r]);th=t0+(np.pi-2*t0)*c/nc; cd=(D[0]+P[0])/2; R=(D[0]-P[0])/2
                    w=w*(1-ro)+ro*((wi+wl)/2+(wi-wl)/2*np.cos(th)); q[0]=q[0]*(1-ro)+ro*(cd+s*R*np.sin(th))
                elif c==0 and r>=4: q=q+np.array(WEB[r-4][:2]);w+=WEB[r-4][2]   # thumb web
                g[k].append(add((q[0],w,q[1])))
        grid.append(g)
    def ring(g): return g[0]+[g[1][nc]]+g[2][::-1]+[g[1][0]]
    for a,b in zip(grid,grid[1:]):
        A,B=ring(a),ring(b); n=len(A)
        for i in range(n): F.append((A[i],A[(i+1)%n],B[(i+1)%n],B[i]))
    g=grid[0]                                            # wrist cap
    for k in range(2):
        for c in range(nc): F.append((g[k][c],g[k+1][c],g[k+1][c+1],g[k][c+1]))
    # shared interior verts at mid-depth were added for all rows; unused ones get pruned later
    L=grid[-1]
    def ringpts(cen,wd,ax_w,ax_n,hw,hn):
        o=[(0,1),(-1,1),(-1,0),(-1,-1),(0,-1),(1,-1),(1,0),(1,1)]
        out=[]
        for a,b in o:
            k=SQ if a and b else 1
            out.append(cen+ax_w*hw*a*k+ax_n*hn*b*k)
        return out
    def loft(base,rings,tipc):
        prev=base
        for pts in rings:
            pts=[np.array(p) for p in pts];best=min(range(8),key=lambda s:sum(np.sum((V[prev[i]]-pts[(i+s)%8])**2) for i in range(8)))
            cur=[add(pts[(i+best)%8]) for i in range(8)]
            for i in range(8): F.append((prev[i],prev[(i+1)%8],cur[(i+1)%8],cur[i]))
            prev=cur
        c=add(tipc)
        return prev,c
    for i,(wc,hw,sc,ds,bz) in enumerate(FING):
        c=2*i
        base=[L[0][c+1],L[0][c+2],L[1][c+2],L[2][c+2],L[2][c+1],L[2][c],L[1][c],L[0][c]]
        rs=[]
        for k_,(O,I,wf) in enumerate(RINGS):
            t_=min(1,max(0,(k_-1)/5));wf*=1-TAPER*t_;wr=wc-CONV*t_*(wc-1.)   # fingers thin and close up toward the tips
            O=np.array(O);I=np.array(I)
            if i: I=I+(np.array([3.2,-36.])-I)*.75+(I-O)/np.linalg.norm(I-O)*1.2   # hidden curls are closed
            piv=np.array([4.,-35.])
            f=lambda q:piv+(q-piv)*sc
            O2=f(O);I2=f(I)
            wr+=FAN[i]*max(0,(-O[1]-36)/10)
            O2=O2+np.array([ds*np.clip((O[0]-2)/14,0,1),bz*np.clip((-34-O[1])/8,0,1)*(.6 if sc<.95 else 1)])
            cen=(O2+I2)/2;n=(O2-I2);h=np.linalg.norm(n)/2;n/=2*h
            cen3=np.array([cen[0],wr,cen[1]]);nn=np.array([n[0],0,n[1]])
            rs.append(ringpts(cen3,None,np.array([0,1.,0]),nn,hw*wf,h))
        t=np.array(TIP);t=np.array([4.,-35.])+(t-np.array([4.,-35.]))*sc
        last,tc=loft(base,rs,(t[0],wr,t[1]))
        cap(F,V,last,tc)
    # thumb: replaces a 2x2 patch wrapped round the index/palmar corner, rows 2..4
    for (rr,cc_),p in THENAR.items(): V[grid[rr][2][cc_]]=np.array(p,float)
    q=lambda r,j:grid[r][2][j]
    ra,rb=2,4
    patch=[{q(r,j),q(r,j+1),q(r+1,j),q(r+1,j+1)} for r in range(ra,rb) for j in(0,1)]
    F[:]=[f for f in F if set(f) not in patch]
    base=[q(ra,1),q(ra,0),q(ra+1,0),q(rb,0),q(rb,1),q(rb,2),q(ra+1,2),q(ra,2)]
    rs=[]
    for C,hn,hh,T in THUMB:
        T=np.array(T,float);T/=np.linalg.norm(T);nx=np.array([-1.,0,0]);nx-=T*(nx@T);nx/=np.linalg.norm(nx);h=np.cross(nx,T)
        pts=ringpts(np.array(C),None,h,nx,hh,hn);rs.append(pts)
    # keep winding of base ring
    def wind(p,c): 
        p=np.array(p);return sum(np.cross(p[i]-c,p[(i+1)%8]-c) for i in range(8))
    b=np.array([V[i] for i in base]);bn=wind(b,b.mean(0))
    T0=np.array(THUMB[0][3])
    out=[]
    s0=np.sign(bn@np.array([-1.,0,0]))
    for (C,_,_,T),p in zip(THUMB,rs):
        if np.sign(wind(p,np.array(C))@np.array(T,float))!=s0: p=p[::-1]
        out.append(p)
    if DBG: print('base',np.round([V[i] for i in base],1).tolist(),'\nring',np.round(out[0],1).tolist(),'\nside',[np.round(V[grid[r][1][0]],1).tolist() for r in range(6)],'\nr5',np.round([V[grid[5][2][k]] for k in range(4)],1).tolist())
    last,tc=loft(base,out,THUMB_TIP);cap(F,V,last,tc)
    used=sorted({i for f in F for i in f});m={o:n for n,o in enumerate(used)}
    return np.array([V[i] for i in used]),orient([tuple(m[i] for i in f) for f in F],np.array([V[i] for i in used]))

def cap(F,V,r,c):
    """2x2 quad cap; ring corners are the odd-indexed (diagonal) points."""
    cen=V[c];d=[np.linalg.norm(V[i]-np.mean([V[j] for j in r],0)) for i in r]
    # mids are the ring points whose neighbours are corners: parity decided by authoring order
    par=0 if sum(ang(V,r,i) for i in range(0,8,2))>=sum(ang(V,r,i) for i in range(1,8,2)) else 1
    for k in range(par,8+par,2): F.append((r[k%8],r[(k+1)%8],r[(k+2)%8],c))
def ang(V,r,i):
    a=V[r[i-1]]-V[r[i]];b=V[r[(i+1)%8]]-V[r[i]];return np.arccos(np.clip(a@b/np.linalg.norm(a)/np.linalg.norm(b),-1,1))

def orient(F,V):
    """consistent winding by flood fill, then outward by signed volume"""
    E={}
    for i,f in enumerate(F):
        for a,b in zip(f,f[1:]+f[:1]): E.setdefault(frozenset((a,b)),[]).append(i)
    bad=[e for e,l in E.items() if len(l)!=2]
    assert not bad,('open/nonmanifold edges',len(bad))
    F=list(F);seen={0};st=[0]
    while st:
        i=st.pop();f=F[i]
        for a,b in zip(f,f[1:]+f[:1]):
            for j in E[frozenset((a,b))]:
                if j in seen: continue
                g=F[j]
                if (a,b) in zip(g,g[1:]+g[:1]): F[j]=g[::-1]
                seen.add(j);st.append(j)
    assert len(seen)==len(F)
    vol=sum(V[f[0]]@np.cross(V[f[1]],V[f[2]])+V[f[0]]@np.cross(V[f[2]],V[f[3]]) for f in F)
    return F if vol>0 else [f[::-1] for f in F]

def topo(F,n):
    F=np.array(F);E={}
    ef=[]
    fe=np.zeros_like(F)
    for i,f in enumerate(F.tolist()):
        for k in range(4):
            e=tuple(sorted((f[k],f[(k+1)%4])))
            if e not in E: E[e]=len(E);ef.append([])
            fe[i,k]=E[e];ef[E[e]].append(i)
    return F,np.array(list(E)),np.array(ef),fe
def cc(V,T):
    F,E,ef,fe=T;n=len(V)
    fp=V[F].mean(1);ep=(V[E].sum(1)+fp[ef].sum(1))/4;mid=V[E].mean(1)
    val=np.zeros(n);Q=np.zeros((n,3));R=np.zeros((n,3))
    for k in range(4): np.add.at(Q,F[:,k],fp);np.add.at(val,F[:,k],1)
    for k in range(2): np.add.at(R,E[:,k],mid)
    val=val[:,None];vp=(Q/val+2*R/val+(val-3)*V)/val
    return vp,ep,fp
def subdivide(V,F):
    T=topo(F,len(V));vp,ep,fp=cc(V,T);F,E,ef,fe=T;n=len(V);m=len(E);out=[]
    for i,f in enumerate(F.tolist()):
        for k in range(4): out.append((f[k],n+int(fe[i,k]),n+m+i,n+int(fe[i,k-1])))
    return np.vstack([vp,ep,fp]),out
def surface():
    S,F=cage();T=topo(F,len(S));C=S.copy()
    for _ in range(SOLVE): C+=.8*(S-cc(C,T)[0])
    return subdivide(C,F)
def ball(n=24,m=12):
    V=[(0,0,BALL_R)];F=[]
    for i in range(1,m):
        a=np.pi*i/m
        V+=[(BALL_R*np.sin(a)*np.cos(2*np.pi*j/n),BALL_R*np.sin(a)*np.sin(2*np.pi*j/n),BALL_R*np.cos(a)) for j in range(n)]
    V.append((0,0,-BALL_R));s=len(V)-1
    for j in range(n):
        k=(j+1)%n;F.append((0,1+j,1+k));F.append((s,1+(m-2)*n+k,1+(m-2)*n+j))
        for i in range(m-2): F.append((1+i*n+j,1+(i+1)*n+j,1+(i+1)*n+k,1+i*n+k))
    return V,F
def place(V):
    a=np.radians(YAW);d,w,z=np.asarray(V).T          # d -> (cos a,-sin a), w -> (-sin a,-cos a)
    return np.stack([d*np.cos(a)-w*np.sin(a),-d*np.sin(a)-w*np.cos(a),z],1)
def build(side='L',bony=False):
    """bony: Master Bao. Slimmer, longer fingers and tendon ridges down the back."""
    global FING,ROWS
    keep=FING,ROWS
    if bony:
        FING=[(w,h*.92,k*1.06,d,b) for w,h,k,d,b in FING]
        ROWS=ROWS[:3]+[(*r[:5],v) for r,v in zip(ROWS[3:],(.5,1.2,2.3))]
    try: V,F=surface()
    finally: FING,ROWS=keep
    V=place(V);bv,bf=ball()
    # (d,w,z)->(x,y,z) is a reflection, so wind the other way
    return [([tuple(map(float,v)) for v in V],[tuple(int(i) for i in f[::-1]) for f in F],SKIN,ROUGH),
            ([tuple(map(float,v)) for v in bv],bf,SKIN,ROUGH)]
