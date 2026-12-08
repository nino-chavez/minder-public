# Minder slice Definition of Done

Apply this checklist to each native or shared prototype slice. The PRD remains the acceptance authority. This checklist defines the evidence needed to call a slice done.

## A slice is done only when all applicable checks are true

- **Traceability:** Every affected FP row in [requirements traceability](requirements-traceability.md) names the owning files, tests, evidence, status, and remaining gap. The row links to the PRD instead of copying its acceptance criteria.
- **Design and state contracts:** The implementation preserves source authority, exact identity, provenance, review-before-save, privacy, and reversible local changes. A proactive local cue also proves opt-in, expiry, dismissal, unchanged-state suppression, and changed-evidence behavior. Any deliberate contract change updates the PRD or an ADR first.
- **Rendered acceptance:** A reviewer who did not implement the slice and has not read its rationale reviews device captures of every changed surface across the representative states in [DIRECTION.md](../DIRECTION.md), and records accept or revise in `docs/evidence/screen-reviews/`. Passing tests and source verification do not satisfy this item.
- **Tests:** Focused tests, the full relevant simulator suite, and the simulator build pass. New logic has deterministic unit or service coverage. New user behavior has proportional UI coverage. A UI test asserts semantics such as role, state, and reversibility, not label copy, until that copy has passed a content read recorded in [DIRECTION.md](../DIRECTION.md).
- **Accessibility:** Primary controls have clear labels and 44-point targets. Dynamic Type, VoiceOver, focus, contrast, and motion are checked at the layer where the slice can affect them. Unrun device accessibility cases remain open.
- **Device proof:** EventKit, MapKit, notifications, dictation, signing, persistence across termination, and other device-only behavior are tested on a named physical iPhone when the slice changes them. A simulator result cannot satisfy this item.
- **Travel intake, when applicable:** On a named iPhone, use a real supported Share representation or explicitly paste selected confirmation text when the source app offers no useful Share action. Review, correct, save, force-close, relaunch, and verify the reviewed values and that raw confirmation text was not retained. Open an exact source link only when that input supplied one. No safe source action is an acceptable result; an inferred action is a stop. Provider status, check-in, and other excluded actions are not implied by this receipt.
- **Travel provider action, when applicable:** The fail-closed capability registry is integrated. A generic action appears only from a current `validated` entry with owner, evidence date, review date, and tested fallback. Current production American and United catalog entries are `implementedOnly` and cannot clear this check. A missing action is acceptable; a generated reservation link is a stop.
- **Reviewed Trip and safe handoffs, when applicable:** Create, inspect, update, reject, accept, force-close, and relaunch one Trip. Confirm a departure/arrival projection without changing its reviewed instant. Before Directions or Call, show the exact reviewed address or number; do not claim success after the handoff. A synthetic same-store migration and corrupt-store fail-closed test do not replace an installed-store migration receipt.
- **Assistant review and suggestions, when applicable:** Bind each preflight to the exact activity, draft, or Trip segment and fail closed when its version changes. Save only an explicitly reviewed eligible target. Suggestions default off, name their evidence and expiry, support dismiss/restore, and reappear only after changed evidence. Neither path may search broadly, run on appearance, notify, use a provider, or write Calendar.
- **Per-activity attention, when applicable:** For one imported recurring occurrence and one Minder-owned activity, set Priority, Informational, and Hidden today; save and relaunch; verify the right list placement; restore from each non-priority list; and Undo every transition. Confirm the Calendar event and calendar role are unchanged. Check clear labels, VoiceOver, Dynamic Type, focus order, and 44-point controls on device.
- **Documentation:** Current architecture, test strategy, handoff, and requirement status match the code. Historical research stays historical and is not rewritten as current proof.
- **Durable evidence:** A governing traceability claim links to a committed receipt before its result bundle or build scratch is deleted. `DerivedData` and `$TMPDIR` are never the durable evidence store. Follow [Evidence retention](evidence-retention.md).
- **Delivery evidence:** The exact highest delivery state reached is recorded. Upload, review, tester availability, install, and tester acceptance are separate states.
- **No known acceptance blocker is hidden:** Remaining gaps are named. If a required check is intentionally not applicable, the slice records why.

An invalid result bundle, a removed test attempt, a compile failure repaired by a later commit, or a 0/1 UI result is recorded as a gap. None may be summarized as a passing test.

## Evidence names are literal

Use only the highest state actually observed:

    local source
      -> automated test
      -> simulator build
      -> physical build
      -> physical install and launch
      -> rendered whole reviewed cold
      -> physical behavior accepted
      -> archive validated
      -> App Store Connect upload complete
      -> external Beta App Review approved
      -> build available to tester
      -> tester installed
      -> tester acceptance passed

The cold-review rung applies from build 13 forward. A `physical behavior accepted` recorded before it existed claims behavior only, and does not imply a rendered review.

Never collapse this sequence into “shipped,” “released,” “in TestFlight,” or “device verified” without naming the exact evidence.

## Slice closeout

The slice closeout states:

1. FP rows changed;
2. tests and devices used;
3. exact delivery state;
4. open gaps;
5. safe next resume point;
6. what was removed, combined, demoted, or moved behind disclosure; if nothing, why.

If any required item above is open, the slice is **partial** or **implemented-open** in the traceability vocabulary. It is not **verified**.
