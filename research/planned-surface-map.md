# Planned surface map

This began as the greenfield surface inventory. All nine routes now exist as a hosted prototype using synthetic fixtures and browser-local state. They are not production calendar, identity, or shared-data integrations.

| Surface | Purpose | Primary actor | Access state | Content source | Template |
|---|---|---|---|---|---|
| `/today` | Run the current shift | Caregiver | Pilot fixture | Imported activity snapshots plus local overlays | Chronological run sheet |
| `/capture` | Add a detail by typing, pasting, or dictating | Caregiver | Pilot fixture | User-entered text associated with one activity occurrence | Add-details form |
| `/capture-review` | Review the exact proposed detail before saving | Caregiver | Pilot fixture | Add-details draft normalized into review fields | Field review |
| `/activity/:id` | Inspect source facts and execution details | Caregiver | Pilot fixture | Source snapshot, provenance, packing, handoff, history | Activity detail |
| `/routines` | Reuse packing and handoff details | Caregiver and parent planner | Pilot fixture | App-owned routine fixtures and local overlays | Routine library |
| `/plan` | Review upcoming activities and local details | Parent planner | Pilot fixture | Imported snapshots plus local overlays | Upcoming plan |
| `/review` | Find changes proposed in Minder | Parent planner | Pilot fixture | Pending and resolved proposals | Review queue |
| `/review/:id` | Approve or decline one proposed change | Parent planner | Pilot fixture | One stored proposal plus source context | Proposal decision |
| `/pilot-summary` | Turn direct feedback into product priorities | Parent planner and caregiver | Facilitated review | Observations, friction, requests, and next-slice priorities | Feedback summary |

## Deliberately absent

There is no app-owned month calendar, family chat, payroll, marketplace, continuous map, older-child account, or multi-family dashboard in the first prototype. Source-calendar editing opens the existing calendar rather than creating a competing edit surface.

## Product IA after the caregiver prototype

Minder grows as one role-adaptive view of a shared day. The caregiver prototype does not need to display every later destination.

| Navigation destination | Job | Visible to |
|---|---|---|
| Today / My day | Run permitted activities in chronological order | Caregiver, parent, older child with a personal projection |
| Plan | Review upcoming source occurrences and details saved in Minder | Parent planner |
| Add to Minder | Turn a message, typed text, or dictation into a reviewed proposal | Caregiver and parent planner |
| Review | Approve or reject changes proposed in Minder | Parent planner or delegated family editor |
| Routines | Reuse packing, handoff, and activity details | Parent planner and permitted caregiver |
| My prep | Check personal packing and contribute bounded status | Older child, later |

The underlying unit is an activity occurrence, not a child page or a generic task. Source facts, local overlays, proposal status, completion, packing, and handoff remain separate records with separate authority.

## Structural dictionary

- **L0 tokens:** system type scale, accessible neutral surfaces, one color per person, separate state labels
- **L1 atoms:** time, person marker, source badge, state badge, checkbox, unresolved marker, primary action
- **L2 molecules:** activity header, departure row, handoff row, packing item, provenance row, review field
- **L3 organisms:** next-activity card, happening-now card, completed group, review draft, feedback theme
- **L4 templates:** chronological run sheet, activity detail, field review, product feedback summary
