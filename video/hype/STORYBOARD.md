---
format: 1080x1920
duration: 16.73s
message: "See what is next, then make one reversible change."
arc: Today → Later → Details → Attention change and Undo
audience: busy parents and professionals scrolling social
mode: automation
variants: "video-pilot-20260930 = Frames 2–5 only, silent, 1080x1920, 16.73 s"
---

## Video pilot — 2026-09-30

This local review draft reuses Frames 2–5. It removes the type-only hook, music bed, and
brand outro. The first visible beat is Today with Right Now and Up Next. The last visible
beat is the recorded swipe-driven attention change and its Undo control. Every frame carries
`Sample day · fictional details` outside the phone crop, including the detail-sheet crop.

This is not an approved recipe or publication asset. Nino must watch the final MP4 at normal
speed and a separate cold reviewer must review the rendered frames before either status changes.

## Current pilot timing

| Output time | What appears | Caption | Source |
|---|---|---|---|
| 0–3.63 s | Today, Right Now and Up Next | One glance. | f2.mp4 |
| 3.63–6.62 s | Scroll through the later day | Now. Next. Everything after. | f3.mp4 |
| 6.62–9.94 s | Info target and Activity details | Tap for details. | f4.mp4 |
| 9.94–15.23 s | Swipe, Informational, Undo and restoration | Make a change. Undo it. / Undo available. | f5.mp4 |
| 15.23–16.73 s | Real final-source frame, Gymnastics back in Up Next | Back in Up Next. | f5-restored.png |

The action beat holds the full phone to keep the activity and revealed action legible.
The detail caption names the view without promising that every field fits on screen.

## Original storyboard — retained history

The sections below describe the September 23 cut, not the current pilot. Actual source
segment times are in `assets/clips/clips.json`; the old master windows below are historical.

## Changes from v1

- Nino: "we didn't mention the app or product name anywhere." Added a "Minder" wordmark above the
  headline in frames 2-5 (app icon + name in the social cut; name only in the App Store cut,
  where only text overlays are allowed). The outro still carries the full lockup.

## Locked

Layout, copy and frame order confirmed by Nino on 2026-09-23 (storyboard.html v1). Built as
sub-compositions; the App Store variant is the sibling project ../hype-appstore (frames 2-5).
Music: Mixkit "Be Happy 2" by Michael Ramir C. (track 823, https://assets.mixkit.co/music/823/823.mp3),
under the Mixkit Stock Music Free License (https://mixkit.co/license/, read 2026-09-24): commercial use
on web and social platforms and in online ads, no attribution; not for broadcast, games, discs,
remixing into music, or registration with a rights service (Content ID). It replaced HeyGen catalog
track bgm_002 on 2026-09-24 because HeyGen's terms say nothing about using catalog tracks outside
HeyGen videos. The social bed starts at 53.87 s of the track, the stretch whose strong beats fall
within 50 ms of the cuts snapped to bgm_002's onsets: "day." 0.98, 2.29, 5.92, 8.91, 12.23, outro
17.29. Social 20.69 s; App Store 15.23 s from 56.16 s (the same stretch, from 2.29 s).

## Frame 1 — Your whole day.
- status: animated
- src: compositions/f1-hook.html
- duration: 2.2s
- transition_in: cut
- scene: Type-only hook on ivory. "Your whole" then "day." lands hard.
- blueprint: kinetic-type-beats
- appstore: exclude (no app footage)

Hook. Two words stack and snap in on the beat, then "day." lands heavy in ink on the canvas
color. There's no phone yet; the words promise it. Social only.

## Frame 2 — One glance.
- status: animated
- src: compositions/f2-glance.html
- duration: 3.8s
- transition_in: cut
- scene: Phone screen rises in (master 15.8–19.6 s); "One glance." above; soft push-in to Right Now and Up Next.
- blueprint: device-surface-showcase
- media: master.mp4 15.8–19.6
- caption: "One glance."

Product intro. The real Today screen (sample day) floats in a rounded screen frame with a
soft shadow. Camera pushes gently toward the Right Now and Up Next cards while the headline
settles above. This frame pays off the message.

## Frame 3 — Now. Next. Everything after.
- status: animated
- src: compositions/f3-later.html
- duration: 3.0s
- transition_in: cut
- scene: Scroll clip (master 19.8–22.8 s) reveals Later; three words tick in, one per beat.
- blueprint: fixed-anchor-cycle
- media: master.mp4 19.8–22.8
- caption: "Now. Next. Everything after."

Benefit. The screen stays anchored while the day scrolls under it. "Now." "Next."
"Everything after." cycle in the headline slot on three beats.

## Frame 4 — One tap. Every detail.
- status: animated
- src: compositions/f4-details.html
- duration: 3.6s
- transition_in: cut
- scene: Punch-in on the ⓘ button (hotspot), violet ripple on the tap, Details sheet opens (master 26.2–29.8 s).
- blueprint: device-surface-showcase
- rules: punch-in on hotspot (keyframes), tap ripple
- media: master.mp4 26.2–29.8
- hotspot: step-03 {x:363.5, y:647.2, w:45, h:45}
- caption: "One tap. Every detail."

Key feature. The camera punches in to the Up Next ⓘ (the manifest's step-03 rectangle),
a ripple marks the tap, and it pulls back as the Details sheet slides up.

## Frame 5 — You decide what leads.
- status: animated
- src: compositions/f5-control.html
- duration: 5.2s
- transition_in: cut
- scene: Swipe reveals Informational; tap; Undo banner; tap Undo (master 35.0–42.4 s at 1.4×). Two headlines.
- blueprint: device-surface-showcase
- rules: punch-in on hotspot, tap ripple, headline swap
- media: master.mp4 35.0–42.4, playback-rate 1.4
- hotspots: step-05 {x:252, y:518.3, w:84, h:185.3}; step-06 {x:44, y:846, w:172, h:44}
- captions: "You decide what leads." → "Undo anytime."

Key feature. The swipe drawer opens; a punch toward Informational and a ripple on the tap.
The headline swaps to "Undo anytime." as the banner appears, then a ripple on Undo. Sped up
1.4× so the beat reads as confident, not slow.

## Frame 6 — Minder
- status: animated
- src: compositions/f6-outro.html
- duration: 3.4s
- transition_in: crossfade
- scene: App icon springs in, "Minder" wordmark, the message line, "On the App Store".
- blueprint: logo-assemble-lockup
- appstore: exclude (brand card, not app footage)

Brand outro. The icon blooms on the canvas color, the wordmark and message resolve under it,
and "On the App Store" settles last. Social only.
