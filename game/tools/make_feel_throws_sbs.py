#!/usr/bin/env python3
"""Throws and air control: console footage beside our build played with matching inputs.

Writes sbs.mp4 (1280x360, 30 fps, ORIGINAL (console) | OURS) and sheet_4x4.png.
"""
import argparse
from pathlib import Path
import subprocess
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parent))
import make_sbs_videos as sbs  # noqa: E402

SHOTS = [
    # U 11706 release, 11766 ring, ~11805 feet. The captive is hands-off.
    sbs.Shot("feel_up_toss", "Up toss, ring, rights itself", sbs.TUTORIAL_V2, 192.75, 138,
             ("grab", "carry", "throw", "ascent", "recover", "feet"), warmup=34),
    # T 65.73 pot grab, throw and shatter.
    sbs.Shot("pot_arc", "Pot throw arc", sbs.TUTORIAL, 65.732633, 57,
             ("grab", "hold", "throw", "ascent", "descent", "hit", "shatter")),
    # A 1.2–3.7 s rope release, layout lean, landing.
    sbs.Shot("feel_air_steer", "Own jump: steer and lean", "A_m6GoQq-tA", 1.2, 75,
             ("jump", "reverse", "lean", "land")),
]


def label(text, x):
    text = text.replace(":", r"\:").replace("'", "")
    return (f"drawtext=font='DejaVu Sans Bold':text='{text}':fontsize=15:fontcolor=white:"
            f"box=1:boxcolor=black@0.78:boxborderw=6:x={x}:y=10")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path,
                        default=sbs.ROOT / "compare/feel/throws_air/v1")
    parser.add_argument("--work", type=Path, default=None)
    parser.add_argument("--reuse", action="store_true")
    parser.add_argument("--display", default="xvfb")
    parser.add_argument("--capture-fps", type=int, default=60)
    args = parser.parse_args()
    if args.reuse and not args.work:
        parser.error("--reuse requires --work")
    args.output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="feel-throws-") as work_tmp:
        work_dir = args.work or Path(work_tmp)
        work_dir.mkdir(parents=True, exist_ok=True)
        cmd = ["ffmpeg", "-nostdin", "-v", "error", "-y"]
        filters = []
        for i, shot in enumerate(SHOTS):
            reference = sbs.DEFAULT_REF / (shot.source + ".mp4")
            if not reference.is_file():
                reference = sbs.DEFAULT_REF.parent / "videos_motion_v2" / reference.name
            movie = sbs.capture(shot, work_dir, args)
            for source, start in [(reference, shot.start), (movie, shot.warmup / sbs.FPS)]:
                cmd += ["-ss", str(start), "-i", str(source)]
            for side, name in [(0, f"l{i}"), (1, f"r{i}")]:
                text = "ORIGINAL (console)" if side == 0 else f"OURS - {shot.title}"
                filters.append(
                    f"[{2 * i + side}:v:0]fps={sbs.FPS},trim=end_frame={shot.frames},setpts=PTS-STARTPTS,"
                    "scale=640:360:force_original_aspect_ratio=decrease:flags=lanczos,"
                    f"pad=640:360:(ow-iw)/2:(oh-ih)/2,setsar=1,format=yuv420p,{label(text, 12)}[{name}]")
            filters.append(f"[l{i}][r{i}]hstack=inputs=2[p{i}]")
        filters.append("".join(f"[p{i}]" for i in range(len(SHOTS))) + f"concat=n={len(SHOTS)}:v=1:a=0[out]")
        video = args.output / "sbs.mp4"
        subprocess.run(cmd + ["-filter_complex", ";".join(filters), "-map", "[out]", "-an",
                              "-c:v", "libx264", "-crf", "24", "-pix_fmt", "yuv420p", "-r", str(sbs.FPS),
                              "-movflags", "+faststart", str(video)], check=True)
        total = sum(shot.frames for shot in SHOTS)
        # Four rows of four: up toss gets eight tiles, the pot and the jump four each.
        picks = [round(t) for t in (10, 30, 50, 62, 74, 88, 104, 124)]
        picks += [138 + p for p in (8, 22, 34, 48)]
        picks += [195 + p for p in (6, 24, 42, 62)]
        assert all(p < total for p in picks)
        select = "+".join(f"eq(n\\,{p})" for p in picks)
        with tempfile.TemporaryDirectory() as scratch:
            sheet = Path(scratch) / "sheet.png"
            subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-i", str(video), "-vf",
                            f"select='{select}',scale=480:135:flags=lanczos,"
                            "drawtext=font='DejaVu Sans':text='%{n}':fontsize=11:fontcolor=yellow:x=w-28:y=h-16,"
                            "tile=4x4:padding=4:color=black",
                            "-fps_mode", "vfr", "-frames:v", "1", str(sheet)], check=True)
            (args.output / "sheet_4x4.png").write_bytes(sheet.read_bytes())
        for path in [video, args.output / "sheet_4x4.png"]:
            print(path, path.stat().st_size)


if __name__ == "__main__":
    main()
