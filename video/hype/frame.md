# frame.md — Minder social hype

Design truth for every composition in this project. Values come from the product, not
from memory. Colors are read from `ios/Minder/Minder/Assets.xcassets` by
`scripts/tour/brand-tokens.py` (light appearance, 2026-09-23). Re-run it before a build; if
the output differs from this table, the asset catalog wins.

## Palette by role

| Role | Token | Hex | Source |
|---|---|---|---|
| Background | `--minder-canvas` | #f8f5ef | MinderCanvas.colorset |
| Surface (screen frame, cards) | `--minder-surface` | #fffdf8 | MinderSurface.colorset |
| Foreground text | `--minder-ink` | #211e2d | MinderInk.colorset |
| Secondary text | `--minder-secondary-ink` | #59536b | MinderSecondaryInk.colorset |
| Accent (focal word, ripple, progress) | `--minder-violet` | #4d465f | MinderViolet.colorset |
| Accent tint | `--minder-violet-soft` | #eae5f2 | MinderVioletSoft.colorset |
| Highlight, one use max per frame | `--minder-gold` | #a56f18 | MinderGold.colorset |
| Hairlines | `--minder-divider` | #d5ceda | MinderDivider.colorset |

Two-color discipline: ink on canvas, with violet as the only accent. Gold appears only
where the app itself shows it (the Informational swipe action).

## Type

- **Display and body: Nunito** (bundled in `assets/fonts/Nunito.ttf`, SIL Open Font License in `assets/fonts/OFL.txt`; 900 for headlines, 700 for secondary lines).
  Why not the app's face: the app uses SF Pro Rounded, Apple's system font, which is
  licensed for Apple-platform UI mockups and does not render in distributed builds. Nunito is
  the closest rounded face HyperFrames bundles. The typography guide lists it as a generic
  pick; brand match with the footage is the deciding reason here.
- In-feed sizes: headlines ≥ 90 px (target 120–150 px at 1080 wide), secondary ≥ 44 px.
- Tight tracking on display (−0.02em); line-height 1.0 for stacked headlines.

## Shapes and depth

- Screen frame: radius 64 px at 1080 wide (matches an iPhone corner at this scale);
  1 px `--minder-divider` hairline; shadow `0 40px 90px rgba(33,30,45,.18)`.
- Tap ripple: 6 px `--minder-violet` ring, expands 0.5→1.3×, fades on a sine.

## Motion vocabulary

- Entrances: rise 40 px + fade, 0.45 s, `power3.out`. Word slams: scale 1.12→1, 0.28 s, `back.out(2)`.
- Punch-in: to the hotspot, 0.5 s, `power2.inOut`; hold; return 0.4 s.
- Headline swaps: out up 24 px, 0.2 s; in from below, 0.35 s.
- Seams: hard cuts on music beats; one crossfade into the outro. Direction rule: content
  exits upward.

## Bans

- No drawn or rebuilt app UI. Every screen is the recorded footage.
- No glow, no gradients on type, no stock imagery, no emoji in overlay type.
- No slideshow: the phone persists from Frame 2 through Frame 5 as the hero prop.
- No screensaver motion: every move either reveals the app or lands a line.
- App Store variant: nothing that isn't app footage except text overlays.
