# Minder web prototype — interaction lock

Status: proposed, synthetic data only. This is the caregiver-weighted web feedback surface; the everyday-planner product requirements govern the native product and mixed-day direction.

## Primary flow

```text
/today
  -> /activity/soccer-practice
  -> /capture-review
  -> save a local overlay
  -> /today?changed=soccer-practice

/pilot-summary
  -> feedback themes and next product priorities
```

The source calendar remains read-only. A correction creates a separate local detail. The interface must say this before and after save.

## Shared product structure

```text
Caregiver             Parent planner        Older child, later
Today                 Today                 My day
Add to Minder         Plan                  My prep
Routines              Review
                      Routines
```

These navigation sets are role-shaped views of one shared day in Minder. They do not create separate copies of an activity. Product feedback remains a prototype/research destination rather than the parent's future Review surface.

## Prototype annotation layer

```text
Every prototype route
  floating Feedback button
    Feedback notes panel
      Comment on overall page
      Comment on a specific section
      saved notes
      Saved note: numbered screenshot / target / comment
      Share feedback + screenshots / Copy all / Download / Clear

Annotation mode
  select visible section
  write note in bottom sheet
  save -> numbered marker beside section
```

The layer is separate from Minder product state. It stores feedback screenshots only in the reviewer’s browser until they deliberately share or download them, and warns against private family details. Tap is the primary path; keyboard focus plus Enter is the equivalent selection path.

## Mobile structure

```text
Today
  proposal notice
  Harper's Day + family label
  date
  compact week rail
  person filters: All / Maya / Leo / Sam
  shortcuts: Car / Quick info / Contacts / Add
  right now, when active
    largest activity card on the page
    child emoji + name / status / title
  two compact disclosures, side by side
    Don't forget / checkable things to bring
    Notes and reminders
  coming up
    first activity title + start time + relative countdown
    leave time + estimated drive + arrival buffer + leave alert
    Open Maps
    missing-detail prompt + repair action
    remaining activities as compact chronological rows
  completed disclosure

Activity
  status + title
  local Minder details
  source calendar facts
  Open in Maps action
  visible More menu
  change history

Review detail
  one typed-or-dictated field
  exact value being saved
  today-only scope
  source-calendar boundary
  save / clear / cancel

Feedback review
  current feedback state
  keep / refine / add / later themes
  next product priorities
```

Today remains one chronological column at every current prototype width. Activity detail and feedback themes may use equal two-column grids from 760px. Every layout preserves the mobile document and focus order.

## Touch and gesture rules

```text
Use now
  tap             open, check packing, save, directions, mark done
  vertical scroll move through the chronological day
  keyboard voice  dictate into the ordinary text field
  Undo            restore packing, completion, or a removed overlay

Defer until direct use supports it
  swipe reveal    reversible completion only
  drag handle     app-owned routine and packing order only
  long press      shortcut to the same visible More menu

Never
  swipe-delete a calendar-linked activity
  drag source activities into a new order
  make a gesture the only route to an action
  infer completion or arrival from time or location
```

## Priority rules

One action is primary on each screen. Priority is: unresolved safety, physical action, inspect, continue the product loop. Source facts and local execution details are always separate siblings, never merged.
