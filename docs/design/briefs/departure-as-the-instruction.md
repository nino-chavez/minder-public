# Departure as the instruction

**Cold reviewer for this pass: do not read this file.** Your verdict comes from the captures
alone (`docs/definition-of-done.md` line 9; `docs/evidence/screen-reviews/README.md` line 16).
Whoever dispatches the review gives you the captures listed in § 13.

- **Pass and rule.** Departure as the instruction, on the original Today: "When departure is
  the action, the lit object's title states the instruction ('Leave in 9 minutes for Leo's
  soccer'), not the object" (ADR-0017 lines 73–74), ported after ADR-0019 kept the original
  Today (`docs/design/marquee-harvest.md` lines 57–59). Nino approved it on 2026-09-22, with
  "its own brief, device captures, and a cold review" (harvest lines 16–17, 25–26). 1.0.3 (41)
  was uploaded without it (`docs/implementation-handoff.md` line 14).
- **Carrier.** The Up Next card's title. Its section header names the departure relationship.
  The quiet Right Now line and the Right Now card do not change.
- **Design intent.** `refit`. `blueprint.yml` line 41 still declares `rethink`. This brief
  changes neither.
- **Status.** Brief only: no implementation, captures, or reviews. 2026-09-25. Lines are read
  at `1d07fbe`, whose Swift sources equal `main` at `9b2c10c`.

**Why Up Next.** The harvest's "Right Now's title" (line 57) meant Marquee's single lit slot
(ADR-0017 lines 15–17), which on the original Today is whichever card dominates. Five facts
give that to the Up Next card:

1. The departure belongs to the next item: `travelActivity` comes from `nextTodayItem`
   (`ContentView.swift` lines 454–457), the only `TravelGuidanceView` mount is in the Up Next
   card (lines 3160–3182), and PR #31's leave-by line is in that card's
   `timelineContextContent` (line 2705).
2. H9's eyebrow takes three values on one dominant object, the third "'Before you leave' when
   the required action is departure" (`docs/design/experience-brief.md` lines 128–130). It
   replaces "Up next", not "Right now".
3. With now idle and something coming, main drops the raised Right Now card "so the clear
   window cannot outweigh the next move" and answers "now" with a `.subheadline` line in
   secondary ink, "without competing with Up Next" (`ContentView.swift` lines 1630–1654), as a
   cold review asked (`today-idle.md` line 25). The instruction there would take the quietest
   style on the screen, or re-promote what the review demoted.
4. The instruction names the object, so in that line it would repeat the Up Next title, which
   `MinderUITests.swift` lines 681–685 forbid.
5. A live Right Now card holds its own object and is the strongest element (PRD line 156).

**Why `refit`.** "A later pass that only changes presentation declares `refit` and needs the
brief alone" (`DIRECTION.md` line 14). This pass changes what the Up Next card says, from two
values the app already holds, a travel estimate and a leave-alert receipt. It adds no object,
action, source, stored field, travel calculation, or notification; option (b) of decision 3
would end that. `blueprint.yml` line 40 says to return to `preserve` once S6 lands, which was not
done. Either value requires a conformance review as well as the cold one (README line 21).

## 2. The job in this state

The next activity is at a place, and leaving for it is the next thing to do. The questions are
the S2 brief's (lines 46–50).

1. **What is happening now?** Unchanged (`ContentView.swift` lines 1253–1258).
2. **What is next, and when do I have to move?** The instruction gives the interval, the
   leave-by line the clock time; FP-2 asks for both and the milestone (PRD line 174).
3. **Who is it with, and where?** The person, per § 5; the place keeps its own line
   (`ContentView.swift` lines 3116–3122).
4. **What is the one thing I can do about it?** Leave: the Thesis's "one thing they can do
   about it" (`DIRECTION.md` line 23), taken because PRD line 159 measures the next required
   action (`docs/design/recommendation-2026-09-01.md` lines 117–121). The existing Directions
   handoff supports it (`ContentView.swift` lines 3338–3358). No button is added.
5. **Can I trust what I am looking at?** Lede's risk lives here: "a wrong or absurd sentence in
   a state nobody anticipated" (ADR-0017 lines 36–39). The countdown agrees with the status bar
   and the leave-by time, the time names its source and age, the instruction disappears rather
   than guesses, and § 5 names every state.

## 3. Evidence

**Marquee's cold review of this rule**, one simulator state, verdict revise (lines 5–11 of
`docs/evidence/screen-reviews/today-s8-marquee-conformance-sim-cold.md`, tag
`archive/marquee/s8/marquee-conformance`):

- Finding 2: "The bold headline says 'Leave in 5 minutes for Gymnastics' with no name, while
  'Maya' sits in a small gray line above it ... can't tell which child needs to leave" (line
  112; also 24, 66). The orchestrator: "the real finding", a change to "rule 2's title
  template, so it is a design decision for the owner" (lines 138–145).
- "A relative leave time is given ('5 minutes'), not a clock-based leave time" (lines 25, 35).
- Finding 3: the 12:58 status bar and "'leave in 5 minutes' for a 3:45 PM departure sit almost
  three hours apart with nothing bridging them. At a glance this reads as broken or stale data"
  (line 113). The orchestrator blamed the frozen fixture date (lines 133–137). It is a design
  finding too: 3:45 PM was Gymnastics' start (`PilotFixtures.swift` line 25), printed under the
  instruction by Marquee's time line (tag `Today/TodayPresentation.swift` lines 140–147), whose
  comment promises "the wall-clock leave time" (lines 126–128); the seeded departure was 3:05
  (tag `ContentView.swift` lines 3482–3491). An unlabeled clock under a leave instruction was
  read as the leave time.
- "'Read-only from Calendar' — this is the clear 'explains the app' line" (line 62). Finding 1,
  the fixture calendar's name (line 111), does not bear on this rule (lines 126–132).

Read from the code, not seen in a capture: with under half a minute left, Marquee's title read
"Leave in 0 minutes for …" under a Before You Leave eyebrow (tag `TodayPresentation.swift`
lines 78, 106–108).

**S2 and S1.** Principle 3: time is the second-strongest signal, and "where departure matters,
a leave time and the milestone it works back from" (`experience-brief.md` lines 228–231). Rule
5: "The relative interval outranks the wall clock whenever the person has to decide whether to
move" (lines 333–334). S1: "The most useful number on the screen is the smallest ... the
interval is the answer and the wall clock is the lookup" (`today-build13-sim-cold.md` line 119).

**Reviewers do the arithmetic.** "The arithmetic holds — status bar says 12:26, the card says
1:26 AM and 'in 59 minutes', and those agree, which is the kind of thing that earns trust
cheaply" (`today-quiet.md` line 39; also `today-idle.md` line 25).

**Lede.** "'Leave in 9 minutes for Leo's soccer' is the answer, where 'Leo's soccer practice,
3:15' is the raw material for it" (`concepts/lede/CONCEPT.md` lines 184–190); "The wall clock
moves into the supporting line" (lines 214–217). Its cost: "every state needs a generated
sentence that is true, plain, and not robotic, and a bad sentence is worse than no sentence"
(recommendation lines 139–144).

**Today's card.** Title, "start time + live countdown", location, a handoff
(`today-cards-16007df.md` lines 35–41, accept-with-notes). A leave time exists only after a tap
and is stale ten minutes later (`docs/audits/2026-09-03-product-audit/raw/job-departure.md`
line 28). No device record of a live estimate or a delivered alert exists
(`docs/requirements-traceability.md` lines 286, 288). Marquee's top slot went blank after the
day's events, and Nino read it as a regression (ADR-0019 lines 34–37); every exit in § 5
returns the object's title.

## 4. Where a leave time may come from, and when it may not be shown

Two sources, and nothing else.

**A fresh estimate that matches the current target.** `TravelState.current`
(`TravelService.swift` line 78), not stale (lines 56–58; ten minutes, line 22), and passing
`estimateMatchesCurrentTarget` (`TravelGuidanceView.swift` lines 411–424: same occurrence and
destination, arriving at the start minus the five-minute buffer, `TravelService.swift` line
324, or at the reviewed readiness target). Its value is `expectedDepartureDate` (line 28); its
source and age show as "Source: Apple Maps · calculated …" (`TravelGuidanceView.swift` line
216), per PRD lines 175 and 710. It exists only after a tap on Calculate (lines 302–309,
403–409), needs a location fix and a MapKit ETA (`TravelService.swift` lines 441, 293), and is
cleared when the guidance view goes (`TravelGuidanceView.swift` line 111) or the start or
destination changes (`ContentView.swift` lines 1086–1088).

**The person's pending leave alert for this exact occurrence.** A `LeaveAlertReceipt`
(`LeaveAlertService.swift` lines 197–259) exists only after the person confirms "Set leave
alert?" (`TravelGuidanceView.swift` lines 73–85, 342–377), planned from a fresh, matching
estimate (`LeaveAlertService.swift` lines 45–84). PR #31 reads it "only from the person's own
pending leave alert for this exact occurrence. Never estimated", while `deliveryDate > now`
(`PendingLeaveBy.swift` lines 3–5, 17, on `origin/port/leave-by-on-card`). This pass adds the
reconciler's checks at render time: same start, same destination fingerprint, calendar
available (`LeaveAlertService.swift` lines 325–341). The reconciler runs only at launch and on
return to the foreground (`ContentView.swift` lines 1021, 1058), so an event moved while
Minder is open would otherwise keep its old time. The receipt's age, `estimateCalculatedAt`
(line 204), is what the notification states: "Based on Calendar and travel as of …" (line 119).

**Not a source:** the start time, the buffer alone, a time nobody calculated, a readiness
summary without an estimate, a model, the planned `leaveTimeReady` notice
(`docs/day-ahead-local-slice.md` line 150), or a Live Activity built from the same receipts.

**Stale or changed.** The instruction and the leave-by line disappear and the object's title
returns: no last-known time, no "about". The guidance block keeps its repairs, "Travel estimate
is out of date" and "The activity or reviewed travel plan changed. Recalculate before using
this leave time." (`TravelGuidanceView.swift` lines 127–130, 202–207).

**Flights.** A flight works back from "the earliest required reviewed milestone ... Departure
is not a substitute" (PRD line 171; line 420). Only an estimate whose `readinessMilestone` and
signature match the reviewed target qualifies (`TravelService.swift` line 32;
`TravelGuidanceView.swift` lines 420–423), naming `TravelReadinessTarget.milestone`, the
earliest reviewed candidate (`TravelReadinessPlanner.swift` lines 36–69). A receipt has no
milestone field (`LeaveAlertService.swift` lines 199–211). On main no Today path supplies a
readiness target: the one guidance mount passes none (`ContentView.swift` lines 3166–3174), and
the ordinary path "anchors travel to departure instead of airport readiness"
(`docs/ai-native-release-plan.md` line 106). No flight instruction until one reaches Today.
Set alert stays on that ordinary path, so a flight's alert can still work back from departure;
that gap is main's, not this pass's.

**Everything else.** Minder-owned activities have no source on main: guidance resolves only
Calendar members (`TodayTravelDuplicateResolver.swift` lines 97–104), the card says "Travel
time is not available for this Minder location yet." (`ContentView.swift` lines 3238–3243), the
planner takes only a Calendar occurrence (`LeaveAlertService.swift` lines 39–53), and PR #31
guards `.calendar`. Imported tasks and non-flight trip segments have none either. Informational
and Hidden items never reach Up Next (`ContentView.swift` lines 400–406, 450–452), so their
alerts fire without an instruction.

## 5. The rule, stated for the original Today

When the Up Next item has a leave time from an allowed source, inside the entry window and not
past, the card's title states the instruction in place of the object's title, and the header
names the departure relationship. Nothing else moves. A new Up Next item is evaluated afresh.

- **N, the countdown.** The leave time truncated to its minute minus the reference time
  truncated to its minute: the subtraction a person makes between the leave-by line and the
  status bar. Main's guidance rounds up (`TravelGuidanceView.swift` line 431) and Marquee
  rounded to nearest (tag line 106); at 4:02:10, for 4:10:40, both show 9 where the clocks
  read 8. N redraws at each minute boundary; `referenceNow` alone refreshes every 30 seconds
  (`ContentView.swift` lines 2534–2544).
- **W, the entry window.** The instruction shows only while N ≤ W; without it, a morning alert
  makes "Leave in 450 minutes" a true sentence. Decision 1.
- **Governing source.** The fresh estimate if there is one, else the receipt. Decision 8.
- **Time split.** Inside W the title carries the countdown. The leave-by line
  (`timeline-leave-by`, PR #31) is the only home of the leave clock time, from either source:
  on the receipt path it also says when travel was checked, and outside W it carries the
  countdown, so PRD line 174 holds at any distance. The card names what the time works back
  from once: the buffer line or readiness summary on the estimate path
  (`TravelGuidanceView.swift` lines 218–223), else the leave-by line, from the receipt's
  `arrivalTarget` (`LeaveAlertService.swift` line 209). Inside W the timing line keeps the start
  as a labeled clock time and drops "· in 45 minutes" (`TodayCardItem.swift` lines 243–246).
- **Person.** When `peopleLabel` (`TodayCardItem.swift` lines 84–94) is set and absent from the
  title, the instruction carries it and the person line (`ContentView.swift` lines 3111–3115;
  the harvest's `:3041`, line 69, before later edits) is not drawn. Marquee's containment check
  is at tag `TodayPresentation.swift` lines 253–260. Never inferred. On device an imported event's
  label is always empty (`CalendarService.swift` line 157; `TodayCardItem.swift` line 87) and
  Later rows show no person (`ContentView.swift` lines 3546–3561), so a name appears only inside
  a title. Fixtures carry names (`PilotFixtures.swift` lines 21, 39, 57); finding 2 came from
  them. Decision 9.
- **Zero and after.** At N = 0, leave now, for that minute. From N = −1 the object's title and
  "Up Next" return, and the leave-by line keeps the passed time, marked as passed, until the
  start or until the source lapses. Decision 2.
- **Precedence.** A live Right Now card keeps first place and its content (PRD lines 156, 160);
  the instruction stays on Up Next below it. Marquee's current object also won (tag
  `TodayPresentation.swift` line 76). Decision 4.

"As today" means `main` plus PR #31. "Split" means the time split above.

| # | Situation | Source | Title and header | Countdown, clock, start | Person | Zero, after, precedence |
|---|---|---|---|---|---|---|
| A1 | Now idle, next exists | Fresh estimate | Instruction; departure header | Split | Person rule | N = 0 reachable, then the passed-time rule |
| A2 | Now idle, next exists | Pending receipt | Instruction, if the render-time checks pass | Split; leave-by line says when travel was checked | Person rule | Ends at alert delivery, five minutes before the leave time (`PendingLeaveBy.swift` line 17). Decision 3 |
| A3 | Now idle, next exists | Both | Instruction from the estimate | Split, from the estimate; decision 8 if the alert differs | Person rule | As A1 |
| A4 | Now idle, next exists | Stale or changed estimate | Object title; "Up Next" | As today; guidance shows its repair | As today | — |
| A5 | Now idle, next exists | None | Object title; "Up Next" | As today; no leave wording (`native-test-strategy.md` line 116) | As today | — |
| B1 | Something happening now | Fresh estimate | As A1, on Up Next below an unchanged Right Now card | Split | Person rule | As A1; Right Now first |
| B2 | Something happening now | Pending receipt | As A2, below Right Now | As A2 | Person rule | As A2; Right Now first |
| B3 | Something happening now | Both | As A3, below Right Now | As A3 | Person rule | As A1; Right Now first |
| B4 | Something happening now | Stale or changed | As A4 | As A4 | As today | Right Now first |
| B5 | Something happening now | None | As A5 | As A5 | As today | Right Now first |
| C1 | Leave time passed, not started | Fresh estimate | Object title; "Up Next" | Leave-by line shows the passed time, marked passed; timing line regains its interval | As today | Until the start or staleness. Decision 2 |
| C2 | Leave time passed, not started | Pending receipt | Unreachable: the receipt stopped at delivery and is deleted at the next foreground | — | — | — |
| C3 | Leave time passed, not started | Both | As C1 | As C1 | As today | As C1 |
| C4 | Leave time passed, not started | Stale or changed | As A4 | As A4 | As today | — |
| C5 | Leave time passed, not started | None | As A5 | As A5 | As today | — |
| D1 | Event has started | Fresh estimate | No instruction. The item is in the Right Now card (`ContentView.swift` lines 2506–2510); its estimate was reset when Up Next changed (lines 1086–1088) | Current timing, as today | As today | Up Next holds the following item, by its own row |
| D2 | Event has started | Pending receipt | No instruction: delivery precedes the start | As D1 | As today | As D1 |
| D3 | Event has started | Both | As D1 | As D1 | As today | As D1 |
| D4 | Event has started | Stale or changed | As D1 | As D1 | As today | As D1 |
| D5 | Event has started | None | As D1 | As D1 | As today | As D1 |
| E1 | Flight, reviewed milestone | Estimate with the milestone | Instruction naming the milestone, never departure. Unreachable on main's Today | Leave-by line: leave time, milestone, and its time | None on trips (`TodayCardItem.swift` lines 90–91) | As A1 |
| E2 | Flight, reviewed milestone | Pending receipt | Object title: a receipt has no milestone. PR #31's line, which would show it on a calendar flight, stays off | As today, without the leave-by line | As today | — |
| E3 | Flight, reviewed milestone | Both | As E1 if the estimate has the milestone; the receipt is ignored | As E1 | As E1 | As E1 |
| E4 | Flight, reviewed milestone | Stale or changed | Object title | Guidance repair (`TravelGuidanceView.swift` lines 127–130, 187–193) | As today | — |
| E5 | Flight, reviewed milestone | None, or an ordinary estimate without the milestone | Object title | Guidance offers Calculate travel time (lines 195–196), or shows the ordinary estimate's source and drive lines; no leave-by line, since that time works back from departure | As today | — |
| F1 | Minder-owned next item | Fresh estimate | Unreachable on main | — | — | — |
| F2 | Minder-owned next item | Pending receipt | Unreachable on main | — | — | — |
| F3 | Minder-owned next item | Both | Unreachable on main | — | — | — |
| F4 | Minder-owned next item | Stale or changed | Unreachable: no estimate can exist | — | — | — |
| F5 | Minder-owned next item | None | Object title; "Up Next" | Fallback line (`ContentView.swift` lines 3226–3244) | As today | — |

The header keeps its `.title3` bold style (`MinderSectionHeader.swift` line 15), the card
title's size (`ContentView.swift` line 2701), though S2 calls the eyebrow "a small changing
label" (line 381). Putting the interval before the object's name reverses principle 3 (lines
228–231), as rule 5 and H9 allow here; if the conformance review reads that as a rule break,
`DIRECTION.md` line 148 requires a Ledger row citing the Thesis, added by the implementing
change. Outside the table: a hybrid event whose handoff is Join (decision 11), and a later item
whose leave time precedes the next item's start (decision 12).

## 6. What the sentence must and must not do

Semantics only; `DIRECTION.md`'s Content reads table is empty (lines 150–160). It must:

1. Be an imperative in exact minutes. Marquee's reason holds: "An imperative ('leave now')
   needs the exact minute; rounding it to 'leave in 1 hour' would make the instruction less
   actionable, not more legible" (tag `TodayPresentation.swift` lines 90–98). W keeps it near.
2. Name the object by its verbatim title, a read-only source fact (`DIRECTION.md` line 99), and
   read correctly for any title, including a verb phrase ("Pick up from Montessori",
   `PilotFixtures.swift` line 60) or a placeholder ("Untitled event", `CalendarService.swift`
   line 160). A title embedded mid-sentence makes the sentence depend on its grammar.
3. Name the person without altering the name; a multi-person label is comma-joined
   (`TodayCardItem.swift` line 89), which a possessive cannot carry.
4. For a flight, name the milestone, never departure. Current milestone names are system voice,
   such as "reviewed departure-based target" (`TravelReadinessMilestone.swift` lines 9–18).
5. Agree with the wall clock, by N, and take plurals from the system (Marquee hand-built them,
   tag line 107).

It must not explain the app; the notification's composer sets the bar: "nothing here explains
how Minder computed it" (`LeaveAlertService.swift` lines 107–111). It must not hedge or round,
mention a gate, delay, cancellation, or check-in rule (PRD lines 178, 424), carry urgency by
color, weight, or motion alone (`DIRECTION.md` line 72), or come from a model.

Candidate strings, not content-read: "Leave in 9 minutes for Leo's soccer" (ADR-0017 line 74);
"Leave in 5 minutes for Gymnastics" (Marquee, faulted by finding 2); "Leave in 5 minutes for
Maya's Gymnastics" and "Maya: leave in 5 minutes for Gymnastics" (the reviewer's remedies,
lines 66, 117); "Leave now for Gymnastics". Leave-by line: "Leave by 4:10" (PR #31) and the
notification's "To arrive by 3:40" (`LeaveAlertService.swift` line 119). Header: "Before you
leave" (S2 line 129), which over "Leave in 9 minutes" says "leave" twice and whose source frame
sets it over a packing task, "Pack water bottles · Before pickup"
(`captures/reference-2026-09-01/prototype-chatgpt-03.jpg`, opened this session).

Tests assert role, state, and the presence of the countdown and the leave clock time, as values
from the fixture, never the words, until a content read is recorded
(`docs/definition-of-done.md` line 10).

## 7. What this pass refuses

- An invented, default, stale, changed, or unverified time as the instruction (PRD lines 177,
  421, 710).
- Calculating to keep it alive: no location request, MapKit call, or background refresh. The
  audit's auto-calculation (`job-departure.md` line 81) is a separate product change, the
  notice contract refuses it for the same fact (`day-ahead-local-slice.md` lines 160–164), and
  background work is not a correctness dependency (ADR-0018 lines 32–37).
- A model-written sentence. A model "never invents a gate, delay, cancellation, check-in rule,
  property policy, or operating deadline" (PRD line 178), "cannot create a relationship,
  projection" (`ai-native-release-plan.md` line 465), and is not "a second authority over the
  day" (ADR-0008 line 30). The sentence is a fixed template over typed values.
- A second slot: no card, banner, badge, notice, or Minder noticed entry repeats it, and if
  `leaveTimeReady` ships, the two never render for one occurrence (`day-ahead-local-slice.md`
  lines 108–110). No color-only urgency (`DIRECTION.md` line 72).
- Copy that explains the app, including a provenance line; main keeps provenance in Details
  (`ContentView.swift` line 3109; `MinderUITests.swift` lines 1491, 1546).
- A new control: no "I'm leaving", snooze, or dismiss. Minder cannot observe a departure.

## 8. Object, action, and state

No new object. **Imported calendar event** (`DIRECTION.md` line 99): the instruction is
Minder-local, since "`leaveBy` is a Minder-owned projection, never a source fact"
(`ai-native-release-plan.md` line 464) and leave time is a Minder detail (`docs/terminology.md`
line 9). No source change (PRD lines 669, 709), no completion (ADR-0016 line 12), no action.
The row lists Join, Directions, Open in Calendar, and Details; the alert controls behind the
receipt (`TravelGuidanceView.swift` lines 233–270) are not listed, a gap that predates this
pass. **Trip segment** (line 102): the milestone is readiness, "a separate fact from the
segment", worked back from reviewed milestones and allowances (PRD lines 418, 420), never
status (line 424). **Minder activity** (line 100) and **per-activity attention** (line 103) are
unchanged; only Priority items reach Up Next (`ContentView.swift` lines 400–406).

## 9. Accessibility

- **VoiceOver.** The header, then the instruction as the card's first element, then visual order
  (`experience-brief.md` lines 373–374). The label holds the object and the person; the value
  holds the minutes as a number. A tick changes the value without moving focus or announcing,
  and entering or leaving the state keeps focus on the title element. Checked on device, since
  identifiers are not a VoiceOver pass (`native-test-strategy.md` line 148). The Up Next header
  has no heading trait (`MinderSectionHeader.swift` lines 12–24), unlike Right Now's
  (`RightNowCard.swift` line 74); this pass adds none.
- **Targets.** No new control; existing ones keep 44 points (PRD line 148;
  `TravelGuidanceView.swift` lines 228, 265).
- **Dynamic Type.** At Large on the capture device, the whole instruction and the leave-by line
  sit in the first screen, below the day header and the quiet line, untruncated. At
  Accessibility XXXL the instruction has no line limit or ellipsis, its countdown is on the
  first line, and no control clips (`native-test-strategy.md` line 142). No fold claim is made
  at XXXL, where build 13's header alone took about 55% of the screen (`experience-brief.md`
  line 75), or for Up Next under a live Right Now.
- **Increase Contrast.** The instruction and leave-by line use full-strength `MinderInk`, not the
  0.72 and 0.70 opacities of the timing and person lines (`ContentView.swift` lines 3097, 3114).
  Neither ink color set has a high-contrast variant, so reduced-opacity text gains nothing from
  the setting (S1, `today-build13-sim-cold.md` line 386).
- **Reduce Motion.** No rolling digits, pulse, or color shift as N falls; entering and leaving
  the state is at most a cross-fade (`experience-brief.md` lines 347–353).

## 10. Removed, combined, demoted

Closeout item 6 (`docs/definition-of-done.md` line 56). Inside W: the object title is replaced
(`ContentView.swift` line 3091, via lines 2699–2703) and its name moves into the instruction;
the header "Up Next" (line 2689) is replaced; the timing line loses its interval and keeps the
start as a labeled clock time; the person line (lines 3111–3115) is combined into the
instruction when the instruction carries it. In every state, `TravelGuidanceView`'s leave line
(lines 210–214) is removed, since it would state the leave time a third time; its clock moves
to the leave-by line, and its countdown to the title inside W and to the leave-by line outside.
Staying: "Source: Apple Maps · calculated …" (line 216), which PRD line 175 requires; the
drive-and-buffer line (221) or readiness summary (219); Set, Update, and Cancel alert and Maps
(233–270); the repairs; location; the action row; the quiet line; the Right Now card; Later.
Added: nothing a person can tap.

## 11. Representative states and capture recipe

The representative states are S1's (`docs/design/redesign-plan.md` lines 79–93), though
`docs/definition-of-done.md` line 9 and README lines 22–23 point to `DIRECTION.md`, which has
none. None of them is a departure state; this pass adds the rows below.

No `-uiTest` argument on main seeds an estimate or a receipt. Marquee's
`-uiTestDepartureWindow` seed (tag `ContentView.swift` lines 3467–3494) must not be copied: it
departs at fixture time plus five minutes, drives twelve, and arrives at the start, so on main
it fails `estimateMatchesCurrentTarget` and shows the changed-plan message. A new seed is
DEBUG-only and never on a normal launch (`native-test-strategy.md` line 158), labels its travel
value synthetic (line 156), and is consistent: departure plus drive equals arrival, arrival
equals the start minus five minutes, `calculatedAt` is within ten minutes of the reference
time, and the activity has the exact destination its fingerprint names (the fixture Gymnastics
has none: `PilotFixtures.swift` lines 15–32; `ContentView.swift` lines 3187–3190).

| Rows | Simulator | Device |
|---|---|---|
| A5 | `-resetPilotData -uiTestPilotDay -uiTestCalendarFixture no-access` (`ScreenReviewCaptureUITests.swift` lines 231–248) | An upcoming event at a routable place, before Calculate |
| B5 | The same, plus `-uiTestMixedDay` | An upcoming event during another |
| E5 | As A5, plus `-uiTestTravelGuidanceDuplicate` (line 218) | A calendar flight with a map place |
| F5 | No fixture; add a timed Minder activity with a location during the run | The same |
| A1, B1, A3, B3 | None on main, so device only today; the estimate seed above would add it | Choose a map place, Calculate travel time, capture within ten minutes |
| A2, B2 | None on main, so device only today; a receipt seed would add it, and reconciliation does not run under fixtures (`ContentView.swift` line 2564) | Set an alert through the real flow; capture before its delivery |
| A1 at N = 0, C1 | None on main; an estimate seed with the leave time at, then before, the reference time | Calculate near the leave time; capture at and after it |
| A4, B4, E4 | None on main; an estimate seed with `calculatedAt` ten minutes old (E4 adds `-uiTestTravelGuidanceDuplicate`) | Wait ten minutes |
| D1 to D5 | None on main; any seed above whose event has started | Re-capture the A1 or A2 event after it starts |
| E1, C2, F1 to F4 | Not reachable on main | Not reachable on main |

- **Variants.** Accessibility XXXL (`-UIPreferredContentSizeCategoryName
  UICTContentSizeCategoryAccessibilityXXXL`, `ScreenReviewCaptureUITests.swift` line 124) and
  Increase Contrast (`simctl ui` with `increase_contrast`, lines 130–136), each of A1 or A2 and
  of B1 or B2; on device, through Settings.
- **Status bar.** Set the simulator clock to the reference time with `xcrun simctl status_bar …
  override --time`, as `tools/capture-app-store-screenshots.sh` lines 58–59 and
  `scripts/record-tour.sh` lines 37–41 do. `PilotFixtures.now` is 3:00 PM (lines 6–12);
  `-uiTestAppStoreDay` uses 9:41 today, so its date agrees too (lines 82–93). The fixture clock
  never advances (`ContentView.swift` lines 2535, 2550).
- **Device.** Device only, until seeds exist, because the estimate needs a location fix and a
  MapKit ETA and the receipt comes only from that estimate (§ 4); MapKit and notifications need
  a named iPhone (`docs/definition-of-done.md` line 12). An Xcode install carries a build number
  no release uses (`AGENTS.md` lines 13–16), named in the manifest and the review's `build`.
- **Output.** `docs/evidence/screen-reviews/captures/today-departure-physical/` and
  `captures/today-departure-sim/`, each with a `MANIFEST.md` giving, per image, the row, the
  source, the reference time, and whether the travel value is live, seeded, or absent.

## 12. Tests

Existing tests the pass changes:

- `testTodayShowsOneMixedTimelineWithoutInventedTravel` (`MinderUITests.swift` lines
  1481–1566) asserts copy in its negatives, "Leave in 12 min · 3:27 PM" and "18 min estimated
  drive · synthetic" (lines 1564–1565), which pass whatever renders. They become semantic:
  with no source, no instruction or leave-by element exists.
- `testClearRightNowNamesTheClearWindowWithoutRepeatingUpNext` (lines 656–686) stays. A
  departure sibling checks order and no-repeat by identifier; the exact-label count (lines
  681–685) cannot see a title inside a sentence.
- `testCoalescedTripKeepsCalendarTravelGuidanceVisibleInUpNext` (from line 350) adds that the
  flight shows no instruction element.
- The Up Next "Gymnastics" assertions (lines 477, 519, 928, 3718) hold while their arguments
  seed no source, so seeds get arguments of their own.
- PR #31's `PendingLeaveByTests` (lines 16–33 on its branch) stand under today's rule;
  `alertThatAlreadyFiredShowsNothing` (lines 26–29) changes under decision 3 (b). The
  render-time checks and the flight refusal add cases.
- `LeaveAlertServiceTests` (fifteen tests) and `TravelServiceTests` change only if a decision
  changes receipt lifetime or calculation; `reconciliationExpiresAReceipt` (line 149) first.

New pure-function tests. The rule is a pure value, named by the implementer, over: the Up Next
item's kind and identity; whether it is current or needs airport readiness; the estimate; the
receipt; the activity's start and destination; the unavailable calendars; W; the person label
and title; and a fixed reference time. One case per row, A1 to F5, plus: N = W and W + 1, and
N = 1, 0, −1; an estimate 9:59 and 10:00 old (`isStale` uses `>=`, `TravelService.swift` line
57); a receipt delivered exactly at the reference time (`PendingLeaveBy` uses `>`); a leave time
of 4:10:40, giving N = 8 at 4:02:10 and N = 0 at 4:10:20; estimate and receipt equal, and a
minute apart; a receipt with a moved start, a changed destination, or an unavailable calendar;
a person label empty, contained in the title in another case, or holding two names; a flight
with and without a milestone; a Minder-owned item.

Semantic UI assertions on seeded states: the instruction element is on the Up Next card below
the quiet line or the Right Now card; the leave-by element contains the seeded time as the app
formats it (a value, not wording); the instruction's value equals the expected N; the guidance
leave line is absent; with no source, neither element exists.

## 13. Rendered acceptance

Both reviews are required, and neither proves the other (`README.md` line 21).

- **Cold.** `kind: cold`, `cold: true`, frontmatter per README lines 7–19. The reviewer did not
  build the pass and has not read this brief. Device captures of A1 or A2, A1 at N = 0, C1, A4,
  A5, B1 or B2, E5, F5, one D state, and both variants, one verdict per state. Labeled simulator
  frames of seeded states may be added; they do not replace device frames of A1, A2, and B.
- **Conformance.** `kind: conformance`. A different reviewer reads `DIRECTION.md`, ADR-0019, the
  harvest decisions, and this brief, then checks every reachable row of § 5 against the
  captures, including three agreements: the countdown with the status bar, the countdown with
  the leave-by line, and the leave-by line with the alert's notification.
- **Independence.** Implementer, cold reviewer, and conformance reviewer are three different
  sessions or people (README line 13).

## 14. Open decisions for Nino

**Decided 2026-09-25.** Nino accepted the recommendations below ("ok"). As settled:

1. W is 30 minutes (a).
2. "Leave now" for the leave-by minute, then the object's title, with the passed time on the
   leave-by line until the start (b).
3. The receipt lasts until the leave time, re-verified at render (b). This changes PR #31's
   rule and the reconciler, so the pass is no longer presentation-only: the `refit` claim in
   the header no longer holds for this part, and the reconciler change needs its own tests.
4. A live Right Now card keeps first place, unchanged (a).
5. The broken-source failure leads; the instruction stays on Up Next below it (a).
6. PR #31 lands first, rebased onto the lighter cards, with its two fixes: no receipt time on
   a calendar flight, and the render-time checks (a).
7. The estimate and receipt paths ship together (a).
8. When they disagree, the estimate governs and the alert's time shows beside Update alert (a).
9. The person is named in a form that leaves both the name and the title unaltered; the exact
   form goes to the content read.
10. A receipt may carry the imperative, with the leave-by line saying when travel was checked
    (a).
11. Join or Directions on a hybrid event: still open; the brief made no recommendation.
12. A later item's departure before the next item starts: still open; no recommendation.

The options and costs below are kept as written.

1. **Entry window W.** (a) 30 minutes, the window already set for this fact as a notice
   (`day-ahead-local-slice.md` line 158). (b) 60 minutes, where Marquee's formatter stopped
   counting minutes (tag `TodayPresentation.swift` lines 155–157). (c) Five minutes from the
   alert's delivery, which needs decision 3 (b). Wider shows bigger numbers; narrower shows the
   instruction less often. Recommendation: (a).
2. **Leave now, and after.** (a) Revert at the leave time, as Marquee did (tag line 78). (b)
   "Leave now" for the leave-by minute, then the object's title, with the passed time on the
   leave-by line until the start. (c) "Leave now" until the source lapses, as main's guidance
   does (`TravelGuidanceView.swift` lines 124, 431–432), which tells a late person "now" for up
   to ten minutes. Recommendation: (b). On `origin/feat/watch-glance`, whose commits match #43
   (`implementation-handoff.md` line 66), the leave Live Activity reads "Leave time has passed"
   in that state.
3. **The receipt's last five minutes.** The alert fires five minutes before the leave time;
   then `PendingLeaveBy` yields nothing and the next foreground deletes the receipt
   (`LeaveAlertService.swift` line 321; `ContentView.swift` lines 2592–2593), so opening Minder
   from "Leave by 4:10 — Gymnastics" shows no leave time. (a) Accept it. (b) Keep the receipt
   until the leave time, re-verified at render; that changes PR #31's rule and the reconciler
   and ends the refit. Recommendation: (b), so Today and the notification agree when both are
   read (PRD line 458).
4. **Precedence against a live Right Now object.** (a) Right Now first and unchanged; the
   instruction on Up Next. (b) Right Now also says when the leave time falls before its end,
   putting a second object's sentence in the live card. (c) The instruction first, against PRD
   line 156. Recommendation: (a).
5. **Precedence against the companion pass**, "a broken source takes the top slot" (forward
   link, being written in parallel: `docs/design/briefs/broken-source-top-slot.md`). The two
   must not both claim the top of the screen at once. (a) The failure leads, and the
   instruction stays on Up Next below it while the next item's calendar is available. (b) The
   instruction leads inside some number of minutes. (c) Marquee's rule: any failure takes the
   slot and the departure goes (tag `ContentView.swift` lines 1279–1291). If the next item's
   own calendar is unavailable, its receipt is kept but unverifiable (`LeaveAlertService.swift`
   lines 325–327) and shows nothing under every option. Recommendation: (a): "When the list on
   screen is incomplete, that fact outranks the list" (`experience-brief.md` line 449).
6. **Sequencing against PR #31.** #31 is built on `7f9ec91`, before the lighter cards
   (`4689281`), and needs a rebase: `timelineContextContent` now defaults to
   `showsProvenance: false` (`ContentView.swift` line 3109). As written it would show a
   departure-anchored receipt time on a calendar flight and keep a moved event's old time until
   the next foreground. (a) Land #31 first with those two fixes; this pass then adds the
   estimate source and the far countdown to its line. (b) Fold #31 into this pass and review
   the line once. Recommendation: (a): #31 is built, approved (harvest lines 14–15), and small.
7. **Which path ships.** The estimate lasts ten minutes after a tap; the receipt is where the
   instruction will usually come from. On device a receipt is made from a live estimate, so one
   session captures both. (a) Both together. (b) The receipt path first. (c) Wait for automatic
   calculation, a separate product change. Recommendation: (a), though no device record of a
   live estimate exists yet (`requirements-traceability.md` line 286).
8. **Estimate and receipt disagree.** (a) The estimate governs, and the alert's time shows
   beside Update alert (`TravelGuidanceView.swift` lines 246–254) until the person updates it.
   (b) No instruction until they agree. (c) The receipt governs, as the notification will.
   Recommendation: (a).
9. **How the person is named.** A possessive, a name prefix, or a trailing "with"; the
   orchestrator gave this to the owner (review lines 138–145). Recommendation: a form that
   leaves the name and the title unaltered (§ 6).
10. **An old receipt.** Minder never "turns stale location or traffic into a current
    recommendation" (PRD line 421), and alerts are often set hours ahead. (a) The receipt may
    carry the imperative, with the leave-by line saying when travel was checked, as the
    notification does. (b) It carries only the leave-by line, and the imperative needs a fresh
    estimate. Recommendation: (a): the alert is the person's own reviewed plan (FP-4) and
    states its age.
11. **Join and a leave time on one event.** A hybrid event's handoff is Join
    (`ContentView.swift` lines 3341–3347); Marquee had no Join (tag `TodayActions.swift` lines
    52–56). Keep Join, or show Directions inside W. No recommendation.
12. **A later item's departure before the next item starts.** Only Up Next is considered
    (`ContentView.swift` lines 454–457); the later alert still fires. No recommendation.

## 15. Sources

Every repository file cited above was read in this session at `1d07fbe` (branch
`claude/trusting-newton-jny0dl`), whose Swift sources equal `main` at `9b2c10c`, including the
`MinderInk` and `MinderSecondaryInk` color sets, `MinderTests/LeaveAlertServiceTests.swift`,
`tools/capture-app-store-screenshots.sh`, and `scripts/record-tour.sh`. Short names: PRD is
`docs/product-requirements.md`; S2 is `docs/design/experience-brief.md`; S1 is
`docs/evidence/screen-reviews/today-build13-sim-cold.md`; the harvest is
`docs/design/marquee-harvest.md`; the recommendation is
`docs/design/recommendation-2026-09-01.md`; README is `docs/evidence/screen-reviews/README.md`.
Screen reviews and `captures/` without a path are under `docs/evidence/screen-reviews/`,
`concepts/` is under `docs/design/`, and Swift files are under `ios/Minder/`. Read elsewhere:
PR #31 at `442bc9a` on `origin/port/leave-by-on-card` (`PendingLeaveBy.swift`,
`PendingLeaveByTests.swift`, and its `ContentView.swift` diff from `7f9ec91`); Marquee at tag
`archive/marquee/s8/marquee-conformance` (the cold review, `Today/TodayPresentation.swift`,
`ContentView.swift`, `TodayActions.swift`); and the `DIRECTION.md` diff on
`origin/feat/watch-glance`.
