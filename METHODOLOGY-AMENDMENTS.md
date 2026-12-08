# Methodology Amendments — Minder

This file captures methodology-level learnings specific to this initiative. Append at the top; supersede via new entry; never rewrite history. Full conventions:

- File shape and the 3-scope axis: `(a path in the author's private workspace)`
- 4-bucket taxonomy (where fixes land): `(a path in the author's private workspace)`

Per methodology rule, no entry here is automatically promoted upstream. Methodology promotion is a separate operator session after evidence accumulates across two or more consumers. This file is the audit trail.

---

## 2026-09-03 — Relayed perception, and a brief set shaped by the repo instead of the ask

**Trigger**: A five-reviewer product audit of this repository at `9fcf442` answered the governance quarter of the operator's ask thoroughly and the experience three-quarters barely. Nino's correction, in full: "this report feels like it just audited the mechanical parts and none of the application functional parts for a user." Within ten minutes of the orchestrating session opening the device captures itself, it had more functional defects than the five reviewers had returned. Full record: `docs/audits/2026-09-03-product-audit/HANDOFF.md`, reviewer reports beside it in `raw/`.

**Scope**: Operator process, not Minder. The fix has landed in the operator's rules (below); the Blueprint global rule is the promotion target.

**Bucket**: methodology

**Status**: Active

### What the amendment is

The ask was decomposed in the handoff: about one quarter "how far have we drifted from the mission" and three quarters "is every interaction optimal for what Harper needs to do, see, and know." Four of the five briefs dispatched were mechanical (ADR-to-code mapping, contract matrix, reuse inventory, capture review against `DIRECTION.md`). The one brief named for the user asked for tap counts and request tracing. The orchestrator never opened one of the eleven captures under `docs/evidence/screen-reviews/captures/build13-physical/`.

The handoff lists six causes. They collapse to two.

**1. Relayed perception is still relay.** The audit-discipline rule says a verdict formed by reading another agent's summary is circular, and the fix is a real source-pull at the layer where the verdict forms. This session honored that rule for every textual claim and violated its point: it dispatched a reviewer to look at the captures, and relayed the reviewer's summary. A reviewer looks with its brief's question, not the user's. The reviewer, briefed against the contract, did not report that Maya's name is the weakest element on her own child's card, because nothing in its brief was asking that. The handoff's causes 4.1, 4.5, and 4.6 are this one rule seen from three sides: delegation of perception, "unmeasured" used as a reason not to judge a visible artifact, and the anti-circularity rule satisfied in letter.

**2. The brief set was shaped by what the repo makes greppable, not by the ask.** This repository publishes seventeen ADRs, a traceability matrix, an evidence ladder, a definition of done, and this file. That surface rewards governance questions. The functional spine was equally present: `docs/product-requirements.md` declares FP-0 through FP-42, forty-three named user jobs. The orchestrator found it after the correction. The advisor's "drift is mechanically derivable, that is your strongest finding" was advice about answer quality and was read as advice about question scope. Causes 4.2, 4.3, and 4.4 are this rule: repo affordance bias, advisor scope creep, and the brief set locking the bias in at the one-way door.

### The same failure, caught in the wild in this repository

`docs/evidence/screen-reviews/today-build13.md` line 162 states that captures 01, 02, 03, and 04 "show 'Mark done' buttons on read-only calendar events." ADR-0016 (2026-09-01) and commit `19652ad` removed completion from imported Calendar events before those captures were taken. Capture 01, the imported calendar event, shows "Choose map place" and "Details" and no completion control; capture 04's "Mark done" sits on "Personal focus time," whose provenance line reads "In Minder · My day · editable." Both frames were opened in the session that wrote this entry. A reviewer that had read `DIRECTION.md`, which still describes the pre-fix defect as verified in source, would find the claim confirmed. The stale document and the review agree with each other and not with the frame.

The shape recurred while this entry was being written, and the reviewer that caught it was the one who got it wrong. The session drafting this entry messaged the audit session that two of three external testers were on build 8. The audit session refused to relay the claim, pulled `docs/requirements-traceability.md` row E-TF-8 (checked 2026-08-28: "Harper remains reported on build 4"), and rejected half of it. The build-12 receipt, `docs/evidence/testflight-build-12-2026-09-01.json` lines 62-76, is three days newer and lists Harper as "Installed 1.0 (8)". The correction stood. The procedure was correct and the result was wrong, because a prose table about receipts was chosen over the receipt, and nobody asked whether a newer artifact superseded the one pulled. Pulling the source is necessary, not sufficient: prefer the primary artifact over any narrative summary of it, and check for a newer one. A dated prose row is a claim about a receipt, not the receipt.

### The workaround applied

Two rules, in the operator's own instruction set, both cited to this session:

1. `(a path in the author's private workspace)` § Audit discipline: a perception clause after the rendered-surface paragraph. When the ask carries a judgment about what a person sees or does, the session forming the verdict opens the rendered artifact itself before dispatching anyone to look. "Unmeasured" is a verdict on a behavior, never a reason to skip judging an artifact on disk. `(a path in the author's private workspace)` § Audit discipline carries a one-sentence pointer under "Circular relay."
2. `(a path in the author's private workspace)` pre-flight step 5: decompose the ask into clauses by kind, enumerate the repo's functional catalog separately from its process catalog, and compare the brief set's composition with the clause split before dispatch. Re-run after any advisor call.

Not shipped: the other four candidate rules in the handoff's §4, because they are these two.

### What this session did not establish

Wave 2 changed two things at once: the briefs were organized around Harper's jobs instead of modules, and every reviewer was told to look at the captures before reading source. The different class of finding cannot be attributed to either alone. A clean test would run module-shaped briefs with look-first against job-shaped briefs without it, on the same captures.

The handoff's closing line says the team "never put the product in front of the one person it was built for." That overstates. `E-DEVICE-19` records a signed Debug build installed on Harper's phone on 2026-08-25, and the build-12 receipt shows two of three external testers on build 8. The precise claim is narrower and still the point: the only recorded verdict from Harper is the build-1 rejection of 2026-08-23, and build 12 reports zero installs. Every later evidence rung measures what the team could verify alone.

### Upstream Blueprint-template gap this exposes

`template/docs/methodology/global-rules/audit-discipline.md` catches an artifact that asserts it was verified and, after the 2026-09-01 entry, an artifact whose conclusion exceeds its method. It does not say that a verdict about a rendered surface requires the verdict-forming session to have seen the surface. `blueprint-dispatch` (agentic-ways-of-working) has a four-condition pre-flight with no ask-versus-brief-set check. Both are promotion targets once a second consumer shows the same shape.

### Downstream artifacts updated

- `(a path in the author's private workspace)` — perception clause
- `(a path in the author's private workspace)` — pointer under "Circular relay"
- `(a path in the author's private workspace)` — pre-flight step 5
- `docs/audits/2026-09-03-product-audit/` — handoff and nine reviewer reports, committed by the session that produced them

**References**:

- `docs/audits/2026-09-03-product-audit/HANDOFF.md` §1 (the ask and its clause split), §4 (six causes), §7 (the confound)
- `docs/evidence/screen-reviews/today-build13.md` line 162; captures `01-active-imported-calendar-event.png`, `04-dense-mixed-day.png`
- `decisions/0016-imported-events-carry-no-completion-state.md`; commit `19652ad`
- `docs/requirements-traceability.md` rows E-HARPER-1, E-DEVICE-19, E-TF-12
- `docs/product-requirements.md` FP-0 through FP-42

---

## 2026-09-01 — Judged screen review, experience brief, and divergence before Stage 3

**Trigger**: TestFlight build 12's Today screen lost a side-by-side comparison against a single-screenshot ChatGPT reply that had no access to this repository, and every gate in this initiative had passed.

**Scope**: Candidate for methodology promotion

**Bucket**: methodology

**Status**: Active

### What the amendment is

The methodology as run here can produce a screen that satisfies every recorded check and still loses to a stranger with one screenshot. Four gaps combined to make that outcome invisible from inside the process. Each one is quoted from this repository at `0a10091`, the commit that recorded build 12.

**Gap 1. A design review that forbids itself from proposing a design.**

`docs/evidence/research/category-design-review-2026-08-31.md` line 3 opens with the decision to "preserve one day surface and resist new top-level modules." Line 15 then states of its three accepted refinements: "These refinements do not create a new module, tab, dashboard, or visual system." A review that rules out a new visual system in its own framing cannot return one. The output is bounded to hierarchy nudges before the first observation is made.

The same file, line 5, records what its source check actually established: "layout/color/card rules were verified in source at `de47425`." Verifying that a rule exists in source is a different act from judging whether the screen the rule produces is good. The document does not claim otherwise. Nothing downstream asked for the second act.

**Gap 2. A comparison review whose conclusion outruns its own evidence ceiling.**

`docs/evidence/research/comparable-web-ios-interaction-review-2026-09-01.md` line 66 concludes: "No new candidate survives source comparison." That verdict rests on twelve marketing pages read at one desktop browser size and four Swift files, described at line 9 and line 87. The same document's "What could not be tested" heading at line 76 introduces, at line 78, what the method never touched: "setup, data-connection consent, interaction latency, keyboard navigation, VoiceOver, large text, Reduce Motion, focus return, error/retry behavior, linked-source authority, notification timing, edits after sync, and recovery after a failed source operation." A method that cannot observe an interaction cannot conclude that no interaction change is warranted. The honest reading of that evidence is "this method found nothing," which is a statement about the method.

The reviews were rigorous about provenance and wrong about scope. Provenance discipline does not supply a judgment the method was never able to make.

**Gap 3. The Definition of Done never asks whether the rendered screen is good.**

`docs/definition-of-done.md` as it stood at `0a10091` carries fourteen bullets at lines 7 to 20; thirteen name a check and the fourteenth names a disclosure rule. The amended file in this change renumbers them. The checks cover traceability, contracts, tests, accessibility, device proof, travel intake, provider action, trips, assistant review, per-activity attention, documentation, evidence durability, and delivery state; the fourteenth bullet requires that no known acceptance blocker is hidden. None asks a person who did not build the slice to look at the finished screen and say whether it works.

The evidence ladder at lines 28 to 39 has the same shape. It runs from "local source" through "physical install and launch" to "physical behavior accepted" and onward to tester acceptance. Every rung measures whether the thing runs, installs, and behaves. No rung measures whether the thing is any good to look at. "Physical behavior accepted" reads as though it covers this and does not: it accepts behavior.

Slice closeout at lines 45 to 51 is additive only. It records FP rows changed, tests and devices used, delivery state, open gaps, and resume point. Nothing asks what was removed, combined, or demoted. A process that only ever records additions accumulates.

**Gap 4. Tests that lock the wrong product semantics in place.**

Imported calendar events are read-only by product contract. `docs/product-requirements.md` line 15 says "Imported source facts remain read-only by default," and line 709 says "The EventKit adapter exposes no source-event create, update, or delete operation." The Today screen nonetheless offers a completion control on them: `ios/Minder/Minder/ContentView.swift` line 3119 routes `case .calendar, .minder` to `completionToggle`, which renders "Mark done" and "Mark not done" at lines 3157 and 3166. `ios/Minder/MinderUITests/VisualCorrectionUITests.swift` asserts that exact label text at lines 89, 107, and 156.

The tests are not wrong about the code. They are correct assertions about a wrong product model, and they now defend it. A UI test that asserts label copy converts a design question into a regression.

A related correctness defect sits beside it. `ios/Minder/Minder/CalendarService.swift` line 522 installs the `EKEventStoreChanged` handler, and its body calls `invalidateRefresh(for: .storeChanged)` at line 524. That marks the projection stale and never refetches. A rescheduled event stays stale until something else triggers a foreground read.

### The workaround applied

Three documents, all created or amended in this change:

1. `DIRECTION.md` at the repository root. Minder's art-direction record. It states what the Today screen argues, carries the taste hypotheses as hypotheses pending a cold review, and owns the object, action, and state matrix that says which objects may carry a completion control at all. It also carries the ledger that any authorized rule suppression must cite.

2. `docs/definition-of-done.md`, amended. A rendered-acceptance check, a new evidence-ladder rung for a cold whole-screen review, a subtractive closeout item, and a test rule that assigns semantics rather than copy to UI assertions.

3. `docs/design/redesign-plan.md`. Eight slices from baseline through implementation, each with a goal, inputs, outputs, owner tier, gate, and its blocker. Only the recommendation slice is blocked on a person.

### Upstream Blueprint-template gap this exposes

Four surfaces would need to change for this learning to hold outside Minder.

**Stage 2 (`METHODOLOGY.md` lines 197 to 226).** Stage 2 produces five behavior rules and a five-level design-system dictionary. Neither is an experience brief. Nothing in Stage 2 asks what the surface argues, what it refuses, or how dense it should be, and nothing requires competing concepts before one is chosen. `prototype/DESIGN.md` in this repository is a good instance of what Stage 2 asks for and still does not answer those questions.

**`design-principles-reviewer` (`.claude/agents/blueprint/reviewers/design-principles-reviewer.md`).** The gate verifies presence: that `prototype/DESIGN.md` exists, that five rules are named, that a testing baseline and architectural invariants are listed. Every check is satisfiable by a document that produces an unattractive screen. Its own closing rationale at line 63 says it exists so prototype builders do not reach for components that do not exist. That is a different failure from the one seen here.

**The DoD evidence ladder.** The ladder is template-shaped and reproduces in any consumer that copies it. Its rungs measure execution, not judgment, and the omission is not visible from inside the ladder.

**`template/docs/methodology/global-rules/audit-discipline.md`.** The rule catches an artifact asserting it was verified. It does not catch an artifact that verified the right thing and drew a conclusion its method could not support. Gap 2 is that second shape. The rule may need a companion clause: a conclusion may not exceed the evidence class its own method declares.

The canonical pattern for the fix is being written concurrently at `tools/blueprint/docs/patterns/judged-screen-pattern.md`. That file did not exist when this entry was written and its contents are not described here.

### Downstream artifacts updated

- `DIRECTION.md` — created
- `docs/definition-of-done.md` — rendered-acceptance check, ladder rung, closeout item 6, test-semantics rule
- `docs/design/redesign-plan.md` — created
- `docs/evidence/screen-reviews/README.md` — created

**References**:

- `docs/evidence/research/category-design-review-2026-08-31.md` lines 3, 5, 15
- `docs/evidence/research/comparable-web-ios-interaction-review-2026-09-01.md` lines 9, 66, 78, 87
- Codex session thread `01a05b4b-0fb3-7b32-ad6a-f9779d604035`
- Commit `cdee5d5` (prepare TestFlight build 12) and `0a10091` (record TestFlight build 12 release), branch `codex/minder-ai-native-release-plan`
