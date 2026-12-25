"""OPEN hand (reference block / flat palm pose), partner of the caged fist. One closed skin over a lofted palm + tapered tubes.
Run `blender -b --python open_hand.py` to write game/assets/characters/open_hands.glb: PalmL/R and FingersL/R, split
where the fingerless glove ends. glade_ready_stance.gd swaps them in while a fighter blocks (reference 5bf 242.9-244.1 s).
LEFT hand hanging, units = reference px, origin = wrist-ball centre, +X outward, -Y front, -Z down.
Hand frame before YAW: x = back of hand(+)/palm(-), w = index(+)/little(-), z = -fingertips.
Outline numbers were read off the reference flat palm (UMZ 26.093 s), ball centre to middle tip = 820 px = LEN units."""
import math
import numpy as np

YAW = -19.0                    # same turn as the fist (fist_retail.YAW)
SCALE = 1.70 / 335             # build_fighter.SCALE
BALL_R = 8.4                   # hidden inside the fighter's own wrist ball
LEN = 81.0                     # 8% under the flat palm: the blocking hand reads smaller
TRIS, VOXEL = 4200, .8
PLUMP = 1.02                   # the block hands read fuller than the flat palm outline
U = LEN / 820
# palm: image row y, little-side edge, index-side edge (reference px), half thickness (units), centre depth x (units)
PALM = [(960, 428, 572, 7.8, 0), (850, 426, 574, 7.8, 0), (822, 422, 580, 7.7, 0), (790, 398, 602, 7.6, .2), (750, 372, 620, 7.5, .5),
        (700, 347, 654, 7.4, .8), (650, 331, 672, 7.7, .8), (600, 321, 668, 7.4, 1.0), (550, 317, 657, 6.7, 1.2), (500, 316, 649, 5.6, 1.5),
        (450, 316, 645, 4.3, 1.8), (400, 316, 650, 3.2, 1.9), (330, 309, 650, 2.6, 2.0)]
WEB = [(300, 440), (350, 428), (385, 420), (430, 402), (475, 397), (520, 396), (560, 404), (610, 440), (655, 480)]   # palm end line
# Tips are fanned wider than the flat palm: the blocking hand is splayed (5bf 243.35 s).
# fingers: root (x, y) px, tip end (x, y) px, radii root / mid joint / end joint / tip, root depth, joint bends towards the palm
FING = [((612, 480), (650, 150), (3.95, 3.8, 3.6, 3.1), 1.9, (6, 12, 11)),
        ((521, 470), (522, 78), (3.95, 3.8, 3.6, 3.15), 2.5, (6, 13, 12)),
        ((432, 475), (378, 122), (3.9, 3.7, 3.5, 3.05), 2.1, (8, 14, 13)),
        ((353, 490), (268, 252), (3.5, 3.05, 2.85, 2.55), 1.2, (10, 15, 13))]
SEG = (.44, .31, .25)
# thumb: (x, y) px, depth, radius
# The thumb swings toward the palm, so it shows ahead of the fingers from the side.
THUMB = [((574, 722), .5, 5.9), ((672, 612), -6, 5.3), ((708, 520), -15, 4.3), ((728, 445), -23, 3.6)]


def _px(p, x=0.): return np.array([x, -(p[0] - 500) * U, (p[1] - 900) * U])
def _rz(a):
    c, s = math.cos(math.radians(a)), math.sin(math.radians(a)); return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])


def _spline(t, y, q):
    """Monotone-safe cubic through the table rows."""
    t, y = np.asarray(t, float), np.asarray(y, float); m = np.gradient(y, t)
    i = np.clip(np.searchsorted(t, q) - 1, 0, len(t) - 2); h = t[i + 1] - t[i]; s = np.clip((q - t[i]) / h, 0, 1)
    return (y[i] * (1 + 2 * s) * (1 - s) ** 2 + h * m[i] * s * (1 - s) ** 2 + y[i + 1] * s * s * (3 - 2 * s) - h * m[i + 1] * s * s * (1 - s))


def joints():
    out = []
    for r, t, rad, x, bend in FING:
        a, e = _px(r, x), _px(t, x); d = e - a; L = np.linalg.norm(d) - rad[3]; d /= np.linalg.norm(d); p = [a]; ang = 0
        for s, b in zip(SEG, bend):
            ang += math.radians(b); p.append(p[-1] + L * s * (d * math.cos(ang) + np.array([-1, 0, 0]) * math.sin(ang)))
        out.append((p, tuple(r * PLUMP for r in rad)))
    return out


def cone(P, a, b, ra, rb):
    d = b - a; q = P - a; t = np.clip(q @ d / (d @ d), 0, 1); t = t[..., None]
    return np.linalg.norm(q - t * d, axis=-1) - (ra + (rb - ra) * t[..., 0])
def smin(a, b, k):
    h = np.maximum(k - np.abs(a - b), 0) / k; return np.minimum(a, b) - h * h * k * .25


_T = np.array(PALM, float)[::-1]
_Q = np.linspace(330, 960, 1261); _C = [_spline(_T[:, 0], _T[:, i], _Q) for i in range(1, 5)]
_J = joints()


def field(P):
    x, w, y = P[:, 0], -P[:, 1] / U + 500, P[:, 2] / U + 900
    l, r, b, c = (np.interp(y, _Q, k) for k in _C)
    m, a = (l + r) / 2, (r - l) / 2 * U; u, v = (w - m) * U / a, (x - c) / b          # palm: rounded-slab cross-sections
    n = 2 + .2 * np.clip((800 - y) / 200, 0, 1); q = (np.abs(u) ** n + np.abs(v) ** n + 1e-9) ** (1 / n)
    g = np.sqrt((np.abs(u) ** (n - 1) / a) ** 2 + (np.abs(v) ** (n - 1) / b) ** 2) / np.maximum(q, 1e-3) ** (n - 1)
    palm = np.where(q < .3, -.7 * b, (q - 1) / np.maximum(g, 1 / 40))
    web = (np.interp(w, *np.array(WEB, float).T) - 8 - y) * U                             # stop at the finger webs, rounded lip
    palm = -smin(-palm, -web, 9.0); palm = -smin(-palm, (900 - y) * U + 2, 1.0)
    t = [_px(p, d) for p, d, _ in THUMB]; tr = [k[2] for k in THUMB]
    out = smin(palm, cone(P, t[0], t[1], tr[0], tr[1]), 12)
    th = smin(cone(P, t[1], t[2], tr[1], tr[2]), cone(P, t[2], t[3], tr[2], tr[3]), 5)
    out = smin(out, th, 3.0)
    for p, r in _J:
        f = np.full(len(P), 1e3)
        for i in range(3): f = smin(f, cone(P, p[i], p[i + 1], r[i], r[i + 1]), .8)
        out = smin(out, f, 2.6)
        k = p[0] + np.array([-.2, (0 - p[0][1]) * .38, 21.])                          # tendon ridge fading into the back
        out = smin(out, cone(P, p[0], k, r[0], r[0] - .9), 3.5)
    return smin(out, np.linalg.norm(P, axis=-1) - BALL_R, 1.0)


def _grad(P):
    e = .05; return np.stack([field(P + e * v) - field(P - e * v) for v in np.eye(3)], -1) / (2 * e)


def _tetra():
    """Marching tetrahedra: always a closed manifold."""
    lo = np.array([-34., -34., -LEN - 3]); n = np.ceil((np.array([14., 32., 13.]) - lo) / VOXEL).astype(int) + 1
    ax = [lo[i] + np.arange(n[i]) * VOXEL for i in range(3)]
    G = np.stack(np.meshgrid(*ax, indexing='ij'), -1).reshape(-1, 3); D = field(G); D[np.abs(D) < 1e-6] = 1e-6
    I = np.arange(n.prod()).reshape(n); h = (slice(None, -1), slice(1, None))
    C = [I[h[a], h[b], h[c]].ravel() for a in (0, 1) for b in (0, 1) for c in (0, 1)]
    T = np.concatenate([np.stack([C[0], C[a], C[b], C[7]], 1) for a, b in ((4, 6), (6, 2), (2, 3), (3, 1), (1, 5), (5, 4))])
    s = D[T] < 0; c = s.sum(1); E = []
    for k in (1, 3):
        m = c == k; q = s[m] if k == 1 else ~s[m]; t = np.take_along_axis(T[m], np.argsort(~q, 1, kind='stable'), 1)
        E.append(np.stack([t[:, [0, 1]], t[:, [0, 2]], t[:, [0, 3]]], 1))
    m = c == 2; t = np.take_along_axis(T[m], np.argsort(~s[m], 1, kind='stable'), 1)
    a, b, x, y = t.T; e = lambda i, j: np.stack([i, j], 1)
    E += [np.stack([e(a, x), e(a, y), e(b, y)], 1), np.stack([e(a, x), e(b, y), e(b, x)], 1)]
    E = np.sort(np.concatenate(E), -1); key = E[..., 0].astype(np.int64) * len(G) + E[..., 1]
    u, F = np.unique(key, return_inverse=True); F = F.reshape(-1, 3); i, j = u // len(G), u % len(G)
    V = G[i] + (D[i] / (D[i] - D[j]))[:, None] * (G[j] - G[i])
    N = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]]); fl = (N * _grad(V[F].mean(1))).sum(1) < 0
    F[fl] = F[fl][:, ::-1]; return V, F


def _decimate(V, F):
    import bpy
    me = bpy.data.meshes.new('t'); me.from_pydata(V.tolist(), [], F.tolist()); ob = bpy.data.objects.new('t', me)
    bpy.context.scene.collection.objects.link(ob); m = ob.modifiers.new('d', 'DECIMATE'); m.ratio = TRIS / len(F)
    e = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    V = np.array([v.co[:] for v in e.vertices]); F = np.array([p.vertices[:] for p in e.polygons])
    bpy.data.objects.remove(ob, do_unlink=True); bpy.data.meshes.remove(me); return V, F


def _relax(V, F, n=4):
    e = np.unique(np.sort(np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]), 1), axis=0); e = np.concatenate([e, e[:, ::-1]])
    deg = np.bincount(e[:, 0], minlength=len(V))[:, None]
    for _ in range(n):
        s = np.zeros_like(V); np.add.at(s, e[:, 0], V[e[:, 1]]); d = s / deg - V; g = _grad(V); g /= np.linalg.norm(g, axis=1)[:, None] + 1e-9
        V = V + .35 * (d - (d * g).sum(1)[:, None] * g); V = V - np.clip(field(V), -.4, .4)[:, None] * g
    return V


def _cavity(V, N, F):
    """Crease shading as in build_fighter.bake_recesses, a little stronger: open fingers shade each other less."""
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    tree = BVHTree.FromPolygons([Vector(v) for v in V], F.tolist(), all_triangles=True)
    z = (np.arange(48) + .5) / 24 - 1; r = np.sqrt(1 - z * z); a = 2.39996 * np.arange(48)
    out = []
    for v, n in zip(V, N):
        shadow = 0
        for ray in np.stack([r * np.cos(a), r * np.sin(a), z], 1):
            if n @ ray > 0:
                hit = tree.ray_cast(Vector(v + n * .26), Vector(ray), 10)[3]
                shadow += 0 if hit is None else (n @ ray) * (1 - hit / 10)
        out.append(.1 + .9 * max(0, 1 - shadow / 10) ** 2.2)
    return np.array(out)


def main():
    import os, sys
    import bpy
    here = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, here)
    from fist_fit import _fingerless, _split
    bpy.ops.wm.read_factory_settings(use_empty=True)
    V, F = _tetra(); V, F = _decimate(V, F); V = _relax(V, F)
    N = _grad(V); N /= np.linalg.norm(N, axis=1)[:, None]
    frame = lambda p: p * [1, -1, 1]                                  # d, w, z of fist_fit's coverings
    V, N, F, under = _split(V, N, F.tolist(), _fingerless(frame(V)), 0.)
    F = np.array(F); light = _cavity(V, N, F)
    V, N = V @ _rz(YAW).T, N @ _rz(YAW).T
    for label, side in (('L', 1), ('R', -1)):
        for name, keep in (('Palm', under[F].min(1) >= 0), ('Fingers', under[F].min(1) < 0)):
            used, faces = np.unique(F[keep], return_inverse=True); faces = faces.reshape(-1, 3)[:, ::side]
            mesh = bpy.data.meshes.new(name + label)
            mesh.from_pydata((V[used] * [side, 1, 1] * SCALE).tolist(), [], faces.tolist())
            uv = mesh.uv_layers.new()
            for f in mesh.polygons:
                f.use_smooth = True
                a, b = ((1, 2), (0, 2), (0, 1))[int(np.argmax(np.abs(f.normal)))]
                for loop in f.loop_indices:
                    p = V[used[mesh.loops[loop].vertex_index]]; uv.data[loop].uv = ((p[a] + 62) / 85 % 1, (p[b] + 90) / 113 % 1)
            mesh.normals_split_custom_set_from_vertices((N[used] * [side, 1, 1]).tolist())
            tint = mesh.color_attributes.new(name='Cavity', type='BYTE_COLOR', domain='POINT'); mesh.color_attributes.active_color = tint
            for k, i in enumerate(used): tint.data[k].color = (light[i], light[i], 0, 1)
            bpy.context.scene.collection.objects.link(bpy.data.objects.new(name + label, mesh))
    out = os.path.join(here, '../../assets/characters/open_hands.glb')
    bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', export_vertex_color='ACTIVE', export_materials='NONE')
    print('OPEN', len(V), len(F), V.min(0), V.max(0))


if __name__ == '__main__':
    main()
