"""Procedural glossy toy-grade weapon, container, and pickup .glb generator for Plastic Dojo.

Run headlessly via:
    blender --background --python game/tools/blender/weapon_models.py

Generates game-ready (200-2500 tris), watertight, beveled, glossy PBR .glb models in
game/assets/models/weapons/ matching exact collider dimensions and origins:
  - staff.glb           ([-0.045, -0.85, -0.045] .. [+0.045, +0.85, +0.045])
  - nunchaku_handle.glb ([-0.038, -0.17, -0.038] .. [+0.038, +0.17, +0.038])
  - shuriken.glb        ([-0.140, -0.140, -0.0125] .. [+0.140, +0.140, +0.0125])
  - clay_pot.glb        ([-0.220, -0.225, -0.220] .. [+0.220, +0.225, +0.220])
  - noodle_box.glb      ([-0.130, -0.150, -0.130] .. [+0.130, +0.150, +0.130])
  - weapon_crate.glb    ([-0.275, -0.275, -0.275] .. [+0.275, +0.275, +0.275])
  - chi_idol.glb        ([-0.140, -0.190, -0.140] .. [+0.140, +0.190, +0.140])
"""

import json
import struct
from functools import lru_cache
from math import cos, pi, radians, sin, tau
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
OUT_DIR = HERE.parents[1] / "assets" / "models" / "weapons"

X = Vector((1.0, 0.0, 0.0))
Y = Vector((0.0, 1.0, 0.0))
Z = Vector((0.0, 0.0, 1.0))
# Godot Y-up (x, y, z) -> Blender Z-up (x, -z, y); glTF export_yup=True maps back to (x, y, z).
TO_BLENDER = Matrix(((1.0, 0.0, 0.0), (0.0, 0.0, -1.0), (0.0, 1.0, 0.0)))
V = Vector

EXPECTED_BOUNDS = {
    "staff": ((-0.045, -0.85, -0.045), (0.045, 0.85, 0.045)),
    "nunchaku_handle": ((-0.038, -0.17, -0.038), (0.038, 0.17, 0.038)),
    "shuriken": ((-0.14, -0.14, -0.0125), (0.14, 0.14, 0.0125)),
    "clay_pot": ((-0.22, -0.225, -0.22), (0.22, 0.225, 0.22)),
    "noodle_box": ((-0.13, -0.15, -0.13), (0.13, 0.15, 0.13)),
    "weapon_crate": ((-0.275, -0.275, -0.275), (0.275, 0.275, 0.275)),
    "chi_idol": ((-0.14, -0.19, -0.14), (0.14, 0.19, 0.14)),
}

MIN_TRIS = 200
MAX_TRIS = 2500


def rot(angle_deg: float, axis: str = "Z") -> Matrix:
    return Matrix.Rotation(radians(angle_deg), 3, axis)


def hex_to_linear(rgb_hex: str) -> tuple:
    rgb = bytes.fromhex(rgb_hex)
    return tuple(
        (c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
        for c in (v / 255.0 for v in rgb)
    ) + (1.0,)


def make_mat(
    name: str,
    rgb_hex: str,
    roughness: float = 0.24,
    metallic: float = 0.0,
    coat: float = 0.65,
    coat_roughness: float = 0.12,
    emission: float = 0.0,
    emission_hex: str | None = None,
):
    roughness = max(0.18, min(0.35, roughness))
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.use_backface_culling = True
    col = hex_to_linear(rgb_hex)
    mat.diffuse_color = col
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = col
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Coat Weight"].default_value = coat
    bsdf.inputs["Coat Roughness"].default_value = coat_roughness
    if emission > 0.0:
        bsdf.inputs["Emission Color"].default_value = hex_to_linear(emission_hex or rgb_hex)
        bsdf.inputs["Emission Strength"].default_value = emission
    return mat


def clear_scene() -> None:
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    for mesh in list(bpy.data.meshes):
        bpy.data.meshes.remove(mesh, do_unlink=True)
    for mat in list(bpy.data.materials):
        bpy.data.materials.remove(mat, do_unlink=True)


@lru_cache(maxsize=128)
def circle_pts(n: int, power: float = 1.0, phase: float = 0.0) -> list[tuple[float, float]]:
    def sp(val: float) -> float:
        return (-1.0 if val < 0.0 else 1.0) * (abs(val) ** power)

    return [
        (sp(cos(tau * i / n + phase)), sp(sin(tau * i / n + phase)))
        for i in range(n)
    ]


@lru_cache(maxsize=128)
def chamfered_ngon(sides: int, chamfer: float = 0.14, phase: float = 0.0) -> list[tuple[float, float]]:
    """Unit-circumradius regular polygon with crisp chamfered corners for beveled plastic feel."""
    pts: list[tuple[float, float]] = []
    half_step = pi / sides
    for i in range(sides):
        a0 = tau * i / sides + phase
        a1 = tau * (i + 1) / sides + phase
        p0 = Vector((cos(a0), sin(a0)))
        p1 = Vector((cos(a1), sin(a1)))
        pts.append((p0.lerp(p1, chamfer).x, p0.lerp(p1, chamfer).y))
        pts.append((p0.lerp(p1, 1.0 - chamfer).x, p0.lerp(p1, 1.0 - chamfer).y))
    # Normalize so max radius is exactly 1.0
    max_r = max((x * x + y * y) ** 0.5 for x, y in pts)
    return [(x / max_r, y / max_r) for x, y in pts]


@lru_cache(maxsize=256)
def block_shape(size: tuple[float, float, float], bevel: float, segs: int):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    if bevel > 0.0:
        bmesh.ops.bevel(
            bm,
            geom=list(bm.edges),
            offset=min(bevel, min(size) * 0.48),
            segments=segs,
            affect="EDGES",
            profile=0.5,
        )
    bm.verts.index_update()
    pts = [v.co.copy() for v in bm.verts]
    faces = [tuple(v.index for v in f.verts) for f in bm.faces]
    bm.free()
    return pts, faces


class ModelBuilder:
    """Builds a single multi-material watertight mesh in Godot Y-up coordinates."""

    def __init__(self) -> None:
        self.points: list[Vector] = []
        self.faces: list[tuple[int, ...]] = []
        self.mat_indices: list[int] = []
        self.mats: list = []
        self.parts: list[int] = []

    def _mat_idx(self, mat) -> int:
        if mat not in self.mats:
            self.mats.append(mat)
        return self.mats.index(mat)

    def put(self, mat, points, faces, face_mats=None) -> None:
        offset = len(self.points)
        self.parts.append(len(self.faces))
        self.points.extend(V(p) for p in points)
        self.faces.extend(tuple(offset + idx for idx in f) for f in faces)
        if face_mats is not None:
            self.mat_indices.extend(self._mat_idx(m) for m in face_mats)
        else:
            mi = self._mat_idx(mat)
            self.mat_indices.extend([mi] * len(faces))

    def box(self, mat, pos, size, bevel: float = 0.0, rot_m: Matrix | None = None, segs: int = 1) -> None:
        pts, faces = block_shape(tuple(round(float(s), 6) for s in size), round(float(bevel), 6), segs)
        p = V(pos)
        self.put(mat, [p + (rot_m @ v if rot_m else v) for v in pts], faces)

    def bar(self, mat, a, b, width: float, depth: float | None = None, bevel: float = 0.0, segs: int = 1) -> None:
        va, vb = V(a), V(b)
        axis = vb - va
        self.box(
            mat,
            (va + vb) * 0.5,
            (width, axis.length, depth if depth is not None else width),
            bevel,
            Y.rotation_difference(axis.normalized()).to_matrix(),
            segs,
        )

    def skin(self, mat, rings: list[list[Vector]], closed: bool = False, ring_mats=None) -> None:
        n = len(rings[0])
        faces = []
        face_mats = [] if ring_mats is not None else None
        ring_count = len(rings) if closed else len(rings) - 1
        for j in range(ring_count):
            a = j * n
            b = ((j + 1) % len(rings)) * n
            for i in range(n):
                faces.append((a + i, a + (i + 1) % n, b + (i + 1) % n, b + i))
                if face_mats is not None:
                    face_mats.append(ring_mats[j])
        if not closed:
            last = (len(rings) - 1) * n
            faces.append(tuple(reversed(range(n))))
            faces.append(tuple(range(last, last + n)))
            if face_mats is not None:
                face_mats.append(ring_mats[0])
                face_mats.append(ring_mats[-1])
        self.put(mat, [v for ring in rings for v in ring], faces, face_mats)

    def lathe(
        self,
        mat,
        pos,
        profile,
        n: int = 16,
        rot_m: Matrix | None = None,
        power: float = 1.0,
        closed: bool = False,
        ring_pts: list[tuple[float, float]] | None = None,
        phase: float = 0.0,
        ring_mats=None,
    ) -> None:
        base_ring = ring_pts if ring_pts is not None else circle_pts(n, power, phase)
        p = V(pos)
        rings = []
        for row in profile:
            h, rx = row[0], row[1]
            rz = row[2] if len(row) > 2 else rx
            dx = row[3] if len(row) > 3 else 0.0
            dz = row[4] if len(row) > 4 else 0.0
            ring = []
            for u, v in base_ring:
                pt = Vector((dx + rx * u, h, dz - rz * v))
                ring.append(p + (rot_m @ pt if rot_m else pt))
            rings.append(ring)
        self.skin(mat, rings, closed=closed, ring_mats=ring_mats)

    def cylinder(
        self,
        mat,
        a,
        b,
        r: float,
        n: int = 16,
        r2: float | None = None,
        bevel: float = 0.0,
        ring_pts: list[tuple[float, float]] | None = None,
    ) -> None:
        va, vb = V(a), V(b)
        axis = vb - va
        h = axis.length
        r2 = r if r2 is None else r2
        if bevel > 0.0:
            t = min(bevel, r * 0.50, r2 * 0.50, h * 0.42)
            profile = [
                (0.0, max(r - t, 1e-4)),
                (t, r),
                (h - t, r2),
                (h, max(r2 - t, 1e-4)),
            ]
        else:
            profile = [(0.0, r), (h, r2)]
        self.lathe(
            mat,
            va,
            profile,
            n=n,
            rot_m=Y.rotation_difference(axis.normalized()).to_matrix(),
            ring_pts=ring_pts,
        )

    def band(self, mat, y: float, r: float, h: float, pos=(0, 0, 0), n: int = 16, bevel: float | None = None) -> None:
        p = V(pos) + Y * y
        bv = min(0.003, h * 0.28) if bevel is None else bevel
        self.cylinder(mat, p - Y * (h * 0.5), p + Y * (h * 0.5), r, n=n, bevel=bv)

    def ball(self, mat, pos, size, n: int = 14, rot_m: Matrix | None = None, steps: int | None = None) -> None:
        if isinstance(size, (int, float)):
            rx = ry = rz = float(size)
        else:
            rx, ry, rz = float(size[0]), float(size[1]), float(size[2])
        steps = steps or max(6, n // 2)
        profile = []
        for i in range(steps + 1):
            t = (i / steps - 0.5) * (pi - 1.15 / steps)
            profile.append((ry * sin(t), rx * cos(t), rz * cos(t)))
        self.lathe(mat, pos, profile, n=n, rot_m=rot_m)

    def hoop(self, mat, pos, radius: float, wire: float, rot_m: Matrix | None = None, n: int = 20, k: int = 6) -> None:
        profile = [(wire * s, radius + wire * c) for c, s in circle_pts(k)]
        self.lathe(mat, pos, profile, n=n, rot_m=rot_m, closed=True)

    def tube(self, mat, path, radii, n: int = 6, ellipse: float = 1.0) -> None:
        pts = [V(p) for p in path]
        r_list = list(radii) if isinstance(radii, (list, tuple)) else [float(radii)] * len(pts)
        rings = []
        side = None
        for i, (pt, rad) in enumerate(zip(pts, r_list)):
            tangent = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            if side is None:
                side = Z if abs(tangent.z) < 0.92 else X
            up = tangent.cross(side).normalized()
            side = up.cross(tangent).normalized()
            rings.append([pt + rad * (a * side + b * ellipse * up) for a, b in circle_pts(n)])
        self.skin(mat, rings, closed=False)

    def slab(self, mat, outline_xy, z: float, depth: float, rot_m: Matrix | None = None, pos=(0, 0, 0)) -> None:
        p = V(pos)
        rings = []
        for zz in (z - depth * 0.5, z + depth * 0.5):
            ring = [p + (rot_m @ Vector((x, y, zz)) if rot_m else Vector((x, y, zz))) for x, y in outline_xy]
            rings.append(ring)
        self.skin(mat, rings, closed=False)

    def fit_exact_bounds(self, target_min: tuple[float, float, float], target_max: tuple[float, float, float]) -> None:
        """Gently calibrate vertices so exported AABB matches collider contract bounds exactly."""
        arr = np.array([[p.x, p.y, p.z] for p in self.points], dtype=np.float64)
        cur_min = arr.min(axis=0)
        cur_max = arr.max(axis=0)
        cur_center = (cur_min + cur_max) * 0.5
        cur_size = cur_max - cur_min
        tgt_min = np.array(target_min, dtype=np.float64)
        tgt_max = np.array(target_max, dtype=np.float64)
        tgt_center = (tgt_min + tgt_max) * 0.5
        tgt_size = tgt_max - tgt_min
        scale = tgt_size / cur_size
        # Guard against large unexpected distortion: geometry should already be within ~6% of target.
        assert np.all((scale > 0.90) & (scale < 1.10)), (
            f"Raw geometry deviates too far from target bounds: cur={cur_min}..{cur_max}, tgt={tgt_min}..{tgt_max}"
        )
        calibrated = (arr - cur_center) * scale + tgt_center
        self.points = [Vector((float(r[0]), float(r[1]), float(r[2]))) for r in calibrated]

    def build_object(self, name: str):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([TO_BLENDER @ p for p in self.points], [], self.faces)
        for m in self.mats:
            mesh.materials.append(m)
        mesh.polygons.foreach_set("material_index", self.mat_indices)

        bm = bmesh.new()
        bm.from_mesh(mesh)
        assert all(e.is_manifold for e in bm.edges), f"{name}: non-manifold edges detected"
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bm.faces.ensure_lookup_table()

        corrected = 0
        for start, end in zip(self.parts, self.parts[1:] + [len(self.faces)]):
            origin = bm.faces[start].verts[0].co
            vol = 0.0
            for idx in range(start, end):
                verts = bm.faces[idx].verts
                p0 = verts[0].co - origin
                q = verts[1].co - origin
                for j in range(2, len(verts)):
                    r = verts[j].co - origin
                    vol += p0.dot(q.cross(r))
                    q = r
            assert abs(vol) > 1e-14, f"{name}: zero-volume component at face {start}"
            if vol < 0.0:
                corrected += 1
                for idx in range(start, end):
                    bm.faces[idx].normal_flip()

        assert all(e.is_contiguous for e in bm.edges), f"{name}: non-contiguous face winding"
        bm.normal_update()
        for f in bm.faces:
            f.smooth = True
        for e in bm.edges:
            e.smooth = e.calc_face_angle(0.0) < 0.82
        bm.to_mesh(mesh)
        bm.free()
        mesh.update()

        ob = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(ob)
        return ob, len(self.parts), corrected


def validate_glb(path: Path, expected_bounds: tuple | None = None) -> tuple[int, np.ndarray, np.ndarray]:
    data = path.read_bytes()
    magic, version, size, json_len = struct.unpack_from("<4sIII", data)
    assert (magic, version, size) == (b"glTF", 2, len(data)), f"Bad glTF header in {path}"
    end = 20 + json_len
    gltf = json.loads(data[20:end])
    binary = memoryview(data)[end + 8 :]

    def read_accessor(index: int, width: int) -> np.ndarray:
        acc = gltf["accessors"][index]
        view = gltf["bufferViews"][acc["bufferView"]]
        dtype = np.dtype({5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}[acc["componentType"]])
        start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
        stride = view.get("byteStride", width * dtype.itemsize)
        return np.ndarray((acc["count"], width), dtype, binary, start, (stride, dtype.itemsize))

    tri_count = 0
    mins = []
    maxs = []
    for mesh in gltf["meshes"]:
        for prim in mesh["primitives"]:
            attrs = prim["attributes"]
            indices = read_accessor(prim["indices"], 1).reshape((-1, 3))
            points = read_accessor(attrs["POSITION"], 3).astype(np.float64)
            normals = read_accessor(attrs["NORMAL"], 3).astype(np.float64)
            assert np.isfinite(points).all() and np.isfinite(normals).all(), f"NaN in {path.name}"
            assert np.allclose(np.linalg.norm(normals, axis=1), 1.0, atol=0.002), f"Unnormalized normals in {path.name}"
            a, b, c = points[indices].transpose((1, 0, 2))
            cross = np.cross(b - a, c - a)
            areas = np.linalg.norm(cross, axis=1)
            alignment = (normals[indices].mean(axis=1) * cross).sum(axis=1)
            assert (areas > 1e-14).all(), f"Collapsed triangle in {path.name}"
            assert (alignment >= -areas * 0.001).all(), f"Inverted normal in {path.name}"
            tri_count += len(indices)
            mins.append(points.min(axis=0))
            maxs.append(points.max(axis=0))

    mn = np.min(mins, axis=0)
    mx = np.max(maxs, axis=0)
    assert MIN_TRIS <= tri_count <= MAX_TRIS, (
        f"{path.name}: triangle count {tri_count} outside [{MIN_TRIS}, {MAX_TRIS}]"
    )
    if expected_bounds is not None:
        tgt_min = np.array(expected_bounds[0], dtype=np.float64)
        tgt_max = np.array(expected_bounds[1], dtype=np.float64)
        assert np.allclose(mn, tgt_min, atol=0.0004), f"{path.name}: min {mn} != {tgt_min}"
        assert np.allclose(mx, tgt_max, atol=0.0004), f"{path.name}: max {mx} != {tgt_max}"
    return tri_count, mn, mx


def export_weapon(name: str, builder: ModelBuilder) -> None:
    tgt_min, tgt_max = EXPECTED_BOUNDS[name]
    builder.fit_exact_bounds(tgt_min, tgt_max)
    _, parts, corrected = builder.build_object(name)
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    out_path = OUT_DIR / f"{name}.glb"
    bpy.ops.export_scene.gltf(
        filepath=str(out_path),
        export_format="GLB",
        export_yup=True,
        export_animations=False,
        export_cameras=False,
        export_lights=False,
        export_image_format="AUTO",
        export_apply=True,
        export_extras=False,
    )
    tris, mn, mx = validate_glb(out_path, (tgt_min, tgt_max))
    print(
        f"[weapon] {name}.glb: {tris:4d} tris, {parts:2d} solids ({corrected} flipped), "
        f"bounds={np.round(mn, 4).tolist()}..{np.round(mx, 4).tolist()}"
    )
    clear_scene()


# ---------------------------------------------------------------------------
# 1. Bo Staff (banded wooden bo staff with gold end-caps and wrapped grip)
# ---------------------------------------------------------------------------
def build_staff() -> None:
    b = ModelBuilder()
    lacquer_red = make_mat("StaffCinnabarLacquer", "B8241E", roughness=0.22, coat=0.80)
    warm_wood = make_mat("StaffBambooWood", "8E4826", roughness=0.28, coat=0.55)
    gold_cap = make_mat("StaffTempleGold", "F6BC46", roughness=0.20, metallic=0.82, coat=0.75)
    ebony = make_mat("StaffEbonyWrap", "211F2D", roughness=0.30, coat=0.50)
    leather = make_mat("StaffGripLeather", "5E2E1D", roughness=0.33, coat=0.40)

    # Core lacquered bo staff shaft
    b.cylinder(lacquer_red, (0.0, -0.78, 0.0), (0.0, 0.78, 0.0), 0.036, n=14, bevel=0.002)

    # Warm wood banded segments flanking the grip for classic dojo bo-staff look
    for s in (-1.0, 1.0):
        b.band(warm_wood, s * 0.44, 0.0375, 0.24, n=14, bevel=0.002)
        # Decorative gold & ebony accent rings
        b.band(gold_cap, s * 0.575, 0.0415, 0.024, n=14)
        b.band(gold_cap, s * 0.305, 0.0415, 0.020, n=14)
        b.band(gold_cap, s * 0.215, 0.0420, 0.018, n=14)

        # Stepped glossy gold end-caps reaching exact y = +/-0.85, r = 0.045
        cap_prof = [
            (s * 0.720, 0.038),
            (s * 0.734, 0.0450),
            (s * 0.772, 0.0450),
            (s * 0.790, 0.0420),
            (s * 0.818, 0.0450),
            (s * 0.842, 0.0395),
            (s * 0.850, 0.0200),
        ]
        if s < 0.0:
            cap_prof = list(reversed(cap_prof))
        b.lathe(gold_cap, (0.0, 0.0, 0.0), cap_prof, n=14)
        # Recessed dark lacquer decorative collar inside each gold cap
        b.band(ebony, s * 0.790, 0.0442, 0.024, n=14, bevel=0.002)

    # Center wrapped grip: dark ebony under-sleeve + 7 angled leather wrap ridges
    b.cylinder(ebony, (0.0, -0.205, 0.0), (0.0, 0.205, 0.0), 0.0395, n=14)
    for i in range(7):
        yc = -0.156 + i * 0.052
        tilt = rot(9.0 if i % 2 == 0 else -9.0, "Z")
        b.lathe(
            leather,
            (0.0, yc, 0.0),
            [(-0.016, 0.039), (-0.010, 0.0430), (0.010, 0.0430), (0.016, 0.039)],
            n=12,
            rot_m=tilt,
        )

    export_weapon("staff", b)


# ---------------------------------------------------------------------------
# 2. Nunchaku Handle (octagonal glossy lacquered handle + metallic ferrule & chain ring)
# ---------------------------------------------------------------------------
def build_nunchaku_handle() -> None:
    b = ModelBuilder()
    lacquer = make_mat("NunchakuLacquer", "4A1D1B", roughness=0.20, coat=0.88)
    crimson = make_mat("NunchakuCrimsonBand", "C92822", roughness=0.22, coat=0.80)
    ebony = make_mat("NunchakuGripDark", "1C1B26", roughness=0.28, coat=0.55)
    gold = make_mat("NunchakuGoldTrim", "F2B844", roughness=0.20, metallic=0.82, coat=0.72)
    steel = make_mat("NunchakuChromeFerrule", "A9BAC8", roughness=0.20, metallic=0.88, coat=0.70)
    ring_chrome = make_mat("NunchakuChainRing", "DCE6EE", roughness=0.18, metallic=0.92, coat=0.75)

    # Chamfered octagonal cross-section (16 verts -> crisp 8 flat glossy facets + beveled corners)
    oct_ring = chamfered_ngon(8, chamfer=0.14, phase=pi / 8.0)

    # Main tapered octagonal lacquered handle body
    b.lathe(
        lacquer,
        (0.0, 0.0, 0.0),
        [
            (-0.162, 0.0340),
            (-0.148, 0.0380),
            (-0.120, 0.0365),
            (-0.020, 0.0330),
            (0.068, 0.0305),
            (0.082, 0.0295),
        ],
        ring_pts=oct_ring,
    )

    # Glossy rounded gold butt cap at -Y (-0.170)
    b.lathe(
        gold,
        (0.0, 0.0, 0.0),
        [
            (-0.170, 0.018),
            (-0.166, 0.032),
            (-0.156, 0.0378),
            (-0.147, 0.0365),
        ],
        ring_pts=oct_ring,
    )

    # Decorative crimson lacquer collar + gold trim rings + recessed ebony grip rings
    b.lathe(
        crimson,
        (0.0, 0.0, 0.0),
        [(-0.132, 0.0378), (-0.129, 0.0380), (-0.106, 0.0372), (-0.103, 0.0364)],
        ring_pts=oct_ring,
    )
    for y_g in (-0.082, -0.056, -0.030, -0.004):
        r_g = 0.0352 - (y_g + 0.082) * 0.026
        b.band(ebony, y_g, r_g, 0.009, n=12, bevel=0.002)

    b.band(gold, 0.060, 0.0335, 0.010, n=16, bevel=0.002)

    # Stepped metallic chrome ferrule cap at the distal (+Y) chain end
    b.lathe(
        steel,
        (0.0, 0.0, 0.0),
        [
            (0.068, 0.0315),
            (0.074, 0.0365),
            (0.084, 0.0378),
            (0.090, 0.0355),
            (0.114, 0.0355),
            (0.120, 0.0378),
            (0.128, 0.0350),
            (0.134, 0.0240),
        ],
        n=16,
    )
    # Dark ferrule collar ring & swivel post
    b.band(ebony, 0.135, 0.018, 0.012, n=12, bevel=0.002)

    # Metallic chain attachment eye-ring in XY plane reaching exact y = +0.170
    b.hoop(ring_chrome, (0.0, 0.151, 0.0), radius=0.0145, wire=0.0045, rot_m=rot(90.0, "X"), n=18, k=7)

    export_weapon("nunchaku_handle", b)


# ---------------------------------------------------------------------------
# 3. Shuriken (crisp 4-point beveled plastic ninja star with center cutout)
# ---------------------------------------------------------------------------
def build_shuriken() -> None:
    b = ModelBuilder()
    body_metal = make_mat("ShurikenObsidianSteel", "343C4A", roughness=0.22, metallic=0.72, coat=0.80)
    honed_edge = make_mat("ShurikenHonedEdge", "DCE9F5", roughness=0.18, metallic=0.90, coat=0.75)
    crimson_ring = make_mat("ShurikenCrimsonCore", "D62B24", roughness=0.22, coat=0.82)
    gold_rim = make_mat("ShurikenGoldRim", "F5BC42", roughness=0.20, metallic=0.82, coat=0.75)

    # 4-point swept ninja star outer contour (6 points per quadrant = 24 points around)
    sector = [
        (0.140, 0.000),
        (0.095, 0.013),
        (0.062, 0.025),
        (0.041, 0.038),
        (0.030, 0.056),
        (0.019, 0.090),
    ]
    outline = []
    for q in range(4):
        rm = rot(90.0 * q, "Z")
        for x, y in sector:
            outline.append(rm @ Vector((x, y, 0.0)))
    dirs = [v.normalized() for v in outline]

    # Closed toroidal cross-section from center cutout bore (r=0.022) out to crisp beveled blade tips (r=0.140)
    # Rings ordered continuously around the blade cross-section so it forms ONE watertight solid with a real hole!
    cross_spec = [
        # (mode_radius_or_scale, z, ring_mat_to_next)
        (0.022, -0.0070, gold_rim),     # inner cutout wall bottom
        (0.026, -0.0120, crimson_ring), # inner chamfer bottom
        (0.042, -0.0120, body_metal),   # hub ridge bottom
        (-0.82, -0.0068, honed_edge),   # blade bevel ridge bottom
        (-1.00, 0.0000, honed_edge),    # sharp outer cutting edge
        (-0.82, 0.0068, body_metal),    # blade bevel ridge top
        (0.042, 0.0120, crimson_ring),  # hub ridge top
        (0.026, 0.0120, gold_rim),      # inner chamfer top
        (0.022, 0.0070, gold_rim),      # inner cutout wall top -> wraps to bottom
    ]
    rings = []
    ring_mats = []
    for spec_r, z, rm in cross_spec:
        if spec_r < 0.0:
            scale = -spec_r
            rings.append([v * scale + Z * z for v in outline])
        else:
            rings.append([d * spec_r + Z * z for d in dirs])
        ring_mats.append(rm)

    b.skin(body_metal, rings, closed=True, ring_mats=ring_mats)

    # Raised gold beaded rings framing the center cutout on front and back (exact z = +/-0.0125)
    for s in (-1.0, 1.0):
        b.hoop(gold_rim, (0.0, 0.0, s * 0.0108), radius=0.033, wire=0.0017, rot_m=rot(90.0, "X"), n=20, k=5)

    export_weapon("shuriken", b)


# ---------------------------------------------------------------------------
# 4. Clay Pot (rounded glazed dojo ceramic pot with painted rim & lip)
# ---------------------------------------------------------------------------
def build_clay_pot() -> None:
    b = ModelBuilder()
    terracotta = make_mat("PotGlazedTerracotta", "BC4A28", roughness=0.24, coat=0.78)
    persimmon = make_mat("PotPersimmonLip", "EA783C", roughness=0.20, coat=0.86)
    jade_glaze = make_mat("PotJadeShoulder", "1C877A", roughness=0.20, coat=0.85)
    ivory_paint = make_mat("PotIvoryTrim", "FFF0C8", roughness=0.24, coat=0.72)
    dark_inside = make_mat("PotDarkGlaze", "4C231B", roughness=0.30, coat=0.55)

    # Smooth rounded glazed ceramic urn with recessed interior cavity (y in [-0.225, +0.225], max r = 0.220)
    urn_profile = [
        (-0.225, 0.104),
        (-0.214, 0.122),
        (-0.185, 0.144),
        (-0.135, 0.182),
        (-0.070, 0.212),
        (-0.005, 0.220),
        (0.055, 0.211),
        (0.105, 0.182),
        (0.145, 0.132),
        (0.175, 0.118),
        (0.202, 0.138),
        (0.214, 0.114),
        (0.178, 0.098),
        (0.135, 0.110),
        (0.060, 0.176),
        (-0.040, 0.180),
        (-0.155, 0.118),
        (-0.188, 0.088),
    ]
    urn_mats = [
        dark_inside,
        terracotta,
        terracotta,
        terracotta,
        terracotta,
        terracotta,
        jade_glaze,
        jade_glaze,
        terracotta,
        persimmon,
        persimmon,
        dark_inside,
        dark_inside,
        dark_inside,
        dark_inside,
        dark_inside,
        dark_inside,
    ]
    b.lathe(terracotta, (0.0, 0.0, 0.0), urn_profile, n=20, ring_mats=urn_mats)

    # Thick rolled glazed ceramic lip at the top reaching exact y = +0.225
    b.hoop(persimmon, (0.0, 0.203, 0.0), radius=0.130, wire=0.022, n=20, k=7)

    # Painted ivory ceramic rim lines and dark base collar
    b.hoop(ivory_paint, (0.0, 0.166, 0.0), radius=0.121, wire=0.0055, n=20, k=4)
    b.hoop(ivory_paint, (0.0, 0.110, 0.0), radius=0.181, wire=0.0050, n=20, k=4)
    b.hoop(ivory_paint, (0.0, 0.044, 0.0), radius=0.215, wire=0.0050, n=20, k=4)
    b.hoop(dark_inside, (0.0, -0.206, 0.0), radius=0.126, wire=0.0065, n=20, k=4)

    # 10 crisp painted ivory diamond motifs around the jade shoulder band
    for i in range(10):
        rm = rot(36.0 * i, "Y")
        b.box(
            ivory_paint,
            rm @ Vector((0.0, 0.079, 0.199)),
            (0.030, 0.030, 0.008),
            bevel=0.0015,
            rot_m=rm @ rot(-28.0, "X") @ rot(45.0, "Z"),
            segs=1,
        )

    export_weapon("clay_pot", b)


# ---------------------------------------------------------------------------
# 5. Noodle Box (classic folded takeout carton + chopsticks + red pagoda stripe)
# ---------------------------------------------------------------------------
def build_noodle_box() -> None:
    b = ModelBuilder()
    carton = make_mat("NoodleCartonCream", "FFF2D2", roughness=0.28, coat=0.48)
    pagoda_red = make_mat("NoodlePagodaRed", "D9251E", roughness=0.22, coat=0.76)
    noodle_gold = make_mat("NoodleEggGold", "FFBD3D", roughness=0.24, coat=0.68)
    broth = make_mat("NoodleBrothGloss", "B53E1B", roughness=0.18, coat=0.88)
    scallion = make_mat("NoodleScallionGreen", "3AA33F", roughness=0.26, coat=0.60)
    bamboo = make_mat("NoodleChopstickBamboo", "C58A48", roughness=0.26, coat=0.58)
    wire_metal = make_mat("NoodleWireHandle", "B8C5D0", roughness=0.20, metallic=0.88, coat=0.70)

    # Tapered takeout carton body with chamfered vertical corners (y in [-0.150, +0.068])
    sq_ring = chamfered_ngon(4, chamfer=0.10, phase=pi / 4.0)
    # Normalize so flat-side half-width is 1.0 (since chamfered_ngon normalizes to circumradius=1)
    max_x = max(abs(x) for x, _ in sq_ring)
    sq_unit = [(x / max_x, y / max_x) for x, y in sq_ring]

    b.lathe(
        carton,
        (0.0, 0.0, 0.0),
        [
            (-0.150, 0.086),
            (-0.145, 0.088),
            (0.066, 0.114),
            (0.068, 0.110),
            (0.068, 0.104),
            (0.036, 0.100),
            (0.036, 0.015),
        ],
        ring_pts=sq_unit,
    )

    # 4 crisp folded beveled top flaps (side flaps raised slightly, front/back folded out cleanly)
    for i in range(4):
        rm = rot(90.0 * i, "Y")
        flap_angle = -24.0 if i % 2 == 0 else 28.0
        flap_y = 0.060 if i % 2 == 0 else 0.075
        b.box(
            carton,
            rm @ Vector((0.0, flap_y, 0.121)),
            (0.196, 0.008, 0.034),
            bevel=0.002,
            rot_m=rm @ rot(flap_angle, "X"),
            segs=1,
        )
        # Iconic red pagoda stripes wrapping around lower & upper carton walls
        b.box(
            pagoda_red,
            rm @ Vector((0.0, -0.122, 0.093)),
            (0.178, 0.016, 0.005),
            bevel=0.001,
            rot_m=rm @ rot(6.8, "X"),
            segs=1,
        )
        b.box(
            pagoda_red,
            rm @ Vector((0.0, 0.044, 0.113)),
            (0.216, 0.011, 0.005),
            bevel=0.001,
            rot_m=rm @ rot(6.8, "X"),
            segs=1,
        )

    # Stylized raised red pagoda graphic on front (+Z) and back (-Z) faces
    for side in (-1.0, 1.0):
        rm = rot(0.0 if side > 0 else 180.0, "Y")
        tilt = rm @ rot(6.8, "X")
        # Three tiered pagoda eaves + base pillar
        for y_off, w, h in [(-0.008, 0.088, 0.016), (-0.034, 0.110, 0.016), (-0.060, 0.126, 0.016)]:
            z_wall = 0.088 + (y_off + 0.150) / 0.218 * 0.026 + 0.003
            b.box(pagoda_red, rm @ Vector((0.0, y_off, z_wall)), (w, h, 0.005), bevel=0.001, rot_m=tilt, segs=1)
        b.box(pagoda_red, rm @ Vector((0.0, -0.046, 0.102)), (0.048, 0.090, 0.004), bevel=0.001, rot_m=tilt, segs=1)

    # Savory glossy broth cushion + molded egg-noodle coils peeking over the top
    b.box(broth, (0.0, 0.056, 0.0), (0.204, 0.022, 0.204), bevel=0.008, segs=1)

    for j in range(5):
        pts = []
        for k in range(11):
            t = j * 1.25 + k * 0.42
            rad = 0.042 + 0.038 * (0.5 + 0.5 * sin(t * 1.7 + j))
            pts.append(
                (
                    rad * cos(t),
                    0.072 + 0.011 * sin(t * 2.5 + j) + 0.003 * j,
                    rad * sin(t),
                )
            )
        b.tube(noodle_gold, pts, 0.0082, n=6)

    # Crisp green scallion rings sprinkled on top
    for i in range(4):
        ang = i * 1.65 + 0.35
        b.hoop(scallion, (0.046 * cos(ang), 0.095, 0.046 * sin(ang)), 0.011, 0.0036, rot_m=rot(25.0 * i, "X"), n=10, k=4)

    # Pair of tapered bamboo chopsticks with red-dipped tips sticking diagonally out to y = +0.150
    for idx, (s, y_top, z_off) in enumerate([(-1.0, 0.150, -0.055), (1.0, 0.141, -0.070)]):
        p_bot = Vector((-0.052 * s, 0.062, 0.045))
        p_top = Vector((0.118 * s, y_top, z_off))
        p_dip = p_bot.lerp(p_top, 0.72)
        b.cylinder(bamboo, p_bot, p_dip, 0.0042, n=8, r2=0.0056, bevel=0.001)
        b.cylinder(pagoda_red, p_dip, p_top, 0.0056, n=8, r2=0.0064, bevel=0.001)

    # Folded metallic wire bail handle tucked cleanly along the +X side
    b.tube(
        wire_metal,
        [
            (0.112, 0.056, -0.045),
            (0.128, 0.012, -0.058),
            (0.128, -0.032, 0.0),
            (0.128, 0.012, 0.058),
            (0.112, 0.056, 0.045),
        ],
        0.0028,
        n=6,
    )

    export_weapon("noodle_box", b)


# ---------------------------------------------------------------------------
# 6. Weapon Crate (slatted wooden toy crate with corner braces & dojo seal)
# ---------------------------------------------------------------------------
def build_weapon_crate() -> None:
    b = ModelBuilder()
    walnut = make_mat("CrateWalnutCore", "4E291C", roughness=0.34, coat=0.35)
    cedar_a = make_mat("CrateCedarWarm", "C97732", roughness=0.30, coat=0.48)
    cedar_b = make_mat("CrateCedarDeep", "B05926", roughness=0.31, coat=0.45)
    maple = make_mat("CrateMapleFrame", "E39D4A", roughness=0.28, coat=0.52)
    iron = make_mat("CrateCornerIron", "373C49", roughness=0.26, metallic=0.76, coat=0.55)
    seal_red = make_mat("CrateSealCinnabar", "C22120", roughness=0.22, coat=0.82)
    seal_gold = make_mat("CrateSealGold", "F7C14A", roughness=0.20, metallic=0.82, coat=0.75)

    # Dark walnut core so gaps between slats read crisply
    b.box(walnut, (0.0, 0.0, 0.0), (0.476, 0.476, 0.476), bevel=0.008, segs=1)

    # 12 beveled maple outer perimeter beams along all 12 cube edges
    e = 0.232
    beam_w = 0.068
    beam_len = 0.528
    for sy in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            b.box(maple, (0.0, sy * e, sz * e), (beam_len, beam_w, beam_w), bevel=0.007, segs=1)
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            b.box(maple, (sx * e, 0.0, sz * e), (beam_w, beam_len, beam_w), bevel=0.007, segs=1)
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            b.box(maple, (sx * e, sy * e, 0.0), (beam_w, beam_w, beam_len), bevel=0.007, segs=1)

    # Slatted wooden planks on all 6 faces (3 recessed horizontal slats per face)
    face_rots = [
        rot(0.0, "Y"),
        rot(90.0, "Y"),
        rot(180.0, "Y"),
        rot(270.0, "Y"),
        rot(90.0, "X"),
        rot(-90.0, "X"),
    ]
    for fi, rm in enumerate(face_rots):
        for j in range(3):
            y_slat = (j - 1) * 0.132
            slat_mat = cedar_a if (fi + j) % 2 == 0 else cedar_b
            b.box(slat_mat, rm @ Vector((0.0, y_slat, 0.244)), (0.398, 0.118, 0.018), bevel=0.0, rot_m=rm)
        # Diagonal reinforcement plank on sides and top/bottom (front & back showcase dojo seal)
        if fi in (1, 3, 4, 5):
            b.box(cedar_a, rm @ Vector((0.0, 0.0, 0.256)), (0.455, 0.062, 0.018), bevel=0.003, rot_m=rm @ rot(45.0, "Z"), segs=1)

    # 8 chunky metallic corner braces reaching exact +/-0.275
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            for sz in (-1.0, 1.0):
                b.box(iron, (sx * 0.231, sy * 0.231, sz * 0.231), (0.088, 0.088, 0.088), bevel=0.010, segs=1)

    # Raised lacquered Dojo Seal medallion on front (+Z) and back (-Z) faces
    for side in (-1.0, 1.0):
        rm = rot(0.0 if side > 0 else 180.0, "Y")
        z_seal = side * 0.264
        b.cylinder(
            seal_red,
            (0.0, 0.0, side * 0.251),
            (0.0, 0.0, z_seal),
            0.132,
            n=16,
            bevel=0.003,
        )
        b.hoop(seal_gold, (0.0, 0.0, z_seal - side * 0.001), 0.118, 0.008, rot_m=rot(90.0, "X"), n=16, k=4)
        # Stylized dojo torii / martial crest inside the seal
        b.box(seal_gold, rm @ Vector((0.0, 0.044, 0.267)), (0.140, 0.020, 0.007), bevel=0.0, rot_m=rm)
        b.box(seal_gold, rm @ Vector((0.0, 0.012, 0.267)), (0.104, 0.014, 0.007), bevel=0.0, rot_m=rm)
        for sx in (-1.0, 1.0):
            b.box(seal_gold, rm @ Vector((sx * 0.036, -0.018, 0.267)), (0.016, 0.112, 0.007), bevel=0.0, rot_m=rm)

    export_weapon("weapon_crate", b)


# ---------------------------------------------------------------------------
# 7. Chi Idol (sculpted golden lotus / dragon-orb plastic statuette)
# ---------------------------------------------------------------------------
def build_chi_idol() -> None:
    b = ModelBuilder()
    temple_gold = make_mat("IdolTempleGold", "FFBE34", roughness=0.19, metallic=0.82, coat=0.85, emission=0.12)
    gold_leaf = make_mat("IdolGoldLeaf", "FFE278", roughness=0.20, metallic=0.76, coat=0.82, emission=0.14)
    bronze_recess = make_mat("IdolBronzeRecess", "A64F14", roughness=0.28, metallic=0.68, coat=0.60)
    chi_orb = make_mat(
        "IdolDragonChiOrb", "38F2C6", roughness=0.18, metallic=0.10, coat=0.92, emission=0.85, emission_hex="66FFE0"
    )

    # Stepped temple lotus pedestal base (y = -0.190 to -0.108, r = 0.140)
    b.lathe(
        temple_gold,
        (0.0, 0.0, 0.0),
        [
            (-0.190, 0.118),
            (-0.182, 0.138),
            (-0.168, 0.140),
            (-0.156, 0.126),
            (-0.142, 0.104),
            (-0.124, 0.116),
            (-0.108, 0.094),
        ],
        n=18,
    )
    b.hoop(bronze_recess, (0.0, -0.158, 0.0), 0.132, 0.006, n=18, k=5)

    # 8 sculpted golden lotus petals cradling the pedestal
    for j in range(8):
        rm = rot(45.0 * j, "Y")
        b.ball(
            gold_leaf,
            rm @ Vector((0.0, -0.105, 0.096)),
            (0.042, 0.024, 0.044),
            n=10,
            rot_m=rm @ rot(34.0, "X"),
            steps=5,
        )

    # Sculpted golden lotus-calyx column supporting the dragon orb
    b.lathe(
        temple_gold,
        (0.0, 0.0, 0.0),
        [
            (-0.112, 0.088),
            (-0.080, 0.064),
            (-0.045, 0.078),
            (-0.028, 0.056),
        ],
        n=16,
    )

    # Coiled golden dragon-flame halo arches rising symmetrically around the central orb
    for s in (-1.0, 1.0):
        arch_pts = [
            (s * 0.064, -0.078, -0.010),
            (s * 0.116, -0.024, -0.026),
            (s * 0.124, 0.042, -0.020),
            (s * 0.096, 0.108, -0.008),
            (s * 0.044, 0.146, 0.000),
        ]
        b.tube(temple_gold, arch_pts, [0.022, 0.024, 0.022, 0.018, 0.012], n=8)

        # Sculpted dragon-claw petals gripping the sides of the orb
        b.tube(
            gold_leaf,
            [
                (s * 0.072, -0.034, 0.026),
                (s * 0.076, 0.004, 0.044),
                (s * 0.054, 0.036, 0.046),
            ],
            [0.014, 0.012, 0.007],
            n=6,
        )

    # Stylized dragon-crest scroll behind the orb
    b.ball(bronze_recess, (0.0, 0.036, -0.056), (0.074, 0.078, 0.030), n=12, steps=6)

    # Radiant glowing Jade/Chi Dragon-Orb suspended at the center
    b.ball(chi_orb, (0.0, 0.036, 0.018), 0.062, n=16, steps=8)
    # Ornate equatorial golden dragon band hugging the orb
    b.hoop(gold_leaf, (0.0, 0.036, 0.018), 0.064, 0.006, rot_m=rot(22.0, "Z") @ rot(18.0, "X"), n=18, k=5)

    # Crowned lotus-flame spire finial reaching exact y = +0.190
    b.lathe(
        gold_leaf,
        (0.0, 0.0, 0.0),
        [
            (0.118, 0.044),
            (0.136, 0.050),
            (0.152, 0.030),
            (0.172, 0.022),
            (0.190, 0.005),
        ],
        n=14,
    )

    export_weapon("chi_idol", b)


def build_all() -> None:
    clear_scene()
    build_staff()
    build_nunchaku_handle()
    build_shuriken()
    build_clay_pot()
    build_noodle_box()
    build_weapon_crate()
    build_chi_idol()
    print("All 7 weapon models exported and validated cleanly.")


if __name__ == "__main__":
    build_all()
