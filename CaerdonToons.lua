-- Toons.
--
-- The player's toons on this realm as the addon's saved data knows them, and what the player
-- said of them on the Toons settings page (config/Toons.lua):
--
--   A profession set aside. A toon with a profession is one to keep and to send things for:
--   its recipes keep an ingredient from the sell and the auction icon on the toon itself
--   (CaerdonIngredients), and on every other toon an ingredient or a recipe it could use has
--   the mail icon (CaerdonIngredients, CaerdonRecipe:GetOtherToonRecipeInfo). Whether the
--   toon is working on the profession at all is the player's to say: one it has at rank 1 and
--   will never raise wants every ingredient of the profession's whole list by that rule. A
--   profession set aside counts for nothing: the toon is judged as though it did not have it.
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
--   setAside = { [profession name] = true },
-- }
-- No defaults and no version: a toon has a record from the first choice made for it, and a
-- missing record or name reads as "counts". A reader checks the type at each level.

-- Every saved table that is filed by realm and toon. Forgetting a toon walks these; a new
-- table of that kind belongs in the list.
local REALM_TABLES = {
    "CaerdonProfessionData",
    "CaerdonRecipeData",
    "CaerdonRefreshData",
    "CaerdonLearnerData",
    "CaerdonLedgerData",
    "CaerdonToonData",
}

local function RealmKey()
    return CaerdonAPI and CaerdonAPI.GetRealmKey and CaerdonAPI:GetRealmKey() or nil
end

local function PlayerName()
    local name = UnitName("player")
    if type(name) ~= "string" or name == "" or name == UNKNOWNOBJECT then
        return nil
    end
    return name
end

-- A saved table's toons of this realm, or nil. Not created by a read.
local function RealmRecords(tableName)
    local realm = RealmKey()
    local saved = realm and _G[tableName]
    local records = type(saved) == "table" and saved[realm] or nil
    return type(records) == "table" and records or nil
end

local function SetAsideOf(toonName)
    local records = RealmRecords("CaerdonToonData")
    local record = records and records[toonName]
    local setAside = type(record) == "table" and record.setAside or nil
    return type(setAside) == "table" and setAside or nil
end

-- Whether a toon's profession counts: true unless the player set it aside.
function CaerdonToons:CountsProfession(toonName, professionName)
    if toonName == nil or professionName == nil then
        return true
    end
    local setAside = SetAsideOf(toonName)
    return not (setAside and setAside[professionName] == true)
end

-- The same for the toon that is played.
function CaerdonToons:CountsOwnProfession(professionName)
    return self:CountsProfession(PlayerName(), professionName)
end

-- The professions set aside for a toon, by name, sorted (for the export).
function CaerdonToons:GetSetAside(toonName)
    local names = {}
    for name, value in pairs(SetAsideOf(toonName) or {}) do
        if value == true then
            names[#names + 1] = tostring(name)
        end
    end
    table.sort(names)
    return names
end

-- The other toons of the realm that have a profession of this name set aside, sorted (for
-- the export of a recipe: the toons the rule did not ask).
function CaerdonToons:GetToonsSettingAside(professionName)
    local names = {}
    local player = PlayerName()
    for toonName, record in pairs(RealmRecords("CaerdonToonData") or {}) do
        if toonName ~= player and type(record) == "table" and type(record.setAside) == "table" and
            record.setAside[professionName] == true then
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
    if CaerdonWardrobe and CaerdonWardrobe.RefreshItems then
        CaerdonWardrobe:RefreshItems("toons", detail)
    end
end

-- The player's choice for one profession of one toon. A profession that counts again leaves
-- nothing behind: the record holds only what was set aside.
function CaerdonToons:SetProfessionCounted(toonName, professionName, counted)
    local realm = RealmKey()
    if not realm or type(toonName) ~= "string" or type(professionName) ~= "string" then
        return false
    end
    if self:CountsProfession(toonName, professionName) == (counted and true or false) then
        return false
    end
    if counted then
        local records = CaerdonToonData[realm]
        local record = records[toonName]
        record.setAside[professionName] = nil
        if next(record.setAside) == nil then
            record.setAside = nil
        end
        if next(record) == nil then
            records[toonName] = nil
        end
    else
        if type(CaerdonToonData) ~= "table" then
            CaerdonToonData = {}
        end
        if type(CaerdonToonData[realm]) ~= "table" then
            CaerdonToonData[realm] = {}
        end
        local record = CaerdonToonData[realm][toonName]
        if type(record) ~= "table" then
            record = {}
            CaerdonToonData[realm][toonName] = record
        end
        if type(record.setAside) ~= "table" then
            record.setAside = {}
        end
        record.setAside[professionName] = true
    end
    ToonsChanged(string.format("%s's %s %s", toonName, professionName, counted and "counts again" or "set aside"))
    return true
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
-- others by name:
--   { { name, isPlayer,
--       professions = { { name, rank (nil where it has none of its own), counts } ... },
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
    for _, tableName in ipairs(REALM_TABLES) do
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
            toon.professions[#toon.professions + 1] = { name = professionName, rank = rank or nil,
                counts = self:CountsProfession(name, professionName) }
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
    for _, tableName in ipairs(REALM_TABLES) do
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
