# Lede

## Visual premise

The screen answers in a sentence. The first thing a person reads is not an object but a
statement about their day, "Leave in 9 minutes for Leo's soccer.", set in display type with a
full stop. Beneath a single hairline rule, the rest of the day is listed as evidence, in
plain type with the time in a left gutter. There are no containers anywhere on the screen.

**What Lede refuses that the other two accept:** the object as the top-level unit. Marquee
and Rail both put a thing on the screen and let the person infer the action. Lede puts the
action on the screen and treats the things as support.

Rendered appearance: **light**, warm paper. The dark palette is defined below and is a
first-class appearance.

## Product character

Leans on **Assured** and **Adult** hardest, and takes **Compact** and **Calm** further
than either alternative by removing devices rather than tuning them.

Its governing rule, and the one that makes it a system rather than a typeface choice:

> **The accent is spent once per screen, on the thing that needs attention. If nothing
> needs attention, the screen is monochrome.**

On an ordinary day, Lede has no color at all. On the day the work calendar fails, the
failure is the lede and the oxblood accent lands on it and nowhere else. That is anti-goal
5 taken to its conclusion: an accent that appears because it separates two things that must
be told apart, and is absent otherwise.

The name is journalistic. The lede is the opening sentence that carries the story, and the
discipline it imports is that the sentence must be *true and specific*, never a heading,
never a label, never a category. "Lunch with Dana in 23 minutes." is a lede. "Up Next" is not.

## Palette

| Role | Light (rendered) | Dark | Job |
|---|---|---|---|
| `canvas` | `#F7F4ED` | `#14120F` | Warm paper |
| `ink-primary` | `#1C1A17` | `#EFEAE0` | The lede, object titles |
| `ink-secondary` | `#5F5A51` | `#B0A99C` | The supporting line |
| `ink-tertiary` | `#8F8879` | `#877F71` | Times, meta, section words |
| `rule` | `#E2DCCE` | `#2C2822` | The one hairline under the lede |
| `rule-strong` | `#C9C1AE` | `#4A443A` | The underline beneath a text action |
| `accent` | `#8A3324` | `#C4674F` | Spent once, on what needs attention |
| `positive` | `#4A6B49` | `#6E9268` | A completed checkbox |

Six roles and one accent. There is no `surface` role, because there are no surfaces. There
is no separate `attention` role, because the accent *is* the attention color and has no
other job.

## Typography

Type is the entire hierarchy here, so the scale does more work than in the other two.

| Element | Style | Large | AX5 |
|---|---|---|---|
| The lede | Title 1, bold, -0.7px tracking | 28 | 58 |
| Supporting line | Body | 17 | 53 |
| Text actions | Callout, semibold, underlined | 16 | 51 |
| Section word ("Then") | Caption 1, semibold, +0.05em, uppercase | 12 | 43 |
| Object title | Callout, medium | 16 | 51 |
| Object meta | Caption 1 | 12 | 43 |
| Gutter time | Caption 1, semibold, tabular, uppercase | 12 | 43 |

The lede is the only element above Callout. That single large step, plus a rule, is the
whole hierarchy. Tabular figures in the gutter.

## Spacing and density

Screen margin 22, which is wider than the other two because unbounded type needs more
breathing room than a card does. Gutter 70. Lines 11 above and below. The rule sits 18
below the lede's action row and 4 above the list.

### Density, reported against the brief's definition

| Measure | Large | Accessibility XXXL |
|---|---|---|
| Items fully visible above the fold | **8 of 8** | **1** |
| Items partially visible | 0 | 0 |

The fixture holds eight objects and Lede shows all eight. Discriminating measures:

| Measure | Value |
|---|---|
| Height spent on the dominant object | 191 pt |
| Mean pitch per line | 61.0 pt |
| Headroom below the last item | 69 pt |
| Additional items that would still fit | 1 |

Lede sits between the two. Its lede wraps to two lines at Title 1, which costs 44 pt more
than Rail's lead object and 52 pt less than Marquee's lit card. At AX5 it is the most
economical of the three: 117 pt before the lede's own text, and its second item title sits
145 pt below the fold against Rail's 219 and Marquee's 358.

Baseline: build 13 shows 1 fully visible at Large and 0 at AX5.

## Surface and control treatment

**Surfaces.** One rule, one underline weight, and nothing else. No card, no fill, no
elevation, no tinted ground, not even for the failure state, which is expressed by the
accent on the lede itself. The only floating element in the system is Undo, which needs a
ground because it overlays live content, and it is given a 4-px radius and a hairline
rather than a pill and a shadow.

**Controls.**

- **Actions are underlined text**, not buttons. Two at most, side by side, each with a
  44-pt tap height and a 2-px underline in `rule-strong`. The underline is the affordance;
  it is never removed on the grounds that it looks heavy.
- **The action inherits the accent only when the lede does.** On the failure screen, "Open
  Calendar setup" is oxblood with an oxblood underline. Everywhere else, actions are ink.
- **Completion is a square checkbox** in the content column, on Minder-owned tasks only.
  Square rather than circular because nothing else in this system is round, and because it
  reads as a form mark on a printed sheet.
- **Imported calendar events have no checkbox**
  (`decisions/0016-imported-events-carry-no-completion-state.md`). The source-linked task
  reads "Reminders, complete in Reminders" and has none either, per
  `docs/product-requirements.md` line 437.
- **Creation and date navigation are two 44-pt glyph buttons** in a navigation strip set in
  Caption 1 tertiary, the quietest chrome of the three concepts.

## Navigation model

One vertical scroll. Depth is sheets. No tabs, no switcher.

Lede is **forward-only**. The list under the rule is headed "Then" and contains what has
not happened. What has already happened is a single footnote line at the bottom of the
list: "Earlier today, 2 finished." This differs deliberately from Marquee and Rail, which
both put the finished items at the top. The argument: if the screen's job is to state the
next required action, the past is the least relevant thing on it and should be furthest
from the sentence.

Section order per `docs/product-requirements.md` line 160 is satisfied by the lede itself.
The lede *is* Right Now or Up Next, and when the *Minder noticed* shelf has something, the
shelf becomes the lede and the object it displaced moves into the list.

## Motion and feedback

- **The lede rewrites.** When the required action changes, the old sentence cross-fades out
  and the new one in, over roughly 250 ms. Nothing slides, because a sentence that moves
  reads as a notification.
- **Completion.** Checkbox fills, title strikes through, and, this is the concept's
  signature, **the lede rewrites to state what just happened**: "Gym bag packed." Then it
  gives the next thing. Undo overlays.
- **The rule does not move.** It is the one fixed landmark on the screen.
- **Reduce Motion.** All cross-fades become instant swaps.
- **Nothing animates on appearance.**

## Strengths

1. **It answers the Thesis's fifth clause directly.** "The one thing they can do about it"
   is literally the first line of the screen.
2. **The failure state is the best of the three.** When the work calendar breaks, the
   screen says so in display type and spends its only color there. Compare
   `build13-sim/06-calendar-refresh-failure.png`, where the same message is a card below
   the day.
3. **Least chrome of any concept.** Two glyphs, one rule, one underline weight. The Compact
   and Assured attributes are structural rather than tuned.
4. **Degrades best at accessibility sizes.** With no gutter dependency, no rail, and no
   card, AX5 is the same design at a larger size rather than a different one.
5. **It is unmistakably a product with a point of view.** Nothing else in the category
   opens with a sentence.

## Risks

1. **The sentence must be generated, and generated copy is a liability.** Every state needs
   a correct, plain, non-robotic sentence, including the states nobody thought of. A bad
   lede is worse than no lede, and this is a content system disguised as a visual one.
   It is the highest-risk item in this document.
2. **It edges toward explanatory.** H7 rejects explanatory chrome, and a screen made of
   sentences is one bad edit away from narrating itself. The rule that keeps it honest, state a fact about the day, never about the app, is a rule a future contributor can
   break without noticing.
3. **Warm paper is a strong taste position.** It is further from the prototype Nino
   preferred than either alternative, on the luminance axis and on the hue axis.
4. **Text actions may under-read as tappable** for people who expect iOS buttons, despite
   the underline.
5. **Localization stress.** A display-type sentence that must stay under two lines is
   harder to translate than a title and a time.

## Why it fits Minder

`docs/product-requirements.md` line 159 sets the acceptance test as identifying **the next
required action** within five seconds. Marquee and Rail both show the person an object and
rely on them to derive the action. Lede states it. On the departure state that is a real
difference: "Leave in 9 minutes for Leo's soccer" is the answer, where "Leo's soccer
practice, 3:15" is the raw material for it. FP-2 already requires the leave time as clock time and
countdown naming its target milestone, Lede is the concept that puts that requirement in
the largest type on the screen.

It is also the only concept whose visual system enforces the anti-goals mechanically. There
is no decorative surface because there are no surfaces, and no color-only meaning because
on most days there is no color.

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
three parts, and most completely.

- *Demote "Choose map place" out of primary fill.* No such button, and no filled button at
  all. Every action is underlined text, so nothing on the screen can outshout the sentence.
- *Raise the relative interval above the wall clock.* The lede itself is the interval:
  "Lunch with Dana in 23 minutes." and "Leave in 9 minutes for Leo's soccer." The wall clock
  moves into the supporting line. This is the strongest available answer to the reviewer's
  "the interval is the answer and the wall clock is the lookup."
- *Move the persistent provenance line off the top of the screen.* The banner is deleted and
  the authority fact is folded into the lede's supporting sentence, so it is read as part of
  the answer rather than as a claim about the app.
- *The same edit fixes 04.* Lede shows 8 of 8 with 69 pt spare.

**Finding 3: two accessibility results, one fix each.** Best of the three.

- *Increase Contrast must buy the user something.* Committed but **not demonstrated**. Lede
  has no chip, no pale fill, and no card border, so the roles that must respond are just
  `ink-secondary`, `ink-tertiary`, and `rule-strong`. No Increased Contrast state was
  rendered.
- *The header must collapse as text size grows.* Resolved. Lede's chrome is a Caption 1
  date and two glyph buttons, so at Accessibility XXXL it spends **117 pt** before the lede
  itself, against Marquee's 304, Rail's 410, and build 13's roughly 470. Its second item's
  title sits 145 pt below the fold, the closest of the three.



Further defects visible in the captures that Lede also answers:

- Explanatory copy in the steady state (`01`, `11`). The lede is the only prose on the
  screen and it states a fact about the day.
- Section headings with subtitles, "Up Next" over "The next priority activity in your day"
  (`01`). One word, "Then".
- Two affordances labeled "Details" (`01`). One, and it is a text action.
- The source-failure notice below the day (`06`). It becomes the lede.
- Undo displacing the list (`10`). It overlays, and the lede confirms what happened.
- "Mark not done" persisting (`10`). Removed.
