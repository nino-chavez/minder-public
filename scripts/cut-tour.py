#!/usr/bin/env python3
"""Cuts .artifacts/tour/master.mp4 into delivery files using marks.txt.

  appstore-preview-6.9in.mp4  886x1920 H.264, 30 fps, silent AAC track, 15-30 s
  social-1080x1920.mp4        vertical, caption band above the phone screen
  web-loop.mp4                muted, smaller, for the marketing site

Captions are PNGs drawn with Pillow because this machine's ffmpeg has no
drawtext. Caption copy is a draft for review, not approved marketing copy.
"""
import subprocess, sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / ".artifacts" / "tour"
CAPTIONS = {  # mark -> caption shown from that mark until the next one
    "beat1-glance": "See what's happening now,\nand what's next.",
    "beat2-details": "One tap for everything\nabout it.",
    "beat3-attention": "You decide what leads your day.\nUndo anytime.",
}
IVORY, INK = (247, 243, 238), (43, 39, 56)

def run(*args):
    subprocess.run(args, check=True, capture_output=True)

def marks():
    rows = [line.split() for line in (OUT / "marks.txt").read_text().splitlines() if line.strip()]
    return {name: float(t) for name, t in rows}

def font(size):
    for path in ["/System/Library/Fonts/SFNSRounded.ttf", "/System/Library/Fonts/SFNS.ttf",
                 "/System/Library/Fonts/Supplemental/Arial Bold.ttf"]:
        try:
            return ImageFont.truetype(path, size)
        except OSError:
            continue
    return ImageFont.load_default()

def caption_png(text, path, width=1080, height=330):
    img = Image.new("RGBA", (width, height), IVORY + (255,))
    draw = ImageDraw.Draw(img)
    f = font(62)
    box = draw.multiline_textbbox((0, 0), text, font=f, spacing=14, align="center")
    x = (width - (box[2] - box[0])) / 2
    y = (height - (box[3] - box[1])) / 2 + 20
    draw.multiline_text((x, y), text, font=f, fill=INK, spacing=14, align="center")
    img.save(path)

def main():
    m = marks()
    start = max(0.0, m["beat1-glance"] - 0.4)
    end = m["end"]
    duration = end - start
    if not 15 <= duration <= 30:
        sys.exit(f"cut is {duration:.1f}s; App Store previews must be 15-30 s")
    master = OUT / "master.mp4"
    silent = ["-f", "lavfi", "-i", "anullsrc=channel_layout=stereo:sample_rate=44100"]

    # App Store: scale to 886 wide, crop to exactly 1920 tall, 30 fps.
    run("ffmpeg", "-y", "-ss", f"{start:.2f}", "-i", str(master), *silent, "-t", f"{duration:.2f}",
        "-vf", "scale=886:-2,crop=886:1920,fps=30,format=yuv420p",
        "-map", "0:v", "-map", "1:a", "-shortest", "-c:v", "libx264", "-profile:v", "high",
        "-b:v", "10M", "-c:a", "aac", "-b:a", "256k", str(OUT / "appstore-preview-6.9in.mp4"))

    # Social: caption band on top, phone screen below on ivory.
    order = [k for k in CAPTIONS if k in m]
    inputs, filters, last = [], [], "base"
    filters.append("[0:v]scale=-2:1560,fps=30[phone]")
    filters.append(f"color=c=0x{''.join(f'{c:02x}' for c in IVORY)}:s=1080x1920:d={duration:.2f}[bg]")
    filters.append("[bg][phone]overlay=(W-w)/2:350[base]")
    for i, key in enumerate(order):
        png = OUT / f"caption-{i+1}.png"
        caption_png(CAPTIONS[key], png)
        inputs += ["-i", str(png)]
        t0 = m[key] - start
        t1 = (m[order[i + 1]] - start) if i + 1 < len(order) else duration
        filters.append(f"[{last}][{i+1}:v]overlay=0:0:enable='between(t,{t0:.2f},{t1:.2f})'[v{i}]")
        last = f"v{i}"
    run("ffmpeg", "-y", "-ss", f"{start:.2f}", "-i", str(master), *inputs, "-t", f"{duration:.2f}", "-r", "30",
        "-filter_complex", ";".join(filters), "-map", f"[{last}]", "-an",
        "-c:v", "libx264", "-pix_fmt", "yuv420p", "-b:v", "8M", str(OUT / "social-1080x1920.mp4"))

    # Web: muted, 720 tall, small file.
    run("ffmpeg", "-y", "-ss", f"{start:.2f}", "-i", str(master), "-t", f"{duration:.2f}",
        "-vf", "scale=-2:1280,fps=30,format=yuv420p", "-an", "-c:v", "libx264", "-crf", "28",
        "-movflags", "+faststart", str(OUT / "web-loop.mp4"))
    print(f"cut {start:.2f}-{end:.2f} ({duration:.1f}s)")

if __name__ == "__main__":
    main()
