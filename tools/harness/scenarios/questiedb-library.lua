-- How the addon comes by QuestieDB's library (CaerdonQuestieDB.lua).
--
-- QuestieDB hands its library to an addon that asks for it by contract and name
-- (GetLibQuestieDB, from its contract 6 on) and is taking away the global the library was read
-- from before: first it tells the player to update every addon that reads the global, then
-- the global is gone. So where the function is there, the addon asks it and never reads the
-- global, also where QuestieDB refuses the contract; the global is for a QuestieDB from before
-- the function.
--
-- The games here are hand-made. Each has the library as QuestieDB of that time would: the
-- function and the global, the global alone, neither. What a real QuestieDB answers is seen in
-- a client and in the recordings.
--
-- Real code: the addon's item side and features/DebugFrame.lua, Blizzard's base files from the
-- mirror.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local TOON = { name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER", race = "Dwarf",
        faction = "Alliance", level = 29 }
    local FANG, THREAD = 900001, 900002
    local function Items()
        return {
            -- A quest the toon has not picked up takes it.
            [FANG] = { name = "Cracked Fang", quality = 0, level = 5, minLevel = 0, type = "Miscellaneous",
                subType = "Junk", stack = 20, price = 12, classID = 15, subClassID = 0 },
            -- Sold by three vendors.
            [THREAD] = { name = "Coarse Thread", quality = 1, level = 5, minLevel = 0, type = "Trade Goods",
                subType = "Other", stack = 20, price = 10, classID = 7, subClassID = 11 },
        }
    end
    local QUESTS = {
        [7001] = { name = "Fangs for the Collector", objectives = { [3] = { { FANG } } }, startedBy = { { 5 } },
            requiredLevel = 25, questLevel = 28 },
    }

    -- library: "function" (a QuestieDB with GetLibQuestieDB, which has the global too),
    -- "global" (one from before it), nil (no QuestieDB). answer: what the function does when
    -- it is asked.
    local function World(library, answer)
        local world = { asked = {}, required = {} }
        local game = H.StockGame(TOON, Items())
        world.game = game

        function world.AddLibrary(kind)
            game:Set("LibQuestieDB.RequireContract", function(contract)
                world.required[#world.required + 1] = contract
                return true
            end)
            game:Set("LibQuestieDB.Quest.GetAllIds", function() return { 7001 } end)
            game:Set("LibQuestieDB.Quest.Get", function(questID, field) return QUESTS[questID] and QUESTS[questID][field] end)
            game:Set("LibQuestieDB.Item.Get", function(itemID, field)
                return itemID == THREAD and field == "vendors" and { 11, 12, 13 } or nil
            end)
            game:Set("LibQuestieDB.Enum", { classKeys = { HUNTER = 4 }, raceMaskById = { [3] = 4 } })
            game:Set("LibQuestieDB.contractVersion", 6)
            game:Set("LibQuestieDB.readMode", "baked")
            game:Set("LibQuestieDB.minSupportedContract", 1)
            game:Set("LibQuestieDB.plannedMinSupportedContract", world.plannedFloor or 1)
            if kind == "function" then
                game:Set("GetLibQuestieDB", function(...)
                    world.asked[#world.asked + 1] = { n = select("#", ...), ... }
                    return answer(game)
                end)
            end
        end
        if library then
            world.AddLibrary(library)
        end
        game:Set("C_QuestLog.IsOnQuest", function() return false end)
        game:Set("C_QuestLog.GetTitleForQuestID", function() return nil end)
        game:Set("C_AddOns.GetAddOnInfo", function(name) return name, name, "", true, nil, "INSECURE" end)
        game:Set("PLAYER_FACTION_GROUP", { [0] = "Horde", [1] = "Alliance" })
        game:Set("GetInstanceInfo", function() return "Elsewhere", "none" end)

        local client = H.Client.New({ flavor = "forever", provider = game })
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
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "features/DebugFrame.lua", namespace)
        local env = client.env
        world.env = env

        -- The quest module's answer for the fang, with the frames its index takes.
        function world.Quests()
            env.CaerdonQuestItems:GetItemQuestInfo(FANG, "Cracked Fang")
            client:Tick(20)
            return env.CaerdonQuestItems:GetItemQuestInfo(FANG, "Cracked Fang")
        end
        function world.State()
            return env.CaerdonQuestItems:GetDebugState().provider
        end
        function world.Vendors()
            return env.CaerdonVendorGoods:GetVendorCount(THREAD)
        end
        -- The global was read where the mocked client has handed it out.
        function world.GlobalRead()
            return rawget(env, "LibQuestieDB") ~= nil
        end
        function world.Row(label)
            local item = env.CaerdonItem:CreateFromItemID(FANG)
            local loaded = false
            item:ContinueOnItemLoad(function() loaded = true end)
            client:TickUntil(function() return loaded end, 10)
            local payload = env.CaerdonWardrobe:GetFeature("DebugFrame"):BuildClipboardPayload(item)
            for line in (payload .. "\n"):gmatch("(.-)\n") do
                if line:find(label, 1, true) then
                    return line
                end
            end
        end
        return world
    end

    local function Takes(info)
        return type(info) == "table" and type(info.quests) == "table" and info.quests[1] ~= nil
            and info.quests[1].questID == 7001
    end

    ------------------------------------------------------------------------------------------
    -- A QuestieDB that hands its library over
    ------------------------------------------------------------------------------------------
    do
        local world = World("function", function(game) return game:Table("LibQuestieDB") end)
        Equal(#world.asked, 0, "function: nothing is asked before the first item is")
        Check(Takes(world.Quests()), "function: the quest that takes the item is found")
        Equal(world.State().state, "ready", "function: the quest database is read")
        Equal(world.Vendors(), 3, "function: and so is who sells an item")
        world.Quests()
        world.Vendors()
        Equal(#world.asked, 1, "function: the library is asked for once, for both modules")
        local asked = world.asked[1] or {}
        Equal(asked.n, 2, "function: with two values")
        Equal(asked[1], 6, "function: the contract the addon is written for")
        Equal(asked[2], "CaerdonWardrobe", "function: and the addon's name")
        Equal(#world.required, 0, "function: the contract is not asked about a second way")
        Check(not world.GlobalRead(), "function: the global is never read")
        local row = world.Row("Quest Database:")
        Check(row and row:find("asked for contract 6 with GetLibQuestieDB", 1, true) ~= nil,
            "function: the export says how the library was asked for (" .. tostring(row) .. ")")
        Check(row and not row:find("upcoming", 1, true), "function: and nothing of a contract that will end")
        Equal(#world.client.errors, 0, "function: no error reached the error handler")
    end

    -- A QuestieDB that has announced the end of the addon's contract.
    do
        local world = World(nil)
        world.plannedFloor = 7
        world.AddLibrary("function")
        -- The answer is set after the world is made.
        world.game:Set("GetLibQuestieDB", function() return world.game:Table("LibQuestieDB") end)
        Check(Takes(world.Quests()), "planned: the library is read as before")
        local row = world.Row("Quest Database:")
        Check(row and row:find("which an upcoming QuestieDB will not take (7 and later)", 1, true) ~= nil,
            "planned: and the export says the contract will end (" .. tostring(row) .. ")")
    end

    ------------------------------------------------------------------------------------------
    -- A QuestieDB that refuses the contract
    ------------------------------------------------------------------------------------------
    do
        local world = World("function", function() return nil, "QuestieDB contract mismatch: needs 6" end)
        Check(not Takes(world.Quests()), "refused: no quest is named for the item")
        Equal(world.State().state, "unsupported", "refused: the quest database is one the addon cannot read")
        local count, reason = world.Vendors()
        Equal(count, nil, "refused: nothing says who sells an item")
        Equal(reason, "this QuestieDB is not one the addon can read", "refused: and why")
        world.Quests()
        world.Vendors()
        world.env.CaerdonWardrobe:RefreshItems()
        world.Quests()
        Equal(#world.asked, 1, "refused: asked once, and not again at a refresh")
        Check(not world.GlobalRead(), "refused: the global is not read in the library's place")
        Equal(#world.required, 0, "refused: nor asked about the contract")
        local row = world.Row("Quest Database Refused:")
        Check(row and row:find("QuestieDB contract mismatch: needs 6", 1, true) ~= nil,
            "refused: the export has QuestieDB's words (" .. tostring(row) .. ")")
        Equal(#world.client.errors, 0, "refused: no error reached the error handler")
    end

    -- The function raises an error.
    do
        local world = World("function", function() error("GetLibQuestieDB: pass your addon's name") end)
        Check(not Takes(world.Quests()), "error: no quest is named for the item")
        Equal(world.State().state, "unsupported", "error: the quest database is one the addon cannot read")
        Check(not world.GlobalRead(), "error: the global is not read in the library's place")
        local row = world.Row("Quest Database Refused:")
        Check(row and row:find("pass your addon's name", 1, true) ~= nil,
            "error: the export has the error (" .. tostring(row) .. ")")
        Equal(#world.client.errors, 0, "error: it did not reach the error handler")
    end

    ------------------------------------------------------------------------------------------
    -- A QuestieDB from before the function
    ------------------------------------------------------------------------------------------
    do
        local world = World("global")
        Check(Takes(world.Quests()), "global: the quest that takes the item is found")
        Equal(world.Vendors(), 3, "global: and who sells an item")
        world.Quests()
        world.Vendors()
        Equal(#world.required, 1, "global: the contract is asked about once, for both modules")
        Equal(world.required[1], 2, "global: the first with WoW Forever data")
        local row = world.Row("Quest Database:")
        Check(row and row:find("asked for contract 2 with the LibQuestieDB global", 1, true) ~= nil,
            "global: the export says how the library was asked for (" .. tostring(row) .. ")")
        Equal(#world.client.errors, 0, "global: no error reached the error handler")
    end

    ------------------------------------------------------------------------------------------
    -- No QuestieDB, and one that loads later
    ------------------------------------------------------------------------------------------
    do
        local world = World(nil)
        Check(not Takes(world.Quests()), "missing: no quest is named for the item")
        Equal(world.State().state, "missing", "missing: there is no quest database")
        local count, reason = world.Vendors()
        Equal(reason, "QuestieDB is not loaded", "missing: nothing says who sells an item, and why")
        Equal(count, nil, "missing: no number of vendors")

        -- QuestieDB loads after the addon: the next question finds it.
        world.AddLibrary("function")
        world.game:Set("GetLibQuestieDB", function(...)
            world.asked[#world.asked + 1] = { n = select("#", ...), ... }
            return world.game:Table("LibQuestieDB")
        end)
        world.env.CaerdonWardrobe:RefreshItems()
        Check(Takes(world.Quests()), "later: the quest is found once QuestieDB is there")
        Equal(world.Vendors(), 3, "later: and who sells an item")
        Equal(#world.asked, 1, "later: asked once")
        Equal(#world.client.errors, 0, "later: no error reached the error handler")
    end
end
