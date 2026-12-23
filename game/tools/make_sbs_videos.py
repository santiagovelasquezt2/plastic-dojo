#!/usr/bin/env python3
"""Record the live match, align with local console footage and verify each reel."""
import argparse
import json
from pathlib import Path
import re
import subprocess
import tempfile
from typing import NamedTuple

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_REF = Path("/workspace/plastic-dojo-rebuild-ref/videos")
FPS = 30
# Skip startup and interpolation warmup on the Godot side.
WARMUP = 2  # output frames


class Shot(NamedTuple):
    name: str
    title: str
    source: str
    start: float  # presentation seconds, not archive JPEG index
    frames: int  # exact 30 fps output length
    events: tuple[str, ...] = ()  # required in order, unrelated cues may intervene


TUTORIAL = "rACwTMDssIE"
REELS = {
    "01_glade_2p_match": [
        Shot("match", "Glade 2P", "5bfIZyc1oE0", 362.65, 150, ("kick", "punch")),
    ],
    "02_combo_string": [
        # T 6605 first flash, rebuild punch at 44.5/60.
        Shot("combo", "Punch and kick combo", TUTORIAL, 109.55, 120,
             ("punch", "punch", "kick", "punch", "punch", "kick")),
    ],
    "03_knockdown_getup": [
        # T 3801 impact, 3828 flat, 3852 standing. Keep both recoveries in real time.
        Shot("recovery", "Knockdown and get-up", TUTORIAL, 62.51, 120,
             ("down", "rise", "down", "rise")),
    ],
    "04_weapon_pot_hits": [
        Shot("staff", "Staff swing and throw", TUTORIAL, 79.18, 78, ("hit", "throw", "hit")),
        Shot("clay_pot", "Ceramic pot", TUTORIAL, 65.63, 72, ("throw", "hit", "shatter")),
    ],
    "05_stage_hazards": [
        Shot("whale_restaurant", "Whale Restaurant", "0q06WJR4-4k", 214.2, 72, ("water",)),
        Shot("lion_temple", "Lion Temple", "f7fM3VLyGVg", 2.15, 75),
        Shot("windmill", "Windmill", "cOZJkHw1MEw", 107.0, 72),
    ],
    "06_stage_showcase": [
        Shot("glade", "Glade", "4FBm7_KmQbI", 100.0, 45),
        Shot("village", "Village", "XWpCd-M4ljI", 35.0, 45),
        Shot("staring_forest", "Staring Forest", "cOZJkHw1MEw", 322.0, 45),
        Shot("city_park", "City Park", "1ueveCIqD-Q", 42.0, 45),
        Shot("ninja_hideout", "Ninja Hideout", "A_m6GoQq-tA", 105.0, 45),
    ],
}


def capture(shot, work, args):
    movie = work / f"sbs-{shot.name}.avi"
    log = movie.with_suffix(".log")
    if not args.reuse:
        prefix = ["xvfb-run", "-a"] if args.display == "xvfb" else []
        cmd = prefix + ["./play.sh", "--rendering-driver", "opengl3",
                        "--rendering-method", "gl_compatibility", "--audio-driver", "Dummy",
                        "--resolution", "640x360", "--fixed-fps", str(args.capture_fps),
                        "--write-movie", str(movie), "--quit-after",
                        str((shot.frames + WARMUP + 1) * args.capture_fps // FPS),
                        "--script", "res://tools/record_gameplay_sbs.gd", "--", shot.name]
        print("Recording", shot.name, flush=True)
        with log.open("w") as output:
            if args.display == "offscreen":
                import offscreen_wayland
                cmd[1:1] = ["--display-driver", "wayland"]
                code = offscreen_wayland.run(cmd, ROOT, output, work / "data")
            else:
                code = subprocess.call(cmd, cwd=ROOT, stdout=output, stderr=subprocess.STDOUT)
        if code:
            raise RuntimeError(log.read_text())
    trace = log.read_text()
    if "ERROR:" in trace or "Done recording movie" not in trace:
        raise RuntimeError(trace)
    events = iter(re.findall(r"^\[SBS\] \S+ [\d.]+ (.+)$", trace, re.M))
    for event in shot.events:
        if event not in events:
            raise RuntimeError(f"{shot.name} missed {event}\n{trace}")
    return movie


def panel(index, title, frames, output):
    label = (f"drawtext=font='DejaVu Sans Bold':text='{title}':fontsize=14:"
             "fontcolor=white:box=1:boxcolor=black@0.78:boxborderw=6:x=18:y=h-46")
    return (f"[{index}:v:0]fps={FPS},trim=end_frame={frames},setpts=PTS-STARTPTS,"
            "scale=640:360:force_original_aspect_ratio=decrease:force_divisible_by=2:"
            "flags=lanczos:out_range=tv,pad=640:360:(ow-iw)/2:(oh-ih)/2,setsar=1,format=yuv420p,setparams=range=limited,"
            f"{label}[{output}]")


def verify(path, shots):
    expected = sum(s.frames for s in shots)
    if not path.is_file() or not path.stat().st_size:
        raise RuntimeError(f"Missing or empty video: {path}")
    data = subprocess.check_output([
        "ffprobe", "-v", "error", "-select_streams", "v:0", "-count_frames",
        "-show_entries", "stream=codec_name,pix_fmt,width,height,avg_frame_rate,nb_read_frames",
        "-of", "json", path])
    streams = json.loads(data)["streams"]
    if streams != [dict(codec_name="h264", pix_fmt="yuv420p", width=1280, height=360,
                        avg_frame_rate="30/1", nb_read_frames=str(expected))]:
        raise RuntimeError(f"{path}: unexpected stream {streams}")
    print(f"{path.name}  {expected / FPS:.2f}s  {path.stat().st_size:,} bytes  OK", flush=True)


def build(dest, shots, work, args):
    cmd = ["ffmpeg", "-nostdin", "-v", "error", "-xerror", "-y", "-filter_complex_threads", "3"]
    filters = []
    for i, shot in enumerate(shots):
        reference = args.references / (shot.source + ".mp4")
        if not reference.is_file():
            raise FileNotFoundError(reference)
        movie = capture(shot, work, args)
        for source, start in [(reference, shot.start), (movie, WARMUP / FPS)]:
            cmd += ["-threads", "2", "-ss", str(start), "-i", source]
        filters += [panel(2*i, "Original console", shot.frames, f"left{i}"),
                    panel(2*i+1, f"Our Rebuild — {shot.title}", shot.frames, f"right{i}"),
                    f"[left{i}][right{i}]hstack=inputs=2:shortest=1[pair{i}]"]
    pairs = "".join(f"[pair{i}]" for i in range(len(shots)))
    filters.append(f"{pairs}concat=n={len(shots)}:v=1:a=0[out]")
    # Verify before replacing an existing comparison.
    with tempfile.TemporaryDirectory(dir=dest.parent) as scratch:
        result = Path(scratch) / dest.name
        subprocess.run(cmd + ["-filter_complex", ";".join(filters), "-map", "[out]", "-an",
                              "-c:v", "libx264", "-crf", "24", "-pix_fmt", "yuv420p",
                              "-r", str(FPS), "-movflags", "+faststart", result], check=True)
        verify(result, shots)
        result.replace(dest)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--only", action="append", choices=REELS, help="Repeat for multiple reels")
    parser.add_argument("--references", type=Path, default=DEFAULT_REF, help="Directory of console MP4s")
    parser.add_argument("--output", type=Path, default=ROOT / "compare/gameplay_sbs")
    parser.add_argument("--display", choices=["xvfb", "current", "offscreen"], default="xvfb")
    parser.add_argument("--capture-fps", type=int, choices=[30, 60], default=60)
    parser.add_argument("--work", type=Path, help="Keep raw AVI and event logs here")
    parser.add_argument("--reuse", action="store_true", help="Use existing captures from --work")
    parser.add_argument("--verify", action="store_true", help="Only check the final MP4s")
    args = parser.parse_args()
    if args.reuse and not args.work:
        parser.error("--reuse requires --work")
    with tempfile.TemporaryDirectory(prefix="dojo-sbs-") as temp:
        work = (args.work or Path(temp)).resolve()
        if not args.verify:
            work.mkdir(parents=True, exist_ok=True)
            args.output.mkdir(parents=True, exist_ok=True)
        for name in args.only or REELS:
            path = args.output / (name + ".mp4")
            if args.verify:
                verify(path, REELS[name])
            else:
                build(path, REELS[name], work, args)


if __name__ == "__main__":
    main()
