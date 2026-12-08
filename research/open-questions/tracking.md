# Open questions

## Confirm during the iPhone device spike

- Which EventKit calendars may the pilot read?
- Which calendar service feeds the family's household display, and how does it surface through EventKit?
- Is calendar access read-only, delegated editing, or a separate shared calendar?
- Does the family expect app changes to write back to the source calendar?
- How should a one-time exception behave when the source event repeats?
- How do recurring, moved, and deleted occurrences retain or lose identity?
- How should unavailable or stale MapKit travel estimates appear?
- When a start time, destination, or travel estimate changes, is the prior leave alert cancelled and replaced correctly?
- Which local state remains usable after relaunch or without a network connection?

## Blocks a pilot protocol

- Which family data may be used, and how will it be anonymized?
- How are same-day changes communicated today?
- Which actions require parent review? This blocks FP-10, not the caregiver device slice.
- What is the smallest completion signal the parent would value?

## Does not block Stage 0

- Product name
- Business model
- Older-child participation
- Temporary trip sharing
- Hosted versus on-device transcription
- Hosted model provider and model-routing policy
- Subscription allowance, per-user quota, and expensive-tool budget
- Optional bring-your-own-key support

SwiftUI and iPhone-first delivery are settled by ADR-0006. The remaining questions stay open until direct family evidence or the physical-device spike resolves them.
