# Recommendation: build Marquee, and take three rules from Lede

S6 of [`docs/design/redesign-plan.md`](redesign-plan.md), draft. The three concepts are in
[`concepts/`](concepts/README.md). The rules they were drawn against are in
[`experience-brief.md`](experience-brief.md).

**Selected 2026-09-01: Marquee, in both appearances.** The record is
`decisions/0017-today-visual-system-is-marquee-in-both-appearances.md`. Nino chose Marquee
and required a light rendering alongside the dark one; both are now in `concepts/marquee/`.
Everything below is the recommendation as it stood before he chose, kept as the argument.

The S1 cold review is `docs/evidence/screen-reviews/today-build13-sim-cold.md` at
`0614075`, verdict **revise** on all eleven states. It landed after the concepts were drawn
and before this file was finished. One of its findings changed the compositions: all three
now lead with the relative interval rather than the wall clock. It is quoted below rather
than paraphrased.

## The three in one line each

| Concept | Premise | Refuses |
|---|---|---|
| **Marquee** | The screen is a stage and exactly one object is lit. | More than one object at full size. |
| **Rail** | The day is one continuous time rail anchored at now. | The card as the unit of hierarchy. |
| **Lede** | The screen states the day's one required action as a sentence. | The object as the top-level unit. |

## Comparison

| Criterion | Marquee | Rail | Lede |
|---|---|---|---|
| **Five-second comprehension** | Strongest: one object is lit at Title 1 against a dark canvas, so the first fixation has nowhere else to go. | Weakest: one type step from Subhead to Title 3 and a marker are all that separate the current object from seven peers. | Strong but different: the answer is a sentence, so comprehension depends on reading rather than on seeing. |
| **Usefulness on a busy family day** | Shows all 8 fixture objects with 15 pt spare, so a ninth object scrolls. | Best: 133 pt spare, roughly two more objects, and the rail makes the shape of the afternoon legible at a glance. | Shows all 8 with 69 pt spare, roughly one more object. |
| **Visual coherence** | High: one surface, one accent, one hairline weight, and every device traceable to a rule. | Medium: two accent hues, `now` and `accent`, plus three argued surface exceptions. | Highest: six color roles, one rule, one underline weight, and no surfaces at all. |
| **Interaction correctness** | Correct in all six states: no completion control on imported events, checkbox plus temporary Undo on Minder-owned tasks, no persistent "Mark not done", Undo overlays. | Correct in all six, and the only concept that needed a fix during drafting, where a lead task offered both a checkbox and a "Mark packed" button. | Correct in all six, and its completion feedback is the clearest because the lede rewrites to state what happened. |
| **Native iOS fit** | Good: system text styles and system controls, with one custom component, the lit object. | Best: system type, hairlines, and semantic colors only, with no custom component at all. | Medium: text actions instead of buttons is a deliberate departure from platform convention. |
| **Accessibility** | Weakest on reaching content: at AX5 the second item's title sits 358 pt below the fold, and 304 pt are spent before the lit object's title. | Loses its premise at AX5, and spends the most before content, 410 pt, because its date heading and collapsed row both wrap. Second item 219 pt below the fold. | Best on both halves of the review's finding 3: 117 pt before the lede, second item 145 pt below the fold, and no card, rail, or gutter to lose. |
| **Trust and source clarity** | Authority rides on the lit object as a Footnote line, read while looking at the thing it is true of. | Authority is a marker plus a text cue on each meta line, so every object carries it, but quietly. | Authority is folded into the lede's own sentence, so the source and the constraint arrive as part of the answer. |
| **Implementation complexity** | Medium: one custom card component, a handoff transition, and an eyebrow that must always compute the right relationship. | Lowest: a list with a decorated gutter and a positioned line. | Highest, and the risk is not visual: every state needs a correct, plain, generated sentence, including states nobody has thought of. |
| **Product distinctiveness** | High: nothing in the category looks like this. | Lowest: it resembles Apple Calendar, Structured, and much of the category. | Highest: nothing in the category opens with a sentence. |
| **Fit to Nino's expressed taste** | Direct: it is the prototype in `reference-2026-09-01/prototype-chatgpt-01.jpg` developed properly, dark, tonal, one dominant card, two actions. | Distant on luminance and on chroma, and closest to the build he rejected in structure. | Distant on luminance and hue, warm paper against near-black, though closest on restraint. |

## The recommendation is Marquee

Three reasons, in order of weight.

**It is the only concept that satisfies the product's own acceptance criterion without
argument.** `docs/product-requirements.md` line 155 says "Right Now is the strongest
element on Today." Marquee makes that the entire design. Rail satisfies it with one type
step and a marker, which is thin enough that a cold reviewer could reasonably read the
screen as a uniform list. Lede satisfies it by replacing the object with a sentence, which
is a defensible reading of the requirement but not the plain one.

The review corroborates the one hypothesis Marquee is built on, from outside the project.
Its § 6 singles out the same device `prototype/DESIGN.md` line 82 names, without having read
it: "Depth is used exactly once, and correctly. The RIGHT NOW card is the only element
carrying a soft shadow... That single decision is the clearest piece of hierarchy in the
whole system." Marquee keeps that hierarchy and changes its mechanism, separating the lit
object from the canvas by luminance rather than by a shadow, which is the same argument
made the way a dark palette makes it.

**Its restraint is structural rather than maintained.** A dark tonal canvas with one
low-chroma accent makes the Calm and Restrained attributes nearly free: there is no second
hue to police, and a surface is visible without a border. Rail spends two hues and needs
three argued exceptions to its no-surface rule. Lede's discipline is the strictest of the
three and also the easiest for a future contributor to break, because its rules live in
copy rather than in components.

**Its failure modes are cheaper than Lede's.** Marquee can fail by being cramped or by
lighting the wrong object. Both are visible on screen and fixable in a layout pass. Lede can
fail by generating a sentence that is wrong, stilted, or absurd in a state nobody
anticipated, and that failure is invisible until a person meets it. For a product one
person ships to TestFlight, a long tail of copy states is a heavier liability than a tight
layout.

**The taste evidence points here, and it is the only taste evidence the project has.** This
plan exists because build 12 lost a side-by-side to that prototype. The recommendation does
not rest on it. `DIRECTION.md` is explicit that the preference is "a single unreplicated
observation" and should be treated as the reason to run S1 rather than as its result, and
the three reasons above stand without it.

### The cold review points at Lede on two of three counts, and this is the tension

Stated plainly rather than buried, because it is the strongest argument against the
recommendation. The review's closing section describes what a stronger version would feel
like, in three clauses:

> "It would answer the next thing, the time until it, the place and the person before the
> eye has finished landing... It would be quiet in exactly the places it is currently loud,
> so the one dark button on screen is always the thing you actually do next. And it would
> stay legible as the day fills up, the text grows, and the calendar misbehaves, because
> the parts that explain the app would give way first and the parts that describe the day
> would be the last to go."

Marquee answers the second clause best: it has exactly one filled button and it is always
the next action. Lede answers the first and third best. Its lede *is* the next thing and the
time until it, and it is the only concept with no app-explaining parts to give way and the
only one that holds its shape as text grows. The review's own three adjectives for build
13 are "calm, tidy, over explained", and Lede is the concept aimed squarely at the third.

That is a real case, and it is not answered by the reasons above. It is answered only by the
copy-generation risk, which is a judgement about what is cheap to get wrong. If Nino reads
that risk as smaller than it is stated here, Lede is the better selection and this
recommendation is wrong.

### Three rules to take from Lede

All three are portable into Marquee without changing its premise, and each is a place where
Lede is plainly better.

1. **When something is broken, the failure becomes the dominant object.** This is a change
   to Marquee, not a description of it. The rendered composition `06-marquee-dark.png` shows the
   notice *above* the lit object, which is already an improvement on
   `build13-sim/06-calendar-refresh-failure.png`, where it sits below the day and, in the
   review's words, "arrives after everything it invalidates". Lede goes further and makes
   the failure the thing the screen is about. Adopt that: a source failure takes the lit
   slot and the day's next object moves into the quiet list. `06-marquee-dark.png` does not show
   this yet.
2. **The departure state leads with the instruction, not the object.** Lede's "Leave in 9
   minutes for Leo's soccer." is a better answer than "Leo's soccer practice, leave 2:50"
   for the same reason `docs/product-requirements.md` line 159 measures the next required
   *action* rather than the next event. Marquee's eyebrow already says "Before you leave";
   let the title say the instruction when departure is the action.

3. **Name the person on the dominant object.** The review's § 1 is blunt: "Who is
   unanswerable in three of the eleven states... When the person is the reason the item
   exists, the person should not be the faintest line in the card." Lede carries "with Leo"
   and "with Maya" on its list lines; Marquee carries the person only when it happens to be
   in the title, and Rail does not carry it at all. Marquee's lit object should name the
   person alongside the place, and its quiet rows should too. Like borrow 1, this is a change
   to Marquee and no Marquee composition shows it yet.

## What each rejected concept gives up

**Not choosing Rail gives up density and the lowest implementation risk.** Rail would show a
ten-object day without a scroll and needs no custom component at all. It is also the concept
that best serves the person deciding whether the afternoon works, rather than the person
asking what is happening now. If a real busy-day test shows people surveying rather than
glancing, this is the concept that was right.

**Not choosing Lede gives up the best failure state and the best accessibility behavior.**
Lede's calendar-failure screen is the strongest single composition in the set, and it is the
only concept whose design survives Accessibility XXXL intact. It is also the only one that
answers the acceptance criterion literally. What it costs is a content system: every state
needs a generated sentence that is true, plain, and not robotic, and a bad sentence is worse
than no sentence.

**Both alternatives give up the taste evidence**, which is real but thin, and neither has
been tested against a person.

## What the review already changed

All three compositions were revised after reading it. The review's finding 2 says "the most
useful number on the screen is the smallest", and asks that the relative interval outrank
the wall clock. Marquee's lit object now reads "**In 23 minutes** · 12:15 – 1:00 PM" and its
duplicate status badge was removed in the same edit. Lede's lede now reads "Lunch with Dana
in 23 minutes." rather than "at 12:15." Rail already led with the interval on states 02 and
04 and still does not on 01 and 06, where the source name and the wall clock come first; that
two-string gap is recorded in `rail/CONCEPT.md` rather than fixed, because Rail is not the
recommendation.

Two of the review's three findings needed no change, for different reasons. Finding 1, the
review sheet that approved an activity named "Afternoon pickup" scheduled 9:00 to 10:00 AM,
is a validation or seed-data defect on a surface no concept composes; it belongs to S3 or
S7 and no selection fixes it. Finding 3's first half, that Increase Contrast currently buys
the user nothing, is a commitment in all three palettes and is **demonstrated by none of
them**, because no Increased Contrast state was rendered.

## What would change this

- **The cold review's findings 1 and 3.** They are not in hand. If either names a defect
  that Marquee's structure causes rather than cures, this recommendation is not safe.
- **A five-second test with a real person on state 04.** If Rail's uniform list reads as
  fast as Marquee's lit object, Marquee's main advantage disappears and Rail wins on
  everything else.
- **Evidence that the preference was for restraint rather than darkness.** The experience
  brief separates those two properties deliberately, because a single capture cannot. If
  Nino's preference survives a light restrained palette, Marquee's dark canvas is a cost
  rather than a feature. Answered by ADR-0017: both palettes are rendered and both ship,
  so real use tests the separation instead of this argument.
- **A decision that Minder should serve surveying over glancing.** That would select Rail
  directly.
- **Any evidence about people with low vision using this product.** Marquee is the weakest
  of the three at reaching content at Accessibility XXXL, and that is currently traded away
  on no evidence at all. The review's finding 3 names the header cost as one of the two
  accessibility fixes it wants first, and Lede is the concept that answers it.
- **A judgement that generated copy is cheaper to get right than it is stated here.** That
  single assessment is what separates the recommendation from Lede.

## What was checked, and what was not

**Checked directly this session.** `docs/product-requirements.md` lines 15, 155, 159, 160,
437, and 709, read in the file rather than through `DIRECTION.md`.
`decisions/0016-imported-events-carry-no-completion-state.md`, read in full.
`ios/Minder/Minder/CalendarSetupView.swift` line 30 for the Calendar setup surface name.
Apple's Human Interface Guidelines typography tables, rendered in a browser, for the
Dynamic Type sizes at content size Large and Accessibility XXXL. All eleven build 13
captures and all five reference captures, viewed. Density measured from the live DOM of
each composition rather than by eye, and the Large Title scaling ratio validated against
the repository's own paired captures at 1.75 against the specification's 1.76.

**Not checked, and not claimed.** Any native rendering of any concept. Any contrast ratio against WCAG. Any behavior with
VoiceOver, Reduce Motion, or Increased Contrast. Any device. Any person. State 7, the
rescheduled event, for which no fixture exists. The Calendar setup surface, for which no
capture exists. Any Increased Contrast rendering of any concept, which finding 3 asks for
and none of these compositions supplies. Whether any of these three is in fact better than
build 13, which no reviewer has yet been shown.
