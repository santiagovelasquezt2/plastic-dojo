"""Procedural clenched hand for the toy fighters. NumPy only, no asset input.

The hand is one blended implicit surface, polygonised with surface nets, so
the knuckles, thumb root and finger creases read as a single moulded part.

Frame, in builder units: u runs out through the back of the hand, v runs
from the wrist pivot to the punching face, w points to the thumb side.
"""
import numpy as np

# (u, v, w, radius) along each centre line, knuckle to buried fingertip.
_INDEX = [(11.2,33,11.2,5.2),(12.3,40,11.4,5.0),(9.6,44.9,11.5,4.75),(3,46,11.4,4.6),
          (-5.2,45.3,11.1,4.6),(-9.4,41.3,10.8,4.4),(-8.2,37,10.3,3.9),(-3.6,35.6,8.6,3.4)]
# (w offset, breadth, knuckle reach, inward set) for the other three fingers.
_FINGERS = [(0,1,0,0),(-7.9,1.03,.9,-.3),(-15.6,.98,.2,.3),(-22.7,.88,-1.9,1.4)]
_THUMB = [(-.8,8,4.5,6.4),(-5.8,17,8.6,7.3),(-11.4,26,11.4,7.2),(-15.3,33.2,10.6,6.1),
          (-16.8,37.6,6.4,5.0),(-16.6,39.4,.6,4.5),(-15.8,39.6,-4.6,4.0)]
_PALM = [(11.2,5.2),(3.6,5.9),(-4.1,5.8),(-10.9,5.1)]


def _curve(keys, steps=5):
    pts = np.asarray(keys,float)
    ends = np.vstack([2*pts[0]-pts[1],pts,2*pts[-1]-pts[-2]])
    out = []
    for a,b,c,d in zip(ends,ends[1:],ends[2:],ends[3:]):
        for t in np.arange(steps)/steps:
            out.append(.5*(2*b+(c-a)*t+(2*a-5*b+4*c-d)*t*t+(3*b-a-3*c+d)*t**3))
    return np.array(out+[pts[-1]])


def _tube(p, keys, steps=5):
    """Distance to a chain of round cones."""
    pts = _curve(keys,steps) if steps else np.asarray(keys,float)
    best = np.full(p.shape[:-1],1e9)
    for a,b in zip(pts,pts[1:]):
        ab = b[:3]-a[:3]
        t = np.clip(((p-a[:3])@ab)/max(ab@ab,1e-9),0,1)
        near = np.linalg.norm(p-a[:3]-t[...,None]*ab,axis=-1)
        best = np.minimum(best,near-(a[3]+t*(b[3]-a[3])))
    return best


def _blend(a, b, k):
    h = np.clip(.5+.5*(b-a)/k,0,1)
    return b+(a-b)*h-k*h*(1-h)


def _ramp(x, a, b):
    t = np.clip((x-a)/(b-a),0,1)
    return t*t*(3-2*t)


def _palm(p):
    d = _tube(p,[(0,2,0,6.9),(.6,9,0,6.7),(2.4,15,0,7.4)],0)
    for w,r in _PALM:
        d = _blend(d,_tube(p,[(1.2,9,w*.28,6),(6.6,22,w*.8,r+1.2),(10.6,33.5,w,r)],3),4)
    # The heel fills the inside of the hand up to the folded fingertips.
    for w in (5,-3,-10):
        d = _blend(d,_tube(p,[(0,13,w*.5,6),(2.2,24,w*.95,6.6),(4,33,w,5.6)],0),4)
    return d


def _thumb(p):
    return _tube(p,_THUMB)


def _wrist(p):
    return np.linalg.norm(p,axis=-1)-8.5


def hand_field(p):
    v,u = p[...,1],p[...,0]
    d = _blend(_palm(p),_wrist(p),1.6)
    fingers = np.full(p.shape[:-1],1e9)
    for dw,breadth,reach,inset in _FINGERS:
        keys = [(a-inset*(a>0)+inset*.6*(a<0),b+reach*_ramp(b,30,44),c+dw,r*breadth)
                for a,b,c,r in _INDEX]
        fingers = _blend(fingers,_tube(p,keys),.55)
    # Knuckles flow out of the back of the hand; the curled tips stay crisp.
    d = _blend(d,fingers,.5+3.2*_ramp(u,2,12)*(1-_ramp(v,37,45)))
    return _blend(d,_thumb(p),.45+4.6*(1-_ramp(v,22,33)))


def glove_field(p):
    """Fingerless leather shell: covers the wrist, palm and back only."""
    shell = np.minimum(_blend(_palm(p),_wrist(p),1.6),hand_field(p))-.85
    u,v,w = p[...,0],p[...,1],p[...,2]
    hem = v-(30.5+.22*u-.055*np.abs(w+3)**1.2)
    thumb_hole = 2.0-_tube(p,_THUMB[1:])
    front = (w-(4.5+.62*(u+2)-.0*v))*.8
    front = np.minimum(front,v-11)
    return np.maximum(np.maximum(shell,hem),np.maximum(thumb_hole,front))


def polygonise(field, step=1.05, low=(-26,-10,-21), high=(22,56,23)):
    """Naive surface nets with Newton projection. Returns verts and quads."""
    axes = [np.arange(a,b+step,step) for a,b in zip(low,high)]
    grid = np.stack(np.meshgrid(*axes,indexing='ij'),-1)
    values = field(grid)
    inside = values < 0
    cells = tuple(n-1 for n in values.shape)
    total,count = np.zeros((*cells,3)),np.zeros(cells)
    crossings = []
    for axis in range(3):
        head = [slice(None)]*3
        tail = [slice(None)]*3
        head[axis],tail[axis] = slice(1,None),slice(None,-1)
        a,b = values[tuple(tail)],values[tuple(head)]
        cut = inside[tuple(tail)] != inside[tuple(head)]
        t = np.where(cut,a/np.where(cut,a-b,1),0)
        point = grid[tuple(tail)].copy()
        point[...,axis] += t*step
        crossings.append((cut,inside[tuple(tail)]))
        others = [i for i in range(3) if i != axis]
        for i in (0,1):
            for j in (0,1):
                # Each edge is shared by four cells around its axis.
                src,dst = [slice(None)]*3,[slice(None)]*3
                for o,k in zip(others,(i,j)):
                    src[o] = slice(k,cells[o]+k)
                total[tuple(dst)] += (point*cut[...,None])[tuple(src)]
                count[tuple(dst)] += cut[tuple(src)]
    used = count > 0
    index = np.full(cells,-1)
    index[used] = np.arange(used.sum())
    verts = total[used]/count[used][:,None]
    faces = []
    for axis,(cut,start) in enumerate(crossings):
        o1,o2 = [(1,2),(2,0),(0,1)][axis]
        where = np.argwhere(cut)
        keep = np.all([(where[:,o] > 0)&(where[:,o] < cells[o]) for o in (o1,o2)],axis=0)
        where = where[keep]
        ring = []
        for i,j in ((1,1),(0,1),(0,0),(1,0)):
            c = where.copy()
            c[:,o1] -= i
            c[:,o2] -= j
            ring.append(index[tuple(c.T)])
        quad = np.stack(ring,1)
        flip = ~start[tuple(where.T)]
        quad[flip] = quad[flip][:,::-1]
        faces.append(quad)
    for _ in range(3):
        e = .05
        g = np.stack([(field(verts+d)-field(verts-d))/(2*e) for d in np.eye(3)*e],-1)
        move = -field(verts)[:,None]*g/np.maximum((g*g).sum(-1,keepdims=True),.25)
        verts = verts+np.clip(move,-.4*step,.4*step)
    return verts,np.concatenate(faces)
