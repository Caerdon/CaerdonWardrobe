-- The test addon's record of quest offers and hand-ins (CaerdonWardrobe_Tests/QuestOffers.lua):
-- what the game shows of whether a quest can be done again, at the two moments it may show
-- it, beside what QuestieDB and AllTheThings each have for the quest.
--
-- The game, the two sources and the client's answers are hand-made. A client here names a
-- quest on a list as repeatable, calls a quest's page a daily, and leaves a quest that can be
-- done again unflagged after its hand-in. Whether a real client does the first two is what
-- the record is there to find out; this proves that it keeps what the client showed, for the
-- right quest, beside the right words, and says so once where a source has it otherwise.
--
-- Real code: the addon's item side, the test addon's Core.lua and QuestOffers.lua, Blizzard's
-- base files from the mirror.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local TOON = { name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER", race = "Dwarf",
        faction = "Alliance", level = 33 }

    -- QuestieDB's quests: specialFlags 1 is repeatable, questFlags 4096 a daily.
    local function Questie()
        return {
            [9401] = { name = "Again by Both", specialFlags = 1 },
            [9402] = { name = "Once by Both" },
            [9403] = { name = "Again by QuestieDB", specialFlags = 1 },
            [9404] = { name = "Again by AllTheThings" },
            [9405] = { name = "A Daily by Both", questFlags = 4096 },
            [9406] = { name = "QuestieDB's Alone" },
            [9407] = { name = "Once by Both, on a Page" },
            [9408] = { name = "Again by Both, Listed as Not", specialFlags = 1 },
        }
    end

    local function Quest(questID, fields)
        fields.questID = questID
        fields.key = "questID"
        return fields
    end
    local function AllTheThings()
        local quests = {
            [9401] = Quest(9401, { repeatable = 1 }),
            [9402] = Quest(9402, {}),
            [9403] = Quest(9403, {}),
            [9404] = Quest(9404, { repeatable = 1 }),
            [9405] = Quest(9405, { isDaily = 1 }),
            [9407] = Quest(9407, {}),
            [9408] = Quest(9408, { repeatable = 1 }),
        }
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

    -- questie, app: the sources that are installed.
    -- world.gossip, world.greeting: what somebody offers; world.page: the quest whose page is
    -- open; world.flagged: the quests flagged as done; world.again: the quests the server
    -- does not flag at their hand-in.
    -- saved: what an earlier session of the tests saved; flagged: the quests flagged as done
    -- as the session begins.
    local function World(flavor, questie, app, saved, flagged)
        local world = { gossip = { available = {}, active = {} }, greeting = { available = {}, active = {} },
            flagged = flagged or {}, again = {}, page = nil, daily = {}, weekly = {} }
        local game = H.StockGame(TOON, {})
        world.game = game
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
        game:Set("C_QuestLog.IsOnQuest", function() return false end)
        game:Set("C_QuestLog.IsQuestFlaggedCompleted", function(questID) return world.flagged[questID] == true end)
        game:Set("C_QuestLog.GetNumQuestLogEntries", function() return 0 end)
        game:Set("C_QuestLog.GetInfo", function() return nil end)
        game:Set("C_QuestLog.GetQuestObjectives", function() return {} end)
        game:Set("C_QuestLog.GetTitleForQuestID", function(questID) return "Quest " .. questID end)
        game:Set("HaveQuestData", function() return true end)
        game:Set("C_QuestLog.RequestLoadQuestByID", function() end)
        game:Set("C_QuestLog.GetQuestDifficultyLevel", function() return 0 end)
        game:Set("C_QuestLog.IsQuestTrivial", function() return false end)

        game:Set("C_GossipInfo.GetAvailableQuests", function() return world.gossip.available end)
        game:Set("C_GossipInfo.GetActiveQuests", function() return world.gossip.active end)
        game:Set("GetNumAvailableQuests", function() return #world.greeting.available end)
        game:Set("GetAvailableQuestInfo", function(index)
            local entry = world.greeting.available[index]
            return false, entry.frequency, entry.isRepeatable, false, entry.questID
        end)
        game:Set("GetAvailableTitle", function(index) return world.greeting.available[index].title end)
        game:Set("GetNumActiveQuests", function() return #world.greeting.active end)
        game:Set("GetActiveQuestID", function(index) return world.greeting.active[index].questID end)
        game:Set("GetActiveTitle", function(index)
            local entry = world.greeting.active[index]
            return entry.title, entry.isComplete
        end)
        game:Set("GetQuestID", function() return world.page or 0 end)
        game:Set("QuestIsDaily", function() return world.daily[world.page] == true end)
        game:Set("QuestIsWeekly", function() return world.weekly[world.page] == true end)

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
        if questie then
            local Q = client.env.CaerdonQuestItems
            client:TickUntil(function() return select(2, Q:GetSourceQuestIDs()).QuestieDB == "ready" end, 200)
        end

        -- What an earlier session of the tests saved.
        if saved then
            rawset(client.env, "CaerdonWardrobeTestsDB", saved)
        end
        local wanted = { ["Core.lua"] = true, ["QuestOffers.lua"] = true }
        local T = H.LoadAddon(client, "CaerdonWardrobe_Tests", H.addonDir .. "/CaerdonWardrobe_Tests",
            function(relative) return not wanted[relative] end)
        client:Fire("ADDON_LOADED", "CaerdonWardrobe_Tests")
        client:Fire("PLAYER_LOGIN")
        world.T = T

        function world.Quests()
            local store = T.db.questOffers[T.GetToon().key]
            return store and store.quests or {}
        end
        -- The page a quest is handed in on, then the hand-in: the server flags the quest
        -- unless it is one to do again.
        -- The flag comes a second after the event, as a client's does a moment after it.
        function world.HandIn(questID)
            world.page = questID
            client:Fire("QUEST_COMPLETE")
            client:Fire("QUEST_TURNED_IN", questID, 100, 0)
            if not world.again[questID] then
                client.env.C_Timer.After(1, function() world.flagged[questID] = true end)
            end
            world.page = nil
        end
        function world.Printed(text)
            local found = 0
            for _, line in ipairs(client.printed) do
                if tostring(line):find(text, 1, true) then
                    found = found + 1
                end
            end
            return found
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

    -- A list of gossip: what is offered and what is taken, each with what the list says.
    do
        local world = World("forever", Questie(), AllTheThings())
        world.gossip.available = {
            { questID = 9401, title = "Again by Both", repeatable = true, frequency = 0 },
            { questID = 9402, title = "Once by Both", repeatable = false, frequency = 0 },
            { questID = 9404, title = "Again by AllTheThings", repeatable = true, frequency = 0 },
            { questID = 9406, title = "QuestieDB's Alone", repeatable = false, frequency = 1 },
            { questID = 9405, title = "A Daily by Both", repeatable = false, frequency = 1 },
            { questID = 9408, title = "Again by Both, Listed as Not", repeatable = false, frequency = 0 },
            { questID = 0, title = "No quest at all" },
        }
        world.gossip.active = {
            { questID = 9403, title = "Again by QuestieDB", repeatable = true, isComplete = true, frequency = 0 },
        }
        world.client:Fire("GOSSIP_SHOW")
        local quests = world.Quests()
        local count = 0
        for _ in pairs(quests) do
            count = count + 1
        end
        Equal(count, 7, "gossip: every quest of the two lists has a record, and nothing that is no quest")

        local both = quests[9401] or {}
        Check(both.offer ~= nil and both.offer.repeatable == true and both.offer.via == "gossip" and both.offer.times == 1,
            "gossip: an offered quest has what the list said of it")
        Check(both.sources ~= nil and both.sources.QuestieDB == "repeatable" and both.sources.AllTheThings == "repeatable",
            "gossip: and each source's word beside it")
        Equal(both.title, "Again by Both", "gossip: and its title")
        Check(both.active == nil, "gossip: an offered quest is not one that is taken")

        local once = quests[9402] or {}
        Check(once.offer ~= nil and once.offer.repeatable == false, "gossip: a quest the list has as not repeatable is kept as that")
        Check(once.sources.QuestieDB == false and once.sources.AllTheThings == false, "gossip: done once by both sources")

        local second = quests[9404] or {}
        Check(second.offer.repeatable == true and second.sources.QuestieDB == false and second.sources.AllTheThings == "repeatable",
            "gossip: the quest the sources differ on, with the list's word")
        Equal(world.Printed("quest 9404 Again by AllTheThings: offered as one to do again; QuestieDB has it as done once"), 1,
            "gossip: and a line says the game and QuestieDB are apart")
        Equal(world.Printed("quest 9401"), 0, "gossip: no line for a quest both have as the list has it")
        Equal(world.Printed("quest 9402"), 0, "gossip: none for a quest done once that the list has as not repeatable")
        Check(quests[9408] ~= nil and quests[9408].offer.repeatable == false and quests[9408].sources.QuestieDB == "repeatable",
            "gossip: a quest both have as repeatable that the list has as not")
        Equal(world.Printed("quest 9408"), 0, "gossip: has no line, a list's 'not repeatable' being no word against a source")

        local lone = quests[9406] or {}
        Check(lone.sources.QuestieDB == false and lone.sources.AllTheThings == nil, "gossip: a quest AllTheThings lacks has no word of its")
        Equal(lone.offer.frequency, 1, "gossip: the list's frequency is kept")

        local taken = quests[9403] or {}
        Check(taken.active ~= nil and taken.active.repeatable == true and taken.active.isComplete == true and taken.offer == nil,
            "gossip: a quest that is taken has the list's word and whether it is finished")
        Equal(world.Printed("quest 9403 Again by QuestieDB: listed as one to do again; AllTheThings has it as done once"), 1,
            "gossip: and a line where a source is apart")

        -- Seen again: counted, the line not said twice, and a list without the field takes
        -- nothing back.
        world.gossip.available[3].repeatable = nil
        world.client:Fire("GOSSIP_SHOW")
        quests = world.Quests()
        Equal(quests[9404].offer.times, 2, "gossip again: the offer is counted")
        Equal(quests[9404].offer.repeatable, true, "gossip again: what the list once said stands")
        Equal(world.Printed("quest 9404"), 1, "gossip again: the line is not said twice")
        world.NoErrors("gossip")
    end

    -- A greeting page, which has the same by other functions.
    do
        local world = World("forever", Questie(), AllTheThings())
        world.greeting.available = {
            { questID = 9403, title = "Again by QuestieDB", isRepeatable = true, frequency = 0 },
            { questID = 9402, title = "Once by Both", isRepeatable = false, frequency = 0 },
        }
        world.greeting.active = { { questID = 9401, title = "Again by Both", isComplete = false } }
        world.client:Fire("QUEST_GREETING")
        local quests = world.Quests()
        Check(quests[9403] ~= nil and quests[9403].offer.repeatable == true and quests[9403].offer.via == "greeting",
            "greeting: an offered quest has the page's word")
        Check(quests[9402] ~= nil and quests[9402].offer.repeatable == false, "greeting: and one it has as not repeatable")
        Check(quests[9401] ~= nil and quests[9401].active ~= nil and quests[9401].active.isComplete == false and
            quests[9401].active.repeatable == nil, "greeting: a taken quest is listed, with no word on doing it again")
        Equal(quests[9401].title, "Again by Both", "greeting: by its title")
        Equal(world.Printed("quest 9403 Again by QuestieDB: offered as one to do again; AllTheThings has it as done once"), 1,
            "greeting: a line where a source is apart")
        world.NoErrors("greeting")
    end

    -- A quest's own page.
    do
        local world = World("forever", Questie(), AllTheThings())
        world.daily[9407] = true
        world.page = 9407
        world.client:Fire("QUEST_DETAIL")
        world.page = 9402
        world.client:Fire("QUEST_DETAIL")
        world.page = nil
        world.client:Fire("QUEST_DETAIL")
        local quests = world.Quests()
        Check(quests[9407] ~= nil and quests[9407].detail.daily == true and quests[9407].detail.weekly == false,
            "page: a daily by its page")
        Equal(quests[9407].title, "Quest 9407", "page: with the client's title for it")
        Check(quests[9402] ~= nil and quests[9402].detail.daily == false, "page: and a quest that is none")
        Equal(world.Printed("quest 9407 Quest 9407: its page calls it a daily; QuestieDB has it as done once, AllTheThings has it as done once"),
            1, "page: a line where both sources are apart")
        Equal(world.Printed("quest 9402"), 0, "page: none for a page that says nothing")
        local count = 0
        for _ in pairs(quests) do
            count = count + 1
        end
        Equal(count, 2, "page: a page with no quest is no record")
        world.NoErrors("page")
    end

    -- Hand-ins: the flag some seconds after says whether the quest can be done again.
    do
        local world = World("forever", Questie(), AllTheThings())
        world.again[9401] = true
        world.again[9404] = true
        world.again[9402] = true -- both sources have it as done once, and the server does not flag it
        world.HandIn(9401)
        world.HandIn(9404)
        world.HandIn(9402)
        world.HandIn(9403) -- QuestieDB has it as repeatable, and the server flags it
        world.HandIn(9405) -- a daily, flagged until its reset
        world.client:Tick(10)
        Check(next(world.Quests()) == nil, "hand-in: nothing is read before the flag has settled")
        world.client:Tick(80)
        local quests = world.Quests()

        local both = quests[9401] or {}
        Check(both.handIn ~= nil and both.handIn.flaggedBefore == false and both.handIn.flaggedAfter == false and both.handIns == 1,
            "hand-in: a quest to do again is not flagged after it")
        Equal(world.Printed("quest 9401"), 0, "hand-in: no line where both sources say so")

        Check(quests[9404] ~= nil and quests[9404].handIn.flaggedAfter == false, "hand-in: the quest the sources differ on")
        Equal(world.Printed("quest 9404 Quest 9404: handed in and not flagged as done after it; QuestieDB has it as done once"), 1,
            "hand-in: a line for the source that has it as done once")

        Equal(world.Printed("quest 9402 Quest 9402: handed in and not flagged as done after it; QuestieDB has it as done once, AllTheThings has it as done once"),
            1, "hand-in: a line that names both where both are apart")

        local flagged = quests[9403] or {}
        Check(flagged.handIn ~= nil and flagged.handIn.flaggedAfter == true, "hand-in: a quest done for good is flagged after it")
        Equal(world.Printed("quest 9403 Quest 9403: flagged as done after its hand-in; QuestieDB has it as repeatable"), 1,
            "hand-in: a line for the source that has it as repeatable")

        Check(quests[9405] ~= nil and quests[9405].handIn.flaggedAfter == true, "hand-in: a daily is flagged after it")
        Equal(world.Printed("quest 9405"), 0, "hand-in: which says nothing against a daily")

        -- Handed in again: flagged before is read on the page, and the count goes up.
        world.HandIn(9401)
        world.client:Tick(80)
        quests = world.Quests()
        Check(quests[9401].handIns == 2 and quests[9401].handIn.flaggedBefore == false, "hand-in again: counted")
        world.flagged[9406] = true
        world.again[9406] = true
        world.HandIn(9406)
        world.client:Tick(80)
        Check(world.Quests()[9406].handIn.flaggedBefore == true, "hand-in again: a quest flagged before its hand-in is kept as that")
        world.NoErrors("hand-in")

        -- A later login: the daily is no longer flagged, the quest done for good still is.
        local saved = H.DeepCopy(world.T.db)
        local later = World("forever", Questie(), AllTheThings(), saved, { [9403] = true })
        later.client:Tick(10)
        quests = later.Quests()
        Check(quests[9405] ~= nil and quests[9405].handIn.unflaggedAt ~= nil, "later: a quest no longer flagged is marked as reset")
        Check(quests[9403] ~= nil and quests[9403].handIn.unflaggedAt == nil and quests[9403].handIn.checkedAt ~= nil,
            "later: one still flagged is marked as looked at")
        Check(quests[9401].handIn.checkedAt == nil, "later: one that never was flagged is not looked at")
        later.NoErrors("later")
    end

    -- AllTheThings alone, as on retail: QuestieDB has no word, and none is held against it.
    do
        local world = World("retail", nil, AllTheThings())
        world.gossip.available = {
            { questID = 9403, title = "Once by AllTheThings", repeatable = true, frequency = 0 },
            { questID = 9406, title = "Nobody's", repeatable = true, frequency = 0 },
        }
        world.client:Fire("GOSSIP_SHOW")
        local quests = world.Quests()
        Check(quests[9403] ~= nil and quests[9403].sources.QuestieDB == nil and quests[9403].sources.AllTheThings == false,
            "alone: the one source's word")
        Equal(world.Printed("quest 9403 Once by AllTheThings: offered as one to do again; AllTheThings has it as done once"), 1,
            "alone: and a line that names it alone")
        Check(quests[9406] ~= nil and quests[9406].offer.repeatable == true, "alone: a quest no source has is kept all the same")
        Equal(world.Printed("quest 9406"), 0, "alone: with no line")
        world.NoErrors("alone")
    end

    -- No more quests are kept for a toon than the limit: the ones seen longest ago go.
    do
        local world = World("forever", Questie(), AllTheThings())
        for questID = 20001, 20810 do
            -- A second apart, so that each has its own time.
            world.client:Tick(1, 1)
            world.gossip.available = { { questID = questID, title = "Q" .. questID, repeatable = false } }
            world.client:Fire("GOSSIP_SHOW")
        end
        local quests = world.Quests()
        local count = 0
        for _ in pairs(quests) do
            count = count + 1
        end
        Equal(count, 800, "limit: no more than are kept")
        Check(quests[20001] == nil and quests[20010] == nil and quests[20011] ~= nil and quests[20810] ~= nil,
            "limit: the ones seen longest ago are the ones that went")
        world.NoErrors("limit")
    end
end
