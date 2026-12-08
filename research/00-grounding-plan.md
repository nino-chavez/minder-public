# Ground the build in one real week

The first research cycle is narrow on purpose: one independent nanny, one consenting family, and one real workweek. The product category can expand later. The observations stay attributable to that context.

## The question this round analyzes

Can a caregiver turn a family's existing calendar into a reliable daily plan with less re-entry and fewer missed execution details?

The first round is not a market gate. It documents one repeated operating loop and directs the next product slice.

## The loop to observe

```text
family calendar
  -> imported activity
  -> caregiver reviews missing details
  -> keyboard or voice correction
  -> packing and handoff cues
  -> day-of execution
  -> parent sees the result
```

The same activity must be editable through keyboard and voice. Both paths must produce the same review screen and the same saved record.

## What success looks like

For one real week, the caregiver can:

- Import the schedule without retyping the week
- Understand what happens next at a glance
- Add or correct an activity quickly
- Distinguish one-day changes from recurring schedule changes
- See where to go, when to leave, who is involved, and what to bring
- Recover from a mistaken entry without losing the original calendar event

The parent can share the plan without becoming the caregiver's data-entry clerk.

## Safety boundaries

- Imported calendar events remain attributable to their source.
- The app does not silently overwrite or delete source-calendar events.
- Voice input produces a draft for review before saving.
- A recurring edit asks whether it applies once or to the series.
- Location sharing is off by default and is not needed for the first loop.
- The repository stores anonymized structures and timings, not family data.

## What stays outside the first build

- Payroll, tax, timecard, and employment compliance
- Caregiver discovery or family matching
- Medical records and medication management
- Continuous location tracking
- A full family chat product
- General household task management
- Agency scheduling across many caregivers and families

## Inputs still required

The iPhone device work begins after the caregiver and family supply consent, identify the selected EventKit calendars, confirm the household calendar provider and sharing mode, and prepare one anonymized test week. Those facts determine the integration behavior. They do not gate the product build.
