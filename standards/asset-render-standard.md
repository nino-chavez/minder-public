# Asset render standard — Minder

Governs rendered marketing and help assets made from Minder: App Store previews, social video,
website loops, and walkthrough tutorials. Adapted from render-kit's
`templates/asset-render-standard.template.md`. The machinery (`(a path in the author's private workspace)`
and the `(a path in the author's private workspace)` tier agents) finds this file by walking up from the working
directory.

## Render work is dispatched, not done inline

**Rule R-0.** An agent does not render assets in its own main loop. It reads this standard, names
the tier, and dispatches to the matching agent at `(a path in the author's private workspace)`.

**Check.** Mechanical for `render-kit` invocations: the hook denies the first inline run per session.
**Advisory for everything else here.** Minder also renders through its own scripts,
`scripts/record-tour.sh` (simulator recording) and `scripts/cut-tour.py` (ffmpeg cuts), plus
HyperFrames compositions. The hook does not recognize those, so R-0 is advisory for them.

## Tiers

**Rule R-1.** Route on **who or what catches a wrong answer**, never on the task's name.

| Who catches a wrong answer | Tier | Model |
|---|---|---|
| A mechanical gate: self-test, contract test, spec probe (`ffprobe` size, length, codec) | Mechanical | `haiku` |
| A gate exists, but the work is real editing | Standard | `sonnet` |
| A person judges it on appearance, or failure is silent | Judged | `opus` |

**Rule R-2.** A task takes the **highest** tier any row matches. Every Minder asset carries caption
or marketing copy, so a first render of any mode (tutorial, social hype, sizzle, App Store preview)
is Judged. Re-cutting an approved master to a new size, where `ffprobe` checks the result, is
Mechanical.

## Gates that run at every tier

**Rule R-3.** Tier changes the model. It changes nothing here.

0. **Rendering is not approval.** Nino approves every asset before it is posted, uploaded to App
   Store Connect, or placed on the website. A rendered file in `.artifacts/` is a draft.
1. **People.** Recordings use only the store-safe sample day (`-uiTestAppStoreDay`: "Your Day ·
   Sample day · fictional details"). Never record a real calendar, a real phone's screen, or real
   names. Captures from Nino's phone are review evidence, never marketing footage.
2. **Money.** No prices appear. Minder has none to show.
3. **Type and color.** Colors come from `ios/Minder/Minder/Assets.xcassets/Minder*.colorset` (Canvas,
   Surface, Ink, SecondaryInk, Violet, Gold, Rose). Type is the system rounded face the app uses.
   Nothing picks a palette freehand.
4. **Fact provenance.** Every on-screen claim in a caption must be something the recorded footage
   shows the app doing. No claims about features the recording does not contain.
5. **App Store previews.** Only video screen captures of the app itself (App Review Guideline
   2.3.4). Text overlays are allowed. 15–30 s, 886×1920 portrait for the 6.9" class, H.264 or
   ProRes 422 HQ, ≤500 MB, up to three per locale (App Store Connect app preview specifications,
   checked 2026-09-23).

**Check.**
- Gate 0: a named human, Nino. No machine checks it.
- Gate 1: machine-checked in part. `MarketingTourUITests` launches only with `-uiTestAppStoreDay`.
- Gate 2: not machine-checked.
- Gate 3: not machine-checked yet. The social cut reads its colors from the constants in
  `scripts/cut-tour.py`, which were copied by hand.
- Gate 4: checked by a cold reviewer against the frames.
- Gate 5: `scripts/cut-tour.py` exits if the cut falls outside 15–30 s, and an `ffprobe` of each
  output checks size and codec.

## Escalation

**Rule R-4.** A Mechanical or Standard dispatch stops and re-dispatches at Judged if a check fails
in a way it cannot localize in one edit, the task turns out to touch copy, or the output is headed
outside the repo.

## What would change this standard

- A machine check reading colors straight from the colorsets would make gate 3 mechanical.
- Apple changing its preview specifications would change gate 5. Re-check that page before each
  preview upload.
- Real-user footage, for example a testimonial, would need a consent rule under gate 1 before any
  such asset is made.
