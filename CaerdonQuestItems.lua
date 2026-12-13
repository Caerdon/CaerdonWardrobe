-- Quest value for items that are not Quest-class items.
--
-- The client has no "which quest needs this item" API: quest objectives only expose their text,
-- and nothing at all exists for quests that are not in the log yet. Two sources answer it here:
--
--   1. The quest log. Item objectives of the quests the toon is on, matched by item name
--      ("Flagon of Dwarven Honeymead: 0/1"). Always available, no dependency.
--   2. QuestieDB, when it is loaded (its library, asked for by its public contract:
--      CaerdonQuestieDB.lua). It maps
--      item IDs to the quests that take them, which also covers quests that have not been
--      accepted yet - the "guide has you buy it early" case. Its own item -> quest field
--      (Item.relatedQuests) only covers a fraction of the pairs, so a reverse index is built
--      from every quest's objectives, a few milliseconds a frame.
--   3. AllTheThings, when it is loaded (CaerdonQuestSourceATT.lua): a second source of the
--      same two answers, for retail, where there is no QuestieDB, and beside it on WoW Forever.
--      Each names quests for an item, and all of them count.
--
-- Each of the two judges a quest by itself, from its own data: a player may have either one
-- alone (retail has AllTheThings alone), and every rule below is written for both, each read
-- from the form that source has it in (UpcomingBlocker for QuestieDB, Source:Blocker in
-- CaerdonQuestSourceATT.lua for AllTheThings). A quest both have is judged from AllTheThings
-- (JUDGES_FIRST), so the code that judges on retail is the code that judges on WoW Forever
-- too; a quest one of them has is judged from that one. The other source's data is used for a
-- quest last, and only for a fact the judging one has no word on: what was used is said on
-- the verdict (levelFilled, levelStoodIn, otherQuestsFilled, a mark of reputation's source).
-- What the other would have said of a quest both have is there to be compared
-- (CompareSources).
--
-- Whichever of the two a quest is judged from, its level and whether it is trivial for the
-- toon are the client's own word where it has the quest's data (CaerdonQuestClient.lua). For a
-- quest that is not in the log it has to be asked for that. Where QuestieDB has the quest,
-- its level for it stands meanwhile: the quest is judged by that first and again when the
-- client has answered. Where it has not, nothing says whether the quest is trivial, and the
-- item's verdict waits for the answer.
--
-- Whether a quest is in the game now is the client's word as well, whichever of the two
-- judges: it refuses the data of one that is not (a raid's that is not open yet, one that was
-- taken out), and such a quest is kept out as one Questie hides is: not for good
-- (NOT_IN_GAME). It is asked that of a quest nothing else keeps out, and no verdict waits for
-- it: the icon comes at once, and the quest is judged again when the client has answered
-- (CompareWithClient). A quest in the log or done is never asked this way.
--
-- A Quest-class item has the quest icon by its class. The same answer says when that is over:
-- every quest known for the item is behind the toon (done, or one it can never take), which is
-- how such an item loses the icon once its quest is turned in.
--
-- CaerdonItemMixin:GetQuestItemInfo() is the entry point for callers; the Debug Frame export
-- prints the full verdict list ("[Quest Value]").

local ADDON_NAME, NS = ...

CaerdonQuestItems = {}

-- A quest that is not in the log counts as "upcoming" when the toon can take it within this
-- many levels and it is not trivial (gray) for the toon yet.
-- (Icon.UpcomingQuestLevels; this is the value where the setting is not there.)
local DEFAULT_UPCOMING_LEVELS = 5
-- "Any level", as a number of levels.
local ANY_LEVEL = 1000
-- How many quests one question follows back along a chain before it gives up.
local CHAIN_BUDGET = 200

-- The player's choices for quests not picked up yet: how many levels ahead one still counts,
-- and whether one that is trivial for the toon does.
local function UpcomingSettings()
    local icon = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Icon
    local levels = icon and icon.UpcomingQuestLevels
    if levels == "any" then
        levels = ANY_LEVEL
    else
        levels = tonumber(levels) or DEFAULT_UPCOMING_LEVELS
    end
    return levels, icon ~= nil and icon.IncludeTrivialQuests == true
end
-- Used only if the client cannot report the trivial range.
local FALLBACK_TRIVIAL_RANGE = 7

-- Milliseconds of index building a frame gets.
local BUILD_SLICE_MS = 3
-- Quest events arrive in bursts and completion flags settle a moment after QUEST_TURNED_IN.
local REFRESH_DELAY = 0.5
-- Objective text can be empty until the client has the item cached; stop retrying eventually.
local MAX_INCOMPLETE_RESCANS = 10
local RESCAN_INTERVAL = 2

-- QuestieDB questFlags that mark a quest as repeating (daily, weekly, monthly).
local REPEATING_QUEST_FLAGS = { 4096, 32768, 65536 }
local REPEATING_FLAG_NAMES = { [4096] = "daily", [32768] = "weekly", [65536] = "monthly" }
-- QuestieDB specialFlags: repeatable.
local SPECIAL_FLAG_REPEATABLE = 1

-- QuestieDB zoneOrSort values (negative = quest sort) for holidays and world events. Those quests
-- are only offered while the event runs, so they never count as upcoming. Questie's own event
-- list covers the same ground when Questie is loaded; this also works with QuestieDB alone.
local EVENT_QUEST_SORTS = {
    [-404] = true, -- Winter Veil
    [-402] = true, -- Harvest Festival
    [-378] = true, -- Children's Week
    [-376] = true, -- Love is in the Air
    [-375] = true, -- Pilgrim's Bounty
    [-374] = true, -- Noblegarden
    [-370] = true, -- Brewfest
    [-369] = true, -- Midsummer
    [-368] = true, -- Invasion
    [-366] = true, -- Lunar Festival
    [-365] = true, -- Ahn'Qiraj War Effort
    [-364] = true, -- Darkmoon Faire
    [-41] = true,  -- Day of the Dead
    [-22] = true,  -- Seasonal
    [-21] = true,  -- Hallow's End
}

-- Why a quest the client refuses the data of is kept out (CaerdonQuestClient.lua, GetFacts'
-- fourth value). The same words in CaerdonQuestSourceATT.lua, for a quest judged from there.
local NOT_IN_GAME = "not in the game now"

-- Questie's blacklist value for a quest it only keeps off the map; the quest is still offered.
local QUESTIE_HIDE_ON_MAP = "HIDE_ON_MAP"

-- Classic-era faction-wide race masks. WoW Forever's Skyborne races use bits 32 and 33, which
-- these masks do not carry, so they are matched against the toon's faction instead of its race bit.
local CLASSIC_FACTION_MASK = { [77] = "Alliance", [178] = "Horde" }

-- Skill lines that are professions. requiredSkill can also name other skills (riding,
-- lockpicking), which cannot be checked reliably, so only these exclude a quest.
local PROFESSION_SKILL_LINES = {
    [129] = true, -- First Aid
    [164] = true, -- Blacksmithing
    [165] = true, -- Leatherworking
    [171] = true, -- Alchemy
    [182] = true, -- Herbalism
    [185] = true, -- Cooking
    [186] = true, -- Mining
    [197] = true, -- Tailoring
    [202] = true, -- Engineering
    [333] = true, -- Enchanting
    [356] = true, -- Fishing
    [393] = true, -- Skinning
}

local questLog = {
    dirty = true,         -- rescan before the next lookup
    awaitingData = true,  -- the log is not populated until the first QUEST_LOG_UPDATE after login
    incomplete = false,   -- an item objective had no name yet
    rescanAttempts = 0,
    lastRescanRequest = 0,
    lastScan = nil,
    questCount = 0,
    objectiveCount = 0,
    itemNames = {},       -- objective item name -> { questID, ... }
    itemCounts = {},      -- objective item name -> { [questID] = how many the objective asks for }
    error = nil,
    keptNames = 0,        -- objectives of the last scan that had no text and kept their name
}

-- What the log's quests take by way of a recipe of the toon's (CaerdonQuestCrafts.lua): made
-- when first asked after the log was read, nil until then. For the export: how often it was
-- made, and how often what the toon holds of an item it plans for changed it.
local QuestCrafts = NS.QuestCrafts
local craftPlan
local craftHistory = { builds = 0, refreshes = 0, lastChange = nil }

-- The names the log's item objectives have had this session: questID -> { [objective] = name }.
-- An objective's text names its item only while the client has that item's data, and the
-- client drops item data again (notes: Upgrades, the item cache). A scan that finds an
-- objective without its text takes the name it had: forgetting it took the item's quest icon
-- away, and the name's return was then a change, with a refresh of everything for it. Seen
-- (retail 12.1.5.70961): two objectives of one quest named again 0.2 s into the first full
-- refresh of a session, and every window drawn a second time. A quest that leaves the log
-- takes its names with it.
local objectiveNames = {}
-- For the export: how often a scan kept a name, when last, and the rechecks made by timer.
local namesHistory = { scansThatKept = 0, lastKept = nil, rechecks = 0 }

-- AllTheThings, the second source of quest data (CaerdonQuestSourceATT.lua).
local SecondSource = NS.QuestSourceATT
-- Which of the two sources judges a quest both have: "QuestieDB" or "AllTheThings". The
-- other judges the quests this one lacks, and is asked last for what this one has no word on
-- for a quest (JudgeQuest). Either order works, so that the two can be compared
-- (CompareSources).
local JUDGES_FIRST = "AllTheThings"
local OTHER_SOURCE = { QuestieDB = "AllTheThings", AllTheThings = "QuestieDB" }
-- The client's own word on a quest's level and on trivial (CaerdonQuestClient.lua).
local QuestClient = NS.QuestClient
-- For the export: how often the client's answers were compared with what the icons were made
-- from, how often that was a change, and the last one; how many quests were judged again for
-- it and what that took, always, since it runs with no window being drawn.
local clientHistory = { checks = 0, changes = 0, lastChange = nil, judged = 0, ms = 0, longestMs = 0 }
-- questID -> true, for the session: the client had no word on the quest and was asked for
-- nothing but whether it is in the game (its level and trivial could not change the verdict).
-- For the export: what that question adds to the requests.
local askedForPresence = {}

local provider = {
    state = "unchecked",  -- unchecked | missing | unsupported | building | ready | failed
    lib = nil,
    index = nil,          -- itemID -> { [questID] = role }
    known = nil,          -- [questID] = true for every quest QuestieDB has
    starters = nil,       -- itemID -> { [questID] = true } for items that start a quest
    itemCount = 0,
    questCount = 0,
    buildMs = 0,
    error = nil,
}

-- questID -> verdict; dropped whenever the main frame refreshes.
local verdicts = {}
-- questID -> the verdict last handed out since then, the ones that are not kept included.
-- The icons on screen were made from these, and a quest event is compared with them
-- (CompareWithAnswers).
local answered = {}
-- questID -> what the icons on screen were made from (StateOf), for a quest the client has
-- answered for and that was not compared yet: the buttons that waited for the answer are
-- asked again before the run of answers is compared, and judge the quest anew, so the answer
-- above is theirs by then and no longer what the other buttons drew (QuestClient.BeforeRetry,
-- CompareWithClient).
local drawnAs = {}
-- questID -> true: the client named this quest as the one a copy in a bag slot starts, since
-- the caches were last dropped (GetItemQuestInfo's third argument). Such a quest is one to
-- start whatever the quest data says of who can take it (StateOf).
local namedByClient = {}
-- A verdict answered since the caches were last dropped rests on what the toon has collected
-- (verdict.restsOn.collection), so a refresh about the collection may not keep them.
local restsOnCollection = false
local playerContext
local questieModules
local questieReadyHooked = false
local refreshTimer

local function HasBit(mask, flag)
    -- Race masks go past 2^32 on WoW Forever, so no bit library here.
    return mask % (flag * 2) >= flag
end

-- For what is always a change: the quest data has come, or the log's objectives have their
-- names. A quest event is compared first and goes through the watch at the end of this file.
local function RequestRefresh(reason, detail)
    if refreshTimer then
        return
    end

    refreshTimer = C_Timer.NewTimer(REFRESH_DELAY, function()
        refreshTimer = nil
        -- RefreshItems calls InvalidateCaches below, so anything judged while this timer
        -- was pending is dropped again.
        if CaerdonWardrobe and CaerdonWardrobe.RefreshItems then
            CaerdonWardrobe:RefreshItems(reason, detail)
        end
    end)
end

-- Forgets the answers with the verdicts, so it goes with a redraw of every icon: RefreshItems
-- calls it, and the callers in this file ask for a refresh.
--
-- changed: what the refresh is about (CaerdonWardrobe:RefreshItems), nil for anything. A quest
-- is judged from the log, the completion flags, the quest data and the toon's level, race,
-- class, faction, professions and reputation (its standings, and the factions it has moved to
-- Inactive), and the client's word on the quest's level and on trivial
-- (JudgeQuest, UpcomingBlocker), and the log's objectives name
-- items whatever is worn or learned. So a refresh about what is worn or about something
-- learned keeps all of it: no quest is judged again and the log is not read again. The answers
-- then hold quests of items that may not be drawn again, and a quest event judges those too:
-- at worst a refresh nobody needed.
--
-- The one verdict that does follow from something learned is that of a quest AllTheThings has
-- locked by an appearance or a toy collected (its lock criteria, retail's data): where one of
-- those was answered, a refresh about the collection keeps nothing (restsOnCollection). A
-- spell learned, an achievement earned and a standing reached have checks of their own
-- (CompareWithLocks, CompareWithReputation).
function CaerdonQuestItems:InvalidateCaches(changed)
    if changed == "worn" or (changed == "collection" and not restsOnCollection) then
        return
    end
    restsOnCollection = false
    wipe(verdicts)
    wipe(answered)
    wipe(drawnAs)
    wipe(namedByClient)
    SecondSource:InvalidateCaches()
    QuestClient:InvalidateCaches()
    playerContext = nil
    questLog.dirty = true
end

----------------------------------------------------------------------------------------------
-- Quest log
----------------------------------------------------------------------------------------------

-- "Flagon of Dwarven Honeymead: 0/1" (classic layout) or "0/1 Flagon of Dwarven Honeymead"
-- (retail layout) -> "Flagon of Dwarven Honeymead". nil while the client has no name yet.
local function ObjectiveItemName(text)
    if type(text) ~= "string" then
        return nil
    end

    local name = text:gsub("^%s*%d+%s*/%s*%d+%s*", "")
    name = name:gsub("%s*%d+%s*/%s*%d+%s*$", "")
    name = name:gsub("：$", "") -- full-width colon (zhCN / zhTW)
    name = name:gsub(":$", "")
    name = strtrim(name)

    if name == "" then
        return nil
    end
    return name
end

local function ScanQuestLog()
    local itemNames = {}
    local itemCounts = {}
    local incomplete = false
    local questCount = 0
    local objectiveCount = 0
    local kept = 0
    local inLog = {}

    local numEntries = C_QuestLog.GetNumQuestLogEntries() or 0
    for index = 1, numEntries do
        local info = C_QuestLog.GetInfo(index)
        if info and not info.isHeader and info.questID and info.questID > 0 then
            questCount = questCount + 1
            inLog[info.questID] = true

            local objectives = C_QuestLog.GetQuestObjectives(info.questID)
            if objectives then
                for objectiveIndex, objective in ipairs(objectives) do
                    if objective.type == "item" then
                        local name = ObjectiveItemName(objective.text)
                        local known = objectiveNames[info.questID]
                        if name then
                            if not known then
                                known = {}
                                objectiveNames[info.questID] = known
                            end
                            known[objectiveIndex] = name
                        elseif known and known[objectiveIndex] then
                            name = known[objectiveIndex]
                            kept = kept + 1
                        end
                        if name then
                            objectiveCount = objectiveCount + 1
                            local quests = itemNames[name]
                            if not quests then
                                quests = {}
                                itemNames[name] = quests
                            end
                            quests[#quests + 1] = info.questID
                            -- How many the objective asks for, which the client says whether
                            -- or not it has the objective's text.
                            if type(objective.numRequired) == "number" and objective.numRequired > 0 then
                                itemCounts[name] = itemCounts[name] or {}
                                itemCounts[name][info.questID] = objective.numRequired
                            end
                        else
                            incomplete = true
                        end
                    end
                end
            end
        end
    end

    -- In the order of their IDs, so that a quest moving in the log is not a change.
    for _, quests in pairs(itemNames) do
        table.sort(quests)
    end
    for questID in pairs(objectiveNames) do
        if not inLog[questID] then
            objectiveNames[questID] = nil
        end
    end

    return itemNames, incomplete, questCount, objectiveCount, kept, itemCounts
end

-- An objective without a name is asked about again by the clock, and not only when the next
-- QUEST_LOG_UPDATE comes: the one that brings the name can come within RESCAN_INTERVAL of the
-- scan that found it missing, where the event's own check lets it pass, and standing still
-- sends no other. As many times as the event's check allows (MAX_INCOMPLETE_RESCANS).
local RescanForNames
local recheckTimer
local function ScheduleRecheck()
    if recheckTimer or questLog.awaitingData or questLog.rescanAttempts >= MAX_INCOMPLETE_RESCANS then
        return
    end
    recheckTimer = C_Timer.NewTimer(RESCAN_INTERVAL, function()
        recheckTimer = nil
        if questLog.incomplete and not questLog.awaitingData then
            questLog.rescanAttempts = questLog.rescanAttempts + 1
            namesHistory.rechecks = namesHistory.rechecks + 1
            RescanForNames()
        end
    end)
end

local function EnsureQuestLog()
    if not questLog.dirty then
        return
    end
    questLog.dirty = false

    local ok, itemNames, incomplete, questCount, objectiveCount, kept, itemCounts = pcall(ScanQuestLog)
    if ok then
        questLog.itemNames = itemNames
        questLog.itemCounts = itemCounts or {}
        questLog.incomplete = incomplete
        questLog.questCount = questCount
        questLog.objectiveCount = objectiveCount
        questLog.keptNames = kept
        questLog.error = nil
    else
        questLog.error = tostring(itemNames)
        questLog.itemNames = {}
        questLog.itemCounts = {}
        questLog.incomplete = false
        questLog.questCount = 0
        questLog.objectiveCount = 0
        questLog.keptNames = 0
    end
    questLog.lastScan = GetTime()
    craftPlan = nil
    if questLog.keptNames > 0 then
        namesHistory.scansThatKept = namesHistory.scansThatKept + 1
        namesHistory.lastKept = questLog.lastScan
    end
    if questLog.incomplete then
        ScheduleRecheck()
    end
end

local function EnsureCraftPlan()
    EnsureQuestLog()
    if not craftPlan then
        craftPlan = QuestCrafts:Build(questLog.itemCounts)
        craftHistory.builds = craftHistory.builds + 1
    end
    return craftPlan
end

-- The plan made again from the same reading of the log, and a refresh where it comes out
-- another way. why: for the refresh's reason.
local function RebuildCraftPlan(why)
    if not craftPlan then
        return
    end
    local before = QuestCrafts:Signature(craftPlan)
    craftPlan = QuestCrafts:Build(questLog.itemCounts)
    craftHistory.builds = craftHistory.builds + 1
    if QuestCrafts:Signature(craftPlan) ~= before then
        craftHistory.refreshes = craftHistory.refreshes + 1
        craftHistory.lastChange = why
        if CaerdonWardrobe and CaerdonWardrobe.RefreshItems then
            CaerdonWardrobe:RefreshItems("quest crafts", why)
        end
    end
end

-- The bags or the bank changed (CaerdonQuestCrafts.lua's watch): where what the toon holds of
-- an item the plan counted is not what it was (the elixir was made), the plan is made again.
-- A method, so that the counters can time it.
function CaerdonQuestItems:OnCraftStockChanged()
    if not craftPlan then
        return
    end
    local product, was, is = QuestCrafts:HeldChanged(craftPlan)
    if product then
        RebuildCraftPlan(string.format("item %d held: %d -> %d", product, was, is))
    end
end

-- A profession's recipes were recorded (types/RecipeMixin.lua): a recipe learned since may
-- make what a quest in the log takes.
function CaerdonQuestItems:OnRecipesRecorded()
    RebuildCraftPlan("recipes recorded")
end

-- For the export: the plan as it stands (made where it was not), and its history.
function CaerdonQuestItems:GetCraftState()
    local plan = EnsureCraftPlan()
    return { rows = plan.rows, byReagent = plan.byReagent, builds = craftHistory.builds,
        refreshes = craftHistory.refreshes, lastChange = craftHistory.lastChange }
end

-- The log's item objectives as a flat reading (NS.Refresh:Difference): which quests name
-- which item.
local function AddNamesReading(itemNames, reading)
    for name, quests in pairs(itemNames) do
        reading["objective " .. name] = table.concat(quests, ",")
    end
    return reading
end

-- Reads the log again and asks for a refresh where the objectives' names are not what they
-- were: for the event that may have brought a name (byEvent: the interval between two such
-- checks counts from this one), and for the recheck by the clock, which leaves the next
-- event free to be checked at once.
RescanForNames = function(byEvent)
    if byEvent then
        questLog.lastRescanRequest = GetTime()
    end
    local previous = AddNamesReading(questLog.itemNames, {})
    questLog.dirty = true
    EnsureQuestLog()
    local what = NS.Refresh:Difference(previous, AddNamesReading(questLog.itemNames, {}))
    if what then
        RequestRefresh("quest log", what)
    end
end

----------------------------------------------------------------------------------------------
-- QuestieDB
----------------------------------------------------------------------------------------------

-- QuestieDB, when its contract and shape are the ones this was written for. How it is asked
-- for, and with which contract, is CaerdonQuestieDB.lua.
local function ResolveLibrary()
    local lib, reason = CaerdonQuestieDB:Get()
    if not lib then
        return nil, reason
    end

    local quest = lib.Quest
    if type(quest) ~= "table" or type(quest.Get) ~= "function" or type(quest.GetAllIds) ~= "function" then
        return nil, "unsupported"
    end

    return lib
end

-- Questie's own quest policy (blacklist, holiday quests), when Questie is loaded.
local function GetQuestieModules()
    if questieModules then
        return questieModules
    end

    local loader = _G.QuestieLoader
    if type(loader) ~= "table" or type(loader.ImportModule) ~= "function" then
        return nil
    end

    local okCorrections, corrections = pcall(loader.ImportModule, loader, "QuestieCorrections")
    local okEvents, events = pcall(loader.ImportModule, loader, "QuestieEvent")
    questieModules = {
        corrections = okCorrections and type(corrections) == "table" and corrections or nil,
        events = okEvents and type(events) == "table" and events or nil,
    }

    -- Questie fills its blacklist while it starts, so verdicts reached before that are redone.
    if not questieReadyHooked then
        questieReadyHooked = true
        local api = type(_G.Questie) == "table" and _G.Questie.API
        if type(api) == "table" and type(api.RegisterOnReady) == "function" then
            pcall(api.RegisterOnReady, function()
                CaerdonQuestItems:InvalidateCaches()
                RequestRefresh("quest data", "Questie is ready")
            end)
        end
    end

    return questieModules
end

-- Returns a reason when Questie considers the quest unavailable in this game version.
local function QuestieHiddenReason(questID)
    local modules = GetQuestieModules()
    if not modules then
        return nil
    end

    local hidden = modules.corrections and modules.corrections.hiddenQuests
    local value = type(hidden) == "table" and hidden[questID]
    if value ~= nil and value ~= false and value ~= QUESTIE_HIDE_ON_MAP then
        return "hidden by Questie"
    end

    local isEventQuest = modules.events and modules.events.IsEventQuest
    if type(isEventQuest) == "function" and isEventQuest(questID) == true then
        return "event quest"
    end

    return nil
end

-- What Questie's own policy says about one quest. With GetIndexedQuests below, this is all the
-- judging code takes from data it cannot ask for one item at a time: Questie's module tables
-- here, the index over every quest there. Both are methods so that a test can record what
-- they answered for one item and hand it back (docs/dev-notes.md, Offline Harness).
function CaerdonQuestItems:GetQuestieHiddenReason(questID)
    return QuestieHiddenReason(questID)
end

-- Runs inside the build coroutine. Reads four fields for every quest.
local function BuildIndex(lib, yieldIfNeeded)
    local Get = lib.Quest.Get
    local ids = lib.Quest.GetAllIds()
    local index, starters, known = {}, {}, {}
    local itemCount = 0

    local function Add(itemID, questID, role)
        if type(itemID) ~= "number" or itemID <= 0 then
            return
        end
        local quests = index[itemID]
        if not quests then
            quests = {}
            index[itemID] = quests
            itemCount = itemCount + 1
        end
        -- A quest can name an item twice: what it hands over is often an objective too, and
        -- which of them it is decides whether the item was that quest's own.
        local had = quests[questID]
        if not had then
            quests[questID] = role
        elseif not had:find(role, 1, true) then
            quests[questID] = had .. ", " .. role
        end
    end

    for position = 1, #ids do
        local questID = ids[position]
        known[questID] = true

        -- { creatures, objects, items, reputation, killCredit, spells }
        local objectives = Get(questID, "objectives")
        if type(objectives) == "table" then
            local items = objectives[3]
            if type(items) == "table" then
                for _, entry in pairs(items) do
                    if type(entry) == "table" then
                        Add(entry[1], questID, "objective")
                    end
                end
            end
            -- Spell objectives name the item that casts the spell: { spellID, text, itemID }
            local spells = objectives[6]
            if type(spells) == "table" then
                for _, entry in pairs(spells) do
                    if type(entry) == "table" then
                        Add(entry[3], questID, "used")
                    end
                end
            end
        end

        -- Not objectives, but still needed to complete the quest
        local required = Get(questID, "requiredSourceItems")
        if type(required) == "table" then
            for _, itemID in pairs(required) do
                Add(itemID, questID, "required")
            end
        end

        -- The item the quest hands over when it is accepted, carried until it is turned in
        -- (a letter, a kit, a cursed relic to take somewhere). Often neither an objective nor
        -- a required item, so nothing above names it.
        Add(Get(questID, "sourceItemId"), questID, "provided")

        -- { npcs, objects, items }
        local startedBy = Get(questID, "startedBy")
        local starterItems = type(startedBy) == "table" and startedBy[3]
        if type(starterItems) == "table" then
            for _, itemID in pairs(starterItems) do
                if type(itemID) == "number" and itemID > 0 then
                    local quests = starters[itemID]
                    if not quests then
                        quests = {}
                        starters[itemID] = quests
                    end
                    quests[questID] = true
                end
            end
        end

        yieldIfNeeded()
    end

    return index, starters, itemCount, #ids, known
end

local function StartBuild(lib)
    provider.state = "building"

    local sliceStart = 0
    local workMs = 0
    local builder = coroutine.create(function()
        return BuildIndex(lib, function()
            if debugprofilestop() - sliceStart >= BUILD_SLICE_MS then
                coroutine.yield()
            end
        end)
    end)

    local function Step()
        sliceStart = debugprofilestop()
        local ok, index, starters, itemCount, questCount, known = coroutine.resume(builder)
        workMs = workMs + (debugprofilestop() - sliceStart)

        if not ok then
            -- Unexpected data shape: leave the quest-log matching in place and say why.
            provider.state = "failed"
            provider.error = tostring(index)
            return
        end

        if coroutine.status(builder) ~= "dead" then
            C_Timer.After(0, Step)
            return
        end

        provider.index = index
        provider.starters = starters
        provider.known = known
        provider.itemCount = itemCount
        provider.questCount = questCount
        provider.buildMs = workMs
        provider.state = "ready"

        CaerdonQuestItems:InvalidateCaches()
        RequestRefresh("quest data", "the index is built")
    end

    -- Never inside the lookup that discovered the library
    C_Timer.After(0, Step)
end

local function EnsureProvider()
    local state = provider.state
    if state ~= "unchecked" and state ~= "missing" then
        return
    end

    -- "missing" is checked again on every lookup: QuestieDB loads after this addon.
    local lib, reason = ResolveLibrary()
    if not lib then
        provider.state = reason
        return
    end

    provider.lib = lib
    GetQuestieModules()
    StartBuild(lib)
end

----------------------------------------------------------------------------------------------
-- Quest eligibility
----------------------------------------------------------------------------------------------

local function GetPlayerContext()
    if playerContext then
        return playerContext
    end

    local enum = provider.lib and provider.lib.Enum
    local _, _, raceID = UnitRace("player")
    local _, classFile, classID = UnitClass("player")

    local raceFlag = type(enum) == "table" and type(enum.raceMaskById) == "table" and enum.raceMaskById[raceID]
    if not raceFlag and raceID then
        raceFlag = 2 ^ (raceID - 1)
    end

    local classFlag = type(enum) == "table" and type(enum.classKeys) == "table" and enum.classKeys[classFile]
    if not classFlag and classID then
        classFlag = 2 ^ (classID - 1)
    end

    -- Profession skill lines. If the client reports IDs this does not recognise, the profession
    -- check is skipped rather than excluding every profession quest.
    local skillLines
    if GetProfessions and GetProfessionInfo then
        local found, recognised = {}, false
        local hasAny = false
        for _, professionIndex in pairs({ GetProfessions() }) do
            local skillLine = select(7, GetProfessionInfo(professionIndex))
            if skillLine then
                hasAny = true
                found[skillLine] = true
                if PROFESSION_SKILL_LINES[skillLine] then
                    recognised = true
                end
            end
        end
        if recognised or not hasAny then
            skillLines = found
        end
    end

    local trivialRange = UnitQuestTrivialLevelRange and UnitQuestTrivialLevelRange("player")
    if type(trivialRange) ~= "number" then
        trivialRange = GetQuestGreenRange and GetQuestGreenRange() or FALLBACK_TRIVIAL_RANGE
    end

    local levelWindow, includeTrivial = UpcomingSettings()
    playerContext = {
        levelWindow = levelWindow,
        includeTrivial = includeTrivial,
        level = UnitLevel("player") or 0,
        raceID = raceID,
        classID = classID,
        raceFlag = raceFlag,
        classFlag = classFlag,
        faction = UnitFactionGroup("player"),
        skillLines = skillLines,
        trivialRange = trivialRange,
    }
    return playerContext
end

local function IsQuestDone(questID)
    return type(questID) == "number" and questID > 0 and C_QuestLog.IsQuestFlaggedCompleted(questID)
end

local function IsQuestDoneOrActive(questID)
    return type(questID) == "number" and questID > 0 and
        (C_QuestLog.IsQuestFlaggedCompleted(questID) or C_QuestLog.IsOnQuest(questID))
end

-- A quest that can be done again (repeatable, daily, weekly, monthly).
local function IsRepeating(questID, Get)
    if HasBit(Get(questID, "specialFlags") or 0, SPECIAL_FLAG_REPEATABLE) then
        return true
    end
    local questFlags = Get(questID, "questFlags") or 0
    for _, flag in ipairs(REPEATING_QUEST_FLAGS) do
        if HasBit(questFlags, flag) then
            return true
        end
    end
    return false
end

-- Whether a quest has quests before it, and whether those are done, in the log, or
-- themselves further along a chain the toon is on: every one of preQuestGroup, and one of
-- preQuestSingle. A first step that is neither done nor in the log is a chain not begun.
local ChainQuestBegun
local function PrerequisitesBegun(questID, Get, seen, budget)
    local has, begun = false, true
    local group = Get(questID, "preQuestGroup")
    if type(group) == "table" then
        for _, beforeID in pairs(group) do
            if type(beforeID) == "number" and beforeID ~= 0 then
                has = true
                if not ChainQuestBegun(math.abs(beforeID), Get, seen, budget) then
                    begun = false
                end
            end
        end
    end
    local single = Get(questID, "preQuestSingle")
    if type(single) == "table" then
        local any, one = false, false
        for _, beforeID in pairs(single) do
            if type(beforeID) == "number" and beforeID ~= 0 then
                any = true
                if ChainQuestBegun(math.abs(beforeID), Get, seen, budget) then
                    one = true
                end
            end
        end
        if any then
            has = true
            begun = begun and one
        end
    end
    return has, has and begun
end

ChainQuestBegun = function(questID, Get, seen, budget)
    if IsQuestDoneOrActive(questID) then
        return true
    end
    if seen[questID] or budget.left <= 0 then
        return false
    end
    seen[questID] = true
    budget.left = budget.left - 1
    return (select(2, PrerequisitesBegun(questID, Get, seen, budget)))
end

-- Where Exalted begins, in points: the top of an ordinary faction's scale.
local EXALTED_POINTS = 42000

-- Where the toon stands with a faction: { kind, value, top, points, name, floor, ceiling, ... }.
-- value is what the quest data's marks for the faction are counted in, and top the highest it
-- goes, by the faction's kind:
--   "points"  an ordinary faction: the client's running total, 0 where Neutral begins and 3000
--             where Friendly does, below 0 for the standings under Neutral. QuestieDB's limits
--             are in it, Questie compares them with the same number (the bar value of the
--             reputation list), and so are AllTheThings'. reaction is the standing's number
--             (4 Neutral, 5 Friendly), floor and ceiling the points that standing begins and
--             ends at.
--   "rank"    a friendship: its rank, the first being 1; rankName is the client's word for it
--   "renown"  a faction with renown: the renown level
-- The last two are AllTheThings' marks alone (retail), compared as it compares them itself.
-- nil where the client has no word on the faction. A method, so that a recording of an item
-- has the answer.
function CaerdonQuestItems:GetFactionStanding(factionID)
    local data = C_Reputation.GetFactionDataByID(factionID)
    if type(data) ~= "table" then
        data = nil
    end

    if C_Reputation.IsMajorFaction and C_MajorFactions and C_MajorFactions.GetMajorFactionData and
        C_Reputation.IsMajorFaction(factionID) then
        local major = C_MajorFactions.GetMajorFactionData(factionID)
        if type(major) == "table" and type(major.renownLevel) == "number" then
            return { kind = "renown", value = major.renownLevel,
                top = type(major.maxLevel) == "number" and major.maxLevel > 0 and major.maxLevel or nil,
                name = major.name or (data and data.name), points = major.renownReputationEarned,
                floor = 0, ceiling = major.renownLevelThreshold }
        end
    end

    local friend = C_GossipInfo and C_GossipInfo.GetFriendshipReputation and
        C_GossipInfo.GetFriendshipReputationRanks and C_GossipInfo.GetFriendshipReputation(factionID)
    if type(friend) == "table" and type(friend.friendshipFactionID) == "number" and friend.friendshipFactionID ~= 0 then
        local ranks = C_GossipInfo.GetFriendshipReputationRanks(factionID)
        if type(ranks) == "table" and type(ranks.currentLevel) == "number" then
            return { kind = "rank", value = ranks.currentLevel,
                top = type(ranks.maxLevel) == "number" and ranks.maxLevel > 0 and ranks.maxLevel or nil,
                name = friend.name or (data and data.name), rankName = friend.reaction, points = friend.standing,
                floor = friend.reactionThreshold, ceiling = friend.nextThreshold }
        end
    end

    if not data or type(data.currentStanding) ~= "number" then
        return nil
    end
    return { kind = "points", value = data.currentStanding, top = EXALTED_POINTS, points = data.currentStanding,
        name = data.name, reaction = data.reaction, floor = data.currentReactionThreshold,
        ceiling = data.nextReactionThreshold }
end

-- The standings with a faction a quest is tied to, by both sources of quest data, each with
-- where the toon stands now: { factionID, name, kind, have, source, standing } and one of
--   below  the quest is offered below this mark, and behind the toon at it
--   from   the quest is offered from this mark on
--   upTo   the quest is a way to gain reputation up to this mark, and offered past it
-- have is the toon's standing in what the mark is counted in (GetFactionStanding's value), nil
-- where the client has no word on the faction. source is the source of quest data the mark
-- is from; other is the other source's mark where it differs ({ factionID, mark }, with
-- otherSource), for the export.
--
-- judge: the source the quest is judged from. Its marks are the ones judged by, and the
-- other source's stand only where it has none of that kind. Get: QuestieDB's reader, nil for
-- a quest it lacks.
--
-- QuestieDB's requiredMaxRep and requiredMinRep are the game's own two bounds, in points.
-- AllTheThings' lower mark (minReputation) is a bound as QuestieDB's is. Its upper one
-- (maxReputation) says how far the quest is a way to gain reputation, which is a bound only
-- below the top of the faction's scale: it has the mark at Exalted on quests that are taken
-- at Exalted (a week's event, a battleground's), and below Exalted its marks are QuestieDB's
-- bounds nearly everywhere both have one (WoW Forever's data: the fair's turn-ins). So at the
-- top it is no word on where the quest stops being offered: it keeps no quest out, and
-- QuestieDB's bound stands where it has one.
local function ReputationMarks(questID, Get, judge)
    local marks
    local function Add(factionID, field, mark, source)
        local standing = CaerdonQuestItems:GetFactionStanding(factionID)
        local entry = { factionID = factionID, source = source, standing = standing,
            name = standing and standing.name, kind = standing and standing.kind or "points",
            have = standing and standing.value }
        entry[field] = mark
        marks = marks or {}
        marks[#marks + 1] = entry
        return entry
    end
    local function Mark(pair)
        if type(pair) == "table" and type(pair[1]) == "number" and type(pair[2]) == "number" then
            return { pair[1], pair[2] }
        end
        return nil
    end
    local function Differs(entry, field, pair)
        return entry.factionID ~= pair[1] or entry[field] ~= pair[2]
    end

    local questieBelow = Get and Mark(Get(questID, "requiredMaxRep")) or nil
    local questieFrom = Get and Mark(Get(questID, "requiredMinRep")) or nil
    local secondFrom, secondUpTo = SecondSource:GetReputationMarks(questID)
    -- AllTheThings' upper mark is a bound below the top of the faction's scale alone.
    local secondBound = false
    if secondUpTo then
        local standing = CaerdonQuestItems:GetFactionStanding(secondUpTo[1])
        secondBound = secondUpTo[2] < (standing and standing.top or EXALTED_POINTS)
    end

    if judge == "AllTheThings" then
        if secondUpTo and secondBound then
            local entry = Add(secondUpTo[1], "below", secondUpTo[2], "AllTheThings")
            if questieBelow and Differs(entry, "below", questieBelow) then
                entry.other, entry.otherSource = questieBelow, "QuestieDB"
            end
        elseif questieBelow then
            Add(questieBelow[1], "below", questieBelow[2], "QuestieDB")
        elseif secondUpTo then
            Add(secondUpTo[1], "upTo", secondUpTo[2], "AllTheThings")
        end
        if secondFrom then
            local entry = Add(secondFrom[1], "from", secondFrom[2], "AllTheThings")
            if questieFrom and Differs(entry, "from", questieFrom) then
                entry.other, entry.otherSource = questieFrom, "QuestieDB"
            end
        elseif questieFrom then
            Add(questieFrom[1], "from", questieFrom[2], "QuestieDB")
        end
        return marks
    end

    if questieBelow then
        local entry = Add(questieBelow[1], "below", questieBelow[2], "QuestieDB")
        if secondUpTo and Differs(entry, "below", secondUpTo) then
            entry.other, entry.otherSource = secondUpTo, "AllTheThings"
        end
    elseif secondUpTo then
        Add(secondUpTo[1], secondBound and "below" or "upTo", secondUpTo[2], "AllTheThings")
    end
    if questieFrom then
        local entry = Add(questieFrom[1], "from", questieFrom[2], "QuestieDB")
        if secondFrom and Differs(entry, "from", secondFrom) then
            entry.other, entry.otherSource = secondFrom, "AllTheThings"
        end
    elseif secondFrom then
        Add(secondFrom[1], "from", secondFrom[2], "AllTheThings")
    end
    return marks
end

-- What a quest's marks of reputation keep it from, said to Block as UpcomingBlocker's rules
-- say it: at a mark the quest is offered below it is behind the toon, though it can be done
-- again and may be an event's; a mark it is offered from and that is not reached keeps it out
-- for now, as a level does, and is no choice of the player's. Points only go up with nearly
-- every faction; where they fall again the check after a change of reputation finds it
-- (CompareWithReputation). Where the client has no word on the faction nothing is kept out.
local function BlockByReputation(marks, Block)
    for _, mark in ipairs(marks or {}) do
        if mark.have then
            if mark.below and mark.have >= mark.below then
                Block("reputation past it", true)
            elseif mark.from and mark.have < mark.from then
                Block("needs reputation")
            end
        end
    end
end

-- Why a quest is kept out whose reputation the toon is not after (InactiveReputation).
local REPUTATION_INACTIVE = "its faction is set to inactive"

-- Whether the toon has moved a faction to Inactive in the reputation window: the player's own
-- word, to the game, that this toon is not working on it (CaerdonRefresh.lua reads it with
-- the standings and keeps it for the toon). A method, so that a scenario has its own answer.
function CaerdonQuestItems:IsFactionInactive(factionID)
    return NS.Refresh ~= nil and NS.Refresh.IsFactionInactive ~= nil and
        NS.Refresh:IsFactionInactive(factionID) == true
end

-- The factions a quest is done for the reputation of, by the source it is judged from:
--   a mark it is offered below, or a way to gain reputation up to (ReputationMarks: below,
--   upTo): such a quest is a turn-in for that faction's reputation by the data's own word
--   for a quest that can be done again, the factions QuestieDB says it gives reputation with
--   (reputationReward, the gains alone)
-- A quest that is done once and has no such mark is not one of these, whatever reputation it
-- gives: nearly every quest gives some with a city, and is done for what else it gives.
-- AllTheThings names no faction a quest gives reputation with; for a quest judged from it
-- that can be done again and has no mark, QuestieDB's are used last (second value: filled).
local function ReputationFactions(questID, Get, judge, marks, repeating)
    local factions, seen = {}, {}
    local function Add(factionID)
        if type(factionID) == "number" and not seen[factionID] then
            seen[factionID] = true
            factions[#factions + 1] = factionID
        end
    end
    for _, mark in ipairs(marks or {}) do
        if mark.below or mark.upTo then
            Add(mark.factionID)
        end
    end
    local filled = false
    if repeating and Get and (judge == "QuestieDB" or #factions == 0) then
        local rewards = Get(questID, "reputationReward")
        if type(rewards) == "table" then
            for _, pair in ipairs(rewards) do
                if type(pair) == "table" and type(pair[1]) == "number" and type(pair[2]) == "number" and pair[2] > 0 then
                    Add(pair[1])
                end
            end
        end
        filled = judge ~= "QuestieDB" and #factions > 0
    end
    return factions, filled
end

-- The factions of a quest that is done for reputation, where the toon has moved every one of
-- them to Inactive: such a quest is not wanted on this toon, by the player's own choice, as
-- one beyond the range of levels is (optedOut). nil where it is done for no faction's
-- reputation, or one of them is still active. Second value: the factions are the other
-- source's (ReputationFactions). Never asked of a quest in the log: that one was taken.
local function InactiveReputation(questID, Get, judge, marks, repeating)
    local factions, filled = ReputationFactions(questID, Get, judge, marks, repeating)
    if #factions == 0 then
        return nil
    end
    for _, factionID in ipairs(factions) do
        if not CaerdonQuestItems:IsFactionInactive(factionID) then
            return nil
        end
    end
    return factions, filled
end

-- The player's other toons of the realm, each as its reputation was last read while it was
-- played (CaerdonRefresh.lua: level, side, values, kinds, inactive). A method, so that a
-- scenario has its own answer.
function CaerdonQuestItems:GetOtherToons()
    return NS.Refresh ~= nil and NS.Refresh.GetOtherToons ~= nil and NS.Refresh:GetOtherToons() or {}
end

-- Whether another toon would still hand in a quest this toon has given up with its factions
-- (entry: the quest's entry of the item's quest info, with inactiveFactions), by what was
-- kept of that toon: true and the faction it is working on, or false and why not. Third: it
-- is below the level the quest asks for, so the item is for it later (as a book is for a
-- toon that can learn it at a later level: one to send all the same).
--   its side is this toon's (mail does not cross sides in classic's rules, and a quest of one
--   side is then that toon's too); it has met one of
--   the quest's factions and has not moved it to Inactive; and it stands where the quest is
--   still offered and still gains: below a mark the quest is offered below or is a way to
--   gain reputation up to, at a mark it is offered from, and below Exalted where the quest
--   has no upper mark.
-- What is not known of another toon keeps it out: a faction it never met, a mark counted in
-- something else than was kept. Not asked: which quests it has done (a turn-in for
-- reputation is one to do again), its race and its class.
local function ToonStillTakes(toon, entry, side)
    if toon.side ~= side then
        return false, "of the other side"
    end
    local later = type(entry.requiredLevel) == "number" and toon.level < entry.requiredLevel
    local working, anyActive
    for _, factionID in ipairs(entry.inactiveFactions or {}) do
        if toon.inactive[factionID] ~= true then
            anyActive = true
            if type(toon.values[factionID]) == "number" then
                working = working or factionID
            end
        end
    end
    if not working then
        return false, anyActive and "has not met the faction" or "has the faction set to inactive too"
    end
    local upper = false
    for _, mark in ipairs(entry.reputation or {}) do
        if mark.below or mark.upTo or mark.from then
            local value = toon.values[mark.factionID]
            if type(value) ~= "number" or (toon.kinds[mark.factionID] or "points") ~= (mark.kind or "points") then
                return false, format("nothing kept of where it stands with faction %d", mark.factionID)
            end
            local top = mark.below or mark.upTo
            if top then
                upper = upper or mark.factionID == working
                if value >= top then
                    return false, format("at %d with faction %d, past %d", value, mark.factionID, top)
                end
            end
            if mark.from and value < mark.from then
                return false, format("at %d with faction %d, the quest asks for %d", value, mark.factionID, mark.from)
            end
        end
    end
    if not upper and (toon.kinds[working] or "points") == "points" and toon.values[working] >= EXALTED_POINTS then
        return false, format("Exalted with faction %d", working)
    end
    return true, working, later
end

-- The player's other toons for an item this toon has given up with its factions (info.givenUp):
-- every toon something is kept of, with whether it would still hand the item in and for which
-- quest and faction, or why not ({ name, level, takes, later, requiredLevel, questID,
-- factionID, reason }). later: only once it has the level the quest asks for (requiredLevel);
-- a quest it is of the level for is the one named where there is one.
local function OtherToonsFor(info)
    local toons = CaerdonQuestItems:GetOtherToons()
    local side = UnitFactionGroup and UnitFactionGroup("player") or nil
    local list = {}
    for _, toon in ipairs(toons) do
        local row = { name = toon.name, level = toon.level, takes = false }
        for _, entry in ipairs(info.quests) do
            if not entry.over and entry.inactiveFactions then
                local takes, word, later = ToonStillTakes(toon, entry, side)
                if takes and (not row.takes or not later) then
                    row.takes, row.questID, row.factionID, row.reason = true, entry.questID, word, nil
                    row.later, row.requiredLevel = later or nil, later and entry.requiredLevel or nil
                    if not later then
                        break
                    end
                elseif not takes then
                    row.reason = row.reason or word
                end
            end
        end
        list[#list + 1] = row
    end
    return list
end

-- The sources a quest is judged from: QuestieDB's reader for a quest it has (nil for one it
-- lacks; while its index is not built yet nothing says which quests it has, and it is asked
-- as though it had every one), and AllTheThings where that is the one to judge the quest:
-- first of the two where it has the quest (first: "QuestieDB" or "AllTheThings", JUDGES_FIRST
-- where nil), or the only one that has it.
local function SourcesFor(questID, first)
    local Get = provider.lib and provider.lib.Quest.Get
    if Get and provider.known ~= nil and not provider.known[questID] then
        Get = nil
    end
    local second = nil
    if (first or JUDGES_FIRST) == "AllTheThings" or not Get then
        if SecondSource:Knows(questID) then
            second = SecondSource
        end
    end
    return Get, second
end

-- What other quests the toon has taken or done mean for this one, by QuestieDB's fields that
-- tie a quest to others: Block(reason, behind) is called for each that keeps it out. For a
-- quest judged from QuestieDB. One judged from AllTheThings is judged by AllTheThings' own
-- ties (its alternatives, its lock criteria, a breadcrumb's next quests, the quest it is
-- listed inside: CaerdonQuestSourceATT.lua, Source:Blocker), and these are asked last, where
-- none of those has the quest behind the toon (JudgeQuest's fill).
local function BlockByOtherQuests(questID, Get, Block)
    local exclusiveTo = Get(questID, "exclusiveTo")
    if type(exclusiveTo) == "table" then
        for _, otherQuestID in pairs(exclusiveTo) do
            if IsQuestDoneOrActive(otherQuestID) then
                -- For good once the other one is done; one in the log can still be abandoned.
                Block("exclusive with quest " .. tostring(otherQuestID), IsQuestDone(otherQuestID) == true)
            end
        end
    end

    -- A later quest of the chain being active or done means this one is behind the toon.
    local nextQuest = Get(questID, "nextQuestInChain")
    if IsQuestDoneOrActive(nextQuest) then
        Block("chain already past it", true)
    end

    -- Only offered while its parent is in progress
    if IsQuestDone(Get(questID, "parentQuest")) then
        Block("parent quest completed", true)
    end

    if IsQuestDone(Get(questID, "availableUntilCompleted")) then
        Block("no longer offered", true)
    end
end

-- Why a quest that is neither in the log nor completed will not be picked up, or nil when it
-- still can be. Second value: the answer depends on bag contents and must not be cached.
-- Third: the quest is behind this toon for good (another faction's, a chain that has gone
-- past it). A blocker that time, a level or a profession can lift does not say that, and
-- neither does one that only says the quest is not offered now.
-- quiet: the client is asked for nothing (QuestClient:GetFacts).
--
-- The reason given is the first one found. Whether the quest is behind the toon is asked of
-- every rule that can say so, whichever was found first: otherwise a quest a chain had gone
-- past would stop being behind the toon when a quest it is exclusive with is accepted, which
-- is found earlier and is not for good.
local function UpcomingBlocker(questID, verdict, Get, quiet)
    local blocker, forGood = nil, false
    -- Whether nothing stands in the way but that the quest can be done again. That keeps it
    -- from being one still to come (what it takes would be wanted for ever), and not from
    -- being started by an item that starts it (verdict.startable).
    local onlyRepeats = true
    -- Every reason, for the export: the first one is the one named, and a later one may be
    -- what puts the quest behind the toon.
    local reasons = {}
    verdict.reasons = reasons
    local function Block(reason, behind, repeats)
        blocker = blocker or reason
        forGood = forGood or behind == true
        if not repeats then
            onlyRepeats = false
        end
        reasons[#reasons + 1] = behind == true and (reason .. ", for good") or reason
    end

    local hiddenReason = CaerdonQuestItems:GetQuestieHiddenReason(questID)
    if hiddenReason then
        Block(hiddenReason)
    end

    if EVENT_QUEST_SORTS[Get(questID, "zoneOrSort") or 0] then
        Block("event quest")
    end

    local player = GetPlayerContext()

    local raceMask = Get(questID, "requiredRaces") or 0
    if raceMask ~= 0 and player.raceFlag then
        local factionOfMask = CLASSIC_FACTION_MASK[raceMask]
        if factionOfMask then
            if factionOfMask ~= player.faction then
                Block("other faction", true)
            end
        elseif not HasBit(raceMask, player.raceFlag) then
            Block("other race", true)
        end
    end

    local classMask = Get(questID, "requiredClasses") or 0
    if classMask ~= 0 and player.classFlag and not HasBit(classMask, player.classFlag) then
        Block("other class", true)
    end

    if IsRepeating(questID, Get) then
        verdict.repeating = true
        Block("repeatable", false, true)
    end

    local requiredSkill = Get(questID, "requiredSkill")
    local skillLine = type(requiredSkill) == "table" and requiredSkill[1]
    if skillLine and PROFESSION_SKILL_LINES[skillLine] and player.skillLines and not player.skillLines[skillLine] then
        Block("profession not learned")
    end

    BlockByOtherQuests(questID, Get, Block)

    -- A standing with a faction the quest is offered up to, or from (ReputationMarks): a
    -- turn-in for reputation is taken only while the toon stands below a mark with the faction.
    verdict.reputation = ReputationMarks(questID, Get, "QuestieDB")
    BlockByReputation(verdict.reputation, Block)
    -- A turn-in for the reputation of factions the toon has moved to Inactive.
    local inactive = InactiveReputation(questID, Get, "QuestieDB", verdict.reputation, verdict.repeating == true)
    if inactive then
        verdict.optedOut = true
        verdict.inactiveFactions = inactive
        Block(REPUTATION_INACTIVE)
    end

    local requiredLevel = Get(questID, "requiredLevel") or 0
    local questLevel = Get(questID, "questLevel") or 0
    verdict.requiredLevel = requiredLevel
    verdict.questLevel = questLevel

    local maxLevel = Get(questID, "requiredMaxLevel") or 0
    if maxLevel > 0 and player.level > maxLevel then
        Block("outleveled", true)
    end

    -- The quest's own level and whether it is trivial are the client's to say, where it has
    -- the quest's data (CaerdonQuestClient.lua); where it has none it is asked for it, the
    -- quest data's level stands meanwhile, and the quest is judged again when the answer
    -- comes (CompareWithClient). It is asked only where its word can change the verdict: not
    -- of a quest that is behind the toon whatever its level, and not of one the level it is
    -- known to ask for keeps out. The level a quest asks for is the quest data's: no client
    -- has a function for it.
    local client, refused
    local function ClientFacts()
        if client == nil then
            client = false
            if not forGood then
                local facts, why, _, no = QuestClient:GetFacts(questID, quiet)
                if facts then
                    client = facts
                    if facts.level > 0 then
                        questLevel = facts.level
                        verdict.levelFromClient = true
                    end
                else
                    verdict.clientState = why
                    refused = no == true
                end
            end
        end
        return client or nil
    end

    -- A later quest of a chain the toon is on is still to come, whatever its level: the
    -- quests before it are followed back, and only for a quest the level would keep out.
    -- Where the data has no level the quest asks for (0: over a hundred of the quests WoW
    -- Forever added, all of level 50 and up), the quest's own level stands in for it. It is
    -- never below the level asked for, so it keeps out no quest the toon is of a level for
    -- by more than the difference between the two.
    local levelKnown = requiredLevel > 0
    if not levelKnown then
        ClientFacts()
    end
    local levelAsked = levelKnown and requiredLevel or questLevel
    local beyondRange = levelAsked > player.level + player.levelWindow and
        not select(2, PrerequisitesBegun(questID, Get, {}, { left = CHAIN_BUDGET }))
    if beyondRange then
        verdict.optedOut = true
        if levelKnown then
            Block(format("needs level %d", requiredLevel))
        else
            Block(format("of level %d, and the level it asks for is not known", questLevel))
        end
    end
    if not player.includeTrivial then
        local facts = not (beyondRange and levelKnown) and ClientFacts() or nil
        local trivial
        if facts then
            trivial = facts.trivial
        else
            -- Zero and negative quest levels scale with the toon
            trivial = questLevel > 0 and questLevel < player.level - player.trivialRange
        end
        if trivial then
            verdict.optedOut = true
            Block("trivial at this level")
        end
    end

    -- A quest the client refuses the data of is not in the game now, which is no word on
    -- whether it will be. The client is asked that of a quest that would give an item its
    -- icon: one nothing keeps out, or nothing but that it can be done again (which an item
    -- that starts it is still marked for). Of no other; where it was asked for the quest's
    -- level above, it has said this with it. Nothing waits for the answer: the quest is judged
    -- again when it comes (CompareWithClient).
    if blocker == nil or onlyRepeats then
        local onlyThis = client == nil
        ClientFacts()
        verdict.askedForPresence = onlyThis and verdict.clientState ~= nil or nil
    end
    if refused then
        verdict.refusedByClient = true
        Block(NOT_IN_GAME)
    end
    verdict.questLevel = questLevel

    if blocker then
        verdict.startable = onlyRepeats
        return blocker, false, forGood
    end

    -- An item that starts it can: whether the toon has that item is asked of what its
    -- objectives are worth below, and is no question for the item itself.
    verdict.startable = true

    -- A quest only an item can start is not upcoming unless that item is already owned.
    local startedBy = Get(questID, "startedBy")
    if type(startedBy) == "table" then
        local hasGiver = (type(startedBy[1]) == "table" and next(startedBy[1]) ~= nil) or
            (type(startedBy[2]) == "table" and next(startedBy[2]) ~= nil)
        local starterItems = startedBy[3]
        if not hasGiver and type(starterItems) == "table" and next(starterItems) ~= nil then
            for _, starterItemID in pairs(starterItems) do
                -- Asked off C_Item at the time, which both clients have: a function taken
                -- into a local as this file loads is one the test addon's recorder cannot
                -- hear, and a recording of such an item then lacks the answer.
                if (C_Item.GetItemCount(starterItemID, true) or 0) > 0 then
                    return nil, true
                end
            end
            return "starter item not owned", true
        end
    end

    return nil
end

-- One quest judged from the client and the quest data as they are now; nothing is kept.
-- Second value: the answer depends on what is in the bags and must not be kept.
-- verdict.over: the quest is behind this toon, done or never to be taken. A quest that is
-- done and can be done again is not, and without quest data nothing says which it is.
-- verdict.startable: an item that starts the quest would start it: it is neither in the log
-- nor done, and nothing keeps it from the toon but that it can be done again (which keeps a
-- quest from being one still to come) or that the toon has no item that starts it. The
-- player's range of levels and trivial quests left out hold here as they do for a quest still
-- to come. This is the quest data's word, for a copy the toon does not hold; for the quest the
-- client names for a copy in a bag slot the client's word stands (GetItemQuestInfo), which is
-- also all there is for a quest no data is known for.
-- verdict.done: the client flags the quest as completed.
-- verdict.refusedByClient: the client has refused the quest's data, and that keeps it out
-- (NOT_IN_GAME), whichever source it was judged from.
-- verdict.source: the source of quest data it was judged from, "QuestieDB" or "AllTheThings";
-- nil where neither has the quest.
--
-- first: which source judges a quest both have (JUDGES_FIRST where nil). Each judges from
-- its own data. What the other one is used for comes last, and only where the judging one has
-- no word on the fact; for a quest judged from AllTheThings that is the level it asks for
-- (levelFilled), the quest's own level until the client has said it (levelStoodIn), a mark of
-- reputation of a kind AllTheThings has none of (the mark's source), QuestieDB's ties to other
-- quests where none of AllTheThings' own has the quest behind the toon (otherQuestsFilled),
-- and QuestieDB's name for the quest where the client holds none.
-- quiet: the client is asked for nothing. For a verdict beside the one the icons are made
-- from (CompareSources); nothing of such a verdict is kept either.
local function JudgeQuest(questID, first, quiet)
    local verdict = { questID = questID, eligible = false, isActive = false, over = false }

    local Get, second = SourcesFor(questID, first)
    local judge = second and "AllTheThings" or (Get and "QuestieDB") or nil
    verdict.source = judge
    local volatile = false

    local ok, failure = pcall(function()
        if second then
            -- AllTheThings' names for quests are the client's, which has one while it holds
            -- the quest's data.
            local title = C_QuestLog.GetTitleForQuestID(questID)
            if type(title) ~= "string" or title == "" then
                title = nil
            end
            verdict.name = title or (Get and Get(questID, "name")) or nil
        else
            verdict.name = (Get and Get(questID, "name")) or C_QuestLog.GetTitleForQuestID(questID)
        end

        if C_QuestLog.IsOnQuest(questID) then
            verdict.isActive = true
            verdict.eligible = true
            verdict.reason = "in quest log"
        elseif C_QuestLog.IsQuestFlaggedCompleted(questID) then
            verdict.reason = "completed"
            verdict.done = true
            if second then
                verdict.repeating = second:IsRepeating(questID)
            else
                verdict.repeating = Get ~= nil and IsRepeating(questID, Get)
            end
            verdict.over = judge ~= nil and not verdict.repeating
            -- One to do again is named in its item's tooltip, with its level as any other.
            if verdict.repeating and second then
                -- The level it asks for is AllTheThings', the quest's own the client's where
                -- it holds the quest's data (not asked for here: the level is for showing);
                -- QuestieDB's where neither has one.
                verdict.requiredLevel = second:GetRequiredLevel(questID)
                local facts = QuestClient:GetFacts(questID, true)
                if facts and facts.level > 0 then
                    verdict.questLevel, verdict.levelFromClient = facts.level, true
                end
                if Get then
                    if verdict.requiredLevel == nil then
                        verdict.requiredLevel = Get(questID, "requiredLevel")
                        verdict.levelFilled = verdict.requiredLevel ~= nil or nil
                    end
                    if verdict.questLevel == nil then
                        verdict.questLevel = Get(questID, "questLevel")
                        verdict.levelStoodIn = verdict.questLevel ~= nil or nil
                    end
                end
            elseif verdict.repeating and Get then
                verdict.questLevel = Get(questID, "questLevel")
                verdict.requiredLevel = Get(questID, "requiredLevel")
            end
            -- One to do again is behind the toon all the same at the standing it is offered
            -- below: a daily is flagged as done for the day it was done on.
            if verdict.repeating then
                verdict.reputation = ReputationMarks(questID, Get, judge)
                BlockByReputation(verdict.reputation, function(_, behind)
                    verdict.over = verdict.over or behind == true
                end)
                -- And not wanted where its factions are ones the toon is not after.
                local inactive, filled = InactiveReputation(questID, Get, judge, verdict.reputation, true)
                if inactive then
                    verdict.optedOut = true
                    verdict.inactiveFactions = inactive
                    verdict.factionsFilled = filled or nil
                end
            end
        elseif second then
            -- Its marks of reputation: AllTheThings' own, QuestieDB's of a kind it has none
            -- of (ReputationMarks).
            verdict.reputation = ReputationMarks(questID, Get, "AllTheThings")
            local said = second:Blocker(questID, GetPlayerContext(), {
                quiet = quiet,
                -- True where the quest is a turn-in for the reputation of factions the
                -- toon has moved to Inactive, which is the player's own choice.
                reputation = function(Block, repeating)
                    BlockByReputation(verdict.reputation, Block)
                    local inactive, filled = InactiveReputation(questID, Get, "AllTheThings", verdict.reputation,
                        repeating == true)
                    if inactive then
                        verdict.inactiveFactions = inactive
                        verdict.factionsFilled = filled or nil
                        Block(REPUTATION_INACTIVE)
                        return true
                    end
                    return false
                end,
                -- What QuestieDB has for the quest, each used last and only where
                -- AllTheThings has no word of its own (Source:Blocker).
                fill = Get and {
                    requiredLevel = Get(questID, "requiredLevel"),
                    questLevel = Get(questID, "questLevel"),
                    otherQuests = function(Block)
                        BlockByOtherQuests(questID, Get, Block)
                    end,
                } or nil,
            })
            local blocker = said.blocker
            volatile = said.dependsOnBags == true
            verdict.reasons = said.reasons or {}
            verdict.otherQuestsFilled = said.otherQuestsFilled
            verdict.restsOn = said.restsOn
            verdict.eligible = blocker == nil
            verdict.reason = blocker or "upcoming"
            verdict.over = blocker ~= nil and said.forGood == true
            verdict.startable = said.startable == true
            verdict.repeating = said.repeating == true
            verdict.requiredLevel = said.minLevel
            verdict.levelFilled = said.levelFilled == true or nil
            verdict.optedOut = said.optedOut == true
            verdict.refusedByClient = said.refused == true or nil
            -- What the client said of it, or why it has not: AllTheThings has no quest level.
            local client = said.client
            if client then
                verdict.questLevel = client.level
                verdict.levelFromClient = client.level ~= nil and not client.stoodIn
                verdict.levelStoodIn = client.stoodIn == true or nil
                verdict.clientState = client.state
                verdict.askedForPresence = client.forPresence == true and client.state ~= nil or nil
                -- The client's answer is on its way, and no data has a level to judge the
                -- quest by meanwhile: at the level cap nearly every older quest turns out
                -- trivial, and an icon drawn now would be taken away a second later (seen on
                -- retail). So the verdict is not for drawing yet: the item waits for the
                -- answer (GetItemQuestInfo's waitingFor), and the verdict is not kept.
                verdict.pending = client.waiting == true
                volatile = volatile or verdict.pending
            end
            -- Where the client was not asked, since its word could not change the verdict,
            -- the quest's level is QuestieDB's, for showing it.
            if verdict.questLevel == nil and Get then
                local questLevel = Get(questID, "questLevel")
                if type(questLevel) == "number" and questLevel > 0 then
                    verdict.questLevel = questLevel
                end
            end
        elseif not Get then
            verdict.reason = "no quest data"
        else
            local blocker, dependsOnBags, forGood = UpcomingBlocker(questID, verdict, Get, quiet)
            volatile = dependsOnBags or false
            verdict.eligible = blocker == nil
            verdict.reason = blocker or "upcoming"
            verdict.over = blocker ~= nil and forGood == true
        end
    end)

    if not ok then
        verdict.eligible = false
        verdict.isActive = false
        verdict.over = false
        verdict.reason = "error: " .. tostring(failure)
    end
    if verdict.askedForPresence and not quiet then
        askedForPresence[questID] = true
    end

    return verdict, volatile
end

-- How many of each item a quest that is not in the log takes, by the client's own objectives
-- for it: questID -> { [item name] = count }. A quest's objectives do not change, and the
-- client drops a quest's data again, so what was read stands for the session.
-- clientCountsWhole: every item objective of the quest had its text when it was read, so an
-- item it does not name is one it does not take, and the quest is not read again.
local clientCounts, clientCountsWhole = {}, {}

-- The client's count of an item for a quest that is not in the log. nil where it has none;
-- second value: its answer is on its way and may be waited for.
-- mayAsk: the client is asked for the quest's data where it does not hold it.
local function ClientCount(questID, itemName, mayAsk)
    local counts = clientCounts[questID]
    if counts and counts[itemName] then
        return counts[itemName]
    end
    if clientCountsWhole[questID] then
        return nil
    end
    local objectives, _, waiting = QuestClient:GetObjectives(questID, mayAsk)
    if not objectives then
        return nil, waiting == true
    end
    counts = counts or {}
    clientCounts[questID] = counts
    local whole = true
    for _, objective in ipairs(objectives) do
        if type(objective) == "table" and objective.type == "item" then
            -- An objective's text names its item only while the client has the item's data.
            local name = ObjectiveItemName(objective.text)
            if not name then
                whole = false
            elseif type(objective.numRequired) == "number" and objective.numRequired > 0 then
                counts[name] = objective.numRequired
            end
        end
    end
    clientCountsWhole[questID] = whole or nil
    return counts[itemName]
end

-- Whether a quest can be done again, for a quest in the log too (a verdict says it only of
-- a quest that is not). By either source's data, on purpose: this is asked for what a count
-- bounds (GetItemQuestInfo's takesForEver), and a quest one of them has as one to do again
-- is not one to call a pile left over by.
local function CanBeDoneAgain(questID)
    local Get = provider.lib and provider.lib.Quest.Get
    local ok, again = pcall(function()
        return (Get ~= nil and IsRepeating(questID, Get)) or SecondSource:IsRepeating(questID) == true
    end)
    return ok and again == true
end

local function EvaluateQuest(questID)
    local verdict = verdicts[questID]
    if verdict then
        return verdict
    end

    local volatile
    verdict, volatile = JudgeQuest(questID)
    if not volatile then
        verdicts[questID] = verdict
    end
    answered[questID] = verdict
    if verdict.restsOn and verdict.restsOn.collection then
        restsOnCollection = true
    end
    return verdict
end

-- What a verdict means for an icon, which is all a quest event or the client's word is
-- compared on. "Behind it" is apart from "not wanted": a Quest-class item keeps its icon
-- through the second and loses it with the first. And "kept out by the options" is apart from
-- "not wanted": where that is all that is left for an item, its class gives it no quest icon.
-- And "to be started" is apart from it too: an item that starts such a quest is one to act on
-- (a quest that can be done again, one only an item starts), and stops being one when the
-- quest is done, which may be within one run of events of its being taken.
--
-- A quest the client named for a copy in the bags is one to be started for as long as it is
-- neither in the log nor done nor kept out by the options, whatever else the quest data says
-- of it (GetItemQuestInfo, the client's word): were it "behind it" before and after, its
-- being taken and done in one run of events would be no change.
local function StateOf(verdict)
    if verdict.isActive then
        return "in the log"
    elseif verdict.eligible then
        return "upcoming"
    elseif namedByClient[verdict.questID] and not verdict.done and not verdict.optedOut then
        return "to be started"
    end
    return verdict.over and "behind it" or verdict.optedOut and "kept out by the options" or
        verdict.startable and "to be started" or "not wanted"
end

-- The check after a run of quest events (accepted, removed, turned in): what differs from
-- what was answered since the caches were last dropped, in words, or nil.
--
-- Most quests take no item that is carried or shown, and their events change no icon. An
-- icon follows from two things here: whether a quest it was asked about is in the log, still
-- to come, behind the toon or none of those, and which items the log's objectives name. Both
-- are read again. Every
-- answered quest is judged again, not only the quest of the event: that one can decide about
-- others (the one before it in a chain, one it excludes, one offered only until it is done).
function CaerdonQuestItems:CompareWithAnswers()
    -- A new quest's objectives may have no text yet; QUEST_LOG_UPDATE tries again from zero.
    questLog.rescanAttempts = 0

    local before, after = {}, {}

    -- A log that was not read since the caches were dropped has answered nothing.
    if not questLog.dirty then
        AddNamesReading(questLog.itemNames, before)
        questLog.dirty = true
        EnsureQuestLog()
        AddNamesReading(questLog.itemNames, after)
    end

    for questID, answer in pairs(answered) do
        local verdict, volatile = JudgeQuest(questID)
        local key = "quest " .. questID
        -- No icon was made from a verdict that waited for the client: its item's button
        -- waits too, and is asked again when the answer is in.
        if not answer.pending then
            before[key], after[key] = StateOf(answer), StateOf(verdict)
        end
        -- Where nothing differs the new verdict stands in: its reason is the export's.
        answered[questID] = verdict
        verdicts[questID] = not volatile and verdict or nil
    end

    return NS.Refresh:Difference(before, after)
end

-- The client has answered for these quests (CaerdonQuestClient.lua): their data has come, or
-- it has refused it. Each one that was answered since the caches were last dropped is judged
-- again, now with the client's word on its level and on trivial, or with its refusal, and the
-- icons are drawn again only where that is another answer for an icon than the quest data's
-- was. Only these quests: a quest's level decides about no other quest, and neither does its
-- being in the game.
--
-- Returns what differs, in words, or nil; for the tests and the counters.
function CaerdonQuestItems:CompareWithClient(questIDs)
    local startedAt = debugprofilestop()
    local before, after = {}, {}
    for _, questID in ipairs(questIDs) do
        local answer = answered[questID]
        if answer then
            local verdict, volatile = JudgeQuest(questID)
            local key = "quest " .. questID
            -- What the icons on screen were made from: what was noted when the answer came,
            -- before the buttons that waited for it judged the quest anew. No icon was made
            -- from a verdict that waited for this answer: the buttons that waited are asked
            -- again by the quest client, with no refresh.
            local was = drawnAs[questID]
            if was == nil and not answer.pending then
                was = StateOf(answer)
            end
            if was then
                before[key], after[key] = was, StateOf(verdict)
            end
            -- Where nothing differs the new verdict stands in: its level is the export's.
            answered[questID] = verdict
            verdicts[questID] = not volatile and verdict or nil
            clientHistory.judged = clientHistory.judged + 1
        end
        drawnAs[questID] = nil
    end

    local what = NS.Refresh:Difference(before, after)
    clientHistory.checks = clientHistory.checks + 1
    local spent = debugprofilestop() - startedAt
    clientHistory.ms = clientHistory.ms + spent
    if spent > clientHistory.longestMs then
        clientHistory.longestMs = spent
    end
    if what then
        clientHistory.changes = clientHistory.changes + 1
        clientHistory.lastChange = what
        if CaerdonWardrobe and CaerdonWardrobe.RefreshItems then
            CaerdonWardrobe:RefreshItems("quest data", "the client's word: " .. what)
        end
    end
    return what
end

-- The check after a change of reputation: the quests answered since the caches were last
-- dropped that are offered from or up to a standing with a faction are judged again, and what
-- differs for an icon is said in words, or nil. A standing's points change with every kill
-- and turn-in, and they decide about a quest only where they cross its mark, which is no
-- change of the standing's name (CaerdonRefresh.lua watches those). Only these quests: a
-- quest's reputation decides about no other quest.
function CaerdonQuestItems:CompareWithReputation()
    local before, after = {}, {}
    for questID, answer in pairs(answered) do
        if answer.reputation or (answer.restsOn and answer.restsOn.reputation) then
            local verdict, volatile = JudgeQuest(questID)
            local key = "quest " .. questID
            if not answer.pending then
                before[key], after[key] = StateOf(answer), StateOf(verdict)
            end
            answered[questID] = verdict
            verdicts[questID] = not volatile and verdict or nil
        end
    end
    return NS.Refresh:Difference(before, after)
end

-- The check after something a lock criterion is about has changed: a spell learned
-- ("spell"), an achievement earned ("achievement"). The quests answered since the caches were
-- last dropped whose verdict rests on that (verdict.restsOn: AllTheThings' lock criteria, the
-- quest's own or those of the quest a breadcrumb leads to) are judged again, and what differs
-- for an icon is said in words, or nil. Only these quests: nearly no quest has such a
-- criterion, and the events come for every spell and achievement a toon gains.
function CaerdonQuestItems:CompareWithLocks(kind)
    local before, after = {}, {}
    for questID, answer in pairs(answered) do
        if answer.restsOn and answer.restsOn[kind] then
            local verdict, volatile = JudgeQuest(questID)
            local key = "quest " .. questID
            if not answer.pending then
                before[key], after[key] = StateOf(answer), StateOf(verdict)
            end
            answered[questID] = verdict
            verdicts[questID] = not volatile and verdict or nil
        end
    end
    return NS.Refresh:Difference(before, after)
end

-- The reputation a quest is about, for showing it under the quest's name: the factions of its
-- marks by either source of quest data (ReputationMarks: below, from, upTo), then those
-- QuestieDB says it gives reputation with (reward: the points), a faction once, each with
-- where the toon stands now (GetFactionStanding's table, with factionID). Read when asked,
-- since a standing's points move without any verdict changing. nil where neither source has
-- any of it for the quest, or the client has no word on the factions.
function CaerdonQuestItems:GetQuestReputation(questID)
    local Get, second = SourcesFor(questID)
    local judge = second and "AllTheThings" or "QuestieDB"
    local list, byFaction = {}, {}
    local function Of(factionID, standing)
        local known = byFaction[factionID]
        if known == nil then
            known = standing or self:GetFactionStanding(factionID) or false
            byFaction[factionID] = known
            if known then
                known.factionID = factionID
                list[#list + 1] = known
            end
        end
        return known or nil
    end
    local ok = pcall(function()
        for _, mark in ipairs(ReputationMarks(questID, Get, judge) or {}) do
            local standing = mark.standing and Of(mark.factionID, mark.standing)
            if standing then
                standing.below = standing.below or mark.below
                standing.from = standing.from or mark.from
                standing.upTo = standing.upTo or mark.upTo
            end
        end
        local rewards = Get and Get(questID, "reputationReward")
        if type(rewards) == "table" then
            for _, pair in ipairs(rewards) do
                if type(pair) == "table" and type(pair[1]) == "number" and type(pair[2]) == "number" and pair[2] > 0 then
                    local standing = Of(pair[1])
                    if standing then
                        standing.reward = pair[2]
                    end
                end
            end
        end
    end)
    return ok and #list > 0 and list or nil
end

-- Through the table, so that the counters' wrapper is the one called.
QuestClient.OnAnswers = function(questIDs)
    CaerdonQuestItems:CompareWithClient(questIDs)
end

-- One quest's answer is in, and the buttons that waited for it are asked again in a moment,
-- before the run of answers is compared. What was kept of the quest was judged without the
-- answer, so it is dropped: those buttons are drawn from the quest judged with it, and not
-- with an icon the comparison takes away half a second later. What the other buttons were
-- drawn from is noted for that comparison.
QuestClient.BeforeRetry = function(questID)
    local answer = answered[questID]
    if answer then
        if drawnAs[questID] == nil and not answer.pending then
            drawnAs[questID] = StateOf(answer)
        end
        verdicts[questID] = nil
    end
end

-- Forgets what the client said of quests this session, which a refresh rightly keeps. For the
-- test addon's recorder: a replay starts a session of its own.
function CaerdonQuestItems:ForgetClientAnswers()
    QuestClient:Forget()
    wipe(clientCounts)
    wipe(clientCountsWhole)
end

----------------------------------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------------------------------

local function SortQuests(left, right)
    if left.isActive ~= right.isActive then
        return left.isActive
    end
    if left.eligible ~= right.eligible then
        return left.eligible
    end
    return left.questID < right.questID
end

-- Whether a quest handed the item over, by what the item is to it. QuestieDB says so
-- ("provided", its sourceItemId). AllTheThings has one list for a quest's own items (qis,
-- "quest item"): nearly all of them are what the quest hands over (843 of 926 on WoW Forever
-- are QuestieDB's sourceItemId for the same quest), so one is read as handed over unless
-- something says the quest takes it: its cost or an objective of its own, or QuestieDB's word
-- where that has the quest too.
local TAKEN_ROLES = { ["objective"] = true, ["required"] = true, ["used"] = true, ["turned in"] = true,
    ["quest log objective"] = true }
local function IsHandedOver(role)
    local questItem, taken = false, false
    for part in tostring(role):gmatch("[^,]+") do
        part = strtrim(part)
        if part == "provided" then
            return true
        end
        questItem = questItem or part == "quest item"
        taken = taken or TAKEN_ROLES[part] == true
    end
    return questItem and not taken
end

-- "turned in" and "objective, provided" -> "turned in, objective, provided".
local function JoinRoles(first, second)
    local joined = first
    for part in second:gmatch("[^,]+") do
        part = strtrim(part)
        if not joined:find(part, 1, true) then
            joined = joined .. ", " .. part
        end
    end
    return joined
end

-- The quests the two sources name for an item: those that take it (questID -> role) and
-- those it starts (questID -> true). nil for either when there are none. QuestieDB's are
-- from the index built over every quest, and there are none of them while there is no index.
function CaerdonQuestItems:GetIndexedQuests(itemID)
    if not itemID then
        return nil, nil
    end
    local indexed = provider.index and provider.index[itemID] or nil
    local started = provider.starters and provider.starters[itemID] or nil

    -- What AllTheThings names beside that. The index's tables are not written to. Where
    -- both name a quest for the item, what the item is to it is said by the source the
    -- quest is judged from, and what the other adds to that comes after (QuestieDB's
    -- "provided" or "objective" for what AllTheThings has as a quest's item: IsHandedOver).
    local takes, starts = SecondSource:GetItemQuests(itemID)
    if takes then
        local merged = {}
        for questID, role in pairs(indexed or {}) do
            merged[questID] = role
        end
        for questID, role in pairs(takes) do
            local had = merged[questID]
            if not had then
                merged[questID] = role
            elseif JUDGES_FIRST == "AllTheThings" then
                merged[questID] = JoinRoles(role, had)
            else
                merged[questID] = JoinRoles(had, role)
            end
        end
        indexed = merged
    end
    if starts then
        local merged = {}
        for questID in pairs(started or {}) do
            merged[questID] = true
        end
        for questID in pairs(starts) do
            merged[questID] = true
        end
        started = merged
    end
    return indexed, started
end

-- Whether a source of quest data is there to ask: QuestieDB's index is built, or AllTheThings'
-- data can be read. Without one, that no quest is known for an item says nothing.
function CaerdonQuestItems:HasQuestData()
    EnsureProvider()
    return provider.state == "ready" or SecondSource:IsReady() == true
end

-- What the client itself says about the item in a bag slot, as Blizzard's bags read it for
-- their quest border and bang: { isQuestItem, questID, isActive }, where questID is the quest
-- the item starts and isActive whether that quest is in the log. nil where the client has no
-- answer. The quest it names is handed to GetItemQuestInfo with the item (the item's
-- GetQuestItemInfo does), which is how a copy in the bags is known to start a quest where no
-- quest data says so; isQuestItem is read for the export and the test addon alone.
function CaerdonQuestItems:GetSlotQuestInfo(bag, slot)
    local ask = C_Container and C_Container.GetContainerItemQuestInfo
    if not ask or bag == nil or slot == nil then
        return nil
    end
    local info = ask(bag, slot)
    return type(info) == "table" and info or nil
end

-- How many levels ahead of the toon a quest still counts as coming, by the player's setting
-- (a large number for "any"). For a quest's item no quest is known for, whose own required
-- level is all there is to go by (CaerdonItemMixin:IsQuestItemBeyondRange).
-- How many of an item the toon holds where a quest's count is made up from: its bags and its
-- banks, as the count in GetItemQuestInfo asks. For showing it beside what the quests take.
function CaerdonQuestItems:GetHeldCount(itemID)
    local owned = itemID and C_Item.GetItemCount(itemID, true, false, true, true)
    return type(owned) == "number" and owned or 0
end

-- The level of a quest in the log, for showing it: the client's, which has the data of every
-- quest in the log. nil where it has none.
function CaerdonQuestItems:GetLogQuestLevel(questID)
    return QuestClient:GetLevelHeld(questID)
end

function CaerdonQuestItems:GetUpcomingLevelWindow()
    return (UpcomingSettings())
end

-- Returns nil when no known quest takes the item. Otherwise:
--   hasQuestValue  an unfinished quest that applies to this toon takes the item (honours the
--                  "upcoming quests" setting)
--   isActive       a quest in the log takes it
--   isUpcoming     a quest the toon has not accepted yet takes it
--   isOver         every quest known for it is behind the toon: done, or never to be taken.
--                  False while one of them is only out of reach for now (a level, a
--                  profession, an event) or can be done again. One that can be done again
--                  does not count (setAside) where a quest that handed the item over is
--                  behind the toon.
--   repeatableLeft isOver is true by that alone: a quest that can be done again still takes
--                  the item.
--   keptOutByOptions  every quest not behind the toon is beyond the player's range of levels,
--                  trivial where those are not wanted, or a turn-in for the reputation of
--                  factions the toon has moved to Inactive (optedOut on each; inactiveFactions
--                  on the last kind)
--   givenUp        keptOutByOptions is true by the last kind alone: every quest not behind the
--                  toon is a turn-in for factions it has moved to Inactive. A quest's item by
--                  its class is then judged as one whose quests are behind the toon
--   otherToons     with givenUp: the player's other toons something is kept of, each with
--                  whether it would still hand the item in ({ name, level, takes, later,
--                  requiredLevel, questID, factionID, reason }; ToonStillTakes; later: once
--                  it has the level the quest asks for); wantedBy: those that would, the
--                  ones of the level first, nil where none
--   waitingFor     a quest ID: the client was asked about that quest and has not answered,
--                  and nothing else says whether it is trivial, or how many of the item it
--                  takes is the client's to say, so what is above is not for drawing yet
--                  (GetCaerdonStatus puts the item's verdict off for it)
--   needed         how many of the item the quests that give it quest value take, all told:
--                  each one's count is known (count and countSource on the quest's entry:
--                  a quest log objective's own, the client's objectives for a quest that is
--                  not in the log, or else AllTheThings' cost) and none of them can be done
--                  again. nil where one of them does not say, so that nothing is
--                  known to be left over (CaerdonQuestPiles)
--   neededAtLeast  where needed is nil: what the quests that do say take between them, one
--                  turn of a quest that can be done again counted, and for a quest that takes
--                  the item only as what its own items are made of, what that comes to at the
--                  least (countAtLeast on the quest's entry: AllTheThings, GetMadeCount). The
--                  least to keep; nothing is judged by it, the tooltip's last row has it
--                  ("7/65+")
--   starts         the item is one to act on: it starts a quest the toon has neither done nor
--                  taken and can take (startable; or, for the quest the client names for a
--                  copy in a bag slot, one that is not kept out by the player's options,
--                  whatever else the quest data says of it), and no quest that is not behind
--                  the toon is anything else to it (one that takes it without being started
--                  by it, one in the log). { questID, requiredLevel, belowLevel }: the quest, the
--                  level it asks for where the data has one, and whether the toon is below
--                  it. Of several the one the toon is of a level for comes first. Not under
--                  the option for quests not picked up yet: that one is about what a quest
--                  will ask for.
--   quests         every candidate quest with its verdict, the rejected ones included:
--                  { questID, name, role, source, isActive, eligible, over, repeating, setAside,
--                  reason, reasons, requiredLevel, questLevel, levelFromClient, levelStoodIn,
--                  levelFilled, clientState, refusedByClient, starts, startsByClient,
--                  startable, done, canStart, inactiveFactions, factionsFilled }; source is the source of quest data it was
--                  judged from, clientState says why the client had no word where it was
--                  wanted, refusedByClient that its refusal keeps the quest out, canStart
--                  that this item or copy would start the quest. For a quest judged from
--                  AllTheThings, levelStoodIn: its level is QuestieDB's until the client has
--                  said it; levelFilled: the level it asks for is QuestieDB's
--
-- startsQuestID: false where the client answered for the copy's bag slot and named no quest:
-- a quest the quest data has the item start is then one the copy is carried to (the entry's
-- and the starter's carried), which using it does not start. Otherwise
-- startsQuestID: the quest the client says this copy starts, for a copy in a bag slot
-- (GetSlotQuestInfo). It is a quest of the item's like one the quest data names, also where
-- no quest data is loaded or the data does not tie the item to it.
--
-- whatIf: { first, verdicts }: the same answer as it would be with that source judging the
-- quests both have (JudgeQuest's first), made beside the one the icons are drawn from: the
-- client is asked for nothing, and nothing is kept but in whatIf.verdicts (questID ->
-- verdict, the caller's own table, for a run over many items). For CompareItemSources.
function CaerdonQuestItems:GetItemQuestInfo(itemID, itemName, startsQuestID, whatIf)
    EnsureQuestLog()
    EnsureProvider()

    -- false: the client answered for the copy's bag slot and named no quest.
    local clientNamesNone = startsQuestID == false
    if type(startsQuestID) ~= "number" or startsQuestID <= 0 then
        startsQuestID = nil
    end
    local nameMatches = itemName and questLog.itemNames[itemName]
    local indexed, started = self:GetIndexedQuests(itemID)
    -- A quest in the log that takes what a recipe of the toon's makes of it.
    local crafted = EnsureCraftPlan().byReagent[itemID]
    if not nameMatches and not indexed and not started and not startsQuestID and not crafted then
        return nil
    end

    local info = { hasQuestValue = false, isActive = false, isUpcoming = false, isOver = true, quests = {} }
    local byQuest = {}

    local function Add(questID, role, starts)
        local entry = byQuest[questID]
        if entry then
            entry.role = entry.role .. ", " .. role
            entry.starts = entry.starts or starts == true
            return
        end

        local verdict
        if whatIf then
            verdict = whatIf.verdicts and whatIf.verdicts[questID]
            if not verdict then
                verdict = JudgeQuest(questID, whatIf.first, true)
                if whatIf.verdicts then
                    whatIf.verdicts[questID] = verdict
                end
            end
        else
            verdict = EvaluateQuest(questID)
        end
        entry = {
            questID = questID,
            name = verdict.name,
            role = role,
            isActive = verdict.isActive,
            eligible = verdict.eligible,
            over = verdict.over,
            source = verdict.source,
            optedOut = verdict.optedOut == true,
            repeating = verdict.repeating == true,
            reason = verdict.reason,
            reasons = verdict.reasons,
            requiredLevel = verdict.requiredLevel,
            questLevel = verdict.questLevel,
            levelFromClient = verdict.levelFromClient == true,
            levelStoodIn = verdict.levelStoodIn == true,
            levelFilled = verdict.levelFilled == true,
            otherQuestsFilled = verdict.otherQuestsFilled,
            clientState = verdict.clientState,
            refusedByClient = verdict.refusedByClient == true,
            reputation = verdict.reputation,
            inactiveFactions = verdict.inactiveFactions,
            factionsFilled = verdict.factionsFilled == true,
            pending = verdict.pending == true,
            starts = starts == true,
            startable = verdict.startable == true,
            done = verdict.done == true,
        }
        byQuest[questID] = entry
        info.quests[#info.quests + 1] = entry

        if verdict.isActive then
            info.isActive = true
        elseif verdict.eligible then
            info.isUpcoming = true
        end
        if not verdict.over then
            info.isOver = false
        end
    end

    if indexed then
        for questID, role in pairs(indexed) do
            Add(questID, role)
        end
    end
    -- What the quest data has as started by the item. For the copy in a bag slot that the
    -- client names no quest for, it is a quest the item is carried to and not one that using
    -- it starts (entry.carried): AllTheThings has an item a quest is offered for as one of
    -- the quest's providers, which reads as a starter (a sealed crate of WoW Forever, which
    -- is brought to the one who takes it and does nothing when used; a Good Luck
    -- Half-Charm). Of the items the test addon saw in bag slots, the client named the quest
    -- of every one that starts one. Whether the quest is one to act on is judged as a
    -- starter's is all the same; only the icon differs (the starter's carried).
    if started then
        for questID in pairs(started) do
            Add(questID, "starts quest", true)
            byQuest[questID].carried = clientNamesNone or nil
        end
    end
    -- The client's word for the copy in its bag slot, beside what the quest data names.
    if startsQuestID then
        if not whatIf then
            namedByClient[startsQuestID] = true
        end
        if not (byQuest[startsQuestID] and byQuest[startsQuestID].starts) then
            Add(startsQuestID, "starts quest", true)
        end
        byQuest[startsQuestID].startsByClient = true
    end
    if nameMatches then
        for _, questID in ipairs(nameMatches) do
            Add(questID, "quest log objective")
        end
    end
    -- What it is made into for a quest in the log: the entry's crafted has each use
    -- (CaerdonQuestCrafts.lua), and its count is theirs (below).
    if crafted then
        for _, use in ipairs(crafted) do
            Add(use.questID, "made into " .. use.productName)
            local entry = byQuest[use.questID]
            entry.crafted = entry.crafted or {}
            entry.crafted[#entry.crafted + 1] = use
        end
    end

    table.sort(info.quests, SortQuests)
    info.isOver = info.isOver and #info.quests > 0

    -- A quest whose verdict waits for the client's answer: the item's icon waits with it,
    -- unless a quest in the log takes the item, which gives it the quest icon whatever the
    -- answer is. One quest is named (the lowest ID), and the next when that one is in.
    if not info.isActive then
        for _, entry in ipairs(info.quests) do
            if entry.pending and (info.waitingFor == nil or entry.questID < info.waitingFor) then
                info.waitingFor = entry.questID
            end
        end
    end

    -- Every quest that is not behind the toon is one the player's own options keep out: beyond
    -- the range of levels chosen, trivial where those are not wanted, or done for the
    -- reputation of a faction this toon has set to inactive. A quest's item has no
    -- quest icon by its class then, in the bags as anywhere. One kept out for another reason
    -- (it can be done again, an event's, a profession not learned) is not the player's choice,
    -- and its item keeps the icon.
    if not info.isOver and #info.quests > 0 then
        local wanted = false
        for _, entry in ipairs(info.quests) do
            if not entry.over and not entry.optedOut then
                wanted = true
                break
            end
        end
        info.keptOutByOptions = not wanted
        -- And each of them by a faction the toon has set to inactive: the player has said of
        -- the toon that it is done with what the item is for, which a range of levels or the
        -- gray quests left out do not say (those come within reach, or are a taste in what
        -- is shown).
        if not wanted then
            local givenUp = true
            for _, entry in ipairs(info.quests) do
                if not entry.over and not entry.inactiveFactions then
                    givenUp = false
                    break
                end
            end
            info.givenUp = givenUp
            -- Another of the player's toons may still be working on them.
            if givenUp then
                info.otherToons = OtherToonsFor(info)
                -- The one it would be sent to first (author decision): those of the level
                -- for it, the highest level first; then those still below it, the same
                -- way. Ties by name, which is the order they come in. The tooltip's rows
                -- and the mail list both read the list in this order.
                for _, later in ipairs({ false, true }) do
                    local toons = {}
                    for _, toon in ipairs(info.otherToons) do
                        if toon.takes and (toon.later == true) == later then
                            toons[#toons + 1] = toon
                        end
                    end
                    table.sort(toons, function(a, b)
                        local aLevel, bLevel = tonumber(a.level) or 0, tonumber(b.level) or 0
                        if aLevel ~= bLevel then
                            return aLevel > bLevel
                        end
                        return a.name < b.name
                    end)
                    for _, toon in ipairs(toons) do
                        info.wantedBy = info.wantedBy or {}
                        info.wantedBy[#info.wantedBy + 1] = toon
                    end
                end
            end
        end
    end

    -- An item a quest handed over to be carried for that quest, the quest behind the toon: it
    -- hands over no more of them, and the item was that quest's own. A quest that can be done
    -- again and takes such an item (a scrip to exchange for the book the first quest speaks
    -- of) is the first one's helper, which the quest data does not say, and would keep the
    -- item wanted for ever. It is set aside, unless it is in the log.
    if not info.isOver then
        local handedOutAndOver = false
        for _, entry in ipairs(info.quests) do
            if entry.over and IsHandedOver(entry.role) then
                handedOutAndOver = true
                break
            end
        end
        if handedOutAndOver then
            local over = true
            for _, entry in ipairs(info.quests) do
                if not entry.over then
                    if entry.repeating and not entry.isActive then
                        entry.setAside = true
                    else
                        over = false
                    end
                end
            end
            info.isOver = over
            info.repeatableLeft = over
        end
    end

    local showUpcoming = not CaerdonWardrobeConfig or not CaerdonWardrobeConfig.Icon or
        CaerdonWardrobeConfig.Icon.ShowUpcomingQuestItems ~= false
    info.hasQuestValue = info.isActive or (info.isUpcoming and showUpcoming)

    -- How many of it those quests take. The client says so itself: a quest in the log by its
    -- objective, one still to come by the objectives of the quest's data, which it is asked
    -- for where the toon holds the item (nothing is left over of an item it does not hold).
    -- Where the client has no word AllTheThings has a count for an item that is the quest's
    -- cost; QuestieDB has none. One quest that does not say, or that can be done again and so
    -- takes the item for ever, and no number is known.
    if info.hasQuestValue then
        local logCounts = itemName and questLog.itemCounts[itemName]
        local held = nil
        local needed, known, atLeast = 0, true, 0
        for _, entry in ipairs(info.quests) do
            if entry.isActive or (entry.eligible and showUpcoming) then
                entry.counts = true
                local count = entry.isActive and logCounts and logCounts[entry.questID] or nil
                -- What a recipe of the toon's takes of it for what the quest asks for, beside
                -- what the quest takes of the item itself.
                local craftedCount
                for _, use in ipairs(entry.crafted or {}) do
                    craftedCount = (craftedCount or 0) + use.count
                end
                if count and craftedCount then
                    count = count + craftedCount
                    entry.count, entry.countSource = count, "the quest log and what it is made into"
                elseif count then
                    entry.count, entry.countSource = count, "the quest log"
                elseif craftedCount then
                    count = craftedCount
                    entry.count, entry.countSource = count, "what it is made into"
                elseif itemName then
                    if held == nil then
                        local owned = C_Item.GetItemCount(itemID, true, false, true, true)
                        held = type(owned) == "number" and owned > 0
                    end
                    local waiting
                    count, waiting = ClientCount(entry.questID, itemName, held and not whatIf)
                    if count then
                        entry.count, entry.countSource = count, "the client's objectives for the quest"
                    elseif waiting then
                        -- The item's icon waits for the answer, as it does for a quest's
                        -- level: which piles keep the quest icon hangs on it.
                        entry.countPending = true
                        if info.waitingFor == nil or entry.questID < info.waitingFor then
                            info.waitingFor = entry.questID
                        end
                    end
                end
                if not count then
                    count = SecondSource:GetCostCount(entry.questID, itemID)
                    if count then
                        entry.count, entry.countSource = count, "AllTheThings"
                    end
                end
                -- Asked only where a count is there to be bounded by it.
                entry.takesForEver = count ~= nil and (entry.repeating or CanBeDoneAgain(entry.questID))
                -- No count of its own: the item may be what the quest's items are made of,
                -- which gives a least and no more, so no number is known all the same.
                if not count and not entry.countPending then
                    entry.countAtLeast = SecondSource:GetMadeCount(entry.questID, itemID)
                end
                atLeast = atLeast + (count or entry.countAtLeast or 0)
                if count and not entry.takesForEver then
                    needed = needed + count
                else
                    known = false
                end
            end
        end
        if known and needed > 0 then
            info.needed = needed
        elseif atLeast > 0 then
            info.neededAtLeast = atLeast
        end
    end

    -- An item that starts a quest the toon has neither done nor taken is one to act on, where
    -- that is all its quests have left for it: every quest that is not behind the toon is one
    -- the item starts and that is not in the log. Once the quest is in the log, or where
    -- another quest takes the item, it is a quest's item as any other.
    --
    -- For the copy in a bag slot the client's word stands: the quest it names is one to start
    -- unless it is in the log, done, or kept out by the player's own options, whatever the
    -- quest data says of who can take it or of when it is offered. The data is not to be
    -- relied on against the client there: QuestieDB has six of WoW Forever's 150 writs as one
    -- faction's, each of which rewards both factions' reputation, and a toon of the other
    -- faction had one of them in its log. For a copy anywhere else the quest data is all
    -- there is.
    local starter, onlyStarts = nil, true
    local level = GetPlayerContext().level
    for _, entry in ipairs(info.quests) do
        local byClient = entry.startsByClient == true and not entry.done
        if byClient or (not entry.over and not entry.setAside) then
            if not entry.starts or entry.isActive then
                onlyStarts = false
            elseif entry.startable or (byClient and not entry.optedOut) then
                entry.canStart = true
                local below = type(entry.requiredLevel) == "number" and entry.requiredLevel > level
                if starter == nil or (starter.belowLevel and not below) then
                    starter = { questID = entry.questID, requiredLevel = entry.requiredLevel, belowLevel = below,
                        carried = entry.carried }
                end
            end
        end
    end
    if starter and onlyStarts then
        info.starts = starter
    end

    return info
end

----------------------------------------------------------------------------------------------
-- The two sources compared
----------------------------------------------------------------------------------------------

-- Which source judges a quest both have, and the other one.
function CaerdonQuestItems:GetJudgingSources()
    return JUDGES_FIRST, OTHER_SOURCE[JUDGES_FIRST]
end

-- Whether a quest can be judged from either source: QuestieDB's index is built, so that it is
-- known which quests it has, and AllTheThings' data is there. nil and why where not.
local function SourcesComparable()
    if provider.state ~= "ready" or provider.known == nil then
        return nil, "QuestieDB is " .. tostring(provider.state)
    end
    local second = SecondSource:GetDebugState().state
    if second ~= "ready" then
        return nil, "AllTheThings is " .. tostring(second)
    end
    return true
end

function CaerdonQuestItems:AreSourcesComparable()
    EnsureProvider()
    return SourcesComparable()
end

local function SourceWord(verdict)
    -- A mark of reputation that is the other source's: the judging one has none of that kind.
    local marksFilled
    for _, mark in ipairs(verdict.reputation or {}) do
        if mark.source and mark.source ~= verdict.source then
            marksFilled = (marksFilled or 0) + 1
        end
    end
    return { state = StateOf(verdict), reason = verdict.reason, reasons = verdict.reasons, requiredLevel = verdict.requiredLevel,
        questLevel = verdict.questLevel, levelStoodIn = verdict.levelStoodIn == true or nil,
        levelFilled = verdict.levelFilled == true or nil, otherQuestsFilled = verdict.otherQuestsFilled,
        marksFilled = marksFilled, clientState = verdict.clientState,
        refusedByClient = verdict.refusedByClient == true or nil }
end

-- What each source says of one quest both have, judged as it would be with that source the
-- one to judge and the other asked last: { QuestieDB = word, AllTheThings = word, differs },
-- a word being { state, reason, requiredLevel, questLevel, clientState, ... } with state what
-- the verdict means for an icon (StateOf), and differs whether the two states are not the
-- same. nil for a quest one of them lacks, and while they cannot be compared.
--
-- Both are judged now and quietly: the client is asked for nothing and no verdict is kept, so
-- a word may lack what the client would have said (clientState).
function CaerdonQuestItems:CompareSources(questID)
    if not SourcesComparable() or not provider.known[questID] or not SecondSource:Knows(questID) then
        return nil
    end
    local first, second = SourceWord((JudgeQuest(questID, "QuestieDB", true))),
        SourceWord((JudgeQuest(questID, "AllTheThings", true)))
    return { QuestieDB = first, AllTheThings = second, differs = first.state ~= second.state }
end

-- What an item's quests come to for its icon, in words: the parts of GetItemQuestInfo's
-- answer that GetCaerdonStatus goes by.
local function IconWords(info)
    if not info then
        return "no quest is known for it"
    end
    local parts = {}
    if info.isActive then
        parts[#parts + 1] = "a quest in the log takes it"
    elseif info.isUpcoming then
        parts[#parts + 1] = "a quest still to come takes it"
    end
    if info.needed then
        parts[#parts + 1] = format("its quests take %d", info.needed)
    end
    if info.starts then
        parts[#parts + 1] = format(info.starts.carried and "it is carried to where quest %d is offered%s" or "it starts quest %d%s", info.starts.questID,
            info.starts.belowLevel and ", which asks for a level the toon has not" or "")
    end
    if info.isOver then
        parts[#parts + 1] = info.repeatableLeft and "only a quest that can be done again is left for it" or
            "every quest of it is behind the toon"
    elseif info.givenUp then
        parts[#parts + 1] = "every quest left for it is for a faction the toon has set to inactive"
    elseif info.keptOutByOptions then
        parts[#parts + 1] = "the player's options keep out every quest left for it"
    elseif #parts == 0 then
        parts[#parts + 1] = "its quests are out of reach for now"
    end
    return table.concat(parts, ", ")
end

-- An item's quests judged with each source first, side by side: what would differ for its
-- icon were the other source the one to judge the quests both have.
--   { QuestieDB = words, AllTheThings = words, differs, shared, quests }
-- words: what the item's quests come to for its icon (IconWords); differs: the two are not
-- the same; shared: how many of its quests both sources have; quests: questID -> { QuestieDB =
-- { state, reason }, AllTheThings = { state, reason }, differs } for those.
-- nil where no quest is known for the item or the sources cannot be compared.
--
-- Both sides are made quietly (GetItemQuestInfo's whatIf), so neither is the answer the icons
-- are drawn from: that one may hold what the client was asked for.
-- memo: { QuestieDB = {}, AllTheThings = {} }, the caller's, for a run over many items.
function CaerdonQuestItems:CompareItemSources(itemID, itemName, startsQuestID, memo)
    EnsureProvider()
    if not SourcesComparable() then
        return nil
    end
    memo = memo or { QuestieDB = {}, AllTheThings = {} }
    local first = self:GetItemQuestInfo(itemID, itemName, startsQuestID, { first = "QuestieDB", verdicts = memo.QuestieDB })
    local second = self:GetItemQuestInfo(itemID, itemName, startsQuestID, { first = "AllTheThings", verdicts = memo.AllTheThings })
    if not first or not second then
        return nil
    end

    local result = { QuestieDB = IconWords(first), AllTheThings = IconWords(second), shared = 0, quests = {} }
    result.differs = result.QuestieDB ~= result.AllTheThings
    local bySecond = {}
    for _, entry in ipairs(second.quests) do
        bySecond[entry.questID] = entry
    end
    for _, entry in ipairs(first.quests) do
        local other = bySecond[entry.questID]
        -- Judged from another source each time: both have the quest.
        if other and entry.source == "QuestieDB" and other.source == "AllTheThings" then
            result.shared = result.shared + 1
            local firstState, secondState = StateOf(entry), StateOf(other)
            result.quests[entry.questID] = {
                QuestieDB = { state = firstState, reason = entry.reason, reasons = entry.reasons },
                AllTheThings = { state = secondState, reason = other.reason, reasons = other.reasons, levelStoodIn = other.levelStoodIn or nil,
                    levelFilled = other.levelFilled or nil },
                differs = firstState ~= secondState,
            }
        end
    end
    return result
end

-- Every quest QuestieDB has, as a list, and every item either source names a quest for, as a
-- set. For the test addon's run over all of them; nil while the sources cannot be compared.
function CaerdonQuestItems:GetComparableQuestsAndItems()
    EnsureProvider()
    if not SourcesComparable() then
        return nil
    end
    local questIDs, itemIDs = {}, {}
    for questID in pairs(provider.known) do
        questIDs[#questIDs + 1] = questID
    end
    table.sort(questIDs)
    for itemID in pairs(provider.index or {}) do
        itemIDs[itemID] = true
    end
    for itemID in pairs(provider.starters or {}) do
        itemIDs[itemID] = true
    end
    SecondSource:AddItemIDs(itemIDs)
    return questIDs, itemIDs
end

-- How each source has a quest as one to do again, by its own data alone:
--   { QuestieDB = word, AllTheThings = word }
-- a word being what says so ("repeatable", "daily", AllTheThings' field names), false for a
-- quest the source has as one done once, nil for a source that is not there, is not ready or
-- lacks the quest. For the test addon, which puts the client's own word beside the two (its
-- contract quest.repeatable).
function CaerdonQuestItems:GetRepeatingBySource(questID)
    EnsureProvider()
    local words = {}
    if provider.state == "ready" and provider.known and provider.known[questID] then
        local Get = provider.lib.Quest.Get
        local ok, word = pcall(function()
            local found = {}
            if HasBit(Get(questID, "specialFlags") or 0, SPECIAL_FLAG_REPEATABLE) then
                found[#found + 1] = "repeatable"
            end
            local questFlags = Get(questID, "questFlags") or 0
            for _, flag in ipairs(REPEATING_QUEST_FLAGS) do
                if HasBit(questFlags, flag) then
                    found[#found + 1] = REPEATING_FLAG_NAMES[flag]
                end
            end
            return #found > 0 and table.concat(found, ", ") or false
        end)
        if ok then
            words.QuestieDB = word
        end
    end
    words.AllTheThings = SecondSource:GetRepeatFields(questID)
    return words
end

-- Who each source has a quest as being for, by its own data alone:
--   { QuestieDB = word, AllTheThings = word }
-- a word being false for anyone, or { faction = "Alliance" or "Horde", races = { raceID, ... } }
-- with what the source names: QuestieDB's race mask is the races whose bit it has, and the
-- faction where it is a bare classic faction mask; AllTheThings' is its r and its list of
-- races. Nil for a source that is not there, is not ready or lacks the quest. For the test
-- addon, which puts the client's own word beside the two (its contract quest.faction).
function CaerdonQuestItems:GetTakersBySource(questID)
    EnsureProvider()
    local words = {}
    if provider.state == "ready" and provider.known and provider.known[questID] then
        local ok, word = pcall(function()
            local mask = provider.lib.Quest.Get(questID, "requiredRaces") or 0
            if mask == 0 then
                return false
            end
            local faction = CLASSIC_FACTION_MASK[mask]
            if faction then
                return { faction = faction }
            end
            local races = {}
            local enum = provider.lib.Enum
            local flags = type(enum) == "table" and type(enum.raceMaskById) == "table" and enum.raceMaskById or {}
            for raceID, flag in pairs(flags) do
                if type(raceID) == "number" and type(flag) == "number" and flag > 0 and HasBit(mask, flag) then
                    races[#races + 1] = raceID
                end
            end
            table.sort(races)
            return { races = races }
        end)
        if ok then
            words.QuestieDB = word
        end
    end
    words.AllTheThings = SecondSource:GetTakers(questID)
    return words
end

-- Whether Questie's policy can be asked: "missing" without Questie, "starting" until it has
-- filled its list of hidden quests, "ready" after.
local function QuestieState()
    local modules = GetQuestieModules()
    local hidden = modules and modules.corrections and modules.corrections.hiddenQuests
    if type(hidden) ~= "table" then
        return "missing"
    end
    return next(hidden) ~= nil and "ready" or "starting"
end

-- Whether each source has a quest as one that is in the game, by its own data alone:
--   { QuestieDB = true, Questie = word, AllTheThings = word, event = AllTheThings' event }
-- QuestieDB: true where it has the quest, nil where not; its data has no word on a quest that
-- is not offered. That word is Questie's policy where Questie is loaded: "hidden" or "event"
-- for a quest it keeps out, false for one it lets in, nil without Questie or before its list
-- is filled. AllTheThings: "there", "event", "removed", or what hides the only copies it has
-- ("never implemented", "hidden trigger", "unsorted"), nil for a quest it does not list. For
-- the test addon, which puts the client's own word beside them (its contract quest.there).
function CaerdonQuestItems:GetPresenceBySource(questID)
    EnsureProvider()
    local words = {}
    if provider.state == "ready" and provider.known and provider.known[questID] then
        words.QuestieDB = true
    end
    if QuestieState() == "ready" then
        local reason = self:GetQuestieHiddenReason(questID)
        words.Questie = reason == "hidden by Questie" and "hidden" or reason == "event quest" and "event" or false
    end
    words.AllTheThings, words.event = SecondSource:GetPresence(questID)
    return words
end

-- Every quest either source has, as a sorted list, from whichever of the two is there, and
-- the state of each ({ QuestieDB = "ready", AllTheThings = "missing", Questie = "ready" }): a
-- source that is "building" or "not ready" has its quests a moment later, and Questie's
-- policy is "starting" until its list is filled. For the test addon.
function CaerdonQuestItems:GetSourceQuestIDs()
    EnsureProvider()
    local set, questIDs = {}, {}
    if provider.state == "ready" then
        for questID in pairs(provider.known or {}) do
            set[questID] = true
        end
    end
    SecondSource:AddQuestIDs(set)
    for questID in pairs(set) do
        questIDs[#questIDs + 1] = questID
    end
    table.sort(questIDs)
    return questIDs, { QuestieDB = provider.state, AllTheThings = SecondSource:GetDebugState().state,
        Questie = QuestieState() }
end

-- State for the Debug Frame export.
function CaerdonQuestItems:GetDebugState()
    local lib = provider.lib
    local api = type(_G.Questie) == "table" and _G.Questie.API
    local player = GetPlayerContext()

    local professions
    if player.skillLines then
        professions = {}
        for skillLine in pairs(player.skillLines) do
            professions[#professions + 1] = skillLine
        end
        table.sort(professions)
        professions = table.concat(professions, ", ")
    end

    local askedForPresenceCount = 0
    for _ in pairs(askedForPresence) do
        askedForPresenceCount = askedForPresenceCount + 1
    end
    local answeredCount, refusedCount = 0, 0
    for _, verdict in pairs(answered) do
        answeredCount = answeredCount + 1
        if verdict.refusedByClient then
            refusedCount = refusedCount + 1
        end
    end

    return {
        -- nil professions: the client's skill lines were not recognised, so the check is off
        professions = professions,
        questLog = {
            questCount = questLog.questCount,
            objectiveCount = questLog.objectiveCount,
            incomplete = questLog.incomplete,
            awaitingData = questLog.awaitingData,
            lastScan = questLog.lastScan,
            error = questLog.error,
            -- Objectives the client had no text for: those of the last scan that kept the name
            -- they had, how many scans did, when last, and the rechecks made by the clock.
            keptNames = questLog.keptNames,
            scansThatKept = namesHistory.scansThatKept,
            lastKept = namesHistory.lastKept,
            rechecks = namesHistory.rechecks,
            rescanAttempts = questLog.rescanAttempts,
        },
        provider = {
            state = provider.state,
            contractVersion = lib and lib.contractVersion,
            readMode = lib and lib.readMode,
            -- How the library was asked for, and what QuestieDB said where it refused.
            library = CaerdonQuestieDB:GetDebugState(),
            itemCount = provider.itemCount,
            questCount = provider.questCount,
            buildMs = provider.buildMs,
            error = provider.error,
        },
        second = SecondSource:GetDebugState(),
        -- Which source judges a quest both have, and whether the two can be compared now.
        judgesFirst = JUDGES_FIRST,
        comparable = (SourcesComparable()) == true,
        client = QuestClient:GetDebugState(),
        clientChecks = clientHistory.checks,
        clientChanges = clientHistory.changes,
        clientLastChange = clientHistory.lastChange,
        clientJudged = clientHistory.judged,
        clientCompareMs = clientHistory.ms,
        clientLongestCompareMs = clientHistory.longestMs,
        questie = {
            loaded = questieModules ~= nil,
            isReady = type(api) == "table" and api.isReady or nil,
        },
        upcomingLevelWindow = player.levelWindow >= ANY_LEVEL and "any" or player.levelWindow,
        includeTrivial = player.includeTrivial,
        trivialRange = player.trivialRange,
        -- How many quests a quest event judges again (CompareWithAnswers).
        answeredCount = answeredCount,
        -- And how many of those the client's refusal keeps out.
        refusedCount = refusedCount,
        -- Quests the client was asked about this session for whether they are in the game
        -- alone.
        askedForPresence = askedForPresenceCount,
    }
end

----------------------------------------------------------------------------------------------
-- Events
----------------------------------------------------------------------------------------------

-- AllTheThings builds its data at login and says when it is through, which is listened for
-- where it was loaded before this addon. Where that call was missed (it loaded later, or was
-- through already), its data being there is looked for a few times instead. Either way what
-- was answered without it is dropped and the icons are drawn again.
local secondSourceChecks = 0
SecondSource.OnReady = function()
    CaerdonQuestItems:InvalidateCaches()
    RequestRefresh("quest data", "AllTheThings is ready")
end
local function WatchSecondSource()
    local state = SecondSource:GetDebugState()
    if state.readySeen or state.state == "missing" or state.state == "unsupported" then
        return
    end
    if state.state == "ready" then
        if state.asked > 0 or secondSourceChecks > 0 then
            SecondSource.OnReady()
        end
        return
    end
    secondSourceChecks = secondSourceChecks + 1
    if secondSourceChecks <= 30 then
        C_Timer.After(2, WatchSecondSource)
    end
end

local eventFrame = CreateFrame("Frame")

eventFrame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_ENTERING_WORLD" then
        questLog.awaitingData = true
        questLog.dirty = true
        questLog.rescanAttempts = 0
        -- Build the index before the bags are first opened rather than on that first lookup.
        C_Timer.After(3, EnsureProvider)
        C_Timer.After(3, WatchSecondSource)
    elseif event == "QUEST_LOG_UPDATE" then
        -- Fires on every objective tick. The set of item objectives only changes with the
        -- quests themselves (the watch below), so this only matters until the log has loaded.
        if not questLog.awaitingData and not questLog.incomplete then
            return
        end

        local now = GetTime()
        if not questLog.awaitingData then
            if questLog.rescanAttempts >= MAX_INCOMPLETE_RESCANS or
                now - questLog.lastRescanRequest < RESCAN_INTERVAL then
                return
            end
            questLog.rescanAttempts = questLog.rescanAttempts + 1
        end
        questLog.awaitingData = false
        RescanForNames(true)
    end
end)

for _, event in ipairs({
    "PLAYER_ENTERING_WORLD",
    "QUEST_LOG_UPDATE",
}) do
    pcall(eventFrame.RegisterEvent, eventFrame, event)
end

-- A quest accepted, removed or turned in is compared before anything is refreshed
-- (CompareWithAnswers). The events come in runs and the completion flags settle a moment
-- after QUEST_TURNED_IN, so there is one check, when the run is over. Through the table, so
-- that the counters' wrapper is the one called. A level gained refreshes by itself
-- (CaerdonRefresh.lua), which drops what is kept here about the toon.
NS.Refresh:Watch({
    name = "quests",
    events = { "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN" },
    compare = function()
        return CaerdonQuestItems:CompareWithAnswers()
    end,
    delay = REFRESH_DELAY,
})

-- A spell learned, an achievement earned: AllTheThings has quests locked by one (its lock
-- criteria), and only the answered quests whose verdict rests on that are judged again
-- (CompareWithLocks), which is none for nearly everything a bag holds.
NS.Refresh:Watch({
    name = "quest locks: a spell",
    events = { "LEARNED_SPELL_IN_SKILL_LINE" },
    compare = function()
        return CaerdonQuestItems:CompareWithLocks("spell")
    end,
    delay = REFRESH_DELAY,
})
NS.Refresh:Watch({
    name = "quest locks: an achievement",
    events = { "ACHIEVEMENT_EARNED" },
    compare = function()
        return CaerdonQuestItems:CompareWithLocks("achievement")
    end,
    delay = REFRESH_DELAY,
})

-- Reputation gained or lost: UPDATE_FACTION comes for every point, and only the answered
-- quests with a mark of reputation, or locked at a standing, are judged again, which is none
-- for most of what a bag holds (CompareWithReputation). A renown level has an event of its own.
NS.Refresh:Watch({
    name = "quest reputation",
    events = { "UPDATE_FACTION", "MAJOR_FACTION_RENOWN_LEVEL_CHANGED" },
    compare = function()
        return CaerdonQuestItems:CompareWithReputation()
    end,
    delay = REFRESH_DELAY,
})
