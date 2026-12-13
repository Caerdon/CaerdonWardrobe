local ADDON_NAME, NS = ...

-- The icon themes (NS.IconThemes): which pictures the addon's icons are.
--
-- "Classic" is the game's own art, as the addon has always drawn it: the store's ring icons,
-- the grey gear, the envelope, the arrow on its ring. Nothing here has a part in it: with
-- Classic chosen GetActive answers nil and the drawing code takes its old path, call by call.
--
-- Any other theme is a set of pictures of the addon's own (art/<theme>/, made by
-- tools/icons/make.lua). Each has the same pictures under the same names, so a theme is a
-- folder and nothing else:
--   <name>.tga     the icon of a status on a button
--   <name>-s.tga   its small form: the mark on another icon's corner, a row's icon in a
--                  tooltip
--   prof<Name>     a profession's picture, large and small as the others: what an ingredient
--                  kept for a recipe has (GetProfessionArt)
--   pair-<main>-<mark>.tga
--                  an icon that says two things, as one picture, where the themes have one
--                  for the two (PAIRS): the icon <main> with what would otherwise be the
--                  small mark <mark> on its corner. Large only: it is the icon on a button.
--   ring.tga       the ring the game's picture of a profession stands in where the theme has
--                  none for it (a profession the addon does not know), disc.tga the disc
--                  under it
-- Where a status is drawn, how large and whether it moves is the core's and the same in every
-- theme (STATUS_ICONS in CaerdonWardrobe.lua); only the picture changes.
--
-- The setting is Icon.Theme. A value that names no theme (a theme that was taken out again,
-- a hand-edited file) is Classic.

local Themes = {}
NS.IconThemes = Themes

local ART = "Interface\\AddOns\\" .. ADDON_NAME .. "\\art\\"

-- In the order the settings list them. The first is the default.
local LIST = {
    { key = "classic", name = "Classic",
        tooltip = "The game's own art, as this addon has always drawn it." },
    { key = "emblem", name = "Emblem",
        tooltip = "A plate in the icon's colour with the picture on it in white. The plate's shape says what kind of thing it is about: a circle is something to learn, a shield is gear, a scroll a quest, a square something to do with the item." },
    { key = "sticker", name = "Sticker",
        tooltip = "The picture itself in the icon's colour, cut out with a white edge." },
    { key = "rune", name = "Rune",
        tooltip = "A dark stone with the picture lit in the icon's colour, the stone shaped as Emblem's plates are. The quietest of them on a busy item." },
    { key = "neon", name = "Neon",
        tooltip = "The picture's outline as a tube of light, with its glow." },
    { key = "ink", name = "Ink",
        tooltip = "Drawn by hand on a scrap of paper: a line of ink, and the colour washed in with a brush." },
    { key = "minted", name = "Minted",
        tooltip = "A coin struck in metal of the icon's colour, the picture standing up from it. The coin is shaped as Emblem's plates are." },
    { key = "jelly", name = "Jelly",
        tooltip = "The picture swollen and wet like a sweet, with a hard shine." },
    { key = "contrast", name = "High Contrast",
        tooltip = "The picture in white on a black plate, flat, with a bright rim: the strongest light against dark, on any item. The plate is shaped as Emblem's are, and nothing is told by colour alone." },
}

-- Every picture a theme has (each as <name>.tga and <name>-s.tga).
local ART_NAMES = {
    "own", "ownPlus", "other", "otherPlus", "otherSpec", "otherSpecPlus", "otherNoLoot", "otherPlusNoLoot",
    "lowSkill", "lowSkillPlus", "transformCatalyst", "transformUpgrade", "housing", "oldexpansion",
    "upgrade", "upgradePawn", "upgradeOtherSpec", "equal", "gearSet", "train",
    "quest", "send", "sellable", "auction", "openable", "locked", "readable", "refundable",
    "canCombine", "readyToCombine", "firstCraft", "waiting", "rule", "has", "unknown",
    "profAlchemy", "profBlacksmithing", "profEnchanting", "profEngineering", "profHerbalism", "profInscription",
    "profJewelcrafting", "profLeatherworking", "profMining", "profSkinning", "profTailoring", "profCooking",
    "profFishing", "profFirstAid", "profArchaeology",
}

-- The pairs the themes have one picture for: the main icon's picture, then the marks. Each
-- was drawn for itself (tools/icons/make.lua, Pairs), so a pair that is not here keeps the
-- small mark on its icon's corner. By a star the second picture stands whole on the star's
-- lower right point; an upgrade's arrow is on a gear set's tunic; a quest's item that can be
-- read, sold or put up for auction is the book, the coins, the gavel with the quest's mark
-- in it; the Catalyst's arrows go around the upgrade track's steps.
local STAR_MARKS = { "upgrade", "upgradePawn", "upgradeOtherSpec", "lowSkill" }
local PAIRS = {
    own = { "upgrade", "upgradePawn", "upgradeOtherSpec", "lowSkill", "quest", "firstCraft" },
    other = { "upgrade", "upgradePawn", "upgradeOtherSpec", "lowSkill", "firstCraft" },
    -- An upgrade on another loot spec's piece is always another spec's.
    otherSpec = { "upgradeOtherSpec", "lowSkill" },
    otherNoLoot = STAR_MARKS,
    ownPlus = STAR_MARKS,
    otherPlus = STAR_MARKS,
    otherSpecPlus = { "upgradeOtherSpec", "lowSkill" },
    otherPlusNoLoot = STAR_MARKS,
    gearSet = { "upgrade", "upgradePawn" },
    quest = { "readable", "sellable", "auction" },
    transformUpgrade = { "transformCatalyst" },
}

-- The picture of each profession, by its skill line: the number the game has for it in both
-- clients, whatever language its name is in (GetProfessionInfo's seventh value).
local PROFESSION_ART = {
    [171] = "profAlchemy", [164] = "profBlacksmithing", [333] = "profEnchanting", [202] = "profEngineering",
    [182] = "profHerbalism", [773] = "profInscription", [755] = "profJewelcrafting", [165] = "profLeatherworking",
    [186] = "profMining", [393] = "profSkinning", [197] = "profTailoring", [185] = "profCooking",
    [356] = "profFishing", [129] = "profFirstAid", [794] = "profArchaeology",
}

-- The picture of each status that has an entry in the core's table of icons, where its name
-- is not the status's own.
local STATUS_ART = {
    needForProfession = "own",
    upgradeNonEquipment = "upgrade",
    auctionGoods = "auction",
}

-- The picture of each kind of row a tooltip has (ROW_ICONS in features/Tooltip.lua), where
-- its name is not the kind's own.
local ROW_ART = {
    later = "lowSkill",
}

local themes = {}
for _, entry in ipairs(LIST) do
    if entry.key ~= "classic" then
        local folder = ART .. entry.key .. "\\"
        local theme = { key = entry.key, name = entry.name, big = {}, small = {}, ring = folder .. "ring.tga",
            disc = folder .. "disc.tga" }
        for _, name in ipairs(ART_NAMES) do
            theme.big[name] = folder .. name .. ".tga"
            theme.small[name] = folder .. name .. "-s.tga"
        end
        theme.pair = {}
        for main, marks in pairs(PAIRS) do
            theme.pair[main] = {}
            for _, mark in ipairs(marks) do
                theme.pair[main][mark] = folder .. "pair-" .. main .. "-" .. mark .. ".tga"
            end
        end
        -- A status's picture: its own name's, or the one it shares.
        theme.status = setmetatable({}, { __index = function(_, status)
            return theme.big[STATUS_ART[status] or status]
        end })
        -- A profession's picture by its skill line, large and small; nil for one the themes
        -- have no picture of.
        theme.profession = setmetatable({}, { __index = function(_, skillLine)
            return theme.big[PROFESSION_ART[skillLine]]
        end })
        theme.professionSmall = setmetatable({}, { __index = function(_, skillLine)
            return theme.small[PROFESSION_ART[skillLine]]
        end })
        themes[entry.key] = theme
    end
end

-- The key of the theme the player chose.
function Themes:GetKey()
    local key = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Icon and CaerdonWardrobeConfig.Icon.Theme
    if key and themes[key] then
        return key
    end
    return "classic"
end

-- The theme the player chose, or nil with Classic: the game's art, which the drawing code
-- has itself.
--   key, name
--   big[name], small[name]   a picture's file, large and small
--   pair[main][mark]         the one picture of an icon and a mark, where there is one
--   status[status]           the large picture of a status
--   profession[skill line], professionSmall[skill line]
--                            a profession's picture, nil where the theme has none
--   ring, disc               the ring the game's picture of such a profession stands in, and
--                            its disc
function Themes:GetActive()
    local key = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Icon and CaerdonWardrobeConfig.Icon.Theme
    return key and themes[key] or nil
end

function Themes:Get(key)
    return themes[key]
end

-- Who draws icons outside the buttons (a settings page's headings) asks to be told when the
-- player picks another theme; the settings tell (Changed). The buttons follow by the refresh
-- the settings ask for.
local listeners = {}
function Themes:OnChange(listener)
    listeners[#listeners + 1] = listener
end
function Themes:Changed()
    for _, listener in ipairs(listeners) do
        local ok, problem = pcall(listener)
        if not ok then
            geterrorhandler()(problem)
        end
    end
end

-- The themes for the settings: { key, name, tooltip } each, Classic first.
function Themes:GetList()
    return LIST
end

-- For the harness: every picture's name, and where the files are from the addon's folder.
function Themes:GetArtNames()
    return ART_NAMES
end

-- Every pair that has one picture: { main = { mark, ... } }.
function Themes:GetPairs()
    return PAIRS
end

-- The name of a status's picture.
function Themes:GetStatusArt(status)
    return STATUS_ART[status] or status
end

-- The one picture of an icon with a mark, in the theme the player chose; nil with Classic and
-- for two that have none.
--   main, mark   the names of their pictures
function Themes:GetPair(main, mark)
    local theme = self:GetActive()
    local marks = theme and main and theme.pair[main]
    return marks and mark and marks[mark] or nil
end

-- The upgrade's picture: Pawn's and another spec's have their own colour.
--   kind   nil, "pawn" or "otherSpec"
function Themes:GetUpgradeArt(kind)
    return (kind == "otherSpec" and "upgradeOtherSpec") or (kind == "pawn" and "upgradePawn") or "upgrade"
end

-- The picture of a piece kept for a look: by the Catalyst, or by its upgrade track.
function Themes:GetTransformArt(route)
    return route == "upgrade" and "transformUpgrade" or "transformCatalyst"
end

-- The name of a profession's picture by its skill line, nil for one the themes have none of.
function Themes:GetProfessionArt(skillLine)
    return skillLine and PROFESSION_ART[skillLine] or nil
end

-- The skill lines of the professions the themes have a picture of, in order: the
-- professions of both clients, for who has to find one by the name the client gives it.
function Themes:GetProfessionLines()
    local lines = {}
    for skillLine in pairs(PROFESSION_ART) do
        lines[#lines + 1] = skillLine
    end
    table.sort(lines)
    return lines
end

-- A picture as text for a line, with no space after it; nil with Classic or for a picture
-- the themes do not have. The whole of the file is named as the part to show: a host that
-- repaints a tooltip's lines cuts the rim off an inline picture that names no part (Daylight
-- UI's cards, for the border the game's icons have), and a theme's picture fills its file.
--   kind   a picture's name, or a kind of tooltip row
function Themes:GetInline(kind, size)
    local theme = self:GetActive()
    local file = theme and kind and theme.small[ROW_ART[kind] or kind]
    if not file then
        return nil
    end
    return string.format("|T%s:%d:%d:0:0:32:32:0:32:0:32|t", file, size or 0, size or 0)
end
