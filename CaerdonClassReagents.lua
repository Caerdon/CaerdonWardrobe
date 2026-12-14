-- Class reagents.
--
-- A class spell that takes an item (a shaman's Water Breathing, Shiny Fish Scales; a mage's
-- Slow Fall, Light Feather; a rogue's Pick Lock, Thieves' Tools) makes that item one to keep
-- for a toon of the class and one to sell for every other toon. The client has no function
-- that names a spell's reagents. It says them on the spell's tooltip alone, as a line of its
-- own that begins with SPELL_REAGENTS ("Reagents: |n", then the items' names) or SPELL_TOTEMS
-- ("Tools: "), typed None and with no item ID (a WoW Forever client, 1.60.1.71346: eleven
-- classic spells, each with that line). So an item is matched to a spell by its name.
--
-- Which spells: a WoW Forever spellbook lists only the spells the toon knows, and the
-- client's spells of a level (C_SpellBook.GetCurrentLevelSpells) name nothing past level 1
-- there (a priest of level 7, the same build). So each toon writes down what its own spells
-- take, and what its class trainer's list says of the spells still to come, and the record
-- is saved for the other toons: a toon of a class keeps what any toon of that class has seen
-- a spell of the class take, on any realm (a class's spells are the same everywhere).
--
-- What comes of it (CaerdonItemMixin:GetClassReagentInfo, GetClassReagentStatus in
-- CaerdonItem.lua): an item of the client's reagent classes (Reagent, Miscellaneous /
-- Reagent) that some class's spell is seen to take is kept by a toon of that class and is
-- one to sell for every other. One no spell is seen to take is not known to be anything's,
-- and is left to the rule for what no toon has a use for (Ingredients).

local ADDON_NAME, NS = ...

CaerdonClassReagents = {}

-- Saved: CaerdonClassReagentData[realm key][toon] = {
--   class   = the class's file name ("SHAMAN"),
--   level   = the toon's level when its spells were last read,
--   spells  = { [spellID] = { name, reagents = text, tools = text } }: its known spells that
--             take something, as their tooltips said it,
--   trainer = { [name .. rank] = { name, level, reagents = text, tools = text } }: what its
--             class trainer's list said of the spells it offers, the ones still to come too,
-- }
-- text: the line with the client's prefix taken off and the colours out: the items' names.

-- How the reading is paced: so long after the world is there, and so long after the last
-- change to the spells before they are read again.
local START_DELAY = 5
local SETTLE_DELAY = 2

local function RealmKey()
    return CaerdonAPI and CaerdonAPI.GetRealmKey and CaerdonAPI:GetRealmKey() or nil
end

local function ToonName()
    return CaerdonAPI and CaerdonAPI.GetToonKey and CaerdonAPI:GetToonKey() or nil
end

local function OwnClass()
    local _, classFile = UnitClass("player")
    return classFile
end

local TRAINER_SHAPE = 2

-- This toon's record, made where there is none. nil while the client names no realm or toon.
local function OwnRecord()
    local realm, toon = RealmKey(), ToonName()
    if not realm or not toon then
        return nil
    end
    if type(CaerdonClassReagentData) ~= "table" then
        CaerdonClassReagentData = {}
    end
    if type(CaerdonClassReagentData[realm]) ~= "table" then
        CaerdonClassReagentData[realm] = {}
    end
    local record = CaerdonClassReagentData[realm][toon]
    if type(record) ~= "table" then
        record = {}
        CaerdonClassReagentData[realm][toon] = record
    end
    if type(record.spells) ~= "table" then
        record.spells = {}
    end
    -- The trainer's entries are filed by name and rank. The first readings filed them under
    -- the entry's kind ("Levitate unavailable"); those are dropped, and the next visit to the
    -- trainer files them again.
    if type(record.trainer) ~= "table" or record.trainerShape ~= TRAINER_SHAPE then
        record.trainer = {}
        record.trainerShape = TRAINER_SHAPE
    end
    return record
end

------------------------------------------------------------------------------------------
-- Reading a tooltip line
------------------------------------------------------------------------------------------

-- The line's prefixes, as the client writes them: SPELL_REAGENTS ends in "|n" and the names
-- may stand right after it; a locale may end SPELL_TOTEMS without a space. Compared as plain
-- text: neither is a format string.
local function Prefixes(globalName)
    local text = _G[globalName]
    if type(text) ~= "string" or text == "" then
        return nil
    end
    local list = { text }
    local bare = strtrim((text:gsub("|n", "")))
    if bare ~= "" and bare ~= text then
        list[#list + 1] = bare
    end
    return list
end

-- What follows the prefix, with colours and line breaks out and trimmed; nil where the
-- line does not begin with it.
local function AfterPrefix(text, prefixes)
    if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) or not prefixes then
        return nil
    end
    for _, prefix in ipairs(prefixes) do
        if text:sub(1, #prefix) == prefix then
            local rest = text:sub(#prefix + 1)
            rest = rest:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|n", " ")
            rest = strtrim(rest)
            return rest ~= "" and rest or nil
        end
    end
    return nil
end

-- What a tooltip's lines say a spell takes: reagents and tools, each as the text of its line.
local function ReadLines(data)
    if type(data) ~= "table" or type(data.lines) ~= "table" then
        return nil, nil
    end
    local reagentPrefixes, toolPrefixes = Prefixes("SPELL_REAGENTS"), Prefixes("SPELL_TOTEMS")
    local reagents, tools
    for _, line in ipairs(data.lines) do
        reagents = reagents or AfterPrefix(line.leftText, reagentPrefixes)
        tools = tools or AfterPrefix(line.leftText, toolPrefixes)
    end
    return reagents, tools
end
CaerdonClassReagents.ReadLines = ReadLines

-- Whether a line's text names the item: its name whole, with the start of the text or the
-- punctuation that parts two names before it (a comma of either width, an ideographic comma),
-- and the end, that punctuation or a count after it ("Holy Candle (2)", "Holy Candle x2").
-- So "Candle" is not named by "Holy Candle". Which of these the client writes between two
-- names is not on record: the eleven spells seen took one item each.
local function Names(text, name)
    if type(text) ~= "string" or type(name) ~= "string" or name == "" then
        return false
    end
    local start = 1
    while true do
        local from, to = text:find(name, start, true)
        if not from then
            return false
        end
        local before = text:sub(1, from - 1)
        local after = text:sub(to + 1)
        local beforeOK = before == "" or before:find(",%s*$") or before:find("，%s*$") or before:find("、%s*$")
        local afterOK = after:find("^%s*$") or after:find("^%s*[,(]") or after:find("^%s*，") or after:find("^%s*、") or
            after:find("^%s*x%d") or after:find("^%s*×")
        if beforeOK and afterOK then
            return true
        end
        start = to + 1
    end
end
CaerdonClassReagents.Names = Names

------------------------------------------------------------------------------------------
-- The other toons' records, and this toon's
------------------------------------------------------------------------------------------

-- Every record of every realm as { { realm, toon, class, record } ... }, the played toon's
-- with isPlayer. Built once a session for the other toons: their saved records do not change
-- while this one is played. This toon's own is read live.
local othersList

local function BuildOthers()
    local list = {}
    local ownRealm, ownToon = RealmKey(), ToonName()
    for realm, records in pairs(type(CaerdonClassReagentData) == "table" and CaerdonClassReagentData or {}) do
        if type(records) == "table" then
            for toon, record in pairs(records) do
                if type(record) == "table" and type(record.class) == "string" and
                    not (realm == ownRealm and toon == ownToon) then
                    list[#list + 1] = { realm = realm, toon = toon, class = record.class, record = record }
                end
            end
        end
    end
    return list
end

local function Records()
    if not othersList then
        othersList = BuildOthers()
    end
    local list = {}
    for index, entry in ipairs(othersList) do
        list[index] = entry
    end
    local realm, toon = RealmKey(), ToonName()
    local own = realm and toon and type(CaerdonClassReagentData) == "table" and type(CaerdonClassReagentData[realm]) == "table"
        and CaerdonClassReagentData[realm][toon] or nil
    if type(own) == "table" and type(own.class) == "string" then
        list[#list + 1] = { realm = realm, toon = toon, class = own.class, record = own, isPlayer = true }
    end
    return list
end

-- The player had a toon forgotten (CaerdonToons:Forget, which asks for the refresh itself).
function CaerdonClassReagents:OnToonsChanged()
    othersList = nil
end

-- Who has seen a spell take an item, with nothing judged: nil where no record names it,
-- otherwise { { class, toon, realm, isPlayer, spell = the spell's name, source = "spellbook"
-- or "trainer", level = the level the trainer asks (trainer only), kind = "reagent" or
-- "tool" } ... }, sorted by class, then toon, then spell.
--
-- The test addon's recorder keeps this function's answer and a replay puts it in its place
-- (CaerdonWardrobe_Tests/RecordKeys.lua, SEAMS): the records are saved variables, which no
-- recording of a client's answers holds.
function CaerdonClassReagents:GetRecordedClasses(itemID)
    local name = type(itemID) == "number" and C_Item.GetItemNameByID(itemID) or nil
    if type(name) ~= "string" or name == "" then
        return nil
    end
    local found = {}
    local function Add(entry, spell, source, level, text, kind)
        if Names(text, name) then
            found[#found + 1] = { class = entry.class, toon = entry.toon, realm = entry.realm, isPlayer = entry.isPlayer == true,
                spell = tostring(spell), source = source, level = level, kind = kind }
        end
    end
    for _, entry in ipairs(Records()) do
        for _, spell in pairs(type(entry.record.spells) == "table" and entry.record.spells or {}) do
            if type(spell) == "table" then
                Add(entry, spell.name, "spellbook", nil, spell.reagents, "reagent")
                Add(entry, spell.name, "spellbook", nil, spell.tools, "tool")
            end
        end
        for _, service in pairs(type(entry.record.trainer) == "table" and entry.record.trainer or {}) do
            if type(service) == "table" then
                Add(entry, service.name, "trainer", service.level, service.reagents, "reagent")
                Add(entry, service.name, "trainer", service.level, service.tools, "tool")
            end
        end
    end
    if #found == 0 then
        return nil
    end
    table.sort(found, function(a, b)
        if a.class ~= b.class then
            return a.class < b.class
        elseif a.toon ~= b.toon then
            return tostring(a.toon) < tostring(b.toon)
        end
        return a.spell < b.spell
    end)
    return found
end

-- The played toon's class, the class the records are matched with.
function CaerdonClassReagents:GetOwnClass()
    return OwnClass()
end

------------------------------------------------------------------------------------------
-- Writing down this toon's spells
------------------------------------------------------------------------------------------

-- A text that says what the record holds, to tell whether a reading changed it.
local function Signature(map)
    local keys = {}
    for key, value in pairs(map) do
        keys[#keys + 1] = string.format("%s=%s/%s", tostring(key), tostring(value.reagents), tostring(value.tools))
    end
    table.sort(keys)
    return table.concat(keys, ";")
end

local stats = { spellbookReads = 0, spellsRead = 0, trainerReads = 0, servicesRead = 0, refreshes = 0 }
local lastSpellbookSignature
local lastTrainer

local function Changed(what, detail)
    stats.refreshes = stats.refreshes + 1
    if CaerdonWardrobe and CaerdonWardrobe.RefreshItems then
        CaerdonWardrobe:RefreshItems("class reagents", what .. ": " .. detail)
    end
end

-- The spells of the toon's spellbook, the ones it knows and any the client lists as still to
-- come, read for what their tooltips say they take. The tooltips are read only when the list
-- of spells is another than at the last reading.
local function ReadSpellbook()
    local SB = C_SpellBook
    if not (SB and SB.GetNumSpellBookSkillLines and SB.GetSpellBookSkillLineInfo and SB.GetSpellBookItemInfo and
        C_TooltipInfo and C_TooltipInfo.GetSpellByID and Enum.SpellBookSpellBank) then
        return
    end
    local record = OwnRecord()
    if not record then
        return
    end
    local bank = Enum.SpellBookSpellBank.Player
    local types = Enum.SpellBookItemType
    local spellIDs = {}
    for lineIndex = 1, SB.GetNumSpellBookSkillLines() or 0 do
        local lineInfo = SB.GetSpellBookSkillLineInfo(lineIndex)
        if type(lineInfo) == "table" and not lineInfo.isGuild then
            local offset, count = lineInfo.itemIndexOffset or 0, lineInfo.numSpellBookItems or 0
            for slot = offset + 1, offset + count do
                local info = SB.GetSpellBookItemInfo(slot, bank)
                if type(info) == "table" and type(info.spellID) == "number" and types and
                    (info.itemType == types.Spell or info.itemType == types.FutureSpell) then
                    spellIDs[#spellIDs + 1] = info.spellID
                end
            end
        end
    end
    table.sort(spellIDs)
    local signature = table.concat(spellIDs, ",")
    record.class = OwnClass() or record.class
    record.level = UnitLevel("player")
    if signature == lastSpellbookSignature then
        return
    end
    lastSpellbookSignature = signature
    stats.spellbookReads = stats.spellbookReads + 1
    local before = Signature(record.spells)
    local spells = {}
    for _, spellID in ipairs(spellIDs) do
        stats.spellsRead = stats.spellsRead + 1
        local reagents, tools = ReadLines(C_TooltipInfo.GetSpellByID(spellID))
        if reagents or tools then
            local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID) or nil
            spells[spellID] = { name = name or tostring(spellID), reagents = reagents, tools = tools }
        end
    end
    record.spells = spells
    local after = Signature(spells)
    if after ~= before then
        Changed("spellbook", before == "" and "first reading" or "its spells take other items")
    end
end

-- The class trainer's list, as it is open: every spell it offers, the ones the toon has and
-- the ones still to come, by what its tooltip says it takes. A profession's trainer is not
-- the class's. What the list shows depends on its filters, so a reading adds to the record
-- and does not replace it.
local function ReadTrainer()
    if not (GetNumTrainerServices and GetTrainerServiceInfo and C_TooltipInfo and C_TooltipInfo.GetTrainerService) then
        return
    end
    if IsTradeskillTrainer and IsTradeskillTrainer() then
        return
    end
    local record = OwnRecord()
    if not record then
        return
    end
    record.class = OwnClass() or record.class
    stats.trainerReads = stats.trainerReads + 1
    local before = Signature(record.trainer)
    -- What the export shows of the last reading: the list's entries by category, how many had
    -- a line read, and the lines of one entry still to come (or the first), as the client gave
    -- them. No client has shown what a trainer's entry carries.
    local seen = { categories = {}, withLine = 0, sample = nil }
    lastTrainer = seen
    for index = 1, GetNumTrainerServices() or 0 do
        -- As Blizzard_TrainerUI reads it, in both flavors: the name, "header" / "available" /
        -- "unavailable" / "used", the texture, the level asked, the rank ("Rank 2", or none).
        local name, category, _, _, rank = GetTrainerServiceInfo(index)
        seen.categories[tostring(category)] = (seen.categories[tostring(category)] or 0) + 1
        if type(name) == "string" and category ~= "header" then
            stats.servicesRead = stats.servicesRead + 1
            local data = C_TooltipInfo.GetTrainerService(index)
            local reagents, tools = ReadLines(data)
            if reagents or tools then
                seen.withLine = seen.withLine + 1
            end
            if (not seen.sample or (category == "unavailable" and not seen.sampleIsFuture)) and type(data) == "table" then
                local lines = {}
                for lineIndex, line in ipairs(type(data.lines) == "table" and data.lines or {}) do
                    local text = line.leftText
                    lines[#lines + 1] = string.format("%d: type %s, %s", lineIndex, tostring(line.type),
                        (type(text) == "string" and not (issecretvalue and issecretvalue(text))) and text or "(no text)")
                end
                seen.sample = string.format("%s (%s, %s, level %s): %s", name, tostring(rank), tostring(category),
                    tostring(GetTrainerServiceLevelReq and GetTrainerServiceLevelReq(index)), table.concat(lines, " | "))
                seen.sampleIsFuture = category == "unavailable"
            end
            local key = name .. (type(rank) == "string" and rank ~= "" and (" " .. rank) or "")
            if reagents or tools then
                record.trainer[key] = { name = name, level = GetTrainerServiceLevelReq and GetTrainerServiceLevelReq(index) or nil,
                    reagents = reagents, tools = tools }
            end
        end
    end
    local after = Signature(record.trainer)
    if after ~= before then
        Changed("trainer", "its spells take other items")
    end
end

local spellbookTimer, trainerTimer
local function Later(which, seconds)
    if which == "spellbook" then
        if spellbookTimer then
            spellbookTimer:Cancel()
        end
        spellbookTimer = C_Timer.NewTimer(seconds, function()
            spellbookTimer = nil
            if InCombatLockdown and InCombatLockdown() then
                Later("spellbook", SETTLE_DELAY * 5)
                return
            end
            ReadSpellbook()
        end)
    else
        if trainerTimer then
            trainerTimer:Cancel()
        end
        trainerTimer = C_Timer.NewTimer(seconds, function()
            trainerTimer = nil
            ReadTrainer()
        end)
    end
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("SPELLS_CHANGED")
eventFrame:RegisterEvent("TRAINER_SHOW")
eventFrame:RegisterEvent("TRAINER_UPDATE")
local started = false
eventFrame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_ENTERING_WORLD" then
        if not started then
            started = true
            Later("spellbook", START_DELAY)
        end
    elseif event == "SPELLS_CHANGED" then
        if started then
            Later("spellbook", SETTLE_DELAY)
        end
    elseif event == "TRAINER_SHOW" or event == "TRAINER_UPDATE" then
        Later("trainer", 0.5)
    end
end)

-- For the Debug Frame export: what the readings did this session, and what is saved.
function CaerdonClassReagents:GetDebugState()
    local state = { spellbookReads = stats.spellbookReads, spellsRead = stats.spellsRead, trainerReads = stats.trainerReads,
        servicesRead = stats.servicesRead, refreshes = stats.refreshes, toons = {} }
    if lastTrainer then
        local categories = {}
        for category, count in pairs(lastTrainer.categories) do
            categories[#categories + 1] = string.format("%s %d", category, count)
        end
        table.sort(categories)
        state.lastTrainer = string.format("entries %s; %d with a reagent or tools line; one entry: %s",
            #categories > 0 and table.concat(categories, ", ") or "none", lastTrainer.withLine, tostring(lastTrainer.sample))
    end
    for _, entry in ipairs(Records()) do
        local spells, services = 0, 0
        for _ in pairs(type(entry.record.spells) == "table" and entry.record.spells or {}) do
            spells = spells + 1
        end
        for _ in pairs(type(entry.record.trainer) == "table" and entry.record.trainer or {}) do
            services = services + 1
        end
        state.toons[#state.toons + 1] = string.format("%s%s (%s, %s, level %s): %d spells of its own, %d of its trainer's list take something",
            tostring(entry.toon), entry.isPlayer and " (this toon)" or "", tostring(entry.class), tostring(entry.realm),
            tostring(entry.record.level), spells, services)
    end
    table.sort(state.toons)
    return state
end
