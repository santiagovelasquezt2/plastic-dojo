#!/usr/bin/env python3
"""Render reference-vs-ours combo side-by-side and 6-combo finisher sheet.

Outputs into --out (default /workspace/plastic-dojo-rebuild/compare/feel_walk_combo/combo):
  - sbs.mp4: 8KPS4mBRsH4 3-hit Uppercut (console) vs our Uppercut (1280x360, 30 fps)
  - sheet_combo_sbs.png: 4x3 strip (top ORIGINAL console, bottom OURS)
  - six_combos_sheet.png: all 6 reference finishers + mash_break proof grid
Wrap execution in /workspace/plastic-dojo-rebuild/with_render_slot.sh.
"""
import argparse
import subprocess
import tempfile
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
REF = Path("/workspace/plastic-dojo-rebuild-ref")
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
FPS = 30
# 8KPS4mBRsH4 frames 5438..5476 = 39 frames at 29.97 fps (~1.30 s).
REF_VIDEO = REF / "videos/8KPS4mBRsH4.mp4"
REF_START = 5438 / (30000 / 1001)
REF_FRAMES = 39
WARMUP_FRAMES = 6  # skips f=0..11 before the f=12 press at 30 fps

FINISHER_SHOTS = [
    ("plastic_fist", "K-P  Plastic Fist (knock back)"),
    ("plastic_ram", "K-K-P  Plastic Ram (knock back hard)"),
    ("back_kick", "K-K-K  Back Kick (kick away)"),
    ("lob_kick", "P-K  Lob Kick (launch high)"),
    ("side_kick", "P-P-K  Side Kick (send flying)"),
    ("uppercut", "P-P-P  Uppercut (off feet)"),
    ("mash_break", "Mash P (3 F60) — combo breaks!"),
]


def capture(shot, out_frames_30, work):
    movie = work / f"{shot}.avi"
    quit_after = (out_frames_30 + WARMUP_FRAMES + 4) * 2
    cmd = [
        "xvfb-run", "-a", "./play.sh",
        "--rendering-driver", "opengl3",
        "--rendering-method", "gl_compatibility",
        "--audio-driver", "Dummy",
        "--resolution", "640x360",
        "--fixed-fps", "60",
        "--write-movie", str(movie),
        "--quit-after", str(quit_after),
        "--script", "res://tools/record_feel_combo.gd", "--", shot,
    ]
    log = work / f"{shot}.log"
    with log.open("w") as f:
        subprocess.run(cmd, cwd=ROOT, stdout=f, stderr=subprocess.STDOUT, check=True, timeout=180)
    txt = log.read_text()
    if "SCRIPT ERROR" in txt or not movie.exists():
        raise RuntimeError(txt[-3000:])
    return movie


def label(text, y=10):
    return (f"drawtext=fontfile={FONT}:text='{text}':fontsize=16:fontcolor=white:"
            f"box=1:boxcolor=black@0.75:boxborderw=6:x=12:y={y}")


def extract_picks(video, picks, out_dir, prefix):
    out_dir.mkdir(parents=True, exist_ok=True)
    sel = "+".join(f"eq(n,{p})" for p in picks)
    subprocess.run([
        "ffmpeg", "-nostdin", "-v", "error", "-y", "-i", str(video),
        "-vf", f"fps={FPS},select='{sel}'", "-vsync", "0",
        str(out_dir / f"{prefix}_%02d.png"),
    ], check=True, timeout=60)
    return [Image.open(out_dir / f"{prefix}_{i+1:02d}.png").convert("RGB") for i in range(len(picks))]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", type=Path, default=Path("/workspace/plastic-dojo-rebuild/compare/feel_walk_combo/combo"))
    ap.add_argument("--work", type=Path)
    ap.add_argument("--reuse", action="store_true")
    args = ap.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    font = ImageFont.truetype(FONT, 15)
    font_sm = ImageFont.truetype(FONT, 13)

    with tempfile.TemporaryDirectory(prefix="feel-combo-") as tmp:
        work = args.work or Path(tmp)
        work.mkdir(parents=True, exist_ok=True)

        movies = {}
        for shot, _ in FINISHER_SHOTS:
            m = work / f"{shot}.avi"
            if not (args.reuse and m.exists()):
                m = capture(shot, REF_FRAMES + 4, work)
            movies[shot] = m

        # 1) Reference-vs-Ours Uppercut SBS video.
        sbs = args.out / "sbs.mp4"
        common = f"fps={FPS},trim=end_frame={REF_FRAMES},setpts=PTS-STARTPTS,scale=640:360:flags=lanczos,setsar=1,format=yuv420p"
        filt = (
            f"[0:v]{common},{label('ORIGINAL (console) — 8KPS4mBRsH4 3-hit Uppercut')}[l];"
            f"[1:v]{common},{label('OURS — P-P-P Uppercut (CB-1/2/3)')}[r];"
            f"[l][r]hstack=inputs=2[out]"
        )
        subprocess.run([
            "ffmpeg", "-nostdin", "-v", "error", "-y",
            "-ss", f"{REF_START:.6f}", "-i", str(REF_VIDEO),
            "-ss", f"{WARMUP_FRAMES / FPS:.4f}", "-i", str(movies["uppercut"]),
            "-filter_complex", filt, "-map", "[out]", "-an",
            "-c:v", "libx264", "-crf", "24", "-preset", "slow",
            "-pix_fmt", "yuv420p", "-r", str(FPS), "-movflags", "+faststart", str(sbs),
        ], check=True, timeout=60)

        # 2) Uppercut SBS contact sheet (4x3 cells, ORIGINAL above OURS).
        picks = [round(k * (REF_FRAMES - 1) / 11) for k in range(12)]
        sel = "+".join(f"eq(n,{p})" for p in picks)
        sbs_dir = work / "sbs_frames"
        sbs_dir.mkdir(exist_ok=True)
        subprocess.run([
            "ffmpeg", "-nostdin", "-v", "error", "-y", "-i", str(sbs),
            "-vf", f"select='{sel}'", "-vsync", "0", str(sbs_dir / "f%02d.png"),
        ], check=True, timeout=60)
        cw, ch = 360, 202
        sheet = Image.new("RGB", (4 * cw, 3 * (2 * ch + 22)), (16, 16, 16))
        draw = ImageDraw.Draw(sheet)
        for k, p in enumerate(picks):
            img = Image.open(sbs_dir / f"f{k+1:02d}.png").convert("RGB")
            left = img.crop((0, 0, 640, 360)).resize((cw, ch), Image.LANCZOS)
            right = img.crop((640, 0, 1280, 360)).resize((cw, ch), Image.LANCZOS)
            x, y = (k % 4) * cw, (k // 4) * (2 * ch + 22)
            draw.text((x + 6, y + 3), f"t={p / FPS:.2f}s (F60 +{p*2})  top console / bot OURS", fill=(255, 220, 90), font=font_sm)
            sheet.paste(left, (x, y + 22))
            sheet.paste(right, (x, y + 22 + ch))
        sbs_png = args.out / "sheet_combo_sbs.png"
        sheet.save(sbs_png, optimize=True)

        # 3) All 6 reference finishers + mash_break sheet (rows = shots, cols = 4 moments).
        tw, th = 320, 180
        grid = Image.new("RGB", (4 * tw, len(FINISHER_SHOTS) * (th + 22)), (16, 16, 16))
        gd = ImageDraw.Draw(grid)
        moments = [WARMUP_FRAMES + 8, WARMUP_FRAMES + 18, WARMUP_FRAMES + 27, WARMUP_FRAMES + 36]
        for row, (shot, title) in enumerate(FINISHER_SHOTS):
            imgs = extract_picks(movies[shot], moments, work / shot, shot)
            y = row * (th + 22)
            gd.text((8, y + 3), title, fill=(255, 225, 100), font=font)
            for col, im in enumerate(imgs):
                grid.paste(im.resize((tw, th), Image.LANCZOS), (col * tw, y + 22))
        six_png = args.out / "six_combos_sheet.png"
        grid.save(six_png, optimize=True)
        print(sbs, sbs.stat().st_size, sbs_png, sbs_png.stat().st_size, six_png, six_png.stat().st_size)


if __name__ == "__main__":
    main()
