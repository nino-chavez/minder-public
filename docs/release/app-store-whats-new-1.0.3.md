# Minder 1.0.3 (41) — App Store submission packet

Status: not used. 1.0.3 (41) was submitted on 2026-09-24 at 16:04 UTC with different What's New text, before this draft was written, and released that day at 19:45 UTC ([E-APP-STORE-SUBMISSION-103](../evidence/app-store-submission-1.0.3-2026-09-24.json), [E-APP-STORE-RELEASE-103](../evidence/app-store-release-1.0.3-2026-09-25.json), which records the live text). The rest of this packet is the original draft for build **1.0.3 (41)**, archived and uploaded from `main` at product source `68464b8b` ([E-TF-41](../evidence/testflight-build-41-2026-09-24.json)). Its traceability table still maps what build 41 contains.

**Build 41 or a rebuild.** Build 41 still has the defect where a vertical flick that starts on a Today card does not scroll the day. `2ab8161` (#50) fixes it after build 41, and the handoff asks Nino to choose between build 41 and a new build that includes it. For a new build, redo this packet's build number, receipt, and traceability table, and consider a bullet for the fix.

Audience: Nino, at his Mac with App Store Connect open, doing the unchecked checklist item "Create 1.0.3 in App Store Connect with the new screenshots, the App Store preview, What's New, and build 41" ([app-store-submission-checklist.md](app-store-submission-checklist.md)). Second reader: whoever writes the submission receipt afterward.

## Paste-ready What's New

Source: 1.0.2's own What's New ([E-APP-STORE-SUBMISSION-102](../evidence/app-store-submission-1.0.2-2026-09-23.json) `versionMetadata.whatsNew`) is the tonal model. `docs/release/app-store-listing-v1.md` does not record a field-level character limit for this box, and this session did not re-check Apple's current one — check the live counter in App Store Connect before saving.

```
- Open a meeting's details to join its video call or see it in your calendar app on the right day. Events with a street address also offer directions.
- Today's cards are lighter, with the one clear thing to do up front and everything else a tap away.
- Priority, Informational, and Hidden now show as a star, an outline star, or a crossed-out eye, and the menu explains what each one does.
- When you have back-to-back meetings, only the current one shows a solid Join or Directions button.
- Swipe an Up Next card, or use VoiceOver, to set it to Priority, Informational, or Hidden, the same as other cards.
- When a card combines matching calendar entries, VoiceOver can now reach the button that shows which entries, and which calendars, it combined.
- Trip details now name the airline or provider a trip came from.
- A trip with an end date before its start now says so plainly.
```

The first bullet is the corrected form of 1.0.2's own opening sentence. The live 1.0.2 listing reads "details to. join its video call or seeit" ([E-APP-STORE-RELEASE-102](../evidence/app-store-release-1.0.2-2026-09-24.json) `defectsInPublicListing`); the submitted draft did not have the typo. The underlying capability (Join, Open in Calendar, directions from a street address) is still present in build 41's source, so it is restated here rather than dropped — 1.0.2's release notes are frozen and cannot be edited, so 1.0.3 is the only way to fix the public copy.

1.0.2's notes also said "If you've set up Calendar status, your calendar sources are under the ••• menu." Do not carry that sentence over. Build 41 cannot show Sources on any install: nothing in it accepts the Calendar freshness policy, and a reference-clock defect would tear the projection down after each read ([ADR-0020](../../decisions/0020-calendar-freshness-policy-acceptance.md)). Both fixes come after build 41.

## Traceability

Merged PRs from the 1.0.2 source to build 41's product source, confirmed with `git log --oneline a825b14..68464b8b` and `git log --oneline eea9fc5..68464b8b --first-parent`. #31 (the leave-by line) is explicitly excluded from build 41 per `E-TF-41`'s `excludes`.

| Merged PR | Commit(s) | Bullet / disposition |
|---|---|---|
| #31 | — | Not in this build (`E-TF-41` excludes it: "#31 leave-by line"). |
| #34 | `f7f45b9`, `cd7d3ee` | Not user-visible (review-notes doc and a wording caveat). |
| #35 | `4689281` | Bullet 2 (lighter Today cards, one clear action). |
| #35 | `16007df` | Not a separate bullet — keeps Undo reachable in Details, a fix within the same change already reflected in bullet 2. |
| #35 | `d534bb2`, `e2475d4`, `60c71af` | Bullet 3 (attention icons read as stars; menu names what each option does). |
| #35 | `ce8f988` | Bullet 4 (one primary Join/Directions button when Right Now and Up Next would otherwise both show one). |
| #35 | `107cb5c`, `d42e09a` | Not user-visible (device-capture and cold-review docs only). |
| #36 | `7f7a00f` | Bullet 5 (Up Next attention by swipe or VoiceOver). |
| #37 | `53eb51e` | Not user-visible (test only: proves Save from an imported event never writes the event). |
| #38 | `e111e16` | Bullet 6, narrowed in review to what a Release build shows: the disclosure button moved outside the card's combined accessibility element so VoiceOver reaches it. The reviewed-together card the commit also names comes only from the trusted Day projection, which no Release build mounts (`docs/audits/2026-09-25-trusted-projection-reachability.md`); the flight and stay disclosure itself shipped in 1.0.2. |
| #38 | `7573723` | Bullet 7 (Trip details name the reviewed provider). |
| #38 | `6d0d636` | Bullet 8 (a Trip whose end is not after its start now says so). Its other two changes are copy corrections that announce no new behavior and are not listed: the Details sentence no longer says an imported event can be marked complete (the control itself left in 1.0 under ADR-0016), and the filter note names unscheduled activities. |
| #38 | `c9854dc`, `f7ebef0`, `088fc61`, `a42186e`, `52ee763`, `c5ab201` | Not user-visible (UI-test updates — `088fc61` is accessibility identifiers only, "nothing renders differently" — plus traceability/cold-review docs). |
| #39 | `fe777ec` | Not in the app (marketing video pipeline — tour capture, tutorial, social, App Store preview compositions under `video/`). |
| #40 | `68464b8` | Not in the app (swaps the marketing video's music track). |
| #41 | `34d53ca` | Not in the app (marketing site launch, `apps/marketing/`). |

## Promotional text to restore

1.0.1's promotional text did not carry over to 1.0.2's draft; Nino restored it verbatim before submitting ([E-APP-STORE-SUBMISSION-102](../evidence/app-store-submission-1.0.2-2026-09-23.json): "Restored verbatim from 1.0.1; it did not carry over to the new version."). The same reset is likely for 1.0.3's fresh version draft — check the field, and if it is blank or different, paste this exact text (opening confirmed by [E-APP-STORE-SUBMISSION-101](../evidence/app-store-submission-1.0.1-2026-09-22.json) `promotionalTextStarts`; full text from the [app-store-listing-v1.md](app-store-listing-v1.md) store-fields table):

```
Keep the details of your day close at hand. Add activities and tasks, review changes before saving, and see what comes next.
```

## App Store Connect steps, in order

1. **Create version 1.0.3.** On the Minder: Your Day (app id 6803974428) iOS App page, add version 1.0.3. Record: that the version now exists (for the submission receipt's `authenticatedCheck`).
2. **Confirm and select build 41.** `E-TF-41` has not observed App Store Connect processing; confirm 1.0.3 (41) shows processed before selecting it. Record: the processing state and App Store Connect build identifier in `selectedBuild`.
3. **Screenshots, 6.9" iPhone.** From `app-store-assets/iphone/`: `minder-v1-iphone-today-01-1320x2868.png`, `minder-v1-iphone-task-review-02-1320x2868.png`, and `minder-v1-iphone-activity-review-03-1320x2868.png` were recaptured for 1.0.3 in commit `d633b1b` and show the lighter Today cards. `minder-v1-iphone-shared-review-04-1320x2868.png` is unchanged from 1.0.2 — `d633b1b`'s own message says it "came out byte-identical," and the commit's diff stat does not touch that file. Record: which four files were attached.
4. **Screenshots, 13" iPad.** From `app-store-assets/ipad/`: all four files (`today-01`, `task-review-02`, `activity-review-03`, `shared-review-04`, each `2064x2752`) were recaptured in `d633b1b` — unlike the iPhone set, the iPad shared-review shot changed too. Record: which four files were attached.
5. **App Store preview.** What exists: composition source for an 886×1920, 15.23s App Store preview cut under `video/hype-appstore/` (built in PR #39, audio swapped in PR #40). It was cold-reviewed in [marketing-video-2026-09-24.md](../evidence/screen-reviews/marketing-video-2026-09-24.md) (`appstore-preview` section): verdict accept, with one "usable but weak" note (the "you decide what leads" claim is shown only as an after-the-fact toast, not the swipe itself). No rendered `.mp4`/`.mov` file is present in this repository — `video/hype-appstore/.gitignore` excludes `renders/` — so there is no exported file this document can point to; one would need to be produced (`npm run render` in `video/hype-appstore/`) or located first. No document states the preview is approved for App Store Connect upload; the cold review accepts its content, not its upload-readiness. Whether to render and upload it is Nino's call. Record: what, if anything, was uploaded.
6. **What's New.** Paste the block from the Paste-ready section above. Record: re-open the saved field (or re-read the version page) and diff it against the pasted text before moving on — 1.0.2's live listing silently dropped/mangled two words after submission ([E-APP-STORE-RELEASE-102](../evidence/app-store-release-1.0.2-2026-09-24.json)), so this check matters. Record the confirmed saved text in `versionMetadata.whatsNew`.
7. **Promotional text.** Paste the block from the Promotional text section above if the field is not already showing it. Record: confirm it still holds after navigating away and back (it silently reset once already, 1.0.1 to 1.0.2). Record in `versionMetadata.promotionalText`.
8. **Review notes.** Open [app-store-review-notes-v1.md](app-store-review-notes-v1.md), check its "Paste-ready notes (next submission)" block's first paragraph against the live field as that doc instructs, then paste the block into App Review Information > Notes. Record the pasted text in `versionMetadata.reviewNotesAndContact`.
9. **Release selection.** Confirm "Manually release this version," matching 1.0.1 and 1.0.2 ([E-APP-STORE-SUBMISSION-101](../evidence/app-store-submission-1.0.1-2026-09-22.json) `versionMetadataObserved`). Record the release, phased-release, and rating-reset choices in `versionMetadata`.
10. **Submit for review.** Record the submission id, `dateSubmittedLocal`, `submittedBy`, and `reviewStatus` ("Waiting for Review" is what 1.0.1 and 1.0.2 both showed at this point).

## The receipt to write after submission

Write `docs/evidence/app-store-submission-1.0.3-<date>.json`, following [E-APP-STORE-SUBMISSION-101](../evidence/app-store-submission-1.0.1-2026-09-22.json) and [E-APP-STORE-SUBMISSION-102](../evidence/app-store-submission-1.0.2-2026-09-23.json): `receiptSchemaVersion`, an `evidenceId` next in that sequence (e.g. `E-APP-STORE-SUBMISSION-103`), `capturedAt`, `app` (appId/name/bundleId/storefront, unchanged), `authenticatedCheck` (state, surface, result — an authenticated App Store Connect read, not this container, which has neither Xcode nor App Store Connect access), `submission` (submissionId, dateSubmittedLocal, submittedBy, item, reviewStatus), `selectedBuild` (shortVersion 1.0.3, buildNumber 41, archiveReceipt `E-TF-41`), `versionMetadata` (whatsNewSetBy, whatsNew, promotionalText, screenshots, reviewNotesAndContact, releaseSelection, phasedRelease, ratingReset), `openGaps`, and `claimBoundary`.

After Apple approves and Nino releases, write a second receipt, `docs/evidence/app-store-release-1.0.3-<date>.json`, following [E-APP-STORE-RELEASE-102](../evidence/app-store-release-1.0.2-2026-09-24.json): `build`, `submission` (cross-referencing the receipt above), `states`, `publicCheck` (the unauthenticated `itunes.apple.com/lookup` read), `defectsInPublicListing` (check specifically whether the live What's New matches what was pasted this time), `openGaps`, and `claimBoundary`. That later session, not this file, should also check off the 1.0.3 line in [app-store-submission-checklist.md](app-store-submission-checklist.md).

## What this file does not claim

No App Review outcome for 1.0.3 — it has not been submitted. No release date — release selection is manual, so approval alone will not publish it. No public 1.0.3 listing — as of this writing the live App Store still serves 1.0.2 ([E-APP-STORE-RELEASE-102](../evidence/app-store-release-1.0.2-2026-09-24.json)). No claim that the App Store preview video is ready to upload, only that its content was cold-reviewed and accepted. No re-verified Apple character limits, screenshot rules, or preview requirements beyond what the cited documents already record.
