# Rail

## Visual premise

The day is one continuous time rail, anchored at the current moment. A hairline runs the
height of the screen with the clock in a left gutter, and every object hangs off it at its
own time. A red line crosses the rail at now. You do not find yourself by reading a card;
you find yourself by seeing where the line is.

**What Rail refuses that the other two accept:** the card as the unit of hierarchy. Nothing
on this screen is a container. Importance is expressed by position in time and by type
weight, and the strongest element is simply the first object after the now line.

Rendered appearance: **light**. The dark palette is defined below and is a first-class
appearance.

## Product character

Leans on **Compact** and **Assured** hardest. It is the most native-feeling of the three
and the least invented: a person who uses Apple Calendar recognizes the now line
immediately, which is the device
`docs/evidence/research/curated-prior-art-2026-09-01.md` row 2 captured live and named as
"ornament that exists only because it separates past from future, nothing else."

It also carries prior-art row 1 (Structured) directly: one continuous list holding a
routine item, a task, and a calendar entry side by side, distinguished by a small marker
and a leading time rather than by segregated panels. Rail adds what that row's evidence
class could not supply, the marker is paired with a text cue, because anti-goal 4 refuses
color-only meaning and Structured's marketing images lean on color as the primary identity.

**The anchoring rule is load-bearing.** `docs/product-requirements.md` line 160 requires
Right Now and Up Next ahead of chronological noise, and a chronological rail that started
at midnight would put this morning above them. Rail therefore starts at the current moment.
Everything finished collapses into a single quiet row at the top: "Earlier today, 2
finished." The rail runs forward from there.

## Palette

| Role | Light (rendered) | Dark | Job |
|---|---|---|---|
| `canvas` | `#FBFAF8` | `#0F0F12` | The page |
| `surface` | `#FFFFFF` | `#1A1A20` | Secondary buttons, Undo, the notice |
| `ink-primary` | `#1A1A1F` | `#F2F1EE` | Titles |
| `ink-secondary` | `#56545E` | `#A5A3AD` | The lead object's supporting line |
| `ink-tertiary` | `#8A8892` | `#78767F` | Times, meta |
| `rail` | `#DDDAD4` | `#2A2A31` | The vertical hairline and inactive markers |
| `separator` | `#EBE8E2` | `#26262D` | Button outlines |
| `now` | `#C1443A` | `#E0655A` | The now line, its dot, and the word "now" |
| `accent` | `#2E5FA6` | `#7CA6E8` | Primary action, imported-source marker |
| `attention` | `#9A5B00` | `#E0A33F` | The notice |
| `attention-bg` | `#FDF6EA` | `#241C0C` | The notice ground |
| `positive` | `#3E7A55` | `#5E9E72` | A completed checkbox |

Rail runs two hues rather than one: `now` and `accent`. That is a deliberate divergence
from the Calm attribute and it is argued, not accidental. The now line is the concept's
entire orienting device and it must not be confusable with an action. It is paired with the
literal word "NOW" at the line's end, so the meaning survives without the color.

## Typography

| Element | Style | Large | AX5 |
|---|---|---|---|
| Date heading | Title 3, semibold | 20 | 55 |
| Lead object title | Title 3, semibold | 20 | 55 |
| Lead object supporting line | Footnote | 13 | 44 |
| Other object titles | Subhead, medium | 15 | 49 |
| Times in the gutter | Footnote, tabular | 13 | 44 |
| Object meta | Caption 1 | 12 | 43 |
| Now-line time | Caption 1, bold, tabular | 12 | 43 |
| "NOW" | Caption 2, bold, +0.12em | 11 | 40 |
| Action labels | Subhead, semibold | 15 | 49 |

Tabular figures throughout the gutter. The lead object is the only item at Title 3, and
that single step is what makes it the strongest element without a container.

## Spacing and density

Screen margin 18. Gutter 61, marker column 19, so the rail sits at x=79 and content starts
at x=90. Rows 9 above and below; the lead row 12 and 14. No separators between rows, the
rail itself is the reading guide, which is one line doing the work of seven.

### Density, reported against the brief's definition

| Measure | Large | Accessibility XXXL |
|---|---|---|
| Items fully visible above the fold | **8 of 8** | **1** |
| Items partially visible | 0 | 0 |

The fixture holds eight objects and Rail shows all eight, so the count reaches its ceiling.
Discriminating measures:

| Measure | Value |
|---|---|
| Height spent on the dominant object | 147 pt |
| Mean pitch per row | 56.0 pt |
| Headroom below the last item | 133 pt |
| Additional items that would still fit | 2 |

**Rail is the densest of the three.** It spends 96 pt less on its dominant object than
Marquee and would still show a ten-object day without scrolling.

At AX5 the rail is hidden, the gutter time moves onto its own line above each object, and
the list becomes a plain stack. One object is visible, as in the other two concepts, but
the three are not equivalent there: Rail's second item title sits **219 pt below the fold**,
against Marquee's 358 and Lede's 145. Rail spends **410 pt** before the lead object's title
at AX5, the most of the three, because its Title 3 date heading and its collapsed
"Earlier today" row both wrap.

Baseline: build 13 shows 1 fully visible at Large and 0 at AX5.

## Surface treatment

Almost none, and that is the concept. The canvas carries the content directly. Three
exceptions, each argued:

1. **Secondary buttons** get a white fill and a hairline, because a tappable region with no
   boundary on an unbounded page is not discoverable.
2. **The notice** gets a tinted ground, because it is the one thing that must be found
   before the day is read.
3. **Undo** gets a floating surface with a shadow, because it overlays live content and
   must be legible against whatever is beneath it.

No object row is ever a card. No elevation is used to express importance.

## Control treatment

- **Markers carry authority, and never alone.** A filled marker in `accent` is source-linked
  and read-only; a hollow marker is Minder-owned; a small glyph is a trip segment. Each is
  paired with a text cue on the meta line, so the marker is redundant rather than
  load-bearing.
- **Completion is a checkbox in the content column**, present only on Minder-owned tasks.
  Imported calendar events have none
  (`decisions/0016-imported-events-carry-no-completion-state.md`). The source-linked task
  reads "Reminders, complete in Reminders" and has no checkbox, per
  `docs/product-requirements.md` line 437.
- **A task's lead actions never duplicate its checkbox.** When the lead object is a task,
  its action row is Details alone; the checkbox is the completion control.
- **The lead object carries at most two buttons.** Objects below the lead carry none; they
  are tapped to open.
- **Creation and date navigation are two buttons in the header**, at 44 pt.

## Navigation model

One vertical scroll, anchored at now on appearance. Tapping "Earlier today" expands the
finished items in place; it does not navigate. Depth is sheets only. No tabs, no view
switcher, anti-goal 2, and specifically the pattern
`curated-prior-art-2026-09-01.md` row 3 refuses after seeing Calendars by Readdle's
five-tab switcher.

Section order per PRD line 160 is satisfied structurally rather than with headings: the
notice is above the rail, the now line separates past from future, and the first object
after it is Right Now or Up Next by definition.

## Motion and feedback

- **The now line moves.** It is the only continuously live element, and it descends the rail
  as time passes. It does not animate every minute; it moves when the screen appears and
  when a minute boundary passes while the screen is visible.
- **The handoff.** When an object passes now, it crosses above the line and dims to
  tertiary. The line does not jump.
- **Completion.** Checkbox fill, strikethrough, Undo overlay from the bottom. The row stays
  in place; it does not reflow into a finished section until the Undo expires.
- **Reduce Motion.** The now line repositions without tweening; everything else cross-fades.
- **Nothing animates on appearance.**

## Strengths

1. **Highest density and highest headroom.** It answers "what does my whole day look like"
   better than either alternative, and that is the question a parent planner actually asks
   at 7am.
2. **The now line is a borrowed, proven device**, captured live from Apple Calendar rather
   than invented. It is the cheapest possible answer to "where am I in the day".
3. **Most native.** It would survive an iOS redesign, because it is made of system type,
   system color roles, and hairlines.
4. **Lowest implementation risk.** No custom card component, no elevation system, no
   bespoke transition. It is a list with a decorated gutter.
5. **Mixed-object handling is its best case.** Eight objects of five kinds read as one day,
   which is exactly what prior-art row 1 says a single continuous timeline buys.

## Risks

1. **The strongest element is the weakest of the three.** One type step and a marker is a
   thin way to satisfy "Right Now is the strongest element on Today"
   (`docs/product-requirements.md` line 155). A cold reviewer may read the screen as a
   uniform list and fail the five-second test.
2. **Two accent hues.** `now` and `accent` both appear, which is a real cost against the
   Calm attribute and against H5 as confirmed. Argued, but a legitimate objection.
3. **The rail is the least distinctive.** It resembles Apple Calendar, Structured, and a
   dozen others. Product distinctiveness is lowest of the three.
4. **The rail is decoration if the day is sparse.** On a two-object day, a full-height
   hairline and a now line are a lot of apparatus for very little content.
5. **At AX5 the concept disappears.** The rail is hidden and the gutter unstacks, so what
   remains is a plain list with no trace of the premise. The design a person with low
   vision uses is not this design.

## Why it fits Minder

Minder's day is genuinely mixed: calendar events it does not own, activities it does,
tasks of two different kinds, and trip segments. `curated-prior-art-2026-09-01.md` carries
two principles into S5 that point straight at this concept, one continuous list
differentiated by marker, label, and time rather than by segregated panels, and a
three-tier temporal hierarchy where each tier does one job. Rail is those two principles
built directly.

It is also the concept that best serves the person the Thesis does not describe: not
someone glancing at what is now, but someone deciding whether the afternoon works.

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

- *Demote "Choose map place" out of primary fill.* No such button. Rail's only filled
  control is the lead object's primary action.
- *Raise the relative interval above the wall clock.* Partly, and this is the one place
  Rail is weaker than the other two. States 02 and 04 lead with the interval, "In 9 minutes ·
  starts 3:15" and "In 23 minutes · until 1:00", and the gutter carries the wall clock
  separately so the two facts never compete inside one line. States 01 and 06 do not: `01`
  leads with the source name, "Work calendar · until 10:00", which is the provenance-forward
  pattern the finding criticizes, and `06` puts "due in 38 minutes" last. Marquee's `01` now
  reads "Ends in 36 minutes" against Rail's. Fixing this in Rail is a two-string edit that
  was not made, because Rail is not the recommendation and the gap is worth recording
  accurately.
- *Move the persistent provenance line off the top of the screen.* The banner is deleted.
  Every object carries its own source on its meta line beside its marker.
- *The same edit fixes 04.* Rail shows 8 of 8 with 133 pt spare, the most of the three.

**Finding 3: two accessibility results, one fix each.** Split result.

- *Increase Contrast must buy the user something.* Committed but **not demonstrated**. Rail
  is the concept with the most to gain here, because its hairline rail and its `ink-tertiary`
  meta lines are exactly the "already close to invisible" elements the reviewer names. No
  Increased Contrast state was rendered.
- *The header must collapse as text size grows.* **Not resolved, and Rail is the worst of
  the three.** Its date heading is a Title 3 that wraps to two lines at Accessibility XXXL,
  and the collapsed "Earlier today" row wraps as well, so 410 pt are spent before the lead
  object's title, more than Marquee's 304 and Lede's 117. A native implementation would
  shorten the date string as sizes grow; the composition does not, and the number above is
  what the concept currently costs.



Further defects visible in the captures that Rail also answers:

- The dominant slot spent on "Clear until 5:40 PM" (`01`). There is no slot to waste; the
  now line simply sits above the next real object.
- The seven-day rail, the Schedule header, and the Filters control between the person and
  the first object (`01`, `05`). All removed from the steady state.
- The source-failure notice below the day (`06`). Above the rail.
- Undo displacing the list (`10`). It overlays.
- "Mark not done" persisting (`10`). Removed; the checkbox is the only completion control.
