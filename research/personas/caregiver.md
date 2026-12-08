---
evidence_status: observed
jtbd:
  surface: /today
  time_budget: 5 seconds
  job: See the next activity, departure time, destination, handoff, and things to bring while running a shift.
  acceptance: Identifies the next required action and any unresolved detail within 5 seconds without opening the source calendar or a message thread.
---

# Caregiver

The caregiver is the primary first user. Direct steering input shows interest in packing support and calendar integration. The family's willingness to share its calendar is reported through the caregiver and still requires direct consent.

## JOB-1 — Run the day

The primary job is defined in the frontmatter for `/today`.

## Current behavior to observe

- Checks the family's schedule before or during a shift
- Receives missing details or changes through channels not yet inventoried
- Remembers or reconstructs what each child needs
- Coordinates transportation and handoffs

## JOB-2 — Correct the plan

When a plan changes, add the correction by keyboard or operating-system dictation, inspect the proposed details, and fix only the uncertain fields without repeating the entire entry.

This secondary job remains a research hypothesis. The one-week observation will refine how corrections and their sources should work.

jtbd:
  surface: /capture-review
  time_budget: 60 seconds
  job: Correct one changed activity without repeating details that are already right.
  acceptance: Reaches the same review fields from typing and dictation, resolves every marked uncertainty, and saves no change without explicit confirmation within 60 seconds.

## JOB-3 — Shape the next iteration

Review the week with the parent planner and turn concrete moments into keep, refine, add, or later product priorities.

jtbd:
  surface: /pilot-summary
  time_budget: 3 minutes
  job: Explain what helped, what got in the way, and what the caregiver needed but could not do.
  acceptance: Grounds each priority in a specific activity or handoff and identifies the next interaction to improve within 3 minutes.
