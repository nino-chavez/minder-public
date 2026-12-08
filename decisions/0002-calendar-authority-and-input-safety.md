---
adr: 0002
status: Accepted
date: 2026-08-20
serves: [caregiver/JOB-1, caregiver/JOB-2, parent-planner/JOB-1]
---

# ADR-0002 — Import the schedule, then protect the source

## Context

Calendar sharing makes setup plausible, but import alone does not solve daily execution. Real activities may omit an entrance, leave time, handoff, child-specific packing, or a one-day exception. The steering evidence also identifies data entry as the main adoption risk.

Two approaches were considered:

1. Treat the app as the new authoritative family calendar.
2. Treat the shared calendar as the schedule source and add an execution layer.

## Decision

The pilot treats the family calendar as the source schedule. The app adds reviewable execution details and exceptions without silently overwriting or deleting imported events.

Keyboard, voice, saved routines, recent items, and copy-from-prior-day must all produce the same review draft before saving.

### Clarification recorded 2026-08-24 — Calendar is read-only

Minder does not create, update, delete, move, or write back Calendar events. This is a product stop, not an implementation gap.

Only a separate later ADR with status **Accepted** may reverse this boundary. That ADR must name the user-authorized write flow, failure and recovery behavior, recurrence scope, and physical acceptance evidence. A Proposed ADR, roadmap, provider contract, or implementation package cannot grant Calendar write authority.

## Why

Replacing the family's calendar adds migration and duplicate-entry work before the product has earned trust. Writing every operational note back to the source also risks cluttering a calendar used by other family members and devices.

A separate execution layer lets the pilot test the hard part: turning an activity into a day someone can carry out. It also preserves a recovery path when parsing, recurrence, or permissions are wrong.

## Consequences

- Every imported activity keeps source identity and sync status.
- The interface distinguishes source facts from app-added details.
- Voice never performs a hidden mutation.
- Destructive changes require a preview and a reversible history.
- Recurring changes distinguish one occurrence from the series.
- Source-calendar writes are prohibited unless a separate later Accepted ADR explicitly reverses this decision.
- Native platform, calendar-provider, transcription, and offline-conflict choices remain separate architecture decisions.
