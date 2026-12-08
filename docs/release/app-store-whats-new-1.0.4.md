# Minder 1.0.4 (42) — App Store submission packet

Status: draft, 2026-09-25; not pasted or submitted. Describes build **1.0.4 (42)**, archived and uploaded from `main` at `0f0d69eb` ([E-TF-42](../evidence/testflight-build-42-2026-09-25.json)). App Store Connect lists build 42 as valid, with internal TestFlight testing on.

**Decide this first: the Sources sheet.** 1.0.4 is the first build in which a connected calendar shows **Sources** under Today's ••• menu (#46). Every cold review of that sheet so far says revise ([sources-freshness-2026-09-25](../evidence/trusted-day/sources-freshness-2026-09-25.md)). Build 42 cannot ship without it. If Sources should wait, say so before creating the version, because a build without it means a new build.

Audience: Nino, with App Store Connect open, creating 1.0.4. Second reader: whoever writes the 1.0.4 submission receipt.

## Paste-ready What's New

The tonal model is 1.0.3's live text, recorded in [E-APP-STORE-RELEASE-103](../evidence/app-store-release-1.0.3-2026-09-25.json) under `publicCheck.releaseNotes`. It uses short bullets, one change each, and no internal names. Check the live counter in App Store Connect before saving. No field limit is recorded in this repo.

```
- With a calendar connected, Today's ••• menu shows Sources: each calendar Minder reads and when it last checked it. Calendars stay read-only.
- On iOS 18 and later, a vertical swipe that starts on the Up Next card scrolls your day again.
- The Open Today and Open All Sources shortcuts now work without any setup.
- Reset Minder data now removes everything Minder saved on this iPhone.
```

Why each bullet is worded as it is:

- **Sources:** the sheet shows each source's state in one line, such as "Current · checked 10:51 PM", and reads "Calendar · read-only" (#49). 1.0.2's notes announced Sources under ••• when no build could show it (#46). Do not carry over their "If you've set up Calendar status" sentence: nothing needs setting up since ADR-0020. Seen on the test iPhone 16 Pro, iOS 27.0, with build 42 from TestFlight ([E-DEVICE-29](../evidence/device-build-42-testflight-check-2026-09-25.json)).
- **Up Next swipe:** the fix (`2ab8161`, #50) replaces the card's drag gesture only on iOS 18 and later (`ActivitySwipeActionCard.swift`, `if #available(iOS 18.0, *)`). On iOS 17, which Minder still supports, the old `DragGesture(minimumDistance: 18)` remains. "Again" is accurate for Up Next: its drawer arrived in 1.0.3 (`7f7a00f`). The evidence is from the simulator only ([today-swipe-card-scroll-2026-09-25](../evidence/today-swipe-card-scroll-2026-09-25.md)). The device check could not test it, because iPhone Mirroring does not pass synthetic drags through as touches. It needs a finger on the phone.
- **Shortcuts:** before #48, every Trusted Day shortcut fell back to its manual message on any install without a saved Day view. #48 calls that "usually" the case, since no production control saves a Day view. The short titles are from `TrustedDayAppIntents.swift`. "Open Current Day View" is left out: until a view is saved, it opens All sources and says so. Open All Sources ran on the test iPhone with no saved Day view (E-DEVICE-29). One run showed two identical confirmations, the system's result card and Minder's own alert. That is a defect to fix in a later build, not a reason to drop the bullet.
- **Reset:** before #47, Reset Minder data skipped two of the fifteen saved model types. One is `ReviewedCalendarOrigin`, the route origins a person chose; the other is `TravelItineraryPersistenceRecord`, which has no production writer yet.

Left out on purpose:

- **The reviewed-together card.** 1.0.3's live notes already announce it, although no build through 1.0.3 draws it. 1.0.4 mounts the trusted view that can draw it. In the trusted view, `RelationshipPolicy.swift` can route exactly matching records `.together` with `review: false`, and `TodayTravelDuplicateResolver.swift` gives such a card the reviewed-together disclosure. Whether that happens on a real calendar, and whether "you reviewed together" describes it, is unverified: no device capture shows one. Do not announce it again until one does.
- **One flight on two calendars stays one row (#48).** 1.0.3 already showed one row. #48 keeps it that way under the trusted view, so users see no change.
- **#51 and #54.** These change tests and the launch order behind the UI-test readiness marker. Neither has a measured effect a person would notice.

## Traceability

The merged PRs between 1.0.3 (41)'s product source, `68464b8`, and 1.0.4 (42)'s, `0f0d69eb`, confirmed with `git log --first-parent --oneline 68464b8..0f0d69eb`:

| Merged PR | Bullet / disposition |
|---|---|
| #41 | Not in the app (marketing site launch, `apps/marketing/`). |
| #42 | Not in the app (1.0.3 version bump, screenshots, receipts). |
| #44 | Not in the app (marketing home page). |
| #45 | Not in the app (status docs). |
| #46 | Bullet 1 (Sources reachable on every install). |
| #47 | Bullet 4 (Reset covers every model type). |
| #48 | Bullet 3 (shortcuts). The split-row guard is not user-visible. |
| #49 | Bullet 1 (the freshness line and "Calendar · read-only"). |
| #50 | Bullet 2 (the Up Next swipe, iOS 18 and later). |
| #51 | Not user-visible (DEBUG UI tests on the Release trust flags). |
| #54 | Not user-visible (the launch no longer waits on the notification-settings query before the UI-test marker). |

## Review notes

The paste-ready block in [app-store-review-notes-v1.md](app-store-review-notes-v1.md) does not mention Sources. A reviewer who connects a test calendar will now reach it. Suggested sentence to add after the event-actions paragraph, if Nino wants it:

```
With a calendar connected, Today's ••• menu includes Sources, which lists each calendar Minder reads, when it was last checked, and that it is read-only. It changes nothing in Calendar.
```

## App Store Connect steps, in order

1. Decide on the Sources sheet (above).
2. Create version 1.0.4 and select build 42.
3. Paste the What's New above. Check the promotional text, which did not carry over to 1.0.2's fresh draft.
4. Update the review notes if the Sources sentence is wanted. Keep manual release, as every earlier version used.
5. Nino submits. Record the submission in `docs/evidence/app-store-submission-1.0.4-<date>.json`, modeled on [E-APP-STORE-SUBMISSION-103](../evidence/app-store-submission-1.0.3-2026-09-24.json).
