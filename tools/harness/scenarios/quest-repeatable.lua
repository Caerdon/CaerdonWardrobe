-- The test addon's contract quest.repeatable (CaerdonWardrobe_Tests/Contracts.lua): what the
-- client says of a quest that is not in the log on whether it can be done again, beside what
-- QuestieDB and AllTheThings each have for it (CaerdonQuestItems:GetRepeatingBySource).
--
-- The game, the quest database, AllTheThings and the client's answers are hand-made: a
-- client here says "repeatable" or "recurring" of a quest only once it holds the quest's
-- data, answers a request a moment later, and refuses a quest it does not have. Whether a
-- real client does any of that is what the contract is there to find out; this proves that
-- the contract asks the quests it should, counts them by what the sources say, and keeps
-- what the client answered.
--
-- Real code: the addon's item side, the test addon's Core.lua, Runner.lua, Contracts.lua and
-- Plan.lua, Blizzard's base files from the mirror.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local TOON = { name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER", race = "Dwarf",
        faction = "Alliance", level = 33 }

    local RECURRING, NORMAL = 5, 7

    -- QuestieDB's quests: specialFlags 1 is repeatable, questFlags 4096 a daily.
    local function Questie()
        local quests = {
            [9201] = { name = "Again by Both", specialFlags = 1 },
            [9202] = { name = "Daily by Both", questFlags = 4096 },
            [9203] = { name = "Once by Both" },
            [9204] = { name = "Again by QuestieDB", specialFlags = 1 },
            [9205] = { name = "Again by AllTheThings" },
            [9206] = { name = "QuestieDB's Alone" },
            [9208] = { name = "A Daily in the Log", questFlags = 4096 },
        }
        -- More quests both have as done once than are asked of one group.
        for questID = 9300, 9349 do
            quests[questID] = { name = "Once " .. questID }
        end
        return quests
    end

    local function Quest(questID, fields)
        fields.questID = questID
        fields.key = "questID"
        return fields
    end
    local hiddenHeader = { key = "headerID", _hqt = true }
    local function AllTheThings()
        local quests = {
            [9201] = Quest(9201, { repeatable = 1 }),
            [9202] = Quest(9202, { isDaily = 1 }),
            [9203] = Quest(9203, {}),
            [9204] = Quest(9204, {}),
            [9205] = Quest(9205, { repeatable = 1 }),
            [9207] = Quest(9207, { isWeekly = 1 }),
            [9208] = Quest(9208, { isDaily = 1 }),
            -- A hidden copy alone: a quest AllTheThings does not have as one that is offered.
            [9209] = Quest(9209, { repeatable = 1, parent = hiddenHeader }),
        }
        for questID = 9300, 9349 do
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

    -- What the client has for a quest once it holds its data. A quest that is not here is
    -- refused. 9204 and 9205 are the two the sources differ on: it sides with QuestieDB on the
    -- first and with neither's "again" on the second.
    local function ClientQuests()
        local quests = {
            [9201] = { repeatable = true },
            [9202] = { classification = RECURRING },
            [9203] = {},
            [9204] = { repeatable = true },
            [9205] = {},
            [9207] = { classification = RECURRING },
            [9208] = { repeatable = true, classification = RECURRING },
        }
        for questID = 9300, 9349 do
            quests[questID] = {}
        end
        return quests
    end

    -- questie, app: the sources that are installed. log: the quests of the log.
    local function World(flavor, questie, app, log)
        local world = { have = {}, requested = {}, quests = ClientQuests(), answers = true }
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
            game:Set("LibQuestieDB.Enum", { classKeys = { HUNTER = 4 }, raceMaskById = { [3] = 4 } })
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
        game:Set("C_QuestLog.IsQuestFlaggedCompleted", function(questID) return questID == 9204 end)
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
            world.client.env.C_Timer.After(0.2, function()
                local has = world.quests[questID] ~= nil
                if has then
                    world.have[questID] = true
                end
                world.client:Fire("QUEST_DATA_LOAD_RESULT", questID, has)
            end)
        end)
        -- Its word on a quest, which it has only with the quest's data.
        local function Held(questID)
            return world.have[questID] and world.quests[questID] or nil
        end
        game:Set("C_QuestLog.IsRepeatableQuest", function(questID)
            local quest = Held(questID)
            return quest ~= nil and quest.repeatable == true
        end)
        game:Set("C_QuestInfoSystem.GetQuestClassification", function(questID)
            local quest = Held(questID)
            return quest and quest.classification or NORMAL
        end)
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
            (T.db.contracts[T.GetClient().build] or {})["quest.repeatable"] = nil
            T.RunTests({ match = "quest.repeatable", force = true })
            Check(client:TickUntil(function() return not T.IsBusy() end, 3000), label .. ": the job ends")
            return (T.db.contracts[T.GetClient().build] or {})["quest.repeatable"] or {}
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

    -- What each source has a quest as, by its own data.
    do
        local world = World("forever", Questie(), AllTheThings())
        local Q = world.env.CaerdonQuestItems
        world.client:TickUntil(function() return select(2, Q:GetSourceQuestIDs()).QuestieDB == "ready" end, 200)
        local questIDs, states = Q:GetSourceQuestIDs()
        Equal(states.QuestieDB, "ready", "words: QuestieDB's index is built")
        Equal(states.AllTheThings, "ready", "words: AllTheThings is ready")
        -- QuestieDB's 57 and the two only AllTheThings has: 9207, and 9209 whose one copy is hidden.
        Equal(#questIDs, 59, "words: every quest either source lists")
        local words = Q:GetRepeatingBySource(9201)
        Check(words.QuestieDB == "repeatable" and words.AllTheThings == "repeatable", "words: one both have as repeatable")
        words = Q:GetRepeatingBySource(9202)
        Check(words.QuestieDB == "daily" and words.AllTheThings == "isDaily", "words: a daily, as each names it")
        words = Q:GetRepeatingBySource(9203)
        Check(words.QuestieDB == false and words.AllTheThings == false, "words: one both have as done once")
        words = Q:GetRepeatingBySource(9204)
        Check(words.QuestieDB == "repeatable" and words.AllTheThings == false, "words: one they differ on")
        words = Q:GetRepeatingBySource(9206)
        Check(words.QuestieDB == false and words.AllTheThings == nil, "words: one AllTheThings lacks")
        words = Q:GetRepeatingBySource(9207)
        Check(words.QuestieDB == nil and words.AllTheThings == "isWeekly", "words: one QuestieDB lacks")
        words = Q:GetRepeatingBySource(9209)
        Check(words.QuestieDB == nil and words.AllTheThings == nil, "words: a hidden copy is no quest of AllTheThings'")
        -- The addon's own reading is the same as before.
        Equal(world.env.CaerdonQuestItems:CompareSources(9204) ~= nil, true, "words: the comparison still has the quest")
    end

    -- Both sources, on WoW Forever.
    do
        local LOG = {
            { isHeader = true, title = "Somewhere", questID = 0 },
            { isHeader = false, isHidden = false, questID = 9208, frequency = 1, isTask = false },
        }
        local world = World("forever", Questie(), AllTheThings(), LOG)
        local result = world.Run("both")
        Equal(result.status, "info", "both: it answers (" .. tostring(result.message) .. ")")
        local detail = result.detail or {}
        local groups = detail.groups or {}

        local again = groups["QuestieDB again, AllTheThings again"] or {}
        Check(again.inData == 2 and again.asked == 2 and again.held == 2, "both: the two both have as ones to do again are asked")
        Check(again.repeatable == 1 and again.recurring == 1 and again.neither == 0,
            "both: the client's two answers are counted apart")
        Equal(again.changedWithData, 2, "both: and that it said so only with the quest's data")
        local line = Line(again.quests, 9202)
        Check(line:find("9202 Quest 9202: QuestieDB daily, AllTheThings isDaily; the client: IsRepeatableQuest false, classification Recurring; before its data: IsRepeatableQuest false, classification Normal", 1, true) ~= nil,
            "both: a quest's line has each source's word and the client's, before and after (" .. line .. ")")

        local once = groups["QuestieDB once, AllTheThings once"] or {}
        -- 9203 and the fifty.
        Equal(once.inData, 51, "both: every quest both have as done once is counted")
        Equal(once.asked, 20, "both: and twenty of them are asked")
        Check(once.held == 20 and once.neither == 20 and once.repeatable == 0, "both: none of which the client calls repeatable")
        Check(Line(once.quests, 9349) ~= "" or Line(once.quests, 9348) ~= "", "both: spread over the group, to its end")

        local first = groups["QuestieDB again, AllTheThings once"] or {}
        Check(first.inData == 1 and first.asked == 1 and first.repeatable == 1, "both: the one QuestieDB alone has as repeatable, and the client's word")
        local second = groups["QuestieDB once, AllTheThings again"] or {}
        Check(second.inData == 1 and second.asked == 1 and second.neither == 1, "both: the one AllTheThings alone has as repeatable")
        local lone = groups["QuestieDB once, AllTheThings has it not"] or {}
        Check(lone.asked == 1 and lone.held == 0, "both: a quest the client refuses is asked and not counted")
        line = Line(lone.quests, 9206)
        Check(line:find("no data (refused)", 1, true) ~= nil, "both: its line says so (" .. line .. ")")
        Check(Line(first.quests, 9204):find("; done", 1, true) ~= nil, "both: a quest that is done is marked")
        Check(Line(second.quests, 9205):find("; done", 1, true) == nil, "both: and no other")

        -- WoW Forever's fixed quests, which neither source has here.
        local neither = groups["QuestieDB has it not, AllTheThings has it not"] or {}
        Check(neither.inData == 0 and neither.asked == 12 and neither.held == 0, "both: the quests always asked are asked")

        -- The log's quest is beside the groups.
        local log = detail.log or {}
        Equal(#(log.quests or {}), 1, "both: the log's quest is listed")
        Check(log.repeatable == 1 and log.recurring == 1 and log.comesBackByFrequency == 1, "both: with the client's words for it")
        line = (log.quests or {})[1] or ""
        Check(line:find("in the log, frequency Daily", 1, true) ~= nil, "both: and its frequency (" .. line .. ")")
        Check((groups["QuestieDB again, AllTheThings again"] or {}).inData == 2, "both: it is no part of its group")

        local requests = detail.requests or {}
        -- 2 + 20 + 1 + 1 + 1 (9206) + 1 (9207) + 12; the log's quest has its data.
        Equal(requests.asked, 38, "both: the client is asked for every quest it does not hold")
        Check(requests.came == 25 and requests.refused == 13 and requests.noAnswer == 0, "both: and what came of the requests is counted")
        Check(tostring(result.message):find("QuestieDB again, AllTheThings once: 1 of 1 repeatable, 0 recurring", 1, true) ~= nil,
            "both: the result's line has each group (" .. tostring(result.message) .. ")")
        world.NoErrors("both")
    end

    -- A client that answers no request: every quest is waited for once, and none counted.
    do
        local world = World("forever", Questie(), AllTheThings())
        world.answers = false
        local result = world.Run("silent")
        Equal(result.status, "info", "silent: it answers all the same (" .. tostring(result.message) .. ")")
        local detail = result.detail or {}
        local once = (detail.groups or {})["QuestieDB once, AllTheThings once"] or {}
        Check(once.asked == 20 and once.held == 0, "silent: nothing is counted of a quest without its data")
        Check((detail.requests or {}).noAnswer == (detail.requests or {}).asked and (detail.requests or {}).asked > 0,
            "silent: and the requests are said to have had no answer")
        world.NoErrors("silent")
    end

    -- AllTheThings alone, as on retail.
    do
        local world = World("retail", nil, AllTheThings())
        local result = world.Run("alone")
        Equal(result.status, "info", "alone: it answers (" .. tostring(result.message) .. ")")
        local detail = result.detail or {}
        local groups = detail.groups or {}
        local again = groups["QuestieDB has it not, AllTheThings again"] or {}
        -- 9201, 9202, 9205, 9207 and 9208, which is in no log here.
        Check(again.inData == 5 and again.asked == 5 and again.held == 5, "alone: its quests to do again are a group")
        Check(again.repeatable == 2 and again.recurring == 3 and again.neither == 1, "alone: with the client's answers")
        local once = groups["QuestieDB has it not, AllTheThings once"] or {}
        Check(once.inData == 52 and once.asked == 20, "alone: and its quests done once another")
        Equal(groups["QuestieDB has it not, AllTheThings has it not"], nil, "alone: no quest is always asked on retail")
        Check((detail.sources or {}).AllTheThings == "ready" and (detail.sources or {}).QuestieDB ~= "ready",
            "alone: the sources' states are kept")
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
