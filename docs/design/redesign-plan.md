# Today screen redesign plan

Build 12's Today screen passed every gate this repository holds and still lost a
side-by-side comparison. `METHODOLOGY-AMENDMENTS.md` records why the gates could not see
it. This plan is the work that follows.

Eight slices. Each names a goal, its inputs, its outputs, an owner tier, the gate that
closes it, and what it is blocked on. Only S6 is blocked on a person. Everything before S6
can run now, and S3 can ship independently of the visual direction entirely.

`DIRECTION.md` at the repository root is the art-direction record this plan fills in.
`docs/definition-of-done.md` carries the rendered-acceptance check and the cold-review
ladder rung that S7 must clear.

## Status, 2026-09-25: closed

S0 through S6 ran on 2026-09-01. S7 and S8 were built on branches that never merged, and
ADR-0019 (2026-09-22) kept the original Today instead of the S6 selection. The current
design work is `docs/design/marquee-harvest.md`. The slices below record the plan as it
ran. Where a slice says "can run now" or "blocked on", read it as the state on 2026-09-01.

| Slice | Outcome | Record |
|---|---|---|
| S0 | Done 2026-09-01 | This file, S0 |
| S1 | Done. Simulator cold review: revise on all eleven states. Physical-device review: revise on 6 of 11 states | `docs/evidence/screen-reviews/today-build13-sim-cold.md`, `today-build13.md` |
| S2 | Done 2026-09-01. Nine hypotheses confirmed, H8 rejected; copied into `DIRECTION.md` § Character | `docs/design/experience-brief.md` |
| S3 | Done 2026-09-01. Both correctness fixes landed; the Minder-activity completion cell is still open | S3 closeout below; ADR-0016 |
| S4 | Done 2026-09-01 | `docs/evidence/research/curated-prior-art-2026-09-01.md` |
| S5 | Done 2026-09-01. Three concepts: Rail, Lede, Marquee | `docs/design/concepts/` |
| S6 | Done 2026-09-01, Marquee selected; superseded 2026-09-22 | ADR-0017, ADR-0019, `docs/design/recommendation-2026-09-01.md` |
| S7 | Closed, not shipped. Seven of the eight approved Marquee ports shipped in 1.0.2 (40); the eighth, the leave-by line, is open as PR #31 | S7 below; `docs/design/marquee-harvest.md` |

## Owner tiers

| Tier | Meaning |
|---|---|
| **judged** | A person judges the output on appearance or wording, or failure would be silent. No mechanical gate can close it. |
| **standard** | Real editing work, but a command exists that fails if the result is wrong. |
| **mechanical** | A wrong answer is caught by a gate that already runs. |

## S0 — Baseline

**Goal.** Fix exactly what is being critiqued, so every later slice compares against one
artifact rather than a moving branch.

**Inputs.** The repository at `0a10091`, "docs(minder): record TestFlight build 12
release", on branch `codex/minder-ai-native-release-plan`. Build 12's source change is the
commit before it, `cdee5d5`, "release(minder): prepare TestFlight build 12".

**Outputs.** A recorded baseline naming both commits and the divergence: `main` is at
`89454f6`, "chore(release): set Minder build 9". Build 12 has never been on `main`. Any
later reader who checks out `main` is looking at build 9 and will not find the screen this
plan is about.

**Gate.** The two commit identifiers resolve on the branch, and the `main` tip is
confirmed by command rather than assumed.

**Blocked on.** Nothing.

**Explicitly out of scope for this whole plan.** No merge, no push, no build, no archive,
no TestFlight upload. This plan produces documents until S7, and S7's delivery steps are
authorized separately.

Owner tier: **mechanical**.

## S1 — Cold critique of build 12

**Status 2026-09-01:** simulator captures for states 1-6 and 8-12 landed at `5230d72` (`docs/evidence/screen-reviews/captures/build13-sim/`, manifest records every deviation: state 7 is device-only, states 3 and 10 use a Minder-owned task because no fixture stages `importedTask`). The blind review runs against those; a physical-device pass supersedes.

**Goal.** Get one honest verdict on the rendered screen from someone who cannot be
persuaded by the reasoning that produced it.

**Inputs.** The S0 baseline. Device and simulator captures of Today across the
representative states below. A reviewer session that has **not** read
`prototype/DESIGN.md`, `docs/product-requirements.md`, or the two research files in
`docs/evidence/research/`. That exclusion is the method, not a formality: a reviewer who
has read the rationale reviews the rationale.

**The representative states.** These are the state list `DIRECTION.md` refers to and the
one S5's concepts are drawn against.

| # | State | How it is produced |
|---|---|---|
| 1 | Active imported calendar event | `-uiTestCalendarFixture connected-event` (no `-uiTestPilotDay`: that flag makes `ContentView.activities` source from `PilotFixtures` and ignore the calendar fixture, `ContentView.swift:220-226`) |
| 2 | Upcoming Minder activity | `-uiTestPilotDay`; PilotFixtures supplies both imported and Minder-owned items |
| 3 | Actionable task | `-uiTestPilotDay`; the `importedTask` card kind |
| 4 | Dense mixed day | `-uiTestPilotDay -uiTestMixedDay`, or `-uiTestAppStoreDay -uiTestMixedDay` |
| 5 | Empty day | `-uiTestCalendarFixture connected-empty` (alone, same reason as state 1) |
| 6 | Calendar refresh failure | `-uiTestCalendarFixture unavailable-calendar` (alone, same reason as state 1) |
| 7 | Rescheduled event | **No fixture exists.** Device only. See below. |
| 8 | Accessibility XXXL | Any state above, plus the simulator or device text-size setting |
| 9 | Increased Contrast | Any state above, plus the simulator or device accessibility setting |
| 10 | Completed task with Undo | `-uiTestPilotDay`, then perform the completion in the capture run |

**The fixture mechanism, named exactly.** `docs/native-test-strategy.md` line 150 names
the two fixture providers: "PilotFixtures supplies the dated synthetic day used for stable
visual and UI tests. UITestFixtures supplies permission and EventKit boundary states."
They live at `ios/Minder/Minder/PilotFixtures.swift` and
`ios/Minder/Minder/UITestFixtures.swift`.

Selection is by launch argument, not by a named API. `ios/Minder/Minder/MinderApp.swift`
line 24 gates the pilot day on `-uiTestPilotDay` or `-uiTestAppStoreDay`.
`ios/Minder/Minder/UITestFixtures.swift` lines 199 to 204 list the six supported values
for `-uiTestCalendarFixture`: `no-access`, `connected-empty`, `connected-event`,
`missing-occurrence`, `stale-detail-review`, `unavailable-calendar`. `-resetPilotData`
clears prior state between runs.

The existing capture harness is `ios/Minder/MinderUITests/AppStoreScreenshotUITests.swift`.
Its private helper `launchPilotDay(reset:mixed:)` at line 71 already assembles these
arguments and is the shortest path to a new capture run. That helper is a test-side
convenience; it is not named in `docs/native-test-strategy.md`.

**Which states need a physical device.** State 7 is the important one.
`docs/native-test-strategy.md` line 156 requires that a fixture "never appear during a
normal launch," and line 118 repeats that normal launches never substitute fixtures for
real Calendar data. A rescheduled event is a change arriving from the real EventKit store
while the app is running. No fixture can produce it, by design. It must be captured on a
physical iPhone against a disposable calendar.

That is the same defect S3 fixes. The state cannot be simulated because the code path that
would handle it does not refetch. Capture it on device, and expect the capture to show a
stale screen rather than a refreshed one.

States 8 and 9 are settings applied to another state, not states of their own. States 1
through 6 and 10 run in the simulator. All ten should also be sampled on a physical device
before S5 draws against them, because a simulator capture is not the object a person
judges.

**Outputs.** `docs/evidence/screen-reviews/today-build12.md`, following the frontmatter
contract in `docs/evidence/screen-reviews/README.md`. One verdict of accept or revise, per
state, with the reason.

**Gate.** The review file exists, its frontmatter declares `cold: true`, and it names the
device and the commit. A review by a session that read the rationale does not close this
slice and must be discarded rather than downgraded.

**Blocked on.** Nothing. A physical iPhone is needed for state 7 and for the device
sampling pass.

Owner tier: **judged**.

## S2 — Taste calibration and experience brief

**Goal.** Turn the ten hypotheses in `DIRECTION.md` into a settled Character section, or
reject them.

**Inputs.** The S1 review. Captures of the earlier prototype direction, from
`prototype/style-guide.html` and `prototype/wireframes.md`, rendered rather than read.
`prototype/DESIGN.md` for the rules the prototype was built against, particularly the
visual system at lines 74 to 92.

**Outputs.** `DIRECTION.md` Character section rewritten in place: each of H1 through H10
marked confirmed or rejected, with the capture that decided it. Hypotheses that neither
capture supports are dropped rather than carried forward as open questions.

**Gate.** No hypothesis remains marked as a hypothesis. Every confirmed one names its
evidence. The density target stays unset, because it belongs to a concept that does not
exist yet.

**Blocked on.** S1.

Owner tier: **judged**.

## S3 — Product model

**Goal.** Settle what each object is, what may be done to it, and what state it can carry.
Then fix the two places where build 12 contradicts the answer.

**Inputs.** The matrix in `DIRECTION.md`. `docs/product-requirements.md` for the
contracts. `docs/terminology.md` for the words. The source at `ContentView.swift`,
`CalendarService.swift`, and `TodayCardItem.swift`.

**Outputs, part one: the matrix is finalized.** The one open cell is which Minder activity
types carry a completion fact. A meeting is attended; an errand is completed. The matrix
records the answer rather than leaving it to the implementation.

**Outputs, part two: the tests that currently lock wrong semantics are named.** The grep
that produces the candidate list is:

```
grep -rn "Mark done\|Mark not done" ios/
grep -rniE "attention" ios/Minder/MinderUITests/
```

The completion-label set, by enclosing test case:

| Test case | File | Lines |
|---|---|---|
| `testUpNextActionsExposeClearActionAndMenuSemantics` | `VisualCorrectionUITests.swift` | 89, 107 |
| `testUpNextActionsStayLegibleAtAccessibilityTextSize` | `VisualCorrectionUITests.swift` | 156 |
| `testTodayShowsOneMixedTimelineWithoutInventedTravel` | `MinderUITests.swift` | 1360, 1365 |
| `testDetailCompletionPersistsAcrossRelaunchAndCanBeReopened` | `MinderUITests.swift` | 2254, 2258 |
| `testTaskStaysInItsOwnUntimedTodaySectionAcrossRelaunch` | `MinderUITests.swift` | 2456, 2458, 2486 |
| `testHiddenTodayActivityStaysVisibleAndCanBeRestored` | `MinderUITests.swift` | 470 (asserts absence) |
| `testQuickSourceFilterAndSwipeHideAreDiscoverableAndReversible` | `MinderUITests.swift` | 778 (asserts absence) |

The grep is the input, not the verdict. Only assertions made against an imported calendar
event are wrong; the same label on a Minder-owned activity may be correct. Each case is
judged individually against the finalized matrix.

The attention-copy set is a **different problem** and must not be merged into the one
above. These tests assert the wording of a state that `DIRECTION.md` retains:

| Test case | File |
|---|---|
| `testTodayAttentionStatesAreExplicitAcrossAppearanceFixtures` | `VisualCorrectionUITests.swift` |
| `testTodayPriorityStateRemainsExplicitWithIncreasedContrast` | `VisualCorrectionUITests.swift` |
| `testImportedAndMinderOwnedActivitiesDefaultToPriority` | `MinderUITests.swift` |
| `testInformationalActivityUsesItsOwnListAndUndoRestoresPriority` | `MinderUITests.swift` |
| `testExplicitInformationalAttentionPersistsAcrossRelaunch` | `MinderUITests.swift` |
| `testStaleAttentionUndoRefusesAfterActivityBecomesTaskAndPersists` | `MinderUITests.swift` |

These lock copy over a semantic that survives. Under the amended Definition of Done they
are rewritten to assert role, state, and reversibility until the copy passes a content read
recorded in `DIRECTION.md`. The state itself is not being removed.

**Outputs, part three: two correctness fixes, independent of any visual direction.**

1. **Imported calendar events lose the completion control.** `ContentView.swift` line 3119 routes `case .calendar, .minder` to `completionToggle`. Split the case. The imported event keeps Details and its handoffs and loses "Mark done" and "Mark not done" at lines 3166 and 3157.

2. **`EKEventStoreChanged` refetches.** `CalendarService.swift` line 522 installs the handler; line 524 calls `invalidateRefresh(for: .storeChanged)` and stops. It must refetch, coalescing bursts, and replace the projection atomically so no partial day renders. A reschedule test covers it.

**Gate.** The matrix has no open cells. The two fixes have tests. The obsolete assertions
are removed rather than adapted around.

**Blocked on.** Nothing. This slice does not depend on S1 or S2.

Owner tier: **standard** for the two fixes, **judged** for the matrix decisions.

### S3 closeout (2026-09-01, session a53072ba)

1. **FP rows changed:** none. Both fixes sit inside existing rows; ADR-0016 records the
   product-model change.
2. **Tests and devices used:** `MinderTests` unit target, 1,292 pass, 0 fail, iPhone 17 Pro
   simulator (iOS 26.5). UI: `testTodayShowsOneMixedTimelineWithoutInventedTravel`,
   `testImportedAppearanceResetCancelAndConfirmedResetPersistAcrossRelaunch`,
   `testImportedRoutineApplyCancelUndoAndRelaunch`,
   `testReviewUsesQuietOmittedFieldsDisclosureAndKeepsSaveEffectAdjacent`,
   `testDetailCompletionPersistsAcrossRelaunchAndCanBeReopened`,
   `testTaskStaysInItsOwnUntimedTodaySectionAcrossRelaunch`,
   `testReferenceCalendarRoleCanBeCanceledWithoutChangingToday`, all pass on the same
   simulator. No physical device.
3. **Exact delivery state:** simulator unit and focused UI passes. Nothing installed,
   uploaded, or released. Highest ladder rung reached: simulator build and suite.
4. **Open gaps.**
   - The four UI failures recorded earlier as a "fixture date and scroll helper" defect
     were one cause: the base `iPhone 17 Pro` simulator carried
     `UIPreferredContentSizeCategoryName = UICTContentSizeCategoryAccessibilityXXXL`
     in its `com.apple.UIKit.plist`, written 2026-08-29 21:28. Every test clone inherited
     it, so any test that did not force its own size ran at XXXL: the day rail rendered as
     the accessible picker with no `day-` chips, and controls fell outside the hittable
     area. Commit `abdba9c` (2026-08-30) had already met the symptom and forced the size
     inside one launch instead of fixing the device. The device is reset to `large`.
     Simulator evidence recorded on that device between those two points was taken at
     XXXL unless the test forced its own size; `testflight-build-10/11/12` receipts and
     the 2026-08-29 screenshot candidates should be read with that in mind.
   - Three further UI tests fail on the untouched tip for reasons unrelated to S3 and
     are not fixed here: `testTrustedDayProjectionUsesTheExistingTodayHierarchy` (line
     56, asserts the copy "2 matching sources combined"),
     `testChooseEmojiAndColorCanUndoWithoutChangingCalendarCopy` and
     `testChooseEmojiAndColorPersistsWithoutChangingCalendarCopy` (lines 1954 and 1995,
     look for a `choose-activity-appearance-` button that a later wave moved into the
     detail view). Each locks copy or a retired control.
   - "Mark not done" remains the persistent reverse action on Minder-owned items
     (`ContentView.swift`). Tests no longer assert that label; the copy waits on S2's
     content read and the matrix's completed-state cell.
   - Six imported-provenance assertions asserted "My day" while the card renders the
     attention role title "Shapes my day" (changed in `598b323`, 2026-08-31). They now
     match source name and read-only authority only.
5. **Safe next resume point:** the tip of `fable/s3-ui-fixtures`, fast-forwarded to
   `main` and the release branch. S1 can start from it; no S3 work is in flight.
6. **Removed, combined, demoted, or hidden.** Removed: the completion control on imported
   Calendar events from the Today card, the detail view, and the widget's completed set;
   the calendar branch of the completion undo path; the stale overlay completion flag as an
   input to packing cues and detail attachment. Removed from tests: label-copy assertions
   for "Mark done", "Mark not done", and "My day" on Today cards, replaced by state and
   provenance semantics. Nothing was combined, demoted, or moved behind disclosure.

## S4 — Curated prior art

**Goal.** One comparable per open question, looked at properly, instead of twelve
marketing pages at one browser size.

**Inputs.** The questions from S1 and S2.

| Question | Comparable |
|---|---|
| Event identity and temporal hierarchy | Apple Calendar, Fantastical |
| Completion and restraint | Things 3 |
| Mixed timeline density | Structured |
| One-current-object hierarchy | Flighty |
| Event versus scheduled work versus task | Sunsama, Morgen |
| Mood, palette, compactness | The Minder prototype itself |

**Outputs.** Device captures of the live app for each named comparable, or an explicit
downgrade of the evidence label where the app was not run.
`docs/evidence/research/comparable-web-ios-interaction-review-2026-09-01.md` line 11 already
defines the two lower classes, `Observed static` and `Officially described`. A marketing
page read in a desktop browser is `Observed static` and must be labeled that way.

The 37-app roster in `docs/evidence/research/category-feature-review-2026-08-31.md` is
reference only. It is not re-run and it does not gate this slice.

**Gate.** Every comparable carries an evidence class, and no conclusion in the output
exceeds the class of the evidence beneath it. That is the specific failure recorded as Gap
2 in `METHODOLOGY-AMENDMENTS.md`.

**Blocked on.** S1 and S2 name the questions. The captures can begin before either
finishes.

Owner tier: **judged**.

## S5 — Three divergent concepts

**Goal.** Three genuinely different native iOS answers to the same screen, developed far
enough to compare. Not one draft with two variations.

**Inputs.** The settled Character from S2, the matrix from S3, the prior art from S4, and
the ten representative states from S1.

**Outputs.** Three full-screen compositions, each drawn against the same states, each
documented with:

- premise, in one sentence
- character, and which hypotheses it leans on
- palette
- type
- density, as this concept's own declared number
- surface treatment
- control treatment
- navigation
- motion
- strengths
- risks
- fit against the Thesis

**Gate.** The three differ on premise, not on accent color. A reviewer who sees all three
can state what each one refuses that the others accept. Three takes on one idea fail this
gate.

**Blocked on.** S2, S3, and S4.

Owner tier: **judged**.

## S6 — Recommendation and ADR

**Goal.** One direction, chosen and recorded.

**Inputs.** The three concepts from S5.

**Outputs.** A recommendation naming one concept and why, and an ADR.

**Where the ADR goes.** `decisions/` at the repository root, which holds `0001` through
`0015`. `0016` is now taken by the imported-events completion ADR, so the design-direction ADR takes the next free number. There is no `docs/decisions/` and no `docs/adr/`.
`(a path in the author's private workspace)`
line 102 draws the line this ADR sits on: product and architectural decisions are ADRs,
methodology decisions are amendments. A chosen visual system is an ADR.

**Gate.** The ADR names the two concepts not chosen and what was given up by not choosing
them.

**Done 2026-09-01.** Nino selected Marquee and added one condition: build it in a dark
and a light appearance, both first-class. Recorded in
`decisions/0017-today-visual-system-is-marquee-in-both-appearances.md`. The light palette
was rendered the same day, eight states, so the two rejected concepts and the selected one
are compared on the same evidence. The selection itself was a taste decision on a product
he owns; no agent made it.

Owner tier: **judged**.

## S7 — Implementation

**Closed 2026-09-22: not shipped; superseded by ADR-0019.** S7 and S8 were built on
`s8/marquee-conformance` and never merged. Meanwhile 1.0 and 1.0.1 shipped on the original
Today. Nino decided the original Today stays (`decisions/0019-today-stays-on-the-original-system.md`).
What S7 and S8 built is now a source of individual ports, listed in `docs/design/marquee-harvest.md`.
The text below records the plan as it stood.

**Goal.** Build the selected system, and remove what it replaces.

**Inputs.** The S6 ADR, `decisions/0017-today-visual-system-is-marquee-in-both-appearances.md`.

**Outputs.**

1. Tokens and components for Marquee, with one value per semantic role per appearance,
   following the system setting. Light is a rendering, not a fallback. The three rules
   taken from Lede in the ADR are part of the system, not follow-ups.
2. Action mapping corrected to the S3 matrix across all four card kinds.
3. `EKEventStoreChanged` refetch with coalescing and atomic replacement, plus a reschedule test, if S3 did not already ship it. Landed 2026-09-01 on `main` and the release branch at `5a016cb` (commits `f2d0a23`, `ce8f327`, `19652ad`, `2cf295c`; ADR `decisions/0016-imported-events-carry-no-completion-state.md`), from session a53072ba. Highest evidence rung reached there: simulator unit target green (1,292 pass); nothing installed on a device. The four UI failures first read as a fixture defect were not one: the base simulator had been left at Accessibility XXXL since 2026-08-29 21:28, so every test that did not force its own text size ran at XXXL. Resolved at `c6cb525` by resetting the device; see the S3 closeout above for what that means for build 10 through 12 simulator evidence.
4. **Obsolete UI and tests removed, not layered.** A component the new system replaces is deleted. The amended slice closeout at `docs/definition-of-done.md` item 6 requires naming what was removed, and "nothing" requires a reason.
5. Whole-screen screenshot tests, one per representative state, in both appearances.
6. Physical iPhone verification.
7. A cold screen review under the new rendered-acceptance check, recorded in `docs/evidence/screen-reviews/`, before any TestFlight upload. It covers both appearances; an appearance not reviewed is not accepted.
8. A direction-conformance review, distinct from the cold review: a reviewer who has read `DIRECTION.md` and the S6 ADR answers "did we build the selected idea?" and records it in `docs/evidence/screen-reviews/` with `kind: conformance`. The cold review answers "does it work on sight?"; neither proves the other.

**Gate.** The rendered-acceptance check in `docs/definition-of-done.md` passes. That check
is not satisfied by a passing test suite, and its reviewer must not have implemented the
slice.

**Blocked on.** Nothing. S6 closed 2026-09-01 with ADR-0017. (Superseded; see the note at the top of S7.)

Owner tier: **judged**.

## Sequencing

**S3 can ship before any visual direction exists, and it should.**

Two of its outputs are correctness fixes against contracts this repository already holds,
not design changes:

- An imported calendar event offering "Mark done" contradicts `docs/product-requirements.md` line 15 and line 709. Removing it is right under any visual system.
- A calendar change that marks the day stale and never refetches means a rescheduled event stays wrong on screen. Fixing it is right under any visual system.

Neither waits on S1, S2, S4, S5, or S6. Together they are the first candidate build 13: a
correctness build that removes a false affordance and makes the day refresh when the
calendar changes. It carries no new visual system and no new module.

That sequencing has a second benefit. Build 13 is the first build the amended Definition of
Done applies to, and the cold-review rung in the evidence ladder starts there. Running the
new gate on a small correctness build tests the gate before a redesign depends on it.

The rest of the plan runs in this order. S0 then S1. S2 follows S1. S4 can start alongside
S2 once S1 names the questions. S5 needs S2, S3, and S4. S6 needs S5 and Nino. S7 needs
S6.
