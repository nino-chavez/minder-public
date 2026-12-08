---
adr: 0016
status: Accepted
date: 2026-09-01
serves: [caregiver/JOB-1, parent-planner/JOB-1]
---

# ADR-0016 — Imported Calendar events carry no completion state

## Decision

An imported Calendar occurrence has no "done" state in Minder. Today and the
activity detail view show no completion control for it, and an older overlay
completion flag is never surfaced. Minder-owned activities and tasks keep their
completion toggle.

## Why

The overlay model let Minder attach a generic completion to any imported event.
That produced "Mark done" on a read-only meeting in build 12, and "Mark not
done" as its persistent reverse. Comparable products that import calendars keep
imported events read-only and separate from completable work. A meeting is not
done; it ends.

## What stays open

A caregiver's imported events are often the handoffs the day is about. Whether
such an event can carry a local, clearly labeled outcome ("Picked up 3:12") is
decided in the object, action, and state matrix for the redesign, not here.
Nothing in this decision blocks that; it removes only the generic toggle.

## Consequences

- `MinderOverlay.isComplete` remains a stored field so existing data and the
  unmatched-detail review keep working. Today, the widget, and the detail view
  ignore it for imported events.
- UI tests that asserted "Mark done" on a Calendar item now assert its absence.
- PRD lines that list "completion" among reversible Minder-only changes apply to
  Minder-owned items only.
