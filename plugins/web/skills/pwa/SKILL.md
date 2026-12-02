---
name: pwa
description: Make a Next.js app installable and usable offline as a Progressive Web App (web app manifest, app icons, service worker, offline page). Use only when an issue asks for a PWA, installability, "add to home screen", offline support or push notifications; do not add PWA features otherwise.
---

# Progressive Web App (Next.js App Router)

PWA features are added only when an issue asks for them. Follow Next.js' own guide
(https://nextjs.org/docs/app/guides/progressive-web-apps) and these rules.

## Manifest

`app/manifest.ts` returning `MetadataRoute.Manifest`: `name`, `short_name` (12 characters at most),
`start_url: "/"`, `display: "standalone"`, `background_color` and `theme_color` from the design tokens
(`--bg` light value `#f2f2f7`), and icons 192 and 512 px PNG plus a `maskable` 512 px variant. No other
manifest file, no plugin package (next-pwa and similar are not needed).

## Icons

If the app has no logo yet, create one with the `logo-design` skill and export the variants with its
`export_variants.py --web-icons`. Also provide `app/icon.svg` (favicon) and `app/apple-icon.png` (180 px).
The icon uses the app's tint (see `app-design`).

## Service worker

A hand-written `public/sw.js`, registered from a small client component after load. Rules:

- Precache only the offline page and static assets with hashed names (`/_next/static/...`).
- Navigations: network first, fall back to the cached offline page.
- **Never cache API responses or anything personal** (`/api/...`, authenticated pages): stale data is worse
  than an offline message. Offline writes need an explicit design in the issue (queue and sync), never
  silent caching.
- Version the cache name and delete old caches in `activate`.
- Serve `sw.js` with `Cache-Control: no-cache, no-store, must-revalidate` (headers in `next.config.ts`) so
  updates arrive.

## Offline page

`app/offline/page.tsx`, static, in the app's design: what is not available and that it will work again
when the connection is back. No retry loops.

## Push notifications

Only if the issue asks for them. VAPID keys come from environment variables (cluster secret), never from
the repository. Ask for permission only after a user action that explains why.

## Check

`pnpm build && pnpm start`, then in Chromium: the manifest is valid and installable (DevTools, Application),
the service worker activates, an API request goes to the network, and with the network off a navigation
shows the offline page.
