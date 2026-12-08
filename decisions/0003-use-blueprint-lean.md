---
adr: 0003
status: Accepted
date: 2026-08-20
serves: [caregiver/JOB-1, caregiver/JOB-2, parent-planner/JOB-1]
---

# ADR-0003 — Use Blueprint lean; let agents execute inside it

## Context

The initiative has enough steering to build. The product frame, source-calendar authority, permissions, privacy boundary, native integration path, and first user still affect the shape of the product.

Two delivery modes were available:

1. Give the conversation directly to build agents and let implementation choices settle the open questions.
2. Run a lean Blueprint path that preserves product input, decisions, a focused prototype, and architecture choices while agents build.

## Decision

Use a greenfield, Tier 1 Blueprint initiative with lean execution. Agents remain the execution mechanism; Blueprint owns the evidence and decision record they work from.

## Why

Direct agent execution is appropriate, but unrecorded implementation choices could silently decide who owns the calendar, whether voice writes immediately, who may see a child's location, and whether the product is for a nanny, parent, or agency.

The lean path adds enough structure to keep those choices visible without demanding a full market study or enterprise document set.

## Consequences

- Stage 1 research stays focused on the first-user loop and a small comparable set.
- The first working slice covers calendar intake, correction, and day-of execution.
- Architecture decisions use the pilot user's phone, calendar provider, and sharing mode.
- Agents may build product slices and spikes directly once each decision has an owner.
- This initiative does not need a new Blueprint methodology pattern unless the work exposes a repeatable failure the current method cannot represent.

ADR-0005 supersedes the earlier implication that user evidence could stop the build. Feedback now shapes the backlog and design; it is not a go/no-go gate.
