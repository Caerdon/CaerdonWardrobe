-- Draws the addon's own icon sets (art/<theme>/*.tga).
--
--     luajit tools/icons/make.lua            every theme, into art/
--     luajit tools/icons/make.lua emblem     one theme
--
-- Nothing here is a picture that was drawn by hand or taken from anywhere: every icon is a
-- shape written down as a distance function (how far a point is from the shape's edge), and
-- a theme is a way of painting such a shape. So an icon is the same shape in every theme and
-- at every size, an outline is the same shape a little larger, and a new icon is a few lines.
--
-- An icon comes in two sizes, as two files:
--   <name>.tga     64 px, the status icon on a button
--   <name>-s.tga   32 px, the small mark that rides on another icon's corner, and a row's icon
--                  in a tooltip. Not the large one made smaller: the same shape drawn bolder,
--                  with a heavier edge and without the detail that is lost at that size.
--
-- The client loads uncompressed 32 bit TGA files whose sides are powers of two. A transparent
-- pixel keeps the colour of its neighbours: the client blends between pixels, and a black
-- transparent one would show as a dark fringe.
--
-- tools/icons/preview.py lays the files out as a page to look at (docs/icon-themes.html).
--
-- The addon's side is CaerdonIconThemes.lua, which names every file made here; the harness
-- checks that each of them is there (scenarios/icon-themes.lua).

local sqrt, abs, min, max, floor = math.sqrt, math.abs, math.min, math.max, math.floor
local cos, sin, rad = math.cos, math.sin, math.rad

------------------------------------------------------------------------------------------
-- Shapes. A shape is a function of a point that says how far the point is from its edge:
-- negative inside. The square an icon is drawn in runs from -1 to 1, y downwards.
------------------------------------------------------------------------------------------

local function circle(cx, cy, r)
    return function(x, y)
        local dx, dy = x - cx, y - cy
        return sqrt(dx * dx + dy * dy) - r
    end
end

-- A box around cx, cy with half sides hw, hh and corners of radius r.
local function box(cx, cy, hw, hh, r)
    r = r or 0
    hw, hh = hw - r, hh - r
    return function(x, y)
        local dx, dy = abs(x - cx) - hw, abs(y - cy) - hh
        local ox, oy = dx > 0 and dx or 0, dy > 0 and dy or 0
        local inside = dx > dy and dx or dy
        return sqrt(ox * ox + oy * oy) + (inside < 0 and inside or 0) - r
    end
end

-- A line from a to b, w to each side, with round ends.
local function seg(ax, ay, bx, by, w)
    local bax, bay = bx - ax, by - ay
    local len2 = bax * bax + bay * bay
    return function(x, y)
        local pax, pay = x - ax, y - ay
        local h = (pax * bax + pay * bay) / len2
        h = h < 0 and 0 or h > 1 and 1 or h
        local dx, dy = pax - bax * h, pay - bay * h
        return sqrt(dx * dx + dy * dy) - w
    end
end

-- A polygon, points as { x1, y1, x2, y2, ... }, grown by r (which rounds its corners).
local function poly(points, r)
    r = r or 0
    local n = #points / 2
    return function(x, y)
        local dx, dy = x - points[1], y - points[2]
        local d = dx * dx + dy * dy
        local sign = 1
        local j = n
        for i = 1, n do
            local vix, viy = points[i * 2 - 1], points[i * 2]
            local vjx, vjy = points[j * 2 - 1], points[j * 2]
            local ex, ey = vjx - vix, vjy - viy
            local wx, wy = x - vix, y - viy
            local h = (wx * ex + wy * ey) / (ex * ex + ey * ey)
            h = h < 0 and 0 or h > 1 and 1 or h
            local bx, by = wx - ex * h, wy - ey * h
            local bd = bx * bx + by * by
            if bd < d then
                d = bd
            end
            local c1, c2, c3 = y >= viy, y < vjy, ex * wy > ey * wx
            if (c1 and c2 and c3) or (not c1 and not c2 and not c3) then
                sign = -sign
            end
            j = i
        end
        return sign * sqrt(d) - r
    end
end

local function union(...)
    local shapes = { ... }
    local n = #shapes
    return function(x, y)
        local d = shapes[1](x, y)
        for i = 2, n do
            local other = shapes[i](x, y)
            if other < d then
                d = other
            end
        end
        return d
    end
end

-- a without b.
local function sub(a, b)
    return function(x, y)
        local da, db = a(x, y), -b(x, y)
        return da > db and da or db
    end
end

local function inter(a, b)
    return function(x, y)
        local da, db = a(x, y), b(x, y)
        return da > db and da or db
    end
end

-- The shape r larger all around (smaller for a negative r).
local function grow(a, r)
    return function(x, y)
        return a(x, y) - r
    end
end

-- The shape's edge as a line, w to each side.
local function ring(a, w)
    return function(x, y)
        return abs(a(x, y)) - w
    end
end

local function move(a, dx, dy)
    return function(x, y)
        return a(x - dx, y - dy)
    end
end

-- Turned by so many degrees around the middle, clockwise as seen.
local function rot(a, degrees)
    local c, s = cos(rad(degrees)), sin(rad(degrees))
    return function(x, y)
        return a(x * c + y * s, -x * s + y * c)
    end
end

local function scale(a, by)
    return function(x, y)
        return a(x / by, y / by) * by
    end
end

-- The shape and its mirror image, for one that is written down as its left half.
local function mirror(a)
    return function(x, y)
        return a(x > 0 and -x or x, y)
    end
end

-- The shape as seen in a mirror.
local function flip(a)
    return function(x, y)
        return a(-x, y)
    end
end

-- Where two circles overlap: a leaf's shape, its tips up and down, hw to each side and hh
-- to each tip.
local function almond(hw, hh)
    local c = (hh * hh - hw * hw) / (2 * hw)
    return inter(circle(-c, 0, c + hw), circle(c, 0, c + hw))
end

-- Points on a circle from one angle to another. 0 is to the right, 90 down, -90 up.
local function arcPoints(cx, cy, r, from, to, steps)
    local points = {}
    for i = 0, steps do
        local angle = rad(from + (to - from) * i / steps)
        points[#points + 1] = cx + r * cos(angle)
        points[#points + 1] = cy + r * sin(angle)
    end
    return points
end

-- A line through points, w to each side.
local function polyline(points, w)
    local parts = {}
    for i = 1, #points / 2 - 1 do
        parts[#parts + 1] = seg(points[i * 2 - 1], points[i * 2], points[i * 2 + 1], points[i * 2 + 2], w)
    end
    return union(unpack(parts))
end

------------------------------------------------------------------------------------------
-- The pictures. Each is drawn to fill the square from -1 to 1 and is made smaller by the
-- theme. `small` is the 32 px file: fewer and heavier lines.
------------------------------------------------------------------------------------------

local Glyphs = {}
-- What a picture is filled with where it has a hole, for a theme that paints the whole of it
-- (the sticker's white): the picture without its holes.
local Solids = {}
-- A second shape that is painted in a colour of its own over the picture.
local Accents = {}

local function starPoints(outer, inner, tips)
    local points = {}
    for i = 0, tips * 2 - 1 do
        local r = i % 2 == 0 and outer or inner
        local angle = rad(-90 + i * 180 / tips)
        points[#points + 1] = r * cos(angle)
        points[#points + 1] = r * sin(angle)
    end
    return points
end

-- A look to learn: a star. Fat, so that it is still one at 14 px.
local STAR = move(poly(starPoints(0.97, 0.5, 5), 0.05), 0, 0.09)
function Glyphs.star()
    return STAR
end

-- A look that is not for this toon: the star's outline.
function Glyphs.starHollow(small)
    return sub(STAR, grow(STAR, small and -0.34 or -0.29))
end
function Solids.starHollow()
    return STAR
end

-- "Not from here": a bar across the star, from corner to corner, in a colour of its own.
local function Bar(small)
    return seg(-0.86, 0.95, 0.86, -0.77, small and 0.15 or 0.125)
end
function Glyphs.starBarred()
    return STAR
end
Accents.starBarred = Bar
Glyphs.starHollowBarred = Glyphs.starHollow
Solids.starHollowBarred = Solids.starHollow
Accents.starHollowBarred = Bar

-- A look already known from another item: the picture a little smaller, on a line. A line
-- as wide as the picture is still there where a mark in a corner is half a pixel.
local function Line(small)
    return box(0, 0.84, 0.74, small and 0.15 or 0.13, 0.1)
end
local function Raise(shape)
    return move(scale(shape, 0.8), 0, -0.2)
end
local function Lined(shape, small)
    return union(Raise(shape), Line(small))
end
-- The bar of a lined picture ends above the line.
local function ShortBar(small)
    return seg(-0.66, 0.5, 0.74, -0.9, small and 0.15 or 0.125)
end
function Glyphs.starLined(small)
    return Lined(STAR, small)
end
function Glyphs.starHollowLined(small)
    return Lined(Glyphs.starHollow(small), small)
end
function Solids.starHollowLined(small)
    return Lined(STAR, small)
end
Glyphs.starBarredLined = Glyphs.starLined
Accents.starBarredLined = ShortBar
Glyphs.starHollowBarredLined = Glyphs.starHollowLined
Solids.starHollowBarredLined = Solids.starHollowLined
Accents.starHollowBarredLined = ShortBar

-- "Not yet": a cog. The addon's one mark for a level or a skill that is still to come.
function Glyphs.cog(small)
    local teeth = {}
    for i = 0, 7 do
        teeth[#teeth + 1] = rot(box(0, -0.76, 0.185, 0.22, 0.05), i * 45)
    end
    return sub(union(circle(0, 0, 0.7), unpack(teeth)), circle(0, 0, small and 0.3 or 0.27))
end
function Solids.cog()
    return circle(0, 0, 0.7)
end

function Glyphs.cogLined(small)
    return Lined(Glyphs.cog(small), small)
end
function Solids.cogLined(small)
    return Lined(Solids.cog(small), small)
end

-- For another toon: a letter.
function Glyphs.envelope(small)
    local body = box(0, 0.02, 0.95, 0.68, 0.1)
    local flap = polyline({ -0.95, -0.62, 0, 0.12, 0.95, -0.62 }, small and 0.085 or 0.065)
    return sub(body, flap)
end

-- A look by the Catalyst: two arrows that turn into each other.
function Glyphs.cycle(small)
    local w = small and 0.15 or 0.13
    local function Arrow(from, to)
        local r = 0.6
        local line = polyline(arcPoints(0, 0, r, from, to, 14), w)
        local angle = rad(to)
        local px, py = r * cos(angle), r * sin(angle)
        local tx, ty = -sin(angle), cos(angle)
        local nx, ny = cos(angle), sin(angle)
        local head = poly({ px + tx * 0.44, py + ty * 0.44, px + nx * 0.34, py + ny * 0.34, px - nx * 0.34, py - ny * 0.34 }, 0.03)
        return union(line, head)
    end
    return union(Arrow(195, 300), Arrow(15, 120))
end
function Solids.cycle()
    return circle(0, 0, 0.6)
end

-- A look by the upgrade track: steps that rise.
function Glyphs.track()
    return union(box(-0.63, 0.57, 0.22, 0.3, 0.07), box(0, 0.27, 0.22, 0.6, 0.07), box(0.63, -0.04, 0.22, 0.91, 0.07))
end

-- A weapon to train with: crossed swords.
function Glyphs.swords(small)
    local w = small and 0.17 or 0.15
    local blade = poly({ -w, -0.62, 0, -1.08, w, -0.62, w, 0.36, -w, 0.36 })
    local sword = union(blade, box(0, 0.44, 0.46, 0.11, 0.05), box(0, 0.72, 0.1, 0.2, 0.03), circle(0, 0.98, 0.16))
    return scale(union(rot(sword, 45), rot(sword, -45)), 1.12)
end

-- Better gear: an arrow up.
function Glyphs.arrow()
    return poly({ 0, -0.93, 0.8, -0.07, 0.34, -0.07, 0.34, 0.88, -0.34, 0.88, -0.34, -0.07, -0.8, -0.07 }, 0.06)
end

-- Pawn's word: two chevrons.
function Glyphs.arrowDouble(small)
    local chevron = polyline({ -0.66, -0.12, 0, -0.74, 0.66, -0.12 }, small and 0.21 or 0.19)
    return union(chevron, move(chevron, 0, 0.84))
end
-- For another spec or gear set: the arrow with the bar of "not as you are now".
Glyphs.arrowBarred = Glyphs.arrow
Accents.arrowBarred = Bar

-- A recipe's first craft: a spark of four points.
function Glyphs.sparkle()
    return poly(starPoints(1.0, 0.3, 4), 0.05)
end

-- As good as what is worn.
function Glyphs.equals()
    return union(box(0, -0.36, 0.74, 0.18, 0.07), box(0, 0.36, 0.74, 0.18, 0.07))
end

-- A gear set's piece: a tunic.
function Glyphs.tunic()
    local body = poly({ -0.3, -0.8, 0.3, -0.8, 0.62, -0.72, 0.98, -0.3, 0.72, -0.03, 0.55, -0.2, 0.55, 0.84, -0.55, 0.84,
        -0.55, -0.2, -0.72, -0.03, -0.98, -0.3, -0.62, -0.72 }, 0.04)
    return sub(body, circle(0, -0.92, 0.32))
end

-- Nothing left to do but sell it: coins.
function Glyphs.coin(small)
    local front = circle(-0.22, 0.22, 0.68)
    local back = sub(circle(0.34, -0.32, 0.58), grow(front, small and 0.14 or 0.11))
    if small then
        return union(back, front)
    end
    return union(back, sub(front, ring(circle(-0.22, 0.22, 0.43), 0.05)))
end

-- The auction house pays more: a gavel.
function Glyphs.gavel(small)
    local head = move(rot(box(0, 0, 0.56, 0.27, 0.09), -45), -0.2, -0.38)
    local handle = seg(-0.02, -0.2, 0.74, 0.56, small and 0.12 or 0.105)
    local block = box(-0.32, 0.8, 0.56, 0.12, 0.06)
    return union(head, handle, block)
end

-- A quest.
function Glyphs.exclaim()
    return union(poly({ -0.24, -0.9, 0.24, -0.9, 0.12, 0.26, -0.12, 0.26 }, 0.06), circle(0, 0.7, 0.23))
end

-- From an older expansion: a clock that runs backwards.
function Glyphs.history(small)
    local w = small and 0.13 or 0.11
    local r = 0.74
    local line = polyline(arcPoints(0, 0, r, -115, 200, 30), w)
    local angle = rad(-115)
    local px, py = r * cos(angle), r * sin(angle)
    local tx, ty = sin(angle), -cos(angle)
    local nx, ny = cos(angle), sin(angle)
    local head = poly({ px + tx * 0.4, py + ty * 0.4, px + nx * 0.32, py + ny * 0.32, px - nx * 0.32, py - ny * 0.32 }, 0.03)
    local hands = union(seg(0, 0, 0, -0.42, w * 0.9), seg(0, 0, 0.3, 0.17, w * 0.9))
    return union(line, head, hands)
end
function Solids.history()
    return circle(0, 0, 0.74)
end

-- Something to open: a present.
function Glyphs.gift(small)
    local lid = box(0, -0.3, 0.9, 0.18, 0.06)
    local base = box(0, 0.4, 0.74, 0.45, 0.07)
    local ribbon = box(0, 0.2, small and 0.12 or 0.1, 0.9, 0)
    local bow = mirror(ring(circle(-0.27, -0.68, 0.19), small and 0.1 or 0.085))
    return union(sub(union(lid, base), ribbon), bow)
end

-- Locked: a padlock.
function Glyphs.lock(small)
    local w = small and 0.13 or 0.115
    local body = box(0, 0.36, 0.68, 0.48, 0.13)
    local points = { -0.4, -0.02 }
    for _, value in ipairs(arcPoints(0, -0.3, 0.4, 180, 360, 12)) do
        points[#points + 1] = value
    end
    points[#points + 1] = 0.4
    points[#points + 1] = -0.02
    local keyhole = union(circle(0, 0.27, 0.15), box(0, 0.47, 0.07, 0.17, 0.02))
    return move(union(sub(body, keyhole), polyline(points, w)), 0, -0.02)
end

-- Something to read: an open book.
function Glyphs.book(small)
    local page = poly({ -0.95, -0.6, -0.08, -0.4, -0.08, 0.8, -0.95, 0.6 }, 0.035)
    if small then
        return mirror(page)
    end
    local lines = union(seg(-0.72, -0.14, -0.32, -0.05, 0.06), seg(-0.72, 0.26, -0.32, 0.35, 0.06))
    return mirror(sub(page, lines))
end

-- Can still be handed back: an hourglass.
function Glyphs.hourglass()
    local glass = poly({ -0.56, -0.7, 0.56, -0.7, 0.1, 0, 0.56, 0.7, -0.56, 0.7, -0.1, 0 }, 0.04)
    return union(glass, box(0, -0.84, 0.72, 0.11, 0.05), box(0, 0.84, 0.72, 0.11, 0.05))
end

-- A pile that can be combined.
local PLUS = union(box(0, 0, 0.86, 0.26, 0.08), box(0, 0, 0.26, 0.86, 0.08))
function Glyphs.plus()
    return PLUS
end

-- A pile that is ready to be combined: the plus in a ring. It turns, so it is the same from
-- every side.
function Glyphs.burst(small)
    return union(ring(circle(0, 0, 0.8), small and 0.13 or 0.11), scale(PLUS, 0.52))
end
function Solids.burst()
    return circle(0, 0, 0.8)
end

-- Still asking the game: three quarters of a circle, which turns.
function Glyphs.spinner()
    return polyline(arcPoints(0, 0, 0.66, -90, 170, 26), 0.2)
end

-- A housing item the player owns.
function Glyphs.house()
    local roof = poly({ 0, -0.88, 0.95, -0.06, -0.95, -0.06 }, 0.05)
    return union(roof, sub(box(0, 0.4, 0.64, 0.46, 0.06), box(0, 0.62, 0.19, 0.3, 0.04)))
end

-- The player's own rule for an item: a pin.
function Glyphs.pin(small)
    local head = union(circle(0, -0.34, 0.58), poly({ -0.47, 0, 0.47, 0, 0, 0.93 }, 0.03))
    return sub(head, circle(0, -0.34, small and 0.24 or 0.22))
end
function Solids.pin()
    return circle(0, -0.34, 0.5)
end

-- A toon that has it; a toon nothing is known of.
function Glyphs.check()
    return polyline({ -0.7, 0.08, -0.24, 0.56, 0.74, -0.52 }, 0.19)
end
function Glyphs.question()
    local points = arcPoints(0, -0.42, 0.42, 190, 400, 16)
    points[#points + 1] = 0
    points[#points + 1] = 0.1
    points[#points + 1] = 0
    points[#points + 1] = 0.26
    return union(polyline(points, 0.17), circle(0, 0.74, 0.2))
end

------------------------------------------------------------------------------------------
-- The professions: an ingredient kept for a recipe has the picture of the profession the
-- recipe is of. A tool or a product of each, none of them a shape another icon has.
------------------------------------------------------------------------------------------

-- Alchemy: a flask, with the liquid's surface and a bubble in its neck.
function Solids.flask()
    return union(circle(0, 0.34, 0.62), box(0, -0.42, 0.2, 0.44, 0), box(0, -0.86, 0.36, 0.1, 0.05))
end
function Glyphs.flask(small)
    local whole = Solids.flask()
    if small then
        return sub(whole, box(0, 0.1, 0.7, 0.06, 0))
    end
    return sub(sub(whole, box(0, 0.1, 0.7, 0.045, 0)), circle(0, -0.4, 0.085))
end

-- Blacksmithing: an anvil.
function Glyphs.anvil()
    return poly({ -0.35, -0.62, 0.92, -0.62, 0.92, -0.3, 0.4, -0.18, 0.26, 0.12, 0.72, 0.5, 0.72, 0.8, -0.72, 0.8,
        -0.72, 0.5, -0.26, 0.12, -0.36, -0.18, -0.98, -0.46 }, 0.04)
end

-- Enchanting: a rod with a spark at its tip.
function Glyphs.wand(small)
    local rod = seg(-0.82, 0.82, 0.05, -0.05, small and 0.14 or 0.12)
    local spark = move(poly(starPoints(0.64, small and 0.24 or 0.2, 4), 0.02), 0.34, -0.34)
    if small then
        return union(rod, spark)
    end
    return union(rod, spark, move(poly(starPoints(0.27, 0.09, 4), 0.01), -0.52, -0.5),
        move(poly(starPoints(0.21, 0.07, 4), 0.01), 0.66, 0.52))
end

-- Engineering: a wrench.
function Glyphs.wrench(small)
    local handle = seg(-0.5, 0.5, 0.3, -0.3, small and 0.2 or 0.18)
    local head = sub(circle(0.42, -0.42, 0.47), move(rot(box(0, 0, 0.42, 0.17, 0), -45), 0.74, -0.74))
    local foot = sub(circle(-0.6, 0.6, 0.33), circle(-0.6, 0.6, small and 0.14 or 0.125))
    return union(handle, head, foot)
end

-- Herbalism: a herb of three leaves.
function Glyphs.herb(small)
    local leaf = almond(0.28, 0.52)
    local stem = seg(0, 0.95, 0, 0.1, small and 0.09 or 0.075)
    return union(stem, move(leaf, 0, -0.42), move(rot(leaf, -55), -0.5, 0.18), move(rot(leaf, 55), 0.5, 0.18))
end

-- Inscription: a quill.
function Glyphs.quill(small)
    local vane = move(almond(0.31, 0.72), 0, -0.26)
    local shaft = seg(0, -0.6, 0, 0.7, small and 0.085 or 0.065)
    local nib = poly({ -0.12, 0.6, 0.12, 0.6, 0, 1.0 }, 0.02)
    local whole = union(vane, shaft, nib)
    if not small then
        whole = sub(whole, union(seg(0, -0.8, 0, 0.36, 0.035), seg(-0.4, -0.02, -0.1, -0.22, 0.04),
            seg(0.4, -0.3, 0.1, -0.5, 0.04)))
    end
    return rot(whole, 38)
end
function Solids.quill()
    return rot(move(almond(0.31, 0.72), 0, -0.26), 38)
end

-- Jewelcrafting: a cut stone.
function Solids.gem()
    return poly({ -0.52, -0.72, 0.52, -0.72, 0.95, -0.2, 0, 0.92, -0.95, -0.2 }, 0.04)
end
function Glyphs.gem(small)
    local w = small and 0.075 or 0.042
    local cuts = seg(-0.99, -0.2, 0.99, -0.2, w)
    if not small then
        cuts = union(cuts, seg(-0.3, -0.2, 0, 0.92, w), seg(0.3, -0.2, 0, 0.92, w), seg(-0.52, -0.72, -0.3, -0.2, w),
            seg(0.52, -0.72, 0.3, -0.2, w))
    end
    return sub(Solids.gem(), cuts)
end

-- Leatherworking: a hide, stretched.
function Glyphs.hide()
    return mirror(poly({ 0.05, -0.86, -0.24, -0.86, -0.34, -0.56, -0.95, -0.74, -0.8, -0.26, -0.5, -0.14, -0.46, 0.3,
        -0.93, 0.6, -0.62, 0.92, -0.3, 0.62, 0.05, 0.74 }, 0.05))
end

-- Mining: a pick.
function Glyphs.pick(small)
    local head = inter(sub(circle(0, 0.5, 1.1), circle(0, 1.62, 1.93)), box(0, -0.3, 0.93, 0.5, 0))
    local handle = seg(0, -0.42, 0, 0.92, small and 0.12 or 0.105)
    return scale(rot(grow(union(head, handle), small and 0.05 or 0.035), 42), 1.1)
end

-- Skinning: a knife.
function Glyphs.knife()
    local blade = poly({ -0.17, 0.16, -0.17, -0.5, -0.05, -0.97, 0.22, -0.64, 0.35, -0.2, 0.3, 0.16 }, 0.03)
    return rot(union(blade, box(0.05, 0.26, 0.38, 0.085, 0.04), box(0.03, 0.66, 0.17, 0.34, 0.1)), 40)
end

-- Tailoring: scissors.
function Solids.scissors()
    local loop = circle(0.5, 0.66, 0.3)
    return union(loop, flip(loop))
end
function Glyphs.scissors(small)
    local w = small and 0.115 or 0.095
    local half = union(poly({ -0.46, -0.96, 0.15, 0.02, -0.11, 0.17 }, 0.035), seg(0, 0.08, 0.4, 0.52, w),
        ring(circle(0.5, 0.66, 0.24), w))
    return union(half, flip(half))
end

-- Cooking: a pot that steams.
function Glyphs.pot(small)
    local w = small and 0.09 or 0.07
    local function Steam(x)
        return polyline({ x, -0.36, x - 0.13, -0.53, x + 0.07, -0.73, x - 0.06, -0.94 }, w)
    end
    return union(box(0, 0.44, 0.7, 0.46, 0.36), box(0, -0.06, 0.9, 0.115, 0.08), Steam(-0.3), Steam(0.34))
end

-- Fishing: a fish.
function Solids.fish()
    return rot(union(move(rot(almond(0.46, 0.8), 90), -0.16, 0), poly({ 0.5, 0, 0.96, -0.52, 0.8, 0, 0.96, 0.52 }, 0.03)), -12)
end
function Glyphs.fish(small)
    return sub(Solids.fish(), rot(circle(-0.56, -0.1, small and 0.105 or 0.09), -12))
end

-- First aid: the case with the cross.
function Solids.kit()
    return union(box(0, 0.2, 0.92, 0.62, 0.16), box(0, -0.5, 0.42, 0.3, 0.14))
end
function Glyphs.kit(small)
    local case = box(0, 0.2, 0.92, 0.62, 0.16)
    local handle = sub(box(0, -0.5, 0.42, 0.3, 0.14), box(0, -0.42, small and 0.2 or 0.23, 0.2, 0.06))
    local cross = move(union(box(0, 0, 0.4, 0.13, 0.03), box(0, 0, 0.13, 0.4, 0.03)), 0, 0.2)
    return sub(union(case, handle), cross)
end

-- Archaeology: a shovel.
function Glyphs.shovel(small)
    local shaft = seg(0, -0.74, 0, 0.3, small and 0.11 or 0.095)
    local blade = poly({ -0.38, 0.14, 0.38, 0.14, 0.38, 0.56, 0, 0.97, -0.38, 0.56 }, 0.06)
    return rot(union(shaft, box(0, -0.86, 0.3, 0.1, 0.06), blade), 40)
end

------------------------------------------------------------------------------------------
-- The plates a picture stands on in the themes that have one (Emblem, Rune, Minted, High
-- Contrast): the plate's shape says what kind of thing the icon is about, which is what an
-- icon is told by where two pictures are alike (crossed swords, a pair of scissors).
------------------------------------------------------------------------------------------

local Plates = {
    -- Something to learn.
    circle = circle(0, 0, 0.9),
    -- Gear: a shield.
    shield = poly({ -0.7, -0.74, 0.7, -0.74, 0.7, 0.12, 0, 0.82, -0.7, 0.12 }, 0.12),
    -- A quest: a scroll. Not a diamond: with the exclamation mark on it that is a caution sign.
    scroll = union(box(0, 0, 0.6, 0.74, 0.06), box(0, -0.74, 0.8, 0.15, 0.15), box(0, 0.74, 0.8, 0.15, 0.15)),
    -- Something to do with the item: sell it, mail it, open it.
    tile = box(0, 0, 0.84, 0.84, 0.3),
    -- Something a craft takes: a hexagon, as a nut is.
    hex = poly(arcPoints(0, 0, 0.84, -90, 210, 5), 0.1),
}

-- Where a picture's middle is on a plate, and how large it is there.
local PLATE_FIT = {
    circle = { 0, 0, 0.56 },
    -- At the shield's centre of area, which is above the middle of its outline: the square
    -- part weighs more than the point. The picture keeps the other plates' size; shrunk to fit
    -- the square part alone, it was smaller than every other icon's picture (author's pick).
    shield = { 0, -0.11, 0.5 },
    scroll = { 0, 0, 0.5 },
    tile = { 0, 0, 0.56 },
    hex = { 0, 0, 0.52 },
}

------------------------------------------------------------------------------------------
-- Colours
------------------------------------------------------------------------------------------

local function hex(text)
    return { tonumber(text:sub(2, 3), 16) / 255, tonumber(text:sub(4, 5), 16) / 255, tonumber(text:sub(6, 7), 16) / 255 }
end

local function mix(a, b, t)
    return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end

local WHITE, BLACK = { 1, 1, 1 }, { 0, 0, 0 }
local INK = hex("#3a2608")

local Hues = {
    gold = hex("#f4ae1c"),     -- this toon can learn it
    green = hex("#4fbf1f"),    -- the Plus forms; better gear; a pile to combine
    blue = hex("#3f8cf0"),     -- for the collection, or another toon
    teal = hex("#12b3a4"),     -- to mail
    slate = hex("#7b8696"),    -- not yet
    purple = hex("#9a5ee6"),   -- a look by a change
    crimson = hex("#c9344e"),  -- gear for another spec
    -- A weapon to train with: a red of its own, well off Tailoring's pink, which its crossed
    -- swords were taken for beside that profession's scissors.
    red = hex("#d8231c"),
    yellow = hex("#ffd426"),   -- a quest; Pawn's upgrade
    copper = hex("#bd7438"),   -- to sell
    amber = hex("#ec8f14"),    -- to auction
    pink = hex("#e2569f"),     -- to open
    iron = hex("#56617a"),     -- locked
    tan = hex("#d2ad6e"),      -- to read
    sky = hex("#55b4f2"),      -- can be handed back
    sepia = hex("#8f7c68"),    -- old
    steel = hex("#5f82ad"),    -- a gear set's piece
    grey = hex("#b4bac4"),     -- as good as what is worn; waiting
    rose = hex("#e5484d"),     -- the player's rule

    -- The professions: each in a colour of its own, and none in the orange-brown of the
    -- coin, the gavel and the book (hue 17 to 43), which are the icons a bag shows most: a
    -- profession is told by its picture, and colour is read before shape at a bag's size.
    -- Engineering, cooking, skinning, leatherworking and archaeology were in that band and
    -- were moved out by measured distance from every other colour here (author decision).
    alchemy = hex("#9b51d6"),
    blacksmithing = hex("#6a7488"),
    enchanting = hex("#4a5fe0"),
    engineering = hex("#a6c72a"),
    herbalism = hex("#58a336"),
    inscription = hex("#2f8f86"),
    jewelcrafting = hex("#19a7c9"),
    leatherworking = hex("#757a2c"),
    mining = hex("#8c8072"),
    skinning = hex("#8a2438"),
    tailoring = hex("#c65aa6"),
    cooking = hex("#2fae6a"),
    fishing = hex("#3b78c2"),
    firstAid = hex("#d9443f"),
    archaeology = hex("#6a2a7e"),
}

------------------------------------------------------------------------------------------
-- The icons: name, picture, colour, plate. `ink`: the picture is dark on a light plate.
------------------------------------------------------------------------------------------

local Icons = {
    { "own", "star", "gold", "circle" },
    { "ownPlus", "starLined", "green", "circle" },
    { "other", "starHollow", "blue", "circle" },
    { "otherPlus", "starHollowLined", "green", "circle" },
    { "otherSpec", "starBarred", "gold", "circle" },
    { "otherSpecPlus", "starBarredLined", "green", "circle" },
    { "otherNoLoot", "starHollowBarred", "blue", "circle" },
    { "otherPlusNoLoot", "starHollowBarredLined", "green", "circle" },
    { "lowSkill", "cog", "slate", "circle" },
    { "lowSkillPlus", "cogLined", "green", "circle" },
    { "transformCatalyst", "cycle", "purple", "circle" },
    { "transformUpgrade", "track", "purple", "circle" },
    { "housing", "house", "teal", "circle" },
    { "oldexpansion", "history", "sepia", "circle" },

    { "upgrade", "arrow", "green", "shield" },
    { "upgradePawn", "arrowDouble", "yellow", "shield", ink = true },
    { "upgradeOtherSpec", "arrowBarred", "crimson", "shield" },
    { "equal", "equals", "grey", "shield" },
    { "gearSet", "tunic", "steel", "shield" },
    { "train", "swords", "red", "shield" },

    { "quest", "exclaim", "yellow", "scroll", ink = true },

    { "send", "envelope", "teal", "tile" },
    { "sellable", "coin", "copper", "tile" },
    { "auction", "gavel", "amber", "tile" },
    { "openable", "gift", "pink", "tile" },
    { "locked", "lock", "iron", "tile" },
    { "readable", "book", "tan", "tile", ink = true },
    { "refundable", "hourglass", "sky", "tile" },
    { "canCombine", "plus", "green", "tile" },
    -- The mark on a recipe whose first craft gives a bonus: small, on its icon's corner.
    { "firstCraft", "sparkle", "sky", "circle" },
    { "readyToCombine", "burst", "green", "tile" },

    { "waiting", "spinner", "grey", "none" },
    { "rule", "pin", "rose", "none" },
    { "has", "check", "green", "none" },
    { "unknown", "question", "yellow", "none" },

    { "profAlchemy", "flask", "alchemy", "hex" },
    { "profBlacksmithing", "anvil", "blacksmithing", "hex" },
    { "profEnchanting", "wand", "enchanting", "hex" },
    { "profEngineering", "wrench", "engineering", "hex" },
    { "profHerbalism", "herb", "herbalism", "hex" },
    { "profInscription", "quill", "inscription", "hex" },
    { "profJewelcrafting", "gem", "jewelcrafting", "hex" },
    { "profLeatherworking", "hide", "leatherworking", "hex" },
    { "profMining", "pick", "mining", "hex" },
    { "profSkinning", "knife", "skinning", "hex" },
    { "profTailoring", "scissors", "tailoring", "hex" },
    { "profCooking", "pot", "cooking", "hex" },
    { "profFishing", "fish", "fishing", "hex" },
    { "profFirstAid", "kit", "firstAid", "hex" },
    { "profArchaeology", "shovel", "archaeology", "hex" },
}

------------------------------------------------------------------------------------------
-- Painting. A theme is a function of an icon that returns a painter: a function of a point
-- that lays colours over each other there (Over), the lowest first.
------------------------------------------------------------------------------------------

-- The colour at the point being painted, as it adds up (red, green and blue times alpha).
local accR, accG, accB, accA = 0, 0, 0, 0
-- How wide the soft edge of a shape is: the distance between two of the points asked.
local edge = 0.01

local function Over(color, alpha)
    if alpha <= 0 then
        return
    end
    local keep = 1 - alpha
    accR = color[1] * alpha + accR * keep
    accG = color[2] * alpha + accG * keep
    accB = color[3] * alpha + accB * keep
    accA = alpha + accA * keep
end

-- How much of a point is inside a shape, given its distance: 1 inside, 0 outside, between
-- on the edge.
local function Cover(d)
    local c = 0.5 - d / edge
    return c < 0 and 0 or c > 1 and 1 or c
end

-- The same with an edge so many units wide: a shadow, a glow.
local function Soft(d, width)
    local c = 0.5 - d / width
    return c < 0 and 0 or c > 1 and 1 or c
end

local Themes = {}

-- Emblem: a plate in the icon's colour with a dark rim, the picture on it in white. The
-- plate's shape says what kind of thing it is about. A picture with no plate (the spinner,
-- a row's marks) is the picture in its colour with the same dark rim.
function Themes.emblem(icon, small)
    local hue = icon.hue
    local dark = mix(hue, BLACK, 0.72)
    local top, bottom = mix(hue, WHITE, 0.22), mix(hue, BLACK, 0.16)
    local plate = Plates[icon.plate]
    local rim = small and 0.15 or 0.105
    if not plate then
        local glyph = scale(icon.glyph, small and 0.74 or 0.78)
        return function(x, y)
            local d = glyph(x, y)
            if not small then
                Over(BLACK, 0.3 * Soft(glyph(x, y - 0.06) - rim, 0.16))
            end
            Over(dark, Cover(d - rim))
            Over(mix(top, bottom, (y + 1) / 2), Cover(d))
        end
    end
    local fit = PLATE_FIT[icon.plate]
    local glyph = move(scale(icon.glyph, fit[3] * (small and 1.1 or 1)), fit[1], fit[2])
    local accent = icon.accent and move(scale(icon.accent, fit[3] * (small and 1.1 or 1)), fit[1], fit[2])
    local ink = icon.ink and INK or WHITE
    local inkShade = icon.ink and mix(hue, WHITE, 0.5) or mix(hue, BLACK, 0.5)
    return function(x, y)
        local d = plate(x, y)
        if not small then
            Over(BLACK, 0.32 * Soft(plate(x, y - 0.05), 0.14))
        end
        Over(dark, Cover(d))
        local inside = Cover(d + rim)
        if inside > 0 then
            Over(mix(top, bottom, (y + 1) / 2), inside)
            if not small then
                -- A line of light inside the rim, from above.
                local glint = Cover(abs(d + rim + 0.05) - 0.022)
                Over(WHITE, 0.3 * glint * Soft(y + 0.1, 0.9))
                Over(inkShade, 0.55 * Cover(glyph(x, y - 0.05)) * inside)
            end
            Over(ink, Cover(glyph(x, y)) * inside)
            if accent then
                -- The bar: the rim's colour, with a line of the plate's to each side of it.
                local a = accent(x, y)
                Over(mix(top, bottom, (y + 1) / 2), Cover(a - (small and 0.05 or 0.04)) * inside)
                Over(dark, Cover(a) * inside)
            end
        end
    end
end

-- Sticker: the picture itself in the icon's colour, cut out with a white edge as a sticker
-- is, and a thin dark line around that so that it holds on a light item too.
function Themes.sticker(icon, small)
    local hue = icon.hue
    local top, bottom = mix(hue, WHITE, 0.3), mix(hue, BLACK, 0.12)
    local line = mix(hue, BLACK, 0.8)
    local white = small and 0.15 or 0.13
    local outer = white + (small and 0.07 or 0.055)
    local size = small and 0.76 or 0.79
    local glyph = scale(icon.glyph, size)
    local accent = icon.accent and scale(icon.accent, size)
    -- What the sticker is cut around: the picture, its holes filled, and the bar across it.
    local whole = glyph
    if icon.solid then
        whole = union(whole, scale(icon.solid, size))
    end
    if accent then
        whole = union(whole, accent)
    end
    local red = hex("#e5484d")
    return function(x, y)
        local d, w = glyph(x, y), whole(x, y)
        if not small then
            Over(BLACK, 0.34 * Soft(whole(x - 0.02, y - 0.07) - outer, 0.16))
        end
        Over(line, Cover(w - outer))
        Over(WHITE, Cover(w - white))
        local inside = Cover(d)
        if inside > 0 then
            Over(mix(top, bottom, (y + 1) / 2), inside)
            if not small then
                -- The shine of a sticker's upper edge.
                Over(WHITE, 0.26 * inside * Cover(abs(d + 0.07) - 0.03) * Soft(y + 0.15, 0.8))
            end
        end
        if accent then
            local a = accent(x, y)
            Over(WHITE, Cover(a - (small and 0.07 or 0.06)))
            Over(mix(mix(red, WHITE, 0.15), mix(red, BLACK, 0.1), (y + 1) / 2), Cover(a))
        end
    end
end

-- Rune: a dark stone, in the shape of the icon's plate, with the picture cut into it and lit
-- in the icon's colour.
function Themes.rune(icon, small)
    local hue = icon.hue
    -- A dark colour (the lock's iron) is lit more: it has to be seen on the stone.
    if hue[1] * 0.3 + hue[2] * 0.6 + hue[3] * 0.1 < 0.42 then
        hue = mix(hue, WHITE, 0.3)
    end
    local stone, stoneLow = hex("#1c212b"), hex("#0d1016")
    local lit = mix(hue, WHITE, 0.42)
    local rim = mix(hue, BLACK, 0.25)
    local barLight = hex("#ff8d8d")
    local disc = Plates[icon.plate] or circle(0, 0, 0.9)
    local fit = PLATE_FIT[icon.plate] or PLATE_FIT.circle
    local size = (small and 0.6 or 0.55) * fit[3] / 0.56
    local glyph = move(scale(icon.glyph, size), fit[1], fit[2])
    local accent = icon.accent and move(scale(icon.accent, size), fit[1], fit[2])
    local rimWidth = small and 0.09 or 0.06
    return function(x, y)
        local d = disc(x, y)
        if not small then
            Over(BLACK, 0.3 * Soft(disc(x, y - 0.04), 0.12))
        end
        Over(mix(rim, BLACK, 0.55), Cover(d))
        local inside = Cover(d + 0.035)
        if inside > 0 then
            Over(rim, inside)
            local face = Cover(d + 0.035 + rimWidth)
            Over(mix(stone, stoneLow, (y + 1) / 2), face)
            local g = glyph(x, y)
            -- The light the picture throws on the stone around it.
            Over(hue, (small and 0.3 or 0.42) * Soft(g, small and 0.22 or 0.3) * face)
            Over(lit, Cover(g) * face)
            if not small then
                Over(WHITE, 0.35 * Cover(g + 0.07) * face)
            end
            if accent then
                -- The bar: a cut through the picture, and a line of light in the cut.
                local a = accent(x, y)
                Over(mix(stone, stoneLow, (y + 1) / 2), Cover(a - (small and 0.07 or 0.06)) * face)
                Over(barLight, Cover(a) * face)
            end
        end
    end
end

------------------------------------------------------------------------------------------
-- What the themes below paint with beside a shape's distance: which way its edge faces, and
-- a noise that is the same at every run.
------------------------------------------------------------------------------------------

-- The direction away from a shape's edge at a point, as a unit vector.
local function Facing(shape, x, y)
    local gx = shape(x + 0.012, y) - shape(x - 0.012, y)
    local gy = shape(x, y + 0.012) - shape(x, y - 0.012)
    local length = sqrt(gx * gx + gy * gy)
    if length < 1e-9 then
        return 0, 0
    end
    return gx / length, gy / length
end

local function Hash(ix, iy, seed)
    local n = sin(ix * 127.1 + iy * 311.7 + seed * 74.7) * 43758.5453
    return n - floor(n)
end

-- A smooth noise from 0 to 1.
local function Noise(x, y, seed)
    local ix, iy = floor(x), floor(y)
    local fx, fy = x - ix, y - iy
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    local top = Hash(ix, iy, seed) + (Hash(ix + 1, iy, seed) - Hash(ix, iy, seed)) * fx
    local bottom = Hash(ix, iy + 1, seed) + (Hash(ix + 1, iy + 1, seed) - Hash(ix, iy + 1, seed)) * fx
    return top + (bottom - top) * fy
end

-- A point pushed about by the noise: a line drawn by hand.
local function Warp(x, y, frequency, amount, seed)
    return x + (Noise(x * frequency + 7.3, y * frequency + 1.7, seed) - 0.5) * 2 * amount,
        y + (Noise(x * frequency + 3.1, y * frequency + 9.2, seed + 1) - 0.5) * 2 * amount
end

local function Clamp(value)
    return value < 0 and 0 or value > 1 and 1 or value
end

local function Brightness(color)
    return color[1] * 0.3 + color[2] * 0.6 + color[3] * 0.1
end

local RED = hex("#e5484d")

-- A colour as a tube of gas burns it: as bright as it goes, and as pure. A colour that has
-- little of its own (the grey of "not yet", the lock's iron) stays pale, as a white tube is,
-- and is not pushed to its neighbour's (the cog would be the hollow star's blue).
local function Lit(color)
    local r, g, b = color[1], color[2], color[3]
    local high, low = max(r, g, b), min(r, g, b)
    if high <= 0 then
        return { 1, 1, 1 }
    end
    local s = (high - low) / high
    local t = Clamp((s - 0.25) / 0.45)
    local purer = s + (1 - s) * 0.92 * t
    -- Each part's place between the lowest and the highest is kept, which keeps the hue.
    local function Part(value)
        local place = high > low and (high - value) / (high - low) or 0
        return 1 - purer * place
    end
    return { Part(r), Part(g), Part(b) }
end

-- Neon: the picture's outline as a tube of light, with its glow, on the dark it needs to
-- be seen against. A picture that is filled has a little of the light inside. The colours
-- are the icons' own made pure and bright (Lit): a muted one is no tube of light.
function Themes.neon(icon, small)
    local hue = Lit(icon.hue)
    -- A deep blue or violet is dark at its purest: a little white, so that its tube is seen.
    local dim = 0.5 - Brightness(hue)
    if dim > 0 then
        hue = mix(hue, WHITE, dim * 0.9)
    end
    local size = small and 0.7 or 0.72
    local glyph = scale(icon.glyph, size)
    local whole = icon.solid and union(glyph, scale(icon.solid, size)) or glyph
    local accent = icon.accent and scale(icon.accent, size)
    local tube = small and 0.09 or 0.064
    local core = mix(hue, WHITE, 0.82)
    local night = mix(hue, BLACK, 0.95)
    local red, redCore = hex("#ff1a3c"), hex("#ffd9de")
    -- The light a tube throws: strong beside it and gone a little way off.
    local function Glow(distance, reach)
        local near = Clamp(1 - distance / reach)
        return near * near
    end
    return function(x, y)
        local d = glyph(x, y)
        Over(night, 0.82 * Soft(whole(x, y) - 0.2, 0.34))
        local line = abs(d) - tube
        Over(hue, 0.42 * Glow(line, small and 0.3 or 0.44))
        Over(hue, 0.7 * Glow(line, small and 0.13 or 0.17))
        Over(hue, 0.4 * Cover(d))
        Over(hue, Cover(line))
        Over(core, Cover(line + tube * 0.56))
        if accent then
            local a = accent(x, y) + (small and 0.03 or 0.05)
            Over(night, 0.85 * Cover(a - 0.1))
            Over(red, 0.7 * Glow(a, 0.2))
            Over(red, Cover(a))
            Over(redCore, Cover(a + tube * 0.6))
        end
    end
end

-- Ink: drawn by hand on a scrap of paper. A line of ink that wavers around the picture, and
-- its colour washed in with a brush that did not keep to the line.
function Themes.ink(icon, small)
    local hue = icon.hue
    local seed = icon.seed
    local paper, paperLow, torn = hex("#f6ecd6"), hex("#e4d5b3"), hex("#a8946c")
    local wash = mix(hue, WHITE, Brightness(hue) < 0.4 and 0.3 or 0.12)
    local pooled = mix(hue, BLACK, 0.18)
    local black = mix(hex("#241a12"), hue, 0.1)
    local scrap = box(0, 0, 0.86, 0.86, 0.3)
    local size = small and 0.6 or 0.58
    local glyph = scale(icon.glyph, size)
    local accent = icon.accent and scale(icon.accent, size)
    local line = small and 0.07 or 0.046
    return function(x, y)
        local sx, sy = Warp(x, y, 2.6, 0.07, seed)
        local ds = scrap(sx, sy) + (Noise(x * 11, y * 11, seed + 2) - 0.5) * 0.05
        if not small then
            Over(BLACK, 0.34 * Soft(scrap(sx - 0.02, sy - 0.06), 0.16))
        end
        Over(torn, Cover(ds))
        local inside = Cover(ds + (small and 0.06 or 0.04))
        if inside <= 0 then
            return
        end
        Over(mix(paper, paperLow, Clamp((y + 1) / 2 + (Noise(x * 5, y * 5, seed + 3) - 0.5) * 0.5)), inside)
        -- The colour: off the line a little, thin in the middle, pooled where the brush left it.
        local wx, wy = Warp(x - 0.035, y - 0.03, 2.2, small and 0.03 or 0.06, seed + 5)
        local dw = glyph(wx, wy) - (small and 0.03 or 0.045)
        local thin = 0.72 + 0.28 * Noise(x * 4, y * 4, seed + 6)
        Over(wash, thin * Cover(dw) * inside)
        Over(pooled, 0.5 * Cover(abs(dw + 0.035) - 0.03) * inside)
        -- The line.
        local gx, gy = Warp(x, y, 4.2, small and 0.012 or 0.026, seed + 9)
        local dg = glyph(gx, gy)
        local nib = line * (0.72 + 0.56 * Noise(x * 3.3, y * 3.3, seed + 11))
        Over(black, Cover(abs(dg) - nib) * inside)
        if accent then
            local ax, ay = Warp(x, y, 3, 0.03, seed + 13)
            local a = accent(ax, ay) + (small and 0 or 0.02) + (Noise(x * 14, y * 14, seed + 14) - 0.5) * 0.04
            Over(hex("#c2302d"), 0.92 * Cover(a) * inside)
        end
    end
end

-- Minted: a coin struck in metal of the icon's colour, in the shape of the icon's plate. The picture and the rim stand up
-- bright, the field between them lies low and dark, and the light comes from the upper left.
function Themes.minted(icon, small)
    local hue = icon.hue
    local bright, metal = mix(hue, WHITE, 0.62), mix(hue, WHITE, 0.16)
    local field, fieldLow = mix(hue, BLACK, 0.5), mix(hue, BLACK, 0.68)
    local deep = mix(hue, BLACK, 0.86)
    local coin = Plates[icon.plate] or circle(0, 0, 0.9)
    local fit = PLATE_FIT[icon.plate] or PLATE_FIT.circle
    local rim = small and 0.17 or 0.135
    local size = (small and 0.55 or 0.5) * fit[3] / 0.56
    local glyph = move(scale(icon.glyph, size), fit[1], fit[2])
    local accent = icon.accent and move(scale(icon.accent, size), fit[1], fit[2])
    local bevel = small and 0.06 or 0.05
    -- The way to the light.
    local lx, ly = -0.6, -0.8
    -- A piece of metal that stands up: bright where its edge faces the light.
    local function Raised(shape, x, y, d, alpha)
        if alpha <= 0 then
            return
        end
        Over(mix(bright, metal, Clamp((y + 1) / 2 * 1.15)), alpha)
        local near = Clamp(1 + d / bevel)
        if near > 0 then
            local nx, ny = Facing(shape, x, y)
            local lit = nx * lx + ny * ly
            if lit > 0 then
                Over(WHITE, 0.85 * near * lit * alpha)
            else
                Over(deep, 0.6 * near * -lit * alpha)
            end
        end
    end
    return function(x, y)
        local d = coin(x, y)
        if not small then
            Over(BLACK, 0.34 * Soft(coin(x - 0.01, y - 0.05), 0.14))
        end
        Over(deep, Cover(d))
        local body = Cover(d + (small and 0.05 or 0.035))
        if body <= 0 then
            return
        end
        Raised(coin, x, y, d + 0.035, body)
        if not small then
            -- The reeding of a coin's edge.
            local reed = sin(math.atan2(y, x) * 44)
            Over(deep, 0.16 * Clamp(reed) * Cover(-(d + rim * 0.62)) * body)
        end
        local low = Cover(d + rim)
        if low > 0 then
            Over(mix(field, fieldLow, (y + 1) / 2), low)
            -- The wall around the field: in shadow under the light, lit across from it.
            local nx, ny = Facing(coin, x, y)
            local lit = nx * lx + ny * ly
            local near = Clamp(1 + (d + rim) / 0.1)
            Over(lit > 0 and BLACK or bright, (lit > 0 and 0.5 * lit or 0.42 * -lit) * near * low)
            local g = glyph(x, y)
            Over(BLACK, 0.5 * Soft(glyph(x - 0.035, y - 0.045), 0.07) * low)
            Raised(glyph, x, y, g, Cover(g) * low)
            if accent then
                -- The bar: struck into the picture, and filled with red enamel.
                local a = accent(x, y)
                Over(deep, Cover(a - (small and 0.05 or 0.04)) * low)
                Over(mix(mix(RED, WHITE, 0.2), mix(RED, BLACK, 0.2), (y + 1) / 2), Cover(a) * low)
            end
        end
    end
end

-- Jelly: the picture swollen and wet, like a sweet: round at every edge, lit from the upper
-- left with a hard shine, and the light coming through it on the far side.
function Themes.jelly(icon, small)
    local hue = icon.hue
    local size = small and 0.72 or 0.74
    local glyph = grow(scale(icon.glyph, size), small and 0.055 or 0.05)
    local whole = icon.solid and union(glyph, grow(scale(icon.solid, size), 0.05)) or glyph
    local accent = icon.accent and scale(icon.accent, size)
    local line = mix(hue, BLACK, 0.74)
    local lineWidth = small and 0.085 or 0.06
    local dome = small and 0.17 or 0.2
    local low, high, through = mix(hue, BLACK, 0.42), mix(hue, WHITE, 0.12), mix(hue, WHITE, 0.5)
    local lx, ly, lz = -0.42, -0.6, 0.68
    local function Swollen(shape, d, x, y, alpha, base, top, glow)
        if alpha <= 0 then
            return
        end
        -- How steep the surface is: upright at the edge, flat a little way in.
        local slope = 1 - Clamp(-d / dome)
        slope = slope * slope * (3 - 2 * slope)
        local nx, ny = Facing(shape, x, y)
        local light = nx * slope * lx + ny * slope * ly + sqrt(1 - slope * slope * 0.92) * lz
        Over(mix(base, top, Clamp(0.3 + 0.75 * light)), alpha)
        local back = -(nx * lx + ny * ly) * slope
        if back > 0 then
            Over(glow, 0.6 * back * back * alpha)
        end
        if light > 0 then
            local shine = light * light
            shine = shine * shine
            shine = shine * shine
            shine = shine * shine * shine
            Over(WHITE, 0.9 * Clamp(shine * 1.5) * alpha)
        end
    end
    return function(x, y)
        local d = glyph(x, y)
        if not small then
            Over(BLACK, 0.32 * Soft(whole(x - 0.02, y - 0.08) - lineWidth, 0.18))
        end
        Over(line, Cover(d - lineWidth))
        Swollen(glyph, d, x, y, Cover(d), low, high, through)
        if accent then
            local a = accent(x, y) - 0.02
            Over(mix(RED, BLACK, 0.7), Cover(a - lineWidth * 0.8))
            Swollen(accent, a, x, y, Cover(a), mix(RED, BLACK, 0.4), mix(RED, WHITE, 0.12), mix(RED, WHITE, 0.5))
        end
    end
end

-- A colour made light enough to stand on black at ten to one or better, by adding white.
local function Luminance(color)
    local function Linear(c)
        return c <= 0.04045 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4
    end
    return 0.2126 * Linear(color[1]) + 0.7152 * Linear(color[2]) + 0.0722 * Linear(color[3])
end
local function Bright(color)
    local share = 0
    local bright = color
    while Luminance(bright) < 0.5 and share < 1 do
        share = share + 0.02
        bright = mix(color, WHITE, share)
    end
    return bright
end

-- High Contrast: for an eye that needs the strongest light against dark. The picture in
-- white on a black plate, flat, with no shading to soften an edge. Around the plate a rim in
-- the icon's colour made bright, which is seen on a dark item, and around that a black line,
-- which is seen on a light one. The colour is the rim's alone: nothing is told by it that the
-- plate's shape and the picture do not tell.
function Themes.contrast(icon, small)
    local hue = Bright(icon.hue)
    local plate = Plates[icon.plate]
    if not plate then
        -- A mark with no plate: the picture in white with a black line around it.
        local glyph = scale(icon.glyph, small and 0.72 or 0.76)
        local line = small and 0.2 or 0.16
        return function(x, y)
            local d = glyph(x, y)
            Over(BLACK, Cover(d - line))
            Over(WHITE, Cover(d))
        end
    end
    local edge = small and 0.07 or 0.055
    local rim = small and 0.15 or 0.125
    local fit = PLATE_FIT[icon.plate]
    local size = fit[3] * (small and 1.12 or 1.06)
    local glyph = move(scale(icon.glyph, size), fit[1], fit[2])
    local accent = icon.accent and move(scale(icon.accent, size), fit[1], fit[2])
    return function(x, y)
        local d = plate(x, y)
        Over(BLACK, Cover(d))
        Over(hue, Cover(d + edge))
        local field = Cover(d + edge + rim)
        if field > 0 then
            Over(BLACK, field)
            Over(WHITE, Cover(glyph(x, y)) * field)
            if accent then
                -- The bar: white as the picture is, with black to each side of it, so that it
                -- is a bar across the picture and not a part of it.
                local a = accent(x, y)
                Over(BLACK, Cover(a - (small and 0.09 or 0.075)) * field)
                Over(WHITE, Cover(a) * field)
            end
        end
    end
end

-- The ring an ingredient's profession stands in, and the disc under it. The ring is 0.76 of
-- its file from edge to edge, as the store's ring that the Classic icons have is: the addon
-- sizes both the same way.
local RING_SHARE = 0.76
local function RingPainter(theme)
    local outer = circle(0, 0, RING_SHARE)
    local colors = {
        emblem = { hex("#f4ae1c"), hex("#3f2c05") },
        sticker = { WHITE, hex("#2a2f3a") },
        rune = { hex("#8fa3c4"), hex("#0d1016") },
        neon = { hex("#7fe3ff"), hex("#07131c") },
        ink = { hex("#f3e9d2"), hex("#3a2e22") },
        minted = { hex("#d9b25a"), hex("#2e2208") },
        jelly = { hex("#ffd45a"), hex("#4a3205") },
        contrast = { WHITE, BLACK },
    }
    local body, line = colors[theme][1], colors[theme][2]
    return function(x, y)
        local d = outer(x, y)
        Over(BLACK, 0.3 * Soft(abs(outer(x, y - 0.03) + 0.1) - 0.1, 0.1))
        Over(line, Cover(abs(d + 0.1) - 0.1))
        Over(mix(mix(body, WHITE, 0.25), mix(body, BLACK, 0.25), (y + 1) / 2), Cover(abs(d + 0.1) - 0.062))
    end
end
local function DiscPainter()
    local disc = circle(0, 0, 0.98)
    local stone, stoneLow = hex("#1c212b"), hex("#0d1016")
    return function(x, y)
        Over(mix(stone, stoneLow, (y + 1) / 2), Cover(disc(x, y)))
    end
end

------------------------------------------------------------------------------------------
-- Files
------------------------------------------------------------------------------------------

-- Paints a square of `size` pixels, each asked at `samples` by `samples` points. Returns its
-- pixels as rows from the top, each { r, g, b, a } in 0 to 1, colour not times alpha.
local function Paint(painter, size, samples)
    edge = 2 / (size * samples)
    local pixels = {}
    for py = 0, size - 1 do
        for px = 0, size - 1 do
            local r, g, b, a = 0, 0, 0, 0
            for sy = 0, samples - 1 do
                for sx = 0, samples - 1 do
                    accR, accG, accB, accA = 0, 0, 0, 0
                    painter((px + (sx + 0.5) / samples) / size * 2 - 1, (py + (sy + 0.5) / samples) / size * 2 - 1)
                    r, g, b, a = r + accR, g + accG, b + accB, a + accA
                end
            end
            local count = samples * samples
            a = a / count
            if a > 0.0001 then
                pixels[py * size + px + 1] = { r / count / a, g / count / a, b / count / a, a }
            else
                pixels[py * size + px + 1] = { 0, 0, 0, 0 }
            end
        end
    end
    -- A transparent pixel takes the colour of the pixels around it.
    for _ = 1, 6 do
        local filled = {}
        for py = 0, size - 1 do
            for px = 0, size - 1 do
                local pixel = pixels[py * size + px + 1]
                if pixel[4] == 0 and not pixel.colored then
                    local r, g, b, n = 0, 0, 0, 0
                    for oy = -1, 1 do
                        for ox = -1, 1 do
                            local nx, ny = px + ox, py + oy
                            if nx >= 0 and nx < size and ny >= 0 and ny < size then
                                local near = pixels[ny * size + nx + 1]
                                if near[4] > 0 or near.colored then
                                    r, g, b, n = r + near[1], g + near[2], b + near[3], n + 1
                                end
                            end
                        end
                    end
                    if n > 0 then
                        filled[#filled + 1] = { pixel, r / n, g / n, b / n }
                    end
                end
            end
        end
        for _, fill in ipairs(filled) do
            local pixel = fill[1]
            pixel[1], pixel[2], pixel[3], pixel.colored = fill[2], fill[3], fill[4], true
        end
    end
    return pixels
end

local function Byte(value)
    local byte = floor(value * 255 + 0.5)
    return byte < 0 and 0 or byte > 255 and 255 or byte
end

local function WriteTga(path, pixels, size)
    local parts = { string.char(0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, size % 256, floor(size / 256), size % 256,
        floor(size / 256), 32, 8) }
    -- Rows from the bottom, each pixel blue, green, red, alpha.
    for py = size - 1, 0, -1 do
        local row = {}
        for px = 0, size - 1 do
            local pixel = pixels[py * size + px + 1]
            row[#row + 1] = string.char(Byte(pixel[3]), Byte(pixel[2]), Byte(pixel[1]), Byte(pixel[4]))
        end
        parts[#parts + 1] = table.concat(row)
    end
    local file = assert(io.open(path, "wb"))
    file:write(table.concat(parts))
    file:close()
end

local function MakeDir(path)
    local probe = io.open(path .. "/.probe", "wb")
    if probe then
        probe:close()
        os.remove(path .. "/.probe")
        return
    end
    if package.config:sub(1, 1) == "\\" then
        os.execute('mkdir "' .. path:gsub("/", "\\") .. '"')
    else
        os.execute('mkdir -p "' .. path .. '"')
    end
end

local THEMES = { "emblem", "sticker", "rune", "neon", "ink", "minted", "jelly", "contrast" }

-- A number of an icon's own, for a theme that draws no two alike.
local function Seed(name)
    local seed = 0
    for index = 1, #name do
        seed = (seed * 31 + name:byte(index)) % 9973
    end
    return seed / 97
end
local SAMPLES = 4

------------------------------------------------------------------------------------------
-- Pairs: an icon that says two things, as one picture (pair-<main>-<mark>.tga, large only:
-- it is the icon on a button). Each pair is drawn for itself. The main picture keeps its
-- place, its size and its outline, and the second meaning goes where that picture has room:
--   corner   whole, with no plate of its own, on the main picture's lower right, which is
--            cut clear around it. By a star it stands on the lower right point alone; the
--            star does not move for it.
--   inlay    laid into the picture's body (the arrow on a tunic's chest)
--   over     in front of the picture, where it has a gap (the fold of an open book, the
--            corner a gavel leaves free)
--   glyph    a picture of its own (the Catalyst's arrows around the upgrade's steps)
-- A pair that has no picture here keeps the small mark on its icon's corner, which is the
-- drawing code's. Tried and dropped: a half each and one picture on the other's plate (the
-- main icon must not get smaller, and a plate alone says nothing), an arrow or a quest's
-- mark laid into a star (crowded into its top point and clipped by its edge), a cog or rays
-- behind a star (restless), a star moved aside to make room (it has to fill its plate).
------------------------------------------------------------------------------------------

-- What a theme with a plate does with a picture: how far inside the plate's edge its field
-- begins, and how large a picture is on it. The painters' own numbers, for their large form.
local PLATED = {
    emblem = { field = 0.105, size = function(fit) return fit end },
    rune = { field = 0.095, size = function(fit) return 0.55 * fit / 0.56 end },
    minted = { field = 0.135, size = function(fit) return 0.5 * fit / 0.56 end },
    contrast = { field = 0.18, size = function(fit) return fit * 1.06 end },
}
-- How large a picture is in a theme without one.
local PLAIN_SIZE = { sticker = 0.79, neon = 0.72, ink = 0.58, jelly = 0.74 }
local STONE = hex("#0d1016")

-- What a second picture is painted with where the theme's own painter cannot do it (on a
-- plate, on Ink's paper, inside another picture's body): its body and the line around it. ink: it is laid in dark, as a
-- dark picture on a light ground is. bright: it stands free on the plate.
local function PairColors(theme, hue, ink, bright)
    if theme == "contrast" then
        return bright and Bright(hue) or BLACK, BLACK
    elseif theme == "rune" then
        return ink and STONE or mix(hue, WHITE, 0.42), ink and mix(hue, WHITE, 0.42) or STONE
    elseif theme == "minted" then
        return ink and mix(hue, BLACK, 0.86) or mix(hue, WHITE, 0.35), ink and mix(hue, WHITE, 0.6) or mix(hue, BLACK, 0.86)
    elseif theme == "neon" then
        return ink and BLACK or Lit(hue), ink and Lit(hue) or BLACK
    elseif theme == "emblem" or theme == "ink" then
        return ink and INK or mix(hue, BLACK, 0.05), ink and mix(hue, WHITE, 0.2) or mix(hue, BLACK, 0.72)
    end
    return ink and mix(hue, BLACK, 0.8) or mix(hue, WHITE, 0.1), ink and mix(hue, WHITE, 0.3) or mix(hue, BLACK, 0.75)
end

-- The bar across a second picture there: its body and the line to each side of it. In a
-- colour of its own, as the bar of the icon is: in the picture's colour it was lost in it.
local function PairBar(theme, hue)
    if theme == "contrast" then
        return WHITE, BLACK
    elseif theme == "rune" then
        return mix(hex("#ff8d8d"), WHITE, 0.6), STONE
    elseif theme == "minted" then
        return mix(RED, WHITE, 0.1), mix(hue, BLACK, 0.86)
    end
    return mix(hue, BLACK, 0.72), mix(hue, WHITE, 0.6)
end

local function IconSpec(name)
    for _, spec in ipairs(Icons) do
        if spec[1] == name then
            return spec
        end
    end
    error("no icon " .. name)
end

-- An arrow for a picture's body, and Pawn's two chevrons. (Another spec's arrow has none:
-- broken by its bar it was told from the plain one by its colour alone.)
local IN_ARROW = poly({ 0, -0.8, 0.44, -0.16, 0.16, -0.16, 0.16, 0.5, -0.16, 0.5, -0.16, -0.16, -0.44, -0.16 }, 0.02)
local IN_CHEVRONS = union(polyline({ -0.36, -0.22, 0, -0.58, 0.36, -0.22 }, 0.1), polyline({ -0.4, 0.3, 0, -0.1, 0.4, 0.3 }, 0.1))
local function OnChest(shape)
    return move(scale(shape, 0.72), 0, 0.2)
end

-- The Catalyst's two turning arrows as a ring, with the upgrade's steps inside it.
local function CycleTrack()
    local function Arrow(from, to)
        local r = 0.8
        local line = polyline(arcPoints(0, 0, r, from, to, 16), 0.1)
        local angle = rad(to)
        local px, py = r * cos(angle), r * sin(angle)
        local tx, ty = -sin(angle), cos(angle)
        local nx, ny = cos(angle), sin(angle)
        return union(line, poly({ px + tx * 0.34, py + ty * 0.34, px + nx * 0.24, py + ny * 0.24, px - nx * 0.24, py - ny * 0.24 }, 0.02))
    end
    return union(Arrow(200, 318), Arrow(20, 138), move(scale(Glyphs.track(false), 0.5), 0, 0.02))
end

-- Each pair: main and mark are the names the drawing code has for the icon and for the mark
-- on it. base: the icon the picture is made from, where that is not the main one (a quest's
-- item to sell is the coins with the quest's mark: the sale is what matters about it).
local Pairs = {}

-- The stars. Where the second picture's middle is, in the icon's measure: on a plate, and
-- in a theme without one, where the file's edge is nearer. A star that stands on a line (a
-- known look) is smaller and higher, and the picture is nearer the middle for it.
local STAR_AT = { 0.53, 0.57, 0.51, 0.485 }
local LINED_AT = { 0.42, 0.42, 0.42, 0.42 }
local STAR_MARKS = {
    -- Not on another loot spec's piece: an upgrade there is always another spec's (the
    -- drawing code's GetUpgradeArrowKind), so these two are never asked for.
    upgrade = { never = { otherSpec = true, otherSpecPlus = true } },
    upgradePawn = { never = { otherSpec = true, otherSpecPlus = true } },
    -- The bar as long as the arrow is wide: the icon's own runs from corner to corner of its
    -- plate, and out of the file here.
    upgradeOtherSpec = { bar = seg(-0.72, 0.6, 0.72, -0.56, 0.14) },
    lowSkill = {},
    -- Tall and thin: a little larger, and higher where the file ends.
    quest = { by = 0.46, up = 0.06, only = { own = true } },
    -- Wide: further in where the file ends.
    firstCraft = { left = 0.05, only = { own = true, other = true } },
}
local function AddStars(mains, at, lined)
    for _, main in ipairs(mains) do
        for _, mark in ipairs({ "upgrade", "upgradePawn", "upgradeOtherSpec", "lowSkill", "quest", "firstCraft" }) do
            local how = STAR_MARKS[mark]
            if (not how.only or how.only[main]) and not (how.never and how.never[main]) then
                local plain = { x = at[3] - (lined and 0 or how.left or 0), y = at[4] - (lined and 0 or how.up or 0) }
                Pairs[#Pairs + 1] = { main = main, mark = mark, corner = { mark = mark, by = how.by, bar = how.bar, x = at[1], y = at[2],
                    plain = { sticker = plain, jelly = plain, neon = plain } } }
            end
        end
    end
end
AddStars({ "own", "other", "otherSpec", "otherNoLoot" }, STAR_AT, false)
AddStars({ "ownPlus", "otherPlus", "otherSpecPlus", "otherPlusNoLoot" }, LINED_AT, true)

-- A gear set's piece that is better gear: the arrow on the tunic's chest.
Pairs[#Pairs + 1] = { main = "gearSet", mark = "upgrade", inlay = { OnChest(IN_ARROW), "green" } }
Pairs[#Pairs + 1] = { main = "gearSet", mark = "upgradePawn", inlay = { OnChest(IN_CHEVRONS), "yellow", ink = true } }
-- A quest's item that can be read: the quest's mark in the fold of the open book.
Pairs[#Pairs + 1] = { main = "quest", mark = "readable", base = "readable", over = { Glyphs.exclaim(false), "yellow" } }
-- A quest's item to sell or to auction: the coins, the gavel, with the quest's mark whole in
-- the corner they leave free, along the plate's straight edge.
Pairs[#Pairs + 1] = { main = "quest", mark = "sellable", base = "sellable",
    corner = { mark = "quest", by = 0.5, x = 0.62, y = 0.42, gap = 0.05 } }
Pairs[#Pairs + 1] = { main = "quest", mark = "auction", base = "auction",
    over = { move(scale(Glyphs.exclaim(false), 0.52), 0.56, -0.44), "yellow" } }
-- A look by the upgrade track and by the Catalyst.
Pairs[#Pairs + 1] = { main = "transformUpgrade", mark = "transformCatalyst", glyph = CycleTrack }

local function PairName(pair)
    return "pair-" .. pair.main .. "-" .. pair.mark
end

-- The painter of a pair in a theme.
local function PairPainter(theme, pair)
    local plated = PLATED[theme]
    local base = IconSpec(pair.base or pair.main)
    local name = PairName(pair)
    local picture = pair.glyph and pair.glyph() or Glyphs[base[2]](false)
    local solid = not pair.glyph and Solids[base[2]] and Solids[base[2]](false) or nil
    local accent = not pair.glyph and Accents[base[2]] and Accents[base[2]](false) or nil
    -- How large the theme draws a picture, and where.
    local fit = plated and PLATE_FIT[base[4]]
    local size = plated and plated.size(fit[3]) or PLAIN_SIZE[theme]
    local function Place(shape)
        if plated then
            return move(scale(shape, size), fit[1], fit[2])
        end
        return scale(shape, size)
    end

    local corner, cornerAccent, cornerSpec = nil, nil, nil
    if pair.corner then
        local c = pair.corner
        local at = not plated and c.plain and c.plain[theme] or c
        cornerSpec = IconSpec(c.mark)
        -- Given in the icon's own measure; the theme makes a picture smaller by `size`.
        local function Put(shape)
            return move(scale(shape, (c.by or 0.4) / size), at.x / size, at.y / size)
        end
        local glyph = Glyphs[cornerSpec[2]](true)
        corner = Put(glyph)
        cornerAccent = c.bar and Put(c.bar) or nil
        local cut = grow(cornerAccent and union(corner, cornerAccent) or corner, (c.gap or 0.09) / size)
        picture = sub(picture, cut)
        solid = solid and sub(solid, cut) or nil
    end

    local whole = Themes[theme]({ glyph = picture, hue = Hues[base[3]], plate = base[4], ink = base.ink, solid = solid,
        accent = accent, name = name, seed = Seed(name) }, false)
    if pair.glyph then
        return whole
    end

    local plate = plated and Plates[base[4]]
    local function Field(x, y)
        return plate and Cover(plate(x, y) + plated.field) or 1
    end
    -- Ink paints its scrap of paper with every picture, so a second one is laid on flat.
    local flat = plated or theme == "ink"

    if pair.corner then
        local hue = Hues[cornerSpec[3]]
        if flat then
            local body, line = PairColors(theme, hue, false, true)
            local front = Place(corner)
            local bar = cornerAccent and Place(cornerAccent)
            local barBody, barEdge = PairBar(theme, hue)
            return function(x, y)
                whole(x, y)
                local d = front(x, y)
                Over(line, Cover(d - 0.055))
                Over(body, Cover(d))
                if bar then
                    local a = bar(x, y)
                    Over(barEdge, Cover(a - 0.035))
                    Over(barBody, Cover(a))
                end
            end
        end
        local other = Themes[theme]({ glyph = corner, hue = hue, plate = "none", accent = cornerAccent, name = name,
            seed = Seed(name) }, false)
        return function(x, y)
            whole(x, y)
            other(x, y)
        end
    elseif pair.inlay then
        local glyph = Place(picture)
        local shape = Place(pair.inlay[1])
        local body, line = PairColors(theme, Hues[pair.inlay[2]], pair.inlay.ink, false)
        local width = plated and 0.045 or 0.06
        return function(x, y)
            whole(x, y)
            local inside = Cover(glyph(x, y) + 0.02) * Field(x, y)
            if inside > 0 then
                local d = shape(x, y)
                Over(line, Cover(d - width) * inside)
                Over(body, Cover(d) * inside)
            end
        end
    end
    -- over
    local hue = Hues[pair.over[2]]
    if flat then
        local body, line = PairColors(theme, hue, true, true)
        local front = Place(pair.over[1])
        return function(x, y)
            whole(x, y)
            local inside = Field(x, y)
            if inside > 0 then
                local d = front(x, y)
                Over(line, Cover(d - 0.06) * inside)
                Over(body, Cover(d) * inside)
            end
        end
    end
    local other = Themes[theme]({ glyph = pair.over[1], hue = hue, plate = "none", ink = true, name = name, seed = Seed(name) },
        false)
    return function(x, y)
        whole(x, y)
        other(x, y)
    end
end


local wanted = arg[1]
MakeDir("art")
local made = 0
for _, theme in ipairs(THEMES) do
    if not wanted or wanted == theme then
        local dir = "art/" .. theme
        MakeDir(dir)
        for _, spec in ipairs(Icons) do
            for _, small in ipairs({ false, true }) do
                local icon = { glyph = Glyphs[spec[2]](small), hue = Hues[spec[3]], plate = spec[4], ink = spec.ink,
                    solid = Solids[spec[2]] and Solids[spec[2]](small), accent = Accents[spec[2]] and Accents[spec[2]](small),
                    name = spec[1], seed = Seed(spec[1]) }
                local size = small and 32 or 64
                WriteTga(dir .. "/" .. spec[1] .. (small and "-s" or "") .. ".tga", Paint(Themes[theme](icon, small), size, SAMPLES), size)
                made = made + 1
            end
        end
        for _, pair in ipairs(Pairs) do
            WriteTga(dir .. "/" .. PairName(pair) .. ".tga", Paint(PairPainter(theme, pair), 64, SAMPLES), 64)
            made = made + 1
        end
        WriteTga(dir .. "/ring.tga", Paint(RingPainter(theme), 64, SAMPLES), 64)
        WriteTga(dir .. "/disc.tga", Paint(DiscPainter(), 32, SAMPLES), 32)
        made = made + 2
        print(("  %s: %d icons, %d pairs"):format(theme, #Icons, #Pairs))
    end
end
print(("%d files written to art/"):format(made))
