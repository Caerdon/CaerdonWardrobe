"""Lays the addon's own icon sets out to look at.

    python tools/icons/preview.py            docs/icon-themes.html and its pictures
    python tools/icons/preview.py sheet.png  one picture of everything as well, for a quick look
    python tools/icons/preview.py sheet.png pixel,neon prof
                                             the same of some themes only, and of the icons
                                             whose names begin so, or "0:20" for a part of
                                             the list, or "pairs" for the pairs alone (the
                                             page is left as it is)

Reads the files tools/icons/make.lua wrote (art/<theme>/*.tga). The page shows every icon of
every theme at the sizes the game draws it at, on a dark slot and on a light one, and the
pairs that are drawn together: an icon with a small mark on its corner.

Needs nothing but Python: a PNG is written by hand.
"""

import os
import struct
import sys
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ART = os.path.join(ROOT, "art")
DOCS = os.path.join(ROOT, "docs")
THEMES = [("emblem", "Emblem"), ("sticker", "Sticker"), ("rune", "Rune"), ("neon", "Neon"),
          ("ink", "Ink"), ("minted", "Minted"), ("jelly", "Jelly"), ("contrast", "High Contrast")]

# name, what it says
ICONS = [
    ("own", "A look, recipe, pet, mount or toy this toon can learn"),
    ("ownPlus", "The same, where the look is known from another item"),
    ("other", "For the collection, or another toon: this toon cannot use it"),
    ("otherPlus", "The same, where the look is known from another item"),
    ("otherSpec", "A look this toon needs, on a piece its loot spec does not get"),
    ("otherSpecPlus", "The same, where the look is known from another item"),
    ("otherNoLoot", "Something to learn whose remaining sources need another class, race or faction"),
    ("otherPlusNoLoot", "The same, where the look is known from another item"),
    ("lowSkill", "Not yet: learnable once a level or a skill is reached; an upgrade to come"),
    ("lowSkillPlus", "The same, where the look is known from another item"),
    ("transformCatalyst", "A piece to keep: the Catalyst gives it a look that is not known"),
    ("transformUpgrade", "A piece to keep: its upgrade track gives it a look that is not known"),
    ("housing", "A housing item the player owns"),
    ("oldexpansion", "From an older expansion"),
    ("upgrade", "Better gear than what is worn"),
    ("upgradePawn", "Better gear by Pawn's scale"),
    ("upgradeOtherSpec", "Better gear for another spec"),
    ("equal", "As good as what is worn"),
    ("gearSet", "A gear set's piece"),
    ("train", "A weapon to train a weapon skill with"),
    ("quest", "A quest's item"),
    ("send", "To mail to another toon"),
    ("sellable", "Nothing left to do with it: sell it"),
    ("auction", "The auction house pays more than a vendor"),
    ("openable", "Can be opened"),
    ("locked", "Locked"),
    ("readable", "Can be read"),
    ("refundable", "Can still be handed back"),
    ("canCombine", "A pile that can be combined"),
    ("firstCraft", "Small mark: a recipe whose first craft gives a bonus"),
    ("readyToCombine", "A pile that is ready to be combined (turns)"),
    ("waiting", "Still asking the game (turns)"),
    ("rule", "Tooltip: the player's own rule for the item"),
    ("has", "Tooltip: a toon that has a copy"),
    ("unknown", "Tooltip: a toon nothing is recorded of"),
    ("profAlchemy", "An ingredient kept for a recipe of Alchemy"),
    ("profBlacksmithing", "... of Blacksmithing"),
    ("profEnchanting", "... of Enchanting"),
    ("profEngineering", "... of Engineering"),
    ("profHerbalism", "... of Herbalism"),
    ("profInscription", "... of Inscription"),
    ("profJewelcrafting", "... of Jewelcrafting"),
    ("profLeatherworking", "... of Leatherworking"),
    ("profMining", "... of Mining"),
    ("profSkinning", "... of Skinning"),
    ("profTailoring", "... of Tailoring"),
    ("profCooking", "... of Cooking"),
    ("profFishing", "... of Fishing"),
    ("profFirstAid", "... of First Aid"),
    ("profArchaeology", "... of Archaeology"),
]

# The icon, the small mark on its corner, what the pair says.
# An icon and the mark on it, what it says. Where the themes have one picture for the two
# (pair-<icon>-<mark>.tga) that is what is shown; the last two have none, and keep the small
# mark on the icon's corner.
PAIRS = [
    ("own", "upgrade", "A look to learn on a piece that is better gear"),
    ("own", "upgradePawn", "The same, where Pawn calls it better"),
    ("own", "upgradeOtherSpec", "The same, where it is better for another spec"),
    ("own", "lowSkill", "A look to learn on a piece that is an upgrade to come"),
    ("ownPlus", "upgrade", "A known look on a piece that is better gear"),
    ("other", "upgrade", "A look for the collection on a piece that is better gear"),
    ("otherNoLoot", "upgradePawn", "A look no source of which this toon can loot, on a piece Pawn calls better"),
    ("own", "quest", "An item that starts a quest"),
    ("own", "firstCraft", "A recipe whose first craft gives a bonus"),
    ("gearSet", "upgrade", "A gear set's piece that is better gear"),
    ("gearSet", "upgradePawn", "The same, where Pawn calls it better"),
    ("quest", "readable", "A quest's item that can be read"),
    ("quest", "sellable", "A quest's item that only a repeatable quest still takes"),
    ("quest", "auction", "The same, where the auction house pays more"),
    ("transformUpgrade", "transformCatalyst", "A look by the upgrade track and then the Catalyst"),
    ("lowSkill", "quest", "An item that starts a quest the toon is too low for"),
    ("lowSkill", "upgrade", "Something to learn at a later level on a piece that is better gear"),
]


def pair_name(name, mark):
    """The name of the one picture of an icon and its mark, or None where the themes have none."""
    pair = "pair-%s-%s" % (name, mark)
    return pair if os.path.exists(os.path.join(ART, THEMES[0][0], pair + ".tga")) else None


def read_tga(path):
    with open(path, "rb") as handle:
        data = handle.read()
    width, height = struct.unpack_from("<HH", data, 12)
    rows = []
    offset = 18
    for _ in range(height):
        row = []
        for _ in range(width):
            b, g, r, a = data[offset:offset + 4]
            row.append((r, g, b, a))
            offset += 4
        rows.append(row)
    rows.reverse()
    return rows


def write_png(path, rows):
    height, width = len(rows), len(rows[0])
    raw = bytearray()
    for row in rows:
        raw.append(0)
        for pixel in row:
            raw.extend(pixel)

    def chunk(kind, body):
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body) & 0xFFFFFFFF)

    with open(path, "wb") as handle:
        handle.write(b"\x89PNG\r\n\x1a\n")
        handle.write(chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)))
        handle.write(chunk(b"IDAT", zlib.compress(bytes(raw), 9)))
        handle.write(chunk(b"IEND", b""))


def sample(rows, size):
    """The picture at another size, as the client draws it: the mean of the two by two
    pixels around each point (it has no smaller copies of an addon's picture to take)."""
    src = len(rows)
    out = []
    for y in range(size):
        row = []
        for x in range(size):
            fx, fy = (x + 0.5) * src / size - 0.5, (y + 0.5) * src / size - 0.5
            x0, y0 = int(fx // 1), int(fy // 1)
            tx, ty = fx - x0, fy - y0
            acc = [0.0, 0.0, 0.0, 0.0]
            for oy, wy in ((0, 1 - ty), (1, ty)):
                for ox, wx in ((0, 1 - tx), (1, tx)):
                    px = rows[min(max(y0 + oy, 0), src - 1)][min(max(x0 + ox, 0), src - 1)]
                    weight = wx * wy
                    alpha = px[3] / 255.0 * weight
                    acc[0] += px[0] * alpha
                    acc[1] += px[1] * alpha
                    acc[2] += px[2] * alpha
                    acc[3] += alpha
            if acc[3] > 0:
                row.append((acc[0] / acc[3], acc[1] / acc[3], acc[2] / acc[3], acc[3] * 255))
            else:
                row.append((0, 0, 0, 0))
        out.append(row)
    return out


def blit(canvas, picture, left, top):
    for y, row in enumerate(picture):
        for x, (r, g, b, a) in enumerate(row):
            if a <= 0:
                continue
            cy, cx = top + y, left + x
            if 0 <= cy < len(canvas) and 0 <= cx < len(canvas[0]):
                base = canvas[cy][cx]
                alpha = a / 255.0
                canvas[cy][cx] = tuple(int(round(c * alpha + bc * (1 - alpha))) for c, bc in zip((r, g, b), base[:3])) + (255,)


def slot(canvas, left, top, size, light):
    """An item's slot to stand on: a square with some shading, dark or light."""
    for y in range(size):
        for x in range(size):
            shade = (x * 3 + y * 5) % 17 - 8 + (y * 30 // size)
            if light:
                color = (196 + shade, 176 + shade, 138 + shade)
            else:
                color = (44 + shade, 48 + shade, 62 + shade)
            edge = x in (0, size - 1) or y in (0, size - 1)
            if edge:
                color = (20, 20, 24)
            canvas[top + y][left + x] = color + (255,)


def sheet(path, themes=None, prefix=None):
    """Every icon of every theme: on a dark slot at the size of a bag's (the icon in its
    corner), on a light one, and large."""
    cell_w, cell_h = 250, 76
    chosen = [entry for entry in THEMES if not themes or entry[0] in themes]
    if prefix and ":" in prefix:
        # A part of the list, by position: "0:20".
        first, last = prefix.split(":")
        icons = ICONS[int(first):int(last)]
    else:
        icons = [entry for entry in ICONS if not prefix or entry[0].startswith(prefix)]
    pairs = [] if prefix else PAIRS
    if prefix == "pairs":
        icons, pairs = [], PAIRS
    width = cell_w * len(chosen) + 8
    height = cell_h * (len(icons) + len(pairs)) + 8
    canvas = [[(24, 26, 32, 255)] * width for _ in range(height)]
    for column, (theme, _) in enumerate(chosen):
        row_index = 0
        for name, _ in icons:
            big = read_tga(os.path.join(ART, theme, name + ".tga"))
            small = read_tga(os.path.join(ART, theme, name + "-s.tga"))
            left, top = 6 + column * cell_w, 6 + row_index * cell_h
            blit(canvas, big, left, top)
            for index, light in enumerate((False, True)):
                slot(canvas, left + 72 + index * 44, top + 2, 40, light)
                blit(canvas, sample(big, 22), left + 73 + index * 44, top + 3)
                slot(canvas, left + 72 + index * 44, top + 44, 28, light)
                blit(canvas, sample(big, 16), left + 73 + index * 44, top + 45)
            blit(canvas, small, left + 164, top + 2)
            blit(canvas, sample(small, 14), left + 200, top + 4)
            blit(canvas, sample(small, 11), left + 220, top + 4)
            row_index += 1
        for name, mark, _ in pairs:
            one = pair_name(name, mark)
            big = read_tga(os.path.join(ART, theme, (one or name) + ".tga"))
            small = read_tga(os.path.join(ART, theme, mark + "-s.tga"))
            left, top = 6 + column * cell_w, 6 + row_index * cell_h
            blit(canvas, big, left, top)
            if not one:
                blit(canvas, sample(small, 40), left + 40, top + 32)
            for index, light in enumerate((False, True)):
                slot(canvas, left + 90 + index * 50, top + 2, 46, light)
                blit(canvas, sample(big, 22), left + 91 + index * 50, top + 3)
                if not one:
                    blit(canvas, sample(small, 14), left + 91 + 22 - 6 + index * 50, top + 3 + 22 - 6)
            row_index += 1
    write_png(path, canvas)


def page():
    out = os.path.join(DOCS, "icon-themes")
    os.makedirs(out, exist_ok=True)
    names = [name for name, _ in ICONS]
    # The pairs that are one picture come after the icons, large only.
    names += [pair for pair in (pair_name(name, mark) for name, mark, _ in PAIRS) if pair]
    for theme, _ in THEMES:
        # One picture a theme: every icon large in the first row, small in the second.
        strip = [[(0, 0, 0, 0)] * (64 * len(names)) for _ in range(96)]
        for index, name in enumerate(names):
            for y, row in enumerate(read_tga(os.path.join(ART, theme, name + ".tga"))):
                strip[y][index * 64:index * 64 + 64] = row
            if not name.startswith("pair-"):
                for y, row in enumerate(read_tga(os.path.join(ART, theme, name + "-s.tga"))):
                    strip[64 + y][index * 64:index * 64 + 32] = row
        write_png(os.path.join(out, theme + ".png"), strip)

    def icon(theme, name, size, small=False):
        index = names.index(name)
        source = 32 if small else 64
        ratio = size / source
        return ('<i class="ic" style="width:%dpx;height:%dpx;background-image:url(icon-themes/%s.png);'
                'background-size:%.2fpx %.2fpx;background-position:-%.2fpx -%.2fpx"></i>') % (
            size, size, theme, 64 * len(names) * ratio, 96 * ratio, index * 64 * ratio, (64 if small else 0) * ratio)

    def slot_html(theme, name, mark=None, light=False, slot_size=37, icon_size=20):
        one = mark and pair_name(name, mark)
        inner = icon(theme, one or name, icon_size)
        if mark and not one:
            badge = int(round(icon_size * 0.65))
            inner += '<span class="mk" style="left:%dpx;top:%dpx">%s</span>' % (
                icon_size - badge * 0.6, icon_size - badge * 0.6, icon(theme, mark, badge, True))
        return '<span class="slot%s" style="width:%dpx;height:%dpx">%s</span>' % (
            " light" if light else "", slot_size, slot_size, inner)

    rows = []
    for name, meaning in ICONS:
        cells = []
        for theme, _ in THEMES:
            cells.append("<td>%s %s %s %s %s</td>" % (
                icon(theme, name, 64), slot_html(theme, name), slot_html(theme, name, light=True),
                icon(theme, name, 32, True), icon(theme, name, 14, True)))
        rows.append("<tr><th><b>%s</b><br>%s</th>%s</tr>" % (name, meaning, "".join(cells)))
    pairs = []
    for name, mark, meaning in PAIRS:
        cells = []
        for theme, _ in THEMES:
            cells.append("<td>%s %s %s</td>" % (
                slot_html(theme, name, mark, slot_size=74, icon_size=48), slot_html(theme, name, mark),
                slot_html(theme, name, mark, light=True)))
        pairs.append("<tr><th><b>%s + %s</b><br>%s</th>%s</tr>" % (name, mark, meaning, "".join(cells)))
    head = "".join("<th>%s</th>" % title for _, title in THEMES)
    html = """<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><title>Caerdon Wardrobe: icon themes</title>
<style>
body { background: #16181d; color: #d8dbe2; font: 14px/1.4 system-ui, sans-serif; margin: 24px; }
h1 { font-size: 20px; } h2 { font-size: 16px; margin-top: 32px; }
p { max-width: 70em; color: #aab0bc; }
table { border-collapse: collapse; }
th, td { padding: 6px 14px 6px 0; text-align: left; vertical-align: middle; border-bottom: 1px solid #262a33; }
th { font-weight: normal; color: #aab0bc; max-width: 24em; } th b { color: #e8eaf0; }
thead th { color: #e8eaf0; font-weight: 600; }
.ic { display: inline-block; background-repeat: no-repeat; vertical-align: middle; }
.slot { display: inline-block; position: relative; vertical-align: middle; margin: 0 3px;
  background: linear-gradient(135deg, #3a4156, #232733); border: 1px solid #0c0d10; border-radius: 3px; }
.slot.light { background: linear-gradient(135deg, #d9c59a, #a89468); }
.slot > .ic { position: absolute; left: 1px; top: 1px; }
.mk { position: absolute; } .mk .ic { position: static; }
</style></head><body>
<h1>Caerdon Wardrobe: icon themes</h1>
<p>Each row is one icon in each of the addon's own themes. From the left: the icon as it is drawn
(64 px), in the corner of a bag slot on a dark item and on a light one, and its small form (the mark
on another icon's corner, and a row's icon in a tooltip) at 32 px and at 14 px. A browser draws these
a little more smoothly than the game does. Made by tools/icons/make.lua; this page by
tools/icons/preview.py.</p>
<table><thead><tr><th></th>%s</tr></thead><tbody>%s</tbody></table>
<h2>Two at once</h2>
<p>An item that is two things has the second as a small mark on the first one's corner.</p>
<table><thead><tr><th></th>%s</tr></thead><tbody>%s</tbody></table>
</body></html>
""" % (head, "".join(rows), head, "".join(pairs))
    with open(os.path.join(DOCS, "icon-themes.html"), "w", encoding="utf-8", newline="\n") as handle:
        handle.write(html)


if __name__ == "__main__":
    if len(sys.argv) > 2:
        sheet(sys.argv[1], sys.argv[2].split(",") if sys.argv[2] != "all" else None, sys.argv[3] if len(sys.argv) > 3 else None)
    else:
        if len(sys.argv) > 1:
            sheet(sys.argv[1])
        page()
