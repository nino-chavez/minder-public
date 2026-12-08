# Today concepts — S5

**HTML compositions for direction selection, not native renders; native implementation is
S7.**

Three concepts, each a different answer to the same screen, drawn against the same states
with the same content. S5 of [`docs/design/redesign-plan.md`](../redesign-plan.md). The
rules they are drawn against are in [`../experience-brief.md`](../experience-brief.md).

Nothing here is a specification. These are HTML mockups rendered in Chrome at iPhone point
size. They do not use SwiftUI, do not use real Dynamic Type, and have not been run on a
device. A composition proves a layout is possible and shows what it feels like; it does not
prove it builds.

## The three

| Concept | Premise | What it refuses that the others accept | Appearance rendered |
|---|---|---|---|
| [`marquee/`](marquee/CONCEPT.md) | The screen is a stage and exactly one object is lit. | More than one object at full size. | Dark and light (selected, ADR-0017) |
| [`rail/`](rail/CONCEPT.md) | The day is one continuous time rail anchored at now. | The card as the unit of hierarchy. | Light |
| [`lede/`](lede/CONCEPT.md) | The screen states the day's one required action as a sentence; the objects are evidence. | The object as the top-level unit. | Light |

Every concept defines a full palette for **both** light and dark. The column above says
which one the PNGs were rendered in, not which one the concept supports. Marquee, the
selected concept, is rendered in both: its files are `<state>-marquee-dark.png` and
`<state>-marquee-light.png`, from `composition.html` with `?appearance=dark|light`.

## States rendered

Six states per concept, plus two accessibility renders each, from the representative state
list in `docs/design/redesign-plan.md` S1.

| File | State | Clock in the composition |
|---|---|---|
| `01-<concept>.png` | Active imported calendar event | 9:24 AM |
| `02-<concept>.png` | Upcoming activity, departure is the action | 2:41 PM |
| `04-<concept>.png` | Dense mixed day | 11:52 AM |
| `05-<concept>.png` | Empty day | 9:12 AM |
| `06-<concept>.png` | Calendar refresh failure | 11:52 AM |
| `10-<concept>.png` | Completed task with Undo | 11:34 AM |
| `04-xxxl-<concept>.png` | Dense mixed day at Accessibility XXXL | 11:52 AM |
| `01-xxxl-marquee-{dark,light}.png`, `06-xxxl-rail.png`, `10-xxxl-lede.png` | One further AX5 state per concept, covering a different state family each | — |

## The shared content fixture

Every concept renders the same day, so a difference between two images is a design
difference and never a content difference. Tuesday 1 September 2026.

| Object | Kind | Time | Completion control |
|---|---|---|---|
| Quarterly planning | Imported calendar event, Work calendar | 9:00–10:00 AM | **None** |
| Pack Leo's gym bag | Minder-owned task | 11:30 AM / 12:30 PM | Checkbox |
| Lunch with Dana | Imported calendar event, Personal calendar | 12:15–1:00 PM | **None** |
| Leo's soccer practice | Minder activity | 3:15–4:00 PM, leave 2:50 | None shown |
| Maya pickup | Minder activity | 4:30 PM | None shown |
| Order team snacks | Minder-owned task | 6:00 PM | Checkbox |
| Bag drop, UA 1183 | Trip segment | 6:10 PM | **None** |
| UA 1183 to Denver | Trip segment | 7:40 PM, Gate B12 | **None** |
| Renew car registration | Source-linked task, Reminders | Anytime | **None** |

The fixture deliberately carries **both** things the codebase calls a task, because
`DIRECTION.md`'s matrix and the app's own UI use the word for different objects and the
build13 capture manifest records the collision. "Pack Leo's gym bag" and "Order team
snacks" are Minder-owned (`TodayCardItem.minder`, `scheduleKind == .task`) and get a
checkbox. "Renew car registration" is source-linked (`TodayCardItem.importedTask`) and gets
none, because `docs/product-requirements.md` line 437 requires "an exact reviewed action
with provider result and recovery" rather than a toggle.

## The constraints every concept holds

Checked in every composition, not asserted:

1. Imported calendar events show **no completion control**
   (`decisions/0016-imported-events-carry-no-completion-state.md`).
2. Tasks complete with a **checkbox** and a **temporary Undo**. No persistent "Mark not
   done" appears anywhere.
3. Per-activity attention, where shown, is labeled as Minder-local.
4. No meaning is carried by color alone. Every marker, state, and notice is paired with a
   word.
5. Every tap target is at least 44 pt.
6. The provenance line is **not** at the top of the screen. Source and authority ride on
   the object they describe.
7. Undo **overlays**; it never displaces the list.

## How the PNGs were made

Reproducible from this directory.

```sh
preview docs/design/concepts 8792
browse-start --headless
browse-nav "http://localhost:8792/<concept>/composition.html"
# each screen is a 393x852 section stacked vertically; clip at y = n*852
browse-cdp Page.captureScreenshot \
  '{"clip":{"x":0,"y":<n*852>,"width":393,"height":852,"scale":1.5},
    "captureBeyondViewport":true,"format":"png"}' \
  | jq -r .data | base64 -d > <concept>/<state>-<concept>.png
```

`scale: 1.5` and not 3. The host display reports `devicePixelRatio: 2`, and the CDP clip
scale multiplies it, so 1.5 yields exactly 1179x2556 px — 393x852 pt at 3x. Verified with
`sips -g pixelWidth -g pixelHeight` on every file.

**One deviation from the brief, recorded rather than silently absorbed.** The brief
specifies 393x852 CSS px as "iPhone 17 Pro point size". The build 13 simulator captures are
1206x2622 px at 3x, which is 402x874 pt; 393x852 is the iPhone 16 Pro. The compositions use
the brief's number, which is the **smaller** frame, so every density figure below is
measured in 22 pt less height than the baseline it is compared against. The comparison
understates the concepts' advantage and never overstates it.

## How density was measured

The definition is in [`../experience-brief.md`](../experience-brief.md) § Density target.
Counts were taken from the live DOM, not by eye: for each day object, the title element and
the time element must both have a bottom edge within the top 852 px of the state 04
composition.

| | Marquee | Rail | Lede | Build 13 baseline |
|---|---|---|---|---|
| Items fully visible, content size Large | 8 of 8 | 8 of 8 | 8 of 8 | 1 |
| Items fully visible, Accessibility XXXL | 1 | 1 | 1 | 0 |
| Height spent on the dominant object | 243 pt | 147 pt | 191 pt | — |
| Mean pitch per list row | 60.8 pt | 56.0 pt | 61.0 pt | — |
| Headroom below the last item | 15 pt | 133 pt | 69 pt | — |
| Further items that would still fit | 0 | 2 | 1 | — |
| AX5: space before the dominant title | 304 pt | 410 pt | 117 pt | ~470 pt |
| AX5: second item title, below the fold by | 358 pt | 219 pt | 145 pt | not reached |

**The count saturates.** The fixture day holds eight objects and all three concepts show
all eight, so the headline number does not separate them. Headroom does. Rail would show a
ten-object day without scrolling; Marquee would not show a ninth.

**The AX5 count saturates too, and hides more.** All three show one item, but the three
are not equivalent there. Lede's second item sits 145 pt below the fold and Marquee's sits
358 pt below, so a person at Accessibility XXXL scrolls two and a half times as far in
Marquee to reach the same place. The last two rows above are what that number looks like.

This is reported rather than engineered around. Padding the fixture until the concepts
diverged would have manufactured a difference instead of measuring one.

## How the accessibility renders were sized

iOS does not scale Dynamic Type by a single ratio. Large Title grows 1.76x from content
size Large to Accessibility XXXL; Body grows 3.12x. A flat multiplier would have rendered a
34-pt title at 105 pt instead of 60 and made every concept's accessibility claim wrong in
the same direction.

The per-style sizes come from Apple's Human Interface Guidelines typography page, read in a
browser because the page is a JavaScript application that returns no tables to a plain
fetch. The table is reproduced in the experience brief.

Validated against this repository's own captures: "Harper's Day" is Large Title and appears
in both `build13-sim/04-dense-mixed-day.png` (content size Large) and
`08-accessibility-xxxl.png` (AX5). Its rendered height is 93 px and 163 px at 3x, a ratio
of 1.75 against the specification's 1.76.

The compositions also apply the layout adaptations a SwiftUI implementation would make at
accessibility sizes: horizontal rows stack vertically, action rows become a column, and
Rail hides its rail and moves the gutter time above each object.

## What these compositions do not show

- **Any native behavior.** No SwiftUI, no real Dynamic Type, no VoiceOver order, no Reduce
  Motion, no Increased Contrast, no device rendering. Contrast ratios in the palettes are
  design intent and have not been measured against WCAG.
- **State 7, the rescheduled event.** No fixture produces it and no capture exists.
- **Calendar setup.** It is one of the four surfaces the experience brief governs and there
  is no capture of it in the repository, so no concept composes it.
- **The add-activity review sheet or the activity details sheet.** The brief's render list
  covers Today's states only. Each concept's rules extend to those sheets; none is drawn.
- **Motion.** Every motion claim in a CONCEPT.md is a description, not a render.
