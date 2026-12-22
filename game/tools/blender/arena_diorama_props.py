"""Procedural glossy toy-diorama martial-arts arena props .glb generator for Plastic Dojo.

Run headlessly via:
    blender --background --python game/tools/blender/arena_diorama_props.py

Generates game-ready (200-2500 tris), watertight, beveled, glossy PBR .glb diorama props in
game/assets/models/arena_props/:
  - paper_lantern.glb   (ribbed glowing festival silk lantern with gold caps & tassel)
  - gong_stand.glb      (upswept red-lacquered pagoda frame with hammered bronze gong)
  - dojo_bonsai.glb     (glazed ceramic planter, gnarled trunk & cloud-pine foliage pads)
  - stone_lion_mini.glb (stylized miniature guardian lion statue on stepped plinth + brocade ball)
  - plastic_cloud.glb   (stylized scrolling ivory & gold-trimmed diorama cloud set piece)
  - pagoda_banner.glb   (vertical crimson & gold martial-arts dojo silk banner with tassels)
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
OUT_DIR = HERE.parents[1] / "assets" / "models" / "arena_props"

X = Vector((1.0, 0.0, 0.0))
Y = Vector((0.0, 1.0, 0.0))
Z = Vector((0.0, 0.0, 1.0))
TO_BLENDER = Matrix(((1.0, 0.0, 0.0), (0.0, 0.0, -1.0), (0.0, 1.0, 0.0)))
V = Vector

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
    roughness: float = 0.25,
    metallic: float = 0.0,
    coat: float = 0.65,
    coat_roughness: float = 0.14,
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
        phase: float = 0.0,
        ring_mats=None,
    ) -> None:
        base_ring = circle_pts(n, power, phase)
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

    def cylinder(self, mat, a, b, r: float, n: int = 14, r2: float | None = None, bevel: float = 0.0) -> None:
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
        self.lathe(mat, va, profile, n=n, rot_m=Y.rotation_difference(axis.normalized()).to_matrix())

    def band(self, mat, y: float, r: float, h: float, pos=(0, 0, 0), n: int = 14, bevel: float | None = None) -> None:
        p = V(pos) + Y * y
        bv = min(0.008, h * 0.25) if bevel is None else bevel
        self.cylinder(mat, p - Y * (h * 0.5), p + Y * (h * 0.5), r, n=n, bevel=bv)

    def ball(self, mat, pos, size, n: int = 12, rot_m: Matrix | None = None, steps: int | None = None) -> None:
        if isinstance(size, (int, float)):
            rx = ry = rz = float(size)
        else:
            rx, ry, rz = float(size[0]), float(size[1]), float(size[2])
        steps = steps or max(5, n // 2)
        profile = []
        for i in range(steps + 1):
            t = (i / steps - 0.5) * (pi - 1.15 / steps)
            profile.append((ry * sin(t), rx * cos(t), rz * cos(t)))
        self.lathe(mat, pos, profile, n=n, rot_m=rot_m)

    def hoop(self, mat, pos, radius: float, wire: float, rot_m: Matrix | None = None, n: int = 18, k: int = 6) -> None:
        profile = [(wire * s, radius + wire * c) for c, s in circle_pts(k)]
        self.lathe(mat, pos, profile, n=n, rot_m=rot_m, closed=True)

    def tube(self, mat, path, radii, n: int = 7, ellipse: float = 1.0) -> None:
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


def validate_glb(path: Path) -> tuple[int, np.ndarray, np.ndarray]:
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
    return tri_count, mn, mx


def export_prop(name: str, builder: ModelBuilder) -> None:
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
    tris, mn, mx = validate_glb(out_path)
    print(
        f"[prop] {name}.glb: {tris:4d} tris, {parts:2d} solids ({corrected} flipped), "
        f"bounds={np.round(mn, 3).tolist()}..{np.round(mx, 3).tolist()}"
    )
    clear_scene()


# ---------------------------------------------------------------------------
# 1. Paper Lantern (glowing ribbed dojo festival lantern + gold caps + tassel)
# ---------------------------------------------------------------------------
def build_paper_lantern() -> None:
    b = ModelBuilder()
    silk_glow = make_mat(
        "LanternSilkGlow", "FF3A1A", roughness=0.28, coat=0.55, emission=1.15, emission_hex="FF5A24"
    )
    silk_rib = make_mat("LanternRibCrimson", "A81912", roughness=0.26, coat=0.65, emission=0.25)
    ebony_cap = make_mat("LanternLacquerCap", "281A1C", roughness=0.24, coat=0.78)
    gold = make_mat("LanternTempleGold", "F5BC42", roughness=0.20, metallic=0.82, coat=0.75)
    tassel = make_mat("LanternTasselRed", "E22B1E", roughness=0.30, coat=0.45)

    # Ribbed warm glowing paper lantern globe (centered at Y=0, radius 0.28m)
    b.lathe(
        silk_glow,
        (0.0, 0.0, 0.0),
        [
            (-0.275, 0.125),
            (-0.235, 0.205),
            (-0.160, 0.258),
            (-0.075, 0.278),
            (0.000, 0.282),
            (0.075, 0.278),
            (0.160, 0.258),
            (0.235, 0.205),
            (0.275, 0.125),
        ],
        n=18,
    )

    # 5 crisp horizontal bamboo lantern ribs
    for h, rad in [(-0.18, 0.250), (-0.09, 0.277), (0.00, 0.284), (0.09, 0.277), (0.18, 0.250)]:
        b.hoop(silk_rib, (0.0, h, 0.0), rad, 0.0075, n=18, k=4)

    # Top and bottom lacquered wooden collars with gold trim rings
    for s in (-1.0, 1.0):
        b.band(ebony_cap, s * 0.295, 0.142, 0.056, n=16, bevel=0.006)
        b.band(gold, s * 0.274, 0.150, 0.018, n=16, bevel=0.004)

    # Top suspension rod & hanging brass eye ring
    b.cylinder(ebony_cap, (0.0, 0.320, 0.0), (0.0, 0.455, 0.0), 0.014, n=10)
    b.hoop(gold, (0.0, 0.495, 0.0), 0.042, 0.011, rot_m=rot(90.0, "X"), n=14, k=5)

    # Bottom gold bead & flared crimson silk tassel
    b.ball(gold, (0.0, -0.355, 0.0), 0.042, n=12, steps=6)
    b.cylinder(tassel, (0.0, -0.375, 0.0), (0.0, -0.545, 0.0), 0.022, n=12, r2=0.046, bevel=0.004)

    export_prop("paper_lantern", b)


# ---------------------------------------------------------------------------
# 2. Gong Stand (red-lacquered pagoda frame + hammered golden-bronze gong)
# ---------------------------------------------------------------------------
def build_gong_stand() -> None:
    b = ModelBuilder()
    lacquer_red = make_mat("GongStandRedLacquer", "B6201D", roughness=0.22, coat=0.82)
    dark_wood = make_mat("GongStandTeak", "4A211C", roughness=0.28, coat=0.58)
    gold_trim = make_mat("GongStandGoldTrim", "F6BD44", roughness=0.20, metallic=0.82, coat=0.75)
    gong_bronze = make_mat("GongHammeredBronze", "E29A34", roughness=0.22, metallic=0.86, coat=0.72)
    gong_boss = make_mat("GongPolishedBoss", "FFD463", roughness=0.18, metallic=0.90, coat=0.82)
    cord_red = make_mat("GongSilkCord", "DE2D20", roughness=0.30, coat=0.45)

    # Splayed temple feet resting cleanly on Y = 0.0
    for s in (-1.0, 1.0):
        px = s * 0.62
        b.box(dark_wood, (px, 0.055, 0.0), (0.20, 0.11, 0.56), bevel=0.014, segs=1)
        b.box(gold_trim, (px, 0.125, 0.0), (0.16, 0.045, 0.44), bevel=0.008, segs=1)
        # Main vertical lacquered pillars
        b.cylinder(lacquer_red, (px, 0.13, 0.0), (px, 1.56, 0.0), 0.062, n=10, bevel=0.008)
        for y_ring in (0.24, 1.44):
            b.band(gold_trim, y_ring, 0.070, 0.044, pos=(px, 0.0, 0.0), n=10, bevel=0.005)
        # Diagonal knee braces
        b.bar(dark_wood, (px, 0.16, 0.0), (px - s * 0.18, 0.42, 0.0), 0.055, 0.070, bevel=0.0)
        b.bar(dark_wood, (px, 1.28, 0.0), (px - s * 0.24, 1.52, 0.0), 0.055, 0.070, bevel=0.0)

    # Lower stretcher bar
    b.box(dark_wood, (0.0, 0.24, 0.0), (1.26, 0.075, 0.085), bevel=0.010, segs=1)

    # Upswept pagoda top crossbeam with sweeping horn tips
    b.box(lacquer_red, (0.0, 1.54, 0.0), (1.46, 0.11, 0.13), bevel=0.014, segs=1)
    b.box(dark_wood, (0.0, 1.66, 0.0), (1.36, 0.085, 0.16), bevel=0.012, segs=1)
    for s in (-1.0, 1.0):
        b.tube(
            lacquer_red,
            [(s * 0.60, 1.66, 0.0), (s * 0.76, 1.71, 0.0), (s * 0.86, 1.82, 0.0)],
            [0.068, 0.056, 0.028],
            n=7,
        )
        b.ball(gold_trim, (s * 0.87, 1.84, 0.0), 0.036, n=8, steps=4)
    # Center pagoda roof crest jewel
    b.lathe(
        gold_trim,
        (0.0, 1.69, 0.0),
        [(0.0, 0.095), (0.05, 0.075), (0.11, 0.042), (0.17, 0.008)],
        n=10,
    )

    # Hanging cords suspending the ceremonial gong
    for s in (-1.0, 1.0):
        b.cylinder(cord_red, (s * 0.24, 1.50, 0.0), (s * 0.22, 1.24, 0.0), 0.016, n=8)
        b.hoop(gold_trim, (s * 0.24, 1.47, 0.0), 0.032, 0.008, rot_m=rot(90.0, "X"), n=10, k=4)

    # Ceremonial bronze gong disk (radius 0.44m, centered at Y=0.92, facing +Z/-Z)
    gong_rot = rot(90.0, "X")
    b.lathe(
        gong_bronze,
        (0.0, 0.92, 0.0),
        [
            (-0.046, 0.425),
            (-0.042, 0.445),
            (-0.014, 0.445),
            (-0.006, 0.410),
            (0.010, 0.410),
            (0.014, 0.445),
            (0.042, 0.445),
            (0.046, 0.425),
        ],
        n=18,
        rot_m=gong_rot,
    )
    # Raised polished central boss & decorative hammered concentric ring on both faces
    for s in (-1.0, 1.0):
        b.ball(gong_boss, (0.0, 0.92, s * 0.022), (0.135, 0.135, 0.052), n=12, steps=5)
        b.hoop(gold_trim, (0.0, 0.92, s * 0.028), 0.285, 0.012, rot_m=gong_rot, n=16, k=4)

    export_prop("gong_stand", b)


# ---------------------------------------------------------------------------
# 3. Dojo Bonsai (glazed ceramic planter, gnarled trunk & cloud-pine foliage)
# ---------------------------------------------------------------------------
def build_dojo_bonsai() -> None:
    b = ModelBuilder()
    pot_jade = make_mat("BonsaiPotGlaze", "1D6F74", roughness=0.20, coat=0.86)
    pot_rim = make_mat("BonsaiPotCreamRim", "F5E4BE", roughness=0.22, coat=0.78)
    moss = make_mat("BonsaiMossMound", "4E8C38", roughness=0.33, coat=0.35)
    bark = make_mat("BonsaiBarkCedar", "613424", roughness=0.32, coat=0.42)
    pine_dark = make_mat("BonsaiPineDeep", "1F5B3E", roughness=0.28, coat=0.48)
    pine_mid = make_mat("BonsaiPineJade", "33844A", roughness=0.26, coat=0.52)
    pine_tip = make_mat("BonsaiPineSunlit", "6EB246", roughness=0.25, coat=0.55)

    # 4 sturdy ceramic planter feet resting on Y = 0.0
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            b.box(pot_jade, (sx * 0.23, 0.032, sz * 0.16), (0.10, 0.064, 0.09), bevel=0.012, segs=1)

    # Octagonal/chamfered glazed bonsai tray pot (Y = 0.05..0.24)
    b.lathe(
        pot_jade,
        (0.0, 0.0, 0.0),
        [
            (0.048, 0.29, 0.21),
            (0.068, 0.33, 0.24),
            (0.205, 0.38, 0.28),
            (0.235, 0.41, 0.30),
            (0.245, 0.36, 0.26),
            (0.180, 0.33, 0.23),
        ],
        n=8,
        phase=pi / 8.0,
    )
    b.lathe(
        pot_rim,
        (0.0, 0.0, 0.0),
        [
            (0.224, 0.402, 0.294),
            (0.242, 0.416, 0.306),
            (0.250, 0.382, 0.276),
            (0.232, 0.362, 0.258),
        ],
        n=8,
        phase=pi / 8.0,
        closed=True,
    )
    # Glossy green moss soil mound inside planter
    b.ball(moss, (0.0, 0.21, 0.0), (0.31, 0.085, 0.21), n=12, steps=5)

    # Gnarled sweeping S-curved bonsai trunk
    b.tube(
        bark,
        [
            (-0.04, 0.22, 0.00),
            (-0.14, 0.36, 0.03),
            (-0.06, 0.54, -0.02),
            (0.09, 0.72, 0.02),
            (0.03, 0.90, -0.01),
            (-0.03, 1.02, 0.00),
        ],
        [0.088, 0.072, 0.058, 0.046, 0.034, 0.022],
        n=8,
    )
    # Three expressive side branches
    b.tube(bark, [(-0.10, 0.44, 0.02), (-0.28, 0.50, 0.06), (-0.42, 0.54, 0.04)], [0.044, 0.032, 0.018], n=6)
    b.tube(bark, [(0.06, 0.66, 0.01), (0.26, 0.72, -0.04), (0.40, 0.74, -0.02)], [0.040, 0.028, 0.016], n=6)
    b.tube(bark, [(0.04, 0.84, 0.00), (-0.14, 0.92, -0.08), (-0.26, 0.94, -0.06)], [0.032, 0.022, 0.014], n=6)

    # Layered glossy toy cloud-pine foliage pads (base pad + sunlit highlight cap)
    pads = [
        ((-0.42, 0.59, 0.04), (0.24, 0.10, 0.18), pine_dark, pine_mid),
        ((0.40, 0.79, -0.02), (0.25, 0.10, 0.19), pine_dark, pine_mid),
        ((-0.24, 0.98, -0.06), (0.22, 0.095, 0.17), pine_mid, pine_tip),
        ((0.02, 1.08, 0.02), (0.28, 0.115, 0.21), pine_mid, pine_tip),
        ((0.18, 0.56, 0.12), (0.18, 0.08, 0.15), pine_dark, pine_mid),
    ]
    for pos, sz, mat_bot, mat_top in pads:
        p = V(pos)
        b.ball(mat_bot, p, sz, n=11, steps=5)
        b.ball(
            mat_top,
            p + Vector((0.02, sz[1] * 0.48, 0.01)),
            (sz[0] * 0.82, sz[1] * 0.62, sz[2] * 0.80),
            n=10,
            steps=4,
        )

    export_prop("dojo_bonsai", b)


# ---------------------------------------------------------------------------
# 4. Stone Lion Mini (miniature guardian foo-dog statue on temple plinth)
# ---------------------------------------------------------------------------
def build_stone_lion_mini() -> None:
    b = ModelBuilder()
    stone = make_mat("LionJadeSandstone", "B9AC93", roughness=0.28, coat=0.52)
    stone_hi = make_mat("LionCarvedCream", "D9CDB5", roughness=0.25, coat=0.58)
    stone_dark = make_mat("LionRecessSlate", "6B655D", roughness=0.32, coat=0.42)
    plinth_red = make_mat("LionPlinthLacquer", "B8241E", roughness=0.22, coat=0.78)
    gold = make_mat("LionGoldBell", "F5BC42", roughness=0.20, metallic=0.84, coat=0.78)
    eye_dark = make_mat("LionEyeObsidian", "1B1A22", roughness=0.18, coat=0.90)

    # Stepped temple pedestal plinth resting cleanly on Y = 0.0
    b.box(stone_dark, (0.0, 0.045, 0.0), (0.62, 0.09, 0.76), bevel=0.014, segs=1)
    b.box(plinth_red, (0.0, 0.115, 0.0), (0.54, 0.06, 0.68), bevel=0.010, segs=1)
    b.box(stone, (0.0, 0.175, 0.0), (0.58, 0.07, 0.72), bevel=0.012, segs=1)

    # Seated guardian lion torso & proud chest
    b.ball(stone, (0.0, 0.44, -0.02), (0.18, 0.21, 0.22), n=10, steps=5)
    b.ball(stone_hi, (0.0, 0.49, 0.10), (0.15, 0.16, 0.14), n=9, steps=4)

    # Hind haunches & front legs (right paw rests on glossy brocade ball!)
    for s in (-1.0, 1.0):
        b.ball(stone, (s * 0.17, 0.30, -0.14), (0.10, 0.11, 0.15), n=8, steps=4)
        b.ball(stone_hi, (s * 0.17, 0.24, -0.02), (0.075, 0.055, 0.09), n=7, steps=3)
    # Left front pillar leg resting on plinth
    b.cylinder(stone, (-0.13, 0.23, 0.16), (-0.12, 0.46, 0.11), 0.055, n=8, r2=0.064, bevel=0.008)
    b.ball(stone_hi, (-0.13, 0.23, 0.20), (0.068, 0.048, 0.078), n=7, steps=3)
    # Right front leg raised onto embroidered toy brocade ball
    b.cylinder(stone, (0.14, 0.36, 0.20), (0.12, 0.49, 0.12), 0.054, n=8, r2=0.062, bevel=0.008)
    b.ball(stone_hi, (0.14, 0.36, 0.23), (0.064, 0.046, 0.070), n=7, steps=3)
    # Glossy brocade ball with gold equatorial band
    b.ball(plinth_red, (0.14, 0.285, 0.245), 0.088, n=10, steps=5)
    b.hoop(gold, (0.14, 0.285, 0.245), 0.089, 0.011, rot_m=rot(35.0, "Z"), n=10, k=4)

    # Sweeping stylized flame-curl tail rising along the back
    b.tube(
        stone_hi,
        [(0.0, 0.28, -0.22), (0.0, 0.38, -0.32), (0.0, 0.56, -0.30), (0.0, 0.64, -0.22)],
        [0.052, 0.062, 0.058, 0.036],
        n=6,
    )

    # Gold neck collar & temple bell
    b.hoop(plinth_red, (0.0, 0.58, 0.04), 0.135, 0.024, rot_m=rot(14.0, "X"), n=12, k=4)
    b.ball(gold, (0.0, 0.535, 0.195), 0.044, n=8, steps=4)

    # Expressive chunky foo-dog head + flared snout + brow ridge + mane curls
    b.ball(stone, (0.0, 0.74, 0.07), (0.175, 0.165, 0.165), n=12, steps=5)
    b.ball(stone_hi, (0.0, 0.695, 0.215), (0.115, 0.078, 0.082), n=9, steps=4)
    b.ball(stone_dark, (0.0, 0.735, 0.285), (0.045, 0.030, 0.025), n=7, steps=3)

    # Eyes, ears & brow ridges
    for s in (-1.0, 1.0):
        b.ball(eye_dark, (s * 0.088, 0.785, 0.205), 0.034, n=8, steps=4)
        b.ball(stone_hi, (s * 0.082, 0.835, 0.190), (0.052, 0.024, 0.036), n=7, rot_m=rot(s * -18.0, "Z"), steps=3)
        b.ball(stone, (s * 0.155, 0.865, 0.055), (0.052, 0.064, 0.038), n=7, steps=3)

    # 7 sculpted mane curls ringing the lion head
    for i in range(7):
        ang = -105.0 + i * 35.0
        rad_a = radians(ang)
        cx = sin(rad_a) * 0.185
        cy = 0.745 + cos(rad_a) * 0.165
        b.ball(stone_hi, (cx, cy, 0.01), 0.064, n=7, steps=3)

    export_prop("stone_lion_mini", b)


# ---------------------------------------------------------------------------
# 5. Plastic Cloud (stylized auspicious scrolling diorama cloud set piece)
# ---------------------------------------------------------------------------
def build_plastic_cloud() -> None:
    b = ModelBuilder()
    cloud_ivory = make_mat("CloudGlossIvory", "FFF5E2", roughness=0.22, coat=0.78)
    cloud_warm = make_mat("CloudPeachRim", "FFD9A8", roughness=0.25, coat=0.68)
    gold_scroll = make_mat("CloudGoldScroll", "F7C34E", roughness=0.20, metallic=0.78, coat=0.80)

    # Flat-ish beveled auspicious diorama cloud cluster (wide in X, shallow in Z)
    puffs = [
        ((0.00, 0.08, 0.00), (0.48, 0.36, 0.26), cloud_ivory),
        ((-0.44, 0.02, 0.02), (0.38, 0.28, 0.23), cloud_ivory),
        ((0.46, 0.00, -0.01), (0.36, 0.26, 0.22), cloud_ivory),
        ((-0.78, -0.09, 0.00), (0.26, 0.18, 0.19), cloud_warm),
        ((0.78, -0.10, 0.01), (0.24, 0.17, 0.18), cloud_warm),
        ((-0.20, 0.22, -0.02), (0.30, 0.24, 0.20), cloud_ivory),
        ((0.24, 0.20, 0.02), (0.28, 0.22, 0.19), cloud_ivory),
    ]
    for pos, sz, mat in puffs:
        b.ball(mat, pos, sz, n=12, steps=6)

    # Flat sculpted lower cloud base ribbon (classic Chinese auspicious cloud silhouette)
    b.box(cloud_warm, (0.0, -0.16, 0.0), (1.72, 0.16, 0.32), bevel=0.068, segs=2)

    # Iconic golden-trimmed spiral cloud scroll tails sweeping left & right
    for s in (-1.0, 1.0):
        b.tube(
            gold_scroll,
            [
                (s * 0.68, -0.16, 0.0),
                (s * 0.96, -0.15, 0.0),
                (s * 1.08, -0.04, 0.0),
                (s * 1.04, 0.09, 0.0),
                (s * 0.92, 0.10, 0.0),
            ],
            [0.056, 0.050, 0.042, 0.034, 0.024],
            n=8,
        )
        # Decorative golden relief swirl on front (+Z) and back (-Z)
        b.hoop(gold_scroll, (s * 0.34, -0.09, 0.225), 0.095, 0.016, rot_m=rot(90.0, "X"), n=14, k=4)
        b.hoop(gold_scroll, (s * 0.34, -0.09, -0.225), 0.095, 0.016, rot_m=rot(90.0, "X"), n=14, k=4)

    export_prop("plastic_cloud", b)


# ---------------------------------------------------------------------------
# 6. Pagoda Banner (hanging crimson & gold dojo silk banner with tassels)
# ---------------------------------------------------------------------------
def build_pagoda_banner() -> None:
    b = ModelBuilder()
    crimson = make_mat("BannerCrimsonSilk", "C9211D", roughness=0.26, coat=0.62)
    gold = make_mat("BannerTempleGold", "F6BF42", roughness=0.20, metallic=0.82, coat=0.78)
    ebony = make_mat("BannerBambooBar", "2B1D1B", roughness=0.24, coat=0.76)
    ivory = make_mat("BannerIvorySeal", "FFF0C8", roughness=0.24, coat=0.68)

    # Top lacquered crossbar with stepped gilded finial knobs
    b.cylinder(ebony, (-0.36, 0.68, 0.0), (0.36, 0.68, 0.0), 0.028, n=12, bevel=0.005)
    for s in (-1.0, 1.0):
        b.ball(gold, (s * 0.375, 0.68, 0.0), (0.042, 0.038, 0.038), n=10, steps=5)
        # Hanging silk cord V-strands rising to top brass ring
        b.cylinder(gold, (s * 0.24, 0.69, 0.0), (0.0, 0.86, 0.0), 0.010, n=8)
    b.hoop(gold, (0.0, 0.885, 0.0), 0.032, 0.009, rot_m=rot(90.0, "X"), n=12, k=5)

    # Gently waving vertical crimson silk panel (built as a thin watertight lofted strip)
    wave_rows = 10
    panel_w = 0.295
    panel_t = 0.014
    rings = []
    for j in range(wave_rows + 1):
        t = j / wave_rows
        y = 0.66 - t * 1.32
        z_wave = 0.026 * sin(t * pi * 2.0) * (0.25 + 0.75 * t)
        # Taper slightly into a traditional pointed dojo pennant near bottom
        half_w = panel_w if t < 0.82 else panel_w * (1.0 - (t - 0.82) / 0.18 * 0.38)
        rings.append(
            [
                Vector((-half_w, y, z_wave - panel_t)),
                Vector((half_w, y, z_wave - panel_t)),
                Vector((half_w, y, z_wave + panel_t)),
                Vector((-half_w, y, z_wave + panel_t)),
            ]
        )
    b.skin(crimson, rings, closed=False)

    # Stitched golden border trim strips running down both vertical edges
    for s in (-1.0, 1.0):
        edge_pts = []
        for j in range(wave_rows + 1):
            t = j / wave_rows
            y = 0.66 - t * 1.32
            z_wave = 0.026 * sin(t * pi * 2.0) * (0.25 + 0.75 * t)
            half_w = panel_w if t < 0.82 else panel_w * (1.0 - (t - 0.82) / 0.18 * 0.38)
            edge_pts.append((s * half_w, y, z_wave))
        b.tube(gold, edge_pts, 0.018, n=6)

    # Raised golden circular dojo emblem medallion on front & back of banner center
    y_emblem = 0.14
    t_e = (0.66 - y_emblem) / 1.32
    z_e = 0.026 * sin(t_e * pi * 2.0) * (0.25 + 0.75 * t_e)
    b.cylinder(ivory, (0.0, y_emblem, z_e - 0.022), (0.0, y_emblem, z_e + 0.022), 0.165, n=18, bevel=0.004)
    for s in (-1.0, 1.0):
        b.hoop(gold, (0.0, y_emblem, z_e + s * 0.020), 0.155, 0.013, rot_m=rot(90.0, "X"), n=18, k=5)
        # Stylized dojo torii crest on both faces
        b.box(crimson, (0.0, y_emblem + 0.052, z_e + s * 0.025), (0.165, 0.024, 0.008), bevel=0.0)
        b.box(crimson, (0.0, y_emblem + 0.014, z_e + s * 0.025), (0.125, 0.018, 0.008), bevel=0.0)
        for sx in (-1.0, 1.0):
            b.box(crimson, (sx * 0.044, y_emblem - 0.020, z_e + s * 0.025), (0.020, 0.130, 0.008), bevel=0.0)

    # Weighted bottom ebony bar + 3 dangling gold-beaded crimson tassels
    b.cylinder(ebony, (-0.21, -0.66, 0.0), (0.21, -0.66, 0.0), 0.020, n=10, bevel=0.004)
    for sx, y_tip in [(-0.18, -0.84), (0.0, -0.91), (0.18, -0.84)]:
        b.ball(gold, (sx, -0.70, 0.0), 0.026, n=8, steps=4)
        b.cylinder(crimson, (sx, -0.715, 0.0), (sx, y_tip, 0.0), 0.014, n=8, r2=0.028, bevel=0.003)

    export_prop("pagoda_banner", b)


def build_all() -> None:
    clear_scene()
    build_paper_lantern()
    build_gong_stand()
    build_dojo_bonsai()
    build_stone_lion_mini()
    build_plastic_cloud()
    build_pagoda_banner()
    print("All 6 arena diorama props exported and validated cleanly.")


if __name__ == "__main__":
    build_all()
