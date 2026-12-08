"""Make ribbons.png match the catalog: one 16px cell per ribbons.lua entry, in order.

Existing cells are kept byte for byte; every catalog id past the sheet's end is drawn by
draw_icons.py (the sheet the developer approved 2026-12-08: "use them for now"). Refuses an id
draw_icons does not know. Run from anywhere: python append_icons.py <repo>
"""
import os, subprocess, sys
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import draw_icons  # noqa: E402

repo = sys.argv[1]
ids = subprocess.check_output(["luajit", "-e",
    'for _, r in ipairs(dofile("ribbons.lua")) do print(r.id) end'], cwd=repo, text=True).split()
path = os.path.join(repo, "ribbons.png")
sheet = Image.open(path).convert("RGBA")
have = sheet.size[0] // 16
by_id = {e[0]: e for e in draw_icons.ENTRIES}
if len(ids) < have:
    raise SystemExit(f"catalog has {len(ids)} ids but the sheet has {have} cells")
out = Image.new("RGBA", (16 * len(ids), 16), (0, 0, 0, 0))
out.paste(sheet, (0, 0))
for i in range(have, len(ids)):
    rid = ids[i]
    e = by_id.get(rid)
    if not e:
        raise SystemExit(f"no drawing for {rid}")
    out.paste(draw_icons.draw(e[2], e[3]), (16 * i, 0))
out.save(path)
print(f"{have} kept, {len(ids) - have} appended:", ids[have:])
