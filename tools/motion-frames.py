#!/usr/bin/env python3
"""Measure motion in a simulator recording (scripts/record-motion.sh output).

    motion-frames.py changes <clip> <start> <end> [--crop W:H:X:Y] [--min 2]
        Times where the cropped region changes between 60 fps frames, with the
        mean per-pixel change. Finds when something moves and for how long.
    motion-frames.py edge <clip> <start> <end> [--row 1650]
        Per frame, the x of the first swipe-drawer pixel (the Informational
        action's amber) on one row: the drawer's open edge. '-' when closed.
    motion-frames.py strip <clip> <start> <end> <out.png> [--crop W:H:X:Y] [--cols 8]
        A contact sheet of consecutive 60 fps frames, each labeled in ms from
        the first, for looking at a transition frame by frame.

Times are seconds into the clip. simctl writes variable-rate video, so every
command resamples to 60 fps and seeks after the input; seeking before it
shifted times by about a second (2026-10-06). The default crop is the lower
part of an iPhone 17 Pro recording (1206 x 2622), where the Undo banner sits.
Needs ffmpeg, and ImageMagick's montage for `strip`.
"""
import argparse
import os
import subprocess
import tempfile

DEFAULT_CROP = "1206:1100:0:1450"


def frames(clip, start, end, filters, pix_fmt):
    return subprocess.run(
        ["ffmpeg", "-v", "error", "-i", clip, "-ss", str(start), "-t", str(end - start),
         "-vf", "fps=60," + filters, "-f", "rawvideo", "-pix_fmt", pix_fmt, "-"],
        capture_output=True, check=True,
    ).stdout


def changes(args):
    w, h = 120, 110
    raw = frames(args.clip, args.start, args.end, f"crop={args.crop},scale={w}:{h}", "gray")
    size = w * h
    prev = None
    for i in range(len(raw) // size):
        frame = raw[i * size:(i + 1) * size]
        if prev is not None:
            change = sum(abs(a - b) for a, b in zip(frame, prev)) / size
            if change >= args.min:
                print(f"{args.start + i / 60:.3f} {change:.1f}")
        prev = frame


def edge(args):
    width = int(subprocess.run(
        ["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=width",
         "-of", "csv=p=0", args.clip], capture_output=True, check=True, text=True).stdout)
    raw = frames(args.clip, args.start, args.end, f"crop={width}:2:0:{args.row}", "rgb24")
    stride = width * 3 * 2
    last = object()
    for i in range(len(raw) // stride):
        row = raw[i * stride:i * stride + width * 3]
        x = next((x for x in range(width)
                  if row[3 * x] > 140 and row[3 * x + 1] < 120 and row[3 * x + 2] < 60), None)
        if x != last:
            print(f"{args.start + i / 60:.3f} {'-' if x is None else x}")
            last = x


def strip(args):
    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run(
            ["ffmpeg", "-v", "error", "-i", args.clip, "-ss", str(args.start),
             "-t", str(args.end - args.start), "-vf", f"fps=60,crop={args.crop},scale=200:-2",
             os.path.join(tmp, "%04d.png")], check=True)
        names = sorted(os.listdir(tmp))
        cmd = ["montage"]
        for i, name in enumerate(names):
            cmd += ["-label", f"+{round(i * 1000 / 60)} ms", os.path.join(tmp, name)]
        cmd += ["-tile", f"{args.cols}x", "-geometry", "+2+2", "-pointsize", "12", args.out]
        subprocess.run(cmd, check=True)
        print(f"{len(names)} frames -> {args.out}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command", required=True)
    for name in ("changes", "edge", "strip"):
        p = sub.add_parser(name)
        p.add_argument("clip")
        p.add_argument("start", type=float)
        p.add_argument("end", type=float)
        if name == "strip":
            p.add_argument("out")
            p.add_argument("--cols", type=int, default=8)
        if name in ("changes", "strip"):
            p.add_argument("--crop", default=DEFAULT_CROP)
        if name == "changes":
            p.add_argument("--min", type=float, default=2)
        if name == "edge":
            p.add_argument("--row", type=int, default=1650)
    args = parser.parse_args()
    {"changes": changes, "edge": edge, "strip": strip}[args.command](args)


if __name__ == "__main__":
    main()
