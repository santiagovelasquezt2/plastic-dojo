#!/usr/bin/env python3
"""Render full-body physics QA SBS reels + 4x4 contact sheets.

Wraps game/tools/make_sbs_videos.py so baseline and Wave 2 physics branches
render identical side-by-side (Original console vs Our Rebuild) videos and 4x4
contact sheets into <out>/<case>/{sbs.mp4,sheet_4x4.png,meta.json}.

Example (always wrap OpenGL/Xvfb renders with with_render_slot.sh):
  /workspace/plastic-dojo-rebuild/with_render_slot.sh \
      python3 game/tools/render_body_qa.py \
      --out /workspace/plastic-dojo-rebuild/compare/body_qa/baseline
"""

import argparse
import json
from pathlib import Path
import subprocess
import sys
import tempfile
from types import SimpleNamespace

TOOLS_DIR = Path(__file__).resolve().parent
ROOT = TOOLS_DIR.parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import make_sbs_videos as sbs  # noqa: E402


def _shot(reel: str, name: str) -> sbs.Shot:
    for shot in sbs.REELS[reel]:
        if shot.name == name:
            return shot
    raise KeyError(f"Shot {name!r} not found in reel {reel!r}")


CASES = {
    "02_combo_string": list(sbs.REELS["02_combo_string"]),
    "03_knockdown_getup": list(sbs.REELS["03_knockdown_getup"]),
    "08_chi_moves": list(sbs.REELS["08_chi_moves"]),
    "09_grab_throw_taunt": list(sbs.REELS["09_grab_throw_taunt"]),
    # Optional extra suites for deeper Wave 2 inspection:
    "10_weapons_carry": list(sbs.REELS["10_weapons_carry"]),
    "12_fighter_throw_bounce": list(sbs.REELS["12_fighter_throw_bounce"]),
    "13_heavy_strikes_block": list(sbs.REELS["13_heavy_strikes_block"]),
    "14_getup_prone_combo": list(sbs.REELS["14_getup_prone_combo"]),
    "grab_throw_carry": [
        _shot("09_grab_throw_taunt", "grab_hold"),
        _shot("09_grab_throw_taunt", "wall_slam"),
        _shot("10_weapons_carry", "pot_carry"),
        _shot("10_weapons_carry", "crate_carry"),
    ],
    "pot_crate_carry": [
        _shot("10_weapons_carry", "pot_carry"),
        _shot("10_weapons_carry", "crate_carry"),
    ],
}

DEFAULT_CASES = [
    "02_combo_string",
    "03_knockdown_getup",
    "08_chi_moves",
    "09_grab_throw_taunt",
]


def _git_info() -> dict:
    def _cmd(*args: str) -> str:
        try:
            return subprocess.check_output(
                ["git", *args], cwd=ROOT, text=True, stderr=subprocess.DEVNULL
            ).strip()
        except Exception:
            return ""

    return {
        "commit": _cmd("rev-parse", "--short", "HEAD"),
        "branch": _cmd("rev-parse", "--abbrev-ref", "HEAD"),
        "worktree": str(ROOT),
    }


def make_sheet_4x4(video_path: Path, sheet_path: Path, total_frames: int) -> None:
    """Sample 16 evenly-spaced frames from video_path into a 2560x720 4x4 PNG."""
    if total_frames <= 0:
        raise ValueError(f"Invalid total_frames={total_frames}")
    if total_frames >= 16:
        indices = sorted({round(k * (total_frames - 1) / 15) for k in range(16)})
        # Ensure strictly 16 indices if rounding collapsed any.
        cur = 0
        while len(indices) < 16 and cur < total_frames:
            if cur not in indices:
                indices.append(cur)
            cur += 1
        indices = sorted(indices)[:16]
        select_expr = "+".join(f"eq(n\\,{idx})" for idx in indices)
        vf = f"select='{select_expr}',scale=640:180:flags=lanczos,tile=4x4"
        cmd = [
            "ffmpeg", "-nostdin", "-v", "error", "-xerror", "-y",
            "-i", str(video_path),
            "-vf", vf,
            "-fps_mode", "passthrough",
            "-frames:v", "1", "-update", "1",
            str(sheet_path),
        ]
    else:
        vf = f"fps={16 * sbs.FPS}/{total_frames},scale=640:180:flags=lanczos,tile=4x4"
        cmd = [
            "ffmpeg", "-nostdin", "-v", "error", "-xerror", "-y",
            "-i", str(video_path),
            "-vf", vf,
            "-frames:v", "1", "-update", "1",
            str(sheet_path),
        ]
    with tempfile.TemporaryDirectory(dir=sheet_path.parent) as scratch:
        tmp = Path(scratch) / sheet_path.name
        cmd[-1] = str(tmp)
        subprocess.run(cmd, check=True)
        if not tmp.is_file() or tmp.stat().st_size == 0:
            raise RuntimeError(f"Failed to render contact sheet: {sheet_path}")
        tmp.replace(sheet_path)
    # Verify non-black PNG via Pillow when available.
    try:
        from PIL import Image

        with Image.open(sheet_path) as im:
            if im.size != (2560, 720):
                raise RuntimeError(f"Unexpected sheet size {im.size} for {sheet_path}")
            if im.convert("RGB").getbbox() is None:
                raise RuntimeError(f"All-black contact sheet: {sheet_path}")
    except ImportError:
        pass
    print(f"{sheet_path.name}  2560x720  {sheet_path.stat().st_size:,} bytes  OK", flush=True)


def render_case(case_name: str, out_root: Path, args: argparse.Namespace) -> dict:
    shots = CASES[case_name]
    case_dir = out_root / case_name
    case_dir.mkdir(parents=True, exist_ok=True)
    sbs_path = case_dir / "sbs.mp4"
    sheet_path = case_dir / "sheet_4x4.png"
    meta_path = case_dir / "meta.json"

    sbs_args = SimpleNamespace(
        references=args.references,
        display=args.display,
        capture_fps=args.capture_fps,
        reuse=False,
    )
    with tempfile.TemporaryDirectory(prefix=f"body-qa-{case_name}-") as temp:
        work = Path(temp).resolve()
        sbs.build(sbs_path, shots, work, sbs_args)
    total_frames = sum(shot.frames for shot in shots)
    make_sheet_4x4(sbs_path, sheet_path, total_frames)

    meta = {
        "case": case_name,
        "git": _git_info(),
        "fps": sbs.FPS,
        "capture_fps": args.capture_fps,
        "total_frames": total_frames,
        "duration_s": round(total_frames / sbs.FPS, 3),
        "shots": [
            {
                "name": shot.name,
                "title": shot.title,
                "source": shot.source,
                "start_s": shot.start,
                "frames": shot.frames,
                "warmup": shot.warmup,
                "events": list(shot.events),
            }
            for shot in shots
        ],
        "sbs_mp4": str(sbs_path.resolve()),
        "sheet_png": str(sheet_path.resolve()),
    }
    meta_path.write_text(json.dumps(meta, indent=2) + "\n")
    return meta


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--out",
        type=Path,
        default=Path("/workspace/plastic-dojo-rebuild/compare/body_qa/baseline"),
        help="Output directory receiving <case>/{sbs.mp4,sheet_4x4.png,meta.json}",
    )
    parser.add_argument(
        "--case",
        action="append",
        choices=sorted(CASES),
        help="Case to render (repeatable; defaults to the 4 core body QA cases)",
    )
    parser.add_argument(
        "--references",
        type=Path,
        default=sbs.DEFAULT_REF,
        help="Directory of console reference MP4s",
    )
    parser.add_argument(
        "--display",
        choices=["xvfb", "current", "offscreen"],
        default="xvfb",
    )
    parser.add_argument(
        "--capture-fps",
        type=int,
        choices=[30, 60],
        default=60,
    )
    args = parser.parse_args()
    cases = args.case or DEFAULT_CASES
    args.out.mkdir(parents=True, exist_ok=True)
    summary = []
    for case_name in cases:
        print(f"=== Rendering body QA case: {case_name} ===", flush=True)
        summary.append(render_case(case_name, args.out, args))
    print(f"[BODY_QA] Rendered {len(summary)} case(s) into {args.out}", flush=True)


if __name__ == "__main__":
    main()
