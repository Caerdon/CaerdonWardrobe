-- /cwtest questsources: the two sources of quest data against each other, for this toon.
--
-- A quest both QuestieDB and AllTheThings have is judged from one of them, and the other one
-- may say something else of it. This runs over every quest both have and judges it from each
-- (CaerdonQuestItems:CompareSources), then over every item either names a quest for and asks
-- what its quests come to for its icon with each of the two judging first
-- (CompareItemSources). What comes out is which icons would not be the same were the other
-- source the one to judge, before or after the addon changes which one does.
--
-- Both sides are judged without asking the client for anything, so a quest whose data the
-- client does not hold is judged from the quest data alone on both: the counts say how many
-- those were. A quest the client refused the data of earlier in the session is kept out on
-- both sides by that ("not in the game now"), and counted; one nobody asked it about is not. An item the toon holds is listed by itself; of the others, what differs is
-- counted by what it goes from and to, with a few items each.
--
-- No item is asked of the client either: an item's name is read only where the toon holds
-- the item. Without the name the quest log's objectives are not matched, on either side. And
-- an item is asked about as an item, not as the copy in its bag slot: the quest the client
-- names for a copy it starts is not in this.
--
-- Stored under db.questSources[toon]; tools/test-results.lua prints it (questsources).

local _, T = ...

-- Milliseconds of work a frame gets.
local SLICE_MS = 8
-- Quests or items kept as examples of one kind of difference.
local EXAMPLES = 6
-- Held items listed in full.
local MAX_HELD = 300
-- Quests the client's refusal keeps out, listed by their ID.
local MAX_REFUSED = 60

-- "needs level 54" and "needs level 60" are one kind of reason.
local function Kind(reason)
    return (tostring(reason):gsub("%d+", "N"))
end

local function Tally(pairs_, statePair, reasonPair, id)
    local entry = pairs_[statePair]
    if not entry then
        entry = { count = 0, reasons = {} }
        pairs_[statePair] = entry
    end
    entry.count = entry.count + 1
    if reasonPair then
        local reason = entry.reasons[reasonPair]
        if not reason then
            reason = { count = 0, examples = {} }
            entry.reasons[reasonPair] = reason
        end
        reason.count = reason.count + 1
        if #reason.examples < EXAMPLES then
            reason.examples[#reason.examples + 1] = id
        end
    elseif id then
        entry.examples = entry.examples or {}
        if #entry.examples < EXAMPLES then
            entry.examples[#entry.examples + 1] = id
        end
    end
end

local function Version(addon)
    return C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addon, "Version") or nil
end

function T.CompareQuestSources()
    T.Start("quest sources", function()
        local Q = CaerdonQuestItems
        local toon = T.GetToon()
        T.db.questSources = T.db.questSources or {}
        local record = { at = GetServerTime(), sig = toon.signature, build = T.GetClient().build, level = toon.level }
        T.db.questSources[toon.key] = record

        if not (Q and Q.CompareSources and Q.CompareItemSources and Q.GetComparableQuestsAndItems) then
            record.note = "not compared: this CaerdonWardrobe has no comparison of its quest sources"
            T.Print(record.note)
            return
        end

        -- QuestieDB's index is built over the first seconds of a session, and AllTheThings'
        -- data comes at login. A source that is not installed is not waited for.
        local function Settled()
            local comparable, why = Q:AreSourcesComparable()
            return comparable == true or tostring(why):find("missing", 1, true) ~= nil or
                tostring(why):find("unsupported", 1, true) ~= nil or tostring(why):find("failed", 1, true) ~= nil
        end
        T.WaitUntil(Settled, 30)
        if (Q:AreSourcesComparable()) ~= true then
            local _, why = Q:AreSourcesComparable()
            record.note = "not compared: " .. tostring(why)
            T.Print("quest sources %s. Both QuestieDB and AllTheThings have to be loaded.", record.note)
            return
        end

        local judging, other = Q:GetJudgingSources()
        local state = Q:GetDebugState()
        record.judging, record.other = judging, other
        record.versions = { QuestieDB = Version("QuestieDB"), AllTheThings = Version("AllTheThings") }
        record.settings = { levels = state.upcomingLevelWindow, trivial = state.includeTrivial }

        local questIDs, itemIDs = Q:GetComparableQuestsAndItems()
        local sliceStart = T.Milliseconds()
        local function Breathe()
            if T.Milliseconds() - sliceStart > SLICE_MS then
                T.Yield()
                sliceStart = T.Milliseconds()
            end
        end

        ----------------------------------------------------------------------------------
        -- Quest by quest
        ----------------------------------------------------------------------------------

        local quests = {
            inQuestieDB = #questIDs,
            inBoth = 0,
            same = 0,          -- the same for an icon, and for the same reason
            sameOtherReason = 0,
            differ = 0,
            states = {},       -- "state by QuestieDB -> state by AllTheThings" -> { count, reasons }
            otherReasons = {}, -- the same for an icon, another reason: -> { count, examples }
            -- A quest judged from AllTheThings: the level it asks for was QuestieDB's, the
            -- client's word was wanted and not held, and of those QuestieDB's level stood in.
            levelFilled = 0,
            clientNotHeld = 0,
            levelStoodIn = 0,
            -- And what else of QuestieDB's was used for it, each asked last: its ties to
            -- other quests (by what they said -> { count, examples }), with how many of
            -- those quests would be another answer for an icon without them, and a mark of
            -- reputation of a kind AllTheThings has none of.
            tiesFilled = 0,
            tiesDecided = 0,
            ties = {},
            marksFilled = 0,
            -- Kept out by the client's refusal of its data, which is no source's word: how
            -- many, the first of them, and how many of them would be something for an icon
            -- by a source without it (none of its other reasons keeps the quest out).
            clientRefused = 0,
            refusedQuests = {},
            refusedAlone = 0,
        }
        record.quests = quests
        for _, questID in ipairs(questIDs) do
            local compared = Q:CompareSources(questID)
            if compared then
                quests.inBoth = quests.inBoth + 1
                local first, second = compared.QuestieDB, compared.AllTheThings
                if second.levelFilled then
                    quests.levelFilled = quests.levelFilled + 1
                end
                if second.clientState or second.levelStoodIn then
                    quests.clientNotHeld = quests.clientNotHeld + 1
                    if second.levelStoodIn then
                        quests.levelStoodIn = quests.levelStoodIn + 1
                    end
                end
                if second.otherQuestsFilled then
                    quests.tiesFilled = quests.tiesFilled + 1
                    Tally(quests.ties, Kind(second.otherQuestsFilled), nil, questID)
                    -- Behind the toon by them alone: every reason of AllTheThings' own
                    -- left it something else.
                    local own = false
                    for _, reason in ipairs(second.reasons or {}) do
                        local text = tostring(reason)
                        if text:sub(-10) == ", for good" and
                            not tostring(second.otherQuestsFilled):find(text:sub(1, -11), 1, true) then
                            own = true
                        end
                    end
                    if second.state == "behind it" and not own then
                        quests.tiesDecided = quests.tiesDecided + 1
                    end
                end
                if second.marksFilled then
                    quests.marksFilled = quests.marksFilled + 1
                end
                if first.refusedByClient or second.refusedByClient then
                    quests.clientRefused = quests.clientRefused + 1
                    if #quests.refusedQuests < MAX_REFUSED then
                        quests.refusedQuests[#quests.refusedQuests + 1] = questID
                    end
                    -- The refusal is the one reason, by either source.
                    if (first.refusedByClient and #(first.reasons or {}) == 1) or
                        (second.refusedByClient and #(second.reasons or {}) == 1) then
                        quests.refusedAlone = quests.refusedAlone + 1
                    end
                end
                local reasons = Kind(first.reason) .. " -> " .. Kind(second.reason)
                if compared.differs then
                    quests.differ = quests.differ + 1
                    Tally(quests.states, first.state .. " -> " .. second.state, reasons, questID)
                elseif first.reason == second.reason then
                    quests.same = quests.same + 1
                else
                    quests.sameOtherReason = quests.sameOtherReason + 1
                    Tally(quests.otherReasons, reasons, nil, questID)
                end
            end
            Breathe()
        end

        ----------------------------------------------------------------------------------
        -- Item by item
        ----------------------------------------------------------------------------------

        local items = {
            named = 0,       -- items either source lists (AllTheThings: as anything's cost)
            withQuests = 0,  -- of those, the ones a quest is known for
            withShared = 0,  -- and of those, the ones with a quest both sources have
            differ = 0,
            kinds = {},      -- "words by QuestieDB -> words by AllTheThings" -> { count, examples }
            held = {},       -- every held item with a quest both have
            heldDiffer = 0,
        }
        record.items = items
        local ordered = T.SortedKeys(itemIDs)
        items.named = #ordered
        local memo = { QuestieDB = {}, AllTheThings = {} }
        for _, itemID in ipairs(ordered) do
            local owned = C_Item.GetItemCount(itemID, true, false, true, true)
            local held = type(owned) == "number" and owned > 0
            local name = held and (C_Item.GetItemInfo(itemID)) or nil
            local compared = Q:CompareItemSources(itemID, name, nil, memo)
            if compared then
                items.withQuests = items.withQuests + 1
                if compared.shared > 0 then
                    items.withShared = items.withShared + 1
                    if compared.differs then
                        items.differ = items.differ + 1
                        Tally(items.kinds, Kind(compared.QuestieDB) .. " -> " .. Kind(compared.AllTheThings), nil, itemID)
                    end
                    if held and #items.held < MAX_HELD then
                        local entry = { id = itemID, name = name, owned = owned, differs = compared.differs,
                            QuestieDB = compared.QuestieDB }
                        if compared.differs then
                            items.heldDiffer = items.heldDiffer + 1
                            entry.AllTheThings = compared.AllTheThings
                            entry.quests = {}
                            for _, questID in ipairs(T.SortedKeys(compared.quests)) do
                                local quest = compared.quests[questID]
                                if quest.differs then
                                    entry.quests[#entry.quests + 1] = ("%d: %s by QuestieDB, %s by AllTheThings"):format(
                                        questID, tostring(quest.QuestieDB.reason), tostring(quest.AllTheThings.reason))
                                end
                            end
                        end
                        items.held[#items.held + 1] = entry
                    end
                end
            end
            Breathe()
        end

        T.Print("quest sources (%s judges today): %d quests in both, %d of them another answer for an icon judged from the other; %d items with such a quest, %d of them would come out another way, %d of those held by this toon",
            judging, quests.inBoth, quests.differ, items.withShared, items.differ, items.heldDiffer)
        for _, entry in ipairs(items.held) do
            if entry.differs then
                T.Print("  %s (%d): %s by QuestieDB; %s by AllTheThings", tostring(entry.name), entry.id,
                    tostring(entry.QuestieDB), tostring(entry.AllTheThings))
            end
        end
        T.Print("stored; /reload, then luajit tools/test-results.lua questsources")
    end)
end
