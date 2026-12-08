# Direction — Minder, Today screen

Art direction for this product. It sits above the implementation and above any rule
checker. It says what the screen is arguing, which objects exist, what may be done to
each, and which devices are allowed to break a rule because they carry the argument.

A finding with no `authorized` row in the Ledger is a defect. Absence of a record is not
permission. Direction constrains how a correctness failure is fixed, never whether.

`prototype/DESIGN.md` owns the web prototype's visual and interaction contract.
`docs/product-requirements.md` remains the acceptance authority. This file owns art
direction for the native product and does not override either. Today's motion choices are
recorded in `docs/design/experience-brief.md` § Motion and feedback.

**Design intent:** `rethink`, declared in `blueprint.yml` on 2026-09-01. The pass it required ran that day: the experience brief (`docs/design/experience-brief.md`), three divergent concepts (`docs/design/concepts/`), and a human-selection ADR (ADR-0017, Marquee). ADR-0019 superseded that selection on 2026-09-22 and kept the original Today. Current work ports single changes onto it (`docs/design/marquee-harvest.md`). `blueprint.yml` still declares `rethink`. A later pass that only changes presentation declares `refit` and needs the brief alone.

**Status:** the Thesis and the matrix are claims about the product. S2 of
`docs/design/redesign-plan.md` settled the Character hypotheses on 2026-09-01 in
`docs/design/experience-brief.md` § Character: nine confirmed, H8 rejected.

## Thesis

A busy person opens Today and, in under five seconds, sees what is happening now, what is
next, who it involves, when and where it is, and the one thing they can do about it.

Everything else on the screen is subordinate to that reading. Creation controls, date
navigation, filters, and source status are reachable and quiet. The screen does not
explain itself, does not report on its own condition unless something is broken, and does
not ask the person to choose a view before it answers the question they opened it with.

The five-second target is already the product's own: `docs/product-requirements.md` line
159 says "Harper can identify the next required action within five seconds during a
task-based test." This thesis restates that as the governing visual claim rather than one
acceptance criterion among many.

## Character

These began as ten hypotheses, proposed in one session against one build and one
prototype. S2 of `docs/design/redesign-plan.md` tested each against the build-13 captures
and the S1 cold review (`docs/evidence/screen-reviews/today-build13-sim-cold.md`). The
verdicts below are copied from `docs/design/experience-brief.md` § Character, which names
the capture that decided each one. Read the brief before relying on a row.

| # | Character | The pole it rejects | S2 verdict |
|---|---|---|---|
| H1 | Calm | Cheerful | Confirmed |
| H2 | Adult | Cute | Confirmed |
| H3 | Focused | Dashboard | Confirmed |
| H4 | Compact | Oversized | Confirmed |
| H5 | Tonal | Pastel | Confirmed as one accent hue at low chroma, with no decorative color. It does not decide light or dark. |
| H6 | Restrained | Bordered | Confirmed |
| H7 | Assured | Explanatory | Confirmed |
| H8 | Premium | Homemade | Rejected. No device carries it that H1, H2, or H6 does not already carry. |
| H9 | One dominant object | Peer cards competing | Confirmed and restated: the dominant slot holds the live object, never a report that the day is clear. |
| H10 | Progressive disclosure | Everything at once | Confirmed |

The brief restates the nine confirmed rows as five attributes: Calm, Adult, Compact,
Assured, and One thing at a time. A concept or a change reports against those five.

The hypotheses came from one comparison between build 12 and an earlier prototype
direction, recorded in the Codex thread cited in `METHODOLOGY-AMENDMENTS.md`. That
comparison was the reason to run S1, not its result. The verdicts were written for the
rethink pass that ADR-0019 closed; ADR-0019 does not revise them.

### Anti-goals

These are refusals, not hypotheses. They are already product positions and are restated
here so a visual concept cannot arrive at them by accident.

1. **No dashboard.** Today is not a status board about the person's day. `docs/evidence/research/comparable-web-ios-interaction-review-2026-09-01.md` line 62 already refuses "a separate dashboard for what Right Now already answers."
2. **No second information architecture.** Wider screens widen the same hierarchy. `prototype/DESIGN.md` line 81 states this for the prototype and it holds natively.
3. **No explanatory chrome in the steady state.** Copy that tells the person how the app works, or reports the app's own condition, appears only when something is actually broken and the person can act on it.
4. **No color-only meaning.** State is carried in words and structure. This is an accessibility contract, not a taste position: `docs/native-test-strategy.md` line 133 requires color-independent state labels, and the comparable review at line 62 already refuses color-only meaning.
5. **No decorative surface.** A border, a fill, an elevation, or an accent appears because it separates two things that must be told apart. Ornament that survives only because it looks finished is removed.

### Density target

**Not set.** Density is a number that only means something once a concept exists to
measure. S5 of `docs/design/redesign-plan.md` produced three concepts, each with its own
declared density, and S6 selected Marquee (ADR-0017). ADR-0019 superseded that selection
and kept the original Today, so Marquee's number does not apply here.

No density target exists for the original Today. Do not infer one from build 12 or from a
concept that was not adopted.

## Object, action, and state matrix

Five distinct kinds of thing appear on Today. They are not variants of one row type. The
code already separates four of them: `ios/Minder/Minder/TodayCardItem.swift` lines 4 to 7
declare `calendar`, `minder`, `trip`, and `importedTask`. The fifth is not an object at
all; it is a local classification applied to the others, and it is listed here because it
is routinely mistaken for one.

The completion column is the load-bearing one. A completion control on a row implies the
person can finish that thing here. Where the product does not own the completion fact,
that implication is false.

| Object | Authority | Completion state | Actions | Refresh and identity |
|---|---|---|---|---|
| **Imported calendar event**<br>`TodayCardItem.calendar` | Calendar is authoritative. Source facts are read-only: `docs/product-requirements.md` line 15, line 669. The EventKit adapter exposes no create, update, or delete: line 709. | **None.** Minder does not own whether a calendar event happened. No "Mark done" and no "Mark not done" on this object. | Join, Directions, Open in Calendar, Details. Every one is a read or a handoff to the app that owns the fact. | Refetch on `EKEventStoreChanged`, not invalidate-only. Local details bind to the exact dated occurrence: PRD line 243. |
| **Minder activity**<br>`TodayCardItem.minder` | Owned locally. Created and editable in Minder: `docs/terminology.md` line 7. | **Only where the activity type has one.** A meeting, a class, or an appointment is attended, not completed. An errand, a chore, or a preparation step is completed. Which types carry a completion fact is still open: S3 did not settle it (see its closeout in `docs/design/redesign-plan.md`). Current source offers completion on every Minder-owned item whatever its type: `completionToggle` in `ContentView.swift` is shown only for `case .minder`. | Complete where the type has completion, plus edit, reschedule, duplicate, remove: PRD line 303. Reversible local changes offer Undo: PRD line 242. | Owned by Minder, identified by UUID. |
| **Task**<br>`TodayCardItem.importedTask` | Source-linked. Read through a read-only adapter: PRD line 433. | **Completable, but not from a checkbox.** PRD line 437: "Completion, scheduling, or edit requires an exact reviewed action with provider result and recovery." That is the FP-29 contract, not a toggle. Today's absence of a completion control on this object is correct until that path exists. | Source status today. A reviewed Complete action becomes available only when FP-29 is implemented for the provider. | List identity, item identity, due date, scheduled block, and completion state stay distinct facts: PRD line 435. |
| **Trip segment**<br>`TodayCardItem.trip` | Reviewed local record of a reservation or a leg. Provider-neutral: PRD line 406. Live status comes from a versioned adapter or an explicit handoff, never from Minder: PRD line 424. | **None on the segment itself.** A flight is not completed by the traveler. Readiness for the segment is a separate fact from the segment. | Trip details, plus the segment's own handoff. Provider-specific actions fail closed: PRD line 410. | Segments belong to one Trip, hold deterministic order across time zones, and survive a corrected re-share without duplicating: PRD line 409. |
| **Per-activity attention**<br>Priority / Informational / Hidden today | **Local classification, not an object.** It changes Minder presentation only. PRD line 670: calendar attention roles "never change source events." | Not applicable. Attention is not completion and must never be rendered as though it were. | Set from a visible control, and from swipe and VoiceOver actions: PRD line 162. Every transition offers Undo: `docs/definition-of-done.md` line 17. | Applies to one dated occurrence. Retained, and labeled unmistakably as a Minder-local view state. |

### The two things called attention are not the same thing

**Per-calendar attention role** is `My day` or `Reference`, set once per selected calendar.
PRD line 345: "Each selected calendar has one independent attention role." Line 350: it
affects presentation only.

**Per-activity attention state** is Priority, Informational, or Hidden today, set on one
occurrence. PRD line 162.

One is a source setting; the other is an item state. They share a word and nothing else. A
concept that renders them with the same visual device is wrong, and the label "attention"
alone is not enough to tell a person which one they are looking at.

### Divergences found in build 12, both fixed

Both were verified in source on branch `codex/minder-ai-native-release-plan`, and both
were fixed on 2026-09-01 by S3 of `docs/design/redesign-plan.md`. They are kept here
because an older copy of this section still reads as though they are open, and a reviewer
who trusts it will look for defects that are gone (`METHODOLOGY-AMENDMENTS.md`,
2026-09-03).

1. **Imported calendar events carried a completion control.** Build 12 routed `case .calendar, .minder` to one `completionToggle`, which rendered "Mark done" and "Mark not done" on read-only events. `decisions/0016-imported-events-carry-no-completion-state.md` and commit `19652ad` removed it from the Today card, the detail view, and the widget. Current source shows the toggle only for `case .minder`. The UI tests that asserted its label on imported events now assert its absence.

2. **A calendar change marked the day stale and never refetched.** The `EKEventStoreChanged` handler only invalidated the refresh. Commits `f2d0a23` and `ce8f327` make it schedule one coalesced replacement read, skipped while the scene is suspended (`handleStoreChange` in `ios/Minder/Minder/CalendarService.swift`).

No other divergence is recorded here.

## Representative states

The state list this file refers to is the S1 table in `docs/design/redesign-plan.md` (states 1
through 10). It has no source-failure or departure rows. The two design-pass briefs under
`docs/design/briefs/` add their own: `broken-source-top-slot.md` (rows R, U, P, and N) and
`departure-as-the-instruction.md` (rows A through F). A cold review of a pass covers that pass's
rows as well as the S1 states its change touches.

## Ledger

Every device that breaks a rule must cite the Thesis. A device that cannot is not
authorized, whatever else can be said for it.

**A suppression must point here.** Any rule waiver, lint exemption, or accepted checker
finding names the `id` of a row in this table. A suppression with no row is a defect, and
so is a row whose `cites the thesis by` column restates the device instead of arguing from
the Thesis.

| id | verdict | device | cites the thesis by | rules |
|---|---|---|---|---|
| | | | | |

The table is empty. Today keeps the original system that 1.0 shipped
(`decisions/0019-today-stays-on-the-original-system.md`, 2026-09-22, superseding ADR-0017's
choice of Marquee). A row is added when a ported change breaks a rule on purpose.

### Content reads

`docs/definition-of-done.md` requires a UI test to assert semantics rather than label copy
until that copy has passed a content read recorded here. A content read is one person
reading every user-visible string on a surface against the Thesis, the anti-goals, and
`docs/terminology.md`, and recording the result below. Until a surface appears in this
table, its copy is not settled and no test may assert its exact text.

| surface | build | date | reader | verdict | strings changed |
|---|---|---|---|---|---|
| Sources sheet (`SourceListView`), reached from Today's ••• menu | `cfca322` | 2026-09-25 | A Claude subagent that did not write the copy; it read only this file and `docs/terminology.md` ([receipt](docs/evidence/trusted-day/sources-freshness-2026-09-25.md#content-read)) | **Revise on one string, kept by Nino.** Every other string passed and is settled. The reader failed `<kind> · read-only` under anti-goal 3 and H7, with and without "in Minder". On 2026-09-25 Nino kept "· read-only", the words Activity details uses, so no test may assert that line's text. | The `Current` badge and `Last current <date>` became one line: `<state> · checked <time>` when current, `<state> · last updated <time>` otherwise, with the time alone when the read was today. `In All sources` is gone: a view that holds every source is no longer named. `<kind> · read-only in Minder` became `<kind> · read-only`. |
