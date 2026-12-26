#!/usr/bin/env python3
"""Biomechanical joint-angle analyzer and simulation telemetry overlay tool.

Parses console Plastic Dojo: Plastic Dojo frame-by-frame reference studies
(`research/motion/*/keyposes.json`), computes first-principles joint dynamics:
  - Unwrapped local hinge and world-space angular trajectories at 60 Hz
  - Angular velocity (deg/s) and angular acceleration (deg/s^2)
  - Peak overshoot (deg), settle time (ms), logarithmic decrement & 2nd-order
    step/ringdown fit (natural frequency omega_n [rad/s], damping ratio zeta)
  - Inter-segment phase lag (ms and 60 Hz ticks) via velocity cross-correlation
    and extremum-to-extremum timing (head vs spine, elbow vs shoulder, wrist vs
    elbow, knee vs hip, ankle vs knee)

Overlays simulated Godot fighter telemetry JSON (e.g. from body_telemetry_probe.gd)
onto console reference trajectories and outputs annotated PNG overlay plots with
RMSE, phase lag, overshoot delta, and damping delta metrics.

Usage examples:
  # Analyze all core reference clips and export JSON + summary plots
  python3 game/tools/body_joint_overlay.py analyze --all \
      --out-dir /tmp/body_research_check

  # Analyze a specific clip and take
  python3 game/tools/body_joint_overlay.py analyze \
      --clip bodypart_head_spine_arms --take 1 \
      --out-dir /tmp/body_research_check

  # Overlay simulated telemetry JSON onto a console reference clip
  python3 game/tools/body_joint_overlay.py overlay \
      --clip punch_light --take 0 \
      --sim /path/to/sim_telemetry.json \
      --out /tmp/body_research_check/overlay_punch_light.png

  # Run built-in synthetic overlay verification (tests PD-filtered overlay plots)
  python3 game/tools/body_joint_overlay.py verify \
      --out-dir /tmp/body_research_check
"""

from __future__ import annotations

import argparse
import json
import math
import os
import sys
import tempfile
from dataclasses import asdict, dataclass, field
from pathlib import Path
from typing import Any, Dict, List, Optional, Sequence, Tuple

import numpy as np
from scipy import optimize, signal
from scipy.interpolate import PchipInterpolator

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt


# ---------------------------------------------------------------------------
# Canonical joint hierarchy & clip metadata (matches motion_keypose_v2.gd)
# ---------------------------------------------------------------------------

CANONICAL_JOINTS: List[str] = [
    "spine",
    "head",
    "shoulder_L",
    "elbow_L",
    "wrist_L",
    "shoulder_R",
    "elbow_R",
    "wrist_R",
    "hip_L",
    "knee_L",
    "ankle_L",
    "hip_R",
    "knee_R",
    "ankle_R",
]

# Parent map for reconstructing world/local angles
DEFAULT_PARENT: Dict[str, Optional[str]] = {
    "spine": None,
    "head": "spine",
    "shoulder_L": "spine",
    "elbow_L": "shoulder_L",
    "wrist_L": "elbow_L",
    "shoulder_R": "spine",
    "elbow_R": "shoulder_R",
    "wrist_R": "elbow_R",
    "hip_L": None,
    "knee_L": "hip_L",
    "ankle_L": "knee_L",
    "hip_R": None,
    "knee_R": "hip_R",
    "ankle_R": "knee_R",
}

# Exact metadata per motion clip (take ranges, primary axis, reference space)
# Matches research/motion/*/study.md and game/scripts/physics/motion_keypose_v2.gd.
CLIP_META: Dict[str, Dict[str, Any]] = {
    "bodypart_head_spine_arms": {
        "axis": 2, "space": "relative", "hip_parent": None,
        "takes": [
            {"id": "A_planted_swing", "start": 0, "end": 30, "facing": 1, "lead": "L"},
            {"id": "B_kick_landing_guard", "start": 31, "end": 56, "facing": 1, "lead": "R"},
        ],
    },
    "bodypart_hips_legs_feet": {
        "axis": 2,
        "joint_axes": {
            "hip_L": 0, "hip_R": 0, "knee_L": 0, "knee_R": 0,
            "ankle_L": 0, "ankle_R": 0, "elbow_L": 0, "elbow_R": 0,
        },
        "space": "relative", "hip_parent": None,
        "takes": [
            {"id": "A_landing_stride", "start": 0, "end": 16, "facing": 1, "lead": "L"},
            {"id": "B_pivot_guard", "start": 17, "end": 54, "facing": -1, "lead": "R"},
        ],
    },
    "idle_stance": {
        "axis": 2, "space": "relative", "hip_parent": None,
        "takes": [{"id": "planted_guard", "start": 0, "end": 48, "facing": -1, "lead": "R"}],
    },
    "walk_cycle": {
        "axis": 2, "space": "relative", "hip_parent": None,
        "takes": [{"id": "braking_stride", "start": 0, "end": 28, "facing": -1, "lead": "R"}],
    },
    "run_cycle": {
        "axis": 0, "negate_x": True, "space": "abs_proximal", "hip_parent": None,
        "head_abs": True,
        "takes": [
            {"id": "A_brake_reverse", "start": 0, "end": 34, "facing": -1, "lead": "R"},
            {"id": "B_steady_sprint", "start": 35, "end": 55, "facing": -1, "lead": "R"},
        ],
    },
    "jump_arc": {
        "axis": 2, "space": "abs_proximal", "hip_parent": None,
        "takes": [{"id": "floor_to_floor", "start": 0, "end": 82, "facing": 1, "lead": "L"}],
    },
    "punch_light": {
        "axis": 2, "space": "relative", "hip_parent": None,
        "takes": [{"id": "left_jab", "start": 0, "end": 23, "facing": -1, "lead": "L"}],
    },
    "punch_heavy": {
        "axis": 2, "space": "relative", "hip_parent": None,
        "takes": [{"id": "left_target_break", "start": 0, "end": 49, "facing": -1, "lead": "L"}],
    },
    "kick_light": {
        "axis": 2, "space": "abs_all", "hip_parent": None,
        "takes": [{"id": "grounded_kick", "start": 0, "end": 34, "facing": -1, "lead": "L"}],
    },
    "kick_heavy": {
        "axis": 2, "space": "relative", "hip_parent": None,
        "takes": [{"id": "flying_kick", "start": 0, "end": 52, "facing": 1, "lead": "R"}],
    },
    "hit_reactions": {
        "axis": 2, "space": "relative", "hip_parent": None,
        "takes": [
            {"id": "A_light_flinch", "start": 0, "end": 23, "facing": 1, "lead": "L"},
            {"id": "B_heavy_stagger", "start": 24, "end": 72, "facing": 1, "lead": "L"},
            {"id": "C_launch_curl_whip", "start": 73, "end": 138, "facing": -1, "lead": "R"},
        ],
    },
    "knockdown_flop": {
        "axis": 2, "space": "relative", "hip_parent": None,
        "takes": [{"id": "sweep_flop_rise", "start": 0, "end": 56, "facing": -1, "lead": "L"}],
    },
    "getup_supine": {
        "axis": 2, "space": "relative", "hip_parent": None,
        "takes": [{"id": "supine_rise", "start": 0, "end": 50, "facing": -1, "lead": "L"}],
    },
    "getup_prone": {
        "axis": 2, "space": "abs_all", "hip_parent": None,
        "takes": [{"id": "prone_pushup", "start": 0, "end": 29, "facing": 1, "lead": "L"}],
    },
    "grab_hold": {
        "axis": 2, "space": "relative", "hip_parent": None,
        "takes": [
            {"id": "A_latch_stumble", "start": 0, "end": 47, "facing": 1, "lead": "R"},
            {"id": "B_stationary_hold", "start": 48, "end": 83, "facing": 1, "lead": "R"},
        ],
    },
    "pot_crate_carry": {
        "axis": 2, "space": "relative", "hip_parent": None,
        "takes": [{"id": "chest_cradle_throw", "start": 0, "end": 88, "facing": 1, "lead": "L"}],
    },
    "throw_wall_slam": {
        "axis": 2, "space": "relative", "hip_parent": "spine",
        "takes": [{"id": "throw_wall_rebound", "start": 0, "end": 126, "facing": -1, "lead": "L"}],
    },
    "chi_lightning_slam": {
        "axis": 2, "space": "relative", "hip_parent": None,
        "takes": [
            {"id": "A_lightning_ball", "start": 0, "end": 72, "facing": 1, "lead": "L"},
            {"id": "B_chi_slam", "start": 73, "end": 140, "facing": 1, "lead": "L"},
        ],
    },
    "chi_meditate_firefly": {
        "axis": 2, "space": "relative", "hip_parent": "spine",
        "takes": [
            {"id": "A_meditate", "start": 0, "end": 238, "facing": 1, "lead": "L"},
            {"id": "B_firefly", "start": 239, "end": 321, "facing": 1, "lead": "R"},
        ],
    },
    "block_parry": {
        "axis": 2, "space": "relative", "hip_parent": None,
        "takes": [{"id": "guard_aim_cycle", "start": 0, "end": 63, "facing": 1, "lead": "L"}],
    },
    "taunts_victory": {
        "axis": 2, "space": "relative", "hip_parent": "spine",
        "takes": [
            {"id": "K_koth_free_pose", "start": 0, "end": 56, "facing": 1, "lead": "L"},
            {"id": "M_victory_cycle", "start": 57, "end": 139, "facing": 1, "lead": "L"},
            {"id": "Y_ko_flop", "start": 140, "end": 192, "facing": 1, "lead": "L"},
        ],
    },
    "combo_strings": {
        "axis": 2, "space": "relative", "hip_parent": None,
        "takes": [
            {"id": "A_3hit_right", "start": 0, "end": 76, "facing": 1, "lead": "L"},
            {"id": "B_4hit_left", "start": 77, "end": 169, "facing": -1, "lead": "R"},
        ],
    },
    "aerial_attacks": {
        "axis": 2, "space": "relative", "hip_parent": "spine",
        "takes": [
            {"id": "A_air_punch", "start": 0, "end": 24, "facing": 1, "lead": "R"},
            {"id": "B_air_kick", "start": 25, "end": 67, "facing": 1, "lead": "L"},
            {"id": "C_dive_slam", "start": 68, "end": 148, "facing": 1, "lead": "R"},
        ],
    },
    "double_wall_jump_swing": {
        "axis": 2, "space": "relative", "hip_parent": "spine",
        "takes": [
            {"id": "A_ledge_fall", "start": 0, "end": 80, "facing": -1, "lead": "R"},
            {"id": "B_two_launches", "start": 81, "end": 175, "facing": 1, "lead": "L"},
            {"id": "C_platform_swing", "start": 176, "end": 432, "facing": 1, "lead": "R"},
        ],
    },
}

# Mapping from Godot RigidBody3D names or common telemetry aliases to canonical joints
GODOT_TO_CANONICAL: Dict[str, str] = {
    "pelvis": "pelvis",
    "Pelvis": "pelvis",
    "torso": "spine",
    "Torso": "spine",
    "spine": "spine",
    "Spine": "spine",
    "head": "head",
    "Head": "head",
    "neck": "head",
    "Neck": "head",
    "UpperArmL": "shoulder_L",
    "upper_arm_L": "shoulder_L",
    "shoulder_L": "shoulder_L",
    "LowerArmL": "elbow_L",
    "ForearmL": "elbow_L",
    "lower_arm_L": "elbow_L",
    "forearm_L": "elbow_L",
    "elbow_L": "elbow_L",
    "HandL": "wrist_L",
    "hand_L": "wrist_L",
    "wrist_L": "wrist_L",
    "UpperArmR": "shoulder_R",
    "upper_arm_R": "shoulder_R",
    "shoulder_R": "shoulder_R",
    "LowerArmR": "elbow_R",
    "ForearmR": "elbow_R",
    "lower_arm_R": "elbow_R",
    "forearm_R": "elbow_R",
    "elbow_R": "elbow_R",
    "HandR": "wrist_R",
    "hand_R": "wrist_R",
    "wrist_R": "wrist_R",
    "ThighL": "hip_L",
    "thigh_L": "hip_L",
    "hip_L": "hip_L",
    "ShinL": "knee_L",
    "shin_L": "knee_L",
    "knee_L": "knee_L",
    "FootL": "ankle_L",
    "foot_L": "ankle_L",
    "ankle_L": "ankle_L",
    "ThighR": "hip_R",
    "thigh_R": "hip_R",
    "hip_R": "hip_R",
    "ShinR": "knee_R",
    "shin_R": "knee_R",
    "knee_R": "knee_R",
    "FootR": "ankle_R",
    "foot_R": "ankle_R",
    "ankle_R": "ankle_R",
}

CORE_CLIPS: List[str] = [
    "bodypart_head_spine_arms",
    "bodypart_hips_legs_feet",
    "idle_stance",
    "walk_cycle",
    "run_cycle",
    "jump_arc",
    "punch_light",
    "punch_heavy",
    "kick_light",
    "kick_heavy",
    "hit_reactions",
    "knockdown_flop",
    "getup_supine",
    "getup_prone",
    "grab_hold",
    "pot_crate_carry",
    "throw_wall_slam",
    "chi_lightning_slam",
    "chi_meditate_firefly",
    "block_parry",
    "taunts_victory",
]

PHASE_LAG_PAIRS: List[Tuple[str, str, str]] = [
    ("spine", "head", "head_vs_spine"),
    ("shoulder_L", "elbow_L", "elbowL_vs_shoulderL"),
    ("shoulder_R", "elbow_R", "elbowR_vs_shoulderR"),
    ("elbow_L", "wrist_L", "wristL_vs_elbowL"),
    ("elbow_R", "wrist_R", "wristR_vs_elbowR"),
    ("hip_L", "knee_L", "kneeL_vs_hipL"),
    ("hip_R", "knee_R", "kneeR_vs_hipR"),
    ("knee_L", "ankle_L", "ankleL_vs_kneeL"),
    ("knee_R", "ankle_R", "ankleR_vs_kneeR"),
    ("spine", "shoulder_L", "shoulderL_vs_spine"),
    ("spine", "shoulder_R", "shoulderR_vs_spine"),
    ("head", "elbow_L", "elbowL_vs_head"),
    ("head", "elbow_R", "elbowR_vs_head"),
]


# ---------------------------------------------------------------------------
# Angle math utilities
# ---------------------------------------------------------------------------

def wrap_deg(angle: np.ndarray | float) -> np.ndarray | float:
    """Wrap angle(s) to [-180, 180) degrees."""
    return (np.asarray(angle) + 180.0) % 360.0 - 180.0


def unwrap_deg(angles: np.ndarray) -> np.ndarray:
    """Unwrap a 1D degree trajectory continuously across +-180 deg seams."""
    if len(angles) <= 1:
        return np.asarray(angles, dtype=float)
    return np.rad2deg(np.unwrap(np.deg2rad(np.asarray(angles, dtype=float))))


def interpolate_angle_track(
    t_keys: np.ndarray, a_keys_deg: np.ndarray, t_grid: np.ndarray
) -> np.ndarray:
    """Unwrapped shortest-arc PCHIP interpolation onto a uniform time grid."""
    unwrapped = unwrap_deg(a_keys_deg)
    if len(t_keys) < 2:
        return np.full_like(t_grid, unwrapped[0] if len(unwrapped) else 0.0, dtype=float)
    # Remove any duplicate timestamps defensively
    _, unique_idx = np.unique(t_keys, return_index=True)
    t_u = t_keys[unique_idx]
    a_u = unwrapped[unique_idx]
    if len(t_u) == 2:
        return np.interp(t_grid, t_u, a_u)
    interp = PchipInterpolator(t_u, a_u, extrapolate=True)
    return interp(t_grid)


# ---------------------------------------------------------------------------
# Data structures
# ---------------------------------------------------------------------------

@dataclass
class SecondOrderFit:
    method: str
    omega_n_rad_s: float
    zeta: float
    kp_over_I: float
    kd_over_I: float
    overshoot_deg: float
    overshoot_pct: float
    settle_time_ms: float
    fit_rmse_deg: float
    window_ticks: Tuple[int, int]
    valid: bool = True


@dataclass
class JointMetrics:
    joint: str
    min_deg: float
    max_deg: float
    span_deg: float
    mean_deg: float
    max_vel_dps: float
    rms_vel_dps: float
    max_acc_dps2: float
    peak_overshoot_deg: float
    dominant_freq_hz: float
    second_order: Optional[SecondOrderFit] = None


@dataclass
class PhaseLagResult:
    pair: str
    ref_joint: str
    target_joint: str
    xcorr_lag_ms: float
    xcorr_lag_ticks: float
    xcorr_peak: float
    peak_vel_lag_ms: float
    peak_vel_lag_ticks: float
    interpretation: str


@dataclass
class TakeTrajectory:
    clip: str
    take_index: int
    take_id: str
    source_video: str
    source_frame_range: Tuple[int, int]
    pts_range: Tuple[float, float]
    tick_range: Tuple[int, int]
    facing: int
    lead_side: str
    hz: float
    t_sec: np.ndarray
    ticks_60hz: np.ndarray
    local_deg: Dict[str, np.ndarray]
    world_deg: Dict[str, np.ndarray]
    vel_local_dps: Dict[str, np.ndarray]
    vel_world_dps: Dict[str, np.ndarray]
    root_pos_m: np.ndarray
    root_vel_mps: np.ndarray
    foot_plants: Dict[str, np.ndarray]
    phases: List[Tuple[str, int, int]]
    study_overshoot_deg: np.ndarray
    toy_signature: Dict[str, Any]


@dataclass
class OverlayComparison:
    joint: str
    rmse_deg: float
    max_abs_err_deg: float
    phase_lag_delta_ms: float
    phase_lag_delta_ticks: float
    ref_overshoot_deg: float
    sim_overshoot_deg: float
    overshoot_delta_deg: float
    ref_zeta: Optional[float]
    sim_zeta: Optional[float]
    zeta_delta: Optional[float]
    ref_omega_n: Optional[float]
    sim_omega_n: Optional[float]
    omega_n_delta: Optional[float]
    within_12deg_tol: bool


# ---------------------------------------------------------------------------
# Reference keyposes.json loader
# ---------------------------------------------------------------------------

def find_repo_root(start: Optional[Path] = None) -> Path:
    """Locate the repository root containing `research/motion`."""
    cur = (start or Path(__file__).resolve()).parent
    for candidate in [cur, *cur.parents]:
        if (candidate / "research" / "motion").is_dir():
            return candidate
    if (Path.cwd() / "research" / "motion").is_dir():
        return Path.cwd()
    raise FileNotFoundError("Could not locate research/motion directory from " + str(cur))


def _raw_joint_bearing(
    kf: Dict[str, Any], joint: str, meta: Dict[str, Any]
) -> float:
    triple = kf["joints_deg"].get(joint, [0.0, 0.0, 0.0])
    joint_axes = meta.get("joint_axes", {})
    axis = joint_axes.get(joint, meta.get("axis", 2))
    val = float(triple[axis])
    if axis == 0 and meta.get("negate_x", False):
        val = -val
    return val


def load_reference_take(
    clip: str,
    take_index: int = 0,
    repo_root: Optional[Path] = None,
    hz: float = 60.0,
) -> TakeTrajectory:
    """Load a single continuous take from research/motion/<clip>/keyposes.json."""
    root = repo_root or find_repo_root()
    path = root / "research" / "motion" / clip / "keyposes.json"
    if not path.is_file():
        raise FileNotFoundError(f"Reference keyposes not found: {path}")

    with path.open("r", encoding="utf-8") as f:
        data = json.load(f)

    meta = CLIP_META.get(clip)
    if meta is None:
        total = int(data.get("total_frames_60hz", len(data["keyframes"])))
        meta = {
            "axis": 2, "space": "relative", "hip_parent": None,
            "takes": [{"id": "take_0", "start": 0, "end": total - 1, "facing": 1, "lead": "L"}],
        }

    takes = meta["takes"]
    if take_index < 0 or take_index >= len(takes):
        raise IndexError(f"Take index {take_index} out of range for {clip} (has {len(takes)} takes)")

    tk = takes[take_index]
    t0_tick, t1_tick = int(tk["start"]), int(tk["end"])
    kfs = [kf for kf in data["keyframes"] if t0_tick <= int(kf["frame_60hz"]) <= t1_tick]
    if len(kfs) < 2:
        raise ValueError(f"Take {take_index} of {clip} has fewer than 2 keyframes")

    # Relative time from take start
    pts0 = float(kfs[0]["pts_sec"])
    t_keys = np.array([(float(kf["frame_60hz"]) - t0_tick) / 60.0 for kf in kfs], dtype=float)
    duration = (t1_tick - t0_tick) / 60.0
    n_samples = max(2, int(round(duration * hz)) + 1)
    t_grid = np.linspace(0.0, duration, n_samples)
    ticks_60hz = t0_tick + t_grid * 60.0

    space = meta.get("space", "relative")
    hip_parent = meta.get("hip_parent", None)
    head_abs = bool(meta.get("head_abs", False))

    # Extract raw angles at keyframes and convert into BOTH local and world bearings
    raw_at_keys: Dict[str, np.ndarray] = {}
    for j in CANONICAL_JOINTS:
        raw_at_keys[j] = np.array([_raw_joint_bearing(kf, j, meta) for kf in kfs], dtype=float)

    world_at_keys: Dict[str, np.ndarray] = {}
    local_at_keys: Dict[str, np.ndarray] = {}

    if space == "abs_all":
        for j in CANONICAL_JOINTS:
            world_at_keys[j] = raw_at_keys[j].copy()
        for j in CANONICAL_JOINTS:
            p = hip_parent if (j.startswith("hip_") and hip_parent) else DEFAULT_PARENT[j]
            if p is None:
                local_at_keys[j] = world_at_keys[j].copy()
            else:
                local_at_keys[j] = wrap_deg(world_at_keys[j] - world_at_keys[p])
    elif space == "abs_proximal":
        world_at_keys["spine"] = raw_at_keys["spine"].copy()
        local_at_keys["spine"] = raw_at_keys["spine"].copy()
        if head_abs:
            world_at_keys["head"] = raw_at_keys["head"].copy()
            local_at_keys["head"] = wrap_deg(world_at_keys["head"] - world_at_keys["spine"])
        else:
            local_at_keys["head"] = raw_at_keys["head"].copy()
            world_at_keys["head"] = world_at_keys["spine"] + local_at_keys["head"]
        for s in ("L", "R"):
            sh, el, wr = f"shoulder_{s}", f"elbow_{s}", f"wrist_{s}"
            hi, kn, an = f"hip_{s}", f"knee_{s}", f"ankle_{s}"
            world_at_keys[sh] = raw_at_keys[sh].copy()
            local_at_keys[sh] = wrap_deg(world_at_keys[sh] - world_at_keys["spine"])
            local_at_keys[el] = raw_at_keys[el].copy()
            world_at_keys[el] = world_at_keys[sh] + local_at_keys[el]
            local_at_keys[wr] = raw_at_keys[wr].copy()
            world_at_keys[wr] = world_at_keys[el] + local_at_keys[wr]

            world_at_keys[hi] = raw_at_keys[hi].copy()
            local_at_keys[hi] = raw_at_keys[hi].copy()
            local_at_keys[kn] = raw_at_keys[kn].copy()
            world_at_keys[kn] = world_at_keys[hi] + local_at_keys[kn]
            local_at_keys[an] = raw_at_keys[an].copy()
            world_at_keys[an] = world_at_keys[kn] + local_at_keys[an]
    else:  # "relative"
        world_at_keys["spine"] = raw_at_keys["spine"].copy()
        local_at_keys["spine"] = raw_at_keys["spine"].copy()
        local_at_keys["head"] = raw_at_keys["head"].copy()
        world_at_keys["head"] = world_at_keys["spine"] + local_at_keys["head"]
        for s in ("L", "R"):
            sh, el, wr = f"shoulder_{s}", f"elbow_{s}", f"wrist_{s}"
            hi, kn, an = f"hip_{s}", f"knee_{s}", f"ankle_{s}"
            local_at_keys[sh] = raw_at_keys[sh].copy()
            world_at_keys[sh] = world_at_keys["spine"] + local_at_keys[sh]
            local_at_keys[el] = raw_at_keys[el].copy()
            world_at_keys[el] = world_at_keys[sh] + local_at_keys[el]
            local_at_keys[wr] = raw_at_keys[wr].copy()
            world_at_keys[wr] = world_at_keys[el] + local_at_keys[wr]

            local_at_keys[hi] = raw_at_keys[hi].copy()
            if hip_parent == "spine":
                world_at_keys[hi] = world_at_keys["spine"] + local_at_keys[hi]
            else:
                world_at_keys[hi] = local_at_keys[hi].copy()
            local_at_keys[kn] = raw_at_keys[kn].copy()
            world_at_keys[kn] = world_at_keys[hi] + local_at_keys[kn]
            local_at_keys[an] = raw_at_keys[an].copy()
            world_at_keys[an] = world_at_keys[kn] + local_at_keys[an]

    # Interpolate onto uniform grid
    local_deg: Dict[str, np.ndarray] = {}
    world_deg: Dict[str, np.ndarray] = {}
    vel_local_dps: Dict[str, np.ndarray] = {}
    vel_world_dps: Dict[str, np.ndarray] = {}
    dt = 1.0 / hz

    for j in CANONICAL_JOINTS:
        local_deg[j] = interpolate_angle_track(t_keys, local_at_keys[j], t_grid)
        world_deg[j] = interpolate_angle_track(t_keys, world_at_keys[j], t_grid)
        vel_local_dps[j] = np.gradient(local_deg[j], dt)
        vel_world_dps[j] = np.gradient(world_deg[j], dt)

    # Root pos & vel
    rpos_keys = np.array([kf["root_pos_m"] for kf in kfs], dtype=float)
    rvel_keys = np.array([kf["root_vel_mps"] for kf in kfs], dtype=float)
    root_pos_m = np.column_stack([np.interp(t_grid, t_keys, rpos_keys[:, c]) for c in range(3)])
    root_vel_mps = np.column_stack([np.interp(t_grid, t_keys, rvel_keys[:, c]) for c in range(3)])

    # Foot plants (step-hold)
    plant_l = np.array([1.0 if kf["foot_plants"]["left"] else 0.0 for kf in kfs])
    plant_r = np.array([1.0 if kf["foot_plants"]["right"] else 0.0 for kf in kfs])
    idx_hold = np.clip(np.searchsorted(t_keys, t_grid, side="right") - 1, 0, len(kfs) - 1)
    foot_plants = {"left": plant_l[idx_hold] > 0.5, "right": plant_r[idx_hold] > 0.5}

    ov_keys = np.array([float(kf.get("overshoot_deg", 0.0)) for kf in kfs], dtype=float)
    study_overshoot = np.interp(t_grid, t_keys, ov_keys)

    # Clip phases inside this take
    phases: List[Tuple[str, int, int]] = []
    for ph in data.get("phases", []):
        ps, pe = int(ph["start_frame"]), int(ph["end_frame"])
        if pe >= t0_tick and ps <= t1_tick:
            phases.append((str(ph["name"]), max(ps, t0_tick), min(pe, t1_tick)))

    return TakeTrajectory(
        clip=clip,
        take_index=take_index,
        take_id=str(tk["id"]),
        source_video=str(kfs[0].get("source_video", "unknown")),
        source_frame_range=(int(kfs[0]["source_frame"]), int(kfs[-1]["source_frame"])),
        pts_range=(pts0, float(kfs[-1]["pts_sec"])),
        tick_range=(t0_tick, t1_tick),
        facing=int(tk.get("facing", 1)),
        lead_side=str(tk.get("lead", "L")),
        hz=hz,
        t_sec=t_grid,
        ticks_60hz=ticks_60hz,
        local_deg=local_deg,
        world_deg=world_deg,
        vel_local_dps=vel_local_dps,
        vel_world_dps=vel_world_dps,
        root_pos_m=root_pos_m,
        root_vel_mps=root_vel_mps,
        foot_plants=foot_plants,
        phases=phases,
        study_overshoot_deg=study_overshoot,
        toy_signature=dict(data.get("plastic_toy_signature", {})),
    )


# ---------------------------------------------------------------------------
# Second-order PD / spring-damper response fitting & logarithmic decrement
# ---------------------------------------------------------------------------

def second_order_response(
    t: np.ndarray,
    theta_inf: float,
    theta_0: float,
    vel_0: float,
    omega_n: float,
    zeta: float,
) -> np.ndarray:
    """Analytical solution of theta'' + 2*zeta*wn*theta' + wn^2*(theta - theta_inf) = 0."""
    e0 = theta_0 - theta_inf
    wn = max(omega_n, 1e-3)
    z = max(zeta, 1e-3)
    if z < 0.999:
        wd = wn * math.sqrt(1.0 - z * z)
        c1 = e0
        c2 = (vel_0 + z * wn * e0) / wd
        return theta_inf + np.exp(-z * wn * t) * (c1 * np.cos(wd * t) + c2 * np.sin(wd * t))
    elif z > 1.001:
        sq = math.sqrt(z * z - 1.0)
        r1 = -wn * (z - sq)
        r2 = -wn * (z + sq)
        c1 = (vel_0 - r2 * e0) / (r1 - r2)
        c2 = e0 - c1
        return theta_inf + c1 * np.exp(r1 * t) + c2 * np.exp(r2 * t)
    else:
        c1 = e0
        c2 = vel_0 + wn * e0
        return theta_inf + (c1 + c2 * t) * np.exp(-wn * t)


def fit_second_order_segment(
    t_sec: np.ndarray,
    angle_deg: np.ndarray,
    hz: float = 60.0,
) -> Optional[SecondOrderFit]:
    """Identify the strongest transient step/rebound window and fit a 2nd-order PD model.

    Combines logarithmic decrement estimation (when an oscillatory overshoot and
    return exist) with bounded nonlinear least-squares fitting of the full
    second-order ODE trajectory.
    """
    n = len(angle_deg)
    if n < 8:
        return None

    span = float(np.max(angle_deg) - np.min(angle_deg))
    if span < 3.0:
        return None

    dt = 1.0 / hz
    vel = np.gradient(angle_deg, dt)

    # Select the dominant transient window: start slightly before peak |velocity|
    # and run through the subsequent settling tail.
    i_peak_vel = int(np.argmax(np.abs(vel)))
    i_start = max(0, i_peak_vel - max(1, int(round(0.03 * hz))))
    # Ensure at least 8 samples remain after i_start
    if n - i_start < 8:
        i_start = max(0, n - 10)
    i_end = n - 1

    # Trim window to at most 0.75 s (45 ticks @ 60 Hz) after transient onset so
    # periodic loops don't fit two full cycles as a single step response.
    max_len = max(10, int(round(0.75 * hz)))
    if i_end - i_start > max_len:
        i_end = i_start + max_len

    seg_t = t_sec[i_start : i_end + 1] - t_sec[i_start]
    seg_a = angle_deg[i_start : i_end + 1]
    seg_span = float(np.max(seg_a) - np.min(seg_a))
    if seg_span < 3.0 or len(seg_a) < 8:
        return None

    # Estimate steady-state value from the last ~20% of the window
    tail_k = max(2, len(seg_a) // 5)
    theta_inf_init = float(np.mean(seg_a[-tail_k:]))
    theta_0 = float(seg_a[0])
    vel_0_init = float(vel[i_start])

    # Step direction and measured overshoot past steady state
    step_sign = 1.0 if (theta_inf_init - theta_0) >= 0 else -1.0
    if abs(theta_inf_init - theta_0) < 0.15 * seg_span:
        # Impulse / return-to-baseline transient (e.g., landing whip or hit flinch):
        # Measure excursion from initial/final baseline.
        baseline = 0.5 * (theta_0 + theta_inf_init)
        dev = seg_a - baseline
        i_ext = int(np.argmax(np.abs(dev)))
        peak_val = float(dev[i_ext])
        step_sign = 1.0 if peak_val >= 0 else -1.0
        overshoot_deg = float(abs(peak_val))
        overshoot_pct = 100.0 * overshoot_deg / max(seg_span, 1e-3)
        # Fit ringdown starting from peak deflection if enough tail remains
        if len(seg_a) - i_ext >= 6:
            seg_t = seg_t[i_ext:] - seg_t[i_ext]
            seg_a = seg_a[i_ext:]
            i_start = i_start + i_ext
            theta_0 = float(seg_a[0])
            vel_0_init = 0.0
            theta_inf_init = float(np.mean(seg_a[-max(2, len(seg_a) // 4):]))
    else:
        past = (seg_a - theta_inf_init) * step_sign
        overshoot_deg = float(max(0.0, np.max(past)))
        overshoot_pct = 100.0 * overshoot_deg / max(abs(theta_inf_init - theta_0), 1e-3)

    # Attempt logarithmic decrement initial guess from local extrema
    method = "ode_lsq"
    zeta_init = 0.65
    wn_init = 18.0
    centered = seg_a - theta_inf_init
    peaks_pos, _ = signal.find_peaks(centered, prominence=max(0.5, 0.05 * seg_span))
    peaks_neg, _ = signal.find_peaks(-centered, prominence=max(0.5, 0.05 * seg_span))
    extrema = sorted([(int(p), centered[p]) for p in peaks_pos] + [(int(p), centered[p]) for p in peaks_neg])
    if len(extrema) >= 2:
        (p1, a1), (p2, a2) = extrema[0], extrema[1]
        if a1 * a2 < 0 and abs(a2) > 1e-3 and abs(a1) > abs(a2):
            # Half-cycle logarithmic decrement: delta_half = ln(|a1/a2|), full delta = 2*delta_half
            delta = 2.0 * math.log(abs(a1) / abs(a2))
            zeta_ld = delta / math.sqrt(4.0 * math.pi * math.pi + delta * delta)
            half_period = max(dt, float(seg_t[p2] - seg_t[p1]))
            wd_ld = math.pi / half_period
            wn_ld = wd_ld / max(0.15, math.sqrt(max(1e-4, 1.0 - zeta_ld * zeta_ld)))
            if 0.08 <= zeta_ld <= 1.5 and 3.0 <= wn_ld <= 60.0:
                zeta_init = zeta_ld
                wn_init = wn_ld
                method = "log_dec+ode_lsq"

    # Bounded nonlinear least squares fit on [theta_inf, wn, zeta, vel_0]
    def residuals(params: np.ndarray) -> np.ndarray:
        th_inf, wn, z, v0 = params
        pred = second_order_response(seg_t, th_inf, theta_0, v0, wn, z)
        return pred - seg_a

    lo_inf = float(np.min(seg_a)) - 0.3 * seg_span
    hi_inf = float(np.max(seg_a)) + 0.3 * seg_span
    p0 = np.array([
        np.clip(theta_inf_init, lo_inf + 1e-3, hi_inf - 1e-3),
        np.clip(wn_init, 4.0, 50.0),
        np.clip(zeta_init, 0.12, 1.8),
        np.clip(vel_0_init, -1500.0, 1500.0),
    ])
    lb = np.array([lo_inf, 3.0, 0.08, -2000.0])
    ub = np.array([hi_inf, 65.0, 2.5, 2000.0])

    try:
        res = optimize.least_squares(residuals, p0, bounds=(lb, ub), max_nfev=400)
        th_inf, wn_fit, z_fit, v0_fit = [float(x) for x in res.x]
        pred = second_order_response(seg_t, th_inf, theta_0, v0_fit, wn_fit, z_fit)
        rmse = float(np.sqrt(np.mean((pred - seg_a) ** 2)))
    except Exception:
        return None

    # Compute 5% settle time from the fitted curve (extend up to 2.0 s)
    t_ext = np.linspace(0.0, 2.0, 401)
    y_ext = second_order_response(t_ext, th_inf, theta_0, v0_fit, wn_fit, z_fit)
    err_ext = np.abs(y_ext - th_inf)
    amp = max(float(np.max(err_ext)), seg_span, 1.0)
    outside = np.where(err_ext > 0.05 * amp)[0]
    settle_ms = float(t_ext[outside[-1]] * 1000.0) if len(outside) else 0.0

    # Reject bound-saturated fits (means segment was monotonic or multi-phase driven)
    saturated = (
        wn_fit <= 3.5 or wn_fit >= 62.0 or z_fit <= 0.10 or z_fit >= 2.2
    )
    valid = (not saturated) and (rmse < max(6.0, 0.35 * seg_span))
    return SecondOrderFit(
        method=method,
        omega_n_rad_s=round(wn_fit, 3),
        zeta=round(z_fit, 3),
        kp_over_I=round(wn_fit * wn_fit, 1),
        kd_over_I=round(2.0 * z_fit * wn_fit, 2),
        overshoot_deg=round(overshoot_deg, 2),
        overshoot_pct=round(overshoot_pct, 1),
        settle_time_ms=round(settle_ms, 1),
        fit_rmse_deg=round(rmse, 2),
        window_ticks=(int(i_start), int(i_end)),
        valid=valid,
    )


# ---------------------------------------------------------------------------
# Inter-segment phase lag computation
# ---------------------------------------------------------------------------

def compute_phase_lag(
    vel_ref: np.ndarray,
    vel_target: np.ndarray,
    hz: float,
    max_lag_sec: float = 0.25,
) -> Tuple[float, float, float]:
    """Compute lag of `target` relative to `ref` via normalized cross-correlation.

    Positive lag_ms means `target` lags behind `ref` (peaks/moves AFTER ref).
    Negative lag_ms means `target` leads `ref` (peaks/moves BEFORE ref).
    Returns (lag_ms, lag_ticks_60hz, signed_corr_peak).
    """
    a = np.asarray(vel_ref, dtype=float) - np.mean(vel_ref)
    b = np.asarray(vel_target, dtype=float) - np.mean(vel_target)
    na = float(np.linalg.norm(a))
    nb = float(np.linalg.norm(b))
    if na < 1e-4 or nb < 1e-4 or len(a) < 5:
        return 0.0, 0.0, 0.0

    a_n = a / na
    b_n = b / nb
    # Full correlation: corr[k] = sum_n b_n[n + lag] * a_n[n]
    # Note: correlate(b_n, a_n) has peak at positive lag when b_n(t) ~= a_n(t - lag)
    corr = signal.correlate(b_n, a_n, mode="full")
    lags = signal.correlation_lags(len(b_n), len(a_n), mode="full")

    max_lag_samples = min(len(a) // 2, max(1, int(round(max_lag_sec * hz))))
    mask = np.abs(lags) <= max_lag_samples
    sub_corr = corr[mask]
    sub_lags = lags[mask]

    # Pick largest magnitude correlation (allows anti-phase counter-swing too!)
    idx = int(np.argmax(np.abs(sub_corr)))
    best_lag = float(sub_lags[idx])
    best_val = float(sub_corr[idx])

    # Parabolic sub-sample refinement if interior peak
    if 0 < idx < len(sub_corr) - 1:
        y0, y1, y2 = abs(sub_corr[idx - 1]), abs(sub_corr[idx]), abs(sub_corr[idx + 1])
        denom = y0 - 2.0 * y1 + y2
        if abs(denom) > 1e-9:
            delta = 0.5 * (y0 - y2) / denom
            if abs(delta) <= 1.0:
                best_lag += delta

    lag_ms = best_lag * (1000.0 / hz)
    lag_ticks_60 = best_lag * (60.0 / hz)
    return round(lag_ms, 2), round(lag_ticks_60, 2), round(best_val, 3)


def analyze_take(
    traj: TakeTrajectory,
    space: str = "local",
) -> Dict[str, Any]:
    """Compute per-joint kinematics, 2nd-order PD fits, and inter-segment phase lags."""
    angles_map = traj.local_deg if space == "local" else traj.world_deg
    vel_map = traj.vel_local_dps if space == "local" else traj.vel_world_dps
    dt = 1.0 / traj.hz

    joint_results: Dict[str, Dict[str, Any]] = {}
    for j in CANONICAL_JOINTS:
        ang = angles_map[j]
        vel = vel_map[j]
        acc = np.gradient(vel, dt)
        span = float(np.max(ang) - np.min(ang))

        # Dominant frequency via Hann-windowed FFT (for cyclic/sway motions)
        dom_hz = 0.0
        if len(ang) >= 8 and span >= 1.0:
            centered = (ang - np.mean(ang)) * np.hanning(len(ang))
            freqs = np.fft.rfftfreq(len(centered), d=dt)
            spec = np.abs(np.fft.rfft(centered))
            if len(spec) > 1:
                dom_hz = float(freqs[1 + int(np.argmax(spec[1:]))])

        fit = fit_second_order_segment(traj.t_sec, ang, hz=traj.hz)
        # Fallback peak overshoot past final settled angle
        tail_mean = float(np.mean(ang[-max(2, len(ang) // 6):]))
        peak_ov = fit.overshoot_deg if fit else float(np.max(np.abs(ang - tail_mean)))

        jm = JointMetrics(
            joint=j,
            min_deg=round(float(np.min(ang)), 2),
            max_deg=round(float(np.max(ang)), 2),
            span_deg=round(span, 2),
            mean_deg=round(float(np.mean(ang)), 2),
            max_vel_dps=round(float(np.max(np.abs(vel))), 1),
            rms_vel_dps=round(float(np.sqrt(np.mean(vel * vel))), 1),
            max_acc_dps2=round(float(np.max(np.abs(acc))), 1),
            peak_overshoot_deg=round(peak_ov, 2),
            dominant_freq_hz=round(dom_hz, 2),
            second_order=fit,
        )
        joint_results[j] = asdict(jm)

    # Inter-segment phase lags (use world-space bearings for proximal-to-distal
    # chain timing, because world orientation captures physical inertial lag!)
    phase_lags: List[Dict[str, Any]] = []
    for ref_j, tgt_j, pair_name in PHASE_LAG_PAIRS:
        v_ref = traj.vel_world_dps[ref_j]
        v_tgt = traj.vel_world_dps[tgt_j]
        if np.max(np.abs(v_ref)) < 15.0 or np.max(np.abs(v_tgt)) < 15.0:
            continue
        lag_ms, lag_ticks, r_peak = compute_phase_lag(v_ref, v_tgt, traj.hz)
        t_pk_ref = float(traj.t_sec[int(np.argmax(np.abs(v_ref)))])
        t_pk_tgt = float(traj.t_sec[int(np.argmax(np.abs(v_tgt)))])
        pv_lag_ms = round((t_pk_tgt - t_pk_ref) * 1000.0, 2)
        pv_lag_ticks = round((t_pk_tgt - t_pk_ref) * 60.0, 2)
        polarity = "in-phase" if r_peak >= 0 else "counter-phase"
        direction = "lags" if lag_ms > 2.0 else ("leads" if lag_ms < -2.0 else "synchronous with")
        pl = PhaseLagResult(
            pair=pair_name,
            ref_joint=ref_j,
            target_joint=tgt_j,
            xcorr_lag_ms=lag_ms,
            xcorr_lag_ticks=lag_ticks,
            xcorr_peak=r_peak,
            peak_vel_lag_ms=pv_lag_ms,
            peak_vel_lag_ticks=pv_lag_ticks,
            interpretation=f"{tgt_j} {direction} {ref_j} by {abs(lag_ms):.1f} ms ({polarity}, r={r_peak:+.2f})",
        )
        phase_lags.append(asdict(pl))

    return {
        "clip": traj.clip,
        "take_index": traj.take_index,
        "take_id": traj.take_id,
        "source_video": traj.source_video,
        "source_frame_range": list(traj.source_frame_range),
        "pts_range": [round(traj.pts_range[0], 6), round(traj.pts_range[1], 6)],
        "tick_range": list(traj.tick_range),
        "duration_ms": round(float(traj.t_sec[-1] * 1000.0), 1),
        "facing": traj.facing,
        "lead_side": traj.lead_side,
        "space": space,
        "study_max_overshoot_deg": round(float(np.max(np.abs(traj.study_overshoot_deg))), 2),
        "toy_signature": traj.toy_signature,
        "joints": joint_results,
        "phase_lags": phase_lags,
    }


# ---------------------------------------------------------------------------
# Simulated Godot fighter telemetry loader (duck-typed for body_telemetry_probe.gd)
# ---------------------------------------------------------------------------

def _extract_angle_scalar(val: Any, is_rad: bool = False) -> float:
    if isinstance(val, (list, tuple)):
        # Default to planar roll Z (index 2) if 3-vector
        v = float(val[2] if len(val) >= 3 else val[-1])
    else:
        v = float(val)
    return math.degrees(v) if is_rad else v


def load_sim_telemetry(
    sim_path: Path,
    scenario: Optional[str] = None,
    space: str = "local",
    sim_facing: Optional[int] = None,
    mirror_lr: bool = False,
) -> Dict[str, Any]:
    """Load simulated fighter telemetry JSON produced by body_telemetry_probe.gd.

    Accepts flexible schemas:
      - {"hz": 60|120, "facing": 1, "samples": [...]}
      - {"frames": [...]} or {"telemetry": [...]} or {"records": [...]}
      - {"scenarios": {"walk": {...}}} when --scenario is passed
      - Top-level list of sample dicts
    Each sample may store angles under `local_deg`, `world_deg`, `angles_deg`,
    `joints_deg`, `rotations_deg`, `rotations_rad`, or `bodies` (nested dicts
    with `rot_z_deg` / `rot_z_rad` / `local_deg` / `angle_deg`).
    """
    with sim_path.open("r", encoding="utf-8") as f:
        raw = json.load(f)

    if isinstance(raw, dict) and "scenarios" in raw:
        sc_map = raw["scenarios"]
        key = scenario or next(iter(sc_map.keys()))
        raw = sc_map[key]

    if isinstance(raw, list):
        samples = raw
        hz = 60.0
        facing = sim_facing if sim_facing is not None else 1
    elif isinstance(raw, dict):
        hz = float(raw.get("hz", raw.get("physics_hz", raw.get("fps", 60.0))))
        facing = sim_facing if sim_facing is not None else int(raw.get("facing", 1))
        samples = (
            raw.get("samples")
            or raw.get("frames")
            or raw.get("telemetry")
            or raw.get("records")
            or raw.get("keyframes")
            or []
        )
    else:
        raise ValueError(f"Unsupported telemetry JSON format in {sim_path}")

    if len(samples) < 2:
        raise ValueError(f"Telemetry file {sim_path} contains fewer than 2 samples")

    # Build time vector
    t_list: List[float] = []
    for idx, s in enumerate(samples):
        if "t" in s:
            t_list.append(float(s["t"]))
        elif "time_s" in s:
            t_list.append(float(s["time_s"]))
        elif "time_sec" in s:
            t_list.append(float(s["time_sec"]))
        elif "pts_sec" in s:
            t_list.append(float(s["pts_sec"]))
        elif "tick" in s:
            t_list.append(float(s["tick"]) / hz)
        elif "frame_60hz" in s:
            t_list.append(float(s["frame_60hz"]) / 60.0)
        else:
            t_list.append(idx / hz)
    t_arr = np.array(t_list, dtype=float)
    t_arr -= t_arr[0]

    # Collect raw world/local angles per joint
    world_cols: Dict[str, List[float]] = {}
    local_cols: Dict[str, List[float]] = {}
    root_pos: List[List[float]] = []

    for s in samples:
        # Root position
        rp = s.get("pelvis_pos") or s.get("root_pos_m") or s.get("root_pos")
        if rp is not None and len(rp) >= 2:
            root_pos.append([float(rp[0]), float(rp[1]), float(rp[2] if len(rp) > 2 else 0.0)])

        # Check explicit local/world dictionaries first
        loc_src = s.get("local_deg") or s.get("hinges_deg")
        wld_src = (
            s.get("world_deg")
            or s.get("angles_deg")
            or s.get("joints_deg")
            or s.get("rotations_deg")
        )
        rad_src = s.get("rotations_rad") or s.get("world_rad")
        bodies_src = s.get("bodies") or s.get("parts")

        if isinstance(loc_src, dict):
            for k, v in loc_src.items():
                cj = GODOT_TO_CANONICAL.get(k)
                if cj:
                    local_cols.setdefault(cj, []).append(_extract_angle_scalar(v, False))

        if isinstance(wld_src, dict):
            for k, v in wld_src.items():
                cj = GODOT_TO_CANONICAL.get(k)
                if cj:
                    world_cols.setdefault(cj, []).append(_extract_angle_scalar(v, False))
        elif isinstance(rad_src, dict):
            for k, v in rad_src.items():
                cj = GODOT_TO_CANONICAL.get(k)
                if cj:
                    world_cols.setdefault(cj, []).append(_extract_angle_scalar(v, True))
        elif isinstance(bodies_src, dict):
            for k, binfo in bodies_src.items():
                cj = GODOT_TO_CANONICAL.get(k)
                if not cj or not isinstance(binfo, dict):
                    continue
                if "world_deg" in binfo or "rot_z_deg" in binfo or "angle_deg" in binfo:
                    val = binfo.get("world_deg", binfo.get("rot_z_deg", binfo.get("angle_deg")))
                    world_cols.setdefault(cj, []).append(_extract_angle_scalar(val, False))
                elif "rot_z_rad" in binfo or "angle_rad" in binfo:
                    val = binfo.get("rot_z_rad", binfo.get("angle_rad"))
                    world_cols.setdefault(cj, []).append(_extract_angle_scalar(val, True))
                if "local_deg" in binfo:
                    local_cols.setdefault(cj, []).append(_extract_angle_scalar(binfo["local_deg"], False))

    # Convert to numpy arrays & derive local from world if local not explicitly provided
    world_np = {k: unwrap_deg(np.array(v, dtype=float)) for k, v in world_cols.items() if len(v) == len(t_arr)}
    local_np = {k: unwrap_deg(np.array(v, dtype=float)) for k, v in local_cols.items() if len(v) == len(t_arr)}

    if world_np and not local_np:
        for j, arr in world_np.items():
            p = DEFAULT_PARENT.get(j)
            if p and p in world_np:
                local_np[j] = unwrap_deg(wrap_deg(arr - world_np[p]))
            else:
                local_np[j] = arr.copy()
    elif local_np and not world_np:
        # Reconstruct world top-down
        if "spine" in local_np:
            world_np["spine"] = local_np["spine"].copy()
        for j in CANONICAL_JOINTS:
            if j in world_np or j not in local_np:
                continue
            p = DEFAULT_PARENT.get(j)
            if p and p in world_np:
                world_np[j] = world_np[p] + local_np[j]
            else:
                world_np[j] = local_np[j].copy()

    # Optional L/R mirroring (e.g. comparing left-facing capture with right-facing sim)
    if mirror_lr:
        for dct in (world_np, local_np):
            for base in ("shoulder", "elbow", "wrist", "hip", "knee", "ankle"):
                l_k, r_k = f"{base}_L", f"{base}_R"
                if l_k in dct and r_k in dct:
                    dct[l_k], dct[r_k] = -dct[r_k].copy(), -dct[l_k].copy()
            for center in ("pelvis", "spine", "head"):
                if center in dct:
                    dct[center] = -dct[center]

    chosen = local_np if space == "local" else world_np
    return {
        "t_sec": t_arr,
        "hz": hz,
        "facing": facing,
        "angles_deg": chosen,
        "local_deg": local_np,
        "world_deg": world_np,
        "root_pos_m": np.array(root_pos, dtype=float) if len(root_pos) == len(t_arr) else None,
    }


# ---------------------------------------------------------------------------
# Reference vs simulation comparison & overlay plotting
# ---------------------------------------------------------------------------

def compare_trajectories(
    ref: TakeTrajectory,
    sim: Dict[str, Any],
    joints: Sequence[str],
    space: str = "local",
    auto_align: bool = False,
) -> Tuple[List[OverlayComparison], Dict[str, np.ndarray], float]:
    """Compare simulated joint trajectories against a console reference take.

    Returns (list of OverlayComparison, resampled sim curves on ref.t_sec, time_shift_ms).
    """
    ref_map = ref.local_deg if space == "local" else ref.world_deg
    sim_map = sim["local_deg"] if space == "local" else sim["world_deg"]
    sim_t = sim["t_sec"]

    # Optional coarse time alignment on spine (or first shared moving joint)
    shift_sec = 0.0
    if auto_align:
        anchor = "spine" if ("spine" in sim_map and np.ptp(ref_map["spine"]) > 5.0) else None
        if anchor is None:
            for j in joints:
                if j in sim_map and np.ptp(ref_map[j]) > 5.0:
                    anchor = j
                    break
        if anchor is not None:
            sim_resamp = np.interp(ref.t_sec, sim_t, sim_map[anchor])
            dt = 1.0 / ref.hz
            lag_ms, _, _ = compute_phase_lag(
                np.gradient(ref_map[anchor], dt), np.gradient(sim_resamp, dt), ref.hz
            )
            shift_sec = lag_ms / 1000.0

    comparisons: List[OverlayComparison] = []
    sim_aligned: Dict[str, np.ndarray] = {}
    dt = 1.0 / ref.hz

    for j in joints:
        if j not in sim_map or j not in ref_map:
            continue
        r_ang = ref_map[j]
        s_ang = np.interp(ref.t_sec + shift_sec, sim_t, sim_map[j], left=sim_map[j][0], right=sim_map[j][-1])
        sim_aligned[j] = s_ang

        # Shortest-arc error
        err = wrap_deg(s_ang - r_ang)
        rmse = float(np.sqrt(np.mean(err * err)))
        max_err = float(np.max(np.abs(err)))

        r_vel = np.gradient(r_ang, dt)
        s_vel = np.gradient(s_ang, dt)
        lag_ms, lag_ticks, _ = compute_phase_lag(r_vel, s_vel, ref.hz)

        r_fit = fit_second_order_segment(ref.t_sec, r_ang, hz=ref.hz)
        s_fit = fit_second_order_segment(ref.t_sec, s_ang, hz=ref.hz)

        r_tail = float(np.mean(r_ang[-max(2, len(r_ang) // 6):]))
        s_tail = float(np.mean(s_ang[-max(2, len(s_ang) // 6):]))
        r_ov = r_fit.overshoot_deg if r_fit else float(np.max(np.abs(r_ang - r_tail)))
        s_ov = s_fit.overshoot_deg if s_fit else float(np.max(np.abs(s_ang - s_tail)))

        r_z = r_fit.zeta if (r_fit and r_fit.valid) else None
        s_z = s_fit.zeta if (s_fit and s_fit.valid) else None
        dz = round(s_z - r_z, 3) if (r_z is not None and s_z is not None) else None

        r_wn = r_fit.omega_n_rad_s if (r_fit and r_fit.valid) else None
        s_wn = s_fit.omega_n_rad_s if (s_fit and s_fit.valid) else None
        dwn = round(s_wn - r_wn, 2) if (r_wn is not None and s_wn is not None) else None

        comparisons.append(
            OverlayComparison(
                joint=j,
                rmse_deg=round(rmse, 2),
                max_abs_err_deg=round(max_err, 2),
                phase_lag_delta_ms=round(lag_ms, 2),
                phase_lag_delta_ticks=round(lag_ticks, 2),
                ref_overshoot_deg=round(r_ov, 2),
                sim_overshoot_deg=round(s_ov, 2),
                overshoot_delta_deg=round(s_ov - r_ov, 2),
                ref_zeta=r_z,
                sim_zeta=s_z,
                zeta_delta=dz,
                ref_omega_n=r_wn,
                sim_omega_n=s_wn,
                omega_n_delta=dwn,
                within_12deg_tol=(rmse <= 12.0),
            )
        )

    return comparisons, sim_aligned, round(shift_sec * 1000.0, 2)


def plot_reference_take(
    traj: TakeTrajectory,
    analysis: Dict[str, Any],
    out_path: Path,
    joints: Optional[Sequence[str]] = None,
    space: str = "local",
) -> None:
    """Render a clean multi-panel PNG of console reference joint trajectories + 2nd-order fits."""
    angles_map = traj.local_deg if space == "local" else traj.world_deg
    if joints is None:
        # Pick up to 8 most active joints
        ranked = sorted(
            CANONICAL_JOINTS,
            key=lambda j: analysis["joints"][j]["span_deg"],
            reverse=True,
        )
        joints = [j for j in ranked if analysis["joints"][j]["span_deg"] > 1.0][:8]
        if not joints:
            joints = ["spine", "head", "shoulder_L", "elbow_L", "hip_L", "knee_L"]

    n = len(joints)
    cols = 2
    rows = (n + cols - 1) // cols
    fig, axes = plt.subplots(rows, cols, figsize=(13, 3.1 * rows), sharex=True)
    axes_flat = np.atleast_1d(axes).ravel()

    phase_colors = {
        "anticipation": "#f7e6c4",
        "startup": "#dce8f7",
        "active": "#fbd4d4",
        "overshoot": "#f9e3b4",
        "recovery": "#d9f0dc",
        "loop": "#eceff4",
    }

    t_ms = traj.t_sec * 1000.0
    t0_tick = traj.tick_range[0]

    for idx, j in enumerate(joints):
        ax = axes_flat[idx]
        for pname, ps, pe in traj.phases:
            ax.axvspan(
                (ps - t0_tick) * 1000.0 / 60.0,
                (pe - t0_tick) * 1000.0 / 60.0,
                color=phase_colors.get(pname, "#f2f2f2"),
                alpha=0.55,
                lw=0,
            )

        y = angles_map[j]
        ax.plot(t_ms, y, color="#1f4e79", lw=2.1, label="console ref")

        jm = analysis["joints"][j]
        so = jm.get("second_order")
        if so and so.get("valid"):
            w0, w1 = so["window_ticks"]
            tw = traj.t_sec[w0 : w1 + 1] - traj.t_sec[w0]
            # Re-simulate fitted curve for visual overlay
            # Approximate theta_inf from tail for visualization
            seg_a = y[w0 : w1 + 1]
            tail_inf = float(np.mean(seg_a[-max(2, len(seg_a) // 5):]))
            # Quick 2-param refinement for theta_inf and v0 at fitted wn, zeta
            wn_f, z_f = so["omega_n_rad_s"], so["zeta"]
            th0 = float(seg_a[0])
            res = optimize.least_squares(
                lambda p: second_order_response(tw, p[0], th0, p[1], wn_f, z_f) - seg_a,
                [tail_inf, 0.0],
                max_nfev=80,
            )
            y_fit = second_order_response(tw, float(res.x[0]), th0, float(res.x[1]), wn_f, z_f)
            ax.plot(
                t_ms[w0 : w1 + 1],
                y_fit,
                color="#d95f02",
                lw=1.5,
                ls="--",
                label=f"2nd-order fit (wn={wn_f:.1f}, z={z_f:.2f})",
            )

        note = (
            f"span={jm['span_deg']:.1f}° | max|ω|={jm['max_vel_dps']:.0f}°/s\n"
            f"ov={jm['peak_overshoot_deg']:.1f}°"
        )
        if so and so.get("valid"):
            note += f" | ωn={so['omega_n_rad_s']:.1f} rad/s, ζ={so['zeta']:.2f}, ts={so['settle_time_ms']:.0f}ms"
        ax.text(
            0.02, 0.95, note, transform=ax.transAxes, va="top", ha="left",
            fontsize=8.2, bbox=dict(boxstyle="round,pad=0.25", fc="white", ec="#cccccc", alpha=0.88),
        )
        ax.set_title(f"{j} ({space} deg)", fontsize=10, fontweight="bold")
        ax.set_ylabel("deg")
        ax.grid(True, ls=":", alpha=0.5)
        ax.legend(loc="lower right", fontsize=7.5, framealpha=0.8)

    for idx in range(n, len(axes_flat)):
        axes_flat[idx].axis("off")

    for ax in axes_flat[max(0, n - cols) : n]:
        ax.set_xlabel("Elapsed time (ms)")

    # Phase lag footer (compact 2-line wrap to avoid clipping)
    top_lags = [pl["interpretation"] for pl in analysis["phase_lags"][:4]]
    footer = ""
    if top_lags:
        line1 = "  |  ".join(top_lags[:2])
        line2 = "  |  ".join(top_lags[2:4])
        footer = f"Phase lags: {line1}" + (f"\n{line2}" if line2 else "")
    fig.suptitle(
        f"console Reference: {traj.clip} [{traj.take_id}] — "
        f"{traj.source_video} #{traj.source_frame_range[0]}–{traj.source_frame_range[1]} "
        f"(PTS {traj.pts_range[0]:.2f}–{traj.pts_range[1]:.2f}s)",
        fontsize=10.5,
        fontweight="bold",
    )
    if footer:
        fig.text(0.5, 0.008, footer, ha="center", va="bottom", fontsize=7.8, color="#333333")
    fig.tight_layout(rect=[0, 0.045, 1, 0.95])
    out_path.parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(out_path, dpi=140)
    plt.close(fig)


def plot_overlay(
    ref: TakeTrajectory,
    sim_aligned: Dict[str, np.ndarray],
    comparisons: List[OverlayComparison],
    out_path: Path,
    space: str = "local",
    sim_label: str = "Simulated Fighter",
    time_shift_ms: float = 0.0,
) -> None:
    """Output clean multi-panel PNG overlaying simulated telemetry on console reference curves."""
    if not comparisons:
        raise ValueError("No overlapping joints between reference and simulation telemetry")

    ref_map = ref.local_deg if space == "local" else ref.world_deg
    n = len(comparisons)
    cols = 2 if n > 1 else 1
    rows = (n + cols - 1) // cols
    fig, axes = plt.subplots(rows, cols, figsize=(13.5, 3.2 * rows), sharex=True)
    axes_flat = np.atleast_1d(axes).ravel()

    t_ms = ref.t_sec * 1000.0
    t0_tick = ref.tick_range[0]

    for idx, comp in enumerate(comparisons):
        ax = axes_flat[idx]
        j = comp.joint
        r_ang = ref_map[j]
        s_ang = sim_aligned[j]

        for pname, ps, pe in ref.phases:
            if pname in ("active", "overshoot"):
                col = "#fde0dc" if pname == "active" else "#fff0c2"
                ax.axvspan(
                    (ps - t0_tick) * 1000.0 / 60.0,
                    (pe - t0_tick) * 1000.0 / 60.0,
                    color=col, alpha=0.5, lw=0,
                )

        # ±12 deg study tolerance band
        ax.fill_between(t_ms, r_ang - 12.0, r_ang + 12.0, color="#9ecae1", alpha=0.28, label="console ±12° band")
        ax.plot(t_ms, r_ang, color="#08519c", lw=2.2, label="console Reference")
        ax.plot(t_ms, s_ang, color="#d94801", lw=2.0, ls="--", label=sim_label)

        badge_col = "#2b8a3e" if comp.within_12deg_tol else "#c92a2a"
        status = "PASS" if comp.within_12deg_tol else "FAIL"
        dz_str = f"{comp.zeta_delta:+.2f}" if comp.zeta_delta is not None else "n/a"
        dwn_str = f"{comp.omega_n_delta:+.1f}" if comp.omega_n_delta is not None else "n/a"
        annot = (
            f"[{status}] RMSE={comp.rmse_deg:.2f}° (max {comp.max_abs_err_deg:.1f}°)\n"
            f"Phase Δ={comp.phase_lag_delta_ms:+.1f}ms ({comp.phase_lag_delta_ticks:+.2f}t) | "
            f"Overshoot Δ={comp.overshoot_delta_deg:+.1f}°\n"
            f"ζ Δ={dz_str} | ωn Δ={dwn_str} rad/s"
        )
        ax.text(
            0.02, 0.96, annot, transform=ax.transAxes, va="top", ha="left", fontsize=8.0,
            bbox=dict(boxstyle="round,pad=0.3", fc="white", ec=badge_col, lw=1.3, alpha=0.92),
        )
        ax.set_title(f"{j} ({space} deg)", fontsize=10, fontweight="bold")
        ax.set_ylabel("deg")
        ax.grid(True, ls=":", alpha=0.5)
        ax.legend(loc="lower right", fontsize=7.5, framealpha=0.85)

    for idx in range(n, len(axes_flat)):
        axes_flat[idx].axis("off")
    for ax in axes_flat[max(0, n - cols) : n]:
        ax.set_xlabel("Elapsed time (ms)")

    mean_rmse = float(np.mean([c.rmse_deg for c in comparisons]))
    n_pass = sum(1 for c in comparisons if c.within_12deg_tol)
    fig.suptitle(
        f"Telemetry Overlay: {ref.clip} [{ref.take_id}] vs {sim_label}\n"
        f"(mean RMSE={mean_rmse:.2f}°, {n_pass}/{n} <= 12°, align={time_shift_ms:+.1f}ms)",
        fontsize=10.5,
        fontweight="bold",
    )
    fig.tight_layout(rect=[0, 0.01, 1, 0.93])
    out_path.parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(out_path, dpi=140)
    plt.close(fig)


# ---------------------------------------------------------------------------
# Synthetic PD filter simulator (for self-test & stiff-vs-tuned diagnostics)
# ---------------------------------------------------------------------------

def simulate_pd_tracker(
    t_sec: np.ndarray,
    target_deg: np.ndarray,
    omega_n: float = 34.0,
    zeta: float = 0.80,
    ff_gain: float = 0.58,
) -> np.ndarray:
    """Simulate a 2nd-order angular PD joint tracking `target_deg` (Euler-symplectic at 120 Hz)."""
    t_sim = np.linspace(t_sec[0], t_sec[-1], max(2, int(round((t_sec[-1] - t_sec[0]) * 120.0)) + 1))
    dt = t_sim[1] - t_sim[0]
    tgt = np.interp(t_sim, t_sec, target_deg)
    tgt_vel = np.gradient(tgt, dt)
    kp = omega_n * omega_n
    kd = 2.0 * zeta * omega_n
    q = float(tgt[0])
    dq = 0.0
    out = np.empty_like(t_sim)
    for i in range(len(t_sim)):
        out[i] = q
        acc = kp * (tgt[i] - q) - kd * (dq - ff_gain * tgt_vel[i])
        dq += acc * dt
        q += dq * dt
    return np.interp(t_sec, t_sim, out)


# ---------------------------------------------------------------------------
# CLI commands
# ---------------------------------------------------------------------------

def cmd_analyze(args: argparse.Namespace) -> int:
    root = find_repo_root()
    out_dir = Path(args.out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)

    clips = CORE_CLIPS if args.all else [args.clip]
    all_summaries: List[Dict[str, Any]] = []

    for clip in clips:
        meta = CLIP_META.get(clip, {"takes": [{"id": "take_0"}]})
        take_indices = (
            range(len(meta["takes"])) if args.take is None else [int(args.take)]
        )
        for ti in take_indices:
            traj = load_reference_take(clip, ti, repo_root=root, hz=args.hz)
            summary = analyze_take(traj, space=args.space)
            all_summaries.append(summary)
            if args.plots:
                plot_path = out_dir / f"ref_{clip}_take{ti}_{traj.take_id}.png"
                plot_reference_take(traj, summary, plot_path, space=args.space)

    summary_path = out_dir / "reference_biomechanics_summary.json"
    with summary_path.open("w", encoding="utf-8") as f:
        json.dump(all_summaries, f, indent=2)

    # Print concise terminal table
    print(f"Analyzed {len(all_summaries)} takes across {len(clips)} clips -> {summary_path}")
    print(
        f"{'Clip / Take':38s} {'Source':12s} {'Dur':>6s} "
        f"{'Spine ωn/ζ':>12s} {'Head ωn/ζ':>12s} {'Head-Spine Lag':>16s}"
    )
    print("-" * 104)
    for s in all_summaries:
        sp = s["joints"]["spine"].get("second_order") or {}
        hd = s["joints"]["head"].get("second_order") or {}
        sp_str = f"{sp['omega_n_rad_s']:.1f}/{sp['zeta']:.2f}" if sp.get("valid") else "—"
        hd_str = f"{hd['omega_n_rad_s']:.1f}/{hd['zeta']:.2f}" if hd.get("valid") else "—"
        hs_lag = next((p for p in s["phase_lags"] if p["pair"] == "head_vs_spine"), None)
        lag_str = f"{hs_lag['xcorr_lag_ms']:+.1f}ms ({hs_lag['xcorr_lag_ticks']:+.1f}t)" if hs_lag else "—"
        label = f"{s['clip']}:{s['take_id']}"[:38]
        print(
            f"{label:38s} {s['source_video']:12s} {s['duration_ms']:5.0f}m "
            f"{sp_str:>12s} {hd_str:>12s} {lag_str:>16s}"
        )
    return 0


def cmd_overlay(args: argparse.Namespace) -> int:
    root = find_repo_root()
    traj = load_reference_take(args.clip, args.take, repo_root=root, hz=60.0)
    sim = load_sim_telemetry(
        Path(args.sim),
        scenario=args.scenario,
        space=args.space,
        sim_facing=args.sim_facing,
        mirror_lr=args.mirror_lr,
    )
    joints = args.joints.split(",") if args.joints else [
        j for j in ["spine", "head", "shoulder_L", "elbow_L", "shoulder_R", "elbow_R", "hip_L", "knee_L"]
        if j in (sim["local_deg"] if args.space == "local" else sim["world_deg"])
    ]
    comps, aligned, shift_ms = compare_trajectories(
        traj, sim, joints, space=args.space, auto_align=args.auto_align
    )
    out_png = Path(args.out)
    plot_overlay(
        traj, aligned, comps, out_png,
        space=args.space,
        sim_label=args.label or Path(args.sim).stem,
        time_shift_ms=shift_ms,
    )

    report = {
        "clip": traj.clip,
        "take_index": traj.take_index,
        "take_id": traj.take_id,
        "space": args.space,
        "time_shift_ms": shift_ms,
        "mean_rmse_deg": round(float(np.mean([c.rmse_deg for c in comps])), 2) if comps else None,
        "pass_count": sum(1 for c in comps if c.within_12deg_tol),
        "total_joints": len(comps),
        "joints": [asdict(c) for c in comps],
    }
    report_path = out_png.with_suffix(".json")
    with report_path.open("w", encoding="utf-8") as f:
        json.dump(report, f, indent=2)

    print(f"Overlay PNG -> {out_png}")
    print(f"Overlay JSON -> {report_path}")
    for c in comps:
        print(
            f"  {c.joint:12s}: RMSE={c.rmse_deg:5.2f}°  max={c.max_abs_err_deg:5.1f}°  "
            f"lagΔ={c.phase_lag_delta_ms:+5.1f}ms  ovΔ={c.overshoot_delta_deg:+5.1f}°  "
            f"ζΔ={str(c.zeta_delta):>6s}  {'PASS' if c.within_12deg_tol else 'FAIL'}"
        )
    return 0


def cmd_verify(args: argparse.Namespace) -> int:
    """Self-test both reference analysis and simulation telemetry overlay on console data."""
    root = find_repo_root()
    out_dir = Path(args.out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)

    # 1. Analyze representative takes across all body regions
    sample_takes = [
        ("bodypart_head_spine_arms", 0),
        ("bodypart_head_spine_arms", 1),
        ("bodypart_hips_legs_feet", 0),
        ("bodypart_hips_legs_feet", 1),
        ("punch_light", 0),
        ("hit_reactions", 0),
        ("knockdown_flop", 0),
        ("pot_crate_carry", 0),
    ]
    summaries = []
    for clip, ti in sample_takes:
        traj = load_reference_take(clip, ti, repo_root=root, hz=60.0)
        summary = analyze_take(traj, space="local")
        summaries.append(summary)
        plot_reference_take(traj, summary, out_dir / f"ref_{clip}_t{ti}.png", space="local")

    # 2. Generate a synthetic Godot-format telemetry JSON representing the current
    # stiff controller (wn=33.9 rad/s, zeta=0.74, ff=0.58) vs a soft-neck test on
    # bodypart_head_spine_arms take 1 (landing head whip) and run the real overlay loader!
    ref_traj = load_reference_take("bodypart_head_spine_arms", 1, repo_root=root, hz=60.0)
    synth_samples = []
    # Current active_ragdoll_fighter.gd uses sqrt(1150) = 33.91 rad/s!
    sim_local = {}
    for j in ["spine", "head", "shoulder_L", "elbow_L", "shoulder_R", "elbow_R", "hip_L", "knee_L"]:
        # Simulate current stiff active_ragdoll_fighter.gd PD + over-damped neck
        wn = 33.9 if j != "head" else 33.9
        zeta = 0.74 if j != "head" else 0.46
        sim_local[j] = simulate_pd_tracker(ref_traj.t_sec, ref_traj.local_deg[j], omega_n=wn, zeta=zeta, ff_gain=0.58)

    # Convert to Godot world body dict format to exercise the Godot telemetry parser
    for i, t in enumerate(ref_traj.t_sec):
        sp = float(sim_local["spine"][i])
        hd = sp + float(sim_local["head"][i])
        sh_l = sp + float(sim_local["shoulder_L"][i])
        el_l = sh_l + float(sim_local["elbow_L"][i])
        sh_r = sp + float(sim_local["shoulder_R"][i])
        el_r = sh_r + float(sim_local["elbow_R"][i])
        hi_l = float(sim_local["hip_L"][i])
        kn_l = hi_l + float(sim_local["knee_L"][i])
        synth_samples.append({
            "tick": i,
            "time_s": round(float(t), 5),
            "pelvis_pos": [round(float(v), 4) for v in ref_traj.root_pos_m[i]],
            "world_deg": {
                "Torso": round(sp, 3),
                "Head": round(hd, 3),
                "UpperArmL": round(sh_l, 3),
                "LowerArmL": round(el_l, 3),
                "UpperArmR": round(sh_r, 3),
                "LowerArmR": round(el_r, 3),
                "ThighL": round(hi_l, 3),
                "ShinL": round(kn_l, 3),
            },
        })

    synth_json = out_dir / "synthetic_godot_telemetry.json"
    with synth_json.open("w", encoding="utf-8") as f:
        json.dump({"move_id": "bodypart_head_spine_arms", "hz": 60, "facing": 1, "samples": synth_samples}, f, indent=2)

    sim_loaded = load_sim_telemetry(synth_json, space="local")
    test_joints = ["spine", "head", "shoulder_L", "elbow_L", "hip_L", "knee_L"]
    comps, aligned, shift_ms = compare_trajectories(ref_traj, sim_loaded, test_joints, space="local")
    overlay_png = out_dir / "overlay_verify_head_spine_arms_t1.png"
    plot_overlay(
        ref_traj, aligned, comps, overlay_png,
        space="local", sim_label="Synthetic Stiff PD (ωn=33.9)", time_shift_ms=shift_ms,
    )

    with (out_dir / "verify_summary.json").open("w", encoding="utf-8") as f:
        json.dump({"reference_takes": summaries, "overlay_test": [asdict(c) for c in comps]}, f, indent=2)

    print(f"Verification complete! Generated {len(summaries)} reference plots + overlay -> {out_dir}")
    for c in comps:
        print(
            f"  [overlay] {c.joint:10s}: RMSE={c.rmse_deg:5.2f}°  lagΔ={c.phase_lag_delta_ms:+5.1f}ms  "
            f"ovΔ={c.overshoot_delta_deg:+5.1f}°  ζΔ={str(c.zeta_delta):>6s}"
        )
    return 0


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(description="console dojo biomechanical analyzer & Godot telemetry overlay tool")
    sub = p.add_subparsers(dest="cmd", required=True)

    pa = sub.add_parser("analyze", help="Analyze console reference keyposes.json curves")
    pa.add_argument("--clip", type=str, help="Motion clip ID under research/motion/")
    pa.add_argument("--all", action="store_true", help="Analyze all 21 core motion clips")
    pa.add_argument("--take", type=int, default=None, help="Specific take index (default: all takes in clip)")
    pa.add_argument("--space", choices=["local", "world"], default="local", help="Joint angle space")
    pa.add_argument("--hz", type=float, default=60.0, help="Resampling rate (Hz)")
    pa.add_argument("--plots", action="store_true", help="Save multi-panel reference trajectory PNGs")
    pa.add_argument("--out-dir", type=str, default=str(Path(tempfile.gettempdir()) / "body_research_check"), help="Output directory")
    pa.set_defaults(func=cmd_analyze)

    po = sub.add_parser("overlay", help="Overlay simulated Godot telemetry JSON onto console reference")
    po.add_argument("--clip", type=str, required=True, help="console reference clip ID")
    po.add_argument("--take", type=int, default=0, help="Take index in reference clip")
    po.add_argument("--sim", type=str, required=True, help="Path to simulated telemetry JSON")
    po.add_argument("--scenario", type=str, default=None, help="Scenario key if JSON holds multiple scenarios")
    po.add_argument("--space", choices=["local", "world"], default="local", help="Compare in local or world deg")
    po.add_argument("--joints", type=str, default=None, help="Comma-separated canonical joints to plot")
    po.add_argument("--sim-facing", type=int, default=None, help="Override sim facing (+1/-1)")
    po.add_argument("--mirror-lr", action="store_true", help="Mirror L/R and sign of sim curves")
    po.add_argument("--auto-align", action="store_true", help="Cross-correlate time offset automatically")
    po.add_argument("--label", type=str, default=None, help="Legend label for simulated curve")
    po.add_argument("--out", type=str, required=True, help="Output PNG path")
    po.set_defaults(func=cmd_overlay)

    pv = sub.add_parser("verify", help="Run end-to-end self-test on console data + synthetic telemetry overlay")
    pv.add_argument("--out-dir", type=str, default=str(Path(tempfile.gettempdir()) / "body_research_check"), help="Output directory")
    pv.set_defaults(func=cmd_verify)

    return p


def main(argv: Optional[Sequence[str]] = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    if args.cmd == "analyze" and not args.all and not args.clip:
        parser.error("analyze requires either --all or --clip <move_id>")
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main())
