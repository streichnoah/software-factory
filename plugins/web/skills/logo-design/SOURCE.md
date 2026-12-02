# Source

Copied from [kaankiziltug/logo-design-skill](https://github.com/kaankiziltug/logo-design-skill/tree/e9eaddc07895575253d6663320354a708f53e955/skills/logo-design)
at commit `e9eaddc07895575253d6663320354a708f53e955`. License: MIT (`LICENSE`, from the repository root).

Changes in this copy:

- Left out `assets/library/svg/` (1,432 logos) and `assets/library/gallery.html`, which embeds them. They
  are trademarks of their owners and not covered by the MIT license (upstream `TRADEMARKS.md`). The
  catalog metadata (`catalog.json`, `classifications.json`, `stats.json`) contains no logo artwork and is kept.
- Added the "Factory note" at the top of `SKILL.md` that explains the missing library.

Checked on 2026-12-02: the scripts are dependency-free Python 3 without network access; `render_png.py`
only starts local renderers (`rsvg-convert`, Inkscape or Chrome). `svg_audit.py`, `search_library.py
--summary`, `preview_sheet.py` and `export_variants.py` work without the library.

To update: copy the new upstream version the same way (without the library), re-add the note, review the
diff of the scripts, then update the commit here.
