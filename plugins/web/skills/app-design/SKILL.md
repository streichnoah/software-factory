---
name: app-design
description: The shared visual design of all factory web apps, in the style of Apple's iOS and macOS apps with Liquid Glass. Use whenever you build, change or review any user interface in a web app (pages, layouts, navigation, lists, forms, buttons, dialogs, colors, typography, dark mode, motion), even for a small UI change, and when an issue mentions design, look, style, layout or UX.
---

# App design

Every factory web app looks and feels like one family: the calm, content-first style of Apple's own iOS
and macOS apps (Reminders, Notes, Settings, the GitHub iPhone app), with floating Liquid Glass navigation.
Only the tint color differs per app. These rules are the owner's decisions; they win over generic design
advice, over other skills' style choices and over your own taste. `web-design-guidelines` still applies for
accessibility and interaction details.

Not this: apple.com marketing pages (giant headlines, alternating dark sections, scroll-driven product
shows), Material Design (ripples, outlined rectangles, FABs), dashboards made of identical cards.

## Before you build

1. Read the app's tint in `CLAUDE.md` (line `Design tint: <name>`). If there is none, pick one from the
   palette in `references/tokens.css` that fits the subject, add the line to `CLAUDE.md` and mention it in
   the pull request. Never use more than one tint per app.
2. Make sure `app/globals.css` contains the tokens from `references/tokens.css` (copy them once; keep the
   values) and that no other font is loaded (remove `next/font` Geist from `create-next-app`).
3. Build components from `references/components.md`. Reuse what the project already has before adding new.

## The look in one paragraph

Content owns the screen edge to edge on a grouped background (`--bg`): light gray in light mode, black in
dark mode. Content sits in white or dark-gray inset groups with 20 px corners. Navigation floats above the
content on clear Liquid Glass with a soft fade where content passes under it. Typography, not boxes,
carries the hierarchy: a large bold title per screen, regular 17 px body text. Color means "you can tap
this": only interactive things are tinted, and at most one button per screen has a tinted background.

## Fixed decisions

| Topic | Decision |
|---|---|
| Navigation, phone (< 768 px) | Floating glass **tab bar** at the bottom, capsule shaped, 2 to 5 tabs with icon and label. Search is a regular tab, not a separate circle. The active tab is tinted on a subtle fill. |
| Navigation, tablet and desktop (≥ 768 px) | The same destinations become a floating glass **sidebar** on the left (about 240 px, 12 px from the edges). Screen actions sit in a small floating glass toolbar at the top right. One navigation component, two layouts. |
| Tint | One per app from Apple's system colors (`references/tokens.css`). Light and dark values differ. Yellow and mint are too light for text on white; use them only as fills with dark text. |
| Appearance | Follows the system (`prefers-color-scheme`). Every color is a token with a light and a dark value. No theme toggle unless an issue asks for one. |
| Font | System stack: SF Pro on Apple devices, the platform font elsewhere. Never embed or download SF fonts, never load a web font. |
| Glass | Clear, not frosted: `--glass-blur: 1px`, `--glass-opacity: .45`, edge highlight 10 %, shadow 6 %. Because the glass barely blurs, a **scroll edge fade is mandatory** under every floating bar (see components). |
| Lists | Inset grouped, 20 px radius, rows at least 48 px high, 0.5 px separators that start after the leading icon. |
| Buttons | Capsules. One filled tinted button per screen at most; others are gray-filled or plain tinted text. Pressed state dims and scales slightly, never a ripple. |
| Targets | Every tappable thing at least 44 × 44 px. |

## Type scale

System font stack only. Sizes in px, line height in parentheses:

- Large title 34 (41) bold, one per screen, `letter-spacing: -0.02em`
- Title 2 22 (28) bold, section titles above groups
- Headline 17 (22) semibold
- Body 17 (22) regular, list rows and text
- Subheadline 15 (20), secondary row text
- Footnote 13 (18), captions, counts, timestamps (secondary label color)

On desktop the same scale applies; the sidebar uses 15 px. Use `font-variant-numeric: tabular-nums` for
counts, times and amounts. No all-caps labels, no letter-spaced eyebrows.

## Color rules

- Text uses `--label` (primary), `--label-2` (secondary), `--label-3` (placeholder, disabled). No other grays.
- Backgrounds: `--bg` for the page, `--cell` for groups and cards, `--fill` for subtle selected or pressed states.
- Tint marks interactivity: links, toggles, checkboxes, the active tab, icons in the sidebar, the one prominent
  button. Never tint headings, static icons or decoration.
- Semantic colors (`--red` for destructive and overdue, `--green` for success, `--orange` for warnings) are
  separate from the tint and used only with that meaning.
- Colored icon badges (white glyph on a colored circle or rounded square) are fine for categories, like
  Reminders lists or Settings rows. They are the only multicolor element.

## Motion

Motion answers the user: a sheet slides up, a row expands, a checkbox fills. Use 0.25 to 0.35 s with
`--ease` (or a spring) and dismiss in the direction something came from. No entrance animations on page
load, no hover lifts, no parallax. Honor `prefers-reduced-motion` (cut to a fade or nothing) and
`prefers-reduced-transparency` (glass becomes solid `--cell`).

## Copy

Short, plain, from the user's side. Buttons say what happens ("Add Reminder", "Delete"). Empty states say
what will appear and how to add the first item. Errors say what went wrong and how to fix it. The UI
language follows the app's language in `CLAUDE.md`.

## Avoid (the usual tells of generated UI)

- Content chopped into identical cards with the same shadow, gradients as decoration, a hero section in an app
- One border radius on everything; nested rounded boxes inside rounded boxes
- Tinted static text, colored headings, more than one filled button on a screen
- Opaque full-width bars glued to the top or bottom edge; a hairline under a floating bar
- Emoji as icons, mixed icon sets, icons with different stroke widths
- Placeholder copy, lorem ipsum, "Welcome to <app>!" headers

## Done check

Before finishing a UI change, look at it at 390 px and 1280 px wide, in light and dark mode (screenshots if
the environment allows) and confirm:

1. The tab bar floats on the phone, the sidebar on desktop, and content visibly scrolls under both, with the
   fade making the bar's labels readable over text.
2. Only interactive elements are tinted; at most one filled button per screen.
3. Lists are inset grouped with 20 px corners and rows of at least 48 px; targets are at least 44 px.
4. Every color comes from a token and reads well in both modes.
5. Keyboard focus is visible, reduced motion and reduced transparency are honored.
6. Could one more element be removed? If yes, remove it.
