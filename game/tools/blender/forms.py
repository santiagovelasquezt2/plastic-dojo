"""Small solid modelling kit. All arguments use Godot metres, Y up."""
import bpy, bmesh
from mathutils import Vector, Matrix
from math import sin, cos, pi, sqrt, radians, tau, atan2
from functools import lru_cache
from pathlib import Path
from validate import check_export

HERE = Path(__file__).resolve().parent
MODELS = HERE.parents[1] / 'assets' / 'models'
PREVIEWS = HERE / 'previews'
X, Y, Z = map(Vector, [(1,0,0), (0,1,0), (0,0,1)])
TO_BLENDER = Matrix(((1,0,0),(0,0,-1),(0,1,0)))
V = Vector
def rot(angle, axis='Z'):
    return Matrix.Rotation(radians(angle), 3, axis)
def linear(rgb):
    return tuple((v/12.92 if v <= .04045 else ((v+.055)/1.055)**2.4)
                 for v in (c/255 for c in bytes.fromhex(rgb))) + (1,)
def mat(name, rgb, rough=.32, metal=0, coat=0, light=0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = True
    p = m.node_tree.nodes['Principled BSDF'].inputs
    p['Base Color'].default_value = m.diffuse_color = linear(rgb)
    p['Roughness'].default_value = rough
    p['Metallic'].default_value = metal
    p['Coat Weight'].default_value = coat
    p['Coat Roughness'].default_value = .16
    if light:
        p['Emission Color'].default_value = linear(rgb)
        p['Emission Strength'].default_value = light
    return m

class Batch:
    """One mesh per rigid part or arena feature. Preserve named material slots."""
    def reset(self):
        self.points, self.faces, self.indices, self.mats, self.uv = [], [], [], [], {}
        self.parts=[]
    def put(self, m, points, faces, uv=None):
        if m not in self.mats:
            self.mats.append(m)
        offset = len(self.points)
        self.parts.append(len(self.faces))
        self.points.extend(points)
        if uv:
            self.uv.update({len(self.faces)+i:u for i,u in enumerate(uv)})
        self.faces.extend([tuple(offset+i for i in f) for f in faces])
        self.indices.extend([self.mats.index(m)] * len(faces))
    def finish(self, name):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([TO_BLENDER @ V(p) for p in self.points], [], self.faces)
        for m in self.mats:
            mesh.materials.append(m)
        mesh.polygons.foreach_set('material_index', self.indices)
        if self.uv:
            layer = mesh.uv_layers.new(name='Print')
            for i,coords in self.uv.items():
                for j,uv in zip(mesh.polygons[i].loop_indices, coords):
                    layer.data[j].uv = uv
        bm = bmesh.new()
        bm.from_mesh(mesh)
        assert all(e.is_manifold for e in bm.edges), name
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        # Thin caps and rings can confuse the farthest-face heuristic.
        # Each put() supplies a closed, independent component. Test the
        # winding by integrating its signed volume in component-local space.
        bm.faces.ensure_lookup_table()
        corrected=0
        for start,end in zip(self.parts,self.parts[1:]+[len(self.faces)]):
            origin=bm.faces[start].verts[0].co
            volume=0.0
            for i in range(start,end):
                verts=bm.faces[i].verts
                p=verts[0].co-origin
                q=verts[1].co-origin
                for j in range(2,len(verts)):
                    r=verts[j].co-origin
                    volume+=p.dot(q.cross(r))
                    q=r
            assert abs(volume)>1e-15,(name,start,'zero volume')
            if volume<0:
                corrected+=1
                for i in range(start,end):
                    bm.faces[i].normal_flip()
        assert all(e.is_contiguous for e in bm.edges), name
        print(f'{name}: {len(self.parts)} watertight solids, {corrected} reoriented')
        bm.normal_update()
        for f in bm.faces:
            f.smooth = True
        for e in bm.edges:
            e.smooth = e.calc_face_angle(0) < .86
        bm.to_mesh(mesh)
        bm.free()
        mesh.update()
        ob = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(ob)
        self.reset()
        return ob
batch=Batch()
batch.reset()
finish=batch.finish

def reset():
    for ob in list(bpy.context.scene.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
def export(folder,name):
    if batch.points:
        finish(name)
    d = MODELS / folder
    d.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(d/(name+'.glb')), export_format='GLB',
        export_yup=True, export_vertex_color='ACTIVE', export_animations=False, export_cameras=False, export_lights=False,
        export_image_format='AUTO', export_apply=True, export_extras=False)
    check_export(d/(name+'.glb'))
    reset()

@lru_cache(maxsize=256)
def block_shape(size, bevel, steps):
    bm=bmesh.new()
    bmesh.ops.create_cube(bm,size=1)
    for v in bm.verts:
        v.co=V([a*b for a,b in zip(v.co,size)])
    if bevel:
        bmesh.ops.bevel(bm,geom=list(bm.edges), offset=min(bevel,min(size)*.49),
                        segments=steps, affect='EDGES', profile=.5)
    bm.verts.index_update()
    points=[v.co.copy() for v in bm.verts]
    faces=[tuple(v.index for v in f.verts) for f in bm.faces]
    bm.free()
    return points,faces
def box(m, pos, size, bevel=0, R=None, steps=3):
    pts,fs=block_shape(tuple(size),bevel,steps)
    p=V(pos)
    batch.put(m,[p+(R @ v if R else v) for v in pts],fs)
def bar(m,a,b,w,d=None,bevel=0,steps=2):
    axis=V(b)-V(a)
    box(m,(V(a)+V(b))/2,(w,axis.length,d or w),bevel,
        Y.rotation_difference(axis.normalized()).to_matrix(),steps)

def skin(m, rings, closed=False, uv=None):
    n=len(rings[0])
    faces=[]
    for j in range(len(rings) if closed else len(rings)-1):
        a,b=j*n,((j+1)%len(rings))*n
        faces.extend((a+i,a+(i+1)%n,b+(i+1)%n,b+i) for i in range(n))
    if not closed:
        faces.extend([tuple(reversed(range(n))),tuple(range(b,b+n))])
    batch.put(m,[v for ring in rings for v in ring],faces,uv)

@lru_cache(maxsize=128)
def circle(n,power=1):
    def sp(v):
        return (-1 if v<0 else 1)*abs(v)**power
    return [(sp(cos(tau*i/n)),sp(sin(tau*i/n))) for i in range(n)]
def lathe(m, pos, profile, n=24, R=None, power=1, closed=False, printed=False):
    """Rows of (height, rx [, rz, dx, dz]). Angle zero is nose forward."""
    rings=[]
    uv=[] if printed else None
    for j,row in enumerate(profile):
        h,rx=row[:2]
        rz=row[2] if len(row)>2 else rx
        dx=row[3] if len(row)>3 else 0
        dz=row[4] if len(row)>4 else 0
        ring=[]
        for i,(u,v) in enumerate(circle(n,power)):
            pt=V((dx+rx*u,h,dz-rz*v))
            ring.append(V(pos)+(R @ pt if R else pt))
            if printed and j:
                x=(i/n+.5)%1
                y=profile[j-1][0]/.4+.5
                y2=h/.4+.5
                uv.append(((x,y),(x+1/n,y),(x+1/n,y2),(x,y2)))
        rings.append(ring)
    skin(m,rings,closed,uv)
def ball(m,pos,size,n=16,R=None,steps=None):
    if isinstance(size,(float,int)):
        size=(size,)*3
    a,b,c=size
    steps=steps or max(7,n//2)
    profile=[(b*sin(t),a*cos(t),c*cos(t)) for t in
             ((i/steps-.5)*(pi-1.2/steps) for i in range(steps+1))]
    lathe(m,pos,profile,n,R)
def cylinder(m,a,b,r,n=16,r2=None,bevel=0):
    axis=V(b)-V(a)
    h=axis.length
    r2=r if r2 is None else r2
    profile=[(0,r),(h,r2)]
    if bevel:
        t=min(bevel,r*.6,r2*.6,h*.45)
        profile=[(0,r-t),(t*.3,r-t*.3),(t,r),(h-t,r2),(h-t*.3,r2-t*.3),(h,r2-t)]
    lathe(m,a,profile,n,Y.rotation_difference(axis.normalized()).to_matrix())
def hoop(m,pos,rad,wire,R=None,n=28,k=8):
    lathe(m,pos,[(wire*s,rad+wire*c) for c,s in circle(k)],n,R,closed=True)
def tube(m,path,r,n=10,ellipse=1):
    pts=list(map(V,path))
    radii=r if isinstance(r,(list,tuple)) else [r]*len(pts)
    rings=[]
    side=None
    for i,(p,radius) in enumerate(zip(pts,radii)):
        t=(pts[min(i+1,len(pts)-1)]-pts[max(i-1,0)]).normalized()
        if side is None:
            side=Z if abs(t.z)<.92 else X
        up=t.cross(side).normalized()
        side=up.cross(t).normalized()
        rings.append([p+radius*(a*side+b*ellipse*up) for a,b in circle(n)])
    skin(m,rings)
def slab(m,outline,z,depth):
    skin(m,[[(x,y,zz) for x,y in outline] for zz in (z-depth/2,z+depth/2)])
def band(m,y,r,h,where=(0,0,0),n=24):
    p=V(where)+Y*y
    cylinder(m,p-Y*h/2,p+Y*h/2,r,n,bevel=min(.003,h*.24))
