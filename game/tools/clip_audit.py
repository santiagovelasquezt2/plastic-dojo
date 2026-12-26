#!/usr/bin/env python3
"""Penetration depths from clip_probe.gd dumps. Look-only maths, no game code.

Every shell is rigid, so its signed distance grid is baked once in its own space (generalised winding number for
the sign, so open shells and overlapping pieces still read as solid). Each tick, surface samples of one shell are
looked up in the other's grid, both ways round; the larger depth is the pair's depth.
  through = depth / the thinner shell's own half thickness: 1.0 means its core is buried or it is run right through.
Usage: clip_audit.py <dumpdir> <out.csv> [stem ...]
"""
import csv, glob, hashlib, json, os, sys
from pathlib import Path
import numpy as np
from numba import njit, prange, set_num_threads

set_num_threads(1)
_DEFAULT_CACHE = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "plastic-dojo" / "gclip-sdf"
GRID, SAMPLES, CACHE = 30, 500, os.environ.get("CLIP_CACHE_DIR", str(_DEFAULT_CACHE))
JOINTS = [("Pelvis", "Torso"), ("Torso", "Head"), ("Torso", "UpperArm"), ("UpperArm", "LowerArm"),
          ("LowerArm", "Hand"), ("Pelvis", "Thigh"), ("Thigh", "Shin"), ("Shin", "Foot")]


@njit(parallel=True, fastmath=True, cache=True)
def bake(tri, lo, step, dims):
    out = np.empty(dims[0] * dims[1] * dims[2], np.float32)
    for c in prange(out.size):
        p = lo + step * np.array([c // (dims[1] * dims[2]), c // dims[2] % dims[1], c % dims[2]])
        best, wind = 1e18, 0.0
        for t in range(tri.shape[0]):
            a, b, d = tri[t, 0] - p, tri[t, 1] - p, tri[t, 2] - p
            la, lb, ld = np.sqrt((a * a).sum()), np.sqrt((b * b).sum()), np.sqrt((d * d).sum())
            det = (a[0] * (b[1] * d[2] - b[2] * d[1]) - a[1] * (b[0] * d[2] - b[2] * d[0]) + a[2] * (b[0] * d[1] - b[1] * d[0]))
            wind += np.arctan2(det, la * lb * ld + (a * b).sum() * ld + (b * d).sum() * la + (d * a).sum() * lb)
            # Closest point on the triangle (Ericson).
            ab, ac = b - a, d - a
            d1, d2 = -(ab * a).sum(), -(ac * a).sum()
            d3, d4 = -(ab * b).sum(), -(ac * b).sum()
            d5, d6 = -(ab * d).sum(), -(ac * d).sum()
            va, vb, vc = d3 * d6 - d5 * d4, d5 * d2 - d1 * d6, d1 * d4 - d3 * d2
            if d1 <= 0 and d2 <= 0: q = a
            elif d3 >= 0 and d4 <= d3: q = b
            elif d6 >= 0 and d5 <= d6: q = d
            elif vc <= 0 and d1 >= 0 and d3 <= 0: q = a + ab * (d1 / (d1 - d3 + 1e-30))
            elif vb <= 0 and d2 >= 0 and d6 <= 0: q = a + ac * (d2 / (d2 - d6 + 1e-30))
            elif va <= 0 and d4 - d3 >= 0 and d5 - d6 >= 0: q = b + (d - b) * ((d4 - d3) / (d4 - d3 + d5 - d6 + 1e-30))
            else:
                k = 1.0 / (va + vb + vc + 1e-30)
                q = a + ab * (vb * k) + ac * (vc * k)
            m = (q * q).sum()
            if m < best: best = m
        out[c] = np.sqrt(best) * (1.0 if abs(wind) > np.pi else -1.0)   # positive inside
    return out


@njit(fastmath=True, cache=True)
def deepest(pts, rot, org, grid, lo, step, dims):
    """Deepest sample (world points) in a baked grid; rot maps world offsets into the shell's scaled space."""
    best, where = 0.0, -1
    for i in range(pts.shape[0]):
        w = pts[i] - org
        ok = True
        cell, frac = np.empty(3, np.int64), np.empty(3)
        for k in range(3):
            g = (rot[k, 0] * w[0] + rot[k, 1] * w[1] + rot[k, 2] * w[2] - lo[k]) / step[k]
            if g < 0 or g >= dims[k] - 1:
                ok = False
                break
            cell[k] = int(g); frac[k] = g - cell[k]
        if not ok: continue
        v = 0.0
        for c in range(8):
            x, y, z = c >> 2 & 1, c >> 1 & 1, c & 1
            v += grid[((cell[0] + x) * dims[1] + cell[1] + y) * dims[2] + cell[2] + z] * \
                (frac[0] if x else 1 - frac[0]) * (frac[1] if y else 1 - frac[1]) * (frac[2] if z else 1 - frac[2])
        if v > best: best, where = v, i
    return best, where


class Shell:
    def __init__(self, tri, scale):
        tri = (tri * scale).astype(np.float64)
        # Godot winds front faces clockwise. Only |winding| is used, so the order does not matter.
        area = np.linalg.norm(np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), axis=1)
        self.ok = area.sum() > 1e-9
        if not self.ok: return
        tri, area = tri[area > 1e-12], area[area > 1e-12]
        rng = np.random.default_rng(1)
        pick = tri[rng.choice(len(tri), SAMPLES, p=area / area.sum())]
        r1, r2 = np.sqrt(rng.random(SAMPLES))[:, None], rng.random(SAMPLES)[:, None]
        self.pts = (1 - r1) * pick[:, 0] + r1 * (1 - r2) * pick[:, 1] + r1 * r2 * pick[:, 2]
        lo, hi = tri.min((0, 1)), tri.max((0, 1))
        self.mid, self.radius = (lo + hi) / 2, np.linalg.norm(hi - lo) / 2
        pad = (hi - lo).max() * .02 + 1e-4
        self.lo = lo - pad
        size = hi - lo + 2 * pad
        self.dims = np.clip(np.ceil(size / size.max() * GRID * 1.4), 14, 42).astype(np.int64)
        self.step = size / (self.dims - 1)
        os.makedirs(CACHE, mode=0o700, exist_ok=True)
        key = os.path.join(CACHE, f"{hashlib.sha256(tri.astype(np.float32).tobytes() + self.dims.tobytes()).hexdigest()[:32]}.npy")
        if os.path.exists(key): self.grid = np.load(key, allow_pickle=False)
        else:
            self.grid = bake(tri, self.lo, self.step, self.dims)
            np.save(key, self.grid)
        self.half = max(float(self.grid.max()), 1e-4)


def limb(d): return d[:-1] if d[-1:] in "LR" and d not in ("Prop",) else d


def jointed(a, b):
    if a["actor"] != b["actor"]: return False
    if a["driver"] == b["driver"]: return True
    x, y = a["driver"], b["driver"]
    if x[-1] in "LR" and y[-1] in "LR" and x[-1] != y[-1]: return False
    return (limb(x), limb(y)) in JOINTS or (limb(y), limb(x)) in JOINTS


def audit(stem):
    meta = json.load(open(stem + ".json"))
    info = meta["shells"]
    tris = np.fromfile(stem + ".tri", np.float32).reshape(-1, 3, 3)
    pose = np.fromfile(stem + ".pose", np.float32).reshape(len(meta["ticks"]), len(info), 4, 3).astype(np.float64)
    shells, at = [], 0
    for i, s in enumerate(info):
        n = s["verts"] // 3
        s["scale0"] = np.linalg.norm(pose[0, i, :3], axis=1).round(3)   # rounded, or float noise defeats the cache
        shells.append(Shell(tris[at:at + n], s["scale0"]) if n and s["scale0"].min() > 1e-6 else None)
        if shells[-1] is not None and not shells[-1].ok: shells[-1] = None
        at += n
    live = [i for i, s in enumerate(shells) if s]
    pairs = [(i, j) for a, i in enumerate(live) for j in live[a + 1:] if not jointed(info[i], info[j])]
    one, two = np.array(pairs).T
    rows = []
    for t, tick in enumerate(meta["ticks"]):
        rot, org, pts, shrink, mid = {}, {}, {}, {}, {}
        size = np.zeros(len(shells))
        for i in live:
            m = pose[t, i, :3] / info[i]["scale0"][:, None]           # rows = scaled-space axes in world
            if pose[t, i, 3, 1] < -90 or abs(np.linalg.det(m)) < 1e-6: continue
            rot[i], org[i], pts[i] = np.linalg.inv(m.T), pose[t, i, 3], shells[i].pts @ m + pose[t, i, 3]
            stretch = np.linalg.norm(m, axis=1)
            shrink[i], mid[i], size[i] = stretch.min(), shells[i].mid @ m + org[i], shells[i].radius * stretch.max()
        centre = np.array([mid.get(i, (1e6 * (i + 1), 0, 0)) for i in range(len(shells))])
        near = np.linalg.norm(centre[one] - centre[two], axis=1) < size[one] + size[two]
        for i, j in zip(one[near], two[near]):
            a, b = shells[i], shells[j]
            d1, w1 = deepest(pts[i], rot[j], org[j], b.grid, b.lo, b.step, b.dims)
            d2, w2 = deepest(pts[j], rot[i], org[i], a.grid, a.lo, a.step, a.dims)
            d1, d2 = d1 * shrink[j], d2 * shrink[i]
            d, w = (d1, pts[i][w1]) if d1 >= d2 else (d2, pts[j][w2])
            if d > .004: rows.append((t, i, j, d, d / min(a.half, b.half), *w))
    return meta, rows


def main():
    os.makedirs(CACHE, exist_ok=True)
    stems = [os.path.join(sys.argv[1], s) for s in sys.argv[3:]] or [p[:-5] for p in sorted(glob.glob(sys.argv[1] + "/*.json"))]
    with open(sys.argv[2], "w", newline="") as f:
        out = csv.writer(f)
        out.writerow("who take hz tick clip frame actorA partA shellA actorB partB shellB depth_cm through x y z".split())
        for stem in stems:
            meta, rows = audit(stem)
            for t, i, j, d, k, x, y, z in rows:
                a, b, tick = meta["shells"][i], meta["shells"][j], meta["ticks"][t]
                out.writerow([meta["who"], meta["take"], meta["hz"], tick["f"], tick["action"] or tick["clip"], tick["frame"],
                              a["actor"], a["driver"], a["name"], b["actor"], b["driver"], b["name"],
                              f"{d*100:.2f}", f"{k:.2f}", f"{x:.3f}", f"{y:.3f}", f"{z:.3f}"])
            print(os.path.basename(stem), len(meta["ticks"]), "ticks", len(rows), "overlaps", flush=True)


if __name__ == "__main__":
    main()
