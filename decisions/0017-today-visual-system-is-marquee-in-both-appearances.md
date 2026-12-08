---
adr: 0017
status: Superseded by ADR-0019 (2026-09-22)
date: 2026-09-01
serves: [caregiver/JOB-1, parent-planner/JOB-1]
---

# ADR-0017 — Today's visual system is Marquee, shipped in both appearances

> **Superseded 2026-09-22 by `0019-today-stays-on-the-original-system.md`.** Today keeps
> the original system. Marquee is a source of ports, listed in `docs/design/marquee-harvest.md`.

## Decision

Today is built on the **Marquee** concept from
`docs/design/concepts/marquee/CONCEPT.md`: the screen is a stage and exactly one
object is lit. It ships in **both** appearances, following the system setting.
The light palette is a first-class rendering of the same semantic roles, not a
fallback, and every rendered-acceptance check on Today covers both.

Selected by: Nino Chavez, the operator and product owner, on 2026-09-01, from
the three S5 concepts. He added the second appearance as a condition of the
selection. No agent made or narrowed the choice. The recommendation that
preceded the selection is `docs/design/recommendation-2026-09-01.md`.

## Why Marquee

Condensed from the recommendation, in order of weight.

1. It is the only concept that satisfies the product's own acceptance criterion
   without argument. `docs/product-requirements.md` line 155 says "Right Now is
   the strongest element on Today." Marquee makes that the entire design.
2. Its restraint is structural, not maintained. One surface, one accent, one
   hairline weight. There is no second hue to police and no border needed to
   make a surface visible.
3. Its failure modes are visible. Marquee fails by being cramped or by lighting
   the wrong object, both fixable in a layout pass. Lede fails by generating a
   wrong or absurd sentence in a state nobody anticipated, which is invisible
   until a person meets it.

## Why both appearances

The taste evidence behind this whole plan is one comparison in which a dark
prototype beat a light build. `DIRECTION.md` calls that a single unreplicated
observation, and the S2 brief separated two properties that one capture cannot:
restraint and darkness. H5 (Tonal) was confirmed as a claim about chroma, not
luminance. Shipping the light palette alongside the dark one lets real use test
that separation instead of an argument settling it. It also removes the
recommendation's own listed risk that "Marquee's dark canvas is a cost rather
than a feature, and its light palette has not been rendered." Both are now
rendered at `docs/design/concepts/marquee/` as `*-marquee-dark.png` and
`*-marquee-light.png`, eight states each.

## What was not chosen, and what that gives up

- **Rail** gives up density and the lowest implementation risk. Rail shows a
  ten-object day without a scroll and needs no custom component. It best serves
  the person surveying the afternoon rather than glancing at now. If a real
  busy-day test shows people surveying, Rail was right.
- **Lede** gives up the best failure state and the best accessibility behavior.
  Its calendar-failure screen is the strongest single composition in the set and
  it is the only concept whose design survives Accessibility XXXL intact. It
  costs a content system: every state needs a generated sentence that is true,
  plain, and not robotic.

## What Marquee takes from Lede

Three rules the recommendation names, adopted here as part of the decision, not
as options. None of them is in a Marquee composition yet; S7 implements them.

1. When a source is broken, the failure takes the lit slot and the day's next
   object moves into the quiet list.
2. When departure is the action, the lit object's title states the instruction
   ("Leave in 9 minutes for Leo's soccer"), not the object.
3. The lit object names the person alongside the place, and the quiet rows do
   too.

## Consequences

- S7 of `docs/design/redesign-plan.md` is unblocked. Tokens are the semantic
  roles in `CONCEPT.md` with one value per appearance; meaning never moves
  between roles.
- Whole-screen screenshot tests and the cold and conformance screen reviews run
  per representative state in both appearances. An appearance that was not
  reviewed is not accepted.
- `DIRECTION.md`'s Ledger fills from S7 with Marquee's deliberate rule breaks.
- Increase Contrast and the Accessibility XXXL header cost remain open findings
  from `docs/evidence/screen-reviews/today-build13-sim-cold.md`; Marquee is the
  weakest of the three there, and S7 owes a demonstrated answer, not a claim.

## What would reverse this

- A five-second test with a real person on the dense state in which Rail's list
  reads as fast as Marquee's lit object.
- Evidence about people with low vision using this product, since the
  Accessibility XXXL trade is currently made on no evidence.
- A judgement that generated copy is cheaper to get right than the
  recommendation states, which would have selected Lede.
