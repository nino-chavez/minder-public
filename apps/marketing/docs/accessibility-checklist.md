# Minder launch site accessibility contract

- Semantic header, navigation, main, sections, ordered lists, and footer.
- One visible `h1` on every route.
- Skip link appears on keyboard focus.
- Text contrast targets WCAG AAA; controls target at least WCAG AA.
- Every interactive target is at least 44 by 44 CSS pixels.
- Focus indicators use a visible two-pixel outline with offset.
- Sample-data and release-status meaning never relies on color alone.
- Images carry useful alternative text; decorative marks use empty alternative text.
- Navigation works without JavaScript.
- All three demo chapters remain readable without JavaScript.
- Demo chapter links are anchors and expose the current chapter with `aria-current` when enhanced.
- Demo forms keep visible labels, native controls, and polite live status messages.
- Demo actions use native buttons; packing choices use native checkboxes.
- Motion uses opacity or transform only and stops under `prefers-reduced-motion`.
- Lines of explanatory copy stay below 68 characters where practical.
- The mobile layout starts at 320 pixels without horizontal scrolling.
