"""Helpers for the modeled costume parts. Everything is built by hand from
sections and curves. No reference image or file from the original is read.

Units are metres in the space of the receiving joint, exactly as Godot sees
it: +X is the figure's left (screen right in the front view), +Y is up and
+Z faces the viewer. Points are (x, y, z).
"""
import math
from math import cos, pi, sin
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

OUT = Path(__file__).resolve().parents[3] / 'assets/characters/costume'


def start():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    OUT.mkdir(parents=True, exist_ok=True)


def material(name, color, roughness=.4, image=None):
    """color is sRGB '#rrggbb'. image is an RGB uint8 array, multiplied in."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Roughness'].default_value = roughness
    if image is None:
        rgb = [int(color[i:i+2], 16)/255 for i in (1, 3, 5)]
        shader.inputs['Base Color'].default_value = [
            c/12.92 if c <= .04045 else ((c+.055)/1.055)**2.4 for c in rgb]+[1]
    else:
        pixels = np.asarray(image, np.float32)/255
        h, w = pixels.shape[:2]
        tex = mat.node_tree.nodes.new('ShaderNodeTexImage')
        tex.image = bpy.data.images.new(name, w, h)
        rgba = np.ones((h, w, 4), np.float32)
        rgba[..., :3] = pixels[..., :3]
        tex.image.pixels.foreach_set(rgba[::-1].ravel())
        tex.image.pack()
        mat.node_tree.links.new(tex.outputs[0], shader.inputs['Base Color'])
    return mat


def mottle(base, dark, light, seed, size=128, blotch=.5):
    """Hand-mixed dye: a few octaves of smooth noise, wrapping at the seams."""
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:size, 0:size]/size*2*pi
    field = np.zeros((size, size))
    for k in range(44):
        fx, fy = rng.integers(1, 10), rng.integers(1, 10)
        field += np.cos(fx*x+rng.random()*6.3)*np.cos(fy*y+rng.random()*6.3)/math.hypot(fx, fy)
    field /= np.abs(field).max()
    rgb = [np.array([int(c[i:i+2], 16) for i in (1, 3, 5)], float) for c in (base, dark, light)]
    lo, hi = np.clip(-field*3.2-.25, 0, 1)[..., None]*blotch*1.6, np.clip(field*2-.2, 0, 1)[..., None]*blotch
    return np.uint8(np.clip(rgb[0]*(1-np.clip(lo, 0, 1)-hi*(1-np.clip(lo, 0, 1)))
                            + rgb[1]*np.clip(lo, 0, 1)+rgb[2]*hi*(1-np.clip(lo, 0, 1)), 0, 255))


def group(piece, joint):
    """group('Hair_06', 'Head') makes the node that editor_parts.gd looks up."""
    node = bpy.data.objects.new(f'{piece}__{joint}', None)
    bpy.context.collection.objects.link(node)
    return node


def surface(parent, name, mat, rows, closed=True, caps=True, uv=None, thickness=0, outward=True):
    """Skin a list of rings (or open strips), each a list of (x, y, z).

    Normals are made consistent automatically. For shells that stay open, set
    caps=False and a thickness so that the inside is visible. uv(row, column)
    is optional and returns (u, v), v going up.
    """
    n, m = len(rows[0]), len(rows)
    verts = [(p[0], -p[2], p[1]) for row in rows for p in row]
    width = n if closed else n-1
    faces, maps = [], []
    for j in range(m-1):
        for i in range(width):
            a, b = j*n+i, j*n+(i+1) % n
            faces.append([a, a+n, b+n, b])
            maps.append([(j, i), (j+1, i), (j+1, i+1), (j, i+1)])
    if closed and caps:
        for j in (0, m-1):
            faces.append([n*j+i for i in range(n)])
            maps.append([(j, i) for i in range(n)])
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.materials.append(mat)
    layer = mesh.uv_layers.new()
    uv = uv or (lambda j, i: (i/width, 1-j/(m-1)))
    layer.data.foreach_set('uv', np.array([uv(j, i) for row in maps for j, i in row], np.float32).ravel())
    for f in mesh.polygons:
        f.use_smooth = len(f.vertices) == 4
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(ob)
    ob.parent = parent
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.remove_doubles(threshold=.00002)
    bpy.ops.mesh.normals_make_consistent(inside=not outward)
    bpy.ops.object.mode_set(mode='OBJECT')
    ob.select_set(False)
    if thickness:
        solid = ob.modifiers.new('Wall', 'SOLIDIFY')
        solid.thickness = thickness
        solid.offset = -1
        dg = bpy.context.evaluated_depsgraph_get()
        ob.data = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
        ob.modifiers.clear()
        for f in ob.data.polygons:
            f.use_smooth = True
    return ob


def spline(keys, steps):
    pts = [np.asarray(k, dtype=float) for k in keys]
    out = []
    for i, (a, b) in enumerate(zip(pts, pts[1:])):
        da = (b-pts[max(0, i-1)])*.5
        db = (pts[min(i+2, len(pts)-1)]-a)*.5
        for k in range(steps):
            t = k/steps
            out.append(a+(b-a)*t*t*(3-2*t)+t*(1-t)*(da*(1-t)-db*t))
    return out+[pts[-1]]


def loft(parent, name, mat, keys, steps=3, n=32, warp=None, **options):
    """Vertical stack of ellipses. Each key is (y, rx, rz[, cx, cz]).

    warp(x, y, z, a) receives an offset from the axis at angle a (0 is front,
    pi/2 is the figure's left) and returns a new one. Use it for folds, brims,
    openings and muscle relief.
    """
    rows = []
    for y, rx, rz, cx, cz in spline([(*p, *([0]*(5-len(p)))) for p in keys], steps):
        row = []
        for i in range(n):
            a = (i*2/n-1)*pi
            p = (rx*sin(a), y, rz*cos(a))
            if warp:
                p = warp(*p, a)
            row.append((cx+p[0], p[1], cz+p[2]))
        rows.append(row)
    return surface(parent, name, mat, rows, **options)


def ball(parent, name, mat, center, radii, n=16):
    x, y, z = center
    a, b, c = radii if isinstance(radii, tuple) else (radii,)*3
    return loft(parent, name, mat, [(y+b*sin(t), a*cos(t), c*cos(t), x, z)
                for t in np.linspace(-1.55, 1.55, n//2+1)], 1, n)


def sweep(parent, name, mat, keys, axis=(1, 0, 0), steps=3, n=8, **options):
    """Tube along a curve. Each key is (x, y, z, w[, h]): half width along
    axis and half height across it. For fingers, locks, straps and piping."""
    pts = spline([(*p, p[3]) if len(p) == 4 else p for p in keys], steps)
    rows, u = [], Vector(axis)
    for j, (x, y, z, w, h) in enumerate(pts):
        t = Vector((pts[min(j+1, len(pts)-1)]-pts[max(0, j-1)])[:3]).normalized()
        if abs(u.dot(t)) > .99:
            u = t.orthogonal()
        v = t.cross(u).normalized()
        u = v.cross(t).normalized()
        rows.append([Vector((x, y, z))+u*float(w*cos(2*pi*i/n))+v*float(h*sin(2*pi*i/n)) for i in range(n)])
    return surface(parent, name, mat, rows, **options)


def mirror(piece, joint_l, joint_r):
    """Copy the finished <piece>__<joint_l> group to the other side."""
    source = bpy.data.objects[f'{piece}__{joint_l}']
    target = group(piece, joint_r)
    for ob in list(source.children):
        copy = bpy.data.objects.new(ob.name, ob.data.copy())
        bpy.context.collection.objects.link(copy)
        copy.parent = target
        for v in copy.data.vertices:
            v.co.x = -v.co.x
        copy.data.flip_normals()
    return target


def _bake(root, reach=.055):
    """COLOR = (occlusion, softbox visibility, 0, 1), as the toy shaders expect."""
    meshes = [ob for ob in root.children if ob.type == 'MESH']
    points, triangles = [], []
    for ob in meshes:
        ob.data.calc_loop_triangles()
        first = len(points)
        points.extend(v.co.copy() for v in ob.data.vertices)
        triangles.extend(tuple(first+i for i in t.vertices) for t in ob.data.loop_triangles)
    if not triangles:
        return
    tree = BVHTree.FromPolygons(points, triangles, all_triangles=True)
    rays = []
    for k in range(32):
        z = (k+.5)/16-1
        r = math.sqrt(1-z*z)
        rays.append(Vector((r*cos(2.39996*k), r*sin(2.39996*k), z)))
    for ob in meshes:
        layer = ob.data.color_attributes.new(name='Cavity', type='BYTE_COLOR', domain='POINT')
        ob.data.color_attributes.active_color = layer
        for v in ob.data.vertices:
            origin = v.co+v.normal*.0014
            shadow = total = 0
            for ray in rays:
                weight = v.normal.dot(ray)
                if weight <= 0:
                    continue
                total += weight
                dist = tree.ray_cast(origin, ray, reach)[3]
                if dist is not None:
                    shadow += weight*(1-dist/reach)
            light = max(0, 1-shadow/max(total, 1e-6))
            layer.data[v.index].color = (light, light, 0, 1)


def export(filename):
    for root in [ob for ob in bpy.context.scene.objects if ob.type == 'EMPTY']:
        merged = {}
        for ob in root.children:
            merged.setdefault(ob.active_material, []).append(ob)
        for obs in merged.values():
            if len(obs) > 1:
                bpy.ops.object.select_all(action='DESELECT')
                for ob in obs:
                    ob.select_set(True)
                bpy.context.view_layer.objects.active = obs[0]
                bpy.ops.object.join()
        _bake(root)
    count = sum(len(ob.data.vertices) for ob in bpy.context.scene.objects if ob.type == 'MESH')
    bpy.ops.export_scene.gltf(filepath=str(OUT/f'{filename}.glb'), export_format='GLB', export_yup=True,
        export_vertex_color='ACTIVE', export_animations=False, export_cameras=False,
        export_lights=False, export_tangents=False, export_texcoords=True)
    print(f'[COSTUME] {filename}: {count} vertices')
