---
adr: 0005
status: Accepted
date: 2026-08-20
supersedes: [0001-partial, 0003-partial]
serves: [caregiver/JOB-1, caregiver/JOB-2, parent-planner/JOB-1]
---

# ADR-0005 — Commit to the build; use family feedback to shape it

## Context

The earlier discovery plan treated pilot-family use as a gate that could lead to build, adopt, pivot, or stop. That is no longer the owner's intent. This product will be built for personal use regardless of market evidence.

## Decision

Build the caregiver-ready run sheet through the existing lean Blueprint workflow. the pilot user's nanny experience and ongoing feedback are the primary product-design inputs. First-principles product design, direct observation, and technical constraints complement that input.

Feedback decides priority, interaction design, scope, and implementation sequence. It does not decide whether the product deserves to exist.

Blueprint continues to hold product decisions, safety boundaries, architecture choices, and verified implementation evidence. Its quality and safety checks remain. Market-validation and go/no-go gates do not.

## Consequences

- The roadmap proceeds from prototype to a working device slice.
- Jam and similar products remain pattern references, not adopt-instead-of-build alternatives.
- Pilot-family feedback produce backlog changes and design revisions, not a stop verdict.
- Low-use features may be removed or deferred without reopening the decision to build the product.
- Calendar authority, privacy, recurrence correctness, and explicit review-before-save remain product invariants rather than market gates.
- The native framework is selected from actual device and calendar-provider facts.
