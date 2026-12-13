-- The test addon's contract quest.faction (CaerdonWardrobe_Tests/Contracts.lua): which faction
-- the client names for a quest that is not in the log, beside who QuestieDB and AllTheThings
-- each have the quest as being for (CaerdonQuestItems:GetTakersBySource).
--
-- The game, the quest database, AllTheThings and the client's answers are hand-made: a
-- client here names a quest's faction only once it holds the quest's data, answers a request
-- a moment later, and refuses a quest it does not have. Whether a real client does any of
-- that is what the contract is there to find out; this proves that the contract asks the
-- quests it should, counts them by what the sources say, and keeps what the client answered.
--
-- Real code: the addon's item side, the test addon's Core.lua, Runner.lua, Contracts.lua and
-- Plan.lua, Blizzard's base files from the mirror.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local TOON = { name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER", race = "Dwarf",
        faction = "Alliance", level = 33 }

    local ALLIANCE, HORDE = 1, 2
    -- QuestieDB's race bits, as WoW Forever's library has them.
    local RACE_MASKS = { [1] = 1, [2] = 2, [3] = 4, [4] = 8, [5] = 16, [6] = 32, [7] = 64, [8] = 128,
        [95] = 4294967296, [96] = 8589934592 }
    local ALLIANCE_MASK, HORDE_MASK = 4294967373, 8589934770
    local RACE_FACTION = { [1] = "Alliance", [3] = "Alliance", [4] = "Alliance", [7] = "Alliance", [95] = "Alliance",
        [2] = "Horde", [5] = "Horde", [6] = "Horde", [8] = "Horde", [96] = "Horde" }

    local function Questie()
        local quests = {
            [9401] = { name = "Alliance by Both", requiredRaces = ALLIANCE_MASK },
            -- A bare classic faction mask.
            [9402] = { name = "Horde by Both", requiredRaces = 178 },
            [9403] = { name = "Anyone by Both" },
            [9404] = { name = "Horde by QuestieDB", requiredRaces = HORDE_MASK },
            [9405] = { name = "Alliance by AllTheThings" },
            [9406] = { name = "QuestieDB's Alone", requiredRaces = ALLIANCE_MASK },
            [9408] = { name = "In the Log", requiredRaces = ALLIANCE_MASK },
            [9410] = { name = "Dwarves by QuestieDB", requiredRaces = 4 },
            -- Dwarves and tauren.
            [9411] = { name = "Races of Both by QuestieDB", requiredRaces = 36 },
        }
        -- More quests both have as anyone's than are asked of one group.
        for questID = 9300, 9349 do
            quests[questID] = { name = "Anyone " .. questID }
        end
        return quests
    end

    local function Quest(questID, fields)
        fields.questID = questID
        fields.key = "questID"
        return fields
    end
    local hiddenHeader = { key = "headerID", _hqt = true }
    local allianceHeader = { key = "headerID", r = 2 }
    local function AllTheThings()
        local quests = {
            [9401] = Quest(9401, { r = 2 }),
            [9402] = Quest(9402, { r = 1 }),
            [9403] = Quest(9403, {}),
            [9404] = Quest(9404, {}),
            -- The faction of what it is listed under.
            [9405] = Quest(9405, { parent = allianceHeader }),
            [9407] = Quest(9407, { races = { 3 } }),
            [9408] = Quest(9408, { r = 2 }),
            -- A hidden copy alone: a quest AllTheThings does not have as one that is offered.
            [9409] = Quest(9409, { r = 1, parent = hiddenHeader }),
            [9410] = Quest(9410, { races = { 3, 1 } }),
            [9411] = Quest(9411, {}),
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

    -- The faction the client names for a quest once it holds its data. A quest that is not
    -- here is refused. 9404 and 9405 are the two the sources differ on: it sides with
    -- QuestieDB on both.
    local function ClientQuests()
        local quests = {
            [9401] = { faction = ALLIANCE },
            [9402] = { faction = HORDE },
            [9403] = {},
            [9404] = { faction = HORDE },
            [9405] = {},
            [9407] = { faction = ALLIANCE },
            [9408] = { faction = ALLIANCE },
            [9410] = { faction = ALLIANCE },
            [9411] = {},
        }
        for questID = 9300, 9349 do
            quests[questID] = {}
        end
        return quests
    end

    -- questie, app: the sources that are installed. log: the quests of the log. noFactionCall:
    -- a client without GetQuestFactionGroup.
    local function World(flavor, questie, app, log, noFactionCall)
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
            game:Set("LibQuestieDB.Enum", { classKeys = { HUNTER = 4 }, raceMaskById = RACE_MASKS })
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
        game:Set("C_QuestLog.IsQuestFlaggedCompleted", function(questID) return questID == 9404 end)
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
        if not noFactionCall then
            game:Set("GetQuestFactionGroup", function(questID)
                local quest = world.have[questID] and world.quests[questID] or nil
                return quest and quest.faction or nil
            end)
        end
        game:Set("C_CreatureInfo.GetFactionInfo", function(raceID)
            local faction = RACE_FACTION[raceID]
            return faction and { name = faction, groupTag = faction } or nil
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
            (T.db.contracts[T.GetClient().build] or {})["quest.faction"] = nil
            T.RunTests({ match = "quest.faction", force = true })
            Check(client:TickUntil(function() return not T.IsBusy() end, 3000), label .. ": the job ends")
            return (T.db.contracts[T.GetClient().build] or {})["quest.faction"] or {}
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

    -- Who each source has a quest as being for, by its own data.
    do
        local world = World("forever", Questie(), AllTheThings())
        local Q = world.env.CaerdonQuestItems
        world.client:TickUntil(function() return select(2, Q:GetSourceQuestIDs()).QuestieDB == "ready" end, 200)
        local words = Q:GetTakersBySource(9401)
        Check(type(words.QuestieDB) == "table" and table.concat(words.QuestieDB.races, ",") == "1,3,4,7,95" and
            words.QuestieDB.faction == nil, "words: QuestieDB's mask is the races whose bit it has")
        Check(type(words.AllTheThings) == "table" and words.AllTheThings.faction == "Alliance" and
            words.AllTheThings.races == nil, "words: AllTheThings' r is the faction")
        words = Q:GetTakersBySource(9402)
        Check(type(words.QuestieDB) == "table" and words.QuestieDB.faction == "Horde" and words.QuestieDB.races == nil,
            "words: a bare classic faction mask is the faction")
        Equal(words.AllTheThings and words.AllTheThings.faction, "Horde", "words: and r 1 the Horde")
        words = Q:GetTakersBySource(9403)
        Check(words.QuestieDB == false and words.AllTheThings == false, "words: a quest both have as anyone's")
        words = Q:GetTakersBySource(9404)
        Check(type(words.QuestieDB) == "table" and table.concat(words.QuestieDB.races, ",") == "2,5,6,8,96" and
            words.AllTheThings == false, "words: one QuestieDB alone has as a faction's")
        words = Q:GetTakersBySource(9405)
        Check(words.QuestieDB == false and type(words.AllTheThings) == "table" and words.AllTheThings.faction == "Alliance",
            "words: the faction of what AllTheThings lists a quest under is the quest's")
        words = Q:GetTakersBySource(9406)
        Check(type(words.QuestieDB) == "table" and words.AllTheThings == nil, "words: one AllTheThings lacks")
        words = Q:GetTakersBySource(9407)
        Check(words.QuestieDB == nil and type(words.AllTheThings) == "table" and
            table.concat(words.AllTheThings.races, ",") == "3", "words: one QuestieDB lacks, with its list of races")
        words = Q:GetTakersBySource(9409)
        Check(words.QuestieDB == nil and words.AllTheThings == nil, "words: a hidden copy is no quest of AllTheThings'")
        words = Q:GetTakersBySource(9410)
        Equal(table.concat(words.AllTheThings.races, ","), "1,3", "words: a list of races is a copy, sorted")
        -- The verdict reads the same fields as before: a dwarf is let in by the list, kept
        -- out by the other faction's r.
        local compared = Q:CompareSources(9402)
        Check(compared ~= nil, "words: the comparison still has the quest")
    end

    -- Both sources, on WoW Forever.
    do
        local LOG = {
            { isHeader = true, title = "Somewhere", questID = 0 },
            { isHeader = false, isHidden = false, questID = 9408, frequency = 0, isTask = false },
        }
        local world = World("forever", Questie(), AllTheThings(), LOG)
        local result = world.Run("both")
        Equal(result.status, "info", "both: it answers (" .. tostring(result.message) .. ")")
        local detail = result.detail or {}
        local groups = detail.groups or {}

        local alliance = groups["QuestieDB Alliance, AllTheThings Alliance"] or {}
        -- 9401, and 9410, whose races are all the Alliance's by both.
        Check(alliance.inData == 2 and alliance.asked == 2 and alliance.held == 2, "both: the quests both have as the Alliance's are asked")
        Check(alliance.alliance == 2 and alliance.horde == 0 and alliance.none == 0, "both: and the client's faction counted")
        Equal(alliance.changedWithData, 2, "both: which it named only with the quest's data")
        local line = Line(alliance.quests, 9410)
        Check(line:find("9410 Quest 9410: QuestieDB Alliance (races 3), AllTheThings Alliance (races 1, 3); the client: Alliance; before its data: no faction", 1, true) ~= nil,
            "both: a quest's line has each source's word with its races, and the client's before and after (" .. line .. ")")

        local horde = groups["QuestieDB Horde, AllTheThings Horde"] or {}
        Check(horde.inData == 1 and horde.horde == 1, "both: the Horde's quest, by a bare mask and by r")

        local anyone = groups["QuestieDB anyone, AllTheThings anyone"] or {}
        -- 9403 and the fifty.
        Equal(anyone.inData, 51, "both: every quest both have as anyone's is counted")
        Equal(anyone.asked, 20, "both: and twenty of them are asked")
        Check(anyone.held == 20 and anyone.none == 20 and anyone.alliance == 0, "both: for none of which the client names a faction")
        Check(Line(anyone.quests, 9349) ~= "" or Line(anyone.quests, 9348) ~= "", "both: spread over the group, to its end")

        local first = groups["QuestieDB Horde, AllTheThings anyone"] or {}
        Check(first.inData == 1 and first.asked == 1 and first.horde == 1, "both: the one QuestieDB alone has as the Horde's, and the client's word")
        Check(Line(first.quests, 9404):find("; done", 1, true) ~= nil, "both: a quest that is done is marked")
        Check(Line(first.quests, 9404):find("AllTheThings anyone; the client: Horde; before its data: no faction", 1, true) ~= nil,
            "both: and its line names the Horde (" .. Line(first.quests, 9404) .. ")")
        local second = groups["QuestieDB anyone, AllTheThings Alliance"] or {}
        Check(second.inData == 1 and second.asked == 1 and second.none == 1, "both: the one AllTheThings alone has as the Alliance's")
        Check(Line(second.quests, 9405):find("; done", 1, true) == nil, "both: and no other is marked done")
        local mixed = groups["QuestieDB races of both, AllTheThings anyone"] or {}
        Check(mixed.inData == 1 and mixed.asked == 1 and mixed.none == 1, "both: a list with races of both factions is its own side")
        Check(Line(mixed.quests, 9411):find("QuestieDB races of both (races 3, 6)", 1, true) ~= nil, "both: with its races on the line")

        local lone = groups["QuestieDB Alliance, AllTheThings has it not"] or {}
        Check(lone.asked == 1 and lone.held == 0 and lone.alliance == 0, "both: a quest the client refuses is asked and not counted")
        line = Line(lone.quests, 9406)
        Check(line:find("no data (refused)", 1, true) ~= nil, "both: its line says so (" .. line .. ")")
        local other = groups["QuestieDB has it not, AllTheThings Alliance"] or {}
        Check(other.asked == 1 and other.alliance == 1, "both: a quest AllTheThings alone has")

        -- The log's quest is beside the groups.
        local log = detail.log or {}
        Equal(#(log.quests or {}), 1, "both: the log's quest is listed")
        Check(log.alliance == 1 and log.horde == 0, "both: with the client's faction for it")
        Check(((log.quests or {})[1] or ""):find("; in the log", 1, true) ~= nil, "both: and marked as the log's")
        Equal(alliance.inData, 2, "both: it is no part of its group")

        local requests = detail.requests or {}
        -- 2 + 1 + 20 + 1 + 1 + 1 + 1 (9406) + 1 (9407); the log's quest has its data.
        Equal(requests.asked, 28, "both: the client is asked for every quest it does not hold")
        Check(requests.came == 27 and requests.refused == 1 and requests.noAnswer == 0, "both: and what came of the requests is counted")
        Check(tostring(result.message):find("QuestieDB Horde, AllTheThings anyone: 0 Alliance, 1 Horde, 0 no faction of 1", 1, true) ~= nil,
            "both: the result's line has each group (" .. tostring(result.message) .. ")")
        Check((detail.toon or {}).faction == "Alliance", "both: the toon's faction is kept")
        world.NoErrors("both")
    end

    -- A client that answers no request: every quest is waited for once, and none counted.
    do
        local world = World("forever", Questie(), AllTheThings())
        world.answers = false
        local result = world.Run("silent")
        Equal(result.status, "info", "silent: it answers all the same (" .. tostring(result.message) .. ")")
        local detail = result.detail or {}
        local anyone = (detail.groups or {})["QuestieDB anyone, AllTheThings anyone"] or {}
        Check(anyone.asked == 20 and anyone.held == 0 and anyone.none == 0, "silent: nothing is counted of a quest without its data")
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
        local alliance = groups["QuestieDB has it not, AllTheThings Alliance"] or {}
        -- 9401, 9405, 9407, 9410 and 9408, which is in no log here.
        Check(alliance.inData == 5 and alliance.asked == 5 and alliance.held == 5, "alone: its Alliance quests are a group")
        Check(alliance.alliance == 4 and alliance.none == 1, "alone: with the client's answers")
        local anyone = groups["QuestieDB has it not, AllTheThings anyone"] or {}
        -- 9403, 9404, 9411 and the fifty.
        Check(anyone.inData == 53 and anyone.asked == 20, "alone: and its quests for anyone another")
        world.NoErrors("alone")
    end

    -- A client without the function: nothing is asked.
    do
        local world = World("forever", Questie(), AllTheThings(), nil, true)
        local result = world.Run("no function")
        Equal(result.status, "skip", "no function: it is skipped")
        Equal(#world.requested, 0, "no function: the client is asked for nothing")
        world.NoErrors("no function")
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
