#!/usr/bin/env python3
"""Pair our standing jump with console qDTqTf1FLE8 2685-2767, reference LEFT, ours RIGHT.

Writes sbs.mp4 (half speed) and sheet.jpg. Wrap in with_render_slot.sh.
"""
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SRC = "/workspace/plastic-dojo-rebuild-ref/videos_motion_v2/qDTqTf1FLE8.mp4"
FIRST, WARMUP, COUNT = 2685, 24, 83
TICKS = [0, 6, 14, 23, 35, 46, 59, 68, 69, 74]
FONT = "fontfile=/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf:fontcolor=white:box=1:boxcolor=black@0.7"

out = Path(sys.argv[1])
out.mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory(prefix="jump-air-") as tmp:
    movie = Path(tmp) / "ours.avi"
    log = subprocess.run(
        ["xvfb-run", "-a", "./play.sh", "--rendering-driver", "opengl3", "--rendering-method", "gl_compatibility",
         "--audio-driver", "Dummy", "--resolution", "640x360", "--fixed-fps", "60", "--write-movie", str(movie),
         "--quit-after", str(WARMUP + COUNT + 4), "--script", "res://tools/record_jump_air.gd", "--", "jump"],
        cwd=ROOT, capture_output=True, text=True, timeout=300)
    text = log.stdout + log.stderr
    (out / "ours.log").write_text("\n".join(l for l in text.splitlines() if "[JUMP]" in l or "ERROR" in l) + "\n")
    if "SCRIPT ERROR" in text or not movie.exists():
        sys.exit(text[-3000:])
    same = f"trim=end_frame={COUNT},setpts=PTS-STARTPTS,scale=640:360,setsar=1,format=yuv420p"
    graph = (f"[0:v]{same},drawtext={FONT}:text='REFERENCE console':x=170:y=60[l];"
             f"[1:v]{same},drawtext={FONT}:text='OURS':x=170:y=60[r];"
             f"[l][r]hstack,drawtext={FONT}:text='tick %{{n}}':x=600:y=335,split[a][b];"
             f"[a]setpts=2*PTS[v];[b]select='{'+'.join(f'eq(n,{t})' for t in TICKS)}',"
             "crop=960:300:160:50,tile=2x5[s]")
    subprocess.run(
        ["ffmpeg", "-nostdin", "-v", "error", "-y", "-ss", f"{(FIRST - .5) / 60:.5f}", "-i", SRC,
         "-ss", f"{(WARMUP - .5) / 60:.5f}", "-i", str(movie), "-filter_complex", graph,
         "-map", "[v]", "-c:v", "libx264", "-crf", "23", "-r", "30", "-movflags", "+faststart", str(out / "sbs.mp4"),
         "-map", "[s]", "-frames:v", "1", "-q:v", "4", str(out / "sheet.jpg")], check=True, timeout=120)
# Camera-corrected reference belt heights, research/motion/jump_arc/study.md.
REFERENCE = {7: .95, 10: 1.75, 14: 2.70, 18: 3.43, 23: 3.82, 28: 4.08, 32: 4.20, 35: 4.25, 41: 4.11, 46: 3.66,
          52: 3.13, 59: 2.26, 65: 1.30, 68: .78, 69: .59, 70: .45, 74: .30, 77: .41, 80: .52, 82: .64}
ours = {}
for line in (out / "ours.log").read_text().splitlines():
    if line.startswith("[JUMP]"):
        _, tick, y, _, grounded = line.split()
        ours[int(tick)] = (float(y[2:]), grounded[9:])
rows = ["tick retail_y ours_y delta ours_grounded"]
rows += [f"{t} {y:.2f} {ours[t][0]:.2f} {ours[t][0] - y:+.2f} {ours[t][1]}" for t, y in REFERENCE.items()]
(out / "belt_height.txt").write_text("\n".join(rows) + "\n")
print("\n".join(rows))
print(*(f"{p.name} {p.stat().st_size}" for p in sorted(out.iterdir())))
