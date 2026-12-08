# Google AI Studio prototype review

Source inspected: a local download of that prototype

Review method: direct code and data-model inspection on 2026-08-20. The source dependencies were not installed, so this review does not claim a fresh rendered-browser inspection of the downloaded copy.

## What the prototype contributes

The Google AI Studio prototype is more than an early mood board. It contains a broad working product hypothesis:

- A chronological daily bubble timeline, sorted by time
- A strong Right Now or Immediate Next Up anchor
- Child-specific identity and filtering
- Per-activity packing checklists and completion state
- Direct add, edit, duplicate, and delete actions
- Day selection, recurring schedule presets, and shift windows
- A large-text glance mode
- One-tap map handoff
- Natural-language schedule intake with a parsed preview before import
- Local persistence for children, family details, events, and shifts

These concepts explain the pilot user's positive reaction to packing lists and calendar-led planning. They also broaden the research backlog beyond the narrower first run-sheet prototype.

## Concepts to preserve

1. **Right Now anchor.** The most useful part of the timeline is not the bubble styling; it is the immediate answer to what is happening and what comes next.
2. **Chronological day.** The day view is the correct operating surface for the caregiver.
3. **Packing as checkable work.** Packing belongs close to the activity and supports completion, not merely display.
4. **Direct editing.** Add, edit, duplicate, and remove are first-class interactions rather than hidden assistant commands.
5. **Reusable schedules.** Presets are a promising repeated-entry pattern alongside calendar import.
6. **Paste then review.** A parent text can become candidate activities, but the preview must be safer and more editable than the current implementation.
7. **Glance treatment.** Large, reduced information can help before departure or during a handoff. The product must not encourage interaction while driving.

## Concepts to challenge before reuse

### Imported facts and local details are fused

`ScheduleEvent` stores title, time, location, notes, checklist, and completion as one editable record. It has no source-calendar identity, provenance, recurrence scope, freshness, or separate caregiver overlay. Reusing this model would erase the central authority boundary already established in ADR-0002.

### Missing information is guessed

The local parser assigns fallback times such as `15:00`, a fallback title, and locations such as `See notes`. The AI mapping also supplies a default time when none is returned. A childcare schedule must expose missing or ambiguous facts as unresolved rather than turn them into plausible-looking instructions.

### Import replaces the selected day

The import handler assigns the generated event array directly to the selected date. The modal declares a `replaceExisting` state, but that state does not control the apply behavior. A reviewed import can therefore replace existing local work without a functioning merge choice.

### Private family text leaves the device

When configured, the server sends the raw parent message and known child names to Gemini. The interface does not show a data-sharing boundary before parsing. A future network parser needs explicit disclosure, data minimization, and a local or deterministic first pass.

### Sensitive data is over-collected

The prototype models and stores child ages, allergies, car-seat positions, emergency contacts, home address, gate and alarm codes, Wi-Fi credentials, a medical policy reference, shift rate, and detailed family notes in browser local storage. Some may become valuable later, but they should not enter the first calendar-execution slice as one undifferentiated family record.

### The visual system carries too many meanings

The prototype uses child colors, category colors, gradients, emoji, completion treatment, and bubble styling at the same time. The calmer run-sheet design should preserve person identity and state clarity while reducing visual competition.

## Product synthesis

The downloaded prototype strengthens the committed build in three areas:

```text
current run-sheet direction
  + Right Now anchor
  + full activity add/edit/duplicate/remove
  + reusable day and activity presets
  + safe paste-to-candidate review
```

It does not change the calendar-authority model. Imported occurrences remain read-only snapshots. Packing, handoff, completion, and caregiver notes remain local overlays.

Shift, pay, emergency, house-access, and medical information are now documented product candidates. Research and pilot feedback will decide their sequence and data boundaries, not whether the core product is built.
