-- Quest offers and hand-ins: what the game itself shows of whether a quest can be done again.
--
-- QuestieDB and AllTheThings each have a word on whether a quest can be done again, the two
-- differ on some quests, and the client has none for a quest that is not at hand (the
-- contract quest.repeatable). There are two moments at which the game may show it, and this
-- keeps both for every quest the toon comes by, with what each source has for the quest
-- beside it (CaerdonQuestItems:GetRepeatingBySource):
--
--   an offer     the list of quests somebody offers has a field for it and a frequency
--                (C_GossipInfo.GetAvailableQuests and GetActiveQuests, GetAvailableQuestInfo
--                on a greeting page), and a quest's own page says whether it is a daily or a
--                weekly one. Whether the list's field is ever true in a client is the first
--                thing this finds out: Blizzard's own windows do not read it.
--   a hand-in    a quest that is not flagged as done some seconds after it was handed in is
--                one that can be done again. A daily is flagged until its reset, so the flag
--                is read again at each later login of the toon.
--
-- Nothing is asked of the client but what it has just shown, and there is no command: it
-- records while the toon plays. A line is printed once for a quest the game shows otherwise
-- than a source has it.
--
-- Stored under db.questOffers[toon].quests[questID]; tools/test-results.lua prints it
-- (questoffers).

local _, T = ...

local HAND_IN_DELAY = 3 -- seconds after a hand-in before its flag is read
local MAX_QUESTS = 800  -- quests kept for a toon; the ones seen longest ago go first

local function Store()
    T.db.questOffers = T.db.questOffers or {}
    local key = T.GetToon().key
    local store = T.db.questOffers[key]
    if not store then
        store = { quests = {} }
        T.db.questOffers[key] = store
    end
    return store
end

local function Version(addon)
    return C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addon, "Version") or nil
end

-- Drops the quests seen longest ago once there are more than are kept.
local function Trim(store)
    local ids = T.SortedKeys(store.quests)
    if #ids <= MAX_QUESTS then
        return
    end
    table.sort(ids, function(a, b)
        return (store.quests[a].seenAt or 0) < (store.quests[b].seenAt or 0)
    end)
    for index = 1, #ids - MAX_QUESTS do
        store.quests[ids[index]] = nil
    end
end

-- The quest's record, with each source's word as it is now: false for a quest the source
-- has as done once, nil for one it lacks or while it is not ready.
local function Record(questID, title)
    if type(questID) ~= "number" or questID <= 0 then
        return nil
    end
    local store = Store()
    local record = store.quests[questID]
    if not record then
        -- With its time before the others are counted, or it would be the first to go.
        record = { seenAt = GetServerTime() }
        store.quests[questID] = record
        Trim(store)
    end
    record.seenAt = GetServerTime()
    record.build = T.GetClient().build
    if type(title) == "string" and title ~= "" then
        record.title = title
    elseif not record.title then
        record.title = C_QuestLog.GetTitleForQuestID(questID)
    end
    local Q = CaerdonQuestItems
    if Q and Q.GetRepeatingBySource then
        local words = Q:GetRepeatingBySource(questID) or {}
        record.sources = { QuestieDB = words.QuestieDB, AllTheThings = words.AllTheThings }
        record.versions = { QuestieDB = Version("QuestieDB"), AllTheThings = Version("AllTheThings") }
    end
    return record
end

local function Flag(value)
    if value == nil then
        return nil
    end
    return value == true
end

-- What the game has shown of the quest: "again", "once" or nil where it has shown neither.
-- A hand-in is the surer of the two; a list that says "not repeatable" is no word, since it
-- is not known that the list ever says otherwise.
local function GameWord(record)
    local handIn = record.handIn
    if handIn and handIn.flaggedAfter == false then
        return "again", "handed in and not flagged as done after it"
    end
    if record.offer and record.offer.repeatable then
        return "again", "offered as one to do again"
    end
    if record.active and record.active.repeatable then
        return "again", "listed as one to do again"
    end
    if record.detail and (record.detail.daily or record.detail.weekly) then
        return "again", record.detail.daily and "its page calls it a daily" or "its page calls it a weekly"
    end
    if handIn and handIn.flaggedAfter == true then
        return "once", "flagged as done after its hand-in"
    end
    return nil
end
T.QuestOfferGameWord = GameWord

-- One line, once for each thing the game showed, where a source has the quest the other way.
-- "Once" by the flag says nothing against a daily, which is flagged until its reset.
local function TellIfApart(questID, record)
    local word, how = GameWord(record)
    if not word or not record.sources then
        return
    end
    record.told = record.told or {}
    if record.told[how] then
        return
    end
    local apart = {}
    for _, source in ipairs({ "QuestieDB", "AllTheThings" }) do
        local has = record.sources[source]
        if word == "again" and has == false then
            apart[#apart + 1] = source .. " has it as done once"
        elseif word == "once" and has == "repeatable" then
            apart[#apart + 1] = source .. " has it as repeatable"
        end
    end
    if #apart > 0 then
        record.told[how] = true
        T.Print("quest %d %s: %s; %s", questID, tostring(record.title or "?"), how, table.concat(apart, ", "))
    end
end

-- An entry of one of the lists somebody offers.
local function NoteListed(kind, via, questID, title, repeatable, frequency, isComplete)
    local record = Record(questID, title)
    if not record then
        return
    end
    local entry = record[kind] or { times = 0 }
    record[kind] = entry
    entry.at = GetServerTime()
    entry.via = via
    entry.times = entry.times + 1
    -- Kept as true once the game has said it: a later list that lacks the field takes
    -- nothing back.
    entry.repeatable = entry.repeatable or Flag(repeatable)
    if type(frequency) == "number" then
        entry.frequency = frequency
    end
    if kind == "active" then
        entry.isComplete = Flag(isComplete)
    end
    TellIfApart(questID, record)
end

T.RegisterEvent("GOSSIP_SHOW", function()
    for _, info in ipairs(C_GossipInfo.GetAvailableQuests() or {}) do
        NoteListed("offer", "gossip", info.questID, info.title, info.repeatable, info.frequency)
    end
    for _, info in ipairs(C_GossipInfo.GetActiveQuests() or {}) do
        NoteListed("active", "gossip", info.questID, info.title, info.repeatable, info.frequency, info.isComplete)
    end
end)

T.RegisterEvent("QUEST_GREETING", function()
    for index = 1, GetNumAvailableQuests() or 0 do
        local _, frequency, isRepeatable, _, questID = GetAvailableQuestInfo(index)
        NoteListed("offer", "greeting", questID, GetAvailableTitle(index), isRepeatable, frequency)
    end
    for index = 1, GetNumActiveQuests() or 0 do
        local title, isComplete = GetActiveTitle(index)
        NoteListed("active", "greeting", GetActiveQuestID(index), title, nil, nil, isComplete)
    end
end)

-- The page of one quest that is offered.
T.RegisterEvent("QUEST_DETAIL", function()
    local questID = GetQuestID()
    local record = Record(questID)
    if not record then
        return
    end
    record.detail = { at = GetServerTime(), daily = QuestIsDaily() == true, weekly = QuestIsWeekly() == true }
    TellIfApart(questID, record)
end)

-- The page a quest is handed in on: whether it was flagged as done before, which a quest
-- that was done earlier and can be done again is not.
local flaggedBefore = {}
T.RegisterEvent("QUEST_COMPLETE", function()
    local questID = GetQuestID()
    if type(questID) == "number" and questID > 0 then
        flaggedBefore[questID] = C_QuestLog.IsQuestFlaggedCompleted(questID) == true
    end
end)

T.RegisterEvent("QUEST_TURNED_IN", function(_, questID)
    if type(questID) ~= "number" or questID <= 0 then
        return
    end
    local before = flaggedBefore[questID]
    flaggedBefore[questID] = nil
    local at = GetServerTime()
    C_Timer.After(HAND_IN_DELAY, function()
        local record = Record(questID)
        if not record then
            return
        end
        record.handIns = (record.handIns or 0) + 1
        record.handIn = {
            at = at,
            flaggedBefore = before,
            flaggedAfter = C_QuestLog.IsQuestFlaggedCompleted(questID) == true,
        }
        TellIfApart(questID, record)
    end)
end)

-- A quest that was flagged after its hand-in and is not at a later login has been reset: a
-- daily, a weekly, or one the server hands out anew.
T.OnLogin(function()
    local store = T.db.questOffers and T.db.questOffers[T.GetToon().key]
    if not store then
        return
    end
    local now = GetServerTime()
    for questID, record in pairs(store.quests) do
        local handIn = record.handIn
        if handIn and handIn.flaggedAfter == true and not handIn.unflaggedAt then
            handIn.checkedAt = now
            if C_QuestLog.IsQuestFlaggedCompleted(questID) ~= true then
                handIn.unflaggedAt = now
            end
        end
    end
end)
