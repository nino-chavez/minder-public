---
workflow: general-video
flow: automation
storyboard: yes
message: "See what is next, then make one reversible change."
destination: social-vertical
aspect: 1080x1920
language: en
audience: busy parents and professionals scrolling social
length: 16.73s
angle: show-it-as-is
---

## Intent

A silent local social/help draft for Minder built from its own screen recording. It begins
with Today’s Right Now and Up Next cards, then shows activity details and a reversible
attention change with Undo. Every frame keeps the visible `Sample day · fictional details`
disclosure; captions describe only what the footage shows.

## Assets

- `assets/clips/f2.mp4` through `f5.mp4` — committed clips prepared by Render Kit.
- `assets/clips/clips.json` — actual segment timing and original logical capture space.
- `assets/app-icon.png` — existing Minder app icon.
- `assets/fonts/Nunito.ttf` and `OFL.txt` — bundled original rounded typeface and license.
- The original `.artifacts/tour/master.mp4` and walkthrough manifest are absent in this
  checkout. This pilot exercises reuse of the existing prepared clips; it does not recapture
  or re-cut them. Current release parity is unverified.

## Customizations

- Audio: none. This pilot is deliberately silent.
- Scope: local social/help review only. It is not an App Store preview, paid media, or a publish-ready recipe.

## Notes

- Design truth: Minder colors from the asset catalog (`../../scripts/tour/brand-tokens.py` prints them as CSS variables). Type is rounded, like the app.
- Governed by ../../standards/asset-render-standard.md: Nino approves every asset; only the fictional sample day appears; every caption must be something the footage shows.
- The original hook, music bed, and brand outro remain in the project as unused source. The
  pilot reuses frames 2–5 only, with a 1.5-second hold of the real restored state and is a draft until Nino accepts normal-speed playback.
