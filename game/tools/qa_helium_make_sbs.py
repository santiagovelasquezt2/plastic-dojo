#!/usr/bin/env python3
"""Compose Top 10 QA Helium side-by-side PNGs (Original console vs Our Rebuild)
plus a 2x5 summary contact sheet into /workspace/plastic-dojo-rebuild/compare/qa-helium/.
"""

import argparse
import subprocess
import tempfile
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageOps

REF_ROOT = Path("/workspace/plastic-dojo-rebuild-ref")
REPO_ROOT = Path(__file__).resolve().parents[2]


def load_font(size: int, bold: bool = False):
    name = "DejaVuSans-Bold.ttf" if bold else "DejaVuSans.ttf"
    try:
        return ImageFont.truetype(name, size)
    except OSError:
        return ImageFont.load_default(size=size)


def extract_frame(video_path: Path, seconds: float, out_png: Path) -> None:
    cmd = [
        "ffmpeg", "-nostdin", "-v", "error", "-y",
        "-ss", f"{seconds:.3f}",
        "-i", str(video_path),
        "-frames:v", "1", "-update", "1",
        str(out_png),
    ]
    subprocess.run(cmd, check=True)
    if not out_png.is_file() or out_png.stat().st_size == 0:
        raise RuntimeError(f"Failed extracting {video_path} @ {seconds}s")


def make_st1_composite(low_png: Path, high_png: Path, out_png: Path) -> None:
    """Stack low-eye vs high-eye Glade renders with subtle divider to expose vertex stretch."""
    with Image.open(low_png) as a, Image.open(high_png) as b:
        w, h = 960, 540
        pa = ImageOps.fit(a.convert("RGB"), (w, h // 2), Image.Resampling.LANCZOS)
        pb = ImageOps.fit(b.convert("RGB"), (w, h // 2), Image.Resampling.LANCZOS)
    comp = Image.new("RGB", (w, h), "#14171c")
    comp.paste(pa, (0, 0))
    comp.paste(pb, (0, h // 2))
    draw = ImageDraw.Draw(comp)
    f = load_font(18, bold=True)
    draw.rectangle([0, h // 2 - 2, w, h // 2 + 2], fill="#ff4fa3")
    draw.text((14, 10), "eye_height = 0.45 (stretched)", fill="#ffe066", font=f)
    draw.text((14, h // 2 + 12), "eye_height = 1.95 (un-stretched)", fill="#66e0ff", font=f)
    comp.save(out_png)


def make_sbs(ref_path: Path, ours_path: Path, out_path: Path, title: str, subtitle: str,
             left_label: str = "Original console", right_label: str = "Our Rebuild (main d8c2930)") -> None:
    pw = 800
    ph = 450
    hdr = 94
    ftr = 44
    canvas = Image.new("RGB", (pw * 2, hdr + ph + ftr), "#12151a")
    draw = ImageDraw.Draw(canvas)
    t_font = load_font(25, bold=True)
    s_font = load_font(17, bold=False)
    l_font = load_font(18, bold=True)
    while draw.textlength(title, font=t_font) > pw * 2 - 48:
        title = title[:-2] + "…"
    draw.text((pw, 26), title, font=t_font, fill="#ffffff", anchor="mm")
    draw.text((pw, 56), subtitle, font=s_font, fill="#ffd166", anchor="mm")
    for x, path, lbl in [(0, ref_path, left_label), (pw, ours_path, right_label)]:
        draw.text((x + pw // 2, hdr - 15), lbl, font=l_font, fill="#c4cbd6", anchor="mm")
        with Image.open(path) as im:
            panel = ImageOps.pad(im.convert("RGB"), (pw, ph), Image.Resampling.LANCZOS, color="#000000")
        canvas.paste(panel, (x, hdr))
    draw.rectangle([pw - 1, hdr, pw + 1, hdr + ph], fill="#2d3440")
    draw.text((pw, hdr + ph + 22), "Plastic Dojo Replay QA Judge (Helium) — side-by-side reference comparison",
              font=load_font(14), fill="#8b95a5", anchor="mm")
    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path, format="PNG")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ours-dir", type=Path, required=True)
    parser.add_argument("--out-dir", type=Path, default=Path("/workspace/plastic-dojo-rebuild/compare/qa-helium"))
    args = parser.parse_args()
    args.out_dir.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory(prefix="qa-helium-ref-") as tmp:
        tdir = Path(tmp)
        st1_ours = tdir / "08_st1_composite.png"
        make_st1_composite(
            args.ours_dir / "08a_st1_glade_low.png",
            args.ours_dir / "08b_st1_glade_high.png",
            st1_ours,
        )

        # (out_name, ref_spec, ours_file, title, subtitle)
        items = [
            ("01_ui1_challenges_highlight.png",
             ("file", REPO_ROOT / "research/spec/frames/ui/13-challenges.jpg"),
             args.ours_dir / "01_ui1_challenges.png",
             "#1 [CRITICAL · UI-1 · REFERENCE] Challenges Menu Highlight Invisible",
             "Reference: solid hot-pink strip on focused row | Ours: Rect2(0,540,283,48) outside 448x328 start.png"),
            ("02_bug_survival_bot_crash.png",
             ("vid", REF_ROOT / "videos/Q6nyGszGClM.mp4", 69.60),
             args.ours_dir / "02_bug_survival_bot.png",
             "#2 [CRITICAL · BUG-SURV · LIVE] Survival Bot Crashes in BotWorld.snapshot",
             "glade_match.gd:523 passes untyped [] -> SCRIPT ERROR every bot tick; Survival enemy freezes"),
            ("03_cb1_combo_branching.png",
             ("vid", REF_ROOT / "videos/8KPS4mBRsH4.mp4", 182.25),
             args.ours_dir / "03_cb1_combo_branch.png",
             "#3 [CRITICAL · CB-1 · REFERENCE] Combo Branching Ignores Follow-Up Buttons",
             "Reference: 6 named strings (P-K Lob, K-K-P Plastic Ram...) | Ours: opener-only STRING_A / STRING_B"),
            ("04_cb3_mash_buffer.png",
             ("vid", REF_ROOT / "videos_motion_v2/KYnpr34hca0.mp4", 18.05),
             args.ours_dir / "04_cb3_mash_chain.png",
             "#4 [CRITICAL · CB-3 · REFERENCE] 3 F60 Button Mashing Chains Full 3-Hit Combo",
             "Reference: mashing breaks combos (Bahamut) | Ours: 3/3 hits [5.0, 26.5, 46.0]; startup presses dropped"),
            ("05_gr1_grab_anchor_stretch.png",
             ("vid", REF_ROOT / "videos/rACwTMDssIE.mp4", 89.87),
             args.ours_dir / "05_gr1_grab_stretch.png",
             "#5 [CRITICAL · GR-1 · REFERENCE] Dual-Anchor Grab Stretch & No Solver Joint",
             "Reference: tight head+belt grip | Ours: PD pull, max stretch 1.55m, joint=false, overhead freezes limbs"),
            ("06_sp2_spam_vs_master_bao.png",
             ("vid", REF_ROOT / "videos/rACwTMDssIE.mp4", 191.20),
             args.ours_dir / "06_sp2_spam_vs_tang.png",
             "#6 [CRITICAL · SP-2 · PROTOTYPE] Button Spam Crushes Master Bao Bot",
             "Prototype: 0.0-0.35s guard reaction | Ours: Master Bao blocked 4/41 (~9.8%); forced 0.30s re-guard gap"),
            ("07_ft1_one_way_deck_tunnel.png",
             ("vid", REF_ROOT / "videos_motion_v2/qDTqTf1FLE8.mp4", 45.90),
             args.ours_dir / "07_ft1_deck_tunnel.png",
             "#7 [CRITICAL · FT-1 · BORROWED-FITS] Zero-Thickness One-Way Deck Tunneling",
             "Glade/City Park/Windmill/Lion/Whale decks: ConcavePolygonShape3D tunnels at 10-30 m/s"),
            ("08_st1_glade_left_platform_stretch.png",
             ("vid", REF_ROOT / "videos/4FBm7_KmQbI.mp4", 100.00),
             st1_ours,
             "#8 [CRITICAL · ST-1 · BORROWED-FITS] Glade Left Platform Camera-Height Stretch",
             "glade_stage.gd vertex() shifts LowerDeck X by CAMERA_POSITION_WORLD.y (~0.27m vs static collider)"),
            ("09_sp1_guard_dropped_hitstun.png",
             ("vid", REF_ROOT / "videos/rACwTMDssIE.mp4", 191.05),
             args.ours_dir / "09_sp1_guard_dropped.png",
             "#9 [CRITICAL · SP-1 · BORROWED-FITS] Guard Input Discarded During Hitstun",
             "Confirm vs reference footage (Review 76) | Ours: guard_raised=false on light & heavy_stagger hitstun"),
            ("10_gr5_early_grab_escape.png",
             ("vid", REF_ROOT / "videos/Q6nyGszGClM.mp4", 70.00),
             args.ours_dir / "10_gr5_early_escape.png",
             "#10 [CRITICAL · GR-5 · PROTOTYPE] Grab Escape Has Zero Initial Lockout",
             "Prototype: GrabbedInitialEscapeTimer=0.33s | Ours: 4 spam presses escape in 0.200s"),
        ]

        saved_paths = []
        for idx, (out_name, ref_spec, ours_path, title, subtitle) in enumerate(items, 1):
            if ref_spec[0] == "file":
                ref_png = ref_spec[1]
            else:
                ref_png = tdir / f"ref_{idx:02d}.png"
                extract_frame(ref_spec[1], ref_spec[2], ref_png)
            out_path = args.out_dir / out_name
            make_sbs(ref_png, ours_path, out_path, title, subtitle)
            saved_paths.append(out_path)
            print(f"OK {out_path.name} ({out_path.stat().st_size:,} bytes)")

        # Build 2x5 contact sheet summary_top10.png
        tw, th = 640, 235
        sheet = Image.new("RGB", (tw * 2, th * 5), "#0d1015")
        for i, p in enumerate(saved_paths):
            with Image.open(p) as im:
                tile = ImageOps.pad(im.convert("RGB"), (tw, th), Image.Resampling.LANCZOS, color="#0d1015")
            sheet.paste(tile, ((i % 2) * tw, (i // 2) * th))
        sheet_path = args.out_dir / "summary_top10.png"
        sheet.save(sheet_path, format="PNG")
        print(f"OK {sheet_path.name} ({sheet_path.stat().st_size:,} bytes)")


if __name__ == "__main__":
    main()
