# Source

Written for the software factory on 2026-12-02 from the owner's decisions (Apple app style, floating glass
tab bar on phones and sidebar on larger screens, one tint per app, system appearance, system font, clear
glass with blur 1 px / opacity 0.45 / edge 0.1 / shadow 0.06, 20 px list radius, 48 px rows). The values were
chosen in the Design Lab: https://claude.ai/artifact/M8tbtTJZ7aQ2zGFET2MVU8

Based on:

- [SudewaJay/apple-design-skill](https://github.com/SudewaJay/apple-design-skill/tree/57bfab7daf8766a9a45cfc405790e749c71eda30)
  (MIT, see `LICENSE-apple-design-skill`): system color values, glass recipe, tab bar, grouped list and
  button patterns, type scale.
- [anthropics/skills `frontend-design`](https://github.com/anthropics/skills/tree/main/skills/frontend-design)
  (Apache-2.0): the ideas behind "Avoid" and the self-critique, rewritten; no text copied.

Tested in a Next.js 16 / Tailwind CSS 4 build of factory-test-2: tokens compile, `glass`, `rounded-group`
and the color utilities work, screenshots at 390 and 1280 px in light and dark mode.
