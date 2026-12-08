# Marquee harvest

What to carry from the Marquee line onto the original Today, per
`decisions/0019-today-stays-on-the-original-system.md`. Each port is its own change, with its
own rendered acceptance under `docs/definition-of-done.md`. Nino's decisions are recorded below.

Source branches: `origin/s8/marquee-conformance` (93 commits past main) and
`origin/s8/leave-alert-honesty` (2 more). The lines split at `9fcf4423` on 2026-09-01.
Inventory built 2026-09-22 by reading every commit. Each "on main?" answer was re-checked
against `origin/main` source, listed under Provenance.

## Decisions, 2026-09-22 (Nino)

- **Ports approved: all eight.** The four bug fixes, Open in Calendar, native swipe feel,
  the leave time on the row, and the Xcode 27 test compile fix.
- **Design passes approved: two.** "A broken source takes the top slot" and "Departure as the
  instruction." Declined: dark appearance and the animated completion strikethrough.
- **Release: 1.0.2.** Ports build on main now and ship together as 1.0.2 after Apple clears
  1.0.1 (39). Nothing changes the build in review; `release/1.0.1` stays pinned.
- **One jump-point change.** The uncommitted Join / Directions / travel-add work on
  `fix/today-travel-add` (`.worktrees/first-empty-day`) merges with the Open in Calendar port
  into one change, built by the session that wrote this doc.
- **Order.** The four bug fixes and the Xcode 27 compile fix first. Then the jump-point
  change. Then native swipe and the leave time on the row.
- **The two design passes wait for the next release** (1.0.3 or 1.1). 1.0.2 is fixes and
  ports only. Each design pass needs its own brief, device captures, and a cold review.
  **2026-09-25:** 1.0.3 (41) was built without either. Both briefs are written (see "Design
  ideas to decide"); captures and reviews are still to come, and the passes wait for the release
  after 1.0.3.
- **Cleanup after the ports land.** Draft PR #21 and the `s7/*` and `s8/*` branches stay as
  the port source until every approved port is merged, then close and delete.
  **Done 2026-09-23:** #24–#30 shipped in 1.0.2 (40). #21 is closed, and the `s7/*`, `s8/*`, and
  `integrate/marquee-to-main` branches are deleted. Each tip is kept as a tag,
  `archive/marquee/<branch>` (for example `archive/marquee/s8/marquee-conformance`). #31
  (leave-by) is on its own branch, `port/leave-by-on-card`.

## Proposed ports

Ordered by value to a person using the app.

| # | Item | Kind | Commits | Cost | Why |
|---|---|---|---|---|---|
| 1 | **A stale leave alert no longer misleads.** A moved or canceled event can leave a system notification that still says "Time to leave". The fix re-checks the alert against Calendar before it presents. | bug fix | `fd74f210`, `0c90624f` (ADR-0018 draft) | medium | Main still ships a bare "Time to leave" (`LeaveAlertService.swift:139`). A wrong departure prompt is the worst trust failure this app can make. |
| 2 | **One flight, one row.** When two connected calendars carry the same flight and neither has a parsed route, Today shows it twice. | bug fix | `28403c0e`, `36f153d1` | small | Seen on a real device (2026-09-03, "Flight to Chicago (UA 1342)" twice). `TodayTravelDuplicateResolver.swift` on main lacks the fix. Self-contained, with unit tests. |
| 3 | **Source status stays reachable.** The trusted-day status disappears while it reads current or refreshing, so a person can't check where the day came from. | bug fix | `998f563d` | small | Main still gates it on `requiresTrustedDayAttention` (`ContentView.swift:1369`, `:1392`). |
| 4 | **Assistant can't save with an unresolved field.** Save was enabled next to "Needs your input". | bug fix | `ec26ff3c` | small | Main's `saveIsAvailable` (`AssistantProposalReviewFlow.swift:282`) checks only readiness. |
| 5 | **Open in Calendar.** From an imported event, open Calendar on that event's day. Choose the calendar app in Settings (Apple Calendar, Fantastical, Google, Outlook). Fall back to Apple Calendar when the chosen app isn't installed. | capability | `a659d0f6`, `6a8d658a`, `f64660c0`, `3eb627f7` | medium | Main has no way to jump to the source calendar (no `calshow:` anywhere). It is the DIRECTION matrix's missing action for an imported event, and the 2026-09-22 jump-point SWOT's first build item. `CalendarHandoffTarget.swift` ports as-is; the button wires into main's Details, not Marquee's card. |
| 6 | **Test target compiles under Xcode 27.** | infra | `8f0ad8d9` (on `integrate/marquee-to-main`) | small | `PersonalSyncCloudTransport` is inferred MainActor under `SWIFT_DEFAULT_ACTOR_ISOLATION`, so the test actors can't conform. The failure was seen on `integrate/marquee-to-main`; main has byte-identical source for both files but was not built without the fix. |
| 7 | **Row swipe feels native.** It rubber-bands past full reveal instead of hitting a wall, and starts with a tighter drag threshold. | design | `3f3dca18` (swipe half) | small | Main has the same hard clamp and `minimumDistance: 18` (`ActivitySwipeActionCard.swift:67`, `:71`). Take the physics only; main's rounded cards keep their corners. |
| 8 | **The leave time shows on the row.** When a leave time is known, add a line such as "Leave by 4:10". | design | `45a9ee9c` (leave-time half) | small | Marquee had to drop the source name to fit it. Main's rows have room to add it without dropping anything. |

## Design ideas to decide

These come from ADR-0017's rules borrowed from the Lede concept, and from Marquee itself.
None is built for the original Today. Each needs Nino's call before any work.

- **A broken source takes the top slot.** When a calendar is unavailable, the failure
  replaces Right Now, and the day's next item moves down. Main shows source problems as
  notices instead. Brief: `briefs/broken-source-top-slot.md` (2026-09-25).
- **Departure as the instruction.** When leaving is the next action, Right Now's title
  says "Leave in 9 minutes for Leo's soccer", not the event name. Brief:
  `briefs/departure-as-the-instruction.md` (2026-09-25).
- **Dark appearance.** 1.0.1 forces light (`MinderApp.swift`, `.preferredColorScheme(.light)`).
  Marquee followed the system setting. A dark rendering of the original Today is its own
  design pass.
- **Animated completion strikethrough** (`1439ace4`, `c9efc8db`, `4d523cd2`). Polish only;
  no defect behind it.

## Not harvested

- **Already on main.** Marquee spent several commits restoring what its own rewrite had
  deleted, all still present on main's Today: the person's name on imported rows
  (`ContentView.swift:3041`), swipe attention actions (`:3495`), unscheduled activities
  (`:2845`), destination-needed guidance (`TravelGuidanceView.swift:139`), and the saved-detail
  review prompt. Three more restorations (`7f802ff6`, `c5edf4d9`, `6429a532`) are the same
  kind by their commit messages but were not checked line by line.
- **"In 987 minutes."** The bug is in Marquee's own formatter. Main uses
  `RelativeDateTimeFormatter` (`TodayCardItem.swift:240`, `:245`), which already rolls into
  hours.
- **Marquee-only.** The `Today/` view layer, the Marquee palette and typography, the date
  sheet (main has no Today date sheet), the scroll cue, Marquee motion, the undo overlay, and
  about 90 UI-test repairs for Marquee identifiers.
- **Two defects found on device, 2026-09-22.** The blank top slot once the day's events are
  over, and times clipped by a 52 pt column (`TodayQuietRow.swift:145`). Both are Marquee's;
  main's Today doesn't have them.

## Provenance

Checked against `origin/main` on 2026-09-22:
`git grep requiresTrustedDayAttention`; `git grep RelativeDateTimeFormatter` in
`TodayCardItem.swift`; `saveIsAvailable` in `AssistantProposalReviewFlow.swift`;
`git diff origin/main origin/s8/marquee-conformance -- TodayTravelDuplicateResolver.swift`
(33 lines added); the clamp and `minimumDistance` in `ActivitySwipeActionCard.swift`;
`"Time to leave"` in `LeaveAlertService.swift`; no `calshow`, `CalendarHandoff`, or
`openInSystemCalendar` anywhere on main. The Xcode 27 compile failure was observed on `integrate/marquee-to-main`; main has
byte-identical source for the protocol and its tests, but was not built without the fix.
Not checked: whether each port's tests pass on main; that happens in each port's own change.
