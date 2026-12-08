# Minder

Minder is an iPhone-first everyday planner. Today shows what is happening now and what comes
next. It also shows the details needed to carry it out: where to go, when to leave, what to
bring, and who is involved. It reads calendars you select without changing them, and keeps its own
activities, tasks, notes and reminders.

Minder is on the [App Store](https://apps.apple.com/us/app/minder-your-day/id6803974428).

## What is in this repository

| Path | What it holds |
|---|---|
| `ios/Minder` | The SwiftUI app, its Share extension and Home Screen widget, and their tests |
| `apps/marketing` | The marketing site (Astro) |
| `apps/portal` | The project portal and the early web prototype (Astro) |
| `packages` | Shared design tokens and UI components for the two web apps |
| `docs`, `decisions`, `research` | Requirements, design direction, decision records and research |
| `video` | HyperFrames sources for the launch videos |

`docs/product-requirements.md` is the place to start reading about the product.

## Build the iOS app

You need Xcode 26 or later. Open `ios/Minder/Minder.xcodeproj`, choose your own development
team under Signing & Capabilities, and run the `Minder` scheme.

The development team is blank in this repository. To build for the simulator without signing:

```bash
cd ios/Minder && xcodebuild -scheme Minder -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

The export option files use `YOUR_TEAM_ID` as a placeholder. The bundle identifiers and app
group are the published app's; change them to your own before signing.

## Build the web apps

```bash
npm ci
```

```bash
npm run build && npm run build:marketing
```

## What this copy leaves out

This repository was made from the private working repository's files on 2026-12-08. It has
none of that history. It leaves out:

- device test records, screen captures and audit logs. They held personal device and
  account details;
- the original pilot user's feedback records and notes. She appears here under the name
  Harper, and other testers as Tester A and Tester B;
- the agent tooling under `.claude/`;
- the launch-video music beds, which are not ours to redistribute. The two video projects
  need your own music to render.

Some documents and code comments still cite files under `docs/evidence/` that are not here.
