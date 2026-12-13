-- The test addon's contract vendor.common (CaerdonWardrobe_Tests/Contracts.lua): whether
-- AllTheThings' list of what vendors everywhere sell is read in a client as its data has it
-- (CaerdonQuestSourceATT.lua, IsCommonVendorItem).
--
-- AllTheThings here is hand-made, with the shapes of its source (5.5.3) and the places its
-- data has the contract's items in, read offline: the world's Common Vendor Items right
-- under Outdoor Zones with a filter between it and a supply, a header of the same number
-- under a holiday's vendors, and an item it lists elsewhere. Whether a real client's tree
-- has those shapes is what the contract is there to find out; this proves that the contract
-- waits for the data, asks every item, fails on one that reads otherwise and says which.
--
-- Real code: the addon's item side, the test addon's Core.lua, Runner.lua, Contracts.lua and
-- Plan.lua, Blizzard's base files from the mirror.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local TOON = { name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER", race = "Dwarf",
        faction = "Alliance", level = 33 }

    local WORLD = { 2320, 2880, 3371, 2678, 4340, 11291 }
    local HOLIDAY = { 17194, 17196, 21829 }
    local ELSEWHERE = { 2589 }

    -- shape: what is wrong with this AllTheThings' tree, if anything.
    --   "flat"       the world's header lies one group deeper than Outdoor Zones
    --   "no zones"   its constants do not name Outdoor Zones
    --   "one gone"   the world's list lacks Star Wood
    local function AllTheThings(shape)
        local tree = { ready = true }
        local constants = setmetatable({ COMMON_VENDOR_ITEMS = -22, OUTDOOR_ZONES = -732 }, { __index = function(_, name)
            error("no header constant " .. tostring(name))
        end })
        if shape == "no zones" then
            constants.OUTDOOR_ZONES = nil
        end
        local database = { key = "headerID" }
        local zones = { key = "headerID", headerID = -732, parent = database }
        local commonHeader = { key = "headerID", headerID = -22,
            parent = shape == "flat" and { key = "mapID", mapID = 1414, parent = zones } or zones }
        local supplies = { key = "filterID", filterID = 56, parent = commonHeader }
        local kalimdor = { key = "mapID", mapID = 1414, parent = zones }
        local holidays = { key = "headerID", headerID = -36, parent = database }
        local winterVeil = { key = "headerID", headerID = -574, e = 14, parent = holidays }
        local holidayVendors = { key = "headerID", headerID = -58, e = 14, parent = winterVeil }
        local holidayCommon = { key = "headerID", headerID = -22, e = 14, parent = holidayVendors }
        local items = {}
        for _, id in ipairs(WORLD) do
            if not (shape == "one gone" and id == 11291) then
                items[id] = { { key = "itemID", itemID = id, parent = supplies } }
            end
        end
        for _, id in ipairs(HOLIDAY) do
            items[id] = { { key = "itemID", itemID = id, e = 14, parent = holidayCommon } }
        end
        for _, id in ipairs(ELSEWHERE) do
            items[id] = { { key = "itemID", itemID = id, parent = kalimdor } }
        end
        local app = { HeaderConstants = constants }
        function app.GetRawField(field, id)
            return tree.ready and field == "itemID" and items[id] or nil
        end
        function app.GetRawFieldContainer(field)
            -- One quest, so that its data counts as built.
            return tree.ready and field == "questID" and { [1] = {} } or {}
        end
        function app.GetRelativeValue() return nil end
        function app.AddEventHandler() end
        return app, tree
    end

    -- app: AllTheThings, if it is installed. vendors: QuestieDB's count by item, if it is.
    local function World(flavor, app, vendors)
        local world = {}
        local game = H.StockGame(TOON, {})
        if flavor == "retail" then
            game:Set("GetBuildInfo", function() return "12.1.5", "70961", "Nov 1 2026", 120105 end)
            game:Set("WOW_PROJECT_ID", 1)
        end
        if vendors then
            game:Set("LibQuestieDB.RequireContract", function() return true end)
            game:Set("LibQuestieDB.Item.Get", function(itemID, field)
                local count = field == "vendors" and vendors[itemID]
                if not count then
                    return nil
                end
                local npcs = {}
                for index = 1, count do
                    npcs[index] = 1000 + index
                end
                return npcs
            end)
        end
        if app then
            game:Set("AllTheThings", app)
        end
        game:Set("C_Item.GetItemNameByID", function(itemID) return "Item " .. itemID end)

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

        function world.Start()
            (T.db.contracts[T.GetClient().build] or {})["vendor.common"] = nil
            T.RunTests({ match = "vendor.common", force = true })
        end
        function world.Result()
            return (T.db.contracts[T.GetClient().build] or {})["vendor.common"] or {}
        end
        function world.Run(label)
            world.Start()
            Check(client:TickUntil(function() return not T.IsBusy() end, 3000), label .. ": the job ends")
            return world.Result()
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

    local function Row(result, itemID)
        for _, row in ipairs((result.detail or {}).items or {}) do
            if row.id == itemID then
                return row
            end
        end
        return {}
    end

    -- AllTheThings alone, in both flavors: every item reads as its data has it.
    for _, flavor in ipairs({ "forever", "retail" }) do
        local label = "alone, " .. flavor
        local world = World(flavor, (AllTheThings()))
        local result = world.Run(label)
        Equal(result.status, "pass", label .. ": it holds (" .. tostring(result.message) .. ")")
        Equal(result.message, "10 of 10 items as AllTheThings' data has them", label .. ": and says how many")
        Equal(#((result.detail or {}).items or {}), 10, label .. ": every item is kept")
        local thread, spices, cloth = Row(result, 2320), Row(result, 17194), Row(result, 2589)
        Check(thread.kind == "world" and thread.listed == true and thread.isCommon == true and thread.source == "AllTheThings"
            and thread.vendorCount == nil and thread.name == "Item 2320", label .. ": a supply is listed and common by the list")
        Check(spices.kind == "holiday" and spices.listed == false and spices.isCommon == false and spices.source == "AllTheThings",
            label .. ": what a holiday's vendors have in common is not")
        Check(cloth.kind == "elsewhere" and cloth.listed == false and cloth.isCommon == false, label .. ": nor an item it has elsewhere")
        Equal(((result.detail or {}).sources or {}).AllTheThings, "ready", label .. ": the source's state is kept")
        world.NoErrors(label)
    end

    -- Beside QuestieDB: its count is kept with each item, and answers for what the list
    -- does not have.
    do
        local label = "both"
        local world = World("forever", (AllTheThings()), { [2320] = 123, [17194] = 5, [2589] = 0, [21829] = 45 })
        local result = world.Run(label)
        Equal(result.status, "pass", label .. ": it holds (" .. tostring(result.message) .. ")")
        local thread, spices, perfume = Row(result, 2320), Row(result, 17194), Row(result, 21829)
        Check(thread.listed == true and thread.vendorCount == 123 and thread.source == "AllTheThings",
            label .. ": a listed supply has QuestieDB's count beside the list's word")
        Check(spices.listed == false and spices.vendorCount == 5 and spices.isCommon == false and spices.source == "QuestieDB",
            label .. ": the holiday's spices are QuestieDB's to count, and few")
        Check(perfume.listed == false and perfume.vendorCount == 45 and perfume.isCommon == true and perfume.source == "QuestieDB",
            label .. ": the perfume bottle is common by the count alone")
        world.NoErrors(label)
    end

    -- Its data comes some seconds after the login: waited for.
    do
        local label = "late"
        local app, tree = AllTheThings()
        tree.ready = false
        local world = World("forever", app)
        world.Start()
        world.client:Tick(5)
        Check(world.T.IsBusy(), label .. ": it waits while AllTheThings has no data")
        tree.ready = true
        Check(world.client:TickUntil(function() return not world.T.IsBusy() end, 3000), label .. ": the job ends")
        Equal(world.Result().status, "pass", label .. ": and holds once the data is there")
        world.NoErrors(label)
    end
    -- It never comes: nothing to ask, and nothing final is stored.
    do
        local label = "never ready"
        local app, tree = AllTheThings()
        tree.ready = false
        local world = World("forever", app)
        local result = world.Run(label)
        Equal(result.status, "skip", label .. ": skipped")
        Check(tostring(result.message):find("AllTheThings has no data yet", 1, true) ~= nil,
            label .. ": with the reason (" .. tostring(result.message) .. ")")
        world.NoErrors(label)
    end

    -- No AllTheThings, with and without QuestieDB.
    for _, vendors in ipairs({ false, { [2320] = 123 } }) do
        local label = vendors and "QuestieDB alone" or "neither"
        local world = World("forever", nil, vendors or nil)
        local result = world.Run(label)
        Equal(result.status, "skip", label .. ": skipped")
        Check(tostring(result.message):find("AllTheThings is not loaded", 1, true) ~= nil,
            label .. ": with the reason (" .. tostring(result.message) .. ")")
        world.NoErrors(label)
    end

    -- A tree of another shape: the contract fails and names the items.
    do
        local label = "header elsewhere"
        local world = World("forever", (AllTheThings("flat")))
        local result = world.Run(label)
        Equal(result.status, "fail", label .. ": it fails")
        Equal(#(result.failures or {}), 6, label .. ": for each of the supplies")
        Equal(result.message, "item 2320 (world): listed false, expected true", label .. ": and says which and how")
        Equal(Row(result, 17194).listed, false, label .. ": the others are kept as they read")
        world.NoErrors(label)
    end
    do
        local label = "one supply gone"
        local world = World("retail", (AllTheThings("one gone")))
        local result = world.Run(label)
        Equal(result.status, "fail", label .. ": it fails")
        Equal(#(result.failures or {}), 1, label .. ": for that one")
        Equal(result.message, "item 11291 (world): listed false, expected true", label .. ": which it names")
        world.NoErrors(label)
    end
    -- One that does not name Outdoor Zones is one the addon cannot read: nothing to ask.
    do
        local label = "no Outdoor Zones"
        local world = World("forever", (AllTheThings("no zones")))
        local result = world.Run(label)
        Equal(result.status, "skip", label .. ": skipped")
        Check(tostring(result.message):find("not one the addon can read", 1, true) ~= nil,
            label .. ": with the reason (" .. tostring(result.message) .. ")")
        world.NoErrors(label)
    end
end
