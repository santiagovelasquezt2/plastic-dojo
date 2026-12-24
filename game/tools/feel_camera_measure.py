#!/usr/bin/env python3
"""Measure camera zoom, pan and fighter framing in reference footage.

Per consecutive decoded pair, track static scenery with pyramidal
Lucas-Kanade flow and fit a RANSAC similarity (scale + translation, no
rotation). Fighters are a minority of features and fall out as outliers.
Accumulate the inverse transforms so every frame maps into the first
frame's pixels (the "world" plane of the shot). A large outlier ratio or a
failed fit marks a cut, which starts a new segment.

Fighter extent: warp the previous picture into the current one, take the
absolute difference and OR it over a short window. The outer box of the
surviving components approximates the bounding box of all moving bodies.
That is noisy for individual frames, so downstream analysis uses medians.

Output JSON rows: frame, pts, seg, S (zoom relative to segment start,
>1 = closer), cx, cy (camera centre in segment-start pixels), and the
normalised foreground box [l, r, t, b] margins or null.

Usage: feel_camera_measure.py VIDEO START_S SECONDS OUT.json
       [--roi x,y,w,h] [--hud-top 0.16] [--hud-bottom 0.1]
"""
import argparse
import json
import math

import cv2
import numpy as np


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("video")
    ap.add_argument("start", type=float)
    ap.add_argument("seconds", type=float)
    ap.add_argument("out")
    ap.add_argument("--roi", default="")
    ap.add_argument("--hud-top", type=float, default=0.16)
    ap.add_argument("--hud-bottom", type=float, default=0.10)
    ap.add_argument("--work-width", type=int, default=640)
    ap.add_argument("--dump", default="", help="write every Nth frame here as JPEG (dir:N)")
    args = ap.parse_args()

    cap = cv2.VideoCapture(args.video)
    fps = cap.get(cv2.CAP_PROP_FPS)
    cap.set(cv2.CAP_PROP_POS_MSEC, args.start * 1000.0)
    total = int(round(args.seconds * fps))
    roi = [int(v) for v in args.roi.split(",")] if args.roi else None

    rows = []
    prev = None
    seg = 0
    M = np.eye(3)  # current picture -> segment-start picture
    window = []
    dump_dir, dump_every = (args.dump.split(":") + ["0"])[:2] if args.dump else ("", "0")
    dump_every = int(dump_every)
    for i in range(total):
        ok, frame = cap.read()
        if not ok:
            break
        pts = cap.get(cv2.CAP_PROP_POS_MSEC) / 1000.0
        if roi:
            x, y, w, h = roi
            frame = frame[y:y + h, x:x + w]
        h0, w0 = frame.shape[:2]
        scale = args.work_width / w0
        small = cv2.resize(frame, (args.work_width, int(round(h0 * scale))), interpolation=cv2.INTER_AREA)
        if dump_every and i % dump_every == 0:
            cv2.imwrite(f"{dump_dir}/f{i:05d}.jpg", small, [cv2.IMWRITE_JPEG_QUALITY, 85])
        gray = cv2.cvtColor(small, cv2.COLOR_BGR2GRAY)
        H, W = gray.shape
        # Live-play flag: the saturated P1 health bar under the top-left
        # name plate. Winner, pause and menu screens hide or recolour it.
        hsv = cv2.cvtColor(small[int(H * .028):int(H * .047) + 1, int(W * .03):int(W * .11)], cv2.COLOR_BGR2HSV)
        hud = float(np.mean((hsv[..., 1] > 90) & (hsv[..., 2] > 140)))
        mask = np.zeros_like(gray)
        mask[int(H * args.hud_top):int(H * (1 - args.hud_bottom)), 4:W - 4] = 255
        fg_box = None
        cut = False
        if prev is not None:
            p0 = cv2.goodFeaturesToTrack(prev, 400, 0.01, 8, mask=mask)
            A = None
            inl = 0
            if p0 is not None and len(p0) >= 20:
                p1, st, _ = cv2.calcOpticalFlowPyrLK(prev, gray, p0, None, winSize=(21, 21), maxLevel=3)
                good = st.reshape(-1) == 1
                if good.sum() >= 20:
                    A, inliers = cv2.estimateAffinePartial2D(
                        p0[good], p1[good], method=cv2.RANSAC, ransacReprojThreshold=1.5,
                        maxIters=4000, confidence=0.995)
                    inl = int(inliers.sum()) if inliers is not None else 0
                    if A is not None and inl < max(15, 0.35 * good.sum()):
                        A = None
            if A is None:
                cut = True
            else:
                s = math.hypot(A[0, 0], A[1, 0])
                if abs(s - 1) > 0.08 or abs(A[0, 2]) > 60 or abs(A[1, 2]) > 60:
                    cut = True
            if cut:
                seg += 1
                M = np.eye(3)
                window = []
            else:
                # Remove rotation: keep isotropic scale and translation only.
                s = math.hypot(A[0, 0], A[1, 0])
                A3 = np.array([[s, 0, A[0, 2]], [0, s, A[1, 2]], [0, 0, 1]])
                M = M @ np.linalg.inv(A3)
                warped = cv2.warpAffine(prev, A3[:2], (W, H), flags=cv2.INTER_LINEAR,
                                        borderMode=cv2.BORDER_REPLICATE)
                diff = cv2.absdiff(gray, warped)
                diff = cv2.GaussianBlur(diff, (5, 5), 0)
                _, fg = cv2.threshold(diff, 22, 255, cv2.THRESH_BINARY)
                fg[mask == 0] = 0
                window.append(fg)
                window = window[-6:]
                acc = np.zeros_like(fg)
                for f in window:
                    acc |= f
                acc = cv2.morphologyEx(acc, cv2.MORPH_CLOSE, np.ones((9, 9), np.uint8))
                n, _, stats, _ = cv2.connectedComponentsWithStats(acc)
                boxes = [stats[k] for k in range(1, n) if stats[k][4] > 0.0015 * W * H]
                if boxes:
                    l = min(b[0] for b in boxes)
                    r = max(b[0] + b[2] for b in boxes)
                    t = min(b[1] for b in boxes)
                    bt = max(b[1] + b[3] for b in boxes)
                    fg_box = [l / W, 1 - r / W, t / H, 1 - bt / H]
        S = 1.0 / math.sqrt(abs(np.linalg.det(M[:2, :2])))
        c = M @ np.array([W / 2, H / 2, 1])
        rows.append(dict(frame=i, pts=round(pts, 6), seg=seg, S=round(S, 5), hud=round(hud, 3),
                         cx=round(float(c[0]), 3), cy=round(float(c[1]), 3),
                         fg=[round(v, 4) for v in fg_box] if fg_box else None))
        prev = gray
    json.dump(dict(video=args.video, fps=fps, start=args.start, work_width=args.work_width,
                   rows=rows), open(args.out, "w"))
    print(f"{len(rows)} frames, {seg + 1} segments -> {args.out}")


if __name__ == "__main__":
    main()
