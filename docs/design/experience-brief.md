# Experience brief — Today

S2 of [`docs/design/redesign-plan.md`](redesign-plan.md). This file settles the character
questions `DIRECTION.md` left open and states the rules the three S5 concepts are drawn
against. It does not choose a visual system. S6 does that, and Nino makes the selection.

Every claim below names the file and line, or the capture, that decides it. Where the
deciding evidence is a capture, the capture is named by filename in
`docs/evidence/screen-reviews/captures/`.

The S1 cold review is `docs/evidence/screen-reviews/today-build13-sim-cold.md`, committed
at `0614075`, verdict **revise** on all eleven states. It was written by a reviewer with no
repository access, and it is quoted here rather than paraphrased.

## Surfaces

The four surfaces this brief governs. A screen-composition reviewer reads this list and
expects a concept to answer for each one.

- Today: The day, from the current moment forward. The only surface the Thesis is
  written about, and the only one all three concepts compose in full. Captured at
  `build13-sim/01`, `02`, `03`, `04`, `05`, `06`, `08`, `09`, `10`.
- Add-activity review sheet: The confirmation boundary between typed, pasted, or
  dictated input and saved data. `docs/terminology.md` line 16 names the reviewed
  proposal a "Review draft"; PRD line 162 keeps drafts inside an explicit review
  boundary. Captured at `build13-sim/11-add-activity-review-sheet.png`.
- Activity details sheet: Where source facts and Minder-owned details sit next to each
  other with the authority line visible between them. Captured at
  `build13-sim/12-activity-details-sheet.png`. The cold review rates its authority split
  "the clearest model communication in the build" and finds two defects inside it, recorded
  in the object, action and state section below. No S5 concept composes this sheet.
- Calendar setup: Selecting calendars, setting each one's attention role, and
  recovering from a source failure. `ios/Minder/Minder/CalendarSetupView.swift` line 30
  sets its navigation title to "Calendar setup", and `ContentView.swift` line 1867 is the
  entry point Today offers when a source breaks. **Not captured.** No file in
  `build13-sim/` shows it, so every claim about it here is read from source, not from a
  rendered screen, and a concept's treatment of it is unverified.

## The job in five questions

Minder's own wording, from the Thesis in `DIRECTION.md` and FP-1 in
`docs/product-requirements.md` line 155.

A person opens Today and, in under five seconds, gets five answers:

1. **What is happening now?**
2. **What is next, and when do I have to move?**
3. **Who is it with, and where?**
4. **What is the one thing I can do about it?**
5. **Can I trust what I am looking at?**

Question 5 is the one a calendar app usually leaves out and the one Minder is built
around. `docs/product-requirements.md` line 15: "Imported source facts remain read-only by
default." The person has to be able to tell what Minder knows from what Minder was told,
without reading an explanation. Verified directly in the PRD this session, not relayed.

Question 4 has a legitimate answer of "nothing." An imported meeting you are sitting in
has no action. A concept that manufactures one to fill the slot fails the job.

## Character

`DIRECTION.md` marks H1 through H10 as hypotheses and says S2 confirms or rejects each
one. Nine are settled below. One is rejected as not independently decidable.

`docs/design/redesign-plan.md` S2's gate says no hypothesis may remain marked as a
hypothesis; the brief that commissioned this file asks for "confirmed / rejected / still
open." Both are honored: nothing is left open, and the one hypothesis that could not be
decided on its own is rejected with the reason, rather than carried forward.

| # | Hypothesis | Verdict | What decided it |
|---|---|---|---|
| H1 | Calm over Cheerful | **Confirmed** | `build13-sim/04-dense-mixed-day.png` puts a saturated pink "Now" pill in the top-right of the dominant card and a colored emoji tile beside the title. `reference-2026-09-01/prototype-chatgpt-01.jpg` marks the same relationship with a 6-px low-chroma dot and the word "NOW" in plain caps. The pill is the loudest thing on a screen whose subject is a library study block. |
| H2 | Adult over Cute | **Confirmed** | Emoji are load-bearing identity in the current build: a books emoji tile in `04`, a flower emoji tile on the Gymnastics row in the same capture, a sparkle prefixed to the draft title in `11-add-activity-review-sheet.png`. No prototype frame uses an emoji anywhere. `prototype/DESIGN.md` line 77 permits family-chosen emoji but requires a visible name beside it; the current build promotes the emoji to a 44-pt tile and demotes the name. |
| H3 | Focused over Dashboard | **Confirmed** | `05-empty-day.png` renders six chrome elements above the fold on a day with nothing in it: title, date, provenance line, a Right Now card reporting emptiness, a two-button creation row with an overflow, a seven-day rail, and a "Schedule" header with a Filters control. Anti-goal 1 in `DIRECTION.md` already refuses a status board; the empty state is where the refusal is measurable, because nothing but the board is left. |
| H4 | Compact over Oversized | **Confirmed** | `08-accessibility-xxxl.png` spends roughly the top 55% of the screen on the title, the family and date line, and the provenance line, before any activity appears. Zero day items are fully legible above the fold. At content size Large, `04-dense-mixed-day.png` gets one. |
| H5 | Tonal over Pastel | **Confirmed, with a separation the prototype does not make** | See below. Confirmed as a claim about *chroma*, not about *luminance*. |
| H6 | Restrained over Bordered | **Confirmed** | `01-active-imported-calendar-event.png` draws an amber 1-px border around a white card sitting on a cream canvas, then an outlined button, an outlined pill, and an outlined disclosure row inside it. Four nested containers to separate one activity from a background it already contrasts with. Anti-goal 5 in `DIRECTION.md` refuses ornament that survives only because it looks finished. |
| H7 | Assured over Explanatory | **Confirmed** | Four instances in three captures. `01`: "Choose a place in Apple Maps. Minder uses it only after you select it; a typed Calendar location alone is not enough for a safe estimate." `01`: the section subtitle "The next priority activity in your day". `11`: "Minder saves the reviewed details shown here." `11`: "Choosing Save activity will save this activity in Minder. Calendar stays unchanged." Anti-goal 3 already refuses explanatory chrome in the steady state; none of these four appears at a moment when something is broken. |
| H8 | Premium over Homemade | **Rejected — no independent device** | The taste evidence is real: build 12 lost a side-by-side against the prototype, which is why this plan exists. But nothing in either capture set isolates "premium" from H1, H2, and H6. Every device that would carry it is already claimed by one of those three. Retained as a consequence, not as a rule. A concept that satisfies calm, adult, and restrained does not additionally need to be checked against this one. |
| H9 | One dominant object over peer cards competing | **Confirmed, and restated** | The current build honors the rule and misspends it. `01`, `05`, and `06` all give the dominant slot to a card that reports the absence of a current activity: "Clear until 5:40 PM" in `01`, "Nothing else scheduled today" in `05`. The actual next object is a peer card further down. `prototype-chatgpt-01/02/03.jpg` move the slot onto whichever object is live, changing only the eyebrow: "RIGHT NOW", "UP NEXT", "BEFORE YOU LEAVE". The cold review corroborates the rule from outside the project, having read none of the rationale: its § 6 says "Depth is used exactly once, and correctly. The RIGHT NOW card is the only element carrying a soft shadow... That single decision is the clearest piece of hierarchy in the whole system." Restated below. |
| H10 | Progressive disclosure over everything at once | **Confirmed** | The Up Next card in `01` carries, simultaneously: title, start time, countdown, a missing-destination heading, three lines of explanatory copy, a filled action button, a location, a three-part provenance line, a Details button, an attention pill, and a second Details row with a chevron. Two separate affordances on one card are labeled "Details". `prototype/DESIGN.md` line 15 already names progressive disclosure a visual rule; the rendered card does not obey it. |

### H5 is about chroma, and the prototype conflates it with darkness

This is the most consequential reading in this brief, because it decides whether a light
concept is a legitimate answer or a violation of confirmed direction.

The evidence for H5 is `prototype-chatgpt-01.jpg`, which is simultaneously **tonal** (one
low-chroma lavender doing all accent work, everything else neutral) and **dark** (a
near-black canvas). Those are two independent properties and the single capture cannot
separate them. `DIRECTION.md` names the hypothesis "Tonal, rejecting Pastel" — a claim
about saturation and about how many hues are in play, not about background luminance.

What the captures support is the chroma claim. The current build runs a cream canvas, a
lavender fill, an amber border, a pink pill, a green-and-pink emoji tile, and a purple
attention pill on one screen. That is four accent hues plus decorative color. The
prototype runs one.

What the captures do not support is a claim that Minder must be dark. Nothing in either
set tests a restrained light palette, because no such artifact exists. Treating the
prototype's darkness as confirmed direction would settle by accident the one question S5
exists to open.

**H5 is therefore confirmed as: one accent hue, low chroma, no decorative color.
Luminance is a concept-level choice and S5 must test both.** Two of the three concepts are
light for this reason.

### The five attributes that survive

Nine confirmed hypotheses, stated as five attributes in Minder's own words. A concept
reports against these five, not against the ten.

| Attribute | In one sentence | Carries |
|---|---|---|
| **Calm** | One accent hue at low chroma, spent on the thing that needs it, and nothing colored for decoration. | H1, H5 |
| **Adult** | Names and words carry identity; a picture never stands in for a name. | H2, and the residue of H8 |
| **Compact** | A device earns its space by separating two things a person must tell apart, or it is removed. | H4, H6 |
| **Assured** | The screen states facts and offers actions. It does not explain how it works, and it does not narrate its own condition unless something is broken and the person can fix it. | H7 |
| **One thing at a time** | One object is dominant, it is the object that is actually live, and everything the person did not ask for is one gesture away. | H3, H9, H10 |

### What "one thing at a time" now requires

H9 confirmed, with a correction the captures forced:

1. **The dominant slot belongs to an object, never to a report about the day.** If nothing
   is happening now, the slot moves to the next object. It is not held open by a card
   saying the day is clear.
2. **The eyebrow names the relationship, and it changes.** "Right now" when something is
   live, "Up next" when nothing is, "Before you leave" when the required action is
   departure. The prototype's three frames differ in exactly this way and in nothing else.
3. **`docs/product-requirements.md` line 160 already fixes the section order**: Right Now
   and Up Next sit ahead of chronological noise, *Minder noticed* is a top-of-day exception
   shelf holding one or two deterministic blockers and is absent when there are none, and
   *Later* is the sole future-event list. Every concept honors that order. A concept that
   lays the day out chronologically must anchor at the current moment, because a
   chronological list that starts at midnight puts this morning above Right Now.

## Anti-goals

Restated from `DIRECTION.md`, which already holds them as product positions rather than
hypotheses. The evidence column names where the current build crosses one, so a concept
can be checked against a real failure rather than an abstraction.

1. **No dashboard.** Today is not a status board about the person's day. Crossed in
   `05-empty-day.png`, where the board is all that remains.
2. **No second information architecture.** Wider screens widen the same hierarchy. Not
   crossed by the current build. Named because two comparables in S4 offer one: a
   five-tab view switcher (Calendars by Readdle) and a three-panel simultaneous layout
   (Sunsama), both refused in `curated-prior-art-2026-09-01.md`.
3. **No explanatory chrome in the steady state.** Crossed four times, listed under H7.
4. **No color-only meaning.** Not crossed today; the current build labels its states in
   words. Named because it constrains every concept's use of a "now" marker and every
   completion cue. `docs/native-test-strategy.md` line 131 makes it a test contract, not a
   preference.
5. **No decorative surface.** A border, fill, elevation, or accent appears because it
   separates two things that must be told apart. Crossed in `01`, listed under H6.

## Density target

**Set by the selected concept.** `DIRECTION.md` deliberately leaves the number unset so
the three concepts do not converge on it. What this brief fixes is the *measurement*, so
the three numbers are comparable.

### The definition every concept reports against

> An **item** is one day object: an imported calendar event, a Minder activity, a
> Minder-owned task, a source-linked task, or a trip segment. Chrome is not an item —
> not the screen title, the date, the provenance line, the date rail, the creation
> controls, a section header, a filter control, or a notice.
>
> Count the items whose **title and time are both fully within the top 852 CSS px** of
> state 04, the dense mixed day, measured from the rendered composition. Report **fully
> visible** and **partially visible** separately.
>
> Report the count twice: at content size **Large**, and at **Accessibility XXXL (AX5)**.

### The baseline this replaces

Measured from `build13-sim/04-dense-mixed-day.png` and `08-accessibility-xxxl.png`:

| Build 13, state 04 | Fully visible | Partially visible |
|---|---|---|
| Content size Large | 1 | 1 |
| Accessibility XXXL | 0 | 1 |

One caveat that keeps the comparison honest rather than flattering. Those captures are
1206x2622 px at 3x, which is **402x874 pt** — the real iPhone 17 Pro. The S5 compositions
are drawn at **393x852 pt**, which is the iPhone 16 Pro. The concepts are therefore
measured in a frame 22 pt shorter than the baseline's, so a concept's advantage is
understated, never overstated.

### How the AX5 renders are sized

iOS does not scale Dynamic Type by one ratio, and using one would make every concept's
accessibility claim wrong in the same direction. Large Title grows by 1.76x from Large to
AX5; Body grows by 3.12x. A flat 3.1x would render a 34-pt title at 105 pt instead of 60.

The per-style sizes come from Apple's Human Interface Guidelines typography page, read in
a browser this session because the page is a JavaScript application that returns no table
to a plain fetch:

| Style | Large | AX5 | Ratio |
|---|---|---|---|
| Large Title | 34 | 60 | 1.76 |
| Title 1 | 28 | 58 | 2.07 |
| Title 2 | 22 | 56 | 2.55 |
| Title 3 | 20 | 55 | 2.75 |
| Headline | 17 | 53 | 3.12 |
| Body | 17 | 53 | 3.12 |
| Callout | 16 | 51 | 3.19 |
| Subhead | 15 | 49 | 3.27 |
| Footnote | 13 | 44 | 3.38 |
| Caption 1 | 12 | 43 | 3.58 |
| Caption 2 | 11 | 40 | 3.64 |

Validated against this repository's own captures. "Harper's Day" is Large Title and appears
in both `04-dense-mixed-day.png` and `08-accessibility-xxxl.png`, which are the same
content at the two sizes. Its rendered height is 93 px and 163 px at 3x, a ratio of 1.75
against the table's 1.76.

## Hierarchy principles

1. **One object is dominant and it is the live one.** The dominant object is whatever the
   eyebrow says it is, and the eyebrow changes with the day.
2. **Section order is fixed by PRD line 160**: Minder noticed (only when it has something),
   Right Now, Up Next, Later. A concept may render these without visible headers, but it
   may not reorder them.
3. **Time is the second-strongest signal after the object's name.** Every item shows its
   time; the next one also shows a countdown, and where departure matters, a leave time
   and the milestone it works back from. `docs/product-requirements.md` FP-2 requires the
   leave time as clock time and countdown, naming its target milestone.
4. **Authority is structural, not decorative.** A person tells an imported event from a
   Minder activity by what the row offers, not by its color. The imported event has no
   completion control; that absence is the primary cue, exactly as Things 3 draws it in
   `prior-art-2026-09-01/things3-appstore-marketing.png`.
5. **Chrome sinks.** Creation controls, date navigation, and filters are reachable and
   quiet. They do not sit between the person and the first object.
6. **The provenance line leaves the top of the screen.** Source and freshness are answers
   to question 5 and belong with the object they describe, or in a single quiet indicator,
   not in a banner under the day's title where they cost three lines at AX5.
7. **Nothing is pinned in a void.** A short day fills the frame or centers its content.
   `05-empty-day.png` and `11-add-activity-review-sheet.png` both stack content into the
   top third and leave the rest blank.

## Content and microcopy principles

Derived from the copy visible in the captures. The cold review's § 5 supplies the
reviewer's own quotes; those are folded in when it lands.

The review's § 5 sorts the build's copy into three buckets. Its own words for them are
"text that explains the app rather than the day", "text that reassures rather than
informs", and "text that reads like a system rather than a person". Its § 6 summary of the
whole visual character is three adjectives: **"calm, tidy, over explained."**

Strings the review names in the first bucket, quoted from it:

- "Calendar connected · imported events stay read-only"
- "Choose a place in Apple Maps. Minder uses it only after you select it; a typed Calendar
  location alone is not enough for a safe estimate."
- "From Synthetic family calendar · Shapes my day · read-only"
- "The next priority activity in your day"
- "Minder saves the reviewed details shown here."
- "Title, time, and location come from Calendar. In Minder, you can mark this complete or
  add arrival instructions, people, notes, reminders, and tasks."

In the second, reassurance rather than information:

- "Choosing Save activity will save this activity in Minder. Calendar stays unchanged."
- "Undo is available for Personal focus time."
- "Saved Minder details stay local and may need review."

In the third, system voice rather than a person's:

- "Synthetic pilot day · no family data"
- "Optional details not added (5)"
- "Details to save"
- "Marked done."
- "Attention: Priority"

**One finding here is not a design matter and outranks the rest.** The review flags that
four captures show an event named "Test calendar appointment" at "Test location" from
"Minder Pilot Test", and says: "I cannot tell from pixels whether that string set can reach
a real user. If any of it can, it is the loudest defect in the build." That is a build
question for S3 or S7, not a concept question, and it is recorded here so it is not lost.

**What leaves.**

- **Copy that teaches the app.** "Minder saves the reviewed details shown here."
  (`11`) A review sheet that shows the details is not improved by a sentence saying it
  shows the details.
- **Copy that narrates a rule the screen already enforces.** "Choosing Save activity will
  save this activity in Minder. Calendar stays unchanged." (`11`) The guarantee is real and
  it belongs in the product; a footer paragraph is not where a person reads it.
- **Section subtitles.** "The next priority activity in your day" (`01`) explains a heading
  that says "Up Next". The review's § 3 subtractive pass puts it plainly: "The heading
  already says it. Lost: nothing."
- **Pre-emptive instructions on an unbroken screen.** The three-line destination
  explanation in `01` appears before the person has asked for directions.
- **Duplicate labels.** Two affordances both called "Details" on one card in `01`.
- **"Mark not done" as a persistent control.** Visible in `10-completed-task-with-undo.png`
  alongside an Undo banner, so the same reversal is offered twice, one of them permanently.
  `decisions/0016-imported-events-carry-no-completion-state.md` removed the imported case;
  the Minder-owned case is a copy and control decision this brief settles: completion
  reverses through Undo while the Undo is live, and afterwards through the checkbox itself.

**What stays.**

- **Words for state.** Anti-goal 4 and `docs/native-test-strategy.md` line 131 make this a
  contract. "Read-only", "Priority", "Hidden today", "Unavailable" stay as words.
- **The authority sentence, moved.** "Imported events stay read-only" is true and load
  bearing. It moves from a banner under the title to the object it describes.
- **Repair copy, when something is broken.** "A selected calendar is no longer available"
  and its recovery action are exactly what anti-goal 3 permits. The defect in `06` is
  position, not wording: the notice sits below the day rather than above it.
- **Minder's terminology.** `docs/terminology.md` governs. Activity, Minder detail, source
  calendar, review draft, one-day change. "Capture" and "Family Plan" are retired.
- **Plain time, with the emphasis reversed.** The review's § 1 is specific: "The most
  useful number on the screen is the smallest... For someone deciding whether to leave, the
  interval is the answer and the wall clock is the lookup. The weights are reversed inside a
  single line." Both facts stay. The interval leads.
- **The word for a state, renamed.** The review accepts the attention control's shape and
  rejects its label: "'Attention' reads as an alert about the item, not a field you set.
  Rename it and it becomes clear at no structural cost." The state survives; the word does
  not.

Four rules follow:

1. A sentence that describes what the screen is doing is deleted. A sentence that states a
   fact about the person's day is kept.
2. A heading and its subtitle are one line or the subtitle goes.
3. An instruction appears when the person acts, not before.
4. One control, one label, one place.
5. The relative interval outranks the wall clock whenever the person has to decide
   whether to move.

## Motion and feedback

`prototype/DESIGN.md` line 80 already sets the rule: motion is functional and confirms
capture, save, completion, and live-state change. Nothing else moves.

- **Completion.** The checkbox fills, the row's title takes a strikethrough, and a
  non-blocking Undo appears. PRD line 162 requires one accessible Undo for simple
  reversible Minder-only changes. *2026-10-06:* the strikethrough is drawn, not animated.
  Nino declined Marquee's animated completion strikethrough on 2026-09-22
  (`marquee-harvest.md` § Decisions).
- **Undo is temporary and does not push the day.** The banner in `10` inserts itself into
  the scroll flow between the date rail and the next card, moving everything below it. It
  should overlay, not displace. *2026-10-06:* the original Today shows it in a bottom safe-area
  inset, over the day; the top of the day does not move, and with no banner the end of the day
  sits where it did before. The end of the day with a banner showing was not recorded.
- **The current object's transition.** When "now" moves to the next object, the change is
  animated once so a person watching the screen sees the handoff. It is not a loop.
- **Refresh.** A source refresh shows its result, not its progress, unless it exceeds the
  point where a person would think the app had stopped.
- **Reduce Motion.** Every animation above degrades to a cross-fade or to nothing.
  `docs/native-test-strategy.md` and `prototype/DESIGN.md` line 79 both hold the
  accessibility line; a concept does not get to make motion load-bearing.
- **Nothing animates on appearance.** Cards do not stagger in. The screen is already
  answering a question when it appears.

### Today's motion brief, 2026-10-06

The rules above were written for the S5 concepts. ADR-0019 kept the original Today, and
they still hold for it. This brief applies them to that screen, using the shared motion guide
(`(a path in the author's private workspace)`). Evidence:
`docs/evidence/today-motion-2026-10-06.md`.

| | |
|---|---|
| **Reader and job** | A busy parent or caregiver who opens Today many times a day to read now and next, and occasionally sets an item's attention. Short, repeated visits: motion must never make them wait. |
| **Character and limits** | Calm, Adult, Compact, Assured, One thing at a time (§ Character). Wrong here: entrance choreography, bounce, a celebration on completion, anything that loops, and motion that reports the app's own condition (anti-goal 3). |
| **Useful motion** | Two jobs. The swipe drawer follows the finger and settles with a spring (`.snappy`), which keeps the gesture continuous. The Undo banner rises from below the screen edge after a change is saved, which acknowledges the change without covering the day for long. It stays opaque while it moves, so the day's controls never show through it. No expressive focal moment: none is earned on a working screen. |
| **Behavior** | Banner: shown only after the change is written (every `offerUndo` path in `ContentView.swift`, and the appearance editor's callbacks, follows a successful `try` or a success guard; read 2026-10-06). Enters over 0.3 s on a front-loaded ease-out curve (`timingCurve(0.16, 1, 0.3, 1)`), so it starts moving within about 0.1 s of the change and then settles; leaves over 0.2 s (`.easeIn`). It starts and ends wholly below the screen edge: its own height plus 60 pt. It stays until Undo, Dismiss, or 30 s, and has no timeout under VoiceOver. A newer change, or Dismiss revealing an older one, swaps the text in place rather than playing a second entrance. VoiceOver focus moves to it on arrival. Drawer: a sideways pan opens it; a vertical flick stays with the scroll view; it rests fully open or closed. |
| **Alternative and cost** | Reduce Motion: the drawer jumps to rest, and the banner appears and disappears with no transition attached, as before 2026-10-06. A fade, and a slide left attached with animation off, each showed stray frames (see the evidence note). Cost: one SwiftUI move-plus-offset transition and one timing curve, no dependency. Judged on iPhone: Nino approved the banner's pace and the swipe's feel on his iPhone on 2026-10-06. |

Not built, each a gap against the rules above rather than a decision:

- **The checkbox fill.** "Mark done" and "Mark not done" are two different buttons, so the
  change is a swap with nothing to animate between.
- **The current object's handoff.** Right Now changes without animation when "now" moves on.
- **Where an item went, and where it comes back from.** An attention change removes the card
  from Up Next in one frame, and Undo returns it in one frame. The
  2026-09-23 cold review (`docs/evidence/screen-reviews/up-next-swipe.md`, finding 4) found the
  change "announced, not shown". A layout transition could show it leaving; that changes how
  Today's list moves and needs Nino's call before anyone builds it.

## Native iOS strategy

The product is SwiftUI, decided in `decisions/0006-use-swiftui-for-ios-first-pilot.md`.
This section says what a concept may assume and what it must build.

**Use the system.**

- **Type.** SF via the built-in text styles, so Dynamic Type works without a table of
  custom sizes. A concept states which styles it uses by name.
- **Color.** Semantic system colors for label, secondary label, separator, and grouped
  backgrounds, so light, dark, and Increased Contrast follow the OS. A concept's palette
  overrides these only where it is making an actual argument.
- **Materials.** System materials for anything floating over content, so it behaves
  correctly over both appearances.
- **Controls.** System controls wherever one fits. `prototype/DESIGN.md` line 76 already
  says to use native typography and controls where possible.
- **Accessibility.** VoiceOver order follows visual order; every gesture has a visible
  equivalent (`prototype/DESIGN.md` line 119); 44-pt minimum targets
  (`docs/product-requirements.md` line 148).

**What is custom, and why it has to be.**

- **The dominant object's presentation.** No system component expresses "this is the one
  thing that matters right now." This is the concept's core invention.
- **The eyebrow.** A small changing label naming the object's temporal relationship.
- **The time gutter or rail**, where a concept uses one.
- **The item row's authority grammar** — what an imported event offers versus a Minder
  activity versus a task. Structural, and the matrix is the specification.

**What is refused.** Custom fonts, a custom scroll implementation, a bottom tab bar for
Today, and any control that reimplements a system control to look different.

## Light and dark

- **Both appearances are first-class.** Every concept defines a full semantic palette for
  both and names which one its compositions were rendered in.
- **Roles are stable across appearance; values are not.** A concept's palette is a table of
  roles — canvas, raised surface, primary ink, secondary ink, separator, accent, attention,
  positive — with a hex value per appearance. Meaning never moves between roles when the
  appearance flips.
- **Dark is not the dark half of light.** Elevation in dark comes from lighter surfaces;
  the canvas is a real near-black rather than an inverted cream.
- **Increased Contrast is a supported state, not a fallback.** `09-increased-contrast.png`
  exists for exactly this. Separators and secondary ink step up; the accent does not become
  a second hue.
- **The accent survives both.** One hue, adjusted in lightness per appearance, contrast
  checked against its own canvas in each.
- **No meaning is carried by appearance.** A state does not read as urgent because the
  screen is dark.

## Object, action, and state

The matrix is `DIRECTION.md` § "Object, action, and state matrix". It is the
specification; this brief does not restate it and does not amend it. Five kinds of thing:
imported calendar event, Minder activity, task, trip segment, and per-activity attention,
which is a local classification and not an object.

Three rows are non-negotiable in every concept, and two of the three were verified against
the PRD directly rather than through `DIRECTION.md`:

- **Imported calendar event: no completion control.** `docs/product-requirements.md` line
  15, read this session: "Imported source facts remain read-only by default." Line 709,
  read this session: "The EventKit adapter exposes no source-event create, update, or
  delete operation." Settled as a product decision in
  `decisions/0016-imported-events-carry-no-completion-state.md`, accepted 2026-09-01: "An
  imported Calendar occurrence has no 'done' state in Minder."
- **Task: the word covers two different objects.** `DIRECTION.md`'s Task is
  `TodayCardItem.importedTask`, source-linked, and `docs/product-requirements.md` line 437,
  read this session, holds it to "an exact reviewed action with provider result and
  recovery" — not a checkbox. The UI's own task is a Minder-owned activity with
  `scheduleKind == .task`, which is completable with a checkbox. The build13 manifest
  records this collision under "State 3 / state 10 caveat". A concept shows both and gives
  the checkbox only to the Minder-owned one.
- **Per-activity attention is visibly Minder-local.** PRD line 670 via `DIRECTION.md`:
  attention roles "never change source events." And the two things called attention — a
  per-calendar role, and a per-activity state — may not share a visual device.

The cold review's § 4 walks every control and marks each unambiguous, ambiguous, or
misplaced. The findings that land on a matrix row are mapped below. Rows marked **R** are
the reviewer's; rows marked **C** are the composition author's, read from the captures.

| Src | Finding | Matrix row | What a concept must do |
|---|---|---|---|
| **R** | The "Clear" pill occupies the same slot as the "Now" pill, so an adjective describing the day is dressed as a verb. The review calls it "the single most ambiguous control in the set." | Not an object row. It is the dominant slot in PRD line 160. | The dominant slot holds an object. It does not hold a status pill that reads as an action. |
| **R** | "Choose map place" on an imported read-only event "implies you are editing the event when you are adding a Minder side detail." | Imported calendar event, actions column | A Minder-owned detail added to a source-linked object must read as Minder-local, and must not be the loudest control on the card. |
| **R** | "Mark done" on an imported calendar event "needs to say that completion is local to Minder." | Imported calendar event, completion column | Resolved more simply than the reviewer could know: `decisions/0016` removes the control entirely, so the disclaimer is unnecessary. |
| **R** | A completed item "still holds the 'right now' slot under a banner that covers the next one", marked a defect. | Minder activity, completion column, and the dominant slot | Completion moves the item out of the dominant slot, and Undo does not cover the next object. |
| **R** | Two routes to the same detail sheet per card, "and the pair is styled differently between states." | All object rows, actions column | One route to Details. |
| **R** | On the **Activity details sheet**, "Choose map place" sits inside the section headed "Calendar · read-only", which "contradicts the sheet's own organizing idea", and the read-only Title, Location and Calendar rows are "drawn as form rows... which is the shape of an editable field." | Imported calendar event, authority column | The authority split is the sheet's best idea and the review calls it "the clearest model communication in the build". An editable action belongs under "Editable in Minder", and a read-only fact is drawn as a fact, not as a field. No concept composes this sheet, so this is a rule carried into S7, not something a composition demonstrates. |
| **R** | "Attention: Priority" sits beneath "Mark done" as two adjacent purple pills, "one an action and one a disclosure." | Per-activity attention | Attention is not rendered in the same visual family as a completion action. |
| **R** | Amber outlines both the Up Next card and the calendar failure card in one screen, so "the border color no longer carries meaning." | Not an object row | A color that marks a problem marks nothing else. |
| **C** | A completion control and a persistent "Mark not done" both appear on a Minder-owned item alongside a live Undo banner. | Minder activity, completion column | One checkbox. Undo while it is live. No persistent reverse-action button. |
| **C** | The source-failure notice renders below the day's items. | The *Minder noticed* shelf, PRD line 160, which is top-of-day | The notice moves above the day. The review reaches the same conclusion in § 8: "When the list on screen is incomplete, that fact outranks the list." |

## What this brief does not settle

- **Which Minder activity types carry a completion fact.** `DIRECTION.md` leaves the cell
  open and assigns it to S3. A meeting is attended; an errand is completed. The concepts
  show completion only on objects that unambiguously have it.
- **The density number.** By design. S6 selects a concept and its number is written into
  `DIRECTION.md`.
- **Anything about Calendar setup that a rendered screen would decide.** There is no
  capture.
- **Whether the review's finding 1 is a data defect or a validation defect.** The reviewer
  could not separate them from pixels, and neither can this file. It belongs to S3 or S7.
