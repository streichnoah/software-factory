# Components

Recipes for Next.js (App Router) with Tailwind CSS 4 and the tokens from `tokens.css`. Adapt names and
structure to the project; keep the measurements and behavior.

## Viewport (app/layout.tsx)

Content runs under the floating bars and into the safe areas, so the page needs `viewport-fit=cover`, and
the browser chrome takes the page background:

```tsx
import type { Viewport } from "next";

export const viewport: Viewport = {
  viewportFit: "cover",
  themeColor: [
    { media: "(prefers-color-scheme: light)", color: "#f2f2f7" },
    { media: "(prefers-color-scheme: dark)", color: "#000000" },
  ],
};
```

## Glass

The utility `glass` comes with `tokens.css` (`@utility glass`): clear background, 1 px blur, edge highlight,
soft shadow, solid under `prefers-reduced-transparency`.

Glass is only for floating controls (tab bar, sidebar, toolbar, a floating action). Never build content
cards, list groups or sheets from glass.

## Scroll edge fade (mandatory with the clear glass)

The glass barely blurs, so text scrolling under a bar would collide with the bar's labels. A fixed fade
between content and bar hides it. Place it directly below the bar in the stacking order:

```tsx
{/* bottom, phone only */}
<div aria-hidden className="pointer-events-none fixed inset-x-0 bottom-0 z-10 h-28 md:hidden
  bg-linear-to-b from-transparent to-bg/85" />
{/* top: only as tall as the status bar area, so it never washes out the large title at rest */}
<div aria-hidden className="pointer-events-none fixed inset-x-0 top-0 z-10
  h-[calc(env(safe-area-inset-top)+12px)] bg-linear-to-t from-transparent to-bg/90" />
```

## Navigation: tab bar on phones, sidebar from 768 px

One component, one list of destinations, two layouts. 2 to 5 destinations; search is one of them.

```tsx
"use client";
import Link from "next/link";
import { usePathname } from "next/navigation";
import type { ReactNode } from "react";

// icon is an element (<House />), not a component: a server component cannot pass functions
// to this client component.
type Destination = { href: string; label: string; icon: ReactNode };

export function AppNav({ destinations }: { destinations: Destination[] }) {
  const pathname = usePathname();
  const isActive = (href: string) => (href === "/" ? pathname === "/" : pathname.startsWith(href));

  return (
    <nav aria-label="Main" className="glass fixed z-20 rounded-full
      inset-x-4 bottom-[max(16px,env(safe-area-inset-bottom))] flex justify-around p-1.5
      md:inset-x-auto md:left-3 md:top-3 md:bottom-3 md:w-60 md:flex-col md:justify-start md:gap-0.5
      md:rounded-group md:p-3">
      {destinations.map(({ href, label, icon }) => {
        const active = isActive(href);
        return (
          <Link key={href} href={href} aria-current={active ? "page" : undefined}
            className={`flex min-h-11 flex-1 flex-col items-center justify-center gap-0.5 rounded-full
              text-[10px] font-semibold md:flex-none md:flex-row md:justify-start md:gap-2.5
              md:rounded-[10px] md:px-2.5 md:py-1.5 md:text-[15px] md:font-normal
              focus-visible:outline-2 focus-visible:outline-tint
              ${active ? "bg-fill text-tint md:font-semibold" : "text-label"}`}>
            <span aria-hidden className="size-6 md:size-[18px] md:text-tint [&>svg]:size-full">{icon}</span>
            <span>{label}</span>
          </Link>
        );
      })}
    </nav>
  );
}
```

Usage from a server layout: `<AppNav destinations={[{ href: "/", label: "Today", icon: <Sun /> }, …]} />`.

The page content then needs room for the bar: `pb-32 md:pb-10 md:pl-[264px]`, plus
`pt-[max(16px,env(safe-area-inset-top))]`. Content still scrolls under the bar; the padding only makes the
last row reachable.

Icons: one set for the whole app, outline style, stroke width 1.8 to 2 (lucide-react fits). In the tab bar
the active icon takes the tint; in the sidebar all icons are tinted and the active row gets the fill.

## Toolbar (screen actions)

Top right, floating, capsule, icon buttons 36 px inside a 44 px hit area:

```tsx
<div className="glass fixed right-[max(16px,env(safe-area-inset-right))] top-[max(12px,env(safe-area-inset-top))]
  z-20 flex gap-1 rounded-full p-1">
  <button aria-label="Search" className="grid size-11 place-items-center rounded-full text-label
    focus-visible:outline-2 focus-visible:outline-tint">…</button>
</div>
```

## Large title and sections

```tsx
<h1 className="mx-1 mb-3.5 mt-2 text-[34px] font-bold leading-[41px] tracking-[-0.02em]">Reminders</h1>
<h2 className="mx-1 mb-2 mt-1.5 text-[22px] font-bold leading-7">Today</h2>
```

## Inset grouped list

```tsx
<ul className="mb-6 overflow-hidden rounded-group bg-cell">
  <li className="relative flex min-h-12 items-center gap-3 px-4
    [&+&]:before:absolute [&+&]:before:inset-x-0 [&+&]:before:left-[52px] [&+&]:before:top-0
    [&+&]:before:border-t-[0.5px] [&+&]:before:border-separator">
    <span className="grid size-[30px] place-items-center rounded-full bg-orange text-white">{/* icon */}</span>
    <span className="min-w-0 flex-1 py-2.5">
      <span className="block truncate">Fix the bike</span>
      <span className="block text-[13px] leading-[18px] text-label-2">Home</span>
    </span>
    <span className="text-[15px] tabular-nums text-label-2">09:00</span>
  </li>
</ul>
```

Rows that navigate end with a chevron in `--label-3`. Pressed rows get `active:bg-fill`. Separators start
after the leading icon (or 16 px in when there is none).

## Buttons

```tsx
// prominent, at most one per screen
<button className="min-h-11 whitespace-nowrap rounded-full bg-tint px-6 text-[17px] font-semibold text-on-tint
  transition duration-200 ease-apple active:scale-[.97] active:opacity-80
  focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-tint">Add Reminder</button>
// secondary
<button className="min-h-11 whitespace-nowrap rounded-full bg-fill px-5 font-semibold text-tint …">Edit</button>
// plain and destructive
<button className="min-h-11 px-2 text-tint …">Show All</button>
<button className="min-h-11 px-2 text-red …">Delete</button>
```

Capsule labels never wrap (`whitespace-nowrap`); if buttons do not fit side by side on a phone, stack them
full width or move secondary actions into the toolbar.

Destructive actions that cannot be undone get a confirmation sheet with Cancel; everything else gets undo.

## Checkbox (round, like Reminders)

22 px circle, 1.5 px `--label-3` border; checked: filled with the tint and a white check. The whole row is
the hit target. Completed items turn `--label-2`.

## Text fields

On `--cell`, inside a group: 48 px rows, no own border, placeholder in `--label-3`. Standalone (search): a
capsule filled with `--fill`, magnifier icon in `--label-2`, 36 px high.

## Sheets and dialogs

Bottom sheet on phones, centered dialog (max 480 px) from 768 px. Background `--cell`, top corners 20 px on
phones, a 36 × 5 px grabber in `--separator`, scrim `rgb(0 0 0 / .4)`. Slides up in 0.35 s with `--ease`,
leaves the same way. Header: Cancel leading, the confirming action trailing in semibold tint. Use the
native `<dialog>` element for focus handling and Escape.

## Empty and loading states

Empty: centered in the content area, a 48 px outline icon in `--label-3`, one headline (17 px semibold), one
sentence in `--label-2`, and the action that fills the screen. Loading: keep the layout and show list rows as
`--fill` placeholders; a spinner only for actions that take longer than a second.
