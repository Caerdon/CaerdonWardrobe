local CaerdonWardrobeConfigToons = CreateFromMixins(CaerdonWardrobeConfigPanelMixin)

local ADDON_NAME, NS = ...
local L = NS.L

-- The player's toons on this realm, as the addon's saved data knows them (CaerdonToons.lua):
-- which recipes of each of a toon's professions it keeps materials for, and a button that
-- removes what is saved about a toon.
--
-- Not on the Icons page: neither is the rule of one icon. A recipe that counts keeps its
-- ingredients from the sell and the auction icon on the toon itself and gives them the mail
-- icon on every other, and a toon that is gone is one nothing should be sent to. And not per
-- character, as the gear sets are: the choice is about one toon and is made for the others to
-- read, from whichever toon the player notices it on.
--
-- What a kept ingredient shows is here as well, at the top of the page (author decisions): its
-- profession's icon on the slot and the rows of its tooltip follow from what this page
-- chooses, and are the mark and the words of no icon the Icons page has a block for.
--
-- The page is the list: a line under the title, a row of the two switches, the default, and
-- then the toons. What a choice means is that choice's hover text and nowhere else (author
-- decision: a page is laid out for what is done on it, and what is read once is not prose
-- above the controls).

local FORGET_DIALOG = "CAERDON_WARDROBE_FORGET_TOON"

function CaerdonWardrobeConfigToons:GetTitle()
    return "Toons"
end

-- The choices of a profession's dropdown, in CaerdonToons' order, and what each means: the
-- hover text of the choice, which is the only place the page says it.
local MODE_TITLES = {
    auto = "Leveling, then its best",
    autoFavorites = "Leveling, then its favorites",
    known = "Every recipe it knows",
    all = "Every recipe, known or not",
    favorites = "Only its favorites",
    none = "Nothing",
}
local WHILE_LEVELING = "While the profession can still gain skill: every recipe that would give a point, learned or not. " ..
    "A toon that has yet to train its next rank counts as still leveling."
-- What a mode keeps beside what it names.
local ALWAYS_KEPT = "\n\nAlways kept as well: its favorites, and what a recipe it knows needs to make an ingredient of a kept one (the bolt keeps the cloth)."
local ALSO_FEEDS = "\n\nAlso kept: what a recipe it knows needs to make an ingredient of a kept one (the bolt keeps the cloth)."
local SET_FAVORITE = "Right-click a recipe in the profession window on that toon and choose Set Favorite."
local MODE_TOOLTIPS = {
    auto = WHILE_LEVELING .. "\n\nAt its highest rank, where no recipe gives one: the recipes it knows that are not gray." .. ALWAYS_KEPT,
    autoFavorites = WHILE_LEVELING .. "\n\nAt its highest rank, where no recipe gives one: only its favorites. " .. SET_FAVORITE .. ALSO_FEEDS,
    known = "Every recipe it knows, gray or not." .. ALWAYS_KEPT,
    all = "Every recipe of the profession, the ones it has not learned included.",
    favorites = "Only the recipes marked as a favorite, whatever the rank. " .. SET_FAVORITE .. ALSO_FEEDS,
    none = "For a profession the toon is not working on. It counts for nothing, on the toon itself and for your other toons: " ..
        "no ingredient is kept or mailed for it, and a recipe it could learn has no star. Such a recipe gets the mail icon where another of your toons can learn it, the sell or auction icon where none can.",
}

-- A profession's dropdown has one entry before the modes: no choice of its own, which is
-- the default's to say. Its value in the list, where a mode's is the mode.
local FOLLOWS_DEFAULT = "default"

local function DefaultChoices()
    local choices = {}
    for _, mode in ipairs(CaerdonToons:GetDefaultModes()) do
        choices[#choices + 1] = { title = MODE_TITLES[mode] or mode, value = mode, tooltip = MODE_TOOLTIPS[mode] }
    end
    return choices
end

local function DefaultTitle()
    local mode = CaerdonToons:GetDefaultMode()
    return "Default: " .. (MODE_TITLES[mode] or mode)
end

local function ModeChoices()
    local choices = { { title = DefaultTitle(), value = FOLLOWS_DEFAULT,
        tooltip = "Follows the default above the list, and changes with it." } }
    for _, mode in ipairs(CaerdonToons:GetModes()) do
        choices[#choices + 1] = { title = MODE_TITLES[mode] or mode, value = mode, tooltip = MODE_TOOLTIPS[mode] }
    end
    return choices
end

-- A favorite as the game's own link to its recipe, in the color the client gives such a link
-- in chat: the page shows the recipe's tooltip for it and hands a click to the client, as
-- for a link in chat (AddBlockList). Made from the saved recipe ID alone, so another toon's
-- favorite of a profession this toon has not is one too.
local RECIPE_LINK = "|cffffd000|Henchant:%d|h[%s]|h|r"
local function FavoriteText(favorite)
    if favorite.recipeID then
        return string.format(RECIPE_LINK, favorite.recipeID, favorite.name)
    end
    return favorite.name
end

-- The line under a profession: its favorites, which count with every choice but "Nothing".
local function FavoritesNote(toon, profession)
    if profession.mode == "none" then
        return nil
    end
    if #profession.favorites > 0 then
        local texts = {}
        for index, favorite in ipairs(profession.favorites) do
            texts[index] = FavoriteText(favorite)
        end
        return "Favorites: " .. table.concat(texts, ", ")
    end
    if not profession.favoritesRead then
        return (toon.isPlayer and "Open the " .. profession.name .. " window once" or
            "Open its " .. profession.name .. " window once on " .. toon.name) .. " to read its recipes and favorites."
    end
    if profession.mode == "favorites" then
        return "No favorites yet: right-click a recipe in " .. (toon.isPlayer and "the " or toon.name .. "'s ") ..
            profession.name .. " window and choose Set Favorite."
    end
    return nil
end

local function ForgetTooltip(toon)
    return "For a toon you deleted or no longer play. Removes everything this addon has saved about " .. toon.name ..
        " on this realm, so nothing is marked to be mailed to it.\n\n" ..
        "If you play it again it is recorded anew, with nothing chosen for its professions."
end

function CaerdonWardrobeConfigToons:Register()
    self:Init()

    self:AddTitle("Toons",
        "The recipes each toon keeps materials for. Their ingredients get no sell or auction icon on that toon, and the mail icon on your others.")

    -- The two switches first, each one question for every toon and profession: what follows
    -- is a long list, and a switch below it is not found. One row: they are looked at once.
    self:AddCheckboxRow("Kept ingredients show:", {
        { key = "showKeptIngredients", text = "Their profession's icon", tooltip = "On the toon you are playing, an ingredient it keeps for a recipe has the icon of the profession it is kept for, where it would otherwise have no icon.\n\nWhere recipes of more than one profession take it, the profession with the most. A quest's icon comes first, and so does the auction icon where you have that on every trade good.", configSection = "Icon", configValue = "ShowKeptIngredients" },
        { key = "showIngredientKeptFor", text = "Their recipe in the tooltip", tooltip = "A row in the ingredient's tooltip for each profession it is kept for: the profession's icon, a recipe's name, and how many more of that profession's recipes take it. \"Not learned\" where the toon has yet to learn the recipe.", configSection = "Tooltip", configValue = "ShowIngredientKeptFor" },
    }, { leadWidth = 140 })

    -- The default is the player's taste and not a toon's, so it is a setting like any other;
    -- CaerdonToons reads it and asks for the refresh, since the other toons' recipes are
    -- judged by it too.
    local list
    self:AddDropdown({ key = "toonsDefaultMode", text = "Default for every profession:",
        tooltip = "Every profession follows this until you choose something for it in the list. Changing it changes all of those at once, on every toon.\n\nPoint at a choice to see what it keeps.",
        configSection = "Toons", configValue = "DefaultMode", width = 210,
        onChange = function()
            CaerdonToons:OnDefaultModeChanged()
            -- Every row that follows the default names it.
            list.caerdonRefresh()
            self:UpdateHeight()
        end }, DefaultChoices())

    list = self:AddBlockList({
        key = "toonList",
        width = 250,
        icons = true,
        empty = "No toon has been recorded on this realm yet. A toon is listed once it has been played with this addon.",
        blocks = function()
            local blocks = {}
            for _, toon in ipairs(CaerdonToons:GetToons()) do
                local block = { title = toon.name .. (toon.isPlayer and "  (this toon)" or ""), toon = toon, rows = {},
                    -- The played toon's are read as the page shows.
                    tooltip = not toon.isPlayer and "Its professions and ranks as of its last session." or nil }
                for _, profession in ipairs(toon.professions) do
                    block.rows[#block.rows + 1] = {
                        text = profession.rank and string.format("%s (%d)", profession.name, profession.rank) or profession.name,
                        value = profession.choice or FOLLOWS_DEFAULT,
                        title = profession.choice and (MODE_TITLES[profession.choice] or profession.choice) or DefaultTitle(),
                        note = FavoritesNote(toon, profession),
                        profession = profession,
                        -- The profession's picture before its name: the one an ingredient
                        -- kept for it has on its slot and in its tooltip.
                        icon = profession.icon,
                        art = NS.IconThemes and NS.IconThemes:GetProfessionArt(profession.skillLine) or nil,
                    }
                end
                if #block.rows == 0 then
                    block.note = "No professions recorded."
                end
                -- Not the toon that is played: its records are in use, and it is not gone.
                if not toon.isPlayer then
                    block.button = { text = "Forget", tooltip = ForgetTooltip(toon) }
                end
                blocks[#blocks + 1] = block
            end
            return blocks
        end,
        choices = ModeChoices,
        choose = function(block, row, mode)
            -- The icons follow at once: the module asks for the refresh itself.
            CaerdonToons:SetProfessionMode(block.toon.name, row.profession.name, mode ~= FOLLOWS_DEFAULT and mode or nil)
        end,
        press = function(block)
            if not (StaticPopupDialogs and StaticPopup_Show) then
                return
            end
            if not StaticPopupDialogs[FORGET_DIALOG] then
                StaticPopupDialogs[FORGET_DIALOG] = {
                    text = "Forget everything Caerdon Wardrobe has saved about %s on this realm?\n\nIf you play the toon again it is recorded anew.",
                    button1 = "Forget",
                    button2 = CANCEL or "Cancel",
                    OnAccept = function(_, toonName)
                        CaerdonToons:Forget(toonName)
                        list.caerdonRefresh()
                        self:UpdateHeight()
                    end,
                    timeout = 0,
                    whileDead = true,
                    hideOnEscape = true,
                    preferredIndex = 3,
                }
            end
            StaticPopup_Show(FORGET_DIALOG, block.toon.name, nil, block.toon.name)
        end,
    })

    self:FinishLayout()
end

SettingsRegistrar:AddRegistrant(function() CaerdonWardrobeConfigToons:Register() end)
