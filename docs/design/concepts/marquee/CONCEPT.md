# Marquee

## Visual premise

The screen is a stage, and exactly one object is lit. Everything else is in the dark,
present and readable but plainly secondary. What the person opened Today to find is the
only thing rendered at full size, and the day continues beneath it as a quiet list.

**What Marquee refuses that the other two accept:** more than one object at full size. The
lit object is the only place a title, a full time expression, and actions appear together.
No second card competes with it, ever, at any density.

Rendered appearances: **dark and light**, eight states each, as `*-marquee-dark.png` and
`*-marquee-light.png`. Both are first-class; ADR-0017 ships both, following the system
setting. `composition.html?appearance=light` renders the light set.

## Product character

Leans on **Calm**, **Adult**, and **One thing at a time** hardest; **Compact** is the
attribute it spends rather than maximizes, because the lit object is deliberately large.

It is the direct descendant of the prototype in
`docs/evidence/screen-reviews/captures/reference-2026-09-01/prototype-chatgpt-01.jpg`,
developed against the object matrix and corrected in three places the prototype got wrong.
The three prototype frames differ only in their eyebrow, "RIGHT NOW", "UP NEXT", "BEFORE
YOU LEAVE", and that is the mechanism Marquee formalizes: the eyebrow names the temporal
relationship, and the dominant slot always holds a real object.

Corrections to the prototype it inherits from:

1. The prototype's Task frame shows "Open in Calendar" on a task
   (`curated-prior-art-2026-09-01.md` row 7 flags this). Marquee's actions come from the
   object's row in the matrix, so a task never offers a calendar handoff.
2. The prototype has no accessibility behavior at all. Marquee stacks its top row and its
   action row at accessibility sizes.
3. The prototype never shows a failure. Marquee gives the *Minder noticed* shelf the top
   of the day, above the lit object.

## Palette

Semantic roles. Values differ per appearance; meaning never moves between roles.

| Role | Dark | Light | Job |
|---|---|---|---|
| `canvas` | `#0C0B10` | `#F4F2EE` | The unlit stage |
| `surface` | `#17161E` | `#FFFFFF` | The lit object only |
| `surface-raised` | `#1E1C27` | `#FFFFFF` | Undo, sheets |
| `ink-primary` | `#F3F1EC` | `#17161E` | Titles |
| `ink-secondary` | `#9C98A8` | `#4A4756` | Times, source names |
| `ink-tertiary` | `#6B6878` | `#6E6B7A` | Place, authority, list meta |
| `separator` | `#22202B` | `#E4E1DA` | Hairlines between quiet rows |
| `accent` | `#9C8CD4` | `#5B4FA8` | Eyebrow and primary action, and nothing else |
| `on-accent` | `#14121B` | `#FFFFFF` | Label on the accent fill |
| `attention` | `#D9A441` | `#8A5D12` | The Minder noticed shelf only |
| `positive` | `#7FA98A` | `#3E7A55` | A completed checkbox |

One accent hue. `attention` is not a second decorative color; it appears only when
something is broken and the person can act on it, and it is always paired with the word
that names the condition. `positive` appears only inside a filled checkbox, never as text.

## Typography

System font through the iOS text styles, so Dynamic Type works without a custom table.

| Element | Style | Large | AX5 |
|---|---|---|---|
| Lit object title | Title 1, semibold | 28 | 58 |
| Lit object time, interval | Body, semibold, primary ink | 17 | 53 |
| Lit object time, wall clock | Body, secondary ink | 17 | 53 |
| Eyebrow | Caption 2, bold, +0.14em, uppercase | 11 | 40 |
| Source name, authority, place | Footnote | 13 | 44 |
| Action labels | Subhead, semibold | 15 | 49 |
| Quiet row title | Subhead, medium | 15 | 49 |
| Quiet row time and meta | Footnote / Caption 1 | 13 / 12 | 44 / 43 |
| Notice heading | Headline | 17 | 53 |

No custom font. No optical size overrides. Times use tabular figures so the left column
does not shimmer between values.

## Spacing and density

4-point grid: 4, 8, 12, 16, 20, 24. Screen margin 20. Lit object radius 22, padding 20.
Quiet rows 11 above and below with a 1-px separator. Every tap target at least 44 pt.

### Density, reported against the brief's definition

An item is one day object; chrome is not an item. Counted on state 04, the dense mixed
day, at 393x852 pt, measured from the DOM rather than by eye.

| Measure | Large | Accessibility XXXL |
|---|---|---|
| Items fully visible above the fold | **8 of 8** | **1** |
| Items partially visible | 0 | 0 |

The fixture day holds eight objects and Marquee shows all eight, so the count reaches its
ceiling. The measures that still discriminate:

| Measure | Value |
|---|---|
| Height spent on the dominant object | 243 pt |
| Mean pitch per quiet row | 60.8 pt |
| Headroom below the last item | 15 pt |
| Additional items that would still fit | 0 |

Marquee spends the most of the three on its dominant object and has effectively no
headroom. On a day with nine or more objects it is the first of the three to require a
scroll. That is the deliberate trade: the lit object is the product's argument.

At AX5 the trade gets more expensive, and the "1 item" figure hides how much. Marquee's
second item title sits **358 pt below the fold**, against Rail's 219 and Lede's 145. It
spends 304 pt before the lit object's title, better than Rail's 410 and worse than Lede's
117. A person at Accessibility XXXL reaches the second object last in this concept.

Baseline for comparison, from `build13-sim/04-dense-mixed-day.png` and
`08-accessibility-xxxl.png`: 1 fully visible at Large, 0 at AX5.

## Surface treatment

One surface exists: the lit object. It is a filled rounded rectangle with no border and no
shadow, separated from the canvas by luminance alone. Everything else sits directly on the
canvas.

Quiet rows have no container. They are separated by a 1-px hairline at `separator`, which
is the only decorative line in the system and exists because seven adjacent rows of similar
type need a reading guide. This satisfies anti-goal 5: remove the hairline and the rows run
together.

The *Minder noticed* shelf reuses the lit surface with a 3-px `attention` bar on its
leading edge. It is the only element permitted to sit above the lit object.

## Control treatment

- **Exactly two actions on the lit object.** One filled in `accent`, one outlined in
  `separator`. Carried from the prototype and from prior-art row 7. A third action lives in
  the details sheet, not on the card.
- **Actions come from the matrix, not from the layout.** An imported calendar event offers
  Join and Open in Calendar and **no completion control**
  (`decisions/0016-imported-events-carry-no-completion-state.md`). A Minder activity offers
  Directions and Details. A source-linked task offers neither a checkbox nor a local
  completion; its row says "Reminders, complete in Reminders", per
  `docs/product-requirements.md` line 437.
- **Completion is a checkbox on the quiet row and nowhere else.** Checking it fills the
  circle, strikes the title, and raises a temporary Undo. There is no persistent "Mark not
  done".
- **Creation is one button in the navigation bar.** The two-button creation row plus
  overflow visible in `build13-sim/01` becomes a single plus.
- **Date navigation is a calendar button in the navigation bar.** The seven-day rail is
  gone from the steady state.

## Navigation model

One vertical scroll. No tabs, no view switcher, no segmented control, which is anti-goal 2. Depth
comes from sheets: Details, Add activity, Calendar setup.

Section order follows `docs/product-requirements.md` line 160: Minder noticed when it has
something, then the lit object as Right Now or Up Next, then Later. Marquee renders "Later"
as a quiet eyebrow rather than a heading with a subtitle.

The screen title "Today" is deleted. The navigation bar carries the date, which is the fact
a person actually needs, and a person who tapped Today does not need to be told they are on
Today.

## Motion and feedback

- **The handoff.** When now moves to the next object, the outgoing object shrinks into the
  quiet list and the incoming one rises into the lit surface. One animation, roughly 400 ms,
  once per transition.
- **Completion.** Checkbox fill 150 ms, strikethrough draws left to right, Undo rises from
  the bottom edge and overlays the content. It never displaces the list, which is the defect
  visible in `build13-sim/10-completed-task-with-undo.png`.
- **The notice.** Appears with a single downward settle. It does not pulse or repeat.
- **Reduce Motion.** Every transition above becomes a cross-fade. Nothing is lost, because
  no state is carried by motion alone.
- **Nothing animates on appearance.** The screen is already answering a question.

## Strengths

1. **Five-second comprehension is strongest here.** One object is lit, and the eyebrow says
   what it is to you. Nothing competes for the first fixation.
2. **It is the direction Nino already preferred on sight**, developed properly rather than
   quoted. That is real evidence, and the only taste evidence this project has.
3. **The dark tonal surface makes a single low-chroma accent legible**, so the calm and
   restrained attributes come almost free.
4. **Authority reads without explanation.** "Read-only from Calendar" sits on the object it
   describes, and the absence of a checkbox does the rest.
5. **It looks least like a productivity template.** Product distinctiveness is highest.

## Risks

1. **Lowest headroom.** 15 pt spare on an eight-object day. A ten-object day scrolls, and a
   person who wants to survey the day is the person it serves least.
2. **The lit object is expensive at accessibility sizes.** At AX5 it is the whole screen.
   Honest, but the quiet list is unreachable without scrolling.
3. **Dark-first was a taste bet on one unreplicated observation.** If Nino's preference was
   for the restraint rather than the darkness, a dark-only concept carries a cost it does
   not need. Resolved by shipping both appearances (ADR-0017); the light set is rendered
   and real use decides.
4. **The eyebrow must always be right.** If the app cannot decide whether something is
   "right now" or "up next", the concept's central device becomes its central bug.
5. **Deleting the screen title and the date rail is a real removal.** Some people navigate
   by that rail. It becomes a sheet, which is one tap further away.

## Why it fits Minder

The Thesis says a person sees what is happening now and the one thing they can do about it,
in under five seconds. Marquee is the most literal answer available: light one thing, and
put the two actions on it. `prototype/DESIGN.md` line 82 already states that Right Now is
the dominant card and `docs/product-requirements.md` line 155 makes it an acceptance
criterion, "Right Now is the strongest element on Today." Marquee is the concept that
treats that sentence as the whole design rather than as one requirement among many.

It also handles question 5, trust, without a banner. The authority line rides on the object,
so the person reads "Read-only from Calendar" while looking at the thing it is true of.

## Cold-review findings it resolves

The cold review is `docs/evidence/screen-reviews/today-build13-sim-cold.md` at `0614075`,
verdict **revise** on all eleven states. Its three ranked findings, answered:

**Finding 1: the review sheet approved "Afternoon pickup" scheduled 9:00 to 10:00 AM
without comment.** *Not resolved by this concept, or by either of the other two.* The
reviewer's own framing is that "either the seed data is wrong in a candidate build or the
confirmation step validates nothing", and neither is a visual question. The add-activity
review sheet is one of the four surfaces the experience brief governs, and no concept
composes it. This finding belongs to S3 or S7 and is recorded here so the selection is not
mistaken for a fix.

**Finding 2: what the screen makes loudest is not what the glance needs.** Resolved in all
three parts.

- *Demote "Choose map place" out of primary fill.* The concept has no such button. The one
  filled control on the screen is the lit object's primary action, which is what the
  reviewer asked for: "the one dark button on screen is always the thing you actually do
  next." A missing destination becomes a quiet action on the object, not a 290-pt fill.
- *Raise the relative interval above the wall clock.* The lit object's time line reads
  "**In 23 minutes** · 12:15 – 1:00 PM", with the interval in primary ink and semibold and
  the wall clock in secondary. The top-right status badge was removed in the same edit
  because it then duplicated the interval.
- *Move the persistent provenance line off the top of the screen.* The banner is deleted.
  Source and authority ride on the lit object as a Footnote line.
- *The same edit fixes 04.* Marquee shows 8 of the fixture day's 8 objects above the fold
  against build 13's 1.

**Finding 3: two accessibility results, one fix each.** Partly resolved, and this is
Marquee's weakest axis.

- *Increase Contrast must buy the user something.* Committed but **not demonstrated**. The
  palette defines `ink-tertiary` and `separator` as the roles that step up, and the concept
  has no pale-on-pale chip of the kind the reviewer names. No Increased Contrast state was
  rendered.
- *The header must collapse as text size grows.* Partly. At Accessibility XXXL, Marquee
  spends 304 pt before the lit object's title, against build 13's roughly 470. That is a
  real improvement and it is the worst of the three concepts on the second half of this
  finding: the second item's title sits **358 pt below the fold**, further than either
  alternative.



Further defects visible in the captures that Marquee also answers, listed separately because they
are the composition author's observations and not the cold reviewer's:

- The dominant slot given to "Clear until 5:40 PM" and "Nothing else scheduled today"
  (`01`, `05`). The slot now holds an object or the screen centers an empty state.
- Two affordances labeled "Details" on one card (`01`). One Details, in one place.
- The three-line destination explanation shown before the person asks (`01`). Gone;
  directions are an action, and the explanation appears if the action needs one.
- The source-failure notice below the day (`06`). It moves above the day.
- Undo displacing the list (`10`). It overlays.
- "Mark not done" persisting after completion (`10`). Removed.
