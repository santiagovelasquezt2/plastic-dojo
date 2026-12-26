"""Seat the reference-matched fist on a fighter rig. Shared by both character builders.

The shape lives in fist_retail.py alone. To swap it, replace that file with
any module exposing build(side) -> [(verts, faces, '#hex', roughness)]: left
hand hanging, origin at the wrist ball centre, +X away from the body, -Y to
the front, -Z down, one unit per selector pixel. Its colours are ignored.
The fighter's palette supplies the finish and COVER the outfit's covering.
"""
import math

import bpy
import numpy as np
from mathutils import Vector

import fist_retail

YAW = math.radians(getattr(fist_retail, 'YAW', 15.0))
BALL_R = getattr(fist_retail, 'BALL_R', 9.0)
THICK = .7  # Moulded relief of a covering above the skin.


# Coverings are signed distances in units, positive under the cloth. d runs
# from the palm to the back of the hand, w from little finger to index, z up.
def _capsule(p, a, b, r):
    a, b = np.array(a, float), np.array(b, float)
    t = np.clip((p-a) @ (b-a) / ((b-a) @ (b-a)), 0, 1)
    return np.linalg.norm(p-a-t[:, None]*(b-a), axis=1) - r


def _full_glove(p):
    # Red ninja. Black from below the bare ball, over the back and the
    # fingers. The thumb and the tucked fingertips stay bare.
    d, _, z = p.T
    grip = np.maximum(np.maximum(d+4.6, -40.6-z), z+28)
    tip = _capsule(p, (-5, 13.9, -34.6), (3, 13.9, -33.8), 5)
    return np.minimum(np.minimum(-8.7-z, grip), tip)


def _fingerless(p):
    # Master Ren. Wrist and back, cut on the diagonal from the thumb root down to
    # the little finger. Every finger and the thumb base are bare.
    d, w, z = p.T
    return z - np.maximum(-23.9 - .6*d + .46*w, -33)


def _tape(p):
    # Wrapped hands: wrist to the knuckle line, fingers and thumb bare.
    d, _, z = p.T
    thumb = np.maximum(d+7.5, z+24)
    return np.minimum(z+33, np.where(z < -24, d+7.5, np.maximum(thumb, 3)))


COVER = {'bare': None, 'full_glove': _full_glove, 'fingerless': _fingerless, 'tape': _tape}


def _split(verts, normals, faces, field, level):
    """Cut the triangles cleanly along field == level."""
    verts, normals, field = list(verts), list(normals), list(field)
    cuts, out = {}, []

    def cut(a, b):
        key = (min(a, b), max(a, b))
        if key not in cuts:
            a, b = key
            t = (level-field[a])/(field[b]-field[a])
            n = normals[a]*(1-t)+normals[b]*t
            cuts[key] = len(verts)
            verts.append(verts[a]*(1-t)+verts[b]*t)
            normals.append(n/max(np.linalg.norm(n), 1e-9))
            field.append(level)
        return cuts[key]

    for f in faces:
        above = [field[i] > level for i in f]
        if all(field[i] >= level for i in f) or all(field[i] <= level for i in f):
            out.append(f)
            continue
        ring = []
        for k in range(3):
            a, b = f[k], f[(k+1) % 3]
            ring.append(a)
            if above[k] != above[(k+1) % 3] and field[a] != level and field[b] != level:
                ring.append(cut(a, b))
        # Start the fan on a cut so no triangle straddles the level.
        start = next(i for i, v in enumerate(ring) if field[v] == level)
        ring = ring[start:]+ring[:start]
        if len(ring) == 5 and field[ring[2]] == level:
            out += [ring[:3], [ring[2], ring[3], ring[4]], [ring[2], ring[4], ring[0]]]
        else:
            out += [[ring[0], ring[i], ring[i+1]] for i in range(1, len(ring)-1)]
    return np.array(verts), np.array(normals), out, np.array(field)


def _object(hand, name, mat, verts, faces, side, scale):
    mirror = np.array([side, 1, 1])
    used = sorted({i for f in faces for i in f})
    index = {old: new for new, old in enumerate(used)}
    points = np.asarray(verts, float)[used]
    faces = [[index[i] for i in f] for f in faces]
    if side < 0:
        faces = [f[::-1] for f in faces]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([Vector(p) for p in points*mirror*scale], [], faces)
    mesh.materials.append(mat)
    # Only the moulding grain samples these. Project along the main axis.
    uv = mesh.uv_layers.new()
    for f in mesh.polygons:
        f.use_smooth = True
        a, b = ((1, 2), (0, 2), (0, 1))[int(np.argmax(np.abs(f.normal)))]
        for loop in f.loop_indices:
            p = points[mesh.loops[loop].vertex_index]
            uv.data[loop].uv = ((p[a]+62)/85, (p[b]+62)/85)
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(ob)
    ob.parent = hand
    return ob


def _socket(hand, name, mat, axis, opening, scale):
    """Thin cup on the forearm, leaving a dark hairline around the ball."""
    axis = Vector(axis).normalized()
    u = axis.orthogonal().normalized()
    v = axis.cross(u)
    rim = math.radians(opening)
    profile = [(a, BALL_R+.7) for a in np.linspace(.02, rim-.05, 5)]
    profile += [(rim, BALL_R+.55), (rim, BALL_R+.4)]
    profile += [(a, BALL_R+.3) for a in np.linspace(rim-.05, .02, 5)]
    n = 24
    verts = [((u*math.cos(b)+v*math.sin(b))*math.sin(a)+axis*math.cos(a))*r*scale + hand.location
             for a, r in profile for b in np.linspace(0, 2*math.pi, n, endpoint=False)]
    faces = [[j*n+i, (j+1)*n+i, (j+1)*n+(i+1) % n, j*n+(i+1) % n]
             for j in range(len(profile)-1) for i in range(n)]
    faces += [list(range(n)), list(reversed(range(len(verts)-n, len(verts))))]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.materials.append(mat)
    uv = mesh.uv_layers.new()
    for f in mesh.polygons:
        f.use_smooth = len(f.vertices) == 4
        for loop in f.loop_indices:
            p = (mesh.vertices[mesh.loops[loop].vertex_index].co-hand.location)/scale
            uv.data[loop].uv = ((p.x+12)/24, (p.y+12)/24)
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(ob)
    ob.parent = hand.parent
    return ob


def fit(hand, side, scale, skin, cover='bare', cover_mat=None, ball_mat=None,
        socket_mat=None, axis=(0, 0, 1), opening=57, bony=False):
    """side is +1 for the left hand, -1 for the right. axis points up the forearm."""
    label = 'L' if side > 0 else 'R'
    ball_mat = ball_mat or skin
    pieces = fist_retail.build('L', bony=bony)
    balls = [p for p in pieces if np.linalg.norm(p[0], axis=1).max() < BALL_R*1.1]
    if len(balls) != 1:
        raise ValueError('fist_retail.build() must return exactly one wrist ball')
    verts, faces = balls[0][:2]
    _object(hand, 'WristBall'+label, ball_mat, verts, faces, side, scale)
    _socket(hand, 'WristSocket'+label, socket_mat or ball_mat, axis, opening, scale)

    field = COVER[cover]
    for piece in pieces:
        if piece is balls[0]:
            continue
        verts, faces = np.asarray(piece[0], float), piece[1]
        if field is None:
            _object(hand, 'Fist', skin, verts, faces, side, scale)
            continue
        whole = bpy.data.meshes.new('Normals')
        whole.from_pydata(verts.tolist(), [], faces)
        whole.calc_loop_triangles()
        tris = [list(t.vertices) for t in whole.loop_triangles]
        normals = np.array([v.normal for v in whole.vertices])
        bpy.data.meshes.remove(whole)
        x, y, z = verts.T
        frame = np.stack([x*math.cos(YAW)-y*math.sin(YAW), -x*math.sin(YAW)-y*math.cos(YAW), z], 1)
        under = field(frame)
        # The skin carries on below the hem. Drop what the cloth hides.
        bare = [f for f in tris if min(under[i] for i in f) < 1.5]
        _object(hand, 'Fist', skin, verts, bare, side, scale)
        for level in (0., .5):
            verts, normals, tris, under = _split(verts, normals, tris, under, level)
        # Roll the hem up from just inside the skin to the full thickness.
        lift = np.interp(under, [0, .5, 1.5], [-.3, .55*THICK, THICK])
        cloth = [f for f in tris if min(under[i] for i in f) >= 0]
        _object(hand, 'Glove' if cover != 'tape' else 'Tape', cover_mat,
                verts+normals*lift[:, None], cloth, side, scale)
