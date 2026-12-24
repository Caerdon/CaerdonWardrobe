-- Toons.
--
-- The player's toons on this realm as the addon's saved data knows them, and what the player
-- said of them on the Toons settings page (config/Toons.lua):
--
--   Which recipes of a profession a toon keeps materials for. A toon with a profession is
--   one to keep and to send things for: the recipes that count keep an ingredient from the
--   sell and the auction icon on the toon itself (CaerdonIngredients), and on every other
--   toon an ingredient one of them takes has the mail icon. Which recipes those are is the
--   player's to say, per toon and profession (MODES below): the ones it is leveling with and
--   then its best or its favorites, every one it knows, the whole list, its favorites alone,
--   or none. With none the profession counts for nothing: the toon is judged as though it
--   did not have it, for a recipe to learn as well (CaerdonRecipe:GetOtherToonRecipeInfo),
--   which is what a profession it has at rank 1 and will never raise needs.
--   A profession nothing was chosen for goes by the player's default, which is a setting of
--   the addon's and not a toon's (CaerdonWardrobeConfig.Toons.DefaultMode).
--
--   A toon forgotten. Everything saved by realm and toon is kept until the toon says
--   otherwise, and a toon that was deleted never does: it stays one to send things to.
--   Forgetting it removes its record from each of those tables.
--
-- The choice is about one toon and is read by all the others, so it is saved for the account
-- by realm and toon as the recordings are (not in CaerdonWardrobeCharacterConfig, which the
-- client loads for the toon that is played alone). That is also what lets it be made for a
-- toon from any other.

local ADDON_NAME, NS = ...

CaerdonToons = {}

-- Saved: CaerdonToonData[realm key][toon] = {
--   keeps = { [profession name] = the mode chosen for it },
--   setAside = { [profession name] = true }: "none" as it was saved before there were modes;
--              read, and written no more,
-- }
-- No defaults and no version: a toon has a record from the first choice made for it, and a
-- missing record or name is a profession nothing was chosen for, which goes by the player's
-- default. A reader checks the type at each level.

-- The recipes of a profession that count for a toon, in the order the page lists them. What
-- each takes in is CaerdonIngredients' (Counts there). A recipe the player marked as a
-- favorite in the game's recipe list counts with every mode but "none".
--   auto:          while the profession can gain skill, every recipe that would give a
--                  point, learned or not; at its last cap, the recipes it knows that are
--                  not gray
--   autoFavorites: the same while it can gain skill; at its last cap, its favorites alone
--   known:         every recipe it knows
--   all:           every recipe of the list, known or not
--   favorites:     its favorites alone
--   none:          none: the profession counts for nothing
local MODES = { "auto", "autoFavorites", "known", "all", "favorites", "none" }
local FIRST_MODE = MODES[1]
local IS_MODE = {}
for _, mode in ipairs(MODES) do
    IS_MODE[mode] = true
end
-- A mode there was and is no more, as what it reads as: "best" (the recipes it knows that
-- are not gray) was "auto" at the cap and left out below it only what the toon had still to
-- learn.
local WAS_MODE = { best = "auto" }

function CaerdonToons:GetModes()
    return MODES
end

-- The modes the default can be: every one but "none". A profession counts until the player
-- says of that toon that it does not.
function CaerdonToons:GetDefaultModes()
    local modes = {}
    for _, mode in ipairs(MODES) do
        if mode ~= "none" then
            modes[#modes + 1] = mode
        end
    end
    return modes
end

-- The mode of a profession nothing was chosen for: the player's setting, the first mode
-- where there is none.
function CaerdonToons:GetDefaultMode()
    local section = type(CaerdonWardrobeConfig) == "table" and CaerdonWardrobeConfig.Toons or nil
    local mode = type(section) == "table" and section.DefaultMode or nil
    mode = WAS_MODE[mode] or mode
    if IS_MODE[mode] and mode ~= "none" then
        return mode
    end
    return FIRST_MODE
end

-- Every saved table that is filed by realm and toon (the list is CaerdonAPI's, which loads
-- after this file: a new table of that kind belongs there). Forgetting a toon walks these.
local NO_TABLES = {}
local function RealmTables()
    return CaerdonAPI and CaerdonAPI.GetToonTables and CaerdonAPI:GetToonTables() or NO_TABLES
end

local function RealmKey()
    return CaerdonAPI and CaerdonAPI.GetRealmKey and CaerdonAPI:GetRealmKey() or nil
end

-- What the played toon's records are filed under (CaerdonAPI:GetToonKey: its name, both of
-- them where it has two), nil while the client has no name for it.
local function PlayerName()
    return CaerdonAPI and CaerdonAPI.GetToonKey and CaerdonAPI:GetToonKey() or nil
end

-- A saved table's toons of this realm, or nil. Not created by a read.
local function RealmRecords(tableName)
    local realm = RealmKey()
    local saved = realm and _G[tableName]
    local records = type(saved) == "table" and saved[realm] or nil
    return type(records) == "table" and records or nil
end

-- The mode chosen for a profession in a toon's record, nil where nothing was.
local function ChoiceIn(record, professionName)
    if type(record) ~= "table" then
        return nil
    end
    local keeps = record.keeps
    local mode = type(keeps) == "table" and keeps[professionName] or nil
    mode = WAS_MODE[mode] or mode
    if IS_MODE[mode] then
        return mode
    end
    if type(record.setAside) == "table" and record.setAside[professionName] == true then
        return "none"
    end
    return nil
end

local function ModeIn(record, professionName)
    return ChoiceIn(record, professionName) or CaerdonToons:GetDefaultMode()
end

-- What the player chose for a toon's profession: one of MODES, nil where nothing, which is
-- a profession that goes by the default.
function CaerdonToons:GetProfessionChoice(toonName, professionName)
    if toonName == nil or professionName == nil then
        return nil
    end
    local records = RealmRecords("CaerdonToonData")
    return ChoiceIn(records and records[toonName], professionName)
end

-- The same for the toon that is played.
function CaerdonToons:GetOwnProfessionChoice(professionName)
    return self:GetProfessionChoice(PlayerName(), professionName)
end

-- Which recipes of a toon's profession count: one of MODES, the player's default where
-- nothing was chosen for it.
function CaerdonToons:GetProfessionMode(toonName, professionName)
    return self:GetProfessionChoice(toonName, professionName) or self:GetDefaultMode()
end

-- The same for the toon that is played.
function CaerdonToons:GetOwnProfessionMode(professionName)
    return self:GetProfessionMode(PlayerName(), professionName)
end

-- Whether a toon's profession counts at all: true unless the player chose "none" for it.
function CaerdonToons:CountsProfession(toonName, professionName)
    return self:GetProfessionMode(toonName, professionName) ~= "none"
end

-- The same for the toon that is played.
function CaerdonToons:CountsOwnProfession(professionName)
    return self:CountsProfession(PlayerName(), professionName)
end

-- The professions of a record that count for nothing, by name.
local function NoneIn(record)
    local names = {}
    if type(record) == "table" then
        for _, key in ipairs({ "keeps", "setAside" }) do
            for name in pairs(type(record[key]) == "table" and record[key] or {}) do
                if ModeIn(record, name) == "none" then
                    names[name] = true
                end
            end
        end
    end
    return names
end

-- The professions that count for nothing for a toon, by name, sorted (for the export).
function CaerdonToons:GetSetAside(toonName)
    local records = RealmRecords("CaerdonToonData")
    local names = {}
    for name in pairs(NoneIn(records and records[toonName])) do
        names[#names + 1] = tostring(name)
    end
    table.sort(names)
    return names
end

-- The other toons of the realm whose profession of this name counts for nothing, sorted (for
-- the export of a recipe: the toons the rule did not ask).
function CaerdonToons:GetToonsSettingAside(professionName)
    local names = {}
    local player = PlayerName()
    for toonName, record in pairs(RealmRecords("CaerdonToonData") or {}) do
        if toonName ~= player and ModeIn(record, professionName) == "none" then
            names[#names + 1] = tostring(toonName)
        end
    end
    table.sort(names)
    return names
end

-- What was made from the other toons' records is made again, and every icon is judged anew.
local function ToonsChanged(detail)
    if CaerdonIngredients and CaerdonIngredients.OnToonsChanged then
        CaerdonIngredients:OnToonsChanged()
    end
    if CaerdonLearners and CaerdonLearners.OnToonsChanged then
        CaerdonLearners:OnToonsChanged()
    end
    if CaerdonClassReagents and CaerdonClassReagents.OnToonsChanged then
        CaerdonClassReagents:OnToonsChanged()
    end
    if CaerdonWardrobe and CaerdonWardrobe.RefreshItems then
        CaerdonWardrobe:RefreshItems("toons", detail)
    end
end

-- The player changed the default (the Toons page wrote the setting): every profession
-- nothing was chosen for is another mode's now.
function CaerdonToons:OnDefaultModeChanged()
    ToonsChanged("default: " .. self:GetDefaultMode())
end

-- The player's choice for one profession of one toon; nil for none, which is the default's
-- to say and leaves nothing behind: the record holds only what was chosen.
function CaerdonToons:SetProfessionMode(toonName, professionName, mode)
    local realm = RealmKey()
    if not realm or type(toonName) ~= "string" or type(professionName) ~= "string" or
        (mode ~= nil and not IS_MODE[mode]) then
        return false
    end
    if self:GetProfessionChoice(toonName, professionName) == mode then
        return false
    end
    if type(CaerdonToonData) ~= "table" then
        CaerdonToonData = {}
    end
    if type(CaerdonToonData[realm]) ~= "table" then
        CaerdonToonData[realm] = {}
    end
    local records = CaerdonToonData[realm]
    local record = records[toonName]
    if type(record) ~= "table" then
        record = {}
        records[toonName] = record
    end
    -- What was saved before there were modes is taken over by the first choice after.
    if type(record.setAside) == "table" then
        record.setAside[professionName] = nil
        if next(record.setAside) == nil then
            record.setAside = nil
        end
    end
    if type(record.keeps) ~= "table" then
        record.keeps = {}
    end
    record.keeps[professionName] = mode
    if next(record.keeps) == nil then
        record.keeps = nil
    end
    if next(record) == nil then
        records[toonName] = nil
    end
    ToonsChanged(string.format("%s's %s: %s", toonName, professionName, mode or "the default"))
    return true
end

-- A toon's favorites of a profession as its recording has them: each with its name and its
-- recipe ID (the spell that makes it, which is what a link to it is made of), by name, and
-- whether that recording says which they are at all (one made before favorites were read
-- does not, and neither does a profession never opened).
local function RecordedFavorites(recordings, toonName, professionName)
    local toonData = recordings[toonName]
    local recorded = type(toonData) == "table" and type(toonData.recipes) == "table" and toonData.recipes[professionName]
    if type(recorded) ~= "table" or type(recorded.recipes) ~= "table" then
        return {}, false
    end
    local favorites = {}
    for recipeID, recipe in pairs(recorded.recipes) do
        if type(recipe) == "table" and recipe.favorite == true and recipe.name then
            favorites[#favorites + 1] = { name = tostring(recipe.name),
                recipeID = type(recipeID) == "number" and recipeID or nil }
        end
    end
    table.sort(favorites, function(a, b)
        if a.name ~= b.name then
            return a.name < b.name
        end
        return (a.recipeID or 0) < (b.recipeID or 0)
    end)
    return favorites, type(recorded.version) == "number" and recorded.version >= 2
end

-- Which profession a saved name is: its skill line, the number the game has for it whatever
-- language the name is in. A toon's records are filed by the name alone, so it is read from
-- what was saved with them, the recording first (the base profession's line) and then the
-- saved rank's own line; a profession with neither is looked up by the name the client has
-- for each profession the icon themes know (NS.IconThemes:GetProfessionLines). nil where
-- none of them says. For a profession's picture on the Toons page; nothing is judged by it.
local lineByClientName
local function ProfessionLine(professionName, recordedEntry, savedEntry)
    local line = type(recordedEntry) == "table" and recordedEntry.skillLine or nil
    if type(line) ~= "number" and type(savedEntry) == "table" then
        line = savedEntry.skillLineID
    end
    if type(line) == "number" then
        return line
    end
    if not lineByClientName then
        lineByClientName = {}
        local nameOf = C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillDisplayName
        if nameOf and NS.IconThemes and NS.IconThemes.GetProfessionLines then
            for _, skillLine in ipairs(NS.IconThemes:GetProfessionLines()) do
                local name = nameOf(skillLine)
                if type(name) == "string" and name ~= "" then
                    lineByClientName[name] = skillLine
                end
            end
        end
    end
    return lineByClientName[professionName]
end

-- The game's icon of a profession by its skill line, as its profession window has it; nil
-- where the line is not known or the client has none for it.
local function ProfessionIcon(skillLine)
    if not (skillLine and C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillTexture) then
        return nil
    end
    local icon = C_TradeSkillUI.GetTradeSkillTexture(skillLine)
    return icon ~= nil and icon ~= 0 and icon ~= "" and icon or nil
end

-- A toon's professions by its saved ranks: { [name] = rank, or false where the profession is
-- several skill lines and has no rank of its own (retail) }. One the toon dropped reads 0 on
-- every line and is left out.
local function SavedProfessions(toonProfessions)
    local found = {}
    if type(toonProfessions) ~= "table" then
        return found
    end
    for name, entry in pairs(toonProfessions) do
        if type(name) == "string" and type(entry) == "table" then
            local own = type(entry.skillLevel) == "number" and entry.skillLevel or 0
            local sameName, highest = 0, 0
            for childName, child in pairs(type(entry.childSkillLines) == "table" and entry.childSkillLines or {}) do
                local level = type(child) == "table" and type(child.skillLevel) == "number" and child.skillLevel or 0
                highest = math.max(highest, level)
                if childName == name then
                    sameName = level
                end
            end
            local rank = math.max(own, sameName)
            if rank > 0 then
                found[name] = rank
            elseif highest > 0 then
                found[name] = false
            end
        end
    end
    return found
end

-- Every toon of the realm that some saved table has a record of, the played one first, the
-- others by name (name: what its records are filed under and what it is called, both names
-- where it has two):
--   { { name, isPlayer,
--       professions = { { name, rank (nil where it has none of its own), mode, counts,
--                         skillLine = which profession it is, icon = the game's icon of it
--                         (nil where what was saved does not say which it is),
--                         choice = the mode chosen for it, nil where it goes by the default,
--                         favorites = { { name, recipeID } ... }, favoritesRead = its
--                         recording says which recipes are favorites } ... },
--       saved = how many of the saved tables hold a record of it } ... }
-- A profession is one the toon's saved ranks name, or one it has a recording of and no saved
-- rank at all (the ingredient rule reads such a recording by the rank it was made at).
function CaerdonToons:GetToons()
    local player = PlayerName()
    local byName = {}
    local function Toon(name)
        local toon = byName[name]
        if not toon then
            toon = { name = name, isPlayer = name == player, professions = {}, saved = 0 }
            byName[name] = toon
        end
        return toon
    end
    for _, tableName in ipairs(RealmTables()) do
        for toonName, record in pairs(RealmRecords(tableName) or {}) do
            if type(toonName) == "string" and type(record) == "table" then
                local toon = Toon(toonName)
                toon.saved = toon.saved + 1
            end
        end
    end
    if player then
        Toon(player)
    end

    local ranks = RealmRecords("CaerdonProfessionData") or {}
    local recordings = RealmRecords("CaerdonRecipeData") or {}
    for name, toon in pairs(byName) do
        local professions = SavedProfessions(ranks[name])
        local recorded = type(recordings[name]) == "table" and recordings[name].recipes or nil
        if type(recorded) == "table" and type(ranks[name]) ~= "table" then
            for professionName, entry in pairs(recorded) do
                if type(professionName) == "string" and type(entry) == "table" and
                    type(entry.rank) == "number" and entry.rank > 0 then
                    professions[professionName] = entry.rank
                end
            end
        end
        for professionName, rank in pairs(professions) do
            local favorites, favoritesRead = RecordedFavorites(recordings, name, professionName)
            local choice = self:GetProfessionChoice(name, professionName)
            local mode = choice or self:GetDefaultMode()
            local skillLine = ProfessionLine(professionName, type(recorded) == "table" and recorded[professionName] or nil,
                type(ranks[name]) == "table" and ranks[name][professionName] or nil)
            toon.professions[#toon.professions + 1] = { name = professionName, rank = rank or nil,
                mode = mode, choice = choice, counts = mode ~= "none", favorites = favorites, favoritesRead = favoritesRead,
                skillLine = skillLine, icon = ProfessionIcon(skillLine) }
        end
        table.sort(toon.professions, function(a, b) return a.name < b.name end)
    end

    local toons = {}
    for _, toon in pairs(byName) do
        toons[#toons + 1] = toon
    end
    table.sort(toons, function(a, b)
        if a.isPlayer ~= b.isPlayer then
            return a.isPlayer
        end
        return a.name < b.name
    end)
    return toons
end

-- Removes everything saved about a toon of this realm: its ranks and recipes, what it said it
-- can learn, what it was last seen holding, and the choices made for it here. Not the toon
-- that is played: its records are in use, and would be made again at once.
-- A mail one of the other toons has on its way from it stays noted with that toon.
-- Returns how many saved tables held a record of it.
function CaerdonToons:Forget(toonName)
    local realm = RealmKey()
    if not realm or type(toonName) ~= "string" or toonName == PlayerName() then
        return 0
    end
    local removed = 0
    for _, tableName in ipairs(RealmTables()) do
        local records = RealmRecords(tableName)
        if records and records[toonName] ~= nil then
            records[toonName] = nil
            removed = removed + 1
        end
    end
    if removed > 0 then
        ToonsChanged(string.format("%s forgotten (%d records)", toonName, removed))
    end
    return removed
end
