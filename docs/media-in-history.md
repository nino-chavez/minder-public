# Review media lives in Git history

The owner set a rule for every repository on 2026-12-01: keep only media that the product, a test
or a page loads. Review captures are evidence of past work. They stay in Git history and leave
the current tree.

Minder has its own rule that comes first. [Evidence retention](evidence-retention.md) keeps a
committed receipt for every claim in the [requirements ledger](requirements-traceability.md).
So this repository applies the owner's rule only to captures that no ledger receipt reaches.

## What left the tree on 2026-12-01

The last commit that holds every file below is `9a4eb1bb`.

| Folder | Files | MiB |
|---|---|---|
| `docs/evidence/screen-reviews` (that morning, pull request 62) | 94 | 21.8 |
| `docs/evidence/captures/site-launch-2026-09-24` | 18 | 3.53 |
| `docs/evidence/captures/marketing-video-2026-09-24` | 19 | 0.80 |
| `docs/evidence/screenshots` (nine of the eleven `ipad-adaptive-*` screenshots) | 9 | 8.14 |
| Total of the second pass (every row but the first) | 46 | 12.47 |

No file anywhere in the repository names one of those 46 files. Both capture folders held
nothing but captures, so the folders are gone too.

- `docs/evidence/screen-reviews/site-launch-2026-09-24.md` names the `site-launch-2026-09-24`
  folder. Its verdict is accept-with-notes.
- `docs/evidence/screen-reviews/marketing-video-2026-09-24.md` describes the 19 video frames by
  cut and time (for example "social-04 (9.4s)"). Its verdict is accept-with-notes.

Both records are unchanged, and their captures resolve at `9a4eb1bb`.

## What stayed, and why

129 images and recordings stay under `docs/evidence`, `docs/design/concepts` and `docs/release`
(46.9 MiB).

- 56 files that a living document names, or that a record linked from one cites by file name
  (22.6 MiB). The living documents that do so are `docs/requirements-traceability.md`,
  `DIRECTION.md`, `METHODOLOGY-AMENDMENTS.md`, `docs/design/marquee-harvest.md` and
  `docs/implementation-handoff.md`. These include all nine captures under
  `docs/evidence/trusted-day` and 15 of the 16 files left in `docs/evidence/screenshots`. The
  two `ipad-adaptive-physical-*` screenshots that device receipts cite are among them.
- 28 files in seven folders that such a record points at by folder or by frame number, not by
  file name (15.8 MiB): `captures/harvest-102-mirroring`, `captures/card-refit-2026-09-23`,
  `captures/up-next-swipe-2026-09-23`, and under `screen-reviews/captures` the folders
  `build13-physical`, `first-empty-day-physical`, `prior-art-2026-09-01` and
  `reference-2026-09-01`. A loose reference cannot be checked file by file, so the whole folder
  stays.
- The 8 App Store screenshots in `docs/release/app-store-assets` (3.4 MiB). They are the
  published listing.
- The 6 frames in `docs/evidence/captures/marketing-video-pilot-2026-09-30` (0.3 MiB). Their
  review says Nino's acceptance and publication are still pending.
- 30 concept renders in `docs/design/concepts` (4.8 MiB). This pass did not assess them. The
  two briefs in `docs/design/briefs` point into those folders, and `DIRECTION.md` names the
  folder.
- `docs/evidence/screenshots/comparable-macos-obsidian-synthetic-note.png` (0.1 MiB). A research
  record cites it, and a synthesis record cites that one.

Media outside those three folders was not in scope: `video/`, `apps/marketing/public`, the app
icon and the iOS asset catalog are product sources.

## Getting a file back

To read one file, run `git show 9a4eb1bb:<path> > <file>`. To look at a whole folder, run
`git checkout 9a4eb1bb -- <folder>`, and undo it afterwards with
`git restore --staged --worktree <folder>`. Do not commit the restored files.

## New captures

Keep the captures of a review that is still open. When it closes, the frames that a
ledger-linked record cites are receipts under Evidence retention. The others can leave in the
change that closes the review.
