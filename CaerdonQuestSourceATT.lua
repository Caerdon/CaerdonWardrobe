-- AllTheThings as a source of quest data, beside QuestieDB (CaerdonQuestItems.lua).
--
-- One reading here is no quest's: whether AllTheThings lists an item among what vendors
-- everywhere in the world sell (IsCommonVendorItem, for CaerdonVendorGoods.lua). It is here because this
-- is the file that reads AllTheThings, with its protections and its word on being ready.
--
-- AllTheThings holds every quest it lists as a table in its own database, with what the quest
-- takes and what it asks of a character, for retail and for WoW Forever alike. It is read while
-- it is loaded, through the functions on its global table; nothing of it is copied. Those are
-- its own internals and no promised interface, so every read is protected and a function that
-- is gone leaves the source "unsupported" (the export's [Quest Value] says which state it is in).
--
-- It judges a quest by itself: retail has no other source of quest data, and a WoW Forever
-- player may have AllTheThings and no QuestieDB. So every rule the quest module has for a
-- QuestieDB quest is read here from AllTheThings' own data first, in the form it has it, and
-- as its own code reads it (its src/Classes/Quests.lua and src/Modules/Filter.lua). What the
-- other source has is asked for last, and only for what AllTheThings has no word on
-- (Source:Blocker's fill, which says what it used).
--
-- Where an item's quests are found:
--   "itemIDAsCost"  a quest's cost ({"i", itemID, count}: handed in at the turn-in), and the
--                   items that start a quest (providers of type "i", qss)
--   "qItemID"       a quest's items (qis: what it hands over and what is delivered for
--                   it, with nothing that tells the one from the other), and qss again
--   a quest's objective (key "objectiveID", WoW Forever's data) is found by its item, and its
--   parent is the quest
--
-- What is asked of the toon, and where AllTheThings has it:
--   who can take it      races, r (faction), c (classes), requireSkill, lvl: the quest's own,
--                        or those of the headers above it, which is how AllTheThings' own
--                        filter reads them (a quest listed inside a quest, a battleground's
--                        or a dungeon's level)
--   whether it is there  u (2: removed from the game) and e (an event's), from the headers too;
--                        and the client's own word, which refuses the data of a quest that
--                        is not in the game now (Source:Blocker, as for QuestieDB's quests)
--   again and again      repeatable, isDaily, isWeekly, isMonthly, isYearly, isWorldQuest
--   quests before it     sourceQuests / sqreq
--   quests that end it   altQuests (one of them done), lc (its lock criteria: a quest done, a
--                        spell known, a standing reached, ...), a breadcrumb's nextQuests, and
--                        the quest it is listed inside (offered while that one is in progress)
--   what starts it       qgs (who gives it; where it is turned in on a quest with qss),
--                        providers, qss: a quest only an item starts is one to come once the
--                        toon has that item
--   reputation           minReputation, maxReputation, handed to the quest module, which
--                        compares them with where the toon stands (GetReputationMarks)
-- It has no level of the quest itself (the client's to say) and nothing that tells an item a
-- quest hands over from one it takes. Fields are read raw where the quest's own are meant: a
-- missing field goes through AllTheThings' class code, and "name" asks the client to load it.

local ADDON_NAME, NS = ...

local Source = {
    readySeen = false,   -- AllTheThings said it is ready (its OnReady) while this was listening
    listening = false,
    lastState = "unchecked",
    lastError = nil,
    asked = 0,           -- items asked about since the caches were last dropped
    named = 0,           -- quests it named for them
}
NS.QuestSourceATT = Source

-- questID -> quest table, or false for a quest AllTheThings does not have.
local questGroups = {}

-- itemID -> the quests among what AllTheThings lists under the item, each { quest, takes,
-- starts }. Kept until AllTheThings says again that it is ready, and not dropped with the
-- rest at a refresh: what is listed under an item is its data as it was built, and an item
-- that pays for thousands of things (Mark of Honor: about 9,900 in the retail data) is walked
-- once for it and not at every refresh. Whether a quest is hidden is asked at each call.
local itemQuests = {}
local itemQuestsOf   -- the app they were read from
-- questID -> { itemID -> how many of the item what the quest takes is made of at the least,
-- or false } (GetMadeCount). Kept as itemQuests is.
local madeCounts = {}
local NO_QUESTS = {}

-- Why a quest the client refuses the data of is kept out (the same words in
-- CaerdonQuestItems.lua, for a quest judged from QuestieDB).
local NOT_IN_GAME = "not in the game now"

local UNOBTAINABLE_NEVER_IMPLEMENTED = 1
local UNOBTAINABLE_REMOVED = 2
local FACTION_BY_R = { [1] = "Horde", [2] = "Alliance" }

-- The functions read here. One of them missing means another AllTheThings than this was
-- written for.
local NEEDED = { "GetRawField", "GetRawFieldContainer", "GetRelativeValue" }

local function App()
    local app = _G.AllTheThings
    if type(app) ~= "table" then
        return nil, "missing"
    end
    for _, name in ipairs(NEEDED) do
        if type(app[name]) ~= "function" then
            return nil, "unsupported"
        end
    end
    return app
end

-- AllTheThings builds its data at login, in one go or over many frames (its own setting), and
-- tells the handlers that were registered before it was through. A handler added later is
-- never called, so the data being there is the other sign.
local function Listen(app)
    if Source.listening then
        return
    end
    Source.listening = true
    if type(app.AddEventHandler) == "function" then
        pcall(app.AddEventHandler, "OnReady", function()
            Source.readySeen = true
            wipe(questGroups)
            wipe(itemQuests)
            wipe(madeCounts)
            if Source.OnReady then
                Source.OnReady()
            end
        end)
    end
end

-- The app when its quest data can be read, or nil and why not.
local function Resolve()
    local app, reason = App()
    if not app then
        Source.lastState = reason
        return nil, reason
    end
    Listen(app)
    local ok, quests = pcall(app.GetRawFieldContainer, "questID")
    if not ok then
        Source.lastState, Source.lastError = "failed", tostring(quests)
        return nil, "failed"
    end
    if type(quests) ~= "table" or next(quests) == nil then
        Source.lastState = "not ready"
        return nil, "not ready"
    end
    Source.lastState = "ready"
    return app
end

local function IsQuestGroup(group)
    return type(group) == "table" and rawget(group, "questID") ~= nil and group.key == "questID"
end

-- A copy of a quest in one of AllTheThings' hidden lists is not the quest as it is offered:
-- its hidden triggers, what it has not sorted, and what was never in the game.
local function IsHidden(app, group)
    local Relative = app.GetRelativeValue
    return Relative(group, "_hqt") ~= nil or Relative(group, "_unsorted") ~= nil or
        Relative(group, "u") == UNOBTAINABLE_NEVER_IMPLEMENTED
end

local function ListHas(list, wanted)
    if type(list) ~= "table" then
        return false
    end
    for _, value in pairs(list) do
        if value == wanted then
            return true
        end
    end
    return false
end

-- { { kind, id, ... }, ... }
local function PairsHave(list, kind, wanted)
    if type(list) ~= "table" then
        return false
    end
    for _, entry in pairs(list) do
        if type(entry) == "table" and entry[1] == kind and entry[2] == wanted then
            return true
        end
    end
    return false
end

local function QuestGroup(app, questID)
    local known = questGroups[questID]
    if known ~= nil then
        return known or nil
    end
    local found = false
    local groups = app.GetRawField("questID", questID)
    if type(groups) == "table" then
        for _, group in ipairs(groups) do
            if IsQuestGroup(group) and rawget(group, "questID") == questID and not IsHidden(app, group) then
                found = group
                break
            end
        end
    end
    questGroups[questID] = found
    return found or nil
end

-- The quests among everything AllTheThings lists under an item, with what each has to do
-- with it: walked once, and kept (itemQuests).
local function QuestsListedFor(app, itemID)
    if itemQuestsOf ~= app then
        wipe(itemQuests)
        itemQuestsOf = app
    end
    local listed = itemQuests[itemID]
    if listed then
        return listed
    end
    listed = NO_QUESTS
    for _, field in ipairs({ "itemIDAsCost", "qItemID" }) do
        local groups = app.GetRawField(field, itemID)
        if type(groups) == "table" then
            for _, group in ipairs(groups) do
                local quest, viaObjective = group, false
                if type(group) == "table" and not IsQuestGroup(group) and group.key == "objectiveID" then
                    quest, viaObjective = rawget(group, "parent"), true
                end
                if IsQuestGroup(quest) then
                    local asCost = PairsHave(rawget(quest, "cost"), "i", itemID)
                    local takes = viaObjective or asCost or ListHas(rawget(quest, "qis"), itemID)
                    local starts = not viaObjective and (PairsHave(rawget(quest, "providers"), "i", itemID) or
                        ListHas(rawget(quest, "qss"), itemID))
                    if takes or starts then
                        if listed == NO_QUESTS then
                            listed = {}
                        end
                        -- What the item is to the quest, as far as the data says: an
                        -- objective's, handed in at the turn-in, or one of the quest's
                        -- items, which is handed over or delivered and not said which.
                        listed[#listed + 1] = { quest = quest, takes = takes, starts = starts,
                            role = takes and (viaObjective and "objective" or asCost and "turned in" or "quest item") or nil }
                    end
                end
            end
        end
    end
    itemQuests[itemID] = listed
    return listed
end

-- The quests AllTheThings names for an item: those that take it (questID -> what it is to
-- the quest: "objective", "turned in", "quest item", or several of them) and those it starts
-- (questID -> true). nil for either when there are none, and for both while AllTheThings is
-- not there or not ready.
-- Whether its quest data can be read now.
function Source:IsReady()
    return (Resolve()) ~= nil
end

function Source:GetItemQuests(itemID)
    local app = Resolve()
    if not app or type(itemID) ~= "number" then
        return nil, nil
    end

    local takes, starts
    local ok, problem = pcall(function()
        for _, listed in ipairs(QuestsListedFor(app, itemID)) do
            if not IsHidden(app, listed.quest) then
                local questID = rawget(listed.quest, "questID")
                if listed.takes then
                    takes = takes or {}
                    local had = takes[questID]
                    if not had then
                        takes[questID] = listed.role
                    elseif not had:find(listed.role, 1, true) then
                        takes[questID] = had .. ", " .. listed.role
                    end
                end
                if listed.starts then
                    starts = starts or {}
                    starts[questID] = true
                end
            end
        end
    end)
    if not ok then
        Source.lastState, Source.lastError = "failed", tostring(problem)
        return nil, nil
    end

    Source.asked = Source.asked + 1
    for _ in pairs(takes or {}) do
        Source.named = Source.named + 1
    end
    return takes, starts
end

-- How many of an item a quest takes at its turn-in: the count of the quest's cost
-- ({ "i", itemID, count }). nil where AllTheThings does not list the item as that quest's
-- cost, or with no count: an item a quest has collected (qis, an objective's provider) has
-- none in its data.
function Source:GetCostCount(questID, itemID)
    local app = Resolve()
    if not app or type(itemID) ~= "number" or type(questID) ~= "number" then
        return nil
    end
    local count
    local ok = pcall(function()
        for _, listed in ipairs(QuestsListedFor(app, itemID)) do
            if count == nil and rawget(listed.quest, "questID") == questID and not IsHidden(app, listed.quest) then
                local cost = rawget(listed.quest, "cost")
                for _, entry in pairs(type(cost) == "table" and cost or {}) do
                    if type(entry) == "table" and entry[1] == "i" and entry[2] == itemID and
                        type(entry[3]) == "number" and entry[3] > 0 then
                        count = entry[3]
                        break
                    end
                end
            end
        end
    end)
    return ok and count or nil
end

-- How many of an item go at the least into what a quest takes, where the item is not handed
-- in itself but is what the handed-in item is made of. A quest takes ten Morrowgrain; the
-- Morrowgrain is listed inside a casing, inside a pouch whose own cost is two Un'Goro Soil
-- ({ "i", itemID, 2 }): twenty soil at the least. "At the least" because a making is taken to
-- give one of the item, every time: the data has neither how many come of one nor how often
-- (the casing may hold another herb).
--
-- For each item of the quest's cost: among the places AllTheThings lists that item, the least
-- count of `itemID` in the cost of the item's own group or of a group no more than MADE_DEPTH
-- above it, times the count the quest takes. nil where nothing of the quest's cost is made of
-- the item. Kept like what is listed under an item (it is the data as it was built).
local MADE_DEPTH = 3

local function MadeOf(app, madeID, itemID)
    local least
    local groups = app.GetRawField("itemID", madeID)
    for _, group in ipairs(type(groups) == "table" and groups or {}) do
        local above, depth = group, 0
        while type(above) == "table" and depth <= MADE_DEPTH do
            local cost = rawget(above, "cost")
            for _, entry in pairs(type(cost) == "table" and cost or {}) do
                if type(entry) == "table" and entry[1] == "i" and entry[2] == itemID and
                    type(entry[3]) == "number" and entry[3] > 0 and (least == nil or entry[3] < least) then
                    least = entry[3]
                end
            end
            above, depth = rawget(above, "parent"), depth + 1
        end
    end
    return least
end

function Source:GetMadeCount(questID, itemID)
    local app = Resolve()
    if not app or type(itemID) ~= "number" or type(questID) ~= "number" then
        return nil
    end
    local ofQuest = madeCounts[questID]
    if ofQuest and ofQuest[itemID] ~= nil then
        return ofQuest[itemID] or nil
    end
    local total
    local ok = pcall(function()
        local quest = QuestGroup(app, questID)
        local cost = quest and rawget(quest, "cost")
        for _, entry in pairs(type(cost) == "table" and cost or {}) do
            if type(entry) == "table" and entry[1] == "i" and type(entry[2]) == "number" and entry[2] ~= itemID and
                type(entry[3]) == "number" and entry[3] > 0 then
                local each = MadeOf(app, entry[2], itemID)
                if each then
                    total = (total or 0) + each * entry[3]
                end
            end
        end
    end)
    if not ok then
        return nil
    end
    madeCounts[questID] = madeCounts[questID] or {}
    madeCounts[questID][itemID] = total or false
    return total
end

-- Adds every item AllTheThings lists as something's cost or as a quest's item to a set. Most
-- of them are no quest's: what is listed under each says so (GetItemQuests). For the test
-- addon's run over every item (CaerdonQuestItems:GetComparableQuestsAndItems).
function Source:AddItemIDs(set)
    local app = Resolve()
    if not app then
        return
    end
    for _, field in ipairs({ "itemIDAsCost", "qItemID" }) do
        local ok, container = pcall(app.GetRawFieldContainer, field)
        if ok and type(container) == "table" then
            for itemID in pairs(container) do
                if type(itemID) == "number" then
                    set[itemID] = true
                end
            end
        end
    end
end

-- Adds every quest AllTheThings lists to a set, the hidden copies' too: Knows says of each
-- whether it has the quest as one that is offered. For the test addon.
function Source:AddQuestIDs(set)
    local app = Resolve()
    if not app then
        return
    end
    local ok, container = pcall(app.GetRawFieldContainer, "questID")
    if ok and type(container) == "table" then
        for questID in pairs(container) do
            if type(questID) == "number" then
                set[questID] = true
            end
        end
    end
end

-- Whether AllTheThings has the quest.
function Source:Knows(questID)
    local app = Resolve()
    if not app then
        return false
    end
    local ok, group = pcall(QuestGroup, app, questID)
    return ok and group ~= nil
end

local function FactionMark(pair)
    if type(pair) == "table" and type(pair[1]) == "number" and type(pair[2]) == "number" then
        return { pair[1], pair[2] }
    end
    return nil
end

-- The standings with a faction a quest is tied to, each { factionID, mark } or nil: the one it
-- asks for (minReputation), and the one it is a way to gain reputation up to (maxReputation).
-- The second is no word on whether the quest is still offered there: AllTheThings keeps such a
-- mark at Exalted on quests that can be taken at Exalted. What a mark is counted in follows
-- the faction, as in AllTheThings' own comparison: points, the rank of a friendship, a renown
-- level (CaerdonQuestItems.lua, GetFactionStanding).
function Source:GetReputationMarks(questID)
    local app = Resolve()
    if not app or type(questID) ~= "number" then
        return nil, nil
    end
    local from, upTo
    local ok = pcall(function()
        local group = QuestGroup(app, questID)
        if group then
            from, upTo = FactionMark(rawget(group, "minReputation")), FactionMark(rawget(group, "maxReputation"))
        end
    end)
    if not ok then
        return nil, nil
    end
    return from, upTo
end

local REPEAT_FIELDS = { "repeatable", "isDaily", "isWeekly", "isMonthly", "isYearly", "isWorldQuest" }

local function IsRepeatingGroup(group)
    for _, field in ipairs(REPEAT_FIELDS) do
        if rawget(group, field) ~= nil then
            return true
        end
    end
    return false
end

-- A quest that can be done again (daily, weekly, monthly, yearly, repeatable, a world quest).
function Source:IsRepeating(questID)
    local app = Resolve()
    if not app then
        return false
    end
    local ok, group = pcall(QuestGroup, app, questID)
    return ok and group ~= nil and IsRepeatingGroup(group)
end

-- Which of its fields has a quest as one to do again ("repeatable", "isDaily, isWeekly"),
-- false for a quest with none of them, nil for a quest AllTheThings does not have. For the
-- test addon, which puts the client's own word beside it.
function Source:GetRepeatFields(questID)
    local app = Resolve()
    if not app then
        return nil
    end
    local ok, group = pcall(QuestGroup, app, questID)
    if not ok or group == nil then
        return nil
    end
    local found = {}
    for _, field in ipairs(REPEAT_FIELDS) do
        if rawget(group, field) ~= nil then
            found[#found + 1] = field
        end
    end
    return #found > 0 and table.concat(found, ", ") or false
end

-- Who a quest is for: the faction (r) and the list of races, the quest's own or those of what
-- it is listed under, each nil where AllTheThings names none.
local function TakersOf(app, group)
    local races = app.GetRelativeValue(group, "races")
    return FACTION_BY_R[app.GetRelativeValue(group, "r")], type(races) == "table" and races or nil
end

-- Who AllTheThings has a quest as being for: false for anyone, { faction = "Alliance" or
-- "Horde", races = { raceID, ... } } with what it names, nil for a quest it does not have.
-- For the test addon, which puts the client's own word beside it (its contract quest.faction).
function Source:GetTakers(questID)
    local app = Resolve()
    if not app then
        return nil
    end
    local word
    local ok = pcall(function()
        local group = QuestGroup(app, questID)
        if not group then
            return
        end
        local faction, races = TakersOf(app, group)
        word = false
        if faction or races then
            word = { faction = faction }
            if races then
                word.races = {}
                for _, raceID in pairs(races) do
                    if type(raceID) == "number" then
                        word.races[#word.races + 1] = raceID
                    end
                end
                table.sort(word.races)
            end
        end
    end)
    if not ok then
        return nil
    end
    return word
end

-- Whether AllTheThings has a quest as one that is in the game, by its own data: "there",
-- "event" (an event's, with the event's ID second) or "removed" (u 2) for a quest it has as
-- one that is offered; for a quest it has hidden copies of alone, what hides them: "never
-- implemented" (u 1), "hidden trigger" or "unsorted". Nil for a quest it does not list. For
-- the test addon, which puts the client's own word beside it (its contract quest.there).
function Source:GetPresence(questID)
    local app = Resolve()
    if not app then
        return nil
    end
    local kind, event
    local ok = pcall(function()
        local Relative = app.GetRelativeValue
        local group = QuestGroup(app, questID)
        if group then
            if Relative(group, "u") == UNOBTAINABLE_REMOVED then
                kind = "removed"
                return
            end
            event = Relative(group, "e")
            kind = event ~= nil and "event" or "there"
            return
        end
        local copies = app.GetRawField("questID", questID)
        if type(copies) ~= "table" then
            return
        end
        local hiddenTrigger, unsorted = false, false
        for _, copy in ipairs(copies) do
            if IsQuestGroup(copy) and rawget(copy, "questID") == questID then
                if Relative(copy, "u") == UNOBTAINABLE_NEVER_IMPLEMENTED then
                    kind = "never implemented"
                elseif Relative(copy, "_hqt") ~= nil then
                    hiddenTrigger = true
                elseif Relative(copy, "_unsorted") ~= nil then
                    unsorted = true
                end
            end
        end
        kind = kind or (hiddenTrigger and "hidden trigger") or (unsorted and "unsorted") or nil
    end)
    if not ok then
        return nil
    end
    return kind, event
end

local function IsDone(questID)
    return type(questID) == "number" and questID > 0 and C_QuestLog.IsQuestFlaggedCompleted(questID) == true
end

local function IsDoneOrActive(questID)
    return type(questID) == "number" and questID > 0 and
        (C_QuestLog.IsQuestFlaggedCompleted(questID) == true or C_QuestLog.IsOnQuest(questID) == true)
end

-- How many quests one question follows back along a chain before it gives up.
local CHAIN_BUDGET = 200

-- Whether the quests before a quest are done, in the log, or themselves further along a chain
-- the toon is on: all of them, or as many as the quest asks for (sqreq). A quest with none
-- before it has nothing to wait for. Second value: the first quest that is not, for the reason
-- shown. One in the log counts, since the item is wanted by the time it is turned in. An entry
-- below 1 names a character, not a quest.
local Begun
local function SourcesBegun(app, group, seen, budget)
    local sourceQuests = rawget(group, "sourceQuests")
    if type(sourceQuests) ~= "table" then
        return true
    end
    local needed, have, missing = 0, 0, nil
    for _, sourceQuestID in pairs(sourceQuests) do
        if type(sourceQuestID) == "number" and sourceQuestID >= 1 then
            needed = needed + 1
            if Begun(app, sourceQuestID, seen, budget) then
                have = have + 1
            else
                missing = missing or sourceQuestID
            end
        end
    end
    local required = rawget(group, "sqreq")
    if type(required) ~= "number" or required > needed then
        required = needed
    end
    return have >= required, missing, needed > 0
end

-- A quest of a chain the toon is on: done or in the log, or one whose own quests before it
-- are. A first step that is neither is a chain not begun.
Begun = function(app, questID, seen, budget)
    if IsDoneOrActive(questID) then
        return true
    end
    if seen[questID] or budget.left <= 0 then
        return false
    end
    seen[questID] = true
    budget.left = budget.left - 1
    local group = QuestGroup(app, questID)
    if not group or type(rawget(group, "sourceQuests")) ~= "table" then
        return false
    end
    return (SourcesBegun(app, group, seen, budget))
end

-- The level a quest asks for and the one it stops being offered at: its lvl, a number or
-- { from, upTo }, the quest's own or that of the nearest header above it. AllTheThings' own
-- filter asks every group above a thing for its level (RecursiveCharacterRequirementsFilter),
-- so a quest listed inside a quest, a battleground or a dungeon is of that one's level where
-- it has none itself.
local function LevelsOf(app, group)
    local lvl = app.GetRelativeValue(group, "lvl")
    if type(lvl) == "table" then
        return type(lvl[1]) == "number" and lvl[1] or nil, type(lvl[2]) == "number" and lvl[2] or nil
    elseif type(lvl) == "number" then
        return lvl, nil
    end
    return nil, nil
end

-- The level a quest asks for, by AllTheThings' data alone, or nil.
function Source:GetRequiredLevel(questID)
    local app = Resolve()
    if not app then
        return nil
    end
    local level
    local ok = pcall(function()
        local group = QuestGroup(app, questID)
        if group then
            level = LevelsOf(app, group)
        end
    end)
    return ok and level or nil
end

-- AllTheThings' lock criteria, each a test of the toon: whether it holds, and in what words.
-- A faction's value is its ID with the standing behind the point (470.4: Neutral with faction
-- 470), a renown's the level in two digits; they are compared as AllTheThings compares them,
-- with the standing's number, the rank of a friendship or the renown level. A key that is not
-- here (decorID) holds for nothing.
local LOCK_TESTS = {
    questID = function(questID)
        return IsDone(questID), "quest " .. tostring(questID) .. " done"
    end,
    spellID = function(spellID)
        return type(spellID) == "number" and C_SpellBook.IsSpellKnown(spellID) == true,
            "spell " .. tostring(spellID) .. " known"
    end,
    lvl = function(level, player)
        return type(level) == "number" and player.level >= level, "level " .. tostring(level) .. " reached"
    end,
    factionID = function(value)
        local factionID = math.floor(value + 0.00001)
        local mark = math.floor((value - factionID) * 10 + 0.00001)
        local standing = CaerdonQuestItems:GetFactionStanding(factionID)
        local have = standing and (standing.kind == "points" and standing.reaction or standing.value)
        return type(have) == "number" and have >= mark, "standing " .. tostring(mark) .. " with faction " .. tostring(factionID)
    end,
    renownID = function(value)
        local factionID = math.floor(value + 0.00001)
        local mark = math.floor((value - factionID) * 100 + 0.00001)
        local standing = CaerdonQuestItems:GetFactionStanding(factionID)
        local have = standing and (standing.kind == "points" and standing.reaction or standing.value)
        return type(have) == "number" and have >= mark, "renown " .. tostring(mark) .. " with faction " .. tostring(factionID)
    end,
    achID = function(achievementID)
        local _, _, _, completed = GetAchievementInfo(achievementID)
        return completed == true, "achievement " .. tostring(achievementID) .. " earned"
    end,
    sourceID = function(sourceID)
        return C_TransmogCollection.PlayerHasTransmogItemModifiedAppearance(sourceID) == true,
            "appearance " .. tostring(sourceID) .. " known"
    end,
    toyID = function(itemID)
        return PlayerHasToy(itemID) == true, "toy " .. tostring(itemID) .. " collected"
    end,
}

-- What a lock criterion is about, where a change of it is not a quest event or a level
-- gained (those judge every quest again by themselves): the quest module judges a quest again
-- when what its verdict rests on changes (CaerdonQuestItems.lua, CompareWithLocks).
local LOCK_KINDS = { spellID = "spell", factionID = "reputation", renownID = "reputation", achID = "achievement",
    sourceID = "collection", toyID = "collection" }

-- Adds what a quest's lock criteria are about to a set ({ spell = true, ... }), which is made
-- where there is none; nil where they are about nothing of that.
local function NoteLockKinds(group, restsOn)
    local criteria = rawget(group, "lc")
    if type(criteria) == "table" then
        for position = 2, #criteria, 2 do
            local kind = LOCK_KINDS[criteria[position]]
            if kind then
                restsOn = restsOn or {}
                restsOn[kind] = true
            end
        end
    end
    return restsOn
end

-- What AllTheThings has a quest locked by, in words, or nil: its lock criteria (lc:
-- { needed, key, value, key, value, ... }), of which `needed` have to hold, counted as its
-- own code counts them (IsGroupLocked). Locked is for good: a quest done, a spell learned, a
-- standing reached.
local function LockedByCriteria(group, player)
    local criteria = rawget(group, "lc")
    if type(criteria) ~= "table" then
        return nil
    end
    local needed = type(criteria[1]) == "number" and criteria[1] or 1
    local held
    for position = 2, #criteria, 2 do
        local test = LOCK_TESTS[criteria[position]]
        if test then
            local ok, holds, words = pcall(test, criteria[position + 1], player)
            if ok and holds then
                held = held and (held .. ", " .. words) or words
                needed = needed - 1
                if needed <= 0 then
                    return held
                end
            end
        end
    end
    return nil
end

-- A quest of its alternatives that is done, or nil: any of them done locks this one.
local function AlternativeDone(group)
    local altQuests = rawget(group, "altQuests")
    if type(altQuests) == "table" then
        for _, otherQuestID in pairs(altQuests) do
            if IsDone(otherQuestID) then
                return otherQuestID
            end
        end
    end
    return nil
end

-- The items that start a quest nothing else starts, or nil: its starting items (qss), or the
-- items among the providers of a quest with no quest giver (qgs). A creature or an object
-- among the providers gives the quest, or its item, to a toon without the item.
--
-- A quest giver beside starting items does not: on a quest an item starts AllTheThings' quest
-- givers are where it is turned in, which is how its own tooltip reads the two fields (its
-- "Quest Givers" rows: "their quest givers are where they get turned in").
local function OnlyStarterItems(group)
    local starting = rawget(group, "qss")
    if rawget(group, "qgs") ~= nil and not (type(starting) == "table" and next(starting) ~= nil) then
        return nil
    end
    local items
    local providers = rawget(group, "providers")
    if type(providers) == "table" then
        for _, entry in pairs(providers) do
            if type(entry) == "table" then
                if entry[1] ~= "i" then
                    return nil
                elseif type(entry[2]) == "number" then
                    items = items or {}
                    items[#items + 1] = entry[2]
                end
            end
        end
    end
    if type(starting) == "table" then
        for _, itemID in pairs(starting) do
            if type(itemID) == "number" then
                items = items or {}
                items[#items + 1] = itemID
            end
        end
    end
    return items
end

-- What keeps a quest that is neither in the log nor done from being picked up:
--   blocker      why it will not be, or nil when it still can be. The first reason found;
--                reasons has every one, with ", for good" on those that put it behind the toon
--                "for good" is asked of every rule that can say so (as in
--                CaerdonQuestItems.lua, UpcomingBlocker)
--   forGood      the quest is behind this toon for good
--   repeating    it can be done again
--   startable    an item that starts it would start it: nothing keeps it out, or only that it
--                can be done again, or that the toon has no item that starts it
--   dependsOnBags  the answer hangs on what the toon holds (a quest only an item starts), and
--                is not to be kept
--   minLevel, maxLevel  the level it asks for and the one it stops being offered at
--   optedOut     the player's own options keep it out
--   client       what the client said of it where it was asked: { level } (nil where it names
--                none), or { state, waiting, refused } with why it had no word, whether one
--                is on its way and whether it has refused the quest's data; stoodIn where the
--                level is the other source's meanwhile; forPresence where it was asked for
--                nothing but whether the quest is in the game
--   refused      the client has refused the quest's data, which keeps it out: it is not in
--                the game now
--   levelFilled, otherQuestsFilled  what the other source's data was used for (ask.fill): the
--                level it asks for, and the reasons its ties to other quests gave
--   restsOn      what its lock criteria are about, or nil: { spell, reputation, achievement,
--                collection }, each true where a change of that may be another verdict
--
-- player: { level, raceID, classID, faction, skillLines, levelWindow, includeTrivial,
-- trivialRange }: the toon, and the player's settings: how many levels ahead a quest still
-- counts as coming, and whether one that is trivial for the toon does.
--
-- ask, all of it optional:
--   quiet       the client is asked for nothing (NS.QuestClient:GetFacts)
--   reputation  function(Block, repeating): the quest's marks of reputation, which the quest
--               module compares with the toon's standing for both sources (BlockByReputation).
--               True where it kept the quest out as the player's own choice: a turn-in for
--               the reputation of factions the toon has moved to Inactive (optedOut)
--   fill        what the other source of quest data has for the quest, each used last and
--               only where AllTheThings has no word of its own:
--                 requiredLevel  the level it asks for, where neither the quest nor a header
--                                above it has a lvl
--                 questLevel     the quest's own level, which AllTheThings has for no quest:
--                                it is the client's to say, and this one stands in until the
--                                client has said it, so that a verdict does not wait
--                 otherQuests    function(Block): what its ties to other quests keep the
--                                quest from, asked where nothing of AllTheThings' own has
--                                the quest behind the toon
function Source:Blocker(questID, player, ask)
    local app = Resolve()
    if not app then
        return { blocker = "no quest data", forGood = false }
    end
    ask = ask or {}
    local fill, quiet = ask.fill, ask.quiet

    local blocker, forGood, repeating, minLevel, maxLevel = nil, false, false, nil, nil
    local levelFilled, otherQuestsFilled = false, nil
    local startable, dependsOnBags = false, false
    local restsOn
    local standIn = fill and type(fill.questLevel) == "number" and fill.questLevel > 0 and fill.questLevel or nil
    -- Kept out by the player's own options: the range of levels, or trivial quests left out.
    local optedOut = false
    -- What the client said of the quest where it was asked: { level } (nil where it names
    -- none), or { state, waiting } with why it had no word and whether one is on its way.
    local client
    -- Whether nothing stands in the way but that the quest can be done again: an item that
    -- starts such a quest still starts it (CaerdonQuestItems.lua, verdict.startable).
    local onlyRepeats = true
    -- Every reason, for the export (as in CaerdonQuestItems.lua, UpcomingBlocker).
    local reasons = {}
    local function Block(reason, behind, repeats)
        blocker = blocker or reason
        forGood = forGood or behind == true
        if not repeats then
            onlyRepeats = false
        end
        reasons[#reasons + 1] = behind == true and (reason .. ", for good") or reason
    end

    local ok, problem = pcall(function()
        local group = QuestGroup(app, questID)
        if not group then
            Block("no quest data")
            return
        end
        local Relative = app.GetRelativeValue

        if Relative(group, "u") == UNOBTAINABLE_REMOVED then
            Block("removed from the game", true)
        end
        if Relative(group, "e") ~= nil then
            Block("event quest")
        end

        local faction, races = TakersOf(app, group)
        if faction and player.faction and faction ~= player.faction then
            Block("other faction", true)
        end
        if races and player.raceID and not ListHas(races, player.raceID) then
            Block("other race", true)
        end
        local classes = Relative(group, "c")
        if type(classes) == "table" and player.classID and not ListHas(classes, player.classID) then
            Block("other class", true)
        end

        if IsRepeatingGroup(group) then
            repeating = true
            Block("repeatable", false, true)
        end

        local skillLine = Relative(group, "requireSkill")
        if type(skillLine) == "number" and player.skillLines and not player.skillLines[skillLine] then
            Block("profession not learned")
        end

        -- Any of its alternatives done locks this one.
        local alternative = AlternativeDone(group)
        if alternative then
            Block("exclusive with quest " .. tostring(alternative), true)
        end

        -- Its lock criteria: a quest that ends it once done, a spell that is learned by
        -- another way, a standing it is no longer offered at.
        restsOn = NoteLockKinds(group, restsOn)
        local lockedBy = LockedByCriteria(group, player)
        if lockedBy then
            Block("locked: " .. lockedBy, true)
        end

        -- A quest listed inside another quest is offered while that one is in progress (one
        -- to get a lost quest item again, most of them): with the outer one done it is
        -- behind the toon, though it could be done again until then.
        local outer = rawget(group, "parent")
        if IsQuestGroup(outer) and IsDone(rawget(outer, "questID")) then
            Block("parent quest completed", true)
        end

        -- A breadcrumb leads to its next quests, and is gone once one of them is taken, or
        -- can no longer be (AllTheThings' LockedAsBreadcrumb: one of them locked).
        if rawget(group, "isBreadcrumb") ~= nil then
            local nextQuests = rawget(group, "nextQuests")
            if type(nextQuests) == "table" then
                for _, nextQuestID in pairs(nextQuests) do
                    if IsDoneOrActive(nextQuestID) then
                        Block("chain already past it", true)
                    else
                        local nextGroup = type(nextQuestID) == "number" and QuestGroup(app, nextQuestID) or nil
                        if nextGroup then
                            restsOn = NoteLockKinds(nextGroup, restsOn)
                        end
                        if nextGroup and (AlternativeDone(nextGroup) or LockedByCriteria(nextGroup, player)) then
                            Block("leads to quest " .. tostring(nextQuestID) .. ", which is locked", true)
                        end
                    end
                end
            end
        end

        -- Its marks of reputation, compared by the quest module.
        if ask.reputation and ask.reputation(Block, repeating) == true then
            optedOut = true
        end

        -- Last of what can put a quest behind the toon: the other source's ties to other
        -- quests, where nothing of AllTheThings' own has it there.
        if not forGood and fill and fill.otherQuests then
            fill.otherQuests(function(reason, behind)
                Block(reason, behind)
                otherQuestsFilled = otherQuestsFilled and (otherQuestsFilled .. "; " .. reason) or reason
            end)
        end

        minLevel, maxLevel = LevelsOf(app, group)
        if type(minLevel) ~= "number" and fill and type(fill.requiredLevel) == "number" and fill.requiredLevel > 0 then
            minLevel, levelFilled = fill.requiredLevel, true
        end
        if type(maxLevel) == "number" and maxLevel > 0 and player.level > maxLevel then
            Block("outleveled", true)
        end

        -- The quest's own level and whether it is trivial are the client's to say, where it
        -- has the quest's data (CaerdonQuestClient.lua): AllTheThings has neither. Where the
        -- client has no data it is asked for it, and the quest is judged again when the
        -- answer comes. Asked only where its word can change the verdict, as for QuestieDB's
        -- quests (CaerdonQuestItems.lua, UpcomingBlocker).
        -- noWait: asked for whether the quest is in the game alone (below), which no verdict
        -- is put off for.
        local facts
        local function ClientFacts(noWait)
            if facts == nil then
                facts = false
                if not forGood then
                    local said, why, waiting, refused = NS.QuestClient:GetFacts(questID, quiet)
                    if said then
                        facts = said
                        client = { level = said.level > 0 and said.level or nil }
                    else
                        -- waiting: the answer is on its way. Nothing here says whether the
                        -- quest is trivial meanwhile, so the caller may put its verdict off.
                        client = { state = why, waiting = waiting == true and not noWait,
                            refused = refused == true }
                    end
                    -- The other source's level for the quest, until the client names one.
                    if client.level == nil and standIn then
                        client.level, client.stoodIn, client.waiting = standIn, true, false
                    end
                    -- For the export: asked for nothing but whether the quest is in the game.
                    client.forPresence = noWait == true or nil
                end
            end
            return facts or nil
        end

        -- The level is what bounds a quest still to come, as it is for QuestieDB's quests: one
        -- within the player's range counts, whether its chain is begun or not. Beyond the
        -- range, a later quest of a chain the toon is on still counts, whatever its level: the
        -- quests before it are followed back, and only for a quest the level would keep out.
        -- Where the data has no level the quest asks for, the quest's own level stands in for
        -- it, as for QuestieDB's quests; that one is the client's.
        local levelKnown = type(minLevel) == "number"
        local levelAsked = minLevel
        if not levelKnown then
            ClientFacts()
            levelAsked = client and client.level or nil
        end
        local beyondRange = false
        if levelAsked and levelAsked > player.level + player.levelWindow then
            local met, _, hasSources = SourcesBegun(app, group, {}, { left = CHAIN_BUDGET })
            if not (hasSources and met) then
                beyondRange = true
                optedOut = true
                if levelKnown then
                    Block(format("needs level %d", minLevel))
                else
                    Block(format("of level %d, and the level it asks for is not known", levelAsked))
                end
            end
        end
        -- A quest that has turned gray. Without the client's word nothing of AllTheThings'
        -- says so.
        if not player.includeTrivial and not (beyondRange and levelKnown) then
            local said = ClientFacts()
            local trivial
            if said then
                trivial = said.trivial
            else
                -- By the other source's level, as a quest judged from it is until the client
                -- has answered.
                trivial = standIn ~= nil and type(player.trivialRange) == "number" and
                    standIn < player.level - player.trivialRange
            end
            if trivial then
                optedOut = true
                Block("trivial at this level")
            end
        end

        -- A quest the client refuses the data of is not in the game now, which is no word on
        -- whether it will be: AllTheThings lists quests of raids that are not open yet as
        -- quests to take. The client is asked that of a quest that would give an item its
        -- icon: one nothing keeps out, or nothing but that it can be done again. Of no other;
        -- where it was asked for the quest's level above, it has said this with it. Nothing
        -- waits for this answer: the quest is judged again when it comes
        -- (CaerdonQuestItems.lua, CompareWithClient).
        if blocker == nil or onlyRepeats then
            ClientFacts(true)
        end
        if client and client.refused then
            Block(NOT_IN_GAME)
        end

        -- An item that starts it can, whether the toon has one or not: that is asked next,
        -- and is no question for the item itself.
        startable = blocker == nil or onlyRepeats

        -- A quest only an item starts is one to come once the toon has that item, as it is
        -- for QuestieDB's quests. Asked off C_Item at the time (CaerdonQuestItems.lua,
        -- UpcomingBlocker).
        if blocker == nil then
            local starters = OnlyStarterItems(group)
            if starters then
                dependsOnBags = true
                local held = false
                for _, starterItemID in ipairs(starters) do
                    if (C_Item.GetItemCount(starterItemID, true) or 0) > 0 then
                        held = true
                        break
                    end
                end
                if not held then
                    blocker = "starter item not owned"
                    reasons[#reasons + 1] = blocker
                end
            end
        end
    end)
    if not ok then
        Source.lastState, Source.lastError = "failed", tostring(problem)
        return { blocker = "error: " .. tostring(problem), forGood = false }
    end

    return { blocker = blocker, forGood = forGood, repeating = repeating, minLevel = minLevel, maxLevel = maxLevel,
        levelFilled = levelFilled, otherQuestsFilled = otherQuestsFilled, optedOut = optedOut, client = client,
        startable = startable, dependsOnBags = dependsOnBags, reasons = reasons, restsOn = restsOn,
        refused = client ~= nil and client.refused == true }
end

----------------------------------------------------------------------------------------------
-- Vendor goods
----------------------------------------------------------------------------------------------

-- How far above an item its header is looked for: an item of that list lies no more than four
-- groups below it (a filter, a header of weapons, an item's set).
local COMMON_VENDOR_DEPTH = 12

-- Whether AllTheThings lists an item under the world's Common Vendor Items header: what the
-- vendors of every town sell (thread, a vial, flux, a dye), which it lists once there and not
-- under each vendor. Its retail data and WoW Forever's both have the header, and the supplies
-- a recipe takes are one of the lists under it (53 items in retail's 5.4.19, 35 in WoW
-- Forever's 5.5.3; the others are the vendors' armor, weapons, food and recipes). For the
-- vendor module, which reads AllTheThings through this file (CaerdonVendorGoods.lua).
--
-- The header of that number stands in other places too, and only the one right under Outdoor
-- Zones is the world's: under a holiday it is what that holiday's vendors have in common
-- while it lasts (Holiday Spices), under an expansion's feature, an instance or housing what
-- the vendors of that have. WoW Forever's data has it in 3 places, retail's in 17.
--
-- true or false; nil and why while AllTheThings is not there or not ready, or is one with no
-- such header. false is no word that few vendors sell the item: of a material AllTheThings
-- has little but this list (a handful under one vendor each), and Flint and Tinder, which
-- every trade vendor sells, is in WoW Forever's data as the cost of two quests alone.
function Source:IsCommonVendorItem(itemID)
    local app, reason = Resolve()
    if not app then
        return nil, reason
    end
    local constants = app.HeaderConstants
    local header = type(constants) == "table" and rawget(constants, "COMMON_VENDOR_ITEMS") or nil
    local world = type(constants) == "table" and rawget(constants, "OUTDOOR_ZONES") or nil
    if type(header) ~= "number" or type(world) ~= "number" or type(itemID) ~= "number" then
        return nil, "unsupported"
    end
    local listed = false
    local ok, problem = pcall(function()
        local groups = app.GetRawField("itemID", itemID)
        for _, group in ipairs(type(groups) == "table" and groups or {}) do
            local above, depth = rawget(group, "parent"), 0
            while type(above) == "table" and depth < COMMON_VENDOR_DEPTH do
                if rawget(above, "headerID") == header then
                    local over = rawget(above, "parent")
                    if type(over) == "table" and rawget(over, "headerID") == world then
                        listed = true
                        return
                    end
                    -- Another place's list: this group says nothing, another of the item's may.
                    break
                end
                above, depth = rawget(above, "parent"), depth + 1
            end
        end
    end)
    if not ok then
        Source.lastState, Source.lastError = "failed", tostring(problem)
        return nil, "failed"
    end
    return listed
end

-- Drops what is kept about quests. AllTheThings changes a quest's "u" as the session goes.
-- What it lists under an item stays (itemQuests).
function Source:InvalidateCaches()
    wipe(questGroups)
    Source.asked, Source.named = 0, 0
end

-- For the Debug Frame export.
function Source:GetDebugState()
    local app, reason = Resolve()
    local version
    if C_AddOns and C_AddOns.GetAddOnMetadata then
        version = C_AddOns.GetAddOnMetadata("AllTheThings", "Version")
    end
    local missing
    if type(_G.AllTheThings) == "table" then
        for _, name in ipairs(NEEDED) do
            if type(_G.AllTheThings[name]) ~= "function" then
                missing = (missing and missing .. ", " or "") .. name
            end
        end
    end
    return {
        state = app and "ready" or reason,
        version = version,
        readySeen = Source.readySeen,
        listening = Source.listening,
        missingFunctions = missing,
        error = Source.lastError,
        asked = Source.asked,
        named = Source.named,
    }
end

-- AllTheThings loads before this addon (by name), so its ready call can be listened for from
-- the start. Where it is not loaded yet, the first question asks again.
do
    local app = App()
    if app then
        Listen(app)
    end
end
