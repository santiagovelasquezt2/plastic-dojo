"""Turn a seat and its leg shells into one continuous garment, then cut it
back into the same named parts. Shared by both character builders.

Separate shells always show where they cross. The parts written here meet edge
to edge with equal positions and normals. scenes/characters/soft_cloth.gd
weights a vertex by where it sits, so they stay together in every pose, and
the editor still finds one mesh per segment.
"""
import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.interpolate import poly_3d_calc

PIXEL = 1.70/335


def _closed(ob, offset):
    """World-space copy with its open rims capped, for the volume union."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.translate(bm,verts=bm.verts,vec=offset)
    bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=1e-7)
    bmesh.ops.holes_fill(bm,edges=[e for e in bm.edges if e.is_boundary],sides=0)
    bmesh.ops.triangulate(bm,faces=bm.faces)
    bmesh.ops.recalc_face_normals(bm,faces=bm.faces)
    return bm


def _pieces(mesh):
    """Vertex count and box of every connected skin, in ruler units."""
    bm = bmesh.new()
    bm.from_mesh(mesh)
    left,found = set(bm.verts),[]
    while left:
        todo,seen = [left.pop()],[]
        while todo:
            v = todo.pop()
            seen.append(v.co.copy())
            for e in v.link_edges:
                o = e.other_vert(v)
                if o in left:
                    left.remove(o)
                    todo.append(o)
        found.append((len(seen),[round(f(c[k] for c in seen)/PIXEL,1) for k in range(3) for f in (min,max)]))
    bm.free()
    return found


def _plug(bm, scale, height):
    """A short core through the knee, where two shells only touch."""
    ring = [v.co.copy() for v in bm.verts if abs(420-v.co.z/scale-height) < .3]
    if len(ring) < 8:
        return [],[]
    middle = sum(ring,Vector())/len(ring)
    wide = max((v.x-middle.x)**2 for v in ring)**.5*.93
    deep = max((v.y-middle.y)**2 for v in ring)**.5*.93
    verts = [Vector((middle.x+wide*np.cos(a),middle.y+deep*np.sin(a),middle.z+dz*scale))
             for dz in (-6,6) for a in np.linspace(0,2*np.pi,24,endpoint=False)]
    faces = [[i,(i+1)%24,24+(i+1)%24,24+i] for i in range(24)]
    return verts,faces+[list(range(23,-1,-1)),list(range(24,48))]


def fuse(shells, centers, scale, names, knee, rise, voxel=1.1, smooth=6, swell=0):
    """names: (seat or None, thigh, shin). rise: height where seat ends.
    swell gives back the girth that smoothing takes.
    """
    verts,faces = [],[]
    owners = {}
    for ob in shells:
        bm = _closed(ob,centers[ob.parent])
        if ob.parent.name.startswith('Shin'):
            # Wide hems nearly touch. Keep more than a voxel between the legs.
            side = 1 if ob.parent.name.endswith('L') else -1
            for v in bm.verts:
                v.co.x = side*max(side*v.co.x,1.1*scale)
        bm.verts.index_update()
        extra = _plug(bm,scale,knee) if ob.parent.name.startswith('Thigh') else ([],[])
        start = len(verts)
        verts += [v.co.copy() for v in bm.verts]
        faces += [[start+v.index for v in f.verts] for f in bm.faces]
        start = len(verts)
        verts += extra[0]
        faces += [[start+i for i in f] for f in extra[1]]
        owners[ob.parent.name] = ob.parent
        bm.free()
    mat = shells[0].active_material
    raw = bpy.data.meshes.new('Fused')
    raw.from_pydata(verts,[],faces)
    solid = bpy.data.objects.new('Fused',raw)
    bpy.context.collection.objects.link(solid)
    union = solid.modifiers.new('Union','REMESH')
    union.mode = 'VOXEL'
    soft = solid.modifiers.new('Drape','SMOOTH')
    soft.factor,soft.iterations = .5,smooth
    # The union can leak at a grazing overlap and leave a tunnel. A garment
    # with a seat is one closed skin (Euler 2), a bare pair of legs is two.
    for step in range(12):
        union.voxel_size = (voxel+.013*step)*scale
        whole = bpy.data.meshes.new_from_object(solid.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        euler = len(whole.vertices)-len(whole.edges)+len(whole.polygons)
        pieces = _pieces(whole)
        print('FUSE',names,'voxel',round(voxel+.013*step,3),'euler',euler,'pieces',pieces)
        want = 1 if names[0] else 2
        if len(pieces) == want and euler == 2*want:
            break
        bpy.data.meshes.remove(whole)
    else:
        raise RuntimeError(f'{names} did not fuse into a closed skin')
    bpy.data.objects.remove(solid)
    for ob in shells:
        bpy.data.objects.remove(ob)

    count = len(whole.vertices)
    co = np.empty(count*3)
    whole.vertices.foreach_get('co',co)
    normal = np.empty(count*3)
    whole.vertices.foreach_get('normal',normal)
    co,normal = co.reshape(-1,3),normal.reshape(-1,3)
    co += normal*swell*scale
    groups = {}
    for p in whole.polygons:
        x,_,z = p.center/scale
        y,side = 420-z,'L' if x > 0 else 'R'
        owner = 'Shin'+side if y > knee else 'Thigh'+side if y > rise or not names[0] else 'Pelvis'
        groups.setdefault(owner,[]).append(tuple(p.vertices))
    # One straight seam where the thighs meet. Both sides weigh it the same.
    middle = np.intersect1d(*[np.unique([i for f in groups[k] for i in f]) for k in ('ThighL','ThighR')])
    co[middle,0] = 0
    for owner in ('Pelvis','ThighL','ThighR','ShinL','ShinR'):
        if owner not in groups:
            continue
        used = np.unique([i for f in groups[owner] for i in f])
        place = {int(i):k for k,i in enumerate(used)}
        parent = owners[owner]
        name = names[0 if owner == 'Pelvis' else 1 if owner[:5] == 'Thigh' else 2]
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(co[used]-np.array(centers[parent]),[],[[place[i] for i in f] for f in groups[owner]])
        mesh.materials.append(mat)
        mesh.polygons.foreach_set('use_smooth',[True]*len(mesh.polygons))
        uv = mesh.uv_layers.new()
        # Stay within -.5 to 1.5. The shaders keep other tiles for hair and hat.
        flat = np.stack([.5+(co[used][:,0]-co[used][:,1])/scale/90,co[used][:,2]/scale/90],1)
        index = np.empty(len(mesh.loops),int)
        mesh.loops.foreach_get('vertex_index',index)
        uv.data.foreach_set('uv',flat[index].astype(np.float32).ravel())
        mesh.normals_split_custom_set_from_vertices(normal[used].tolist())
        part = bpy.data.objects.new(name,mesh)
        bpy.context.collection.objects.link(part)
        part.parent = parent
    bpy.data.meshes.remove(whole)


CLOTH = ('Seat','Yoke','Breeches','Flare','Tights','Leggings','Gather','KneeCuff','ShinCuff')
KEEP = ('PaintedFace','Fist','Glove','Ball','Socket')


def _thin(ob, target):
    """Collapse to about `target` vertices, then read the normals back from the
    dense surface, so the lighter mesh shades like the one it came from."""
    if ob.modifiers:  # Apply them once, here, instead of again at export.
        whole = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        name = ob.data.name
        ob.modifiers.clear()
        ob.data = whole
        whole.name = name
    dense = ob.data
    count = len(dense.vertices)
    if count <= target:
        return
    dense.calc_loop_triangles()
    tris = [tuple(t.vertices) for t in dense.loop_triangles]
    points = [v.co.copy() for v in dense.vertices]
    normals = [Vector() for _ in points]
    for loop,corner in zip(dense.loops,dense.corner_normals):
        normals[loop.vertex_index] += corner.vector
    tree = BVHTree.FromPolygons(points,tris)
    step = ob.modifiers.new('Thin','DECIMATE')
    step.ratio = target/count
    bpy.context.view_layer.update()
    light = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    ob.modifiers.remove(step)
    name = dense.name
    ob.data = light
    bpy.data.meshes.remove(dense)
    light.name = name
    light.polygons.foreach_set('use_smooth',[True]*len(light.polygons))
    found = []
    for v in light.vertices:
        spot,_,face,_ = tree.find_nearest(v.co)
        near = tris[face]
        share = poly_3d_calc([points[i] for i in near],spot)
        found.append(sum((normals[i].normalized()*w for i,w in zip(near,share)),Vector()).normalized())
    light.normals_split_custom_set_from_vertices(found)


def thin(objects, targets, cloth_target):
    """Run after the bake. targets: name prefix to vertex count. The pieces cut
    from one fused garment are thinned as one skin and cut again along shared
    vertices, so the seams still meet. Faces, hands and joints stay as built.
    """
    bpy.context.view_layer.update()
    garment = [ob for ob in objects if ob.name.startswith(CLOTH)] if cloth_target else []
    for ob in objects:
        goal = next((n for key,n in targets.items() if ob.name.startswith(key)),0)
        if goal and ob not in garment and not any(k in ob.name for k in KEEP):
            _thin(ob,goal)
    if not garment:
        return
    rows,verts,faces,owner = [],[],[],[]
    place = {}
    for k,ob in enumerate(garment):
        mesh,mat = ob.data,ob.matrix_world
        tone = mesh.color_attributes.active_color
        uv = mesh.uv_layers.active.data
        normal = [Vector() for _ in mesh.vertices]
        flat = [None]*len(mesh.vertices)
        for loop,corner in zip(mesh.loops,mesh.corner_normals):
            normal[loop.vertex_index] += corner.vector
            flat[loop.vertex_index] = uv[loop.index].uv[:]
        index = []
        for v in mesh.vertices:
            co = mat @ v.co
            key = tuple(round(c/PIXEL*200) for c in co)
            if key not in place:
                place[key] = len(verts)
                verts.append(co)
                rows.append((tone.data[v.index].color[:],flat[v.index]))
            index.append(place[key])
        for p in mesh.polygons:
            f = [index[i] for i in p.vertices]
            if len(set(f)) == len(f):
                faces.append(f)
                owner.append(k)
    whole = bpy.data.meshes.new('Garment')
    whole.from_pydata(verts,[],faces)
    whole.polygons.foreach_set('use_smooth',[True]*len(faces))
    whole.attributes.new('owner','INT','FACE').data.foreach_set('value',owner)
    tones = whole.color_attributes.new('Color','FLOAT_COLOR','POINT')
    tones.data.foreach_set('color',[c for t,_ in rows for c in t])
    chart = whole.uv_layers.new()
    chart.data.foreach_set('uv',[c for l in whole.loops for c in rows[l.vertex_index][1]])
    skin = bpy.data.objects.new('Garment',whole)
    bpy.context.collection.objects.link(skin)
    before = len(verts)
    _thin(skin,cloth_target)
    whole = skin.data
    normal = [Vector() for _ in whole.vertices]
    for loop,corner in zip(whole.loops,whole.corner_normals):
        normal[loop.vertex_index] += corner.vector
    flat = [None]*len(whole.vertices)
    for loop in whole.loops:
        flat[loop.vertex_index] = whole.uv_layers.active.data[loop.index].uv[:]
    tone = [d.color[:] for d in whole.color_attributes['Color'].data]
    owners = [d.value for d in whole.attributes['owner'].data]
    # The thigh seam runs on the centre line. Both legs weigh it the same there.
    sides = [set(),set()]
    for p in whole.polygons:
        name = garment[owners[p.index]].parent.name
        if name.startswith('Thigh'):
            sides[name.endswith('R')].update(p.vertices)
    for i in sides[0] & sides[1]:
        whole.vertices[i].co.x = 0
    print('THIN garment',before,'to',len(whole.vertices))
    for k,ob in enumerate(garment):
        mine = [tuple(p.vertices) for p in whole.polygons if owners[p.index] == k]
        used = sorted({i for f in mine for i in f})
        local = {i:n for n,i in enumerate(used)}
        back = ob.matrix_world.inverted()
        old,name = ob.data,ob.data.name
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([back @ whole.vertices[i].co for i in used],[],[[local[i] for i in f] for f in mine])
        mesh.materials.append(old.materials[0])
        mesh.polygons.foreach_set('use_smooth',[True]*len(mine))
        bake = mesh.color_attributes.new(old.color_attributes.active_color.name,'FLOAT_COLOR','POINT')
        bake.data.foreach_set('color',[c for i in used for c in tone[i]])
        mesh.color_attributes.active_color = bake
        layer = mesh.uv_layers.new()
        layer.data.foreach_set('uv',[c for l in mesh.loops for c in flat[used[l.vertex_index]]])
        mesh.normals_split_custom_set_from_vertices([normal[i].normalized() for i in used])
        ob.data = mesh
        bpy.data.meshes.remove(old)
        mesh.name = name
    bpy.data.objects.remove(skin)
