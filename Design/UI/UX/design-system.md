# SaBai web design system

**Status:** Initial draft for the public web and compliance pages. Review with the
product team before using it as a final brand guide.

## Direction

Use a calm, warm, community-first visual language: parchment surfaces, deep
evergreen ink, and a restrained gold accent. Keep legal content quiet and
readable rather than decorative. Color is never the only way to express state.

## Tokens

The single token source is [`tokens.css`](./tokens.css). Import that stylesheet
and use its custom properties; do not redefine token values in component CSS.

### Color

| Token | Use |
|---|---|
| `--color-canvas` | Page background |
| `--color-surface` | Cards, navigation, dialogs |
| `--color-ink` | Primary text |
| `--color-muted` | Supporting text |
| `--color-brand` | Primary actions and brand marks |
| `--color-brand-strong` | Hover/focus action state |
| `--color-on-brand` | Text and icons on `--color-brand` surfaces |
| `--color-chip` | Soft pill background (e.g., effective date badge) |
| `--color-warning-bg` | Warning/placeholder callout background |
| `--color-warning-border` | Warning/placeholder callout border |
| `--color-overlay` | Modal dialog backdrop overlay |
| `--color-accent` | Gold highlight; never body text on light surfaces |
| `--color-border` | Dividers and control outlines |
| `--color-focus` | Visible keyboard focus ring |
| `--color-success`, `--color-danger` | Status feedback, paired with text/icons |

Maintain WCAG AA contrast for normal text and visible focus indicators. Check
each final foreground/background pairing rather than relying on hue names.

### Spacing, sizing, and shape

Use the 4px-based `--space-*` scale for layout, with `--content-width` for prose
and `--page-gutter` for responsive page edges. Component sizes use
`--size-tap-target` (44px minimum button/link target height), `--size-tap-target-lg`
(48px primary/secondary action buttons), `--size-brand-icon` (40px brand emblem),
and `--size-header` (76px minimum header height). Cards, popovers, and dialogs
use the shared `--radius-*` and `--shadow-card`, `--shadow-popover`, and
`--shadow-dialog` tokens. Avoid one-off spacing, color, or sizing values unless
a component has a documented reason.

### Type

Use the system sans-serif stack for fast, predictable rendering and no font
vendor request. Body copy uses a 1.65 line height; legal headings use a compact
scale with generous section spacing. Keep legal paragraphs at a comfortable
measure and do not justify text.

## Base components

- **Page shell:** centered content, responsive page gutters, and a full-height
  flex layout so the footer remains at the bottom on short pages.
- **Navigation:** `<nav aria-label="Primary">` wrapping a single brand link (icon
  plus “SaBai”) on the left; clear focus ring and accessible name.
- **Footer:** legal links, cookie settings action, and a year-bearing copyright
  line on every route.
- **Button:** solid brand primary, quiet secondary, and text-link variants;
  minimum 44px target height; native disabled state.
- **Card:** surface background, subtle border, shared radius, and no color-only
  interaction cue.
- **Legal article:** visible title and effective date, section headings, lists,
  inline links, and a narrow readable measure.
- **Cookie dialog:** native dialog semantics, labelled controls, keyboard escape,
  explicit save and close actions, and a persistent always-on necessary category.

## Accessibility and responsive behavior

Support keyboard-only navigation, semantic landmarks, reduced-motion settings,
visible focus, and reflow at narrow widths. Dialog state and form status should
be announced by assistive technology. Do not introduce animation that is needed
to understand the interface.

## Change rule

Update this guide and `tokens.css` together. The stylesheet is the sole source
for design token values; component styles consume variables rather than
copying their literal values.
