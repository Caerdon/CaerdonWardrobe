-- The test addon's contract quest.there (CaerdonWardrobe_Tests/Contracts.lua): whether the
-- client refuses the data of a quest that is not in the game, beside what Questie's policy
-- and AllTheThings each have the quest as (CaerdonQuestItems:GetPresenceBySource).
--
-- The game, the quest database, Questie's lists, AllTheThings and the client's answers are
-- hand-made: a client here answers a request a moment later and refuses a quest it does not
-- have. Whether a real client's refusal means the quest is not in the game is what the
-- contract is there to find out; this proves that the contract asks the quests it should,
-- counts them by what the sources say, and keeps what the client answered.
--
-- Real code: the addon's item side, the test addon's Core.lua, Runner.lua, Contracts.lua and
-- Plan.lua, Blizzard's base files from the mirror.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local TOON = { name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER", race = "Dwarf",
        faction = "Alliance", level = 33 }

    local function Questie()
        local quests = {
            [9501] = { name = "There by Both" },
            [9502] = { name = "Hidden by Questie" },
            [9503] = { name = "Hidden, and Removed" },
            [9504] = { name = "Hidden, and an Event's" },
            [9505] = { name = "An Event's by Both" },
            [9506] = { name = "Removed by AllTheThings" },
            [9507] = { name = "Hidden, QuestieDB's Alone" },
            [9508] = { name = "In the Log" },
            [9509] = { name = "A Hidden Trigger" },
            [9512] = { name = "Off the Map Only" },
            [9513] = { name = "Unsorted" },
        }
        -- More quests both have as there than are asked of one group.
        for questID = 9300, 9349 do
            quests[questID] = { name = "There " .. questID }
        end
        -- More quests Questie hides and AllTheThings has as there than a group's sample.
        for questID = 9400, 9429 do
            quests[questID] = { name = "Hidden " .. questID }
        end
        return quests
    end

    -- Questie's own lists: the quests it hides (one of them only off the map), and its
    -- events' quests. filled: false for a Questie that is still starting.
    local HIDDEN = { [9502] = true, [9503] = true, [9504] = true, [9507] = true, [9511] = true, [9512] = "HIDE_ON_MAP" }
    for questID = 9400, 9429 do
        HIDDEN[questID] = true
    end
    local function QuestieLoader(filled)
        local corrections = { hiddenQuests = filled and HIDDEN or {} }
        local events = { IsEventQuest = function(questID) return questID == 9504 or questID == 9505 end }
        local loader = {}
        function loader:ImportModule(name)
            return name == "QuestieCorrections" and corrections or name == "QuestieEvent" and events or {}
        end
        return loader, corrections
    end

    local function Quest(questID, fields)
        fields.questID = questID
        fields.key = "questID"
        return fields
    end
    local function AllTheThings()
        local hiddenHeader = { key = "headerID", _hqt = true }
        local unsortedHeader = { key = "headerID", _unsorted = true }
        local neverHeader = { key = "headerID", u = 1 }
        local eventHeader = { key = "headerID", e = 18 }
        local quests = {
            [9501] = Quest(9501, {}),
            [9502] = Quest(9502, {}),
            [9503] = Quest(9503, { u = 2 }),
            -- The event of what it is listed under.
            [9504] = Quest(9504, { parent = eventHeader }),
            [9505] = Quest(9505, { e = 7 }),
            [9506] = Quest(9506, { u = 2 }),
            [9508] = Quest(9508, {}),
            -- Hidden copies alone: quests AllTheThings does not have as ones that are offered.
            [9509] = Quest(9509, { parent = hiddenHeader }),
            [9510] = Quest(9510, { parent = neverHeader }),
            [9511] = Quest(9511, {}),
            [9512] = Quest(9512, {}),
            [9513] = Quest(9513, { parent = unsortedHeader }),
            [9514] = Quest(9514, {}),
        }
        for questID = 9300, 9349 do
            quests[questID] = Quest(questID, {})
        end
        for questID = 9400, 9429 do
            quests[questID] = Quest(questID, {})
        end
        local caches = { questID = {}, itemIDAsCost = {}, qItemID = {} }
        for questID, quest in pairs(quests) do
            caches.questID[questID] = { quest }
        end
        local app = {}
        function app.GetRawField(field, id)
            return caches[field] and caches[field][id] or nil
        end
        function app.GetRawFieldContainer(field)
            return caches[field]
        end
        function app.GetRelativeValue(group, field)
            while type(group) == "table" do
                local value = rawget(group, field)
                if value ~= nil then
                    return value
                end
                group = rawget(group, "parent")
            end
        end
        function app.AddEventHandler() end
        return app
    end

    -- The quests the client has. Any other is refused: the ones Questie hides but the event
    -- quest of both, and AllTheThings' hidden copies. 9506 it has, though AllTheThings has it
    -- as removed.
    local function ClientQuests()
        local quests = { [9501] = true, [9505] = true, [9506] = true, [9508] = true, [9512] = true, [9514] = true }
        for questID = 9300, 9349 do
            quests[questID] = true
        end
        return quests
    end
    -- Done by the toon: three of the fifty, the one AllTheThings has as removed, one the
    -- client now refuses, and one whose data the client holds from before.
    local DONE = { [9310] = true, [9320] = true, [9330] = true, [9501] = true, [9503] = true, [9506] = true }

    -- questie, app: the sources that are installed. loader: Questie itself. log: the quests
    -- of the log.
    local function World(flavor, questie, app, loader, log)
        local world = { have = { [9501] = true }, requested = {}, quests = ClientQuests(), answers = true }
        local game = H.StockGame(TOON, {})
        if flavor == "retail" then
            game:Set("GetBuildInfo", function() return "12.1.5", "70961", "Nov 1 2026", 120105 end)
            game:Set("WOW_PROJECT_ID", 1)
        end
        if questie then
            local ids = {}
            for questID in pairs(questie) do
                ids[#ids + 1] = questID
            end
            table.sort(ids)
            game:Set("LibQuestieDB.RequireContract", function() return true end)
            game:Set("LibQuestieDB.Quest.GetAllIds", function() return ids end)
            game:Set("LibQuestieDB.Quest.Get", function(questID, field) return questie[questID] and questie[questID][field] end)
            game:Set("LibQuestieDB.Enum", { classKeys = { HUNTER = 4 }, raceMaskById = {} })
        end
        if loader then
            game:Set("QuestieLoader", loader)
        end
        if app then
            game:Set("AllTheThings", app)
        end
        local inLog = {}
        for _, entry in ipairs(log or {}) do
            inLog[entry.questID] = true
            world.have[entry.questID] = true
        end
        game:Set("C_QuestLog.IsOnQuest", function(questID) return inLog[questID] == true end)
        game:Set("C_QuestLog.IsQuestFlaggedCompleted", function(questID) return DONE[questID] == true end)
        game:Set("C_QuestLog.GetNumQuestLogEntries", function() return #(log or {}) end)
        game:Set("C_QuestLog.GetInfo", function(index) return (log or {})[index] end)
        game:Set("C_QuestLog.GetQuestObjectives", function() return {} end)
        game:Set("C_QuestLog.GetTitleForQuestID", function(questID)
            return world.have[questID] and ("Quest " .. questID) or nil
        end)
        game:Set("HaveQuestData", function(questID) return world.have[questID] == true end)
        game:Set("C_QuestLog.RequestLoadQuestByID", function(questID)
            world.requested[#world.requested + 1] = questID
            if not world.answers then
                return
            end
            world.client.env.C_Timer.After(world.slow and world.slow[questID] and 8 or 0.2, function()
                local has = world.quests[questID] ~= nil
                if has then
                    world.have[questID] = true
                end
                world.client:Fire("QUEST_DATA_LOAD_RESULT", questID, has)
            end)
        end)
        game:Set("C_QuestLog.IsRepeatableQuest", function() return false end)
        game:Set("C_QuestInfoSystem.GetQuestClassification", function() return 7 end)
        game:Set("C_QuestLog.IsQuestReplayable", function() return false end)
        game:Set("C_QuestLog.IsWorldQuest", function() return false end)
        game:Set("C_QuestLog.GetQuestType", function() return 0 end)
        game:Set("C_QuestLog.GetQuestTagInfo", function() return nil end)
        game:Set("C_QuestLog.GetQuestDifficultyLevel", function() return 0 end)
        game:Set("C_QuestLog.IsQuestTrivial", function() return false end)

        local client = H.Client.New({ flavor = flavor, provider = game })
        game.client = client
        world.client = client
        H.LoadBlizzardBase(client)
        local namespace = H.LoadAddon(client, "CaerdonWardrobe", H.addonDir)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/Config.lua", namespace)
        rawset(client.env, "CaerdonWardrobeConfig", H.DeepCopy(namespace:GetDefaultConfig()))
        client:Fire("ADDON_LOADED", "CaerdonWardrobe")
        client:Fire("VARIABLES_LOADED")
        client:Fire("PLAYER_LOGIN")
        client:Fire("PLAYER_ENTERING_WORLD", true, false)
        client:Tick(40)
        world.env = client.env

        local wanted = { ["Core.lua"] = true, ["Runner.lua"] = true, ["Contracts.lua"] = true, ["Plan.lua"] = true }
        local T = H.LoadAddon(client, "CaerdonWardrobe_Tests", H.addonDir .. "/CaerdonWardrobe_Tests",
            function(relative) return not wanted[relative] end)
        client:Fire("ADDON_LOADED", "CaerdonWardrobe_Tests")
        client:Fire("PLAYER_LOGIN")
        world.T = T

        function world.Run(label)
            (T.db.contracts[T.GetClient().build] or {})["quest.there"] = nil
            T.RunTests({ match = "quest.there", force = true })
            Check(client:TickUntil(function() return not T.IsBusy() end, 3000), label .. ": the job ends")
            return (T.db.contracts[T.GetClient().build] or {})["quest.there"] or {}
        end
        function world.NoErrors(label)
            Equal(#T.db.errors, 0, label .. ": no error of the tests' own")
            for _, entry in ipairs(T.db.errors) do
                Check(false, label .. ": " .. tostring(entry.message))
            end
            Equal(#client.errors, 0, label .. ": no error reached the error handler")
            for _, message in ipairs(client.errors) do
                Check(false, label .. ": error: " .. message)
            end
        end
        return world
    end

    local function Line(lines, questID)
        for _, line in ipairs(lines or {}) do
            if tostring(line):find("^" .. questID .. " ") then
                return line
            end
        end
        return ""
    end

    local LOG = {
        { isHeader = true, title = "Somewhere", questID = 0 },
        { isHeader = false, isHidden = false, questID = 9508, frequency = 0, isTask = false },
    }

    -- What each source has a quest as, by its own data.
    do
        local world = World("forever", Questie(), AllTheThings(), (QuestieLoader(true)))
        local Q = world.env.CaerdonQuestItems
        world.client:TickUntil(function() return select(2, Q:GetSourceQuestIDs()).QuestieDB == "ready" end, 200)
        Equal(select(2, Q:GetSourceQuestIDs()).Questie, "ready", "words: Questie's policy is ready once its list is filled")
        local words = Q:GetPresenceBySource(9501)
        Check(words.QuestieDB == true and words.Questie == false and words.AllTheThings == "there",
            "words: a quest both have as there")
        words = Q:GetPresenceBySource(9502)
        Check(words.QuestieDB == true and words.Questie == "hidden" and words.AllTheThings == "there",
            "words: one Questie hides and AllTheThings has as there")
        words = Q:GetPresenceBySource(9503)
        Check(words.Questie == "hidden" and words.AllTheThings == "removed", "words: AllTheThings' u 2 is removed")
        words = Q:GetPresenceBySource(9504)
        Check(words.Questie == "hidden" and words.AllTheThings == "event" and words.event == 18,
            "words: an event's by what it is listed under, hidden by Questie first")
        words = Q:GetPresenceBySource(9505)
        Check(words.Questie == "event" and words.AllTheThings == "event" and words.event == 7, "words: an event's by both")
        words = Q:GetPresenceBySource(9507)
        Check(words.QuestieDB == true and words.Questie == "hidden" and words.AllTheThings == nil, "words: one AllTheThings lacks")
        words = Q:GetPresenceBySource(9509)
        Equal(words.AllTheThings, "hidden trigger", "words: a hidden trigger's copy alone")
        words = Q:GetPresenceBySource(9510)
        Check(words.QuestieDB == nil and words.Questie == false and words.AllTheThings == "never implemented",
            "words: a copy that was never implemented, which QuestieDB lacks")
        words = Q:GetPresenceBySource(9511)
        Check(words.QuestieDB == nil and words.Questie == "hidden" and words.AllTheThings == "there",
            "words: Questie's list has a quest QuestieDB lacks")
        words = Q:GetPresenceBySource(9512)
        Check(words.Questie == false and words.AllTheThings == "there", "words: a quest kept off the map only is not hidden")
        words = Q:GetPresenceBySource(9513)
        Equal(words.AllTheThings, "unsorted", "words: an unsorted copy alone")
        words = Q:GetPresenceBySource(9999)
        Check(words.QuestieDB == nil and words.Questie == false and words.AllTheThings == nil, "words: a quest nobody has")
        -- The verdict reads the same data as before.
        local compared = Q:CompareSources(9502)
        Check(compared ~= nil and compared.QuestieDB.reason == "hidden by Questie" and compared.differs == true,
            "words: the verdict has Questie's hidden quest as hidden, and AllTheThings' as another (" ..
            tostring(compared and compared.QuestieDB.reason) .. ", " .. tostring(compared and compared.AllTheThings.reason) .. ")")
    end

    -- Both sources and Questie, on WoW Forever.
    do
        local world = World("forever", Questie(), AllTheThings(), (QuestieLoader(true)), LOG)
        local result = world.Run("both")
        Equal(result.status, "info", "both: it answers (" .. tostring(result.message) .. ")")
        local detail = result.detail or {}
        local groups = detail.groups or {}
        Equal((detail.sources or {}).Questie, "ready", "both: Questie's state is kept")

        local there = groups["Questie there, AllTheThings there"] or {}
        -- 9501, 9512 and the fifty.
        Equal(there.inData, 52, "both: every quest both have as there is counted")
        -- Twenty spread over the group, and the three done ones beside them.
        Equal(there.asked, 23, "both: twenty of them are asked, and the toon's done quests beside them")
        Check(there.held == 1 and there.came == 22 and there.refused == 0, "both: one the client held, the others came")
        Check(Line(there.quests, 9501):find("the client: held its data", 1, true) ~= nil,
            "both: a quest it held says so (" .. Line(there.quests, 9501) .. ")")
        Check(Line(there.quests, 9310):find("the client: its data came; done", 1, true) ~= nil,
            "both: a done quest is asked and marked (" .. Line(there.quests, 9310) .. ")")

        local hidden = groups["Questie hides it, AllTheThings there"] or {}
        -- 9502 and the thirty: more than a sample, and all of them asked, the two differing.
        Check(hidden.inData == 31 and hidden.asked == 31 and hidden.refused == 31 and hidden.came == 0,
            "both: every quest Questie hides and AllTheThings has as there is asked, and refused")
        local line = Line(hidden.quests, 9502)
        Check(line:find("9502 ?: Questie hides it, AllTheThings there; the client: refused", 1, true) ~= nil,
            "both: its line has each side's word and the client's (" .. line .. ")")

        local removed = groups["Questie hides it, AllTheThings removed"] or {}
        Check(removed.asked == 1 and removed.refused == 1, "both: one both keep out")
        Check(Line(removed.quests, 9503):find("the client: refused; done", 1, true) ~= nil, "both: which the toon did once")
        local event = groups["Questie hides it, AllTheThings an event's"] or {}
        Check(event.asked == 1 and event.refused == 1, "both: an event's quest Questie hides")
        Check(Line(event.quests, 9504):find("AllTheThings an event's 18;", 1, true) ~= nil,
            "both: with the event on its line (" .. Line(event.quests, 9504) .. ")")
        local events = groups["Questie an event's, AllTheThings an event's"] or {}
        Check(events.asked == 1 and events.came == 1, "both: an event's by both, which the client has")
        local kept = groups["Questie there, AllTheThings removed"] or {}
        Check(kept.asked == 1 and kept.came == 1 and kept.refused == 0, "both: a quest AllTheThings has as removed and the client hands over")
        local lone = groups["Questie hides it, AllTheThings has it not"] or {}
        Check(lone.asked == 1 and lone.refused == 1, "both: one Questie hides that AllTheThings lacks")
        local trigger = groups["Questie there, AllTheThings a hidden trigger"] or {}
        Check(trigger.asked == 1 and trigger.refused == 1, "both: a hidden trigger of AllTheThings'")
        local never = groups["Questie has it not, AllTheThings never implemented"] or {}
        Check(never.asked == 1 and never.refused == 1, "both: one AllTheThings has as never implemented")
        local listed = groups["Questie hides it (QuestieDB has it not), AllTheThings there"] or {}
        Check(listed.asked == 1 and listed.refused == 1, "both: one in Questie's list alone")
        local unsorted = groups["Questie there, AllTheThings unsorted"] or {}
        Check(unsorted.asked == 1 and unsorted.refused == 1, "both: an unsorted one")
        local second = groups["Questie has it not, AllTheThings there"] or {}
        Check(second.asked == 1 and second.came == 1, "both: one AllTheThings alone has")

        -- The toon's done quests, wherever they are.
        local done = detail.done or {}
        Check(done.inData == 6 and done.notHeld == 5, "both: the done quests are counted, and those the client did not hold")
        Check(done.asked == 6 and done.held == 1 and done.came == 4 and done.refused == 1, "both: and what the client said of each")
        Check(Line(done.quests, 9503) ~= "" and Line(done.quests, 9330) ~= "", "both: with a line each")

        local log = detail.log or {}
        Equal(#(log.quests or {}), 1, "both: the log's quest is listed")
        Check(log.held == 1 and ((log.quests or {})[1] or ""):find("; in the log", 1, true) ~= nil, "both: held, and marked as the log's")
        Equal(there.inData, 52, "both: it is no part of its group")

        local requests = detail.requests or {}
        -- 22 of the group both have as there, the thirty and the eleven singles; 9501 and the
        -- log's are held.
        Equal(requests.asked, 63, "both: the client is asked for every quest it does not hold")
        Check(requests.came == 25 and requests.refused == 38 and requests.noAnswer == 0, "both: and what came of the requests is counted")
        Check(tostring(result.message):find("Questie hides it, AllTheThings there: 31 of 31", 1, true) ~= nil,
            "both: the result's line has each group's refusals (" .. tostring(result.message) .. ")")
        Check(tostring(result.message):find("Of 5 done quests it did not hold, 1 refused", 1, true) ~= nil,
            "both: and the done quests'")
        world.NoErrors("both")
    end

    -- Questie fills its list a moment after the contract begins: it is waited for.
    do
        local loader, corrections = QuestieLoader(false)
        local world = World("forever", Questie(), AllTheThings(), loader)
        Equal(select(2, world.env.CaerdonQuestItems:GetSourceQuestIDs()).Questie, "starting", "late: Questie is starting")
        world.client.env.C_Timer.After(3, function()
            corrections.hiddenQuests = HIDDEN
        end)
        local result = world.Run("late")
        local detail = result.detail or {}
        Equal((detail.sources or {}).Questie, "ready", "late: the contract waited for Questie's list")
        Check(((detail.groups or {})["Questie hides it, AllTheThings there"] or {}).refused == 31, "late: and has its hidden quests")
        world.NoErrors("late")
    end

    -- QuestieDB without Questie: its quests have no word on being there.
    do
        local world = World("forever", Questie(), AllTheThings())
        local result = world.Run("no Questie")
        local detail = result.detail or {}
        Equal((detail.sources or {}).Questie, "missing", "no Questie: its state says so")
        local groups = detail.groups or {}
        -- 9501, 9502, 9508 (in no log here), 9512, the fifty and the thirty.
        Equal((groups["Questie there (no Questie), AllTheThings there"] or {}).inData, 84, "no Questie: QuestieDB's quests are there by its data")
        Check(groups["Questie hides it, AllTheThings there"] == nil, "no Questie: and none is hidden")
        Check((groups["Questie there (no Questie), AllTheThings removed"] or {}).inData == 2, "no Questie: AllTheThings' word stands alone")
        world.NoErrors("no Questie")
    end

    -- A client that answers two quests after their batch was given up on: they are counted
    -- as what it answered in the end, and marked late.
    do
        local world = World("forever", Questie(), AllTheThings(), (QuestieLoader(true)))
        world.slow = { [9502] = true, [9514] = true }
        local result = world.Run("slow")
        local detail = result.detail or {}
        local hidden = (detail.groups or {})["Questie hides it, AllTheThings there"] or {}
        Check(hidden.refused == 31 and hidden.noAnswer == 0 and hidden.late == 1, "slow: a late refusal is a refusal")
        Check(Line(hidden.quests, 9502):find("the client: refused (late)", 1, true) ~= nil,
            "slow: and its line says it was late (" .. Line(hidden.quests, 9502) .. ")")
        local second = (detail.groups or {})["Questie has it not, AllTheThings there"] or {}
        Check(second.came == 1 and second.late == 1 and Line(second.quests, 9514):find("its data came (late)", 1, true) ~= nil,
            "slow: late data is data that came")
        local requests = detail.requests or {}
        Check(requests.late == 2 and requests.noAnswer == 0, "slow: the requests say how many were late")
        Check(type(requests.waits) == "table" and #requests.waits > 0, "slow: and how long each batch was waited for")
        world.NoErrors("slow")
    end

    -- A client that answers no request: every quest is waited for once, and none counted.
    do
        local world = World("forever", Questie(), AllTheThings(), (QuestieLoader(true)))
        world.answers = false
        local result = world.Run("silent")
        Equal(result.status, "info", "silent: it answers all the same (" .. tostring(result.message) .. ")")
        local detail = result.detail or {}
        local hidden = (detail.groups or {})["Questie hides it, AllTheThings there"] or {}
        Check(hidden.asked == 31 and hidden.refused == 0 and hidden.noAnswer == 31, "silent: silence is not a refusal")
        Check((detail.requests or {}).noAnswer == (detail.requests or {}).asked and (detail.requests or {}).asked > 0,
            "silent: and the requests are said to have had no answer")
        world.NoErrors("silent")
    end

    -- AllTheThings alone, as on retail.
    do
        local world = World("retail", nil, AllTheThings())
        local result = world.Run("alone")
        Equal(result.status, "info", "alone: it answers (" .. tostring(result.message) .. ")")
        local groups = (result.detail or {}).groups or {}
        local there = groups["Questie has it not, AllTheThings there"] or {}
        -- 9501, 9502, 9508 (in no log here), 9511, 9512, 9514, the fifty and the thirty.
        Check(there.inData == 86 and there.asked >= 20 and there.asked <= 23 and there.came + there.refused == there.asked,
            "alone: its quests that are there are a group, twenty of them asked and the done ones beside")
        local removed = groups["Questie has it not, AllTheThings removed"] or {}
        Check(removed.inData == 2 and removed.asked == 2 and removed.came == 1 and removed.refused == 1,
            "alone: and its removed quests another")
        Check((groups["Questie has it not, AllTheThings an event's"] or {}).inData == 2, "alone: its events' quests a third")
        world.NoErrors("alone")
    end

    -- Neither source: nothing to pick the quests by.
    do
        local world = World("retail")
        local result = world.Run("none")
        Equal(result.status, "skip", "none: it is skipped")
        Check(tostring(result.message):find("needs QuestieDB or AllTheThings", 1, true) ~= nil,
            "none: and says what it needs (" .. tostring(result.message) .. ")")
        Equal(#world.requested, 0, "none: the client is asked for nothing")
        world.NoErrors("none")
    end
end
