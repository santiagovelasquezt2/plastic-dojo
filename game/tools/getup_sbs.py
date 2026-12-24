#!/usr/bin/env python3
"""Reference-vs-ours get-up side-by-side: supine (T 62.51), prone (S 154.13) and contact sheets."""
import argparse
import sys
from pathlib import Path
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parent))
import make_sbs_videos as M

REEL = {
    "getup_supine_prone": [
        M.Shot("recovery_c3", "Knockdown and supine get-up", M.TUTORIAL, 62.51, 120,
               ("down", "rise", "down", "rise")),
        M.Shot("getup_prone", "Face-down recovery", "sD5j8GSyq4k", 154.133333, 25,
               ("down", "rise", "getup_prone", "standing"), warmup=20),
    ],
}

if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("--output", type=Path, required=True)
    p.add_argument("--work", type=Path)
    p.add_argument("--display", default="xvfb")
    p.add_argument("--capture-fps", type=int, default=60)
    p.add_argument("--references", type=Path, default=M.DEFAULT_REF)
    p.add_argument("--reuse", action="store_true")
    a = p.parse_args()
    a.output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="getup-sbs-") as t:
        work = (a.work or Path(t)).resolve()
        work.mkdir(parents=True, exist_ok=True)
        for name, shots in REEL.items():
            M.build(a.output / (name + ".mp4"), shots, work, a)
