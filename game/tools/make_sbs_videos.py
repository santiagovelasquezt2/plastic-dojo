#!/usr/bin/env python3
"""Record the live match, align with local console footage and verify each reel."""
import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
from typing import NamedTuple

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_REF = Path(os.environ.get("PLASTIC_DOJO_REF_VIDEOS", str(ROOT.parent / "plastic-dojo-ref" / "videos")))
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
    warmup: int = WARMUP  # 30 fps frames before the visible take


TUTORIAL = "rACwTMDssIE"
TUTORIAL_V2 = "qDTqTf1FLE8"
REELS = {
    "01_glade_2p_match": [
        Shot("match", "Glade 2P", "5bfIZyc1oE0", 362.65, 150, ("kick", "punch")),
    ],
    "02_combo_string": [
        # Uncut version of the two tutorial strings in reel 14.
        Shot("combo_string", "Punch and kick combo", TUTORIAL, 109.55, 120,
             ("punch", "punch", "punch", "down", "cross_under", "rise",
              "kick", "punch", "punch", "kick", "down", "canopy"), warmup=5),
    ],
    "03_knockdown_getup": [
        # T 3801 impact, 3828 flat, 3852 standing. Keep both recoveries in real time.
        Shot("recovery", "Knockdown and get-up", TUTORIAL, 62.51, 120,
             ("down", "rise", "down", "rise")),
    ],
    "04_weapon_pot_hits": [
        Shot("staff", "Staff swing and throw", TUTORIAL, 79.18, 78,
             ("ground_target", "jump", "deck", "target", "target", "throw", "target", "flat")),
        Shot("clay_pot", "Ceramic pot", TUTORIAL, 65.63, 72, ("throw", "hit", "shatter")),
        Shot("staff_turn", "Staff full turn", TUTORIAL, 78.3783, 28, ("turn", "hit", "recoil")),
        Shot("staff_deck", "Staff platform targets", TUTORIAL, 79.18, 78,
             ("jump", "deck", "target", "target")),
        Shot("staff_duel", "Staff duel and rebound", TUTORIAL, 79.18, 78, ("hit", "throw", "hit")),
        Shot("shuriken", "Shuriken throw", "Q6nyGszGClM", 111.6, 36, ("throw", "flight", "target")),
    ],
    "05_stage_hazards": [
        Shot("whale_restaurant", "Whale Restaurant", "0q06WJR4-4k", 214.2, 72, ("punch", "punch", "punch")),
        Shot("lion_temple", "Lion Temple", "f7fM3VLyGVg", 2.15, 75, ("dash", "kick", "P1 hp 0")),
        Shot("windmill", "Windmill", "cOZJkHw1MEw", 107.0, 72, ("respawn", "deck", "punch", "punch", "block")),
    ],
    "06_stage_showcase": [
        Shot("glade", "Glade", "4FBm7_KmQbI", 100.0, 45),
        Shot("village", "Village", "XWpCd-M4ljI", 35.0, 45, warmup=24),
        Shot("staring_forest", "Staring Forest", "cOZJkHw1MEw", 322.0, 45),
        Shot("city_park", "City Park", "1ueveCIqD-Q", 42.0, 45),
        Shot("ninja_hideout", "Ninja Hideout", "A_m6GoQq-tA", 105.0, 45, ("release", "ledge"), warmup=40),
    ],
    "07_aerial_walljump": [
        # Align the aerial contacts to T 2496 and V2 3052.
        Shot("air_punch", "Aerial punch", TUTORIAL, 41.175, 32, ("air_punch", "target", "punch")),
        Shot("mo6_air_punch", "Aerial punch on the upper deck", TUTORIAL, 41.175, 32, ("air_punch", "punch", "break", "upper_deck"), warmup=10),
        Shot("air_kick", "Aerial kick", TUTORIAL_V2, 50.367, 33, ("air_kick", "kick", "break", "upper_deck"), warmup=10),
        # The study uses the tree turn and the two plank launches as pose references.
        Shot("trunk_slide", "Trunk slide", TUTORIAL_V2, 51.8, 36, ("slide", "land"), warmup=10),
        Shot("plank_jumps", "Plank to plank", TUTORIAL_V2, 56.733333, 49,
             ("layout", "upper_deck", "deck_visible"), warmup=10),
        Shot("ledge_swing", "Ledge catch and release", TUTORIAL, 215.1149, 129,
             ("pin", "inversion", "return", "release", "crossed"), warmup=10),
        Shot("air_dive", "Diving strike", "gZvqGoZZ3Ys", 233.8, 41, ("dive", "dive_burst"), warmup=25),
    ],
    "08_chi_moves": [
        # T 9509 release and V2 20159 ground contact.
        Shot("lightning_ball", "Lightning ball", TUTORIAL, 157.724233, 38,
             ("lightning_ball", "lightning_explosion")),
        Shot("slam", "Chi slam", TUTORIAL_V2, 334.916667, 47, ("chi_charge", "slam", "P2 hp 80")),
        Shot("tutorial_meditate", "Meditation", TUTORIAL, 137.470667, 50, ("meditate", "chi_pulse")),
        Shot("firefly", "Firefly dash", TUTORIAL_V2, 318.8, 38, ("firefly", "firefly_burst")),
    ],
    "09_grab_throw_taunt": [
        Shot("grab_hold", "Grab and hold", TUTORIAL, 89.539455, 34, ("grab", "hold", "carry_jump")),
        # Include the grab windup before the second throw, tree flash at T 5622.
        Shot("wall_slam", "Throw and wall slam", TUTORIAL, 92.926167, 46,
             ("grab", "throw", "wall_slam")),
        # The Survival prompt identifies the escape mechanic but not the input.
        Shot("grab_escape", "Struggle and escape", "Q6nyGszGClM", 69.6, 56,
             ("grab", "hold", "sweep", "struggle", "escape"), warmup=30),
        Shot("park_taunt", "Taunt", "1ueveCIqD-Q", 37.104, 29, ("taunt",), warmup=4),
        Shot("windmill_victory", "Victory pose", "cOZJkHw1MEw", 261.733333, 41, ("victory",), warmup=19),
    ],
    "10_weapons_carry": [
        Shot("nunchaku", "Nunchaku swing", "I7P-Lvms5Lg", 14.815, 35, ("nunchaku", "lean", "planted")),
        Shot("fish", "Fish swing", "n7a2gDxcmUo", 1406.071633, 30, ("fish", "hit", "down")),
        Shot("mo6_fish", "Full fish swing", "n7a2gDxcmUo", 1406.071633, 30, ("fish", "hit", "launch", "retained")),
        Shot("pot_carry", "Pot carry", TUTORIAL, 65.982589, 45, ("grab", "clay_pot", "throw", "hit", "shatter")),
        # V2 5326 is the two-hand carry reference shared by pots and crates.
        Shot("crate_carry", "Crate carry", TUTORIAL_V2, 88.766667, 40, ("crate", "deck"), warmup=14),
        # 5bf 14072–14164 shows the actual crate, including a contested break.
        Shot("crate_break", "Crate pickup and break", "5bfIZyc1oE0", 234.767867, 53,
             ("grab", "crate", "descent", "throw", "hit", "shatter"), warmup=8),
        # Keep the earlier contact regressions separate from the planted comparisons.
        Shot("nunchaku_contact", "Nunchaku contact", "I7P-Lvms5Lg", 14.815, 35, ("nunchaku", "hit")),
        Shot("fish_combo", "Two aimed fish swings", "n7a2gDxcmUo", 1406.071633, 30,
             ("fish", "hit", "hit", "jump")),
    ],
    # object_grab_throw/measurements.json. Align the releases to run 4010,
    # right 3792, goal 646 and the flash before staff_floor 7289.
    "11_object_grab_throw": [
        Shot("pot_arc", "Ceramic pot grab and throw", TUTORIAL, 65.732633, 57,
             ("grab", "hold", "throw", "ascent", "descent", "hit", "shatter")),
        # Contact and fracture belong to the thrown vessel. Catch the intact pot next.
        Shot("pot_pair", "Pot throw and shatter", TUTORIAL, 63.146422, 27,
             ("throw", "contact", "hit", "shatter", "catch"), warmup=26),
        Shot("fish_arc", "Fish grab and arc", "f7fM3VLyGVg", 20.655, 48,
             ("grab", "hold", "throw", "ascent", "descent", "score")),
        Shot("staff_slide", "Staff throw and settle", TUTORIAL_V2, 120.55, 75,
             ("grab", "hold", "throw", "slide", "hit", "settle")),
    ],
    # fighter_grab_throw/measurements.json. G latch 5387, H release 10307,
    # D bank contact 14232 and C/U carry into the upward release 11706.
    "12_fighter_throw_bounce": [
        Shot("grip_lift", "Grab and carry", TUTORIAL, 89.556133, 39,
             ("grab", "latch", "hold", "carry")),
        Shot("wall_rebound", "Lateral throw and wall rebound", TUTORIAL_V2, 170.725, 111,
             ("grab", "carry", "throw", "wall_slam", "rebound", "ring", "floor", "slide", "settle")),
        Shot("bank_slide", "Downward throw and slide", "bYCJoRnUvY8", 473.3, 90,
             ("grab", "carry", "throw", "floor", "slide", "settle", "rise")),
        Shot("up_toss", "Upward toss and floor bounce", TUTORIAL_V2, 192.75, 138,
             ("grab", "carry", "throw", "ascent", "descent", "floor", "floor_bounce", "rise"), warmup=34),
    ],
    "13_heavy_strikes_block": [
        # T 2659 and V2 3052 are the first missing target frames. T 6739
        # is the single-support kick at the end of the tutorial string.
        Shot("punch_heavy", "Heavy punch", TUTORIAL, 44.19415, 27,
             ("punch_heavy", "break"), warmup=10),
        Shot("kick_heavy_ground", "Grounded heavy kick", TUTORIAL, 112.245467, 20,
             ("kick_heavy_ground", "kick", "down"), warmup=10),
        Shot("kick_heavy_flying", "Flying heavy kick", TUTORIAL_V2, 50.4, 29,
             ("kick_heavy_flying", "break", "upper_deck"), warmup=10),
        Shot("block", "Side and overhead guard", TUTORIAL, 190.907383, 36,
             ("side_guard", "block", "high_guard", "side_return"), warmup=10),
    ],
    "14_getup_prone_combo": [
        # Whale Restaurant, red pointer. Pre-roll the knock so S 9260
        # is the face-down landing, then follow the whole rise.
        Shot("getup_prone", "Face-down recovery", "sD5j8GSyq4k", 154.133333, 25,
             ("down", "rise", "getup_prone", "standing"), warmup=20),
        Shot("combo_drop_in", "Launch and drop-in", TUTORIAL, 109.7096, 56,
             ("punch", "punch", "punch", "down", "cross_under", "recovery_ring", "rise"), warmup=10),
        Shot("combo_launch", "Kick string and canopy launch", TUTORIAL, 111.377933, 72,
             ("cross_under", "rise", "kick", "punch", "punch", "kick", "down", "canopy"), warmup=60),
    ],
    # Keep the tracked, two-fighter takes distinct from the solo lesson
    # discs and the guarded, two-charge slam in reel 08.
    "15_chi_duels": [
        Shot("duel_lightning", "Lightning ball duel", TUTORIAL, 157.724233, 38,
             ("lightning_ball", "lightning_explosion")),
        Shot("duel_slam", "One-charge slam", TUTORIAL_V2, 334.916667, 47,
             ("chi_charge", "slam", "P2 hp 90")),
        Shot("duel_firefly", "Firefly contact", TUTORIAL_V2, 318.8, 26,
             ("firefly", "firefly_burst")),
    ],
    # Keep the directed Glade poses separate from the solo tutorial,
    # City Park hill and four-player Windmill match in reels 08 and 09.
    "16_directed_poses": [
        Shot("meditate", "Meditation", TUTORIAL, 137.470667, 39, ("meditate", "chi_pulse"), warmup=15),
        Shot("taunt", "Taunt", "1ueveCIqD-Q", 37.104, 29, ("taunt",)),
        Shot("victory", "Victory pose", "cOZJkHw1MEw", 261.733333, 41, ("victory",), warmup=38),
    ],
    # Keep the two-fighter camera and contact probes alongside the solo
    # practice discs, tree turn and bridge crossing in reel 07.
    "17_aerial_duels": [
        Shot("duel_air_punch", "Aerial punch duel", TUTORIAL, 41.175, 32, ("air_punch", "punch")),
        Shot("duel_air_kick", "Aerial kick duel", TUTORIAL_V2, 50.367, 33, ("air_kick", "kick")),
    ],
}


THROW_REELS = ("11_object_grab_throw", "12_fighter_throw_bounce")
THROW_SHOTS = {shot.name for name in THROW_REELS for shot in REELS[name]}


def capture(shot, work, args):
    movie = work / f"sbs-{shot.name}.avi"
    log = movie.with_suffix(".log")
    if not args.reuse:
        prefix = ["xvfb-run", "-a"] if args.display == "xvfb" else []
        cmd = prefix + ["./play.sh", "--rendering-driver", "opengl3",
                        "--rendering-method", "gl_compatibility", "--audio-driver", "Dummy",
                        "--resolution", "640x360", "--fixed-fps", str(args.capture_fps),
                        "--write-movie", str(movie), "--quit-after",
                        str((shot.frames + shot.warmup + 1) * args.capture_fps // FPS),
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
    # Engine shutdown leak reports (resources still in use at exit) are not capture failures.
    errors = [l for l in trace.splitlines() if l.startswith("ERROR:") and "still in use at exit" not in l]
    if errors or "Done recording movie" not in trace:
        raise RuntimeError(trace)
    events = iter(re.findall(r"^\[SBS\] \S+ [\d.]+ (.+)$", trace, re.M))
    for event in shot.events:
        if event not in events:
            raise RuntimeError(f"{shot.name} missed {event}\n{trace}")
    if shot.name in THROW_SHOTS:
        print(f"[SBS] {shot.name} OK  " + " -> ".join(shot.events), flush=True)
    return movie


def _escape_drawtext(text: str) -> str:
    return (text.replace("\\", r"\\")
            .replace(":", r"\:")
            .replace("'", r"\'")
            .replace("%", r"\%")
            .replace(";", r"\;")
            .replace("[", r"\[")
            .replace("]", r"\]"))


def panel(index, title, frames, output):
    safe = _escape_drawtext(title)
    label = (f"drawtext=font='DejaVu Sans Bold':text='{safe}':fontsize=14:"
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
            alternate = args.references.parent / "videos_motion_v2" / reference.name
            if not alternate.is_file():
                raise FileNotFoundError(f"Missing reference: {reference} or {alternate}")
            reference = alternate
        movie = capture(shot, work, args)
        for source, start in [(reference, shot.start), (movie, shot.warmup / FPS)]:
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
        if dest.stem in THROW_REELS:
            sheets = dest.parent / "sheets"
            sheets.mkdir(exist_ok=True)
            sheet = result.with_name(dest.stem + "-sheet.png")
            frames = sum(shot.frames for shot in shots)
            subprocess.run([
                "ffmpeg", "-nostdin", "-v", "error", "-xerror", "-i", result,
                "-vf", f"fps={20 * FPS}/{frames},scale=640:180:flags=lanczos,tile=4x5",
                "-frames:v", "1", "-update", "1", sheet], check=True)
            sheet.replace(sheets / sheet.name)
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
