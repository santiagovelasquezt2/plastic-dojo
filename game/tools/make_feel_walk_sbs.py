#!/usr/bin/env python3
"""Record the walk/run/brake/turn shots and pair them with the console takes.

Writes sbs.mp4 (ORIGINAL (console) | OURS, 1280x360, 30 fps) and sheet_4x4.png.
Wrap the whole call in with_render_slot.sh: it runs Godot and ffmpeg.
"""
import argparse
import subprocess
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
REF = Path("/workspace/plastic-dojo-rebuild-ref")
FPS = 30
WARMUP = 6  # output frames of ours skipped before the take
# name, source file, first source frame, source fps, output frames, title
SHOTS = [
    ("walk_stop", REF / "videos/rACwTMDssIE.mp4", 2236, 60000 / 1001, 30, "Walk into a braking stop"),
    ("brake_turn", REF / "videos/rACwTMDssIE.mp4", 7326, 60000 / 1001, 42, "Run, brake, turn round"),
    ("run_loop", REF / "videos_motion_v2/qDTqTf1FLE8.mp4", 11380, 60.0, 30, "Sustained run"),
    ("sprint", REF / "videos/4FBm7_KmQbI.mp4", 28262, 60.0, 24, "Sprint stride"),
]
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"


def capture(name, frames, work):
    movie = work / f"{name}.avi"
    quit_after = (frames + WARMUP + 2) * 2
    cmd = ["xvfb-run", "-a", "./play.sh", "--rendering-driver", "opengl3",
           "--rendering-method", "gl_compatibility", "--audio-driver", "Dummy",
           "--resolution", "640x360", "--fixed-fps", "60", "--write-movie", str(movie),
           "--quit-after", str(quit_after), "--script", "res://tools/record_feel_walk.gd", "--", name]
    log = work / f"{name}.log"
    with log.open("w") as out:
        subprocess.run(cmd, cwd=ROOT, stdout=out, stderr=subprocess.STDOUT, check=True, timeout=180)
    text = log.read_text()
    if "SCRIPT ERROR" in text or not movie.exists():
        raise RuntimeError(text[-3000:])
    return movie


def label(text):
    return (f"drawtext=fontfile={FONT}:text='{text}':fontsize=16:fontcolor=white:"
            "box=1:boxcolor=black@0.75:boxborderw=6:x=12:y=10")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", type=Path, default=Path("/workspace/plastic-dojo-rebuild/compare/feel/walk_legs/v1"))
    ap.add_argument("--work", type=Path)
    ap.add_argument("--reuse", action="store_true")
    args = ap.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="feel-walk-") as tmp:
        work = args.work or Path(tmp)
        work.mkdir(parents=True, exist_ok=True)
        cmd = ["ffmpeg", "-nostdin", "-v", "error", "-y"]
        filters = []
        for i, (name, src, first, fps, frames, title) in enumerate(SHOTS):
            movie = work / f"{name}.avi"
            if not (args.reuse and movie.exists()):
                movie = capture(name, frames, work)
            cmd += ["-ss", f"{first / fps:.6f}", "-i", str(src), "-ss", f"{WARMUP / FPS:.4f}", "-i", str(movie)]
            common = f"fps={FPS},trim=end_frame={frames},setpts=PTS-STARTPTS,scale=640:360:flags=lanczos,setsar=1,format=yuv420p"
            filters.append(f"[{2*i}:v]{common},{label('ORIGINAL (console)')},"
                           f"drawtext=fontfile={FONT}:text='{title}':fontsize=13:fontcolor=white:box=1:"
                           f"boxcolor=black@0.6:boxborderw=4:x=12:y=h-28[l{i}]")
            filters.append(f"[{2*i+1}:v]{common},{label('OURS')}[r{i}]")
            filters.append(f"[l{i}][r{i}]hstack=inputs=2[p{i}]")
        filters.append("".join(f"[p{i}]" for i in range(len(SHOTS))) + f"concat=n={len(SHOTS)}:v=1:a=0[out]")
        sbs = args.out / "sbs.mp4"
        subprocess.run(cmd + ["-filter_complex", ";".join(filters), "-map", "[out]", "-an", "-c:v", "libx264",
                              "-crf", "24", "-preset", "slow", "-pix_fmt", "yuv420p", "-r", str(FPS),
                              "-movflags", "+faststart", str(sbs)], check=True, timeout=120)
        # 4x4 sheet: 16 evenly spaced moments, each cell ORIGINAL above OURS.
        total = sum(s[4] for s in SHOTS)
        frames_dir = work / "sheet"
        frames_dir.mkdir(exist_ok=True)
        picks = [round((k + .5) * total / 16) for k in range(16)]
        subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-i", str(sbs), "-vf",
                        "select='" + "+".join(f"eq(n,{p})" for p in picks) + "'", "-vsync", "0",
                        str(frames_dir / "f%02d.png")], check=True, timeout=60)
        font = ImageFont.truetype(FONT, 15)
        cw, ch = 400, 225
        sheet = Image.new("RGB", (4 * cw, 4 * (2 * ch + 22)), (16, 16, 16))
        draw = ImageDraw.Draw(sheet)
        starts = [0]
        for s in SHOTS:
            starts.append(starts[-1] + s[4])
        for k, p in enumerate(picks):
            img = Image.open(frames_dir / f"f{k + 1:02d}.png").convert("RGB")
            left = img.crop((0, 0, 640, 360)).resize((cw, ch), Image.LANCZOS)
            right = img.crop((640, 0, 1280, 360)).resize((cw, ch), Image.LANCZOS)
            x, y = (k % 4) * cw, (k // 4) * (2 * ch + 22)
            shot = max(j for j in range(len(SHOTS)) if starts[j] <= p)
            draw.text((x + 6, y + 3), f"{SHOTS[shot][0]}  +{(p - starts[shot]) / FPS:.2f}s  (top ORIGINAL (console), bottom OURS)",
                      fill=(255, 220, 90), font=font)
            sheet.paste(left, (x, y + 22))
            sheet.paste(right, (x, y + 22 + ch))
        png = args.out / "sheet_4x4.png"
        sheet.quantize(colors=256, method=Image.MEDIANCUT, dither=Image.NONE).save(png, optimize=True)
        print(sbs, sbs.stat().st_size, png, png.stat().st_size)


if __name__ == "__main__":
    main()
