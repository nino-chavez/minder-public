# Caregiver run-sheet feedback script

Status: proposed feedback cycle using anonymized real schedules. The current screens contain synthetic data only.

## The product-design question

Can an existing family calendar become a reliable caregiver run sheet without duplicate entry or repeated parent texts?

The product is committed to build. The week helps decide how the caregiver execution layer should work and which problems the next slice should address.

## Before the week

1. Ask the parent to share the calendar they already maintain. Do not ask them to re-enter the week.
2. Copy only the minimum anonymized event facts needed for the rehearsal.
3. Keep imported calendar facts read-only.
4. Add caregiver details as a separate local layer.
5. Agree that no real child names, live location, audio, or sensitive notes enter the prototype.

## Each pilot day

The caregiver opens Today before the first handoff.

For each activity, record only observable evidence:

- What needed to be known to carry out the activity?
- Was that fact already present in the family calendar?
- Where did the missing fact arrive instead: text, conversation, memory, or nowhere?
- When did the caregiver return to the run sheet, and what were they trying to do?
- Did the caregiver still need to ask the parent a clarification question?
- Did maintaining the run sheet take more effort than it removed?

Do not ask whether the caregiver “likes the app.” Ask about the last activity they actually completed.

## End-of-week product priorities

- Keep flows that make preparation or handoff easier.
- Refine flows that work but require correction, explanation, or repeated taps.
- Add capabilities for repeated missing information, especially packing, handoffs, same-day changes, and arrival instructions.
- Prioritize message intake when important changes regularly arrive outside the calendar.
- Add nanny-operations capabilities when shifts, pay, logs, mileage, or multiple families become part of the real workflow.
- Remove or defer features that add maintenance without helping the caregiver.
- Fix any unsafe calendar mutation, recurrence error, or privacy failure before shipping that implementation.

## Prototype verification receipt

Checked locally on 2026-08-20:

- Production build passes.
- Type checking passes with two pre-existing scaffold hints and no errors.
- All four prototype routes render with one first-level heading.
- Each route exposes at most one primary action.
- Today, activity detail, correction review, and pilot review have no horizontal overflow at a 320-pixel viewport.
- The correction review rejects a missing required detail and moves focus to the error summary.
- A reviewed correction persists in browser storage, returns to Today, announces “Family calendar unchanged,” and moves focus to the changed activity.
- Removing a local detail clears only the browser-local overlay, returns to Today, and confirms that the family calendar is unchanged.
- The product prototype invokes no calendar, microphone, location, tracking, backend, or model service.

Not verified:

- Real calendar import or recurrence behavior.
- Real keyboard dictation on the pilot phone.
- Notification delivery, maps handoff on a physical phone, or offline restart.
- Parent collaboration or multi-device synchronization.
- Any outcome from real family use.
