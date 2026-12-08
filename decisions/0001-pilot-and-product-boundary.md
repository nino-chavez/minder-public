---
adr: 0001
status: Accepted
date: 2026-08-20
serves: [caregiver/JOB-1, parent-planner/JOB-1]
serves_as:
  caregiver: beneficiary
  parent-planner: decider
---

# ADR-0001 — Start with a nanny workflow inside a family logistics product

## Context

The direct product input comes from one caregiver reacting to a nanny-oriented concept. She valued the packing list and calendar integration. She also reported that the family would share its calendar and already uses a household calendar display. The input is recorded in `research/current-state/2026-08-20-steering-notes.md`.

Three frames were available:

1. A nanny business app
2. A parent or caregiver coordination app
3. A general task or resource manager

Each wider frame adds plausible users while weakening the first build focus.

## Decision

Build for **family logistics execution**. Use the pilot user's real nanny workflow as the first pilot and caregiver execution as the first view.

The nanny use case is the entry point, not the product boundary. Parents remain the likely planners and decision-makers. Older children remain possible scoped contributors after direct evidence supports them.

## Why

A nanny-only product would pull the roadmap toward payroll, jobs, compliance, and caregiver business administration. None of those appeared in the pilot's reaction.

A generic task manager would erase the hard parts that make this problem specific: shared calendars, child-by-child preparation, transportation, handoffs, recurrence, permissions, and family privacy.

The family logistics frame preserves the specific workflow while allowing the same plan to serve a parent, caregiver, or older child in different roles.

## Consequences

- The first build optimizes for one caregiver and one family.
- Product language should describe activities, handoffs, preparation, and the family plan rather than nanny employment.
- Parent feedback informs delegation features; it is not a gate on the build.
- Older-child contribution remains a later design track, not a first-slice requirement.
- Payroll, marketplace, medical records, and continuous location tracking remain out of scope.
- A move to a parent-first or agency-first product requires a new ADR and a review of downstream research.

## Stage 1 correction — 2026-08-20

Direct review of Jam's current product and help documentation showed that it already describes itself as family logistics and supports connected calendars, caregiver permissions, assigned drivers, event packing, and reviewed voice or text capture. The broad category remains useful internally, but it is not a differentiated claim.

The build wedge is now stated more narrowly: **turn a family-owned calendar into a caregiver-ready run sheet with faster, safer correction of imported schedule data.** The first actor and out-of-scope boundaries are unchanged. ADR-0005 removes the earlier go/no-go interpretation of the pilot.
