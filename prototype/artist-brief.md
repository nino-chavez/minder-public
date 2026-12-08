# Artist brief — soft family utility

The prototype should feel soft, fresh, feminine, polished, neutral, and fast with one hand. The visual reference is a personal family calendar crossed with a native mobile day planner: warm enough to feel cared for, disciplined enough to operate a real caregiver shift.

Use a soft ivory canvas, near-white schedule surfaces, deep plum-neutral structure, and vivid family-selected person accents. Muted lavender/periwinkle is the primary interface accent, soft butter yellow belongs to travel and attention, and dusty sage/olive belongs to secondary and completed states. Avoid icy blue-gray canvases, bright purple, beige-heavy neutrals, orange, terracotta, and overly golden tones. The small brand gradient may move from muted periwinkle to dusty rose; it never indicates status, authority, or an action result.

Family-selected emoji and colors create the fast visual identity Harper preferred in the Google AI Studio reference. Each person or activity uses an emoji, a pale chip, and a narrow card edge plus a visible name. Status always uses a word and a symbol. Never use emoji or color as the only cue, and never wash the full card in person color.

Use Apple system typography in native implementations. SF Pro Rounded may add warmth to short headings and activity titles; SF Pro Text carries body copy and operational detail. The web prototype uses the corresponding system and `ui-rounded` stacks. Preserve Dynamic Type hierarchy and stack horizontal content before truncating important time, location, packing, or handoff text.

Cards and panels use 22px corners; controls use 14px. Use a 4px spacing scale and 44px preferred targets. Near-white cards sit on the ivory canvas with thin lavender-gray borders. Use only a soft resting shadow for schedule cards and a stronger floating shadow for menus, sheets, and the active date.

Use this compact token system rather than adding one-off values:

```css
:root {
  --color-canvas: #fbfaf7;
  --color-surface: #fffefc;
  --color-recessed: #f1eff6;
  --color-border: #e1dee8;
  --color-border-strong: #817a91;
  --color-ink: #242133;
  --color-muted: #625d70;
  --color-action: #403a56;
  --color-action-hover: #302b45;
  --color-action-soft: #efedf5;
  --color-focus: #665b98;
  --color-brand-violet: #7569a5;
  --color-brand-pink: #bf668e;
  --color-person-a-text: #b42370;
  --color-person-a-bg: #ffeff8;
  --color-person-b-text: #5b4100;
  --color-person-b-bg: #fff3c4;
  --color-person-c-text: #146c94;
  --color-person-c-bg: #e7f2ff;
  --space-1: 4px;
  --space-2: 8px;
  --space-3: 12px;
  --space-4: 16px;
  --space-5: 24px;
  --space-6: 32px;
  --space-7: 48px;
  --radius-control: 14px;
  --radius-panel: 22px;
  --radius-pill: 999px;
}
```

The signature element is a soft, layered day stack: a light, compact horizontal day rail and quiet family filters lead into one dominant Right Now card, two paired preparation disclosures, and a quieter Coming Up sequence. Later activities become condensed rows rather than repeating full cards. The Today tile remains unmistakable without becoming the page’s strongest element. On mobile the rail scrolls horizontally and retains visible Previous, Next, and Today controls. It supplements the chronological run sheet; it does not turn the caregiver home into a month calendar.

Today remains a chronological single column at every current prototype width. Activity detail and feedback may use equal columns from 760px. Desktop widens the same product rather than inventing a dashboard.

## Apple Human Interface Guidelines application

- **Purpose and simplicity:** Put the current or next activity, its time, person, and unresolved detail first. Every element earns its place.
- **Agency:** Provide visible Cancel, review, and Undo paths. Never let an agent or gesture commit a hidden change.
- **Responsibility:** Keep source-calendar authority explicit. Request Calendar, Microphone, Contacts, or Location access only when the person invokes the feature that needs it, with a specific explanation.
- **Familiarity:** Use standard navigation, controls, sheets, alerts, and gestures. Tap is primary. Swipe, drag, and long press are optional accelerators with visible alternatives.
- **Flexibility and accessibility:** Support Dynamic Type, VoiceOver, Reduce Motion, Increase Contrast, keyboard access, and layouts that stack instead of truncating essential content.
- **Feedback:** Input, save, completion, removal, permission, and synchronization changes produce immediate visible and announced feedback.
- **SF Symbols:** Native builds use familiar symbols at the weight and scale of nearby SF text. Symbols accompany labels for important actions and states.

Apple documents a 44×44pt default iOS control size and a 28×28pt minimum. Minder keeps 44pt as the preferred target because the app is frequently used while moving and under divided attention.

At 400% zoom or an equivalent constrained text viewport, no route may create horizontal page overflow. Replace the full inline navigation with the brand, current section, and an accessible overflow control when necessary. Panels and headings must be allowed to shrink with `min-width: 0`.

On mobile, keep a missing-detail warning beside its repair action. Place source time and location after that resolution path. A map control displays **Open in Maps** while its accessible name includes the exact destination and map service.

Packing uses full-row semantic toggles inside a collapsed Things to bring disclosure. Notes and reminders use their own disclosure. Checked, completed, removed, and saved states announce their change and provide Undo where reversible. Motion is short, functional, and removed or replaced when Reduce Motion is enabled.

Avoid emoji-only identity, color-only status, full-card person colors, gradient action buttons, tiny unlabeled utilities, metric dashboards, chat bubbles as the entry interface, glass on schedule content, celebratory motion, and any visual implying that the source calendar was edited.

## Verified Apple references

- https://developer.apple.com/design/human-interface-guidelines/design-principles
- https://developer.apple.com/design/human-interface-guidelines/accessibility
- https://developer.apple.com/design/human-interface-guidelines/typography
- https://developer.apple.com/design/human-interface-guidelines/color
- https://developer.apple.com/design/human-interface-guidelines/layout
- https://developer.apple.com/design/human-interface-guidelines/gestures
- https://developer.apple.com/design/human-interface-guidelines/privacy
- https://developer.apple.com/design/human-interface-guidelines/sf-symbols
