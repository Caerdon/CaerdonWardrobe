-- The draw path: what happens between a window asking for a button and the icon on it.
--
-- Four things, each with the real code:
--   1. An item and its data find their methods through a metatable, live.
--   2. The queue: the first pass comes a frame after the request, a pass ends when its time is
--      up, a button has one pending request, a request that is no longer the button's is
--      dropped without clearing anything.
--   3. A draw asks the window for its display rules once, and the search dimming of a frame's
--      draws is one timer.
--   4. The drawing itself, written down: every widget call SetItemButtonStatus and
--      SetItemButtonBindType make, for every status across a set of options, settings and
--      transmog infos. Some of it is checked here. All of it can be written to a file:
--
--          CAERDON_DRAW_TRANSCRIPT=<file> luajit tools/harness/run.lua scenarios draw-path
--
--      Two such files, one made in a checkout of the code from before a change to the
--      drawing, say whether the change draws anything differently.
--
-- The game is hand-made. It proves what the code does with a button, and nothing about how a
-- client lays one out.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local TOON = { name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER", race = "Dwarf",
        faction = "Alliance", level = 29 }

    local function Items()
        return {
            [930001] = { name = "Linen Scrap", quality = 1, level = 5, minLevel = 0, type = "Miscellaneous", subType = "Junk",
                stack = 20, price = 5, classID = 15, subClassID = 0 },
            [930002] = { name = "Field Tunic", quality = 2, level = 20, minLevel = 20, type = "Armor", subType = "Leather",
                stack = 1, equipLoc = "INVTYPE_CHEST", price = 500, classID = 4, subClassID = 2, bindType = 2,
                tooltip = { { text = "Binds when equipped", type = 20, bonding = 7 } },
                appearance = { appearanceID = 6201, sourceID = 8201 } },
        }
    end

    -- Bag 0: slots 1 and 2 hold two copies of one item, the rest alternate.
    local BAG = {}
    for slot = 1, 40 do
        BAG[slot] = (slot <= 2 or slot % 2 == 1) and 930001 or 930002
    end

    local function Start()
        local items = Items()
        local game = H.StockGame(TOON, items)
        local world = { game = game, spent = 0 }

        local function Place(location)
            if type(location) == "table" and location.IsBagAndSlot and location:IsBagAndSlot() then
                local bag, slot = location:GetBagAndSlot()
                return bag == 0 and BAG[slot] or nil
            end
        end
        game:Set("C_Item.DoesItemExist", function(location) return Place(location) ~= nil end)
        game:Set("C_Item.GetItemLink", function(location) return Place(location) and game.Link(Place(location)) end)
        game:Set("C_Item.GetItemID", function(location) return Place(location) end)
        game:Set("C_Item.IsBound", function() return false end)
        game:Set("C_Container.GetContainerNumSlots", function(bag) return bag == 0 and 40 or 0 end)
        game:Set("C_Container.GetContainerItemID", function(bag, slot) return bag == 0 and BAG[slot] or nil end)
        game:Set("BAG_ITEM_QUALITY_COLORS", { [7] = { r = 0, g = 0.8, b = 1 } })

        local client = H.Client.New({ flavor = "forever", provider = game })
        game.client = client
        H.LoadBlizzardBase(client)
        local namespace = H.LoadAddon(client, "CaerdonWardrobe", H.addonDir)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/Config.lua", namespace)
        world.defaults = namespace:GetDefaultConfig()
        rawset(client.env, "CaerdonWardrobeConfig", H.DeepCopy(world.defaults))

        -- A window of the scenario's own. hide: icons its display rules switch off.
        local TestMixin = {}
        function TestMixin:GetName() return "Test" end
        -- An event for every unit and one for the toon alone.
        function TestMixin:Init() return { "BAG_UPDATE_DELAYED", { "UNIT_SPELLCAST_SUCCEEDED", "player" } } end
        function TestMixin:BAG_UPDATE_DELAYED() world.bagUpdates = (world.bagUpdates or 0) + 1 end
        function TestMixin:UNIT_SPELLCAST_SUCCEEDED(unit, _, spellID) world.cast = tostring(unit) .. " " .. tostring(spellID) end
        function TestMixin:Refresh() end
        function TestMixin:GetTooltipData() return nil end
        function TestMixin:GetDisplayInfo()
            world.displayInfos = (world.displayInfos or 0) + 1
            local info = { bindingStatus = { shouldShow = true } }
            for _, key in ipairs(world.hide or {}) do
                info[key] = { shouldShow = false }
            end
            return info
        end
        client.env.CaerdonWardrobe:RegisterFeature(TestMixin)
        world.registered = {}
        local frame = client.env.CaerdonWardrobe
        local registerEvent, registerUnitEvent = frame.RegisterEvent, frame.RegisterUnitEvent
        function frame:RegisterEvent(event)
            world.registered[event] = "every unit"
            return registerEvent(self, event)
        end
        function frame:RegisterUnitEvent(event, unit)
            world.registered[event] = unit
            return registerUnitEvent(self, event, unit)
        end

        client:Fire("ADDON_LOADED", "CaerdonWardrobe")
        client:Fire("VARIABLES_LOADED")
        client:Fire("PLAYER_LOGIN")
        client:Fire("PLAYER_ENTERING_WORLD", true, false)
        client:Tick(40)
        world.client, world.env = client, client.env
        world.core = client.env.CaerdonWardrobe
        world.feature = world.core:GetFeature("Test")

        -- The stopwatch the queue reads: the frame's time plus what the scenario's draws say
        -- they cost. The harness' own does not move within a frame.
        rawset(client.env, "GetTimePreciseSec", function() return client.clock + world.spent / 1000 end)
        return world
    end

    local function NoErrors(world, label)
        Equal(#world.client.errors, 0, label .. ": no error reached the error handler")
        for _, message in ipairs(world.client.errors) do
            Check(false, label .. ": " .. message)
        end
    end

    --------------------------------------------------------------------------------------
    -- 1. Items and item data
    --------------------------------------------------------------------------------------

    do
        local world = Start()
        local env = world.env
        NoErrors(world, "start")

        local item = env.CaerdonItem:CreateFromItemID(930002)
        local ownFunctions = 0
        for _, value in pairs(item) do
            if type(value) == "function" then
                ownFunctions = ownFunctions + 1
            end
        end
        Equal(ownFunctions, 0, "items: an item's own table holds no method")
        Check(type(item.GetCaerdonStatus) == "function", "items: the addon's methods are reached")
        Check(item.GetItemID == env.ItemMixin.GetItemID, "items: and Blizzard's, through the addon's")
        Equal(item:GetItemID(), 930002, "items: which work on the item's own data")
        Check(item.Clear == env.CaerdonItemMixin.Clear and item.Clear ~= env.ItemMixin.Clear,
            "items: a method both have is the addon's")

        -- The counters wrap a method on the mixin after items exist, and the signal modules add
        -- theirs in later files: both have to reach an item that is already made.
        local original = env.CaerdonItemMixin.GetForDebugUse
        env.CaerdonItemMixin.GetForDebugUse = function() return "wrapped" end
        Equal(item:GetForDebugUse(), "wrapped", "items: a method replaced on the mixin later is the one an older item calls")
        env.CaerdonItemMixin.GetForDebugUse = original
        Check(type(item.GetQuestItemInfo) == "function", "items: a signal module's entry point, defined in a later file, is there")

        -- A method set on one item is that item's alone.
        function item:GetForDebugUse() return "mine" end
        Equal(item:GetForDebugUse(), "mine", "items: an item can still be given a method of its own")
        Check(env.CaerdonItem:CreateFromItemID(930002).GetForDebugUse == original, "items: which no other item gets")

        local loaded = false
        item:ContinueOnItemLoad(function() loaded = true end)
        world.client:TickUntil(function() return loaded end, 10)
        Check(loaded, "items: the item loads")
        local data = item:GetItemData()
        Check(type(data) == "table", "data: the tunic has item data")
        local own = {}
        for key in pairs(data or {}) do
            own[#own + 1] = tostring(key)
        end
        table.sort(own)
        -- LoadSources keeps what it found on the data object; no method is among it.
        local dataFunctions = 0
        for _, value in pairs(data or {}) do
            if type(value) == "function" then
                dataFunctions = dataFunctions + 1
            end
        end
        Equal(dataFunctions, 0, "data: its own table holds no method (" .. table.concat(own, ", ") .. ")")
        Check(data and data.item == item, "data: it knows its item")
        Check(data and data.GetTransmogInfo == env.CaerdonEquipmentMixin.GetTransmogInfo, "data: its type's methods are reached")
        Check(data and data.Init == env.CaerdonWardrobeItemDataMixin.Init, "data: and the shared ones, through the type's")
        Check(data and data.ContinueOnItemDataLoad == env.CaerdonEquipmentMixin.ContinueOnItemDataLoad,
            "data: a method both have is the type's")
        local junk = env.CaerdonItem:CreateFromItemID(930001)
        Check(junk:GetItemData() == nil or junk:GetItemData().GetTransmogInfo == nil,
            "data: another type's data does not get the equipment's methods")
        NoErrors(world, "items")

        -- A window's events: a plain name is for every unit, { name, unit } for that unit.
        Equal(world.registered.BAG_UPDATE_DELAYED, "every unit", "events: a plain event is registered plainly")
        Equal(world.registered.UNIT_SPELLCAST_SUCCEEDED, "player", "events: a unit event for the unit it names")
        world.client:Fire("BAG_UPDATE_DELAYED")
        world.client:Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 1804)
        Equal(world.bagUpdates, 1, "events: the window is handed the plain one")
        Equal(world.cast, "player 1804", "events: and the unit event, with its arguments")
        NoErrors(world, "events")
    end

    --------------------------------------------------------------------------------------
    -- 2. The queue
    --------------------------------------------------------------------------------------

    -- A world whose drawing is a list: { button, item } per draw, { button } per clear.
    local function QueueWorld()
        local world = Start()
        local core = world.core
        world.drawn = {}
        function core:SetItemButtonStatus(button, item, feature, locationInfo, options, status)
            if status ~= "waiting" then
                world.drawn[#world.drawn + 1] = { button = button, item = item, status = status }
            end
        end
        function core:SetItemButtonMogStatusFilter() end
        function core:SetItemButtonBindType() end
        return world
    end

    -- An item in a bag slot whose status costs `cost` ms of the scenario's stopwatch.
    local function SlotItem(world, slot, cost)
        local item = world.env.CaerdonItem:CreateFromBagAndSlot(0, slot)
        item.slot, item.loaded = slot, true
        function item:GetCaerdonItemType() return "Miscellaneous" end
        function item:IsItemDataCached() return self.loaded end
        function item:GetCaerdonStatus()
            world.spent = world.spent + (cost or 0)
            return true, "own", nil, {}, nil
        end
        return item
    end

    local function Ask(world, button, item)
        world.core:UpdateButton(button, item, world.feature, { bag = 0, slot = item.slot }, {})
    end

    local function Draws(world, button)
        local count, last = 0, nil
        for _, entry in ipairs(world.drawn) do
            if entry.button == button then
                last = entry
                if entry.item then
                    count = count + 1
                end
            end
        end
        return count, last
    end

    -- Draws in all; a button's clearing is in the list too and is not one.
    local function DrawCount(world)
        local count = 0
        for _, entry in ipairs(world.drawn) do
            if entry.item then
                count = count + 1
            end
        end
        return count
    end

    local function NewButton(world)
        return world.client:NewFrame("Button")
    end

    -- A verdict that is not ready is asked for again: after a second where nothing says
    -- sooner, and in a moment where the data it was put off for has come.
    do
        local world = QueueWorld()
        local core, client = world.core, world.client
        -- An item whose status is not ready until `world.ready` is set.
        local function WaitingItem(slot)
            local item = SlotItem(world, slot)
            item.tries = 0
            function item:GetCaerdonStatus()
                self.tries = self.tries + 1
                if not (world.ready or self.ready) then
                    -- Third: what it waits for (a tooltip's instance, or a key).
                    return false, self.why or "its tooltip", self.instance or self.waitsFor
                end
                return true, "own", nil, {}, nil
            end
            return item
        end
        local function Drawn(button)
            local count = Draws(world, button)
            return count
        end
        local function Frames(button, limit)
            for frame = 1, limit do
                client:Tick(1)
                if Drawn(button) > 0 then
                    return frame
                end
            end
            return nil
        end

        -- Nothing says sooner: the timer's second.
        local slow = NewButton(world)
        Ask(world, slow, WaitingItem(11))
        client:Tick(3)
        Equal(Drawn(slow), 0, "not ready: nothing is drawn while the verdict is not ready")
        world.ready = true
        local frames = Frames(slow, 40)
        Check(frames ~= nil and frames >= 15, "not ready: with nothing to say sooner it is asked again after about a second (" ..
            tostring(frames) .. " frames of a twentieth)")

        -- The data it waits for comes: asked again in a moment.
        world.ready = false
        local fast = NewButton(world)
        Ask(world, fast, WaitingItem(12))
        client:Tick(3)
        Equal(Drawn(fast), 0, "data awaited: nothing is drawn while the verdict is not ready")
        core:RetryWhenLoaded(4242)
        world.ready = true
        client:Fire("ITEM_DATA_LOAD_RESULT", 4242, true)
        frames = Frames(fast, 40)
        Check(frames ~= nil and frames <= 3, "data awaited: when the data comes the button is drawn in a moment (" .. tostring(frames) .. " frames)")
        local lines = {}
        for _, line in ipairs(world.env.CaerdonCounters:GetReportLines()) do
            lines[#lines + 1] = tostring(line.text)
        end
        Check(table.concat(lines, " / "):find("Draws that waited for a verdict to be ready: 2, waiting ", 1, true) ~= nil and
            table.concat(lines, " / "):find("for its tooltip: 2, ", 1, true) ~= nil,
            "data awaited: the counters say how many draws waited, for what, and how long")

        -- Another item's data is not the one waited for, and nothing is listened to once
        -- nothing is waited for.
        world.ready = false
        local other = NewButton(world)
        local waiting = WaitingItem(13)
        Ask(world, other, waiting)
        client:Tick(3)
        local tries = waiting.tries
        client:Fire("ITEM_DATA_LOAD_RESULT", 99, true)
        client:Tick(3)
        Equal(waiting.tries, tries, "data awaited: an item nobody waits for asks nothing again")
        -- Nor does it while another item is waited for.
        core:RetryWhenLoaded(7000)
        client:Fire("ITEM_DATA_LOAD_RESULT", 99, true)
        client:Tick(3)
        Equal(waiting.tries, tries, "data awaited: nor while another item is the one waited for")
        client:Fire("ITEM_DATA_LOAD_RESULT", 7000, true)
        client:Tick(3)
        Equal(waiting.tries, tries + 1, "data awaited: the one waited for does")
        tries = waiting.tries

        -- A tooltip the client is still looking something up for: the client says when that
        -- is through, by the tooltip's instance, and the button is asked again in a moment.
        do
            world.ready = false
            local tipButton = NewButton(world)
            local tipItem = WaitingItem(14)
            tipItem.instance = 9001
            Ask(world, tipButton, tipItem)
            client:Tick(3)
            Check(core.awaitedTooltips ~= nil and core.awaitedTooltips[9001] == true, "tooltip awaited: the queue waits for the tooltip's instance")
            local asked = tipItem.tries
            client:Fire("TOOLTIP_DATA_UPDATE", 77)
            client:Tick(3)
            Equal(tipItem.tries, asked, "tooltip awaited: another tooltip's lookup asks nothing again")
            client:Fire("TOOLTIP_DATA_UPDATE", 9001)
            client:Tick(3)
            Equal(tipItem.tries, asked + 1, "tooltip awaited: its own does, in a moment")
            Check(core.awaitedTooltips ~= nil and core.awaitedTooltips[9001] == true, "tooltip awaited: still not there, it is waited for again")
            client:Fire("TOOLTIP_DATA_UPDATE")
            client:Tick(3)
            Equal(tipItem.tries, asked + 2, "tooltip awaited: an update that names no tooltip is taken for any")
            tipItem.ready = true
            client:Fire("TOOLTIP_DATA_UPDATE", 9001)
            local frames = Frames(tipButton, 40)
            Check(frames ~= nil and frames <= 3, "tooltip awaited: when it has come the button is drawn in a moment (" .. tostring(frames) .. " frames)")
            Equal(core.awaitedTooltips, nil, "tooltip awaited: and nothing is waited for or listened to after")
            local updates = world.env.CaerdonCounters:GetReport().tooltipUpdates
            Check(updates.waitedFor == 2 and updates.unnamed == 1 and updates.other == 1,
                "tooltip awaited: the counters say which updates were for a tooltip waited for (" .. tostring(updates.waitedFor) .. ", " ..
                tostring(updates.unnamed) .. ", " .. tostring(updates.other) .. ")")
            -- A tooltip with no instance to go by waits for the timer as before.
            local plain = NewButton(world)
            local plainItem = WaitingItem(15)
            Ask(world, plain, plainItem)
            client:Tick(3)
            Equal(core.awaitedTooltips, nil, "tooltip awaited: one with no instance is not waited for by the event")
            plainItem.ready = true
            local slowFrames = Frames(plain, 40)
            Check(slowFrames ~= nil and slowFrames >= 10, "tooltip awaited: it is asked again by the timer (" .. tostring(slowFrames) .. " frames)")
            tries = waiting.tries
        end

        -- What comes is matched to what waits for it: of two buttons that wait for two
        -- things, the arrival of one asks its button again and leaves the other waiting.
        do
            local first, second = WaitingItem(16), WaitingItem(17)
            first.why, first.waitsFor = "the Catalyst's answer", "item:801"
            second.why, second.waitsFor = "the Catalyst's answer", "item:802"
            Ask(world, NewButton(world), first)
            Ask(world, NewButton(world), second)
            client:Tick(3)
            local firstTries, secondTries, otherTries = first.tries, second.tries, waiting.tries
            core:RetryWhenLoaded(801, "item:801")
            core:RetryWhenLoaded(802, "item:802")
            client:Fire("ITEM_DATA_LOAD_RESULT", 801, true)
            client:Tick(3)
            Equal(first.tries, firstTries + 1, "matched: the item that came asks the button again that waits for it")
            Equal(second.tries, secondTries, "matched: and not the button that waits for another item")
            Equal(waiting.tries, otherTries, "matched: nor one that waits for something else altogether")
            core:RetryWaitingFor("item:802")
            client:Tick(3)
            Equal(second.tries, secondTries + 1, "matched: whoever has what a button waits for names it, and that button is asked")
            Equal(first.tries, firstTries + 1, "matched: the first is left alone by it")
            -- Two tooltips: the client names one.
            local tipA, tipB = WaitingItem(18), WaitingItem(19)
            tipA.instance, tipB.instance = 9101, 9102
            Ask(world, NewButton(world), tipA)
            Ask(world, NewButton(world), tipB)
            client:Tick(3)
            local triesA, triesB = tipA.tries, tipB.tries
            firstTries = first.tries
            client:Fire("TOOLTIP_DATA_UPDATE", 9102)
            client:Tick(3)
            Equal(tipB.tries, triesB + 1, "matched: the tooltip the client names asks its button again")
            Equal(tipA.tries, triesA, "matched: and not the button of another tooltip")
            Equal(first.tries, firstTries, "matched: nor one that waits for an item")
            -- The timer still asks all of them, what they wait for or not.
            first.ready, second.ready, tipA.ready, tipB.ready = true, true, true, true
            client:Tick(40)
            Check(first.tries > firstTries and tipA.tries > triesA, "matched: the timer asks every button that still waits, as before")
            tries = waiting.tries
        end

        -- A verdict that waits for several items in turn is tried once for each, and those
        -- tries do not use up the limit of a tooltip that never loads.
        for round = 1, 15 do
            core:RetryWhenLoaded(5000 + round)
            client:Fire("ITEM_DATA_LOAD_RESULT", 5000 + round, true)
            client:Tick(3)
        end
        Check(waiting.tries >= tries + 15, "data awaited: asked again each time something it waits for comes (" ..
            tostring(waiting.tries - tries) .. " times)")
        world.ready = true
        core:RetryWhenLoaded(6000)
        client:Fire("ITEM_DATA_LOAD_RESULT", 6000, false)
        frames = Frames(other, 40)
        Check(frames ~= nil and frames <= 3, "data awaited: and it is still drawn when the last of it has come, refused or not (" ..
            tostring(frames) .. " frames)")
        NoErrors(world, "not ready")
    end

    do
        local world = QueueWorld()
        local core, client = world.core, world.client
        Check(core:IsQueueIdle(), "queue: idle before anything is asked")
        Check(core:GetScript("OnUpdate") == nil, "queue: and not looked at every frame")

        -- The first pass waits for a later frame than the request.
        local button = NewButton(world)
        Ask(world, button, SlotItem(world, 3))
        Check(not core:IsQueueIdle(), "start: a request makes the queue busy")
        Check(core:GetScript("OnUpdate") ~= nil, "start: and wakes it")
        core:GetScript("OnUpdate")(core, 0)
        Equal(DrawCount(world), 0, "start: nothing is drawn in the frame of the request")
        client:Tick(1)
        Equal((Draws(world, button)), 1, "start: it is drawn in the next frame")
        Check(core:IsQueueIdle(), "start: after which the queue is idle")
        Check(core:GetScript("OnUpdate") == nil, "start: and asleep, with no empty pass after the last draw")
        Equal(core:GetButtonRefreshGeneration(button), core:GetRefreshGeneration(), "start: the button carries the refresh generation")

        -- A pass ends when its time is up: the draw that uses the last of 8 ms is the last.
        local function PerFrame(count, cost)
            world.drawn = {}
            local buttons = {}
            for index = 1, count do
                buttons[index] = NewButton(world)
                Ask(world, buttons[index], SlotItem(world, index, cost))
            end
            local frames = {}
            for _ = 1, 40 do
                local before = DrawCount(world)
                client:Tick(1)
                if DrawCount(world) > before then
                    frames[#frames + 1] = DrawCount(world) - before
                end
                if core:IsQueueIdle() then
                    break
                end
            end
            for index = 1, count do
                Equal((Draws(world, buttons[index])), 1, ("budget: button %d of %d was drawn once"):format(index, count))
            end
            return table.concat(frames, ",")
        end
        Equal(PerFrame(20, 1.5), "6,6,6,2", "budget: draws of a millisecond and a half go six to a frame")
        Equal(PerFrame(20, 0), "20", "budget: draws that cost nothing all go in one frame")
        Equal(PerFrame(3, 30), "1,1,1", "budget: a draw longer than the budget still happens, one a frame")
        Equal(PerFrame(30, 0.75), "11,11,8", "budget: three quarters of a millisecond, eleven")
        NoErrors(world, "budget")
    end

    do
        local world = QueueWorld()
        local core, client = world.core, world.client

        -- A button asked for twice before it is drawn is drawn once, with the later answer.
        local button = NewButton(world)
        local first, second = SlotItem(world, 3), SlotItem(world, 3)
        Ask(world, button, first)
        local request = core.waitingToProcess[button]
        Ask(world, button, second)
        Check(core.waitingToProcess[button] == request, "one: the second request takes the place of the first")
        client:Tick(2)
        local count, last = Draws(world, button)
        Equal(count, 1, "one: one draw for two requests")
        Check(last and last.item == second, "one: of the item asked for last")

        -- Two buttons for one slot are two requests.
        world.drawn = {}
        local left, right = NewButton(world), NewButton(world)
        Ask(world, left, SlotItem(world, 5))
        Ask(world, right, SlotItem(world, 5))
        client:Tick(2)
        Equal((Draws(world, left)), 1, "one: of two buttons showing one slot the first is drawn")
        Equal((Draws(world, right)), 1, "one: and the second")

        -- A request that is no longer the button's. Three buttons, a frame's budget of one
        -- draw; a button still waiting in the batch is then asked for the other copy of its
        -- item (the same item ID, so nothing clears it on the way in). The old request must
        -- not be drawn, and must not take the new one with it.
        world.drawn = {}
        local buttons = { NewButton(world), NewButton(world), NewButton(world) }
        for index, each in ipairs(buttons) do
            Ask(world, each, SlotItem(world, 1, 30))
            buttons[each] = index
        end
        client:Tick(1)
        Equal(DrawCount(world), 1, "stale: the first frame drew one of three")
        local waiting
        for _, each in ipairs(buttons) do
            if Draws(world, each) == 0 then
                waiting = each
                break
            end
        end
        local other = SlotItem(world, 2, 30)
        Ask(world, waiting, other)
        client:Tick(6)
        local waitingDraws, waitingLast = Draws(world, waiting)
        Equal(waitingDraws, 1, "stale: the button asked again is drawn once")
        Check(waitingLast and waitingLast.item == other, "stale: with what it was asked for last")
        Check(waitingLast and waitingLast.item ~= nil, "stale: and is not cleared after it")
        Check(core:IsQueueIdle(), "stale: the queue is idle afterwards")

        -- A button given up (its window cleared it and took its key away) is not drawn.
        world.drawn = {}
        local gone = NewButton(world)
        Ask(world, gone, SlotItem(world, 7))
        core:ClearButton(gone)
        core:ClearButtonState(gone)
        client:Tick(2)
        Equal((Draws(world, gone)), 0, "gone: a button that was cleared before its draw is not drawn")
        Check(core:IsQueueIdle(), "gone: and nothing is left waiting for it")

        -- A window whose pending work is cancelled.
        world.drawn = {}
        local cancelled = NewButton(world)
        Ask(world, cancelled, SlotItem(world, 9))
        core:CancelPending(world.feature)
        client:Tick(2)
        Equal(DrawCount(world), 0, "cancel: a cancelled request is not drawn")
        NoErrors(world, "one")
    end

    do
        local world = QueueWorld()
        local core, client = world.core, world.client

        -- An item whose data has to be loaded first: drawn when the answer comes, and a newer
        -- request for its button is not replaced by the older one coming back.
        local answers = {}
        local function Unloaded(slot)
            local item = SlotItem(world, slot)
            item.loaded = false
            function item:IsDataEvictable() return false end
            function item:ContinueWithCancelOnRecordLoad(callback)
                answers[#answers + 1] = function()
                    self.loaded = true
                    callback(self:GetItemID(), true)
                end
                return function() end
            end
            return item
        end

        local button = NewButton(world)
        local slow = Unloaded(3)
        Ask(world, button, slow)
        client:Tick(3)
        Equal(DrawCount(world), 0, "load: an item that is not loaded is not drawn")
        Equal(#answers, 1, "load: the client was asked for it once")
        Check(not core:IsQueueIdle(), "load: the queue is not idle while it waits")
        Check(core:GetScript("OnUpdate") == nil, "load: but it does not run a pass every frame meanwhile")
        answers[1]()
        client:Tick(2)
        local count, last = Draws(world, button)
        Equal(count, 1, "load: it is drawn once the answer is there")
        Check(last and last.item == slow, "load: as the item that was asked for")
        Check(core:IsQueueIdle(), "load: then the queue is idle")

        world.drawn, answers = {}, {}
        local older, newer = Unloaded(4), SlotItem(world, 4)
        Ask(world, button, older)
        client:Tick(3)
        Ask(world, button, newer)
        answers[1]()
        client:Tick(3)
        count, last = Draws(world, button)
        Check(last and last.item == newer, "load: a newer request stands when the older one's item arrives")
        NoErrors(world, "load")
    end

    do
        local world = QueueWorld()
        local core, client, feature = world.core, world.client, world.feature

        -- A draw owed to a button that is not on screen (AskWhenOnScreen): the window is told
        -- once when the button comes on screen. A bag with two buttons; the bag is what opens
        -- and closes.
        local came = {}
        function feature:OnButtonOnScreen(context) came[#came + 1] = context end
        local bag = client:NewFrame("Frame")
        local button, other = client:NewFrame("Button", nil, bag), client:NewFrame("Button", nil, bag)
        Check(core:AskWhenOnScreen(button, feature, "never asked") == false,
            "owed: a button never asked for has no overlay to tell of its coming, so nothing is noted")
        Ask(world, button, SlotItem(world, 3))
        Ask(world, other, SlotItem(world, 4))
        client:Tick(2)
        local overlay = core:GetCaerdonButton(button)
        Check(core:AskWhenOnScreen(button, feature, "on screen") == false, "owed: nothing is noted for a button on screen")
        Check(overlay:GetScript("OnShow") == nil, "owed: and its overlay gets no script")

        client:SetFrameShown(bag, false)
        Check(not overlay:IsVisible(), "owed: with the bag closed the overlay is not on screen")
        Check(core:AskWhenOnScreen(button, feature, "first") == true, "owed: a button of a closed bag is noted")
        Check(core:AskWhenOnScreen(button, feature, "second") == true, "owed: and again at the next refresh")
        Check(core:IsQueueIdle(), "owed: nothing is queued for it")
        world.drawn = {}
        client:Tick(3)
        Equal(DrawCount(world), 0, "owed: and nothing is drawn while the bag is closed")
        Equal(#came, 0, "owed: the window is not told yet")
        client:SetFrameShown(bag, true)
        Equal(#came, 1, "owed: the window is told once when the bag opens")
        Equal(came[1], "second", "owed: with what it handed over last")
        Check(overlay:GetScript("OnShow") == nil, "owed: the script is gone once it has run")
        Check(core:GetCaerdonButton(other):GetScript("OnShow") == nil, "owed: a button nothing was owed to never had one")
        client:SetFrameShown(bag, false)
        client:SetFrameShown(bag, true)
        Equal(#came, 1, "owed: opening the bag again tells nobody")

        -- Asked for in between: the debt is settled, by a request or by a clear.
        client:SetFrameShown(bag, false)
        core:AskWhenOnScreen(button, feature, "third")
        Ask(world, button, SlotItem(world, 3))
        Check(overlay:GetScript("OnShow") == nil, "settled: a request for the button takes the script off")
        client:SetFrameShown(bag, true)
        Equal(#came, 1, "settled: and the window is not told when the bag opens")
        client:Tick(2)
        client:SetFrameShown(bag, false)
        core:AskWhenOnScreen(button, feature, "fourth")
        core:ClearButton(button)
        client:SetFrameShown(bag, true)
        Equal(#came, 1, "settled: nor after the button was cleared")

        -- A button hidden by itself in an open bag (a collapsed section).
        Ask(world, button, SlotItem(world, 3))
        client:Tick(2)
        client:SetFrameShown(button, false)
        Check(core:AskWhenOnScreen(button, feature, "fifth") == true, "section: a hidden button of an open bag is noted")
        Check(core:AskWhenOnScreen(other, feature, "other") == false, "section: its neighbour on screen is not")
        client:SetFrameShown(button, true)
        Equal(came[2], "fifth", "section: and the window is told when the button is shown")

        -- The window asks from there, and the button is drawn a frame later.
        function feature:OnButtonOnScreen(context) Ask(world, context.button, context.item) end
        client:SetFrameShown(bag, false)
        local fresh = SlotItem(world, 3)
        core:AskWhenOnScreen(button, feature, { button = button, item = fresh })
        world.drawn = {}
        client:SetFrameShown(bag, true)
        Equal(DrawCount(world), 0, "paid: nothing is drawn in the frame the bag opens in")
        client:Tick(1)
        local count, last = Draws(world, button)
        Equal(count, 1, "paid: the button is drawn in the next")
        Check(last and last.item == fresh, "paid: with the item the window asked for")
        Equal((Draws(world, other)), 0, "paid: a button nothing was owed to is not drawn")
        Check(overlay:GetScript("OnShow") == nil, "paid: and no script is left")
        NoErrors(world, "owed")

        -- An error in the window's hook is reported and the debt is gone with it.
        function feature:OnButtonOnScreen() error("the window's hook raised an error") end
        client:SetFrameShown(bag, false)
        core:AskWhenOnScreen(button, feature, "sixth")
        client:SetFrameShown(bag, true)
        Equal(#client.errors, 1, "error: an error in the window's hook reaches the error handler")
        Check(overlay:GetScript("OnShow") == nil, "error: and is not raised again at the next opening")
    end

    --------------------------------------------------------------------------------------
    -- 3 and 4. The real drawing, written down
    --------------------------------------------------------------------------------------

    -- Widgets that remember what the drawing reads back, and a list of every call that
    -- changes one. A frame is named by its type and the order it was first seen in.
    local function Recording(world)
        local client = world.client
        local base = client.frameMeta
        local values = setmetatable({}, { __mode = "k" })
        local labels, seen = setmetatable({}, { __mode = "k" }), {}
        local log = {}
        world.log = log

        local function Value(frame)
            local value = values[frame]
            if not value then
                value = {}
                values[frame] = value
            end
            return value
        end
        local function Label(frame)
            local label = labels[frame]
            if not label then
                local kind = frame:GetObjectType()
                seen[kind] = (seen[kind] or 0) + 1
                label = kind .. seen[kind]
                labels[frame] = label
            end
            return label
        end
        world.Label = Label
        local function Text(value)
            local kind = type(value)
            if kind == "table" then
                return type(rawget(value, 0)) == "userdata" and Label(value) or "{...}"
            elseif kind == "number" then
                return ("%.5g"):format(value)
            elseif kind == "string" then
                return '"' .. value .. '"'
            elseif kind == "function" then
                return "<function>"
            end
            return tostring(value)
        end

        local stateful = {}
        function stateful:SetTexture(texture) Value(self).texture, Value(self).atlas = texture, nil end
        function stateful:GetTexture() return Value(self).texture end
        function stateful:SetAtlas(atlas) Value(self).atlas, Value(self).texture = atlas, nil end
        function stateful:GetAtlas() return Value(self).atlas end
        function stateful:SetAlpha(alpha) Value(self).alpha = alpha end
        function stateful:SetVertexColor(r, g, b) Value(self).colour = ("%.2f %.2f %.2f"):format(r, g, b) end
        function stateful:GetAlpha() return Value(self).alpha or 1 end
        function stateful:Play() Value(self).playing = true end
        function stateful:Stop() Value(self).playing = false end
        function stateful:Finish() Value(self).playing = false end
        function stateful:IsPlaying() return Value(self).playing == true end
        function stateful:GetFont() return "Fonts\\FRIZQT__.TTF", 10, "OUTLINE" end
        function stateful:GetStringWidth() return 6 * #(self:GetText() or "") end
        function stateful:GetStringHeight() return 10 end
        function stateful:SetPoint(...) Value(self).point = { ... } end
        function stateful:GetPoint()
            local point = Value(self).point
            if point then
                return point[1], point[2], point[3], point[4], point[5]
            end
        end
        function stateful:ClearAllPoints() Value(self).point = nil end
        -- Kept beside what the client's stand-in does with it, and read back through Value.
        function stateful:SetScale(scale)
            Value(self).scale = scale
            local inner = base.__index(self, "SetScale")
            if type(inner) == "function" then
                return inner(self, scale)
            end
        end
        function stateful:GetFrameStrata() return "MEDIUM" end
        function stateful:SetFrameLevel(level) Value(self).level = level end
        function stateful:GetFrameLevel() return Value(self).level or 3 end
        function stateful:SetFormattedText(pattern, ...) self:SetText(pattern:format(...)) end
        function stateful:SetTexCoord(left, right, top, bottom)
            Value(self).cut = ("%.3f %.3f %.3f %.3f"):format(left, right, top, bottom)
        end
        -- Whether a mask cuts a texture.
        function stateful:AddMaskTexture() Value(self).masked = true end
        function stateful:RemoveMaskTexture() Value(self).masked = false end
        -- Which of a layer's textures is over which.
        function stateful:CreateTexture(name, layer, template, subLevel)
            local texture = base.__index(self, "CreateTexture")(self, name, layer, template, subLevel)
            Value(texture).subLevel = subLevel or 0
            return texture
        end
        world.Value = Value
        -- The gold ring that lies over a mark, while it is on the button.
        function world.RingOver(icon)
            local background = icon and icon.mogStatusBackground
            local over = background and background.caerdonRingOver
            if not over or not over:IsShown() then
                return nil
            end
            return setmetatable({
                texture = over:GetAtlas() or over:GetTexture(),
                cut = Value(over).cut,
                over = Value(over).subLevel > (Value(icon).subLevel or 0),
                on = (Value(over).point or {})[2] == background and "background" or "elsewhere",
                -- How far the ring's middle is from that of what is under the mark.
                x = (Value(over).point or {})[4] or 0,
                y = (Value(over).point or {})[5] or 0,
                width = over:GetWidth(),
                alpha = over:GetAlpha(),
            }, world.RingOverMeta)
        end
        -- Two draws are compared value by value: two rings are the same where all they have is.
        world.RingOverMeta = {
            __eq = function(one, two)
                for key, value in pairs(one) do
                    if two[key] ~= value then
                        return false
                    end
                end
                return true
            end,
        }

        local wrappers = {}
        client.frameMeta = {
            __index = function(frame, key)
                local method = stateful[key] or base.__index(frame, key)
                if type(method) ~= "function" then
                    return method
                end
                if key:find("^Get%u") or key:find("^Is%u") or key:find("^Has%u") or key:find("^Does%u") then
                    return method
                end
                local wrapper = wrappers[key]
                if not wrapper then
                    wrapper = function(self, ...)
                        if world.recording then
                            local parts = {}
                            for index = 1, select("#", ...) do
                                parts[index] = Text((select(index, ...)))
                            end
                            log[#log + 1] = ("%s:%s(%s)"):format(Label(self), key, table.concat(parts, ", "))
                        end
                        return method(self, ...)
                    end
                    wrappers[key] = wrapper
                end
                return wrapper
            end,
        }
    end

    -- What the drawing reads off an item, as a plain table.
    local function DrawnItem(fields)
        fields = fields or {}
        local data = {}
        function data:GetEquipmentSets() return fields.sets end
        function data:GetHousingInfo() return fields.housing end
        local item = { extraData = fields.extraData }
        function item:GetItemData() return data end
        function item:GetEquipLocation() return fields.equipLoc or "INVTYPE_CHEST" end
        function item:GetCaerdonItemType() return fields.housing and "Housing" or "Equipment" end
        function item:HasItemLocationBankOrBags() return fields.inBags == true end
        return item
    end

    local STATUSES = { "own", "ownPlus", "transform", "train", "other", "otherPlus", "send", "otherNoLoot", "otherPlusNoLoot", "otherSpec",
        "otherSpecPlus", "lowSkill", "lowSkillPlus", "upgrade", "upgradeLowSkill", "upgradeNonEquipment", "sellable",
        "auction", "auctionGoods", "quest", "collected", "oldexpansion", "openable", "locked", "readable",
        "refundable", "canCombine", "readyToCombine", "needForProfession", "housingOwned", "waiting", "notAStatus",
        -- Last, so that what is written down for the statuses before it stays comparable with
        -- the code from before this one: a draw's timers end a few frames into the next.
        "ingredient" }

    -- Each: what one button is drawn with, status after status. config(c) changes the settings,
    -- options(world, button) makes the options table, button(world, button) prepares the button.
    local VARIANTS = {
        { name = "plain" },
        { name = "upgrade", binding = "BoE",
            info = { upgradeItemLevelDelta = 5, isUpgrade = true, upgradeStatus = "upgrade", canEquip = true,
                hasMetRequirements = true } },
        { name = "off-tree", binding = "BoA",
            info = { pawnOffTreeUpgrade = true, upgradeItemLevelDelta = 3, upgradeStatus = "upgradeLowSkill" },
            config = function(config) config.Icon.ShowOtherSpecUpgrades = true end },
        { name = "off-tree, not shown", binding = "BoA",
            info = { pawnOffTreeUpgrade = true, upgradeItemLevelDelta = 3, upgradeStatus = "upgradeLowSkill" } },
        -- Gear for another loot spec that the played spec's scale calls an upgrade: one for
        -- what is worn, drawn in the other spec's red whatever the setting says.
        { name = "other spec", binding = "WuE",
            info = { upgradeMatchesSpec = false, pawnIdentifiedUpgrade = true, upgradeStatus = "upgrade",
                upgradeItemLevelDelta = 2 },
            config = function(config) config.Icon.ShowOtherSpecUpgrades = true end },
        { name = "other spec, setting off", binding = "WuE",
            info = { upgradeMatchesSpec = false, pawnIdentifiedUpgrade = true, upgradeStatus = "upgrade",
                upgradeItemLevelDelta = 2 } },
        -- Gear for another loot spec that only its item level makes an upgrade: one for another
        -- spec, so by the setting, which is off by default: neither arrow nor gain then.
        { name = "other spec by item level", binding = "WuE",
            info = { upgradeMatchesSpec = false, isUpgrade = true, upgradeStatus = "upgrade", upgradeItemLevelDelta = 2 },
            config = function(config) config.Icon.ShowOtherSpecUpgrades = true end },
        { name = "other spec by item level, not shown", binding = "WuE",
            info = { upgradeMatchesSpec = false, isUpgrade = true, upgradeStatus = "upgrade", upgradeItemLevelDelta = 2 } },
        { name = "pawn", info = { pawnIdentifiedUpgrade = true, upgradeStatus = "upgrade" } },
        -- A higher item level whose arrow is switched off: no upgrade, and the gain alone.
        { name = "gain without the arrow", info = { upgradeItemLevelDelta = 3, canEquip = true, hasMetRequirements = true } },
        { name = "level gain switched off", noGain = true, binding = "BoE",
            info = { upgradeItemLevelDelta = 5, isUpgrade = true, upgradeStatus = "upgrade" } },
        { name = "equal level",
            info = { equalItemLevelEquipped = true, canEquip = true, hasMetRequirements = true, matchesLootSpec = true },
            config = function(config) config.Icon.SameLevelBehavior = "neutral" end },
        { name = "equal level, red text",
            info = { equalItemLevelEquipped = true, canEquip = true, hasMetRequirements = true, matchesLootSpec = true,
                unusableNow = true },
            config = function(config) config.Icon.SameLevelBehavior = "neutral" end },
        { name = "gear set", binding = "Alpha", item = { sets = { "Alpha" } },
            config = function(config) config.Binding.ShowGearSets = true end },
        { name = "gear set as icon", binding = "Alpha", item = { sets = { "Alpha" } },
            config = function(config)
                config.Binding.ShowGearSets = true
                config.Binding.ShowGearSetsAsIcon = true
            end },
        -- A gear set's piece that is better than what is worn, with the arrow on such pieces
        -- (the default) and without it, each with the set's name alone and with its icon.
        { name = "gear set, upgrade", binding = "Alpha", item = { sets = { "Alpha" } },
            info = { upgradeItemLevelDelta = 5, isUpgrade = true, upgradeStatus = "upgrade", canEquip = true,
                hasMetRequirements = true },
            config = function(config) config.Binding.ShowGearSets = true end },
        { name = "gear set as icon, upgrade", binding = "Alpha", item = { sets = { "Alpha" } },
            info = { upgradeItemLevelDelta = 5, isUpgrade = true, upgradeStatus = "upgrade", canEquip = true,
                hasMetRequirements = true },
            config = function(config)
                config.Binding.ShowGearSets = true
                config.Binding.ShowGearSetsAsIcon = true
            end },
        { name = "gear set, upgrade, no arrow on sets", binding = "Alpha", item = { sets = { "Alpha" } },
            info = { upgradeItemLevelDelta = 5, isUpgrade = true, upgradeStatus = "upgrade", canEquip = true,
                hasMetRequirements = true },
            config = function(config)
                config.Binding.ShowGearSets = true
                config.Icon.ShowUpgradeOnGearSets = false
            end },
        { name = "gear set as icon, upgrade, no arrow on sets", binding = "Alpha", item = { sets = { "Alpha" } },
            info = { upgradeItemLevelDelta = 5, isUpgrade = true, upgradeStatus = "upgrade", canEquip = true,
                hasMetRequirements = true },
            config = function(config)
                config.Binding.ShowGearSets = true
                config.Binding.ShowGearSetsAsIcon = true
                config.Icon.ShowUpgradeOnGearSets = false
            end },
        -- A set's piece that only another spec's Pawn scale calls an upgrade, and one for another
        -- loot spec: neither gets the arrow or the badge, with the arrow on set pieces on.
        { name = "gear set, other spec's scale", binding = "Alpha", item = { sets = { "Alpha" } },
            info = { pawnOffTreeUpgrade = true, upgradeItemLevelDelta = 3, isUpgrade = true, upgradeStatus = "upgrade" },
            config = function(config) config.Binding.ShowGearSets = true end },
        { name = "gear set as icon, other spec's scale", binding = "Alpha", item = { sets = { "Alpha" } },
            info = { pawnOffTreeUpgrade = true, upgradeItemLevelDelta = 3, isUpgrade = true, upgradeStatus = "upgrade" },
            config = function(config)
                config.Binding.ShowGearSets = true
                config.Binding.ShowGearSetsAsIcon = true
            end },
        { name = "gear set as icon, other loot spec", binding = "Alpha", item = { sets = { "Alpha" } },
            info = { upgradeMatchesSpec = false, upgradeItemLevelDelta = 2, isUpgrade = true, upgradeStatus = "upgrade" },
            config = function(config)
                config.Binding.ShowGearSets = true
                config.Binding.ShowGearSetsAsIcon = true
                config.Icon.ShowOtherSpecUpgrades = true
            end },
        -- A piece kept for a look it would gain: taken to the upgrade vendor, or there and to the
        -- Catalyst, whose mark is then the small one. The plain variant has no word of where.
        { name = "look by raising", info = { transformLook = { route = "upgrade" } } },
        { name = "look at the Catalyst and by raising",
            info = { transformLook = { route = "upgrade", secondRoute = "catalyst" } } },
        -- An upgrade with a look to gain, in a window that draws no arrow: the look's mark stands
        -- in the arrow's place. And one with nothing to gain, which has no icon as before.
        { name = "upgrade with a look to gain, arrows off",
            info = { transformLook = { route = "upgrade" }, upgradeItemLevelDelta = 5, isUpgrade = true,
                upgradeStatus = "upgrade", canEquip = true, hasMetRequirements = true },
            config = function(config) config.Icon.ShowUpgradeIcon = false end },
        { name = "upgrade with a look at the Catalyst and by raising, arrows off",
            info = { transformLook = { route = "upgrade", secondRoute = "catalyst" }, upgradeItemLevelDelta = 5,
                isUpgrade = true, upgradeStatus = "upgrade", canEquip = true, hasMetRequirements = true },
            config = function(config) config.Icon.ShowUpgradeIcon = false end },
        { name = "upgrade, arrows off",
            info = { upgradeItemLevelDelta = 5, isUpgrade = true, upgradeStatus = "upgrade", canEquip = true,
                hasMetRequirements = true },
            config = function(config) config.Icon.ShowUpgradeIcon = false end },
        -- A look worked out for a piece (no route: none counts) is no mark.
        { name = "upgrade with no look that counts, arrows off",
            info = { transformLook = { looks = {} }, isUpgrade = true, upgradeStatus = "upgrade" },
            config = function(config) config.Icon.ShowUpgradeIcon = false end },
        -- The two badges on one piece, which the status code does not make: the arrow stands.
        { name = "look at the Catalyst and by raising, and an upgrade",
            info = { transformLook = { route = "upgrade", secondRoute = "catalyst" }, upgradeStatus = "upgrade" } },
        { name = "look at the Catalyst, icons switched off",
            info = { transformLook = { route = "upgrade", secondRoute = "catalyst" } }, hide = { "ownIcon" } },
        { name = "in the bags", binding = "BoE", item = { inBags = true },
            info = { upgradeItemLevelDelta = 4, upgradeStatus = "upgrade" },
            config = function(config) config.Icon.ShowAuctionValue = true end },
        { name = "relative frame, small, searched", binding = "BoE", searched = true,
            info = { upgradeItemLevelDelta = 7, upgradeStatus = "upgrade" },
            options = function(world, button)
                return { relativeFrame = button.icon, statusProminentSize = 13, isFiltered = true }
            end },
        { name = "filter color, hand-fitted", binding = "BoE",
            info = { upgradeItemLevelDelta = 1, upgradeStatus = "upgrade" },
            options = function()
                return { isFiltered = true, filterColor = { GetRGB = function() return 0.5, 0.25, 0.125 end },
                    fixedLayout = true, overrideStatusPosition = "BOTTOMRIGHT", overrideBindingPosition = "TOP",
                    bindingScale = 0.8, hasCount = true, statusOffsetX = 2, statusOffsetY = 3,
                    statusBackgroundOffsetX = 1, statusBackgroundOffsetY = -1, bindingOffsetX = 2, bindingOffsetY = 4 }
            end },
        { name = "host places parts", binding = "BoE", info = { upgradeItemLevelDelta = 6, upgradeStatus = "upgrade" },
            options = function() return { hostPlacesParts = true } end },
        { name = "round, kept inside", binding = "BoA",
            options = function() return { roundStatusIcon = true, keepInsideWhenClipped = true, statusProminentSize = 24 } end },
        { name = "no window", feature = false, binding = "BoE", info = { upgradeItemLevelDelta = 5, upgradeStatus = "upgrade" } },
        { name = "the player's layout", binding = "BoE", info = { upgradeItemLevelDelta = 5, upgradeStatus = "upgrade" },
            options = function() return { hasCount = true } end,
            config = function(config)
                config.Icon.EnableAnimation = false
                config.Icon.Position, config.Icon.Scale, config.Icon.OffsetX, config.Icon.OffsetY = "BOTTOMLEFT", 150, 2, -3
                config.Binding.Position, config.Binding.Scale, config.Binding.OffsetX = "BOTTOMRIGHT", 120, -1
                config.Icon.UpgradeDelta = { Position = "BOTTOMRIGHT", Scale = 80, OffsetX = 1, OffsetY = 1 }
            end },
        { name = "housing", item = { housing = { iconAtlas = "housing-decor", firstAcquisitionBonus = 10 } } },
        { name = "first craft", item = { extraData = { recipeInfo = { firstCraft = true } } } },
        { name = "icons switched off", binding = "BoE", info = { upgradeItemLevelDelta = 5, upgradeStatus = "upgrade" },
            hide = { "ownIcon", "otherIcon", "sellableIcon", "questIcon", "oldExpansionIcon", "upgradeIcon", "levelGain",
                "auctionIcon" } },
        { name = "text switched off", binding = "BoE", hide = { "bindingStatus" } },
        -- A window that shows upgrades and no learnable icon: the arrow stands in for the icon.
        { name = "learnable icons off", binding = "BoE", info = { upgradeItemLevelDelta = 5, upgradeStatus = "upgrade" },
            hide = { "ownIcon", "otherIcon" } },
        -- A button that is there for the upgrade alone (a list's column for it:
        -- displayInfo.statusIcon off): an upgrade is drawn as the upgrade it is, whatever the
        -- status, and anything else leaves the button without an icon. Last in the list: a case
        -- of its own shifts no other case's widgets.
        { name = "the upgrade alone",
            info = { upgradeItemLevelDelta = 5, isUpgrade = true, upgradeStatus = "upgrade", canEquip = true,
                hasMetRequirements = true },
            hide = { "statusIcon" } },
        { name = "the upgrade alone, where there is none", hide = { "statusIcon" } },
        { name = "the upgrade alone, a gain without the arrow",
            info = { upgradeItemLevelDelta = 3, canEquip = true, hasMetRequirements = true }, hide = { "statusIcon" } },
        -- An upgrade the toon has not the level for yet, one that Pawn names: as a button's
        -- icon, as the badge on a look to learn, and alone in a list's column.
        { name = "an upgrade to come",
            info = { upgradeItemLevelDelta = 5, isUpgrade = true, upgradeStatus = "upgradeLowSkill", canEquip = true,
                pawnIdentifiedUpgrade = true } },
        { name = "an upgrade to come, alone",
            info = { upgradeItemLevelDelta = 5, isUpgrade = true, upgradeStatus = "upgradeLowSkill", canEquip = true,
                pawnIdentifiedUpgrade = true }, hide = { "statusIcon" } },
        -- One button, as a list hands a row to another item: a look to learn with the badge of
        -- an upgrade for now (as "own"), then one with the badge of an upgrade to come (as
        -- "ownPlus", drawn next). info by status.
        { name = "a badge for now, then one to come",
            info = function(status)
                return { upgradeItemLevelDelta = 5, isUpgrade = true, canEquip = true, pawnIdentifiedUpgrade = true,
                    upgradeStatus = status == "own" and "upgrade" or "upgradeLowSkill" }
            end },
        -- A copy in the bags that can be read (smallMark, the status's sixth value): the mark
        -- for that rides on a quest's icon as the small one. Where the window draws no quest
        -- icon the copy is drawn as the readable one it is, and an upgrade's arrow comes first.
        { name = "a copy that can be read", smallMark = "readable" },
        { name = "a copy that can be read, quest icon off", smallMark = "readable", hide = { "questIcon" } },
        { name = "a copy that can be read, and an upgrade", smallMark = "readable",
            info = { upgradeItemLevelDelta = 5, isUpgrade = true, upgradeStatus = "upgrade", canEquip = true,
                hasMetRequirements = true } },
        { name = "a copy that can be read, no window", smallMark = "readable", feature = false },
        -- An item with nothing else to it that a quest which can be done again still takes:
        -- the bag or the auction house's mark on the quest icon, by the window's rules for
        -- those icons.
        { name = "one to sell that a quest still takes", smallMark = "sellable" },
        { name = "one to sell that a quest still takes, sellable icon off", smallMark = "sellable",
            hide = { "sellableIcon" } },
        { name = "one to sell that a quest still takes, quest icon off", smallMark = "sellable", hide = { "questIcon" } },
        { name = "one to auction that a quest still takes", smallMark = "auction", item = { inBags = true },
            config = function(config) config.Icon.ShowAuctionValue = true end },
        { name = "one to auction that a quest still takes, auction icon off", smallMark = "auction",
            hide = { "auctionIcon" } },
        -- An item that starts a quest (smallMark "quest" on the star or the grey gear): the
        -- quest icon rides on that icon as the small mark. Where the window draws no star it
        -- is the quest icon alone, where it draws no quest icon the star alone, and an
        -- upgrade's arrow comes first.
        { name = "one that starts a quest", smallMark = "quest" },
        { name = "one that starts a quest, learnable icons off", smallMark = "quest", hide = { "ownIcon" } },
        { name = "one that starts a quest, quest icon off", smallMark = "quest", hide = { "questIcon" } },
        { name = "one that starts a quest, and an upgrade", smallMark = "quest",
            info = { upgradeItemLevelDelta = 5, isUpgrade = true, upgradeStatus = "upgrade", canEquip = true,
                hasMetRequirements = true } },
        { name = "one that starts a quest, no window", smallMark = "quest", feature = false },
        -- An ingredient kept for a recipe (the status "ingredient"): the profession's icon,
        -- which comes with the verdict (keptIcon), on what the toon holds and where the
        -- player asked for the mark.
        { name = "an ingredient kept for a recipe", keptIcon = 134400, item = { inBags = true },
            config = function(config) config.Icon.ShowKeptIngredients = true end },
        { name = "an ingredient kept for a recipe, not held", keptIcon = 134400,
            config = function(config) config.Icon.ShowKeptIngredients = true end },
        { name = "an ingredient kept for a recipe, the mark switched off", keptIcon = 134400, item = { inBags = true } },
        { name = "an ingredient kept for a recipe, no icon for its profession", item = { inBags = true },
            config = function(config) config.Icon.ShowKeptIngredients = true end },
        -- A slot smaller than a bag's (options.slotScale): the player's layout as above, with
        -- the two texts, their space from the edge and the nudges smaller by as much.
        { name = "the player's layout, on a small slot", binding = "BoE",
            info = { upgradeItemLevelDelta = 5, upgradeStatus = "upgrade" },
            options = function() return { hasCount = true, slotScale = 0.75 } end,
            config = function(config)
                config.Icon.EnableAnimation = false
                config.Icon.Position, config.Icon.Scale, config.Icon.OffsetX, config.Icon.OffsetY = "BOTTOMLEFT", 150, 2, -3
                config.Binding.Position, config.Binding.Scale, config.Binding.OffsetX = "BOTTOMRIGHT", 120, -1
                config.Icon.UpgradeDelta = { Position = "BOTTOMRIGHT", Scale = 80, OffsetX = 1, OffsetY = 1 }
            end },
    }

    -- One button drawn with every status in turn, the way the queue draws it, with a frame
    -- between two draws for the timers a draw starts. Returns what was on the button after
    -- each status.
    local function DrawVariant(world, variant, direct)
        local core, client = world.core, world.client
        local config = H.DeepCopy(world.defaults)
        config.Icon.ShowUpgradeLevelDelta = not variant.noGain
        if variant.config then
            variant.config(config)
        end
        rawset(client.env, "CaerdonWardrobeConfig", config)
        world.hide = variant.hide

        local button = client:NewFrame("Button")
        button:SetSize(37, 37)
        button.icon = button:CreateTexture()
        button.icon:SetSize(37, 37)
        if variant.searched then
            button.searchOverlay = button:CreateTexture()
        end
        local feature = variant.feature ~= false and world.feature or nil
        local item = DrawnItem(variant.item)
        local after = {}

        for _, status in ipairs(STATUSES) do
            local options = variant.options and variant.options(world, button) or {}
            local info
            if type(variant.info) == "function" then
                info = variant.info(status)
            elseif variant.info then
                info = H.DeepCopy(variant.info)
            end
            world.log[#world.log + 1] = ("== %s / %s"):format(variant.name, status)
            world.recording = true
            core:SetupCaerdonButton(button, item, feature, nil, options)
            if direct then
                -- As the layout editor calls them: each half asks for the display rules itself.
                core:SetItemButtonStatus(button, item, feature, nil, options, status, variant.binding, info, nil,
                    variant.smallMark, variant.keptIcon, variant.keptLine)
                core:SetItemButtonMogStatusFilter(button, options.isFiltered)
                core:SetItemButtonBindType(button, item, feature, nil, options, status, variant.binding)
            else
                local drawItem = setmetatable({}, { __index = item })
                -- The binding result carries the status code's own upgrade verdict, which
                -- ProcessItem puts on the transmog info for the badge.
                function drawItem:GetCaerdonStatus()
                    return true, status, variant.binding,
                        { upgradeStatus = info and info.upgradeStatus, keptIcon = variant.keptIcon, keptLine = variant.keptLine },
                        info, variant.smallMark
                end
                core:ProcessItem(button, drawItem, feature, nil, options)
            end
            client:Tick(3)
            world.recording = false

            local overlay = core:GetCaerdonButton(button)
            local icon = overlay.mogStatus
            local hasIcon, hasText, hasGain = core:GetDrawnParts(button)
            after[status] = {
                texture = icon:GetAtlas() or icon:GetTexture(),
                background = icon.mogStatusBackground:GetTexture(),
                alpha = icon:GetAlpha(),
                text = overlay.bindsOnText:GetText(),
                gain = overlay.upgradeDeltaText:IsShown() and overlay.upgradeDeltaText:GetText() or nil,
                badge = overlay.caerdonHasUpgradeBadge == true,
                hasUpgrade = select(4, core:GetDrawnParts(button)),
                colour = world.Value(icon).colour,
                ringColour = world.Value(icon.mogStatusBackground).colour,
                badgeColour = icon.upgradeBadge and world.Value(icon.upgradeBadge).colour or nil,
                badgeRingColour = icon.upgradeBadgeRing and world.Value(icon.upgradeBadgeRing).colour or nil,
                routeBadge = overlay.caerdonHasRouteBadge == true,
                readableBadge = overlay.caerdonSmallMark == "readable",
                smallMark = overlay.caerdonSmallMark,
                badgeShown = icon.upgradeBadge ~= nil and icon.upgradeBadge:IsShown() and true or false,
                badgeTexture = icon.upgradeBadge and icon.upgradeBadge:IsShown() and
                    (icon.upgradeBadge:GetAtlas() or icon.upgradeBadge:GetTexture()) or nil,
                badgeWidth = icon.upgradeBadge and icon.upgradeBadge:IsShown() and icon.upgradeBadge:GetWidth() or nil,
                ringTexture = icon.upgradeBadgeRing and icon.upgradeBadgeRing:IsShown() and
                    icon.upgradeBadgeRing:GetTexture() or nil,
                hasIcon = hasIcon, hasText = hasText, hasGain = hasGain,
                playing = overlay.mogAnim ~= nil and overlay.mogAnim:IsPlaying(),
                width = icon:GetWidth(),
                backgroundWidth = icon.mogStatusBackground:GetWidth(),
                -- How far the background stands from the icon's middle.
                ringX = ((world.Value(icon.mogStatusBackground).point or {})[4] or 0) - ((world.Value(icon).point or {})[4] or 0),
                ringY = ((world.Value(icon.mogStatusBackground).point or {})[5] or 0) - ((world.Value(icon).point or {})[5] or 0),
                -- Whether the icon is cut round, and to what share of its size.
                round = icon.caerdonRingMaskOn == true,
                roundShare = icon.caerdonMaskShare,
                -- Whether the cut is around the ring's middle (the background's) or the icon's.
                cutOnRing = icon.caerdonRingMaskOn == true and icon.caerdonMaskOnRing == true,
                cutWidth = icon.caerdonRingMaskOn == true and icon.caerdonRingMask:GetWidth() or nil,
                -- The gold ring that lies over a mark, while it is on the button, and whether
                -- what is under the mark is cut round with it.
                ringOver = world.RingOver(icon),
                discCut = world.Value(icon.mogStatusBackground).masked == true,
                -- What the icon's cut is around: the ring over it, or the icon itself.
                cutOn = icon.caerdonRingMaskOn == true and
                    ((world.Value(icon.caerdonRingMask).point or {})[2] == icon and "icon" or
                        (world.Value(icon.caerdonRingMask).point or {})[2] == icon.mogStatusBackground.caerdonRingOver and "ring" or "elsewhere") or nil,
                textScale = world.Value(overlay.bindsOnText).scale,
                gainScale = world.Value(overlay.upgradeDeltaText).scale,
                textAnchor = (world.Value(overlay.bindsOnText).point or {})[1],
                textX = (world.Value(overlay.bindsOnText).point or {})[#(world.Value(overlay.bindsOnText).point or {}) - 1],
                textY = (world.Value(overlay.bindsOnText).point or {})[#(world.Value(overlay.bindsOnText).point or {})],
                gainAnchor = (world.Value(overlay.upgradeDeltaText).point or {})[1],
                gainX = (world.Value(overlay.upgradeDeltaText).point or {})[4],
                gainY = (world.Value(overlay.upgradeDeltaText).point or {})[5],
            }
        end
        world.log[#world.log + 1] = ("== %s / cleared"):format(variant.name)
        world.recording = true
        core:ClearButton(button)
        world.recording = false
        return after
    end

    do
        local world = Start()
        Recording(world)
        local env, core = world.env, world.core
        local results = {}
        -- Through the queue's ProcessItem, then the same again with the two halves called
        -- directly: the same calls on the widgets either way.
        local splitAt
        for _, variant in ipairs(VARIANTS) do
            results[variant.name] = DrawVariant(world, variant, false)
        end
        splitAt = #world.log
        local direct = {}
        for _, variant in ipairs(VARIANTS) do
            direct[variant.name] = DrawVariant(world, variant, true)
        end
        -- A client that has the atlases: an icon with one is the atlas, and the cut of the file
        -- that stands in for it is not set (a cut is laid over an atlas's own: a Forever
        -- client drew one blade's tip of the swords). Not part of what is written down.
        local logged = #world.log
        local plainTextures = rawget(env, "C_Texture")
        rawset(env, "C_Texture", { GetAtlasInfo = function() return {} end })
        local withAtlas = DrawVariant(world, { name = "a client with atlases" }, true)
        rawset(env, "C_Texture", plainTextures)
        local inTrain, fileCut = false, nil
        for index = logged + 1, #world.log do
            local line = world.log[index]
            if line:sub(1, 3) == "== " then
                inTrain = line == "== a client with atlases / train"
            elseif inTrain and line:find(":SetTexCoord(0.5, 1, 0, ", 1, true) then
                fileCut = line
            end
        end
        for index = #world.log, logged + 1, -1 do
            world.log[index] = nil
        end
        Equal(withAtlas.train.texture, "UI-HUD-UnitFrame-Player-CombatIcon", "atlas: the swords are the atlas where the client has it")
        Equal(fileCut, nil, "atlas: and the file's cut is not laid over it")

        -- The player's icon theme (CaerdonIconThemes.lua). With any theme but Classic every icon
        -- is one picture of the addon's own: no cut, no tint, no ring of the game's behind it.
        -- Where it is drawn and how large is as before. Not part of what is written down,
        -- which is the Classic drawing.
        do
            local logBefore = #world.log
            local function Art(name, small)
                return "Interface\\AddOns\\CaerdonWardrobe\\art\\emblem\\" .. name .. (small and "-s" or "") .. ".tga"
            end
            -- The one picture of an icon with its mark.
            local function Pair(main, mark)
                return "Interface\\AddOns\\CaerdonWardrobe\\art\\emblem\\pair-" .. main .. "-" .. mark .. ".tga"
            end
            local function Themed(variant)
                local config = variant.config
                variant.config = function(settings)
                    settings.Icon.Theme = "emblem"
                    if config then
                        config(settings)
                    end
                end
                variant.name = "theme: " .. variant.name
                return DrawVariant(world, variant, true)
            end
            local classic = results["plain"]
            local themed = Themed({ name = "plain" })
            -- What a draw with no badge reports for the badge's texture.
            local plainBadgeNone = themed.sellable.badgeTexture or ""
            local STATUS_ART = { own = "own", ownPlus = "ownPlus", other = "other", otherPlus = "otherPlus", otherSpec = "otherSpec",
                otherSpecPlus = "otherSpecPlus", otherNoLoot = "otherNoLoot", otherPlusNoLoot = "otherPlusNoLoot",
                lowSkill = "lowSkill", lowSkillPlus = "lowSkillPlus", send = "send", train = "train", sellable = "sellable",
                quest = "quest", oldexpansion = "oldexpansion", openable = "openable", locked = "locked", readable = "readable",
                refundable = "refundable", canCombine = "canCombine", readyToCombine = "readyToCombine",
                needForProfession = "own", waiting = "waiting", upgrade = "upgrade", upgradeNonEquipment = "upgrade",
                upgradeLowSkill = "lowSkill", transform = "transformCatalyst", housingOwned = "housing" }
            local wrong = {}
            for _, status in ipairs(STATUSES) do
                local drawn, before = themed[status], classic[status]
                local expected = STATUS_ART[status] and Art(STATUS_ART[status]) or nil
                if status == "auction" or status == "auctionGoods" then
                    -- As in Classic: the auction's own icon where the window shows it, the
                    -- sell icon for "auction" where it does not.
                    expected = before.texture == classic.sellable.texture and Art("sellable") or
                        ((before.texture or "") ~= "" and Art("auction") or nil)
                end
                local texture = drawn.texture ~= "" and drawn.texture or nil
                if texture ~= expected then
                    wrong[#wrong + 1] = ("%s is %s"):format(status, tostring(drawn.texture))
                end
                if texture and (drawn.background or "") ~= "" then
                    wrong[#wrong + 1] = status .. " has a background"
                end
                if texture and drawn.colour ~= "1.00 1.00 1.00" then
                    wrong[#wrong + 1] = status .. " is tinted " .. tostring(drawn.colour)
                end
                if texture and (drawn.round or drawn.ringOver) then
                    wrong[#wrong + 1] = status .. " is cut round or under a ring"
                end
                if drawn.hasIcon ~= before.hasIcon or drawn.alpha ~= before.alpha or drawn.playing ~= before.playing then
                    wrong[#wrong + 1] = status .. " differs from Classic in whether it is there, its alpha or its motion"
                end
            end
            Equal(#wrong, 0, "theme: every status is the theme's picture of it, whole and untinted, shown and moving as in Classic ("
                .. table.concat(wrong, "; ", 1, math.min(#wrong, 6)) .. ")")
            Equal(themed.own.width, classic.own.width, "theme: a prominent icon is as large as in Classic")
            Equal(themed.other.width, classic.other.width, "theme: (the other one too)")
            Equal(themed.quest.width, themed.sellable.width, "theme: the others have one size")
            Check(themed.sellable.width < themed.own.width, "theme: which is the smaller one")
            Equal(themed.upgrade.width, themed.sellable.width, "theme: an arrow fills its picture, with no ring to stand in")
            Equal(themed.upgrade.hasUpgrade, true, "theme: an upgrade's icon is still known to be the upgrade's")

            -- Whose upgrade it is: a picture each, where Classic tints one arrow.
            local pawn = Themed({ name = "Pawn's upgrade", info = { pawnIdentifiedUpgrade = true, isUpgrade = true } })
            Equal(pawn.upgrade.texture, Art("upgradePawn"), "theme: Pawn's upgrade has its own picture")
            local offTree = Themed({ name = "off-tree", info = { pawnOffTreeUpgrade = true, isUpgrade = true },
                config = function(config) config.Icon.ShowOtherSpecUpgrades = true end })
            Equal(offTree.upgrade.texture, Art("upgradeOtherSpec"), "theme: and so has another spec's")

            -- The small arrow on another icon: one small picture, at the size the ring had.
            local badge = Themed({ name = "upgrade", info = { upgradeItemLevelDelta = 5, isUpgrade = true, upgradeStatus = "upgrade",
                canEquip = true, hasMetRequirements = true } })
            local classicBadge = results["upgrade"]
            -- On a star the two are one picture, with nothing on the corner.
            Equal(badge.own.texture, Pair("own", "upgrade"), "theme, badge: the star and the arrow are one picture")
            Equal(badge.own.badgeTexture or "", plainBadgeNone, "theme, badge: with nothing on its corner")
            Equal(badge.own.badgeShown, false, "theme, badge: the corner's own texture is not shown")
            Equal(badge.lowSkill.badgeShown, true, "theme, badge: (as it is where the mark is on the corner)")
            Equal(badge.own.badge, true, "theme, badge: which is known to be the upgrade's")
            Equal(badge.own.width, themed.own.width, "theme, badge: as large as the star alone")
            Equal(badge.own.playing, themed.own.playing, "theme, badge: and moving as it does")
            Equal(badge.own.gain, classicBadge.own.gain, "theme, badge: the level gain is as in Classic")
            Equal(badge.ownPlus.texture, Pair("ownPlus", "upgrade"), "theme, badge: a known look's star has its own")
            Equal(badge.other.texture, Pair("other", "upgrade"), "theme, badge: and so has the star for another toon")
            -- An icon the themes have no such picture with keeps its own, with the small arrow.
            Equal(badge.lowSkill.texture, Art("lowSkill"), "theme, badge: the mark for not yet stays as it is")
            Equal(badge.lowSkill.badgeTexture, Art("upgrade", true), "theme, badge: with the small arrow on it")
            Equal(badge.lowSkill.badge, true, "theme, badge: which is known to be the upgrade's")
            Check((badge.lowSkill.ringTexture or "") == "", "theme, badge: with no ring of the game's around it")
            Equal(badge.lowSkill.badgeColour, "1.00 1.00 1.00", "theme, badge: untinted")
            Check(badge.lowSkill.badgeWidth > classicBadge.lowSkill.badgeWidth, "theme, badge: as large as Classic's ring, not as its arrow ("
                .. tostring(badge.lowSkill.badgeWidth) .. ", " .. tostring(classicBadge.lowSkill.badgeWidth) .. ")")
            local pawnBadge = Themed({ name = "Pawn's upgrade on a look", info = { upgradeItemLevelDelta = 5, isUpgrade = true,
                upgradeStatus = "upgrade", pawnIdentifiedUpgrade = true, canEquip = true, hasMetRequirements = true } })
            Equal(pawnBadge.own.texture, Pair("own", "upgradePawn"), "theme, badge: Pawn's upgrade on a star is the star with Pawn's chevrons")
            local later = Themed({ name = "an upgrade to come", info = { upgradeItemLevelDelta = 5, upgradeStatus = "upgradeLowSkill" } })
            Equal(later.own.texture, Pair("own", "lowSkill"), "theme, badge: an upgrade to come is the star with the mark for not yet")
            Equal(later.own.badgeTexture or "", plainBadgeNone, "theme, badge: as one picture")

            -- The small mark of an item that is two things.
            local read = Themed({ name = "a quest's item that can be read", smallMark = "readable" })
            Equal(read.quest.texture, Pair("quest", "readable"), "theme, mark: the book with the quest's mark in its fold")
            Equal(read.quest.badgeTexture or "", plainBadgeNone, "theme, mark: with nothing on its corner")
            Equal(read.quest.badgeShown, false, "theme, mark: the corner's own texture is not shown")
            Equal(read.quest.smallMark, "readable", "theme, mark: noted as in Classic")
            Equal(read.quest.width, themed.quest.width, "theme, mark: as large as the quest icon")
            local sold = Themed({ name = "one to sell that a quest still takes", smallMark = "sellable" })
            Equal(sold.quest.texture, Pair("quest", "sellable"), "theme, mark: the coins with the quest's mark")
            Equal(sold.quest.smallMark, "sellable", "theme, mark: noted as in Classic")
            local auctioned = Themed({ name = "one to auction that a quest still takes", smallMark = "auction", item = { inBags = true },
                config = function(config) config.Icon.ShowAuctionValue = true end })
            Equal(auctioned.quest.texture, Pair("quest", "auction"), "theme, mark: the gavel with the quest's mark")
            local starter = Themed({ name = "one that starts a quest", smallMark = "quest" })
            Equal(starter.own.texture, Pair("own", "quest"), "theme, mark: an item that starts a quest has the star with the quest's mark")
            Equal(starter.own.smallMark, "quest", "theme, mark: noted as in Classic")
            Equal(starter.lowSkill.texture, Art("lowSkill"), "theme, mark: one that asks for a level has the mark for not yet")
            Equal(starter.lowSkill.badgeTexture, Art("quest", true), "theme, mark: with the small quest icon on it")

            -- A recipe whose first craft gives a bonus: Classic has the game's plus behind the
            -- icon, a theme its own plus small on the icon's corner.
            local craft = Themed({ name = "first craft", item = { extraData = { recipeInfo = { firstCraft = true } } } })
            local classicCraft = results["first craft"]
            Check((classicCraft.own.background or "") ~= "" and (classicCraft.own.badgeTexture or "") == "",
                "theme, first craft: Classic has the plus behind the star and no mark on it")
            Equal(craft.own.texture, Pair("own", "firstCraft"), "theme, first craft: the star with the spark")
            Check((craft.own.background or "") == "", "theme, first craft: with nothing behind it")
            Equal(craft.own.badgeTexture or "", plainBadgeNone, "theme, first craft: and nothing on its corner")
            Equal(craft.own.smallMark, "firstCraft", "theme, first craft: noted as the mark it is")
            Equal(craft.sellable.texture, Art("sellable"), "theme, first craft: an icon with no such picture stays as it is")
            Equal(craft.sellable.badgeTexture, Art("firstCraft", true), "theme, first craft: with the small spark on it")
            local craftStarter = Themed({ name = "first craft, and it starts a quest", smallMark = "quest",
                item = { extraData = { recipeInfo = { firstCraft = true } } } })
            Equal(craftStarter.own.texture, Pair("own", "quest"), "theme, first craft: a quest's mark comes first")
            Equal(themed.own.texture, Art("own"), "theme, first craft: a recipe without the bonus has the star alone")
            Equal(themed.own.badgeTexture or "", plainBadgeNone, "theme, first craft: no mark on a recipe without the bonus")

            -- A piece kept for a look, by two places.
            local routes = Themed({ name = "look by raising, then the Catalyst",
                info = { transformLook = { route = "upgrade", secondRoute = "catalyst" } } })
            Equal(routes.transform.texture, Pair("transformUpgrade", "transformCatalyst"),
                "theme, look: the upgrade track's steps inside the Catalyst's arrows")
            Equal(routes.transform.badgeTexture or "", plainBadgeNone, "theme, look: with nothing on its corner")
            Equal(routes.transform.badgeShown, false, "theme, look: the corner's own texture is not shown")
            Equal(routes.transform.routeBadge, true, "theme, look: noted as in Classic")
            local oneRoute = Themed({ name = "look by raising", info = { transformLook = { route = "upgrade" } } })
            Equal(oneRoute.transform.texture, Art("transformUpgrade"), "theme, look: one place alone is its own picture")

            -- A gear set's piece, and one as good as what is worn.
            local set = Themed({ name = "gear set as icon", binding = "Alpha", item = { sets = { "Alpha" } },
                config = function(config)
                    config.Binding.ShowGearSets = true
                    config.Binding.ShowGearSetsAsIcon = true
                end })
            Equal(set.collected.texture, Art("gearSet"), "theme: a gear set's piece has the tunic")
            local setUpgrade = Themed({ name = "gear set as icon, upgrade", binding = "Alpha", item = { sets = { "Alpha" } },
                info = { upgradeItemLevelDelta = 5, isUpgrade = true },
                config = function(config)
                    config.Binding.ShowGearSets = true
                    config.Binding.ShowGearSetsAsIcon = true
                end })
            Equal(setUpgrade.upgrade.texture, Pair("gearSet", "upgrade"), "theme: one that is better gear has the arrow on the tunic")
            Equal(setUpgrade.upgrade.badgeTexture or "", plainBadgeNone, "theme: and nothing on its corner")
            Equal(setUpgrade.upgrade.badge, true, "theme: noted as the upgrade it is")
            Equal(set.collected.round, false, "theme: which is not cut round")
            local equal = Themed({ name = "equal level",
                info = { equalItemLevelEquipped = true, canEquip = true, hasMetRequirements = true, matchesLootSpec = true },
                config = function(config) config.Icon.SameLevelBehavior = "neutral" end })
            Equal(equal.collected.texture, Art("equal"), "theme: a piece as good as what is worn has the equals sign")
            Check((equal.collected.background or "") == "", "theme: with no ring behind it")

            -- An ingredient's profession: the theme's own picture of it, by the profession's
            -- skill line. One picture, as the theme's other icons are: no ring, no disc, no
            -- cut, as large as the other marks of something kept.
            local classicKept = results["an ingredient kept for a recipe"].ingredient
            local tailoring = Themed({ name = "an ingredient kept for a recipe", keptIcon = 134400, keptLine = 197,
                item = { inBags = true }, config = function(config) config.Icon.ShowKeptIngredients = true end })
            Equal(tailoring.ingredient.texture, Art("profTailoring"), "theme, profession: the theme's picture of the profession")
            Check((tailoring.ingredient.background or "") == "", "theme, profession: with no disc under it")
            Equal(tailoring.ingredient.ringOver, nil, "theme, profession: and no ring over it")
            Equal(tailoring.ingredient.round, false, "theme, profession: not cut round")
            Equal(tailoring.ingredient.width, set.collected.width, "theme, profession: as large as a gear set's mark")
            Equal(tailoring.ingredient.alpha, classicKept.alpha, "theme, profession: as faint as in Classic")
            Equal(tailoring.ingredient.playing, false, "theme, profession: and still")
            local cooking = Themed({ name = "an ingredient kept for a recipe", keptIcon = 134400, keptLine = 185,
                item = { inBags = true }, config = function(config) config.Icon.ShowKeptIngredients = true end })
            Equal(cooking.ingredient.texture, Art("profCooking"), "theme, profession: each profession its own")
            -- And by the queue, which hands the verdict's skill line to the draw.
            local queued = DrawVariant(world, { name = "theme: an ingredient kept for a recipe, by the queue", keptIcon = 134400,
                keptLine = 197, item = { inBags = true }, config = function(config)
                    config.Icon.Theme = "emblem"
                    config.Icon.ShowKeptIngredients = true
                end })
            Equal(queued.ingredient.texture, Art("profTailoring"), "theme, profession: a queued draw has the picture too")
            local notHeld = Themed({ name = "an ingredient kept for a recipe, not held", keptIcon = 134400, keptLine = 197,
                config = function(config) config.Icon.ShowKeptIngredients = true end })
            Check((notHeld.ingredient.texture or "") == "", "theme, profession: only on what the toon holds, as in Classic")
            -- In Classic the skill line changes nothing.
            local withLine = DrawVariant(world, { name = "an ingredient kept for a recipe", keptIcon = 134400, keptLine = 197,
                item = { inBags = true }, config = function(config) config.Icon.ShowKeptIngredients = true end }, true)
            Equal(withLine.ingredient.texture, classicKept.texture, "theme, profession: Classic keeps the game's picture")
            Equal((withLine.ingredient.ringOver or {}).texture, (classicKept.ringOver or {}).texture, "theme, profession: in the store's ring")

            -- A profession the theme has no picture of: the game's, in the theme's ring.
            local kept = Themed({ name = "an ingredient kept for a recipe", keptIcon = 134400, keptLine = 99999, item = { inBags = true },
                config = function(config) config.Icon.ShowKeptIngredients = true end })
            Equal(kept.ingredient.texture, 134400, "theme, ring: the profession's picture is the game's")
            Equal(kept.ingredient.background, "Interface\\AddOns\\CaerdonWardrobe\\art\\emblem\\disc.tga", "theme, ring: on the theme's disc")
            Equal((kept.ingredient.ringOver or {}).texture, "Interface\\AddOns\\CaerdonWardrobe\\art\\emblem\\ring.tga",
                "theme, ring: under the theme's ring")
            Equal((kept.ingredient.ringOver or {}).x, 0, "theme, ring: which is in the middle of its disc")
            Equal(kept.ingredient.width, classicKept.width, "theme, ring: the picture as large as in Classic")
            Equal((kept.ingredient.ringOver or {}).width, (classicKept.ringOver or {}).width, "theme, ring: and the ring")
            Equal(kept.ingredient.round, true, "theme, ring: the picture is cut to the ring")

            -- One button, as the player changes the theme: each draw is the theme's of that
            -- moment, and Classic comes back whole.
            local config = H.DeepCopy(world.defaults)
            config.Icon.ShowKeptIngredients = true
            rawset(env, "CaerdonWardrobeConfig", config)
            world.hide = nil
            local button = world.client:NewFrame("Button")
            button:SetSize(37, 37)
            button.icon = button:CreateTexture()
            button.icon:SetSize(37, 37)
            local item = DrawnItem({ inBags = true })
            local function Draw(status, keptIcon, info, keptLine)
                core:SetupCaerdonButton(button, item, world.feature, nil, {})
                core:SetItemButtonStatus(button, item, world.feature, nil, {}, status, nil, info, nil, nil, keptIcon, keptLine)
                world.client:Tick(3)
                local icon = core:GetCaerdonButton(button).mogStatus
                return icon:GetAtlas() or icon:GetTexture(), world.RingOver(icon), icon,
                    icon.upgradeBadgeRing and icon.upgradeBadgeRing:GetTexture()
            end
            local texture, ring = Draw("ingredient", 134400)
            Equal((ring or {}).texture, (classicKept.ringOver or {}).texture, "change: Classic first: the store's ring")
            config.Icon.Theme = "rune"
            texture, ring = Draw("ingredient", 134400)
            Equal((ring or {}).texture, "Interface\\AddOns\\CaerdonWardrobe\\art\\rune\\ring.tga", "change: another theme: its ring")
            config.Icon.Theme = "sticker"
            texture, ring = Draw("ingredient", 134400)
            Equal((ring or {}).texture, "Interface\\AddOns\\CaerdonWardrobe\\art\\sticker\\ring.tga", "change: and the next one's")
            texture = Draw("own")
            Equal(texture, "Interface\\AddOns\\CaerdonWardrobe\\art\\sticker\\own.tga", "change: its star")
            -- From a profession in a ring to one with a picture of the theme's and back: the
            -- ring goes and comes.
            texture, ring = Draw("ingredient", 134400, nil, 164)
            Equal(texture, "Interface\\AddOns\\CaerdonWardrobe\\art\\sticker\\profBlacksmithing.tga", "change: a profession the theme has: its picture")
            Equal(ring, nil, "change: and the ring is gone")
            texture, ring = Draw("ingredient", 134400)
            Equal(texture, 134400, "change: one it has not: the game's picture again")
            Equal((ring or {}).texture, "Interface\\AddOns\\CaerdonWardrobe\\art\\sticker\\ring.tga", "change: in the theme's ring again")
            config.Icon.Theme = "jelly"
            texture, ring = Draw("ingredient", 134400, nil, 164)
            Equal(texture, "Interface\\AddOns\\CaerdonWardrobe\\art\\jelly\\profBlacksmithing.tga", "change: a later theme: its picture of the profession")
            config.Icon.Theme = "classic"
            texture, ring = Draw("ingredient", 134400)
            Equal((ring or {}).texture, (classicKept.ringOver or {}).texture, "change: back to Classic: the store's ring again")
            Equal((ring or {}).x, (classicKept.ringOver or {}).x, "change: where it was")
            texture = Draw("own")
            Equal(texture, classic.own.texture, "change: and the store's star")
            local _, _, icon, badgeRing = Draw("own", nil, { upgradeItemLevelDelta = 5, isUpgrade = true, upgradeStatus = "upgrade",
                canEquip = true, hasMetRequirements = true })
            Equal(badgeRing, classicBadge.own.ringTexture, "change: the small arrow has its ring again")
            Equal(icon.caerdonBadgePlain, false, "change: and stands inside it")
            config.Icon.Theme = "a theme that is not there"
            texture = Draw("own")
            Equal(texture, classic.own.texture, "change: a theme the addon does not have is Classic")
            config.Icon.Theme = nil
            texture = Draw("own")
            Equal(texture, classic.own.texture, "change: and so is none at all")

            for index = #world.log, logBefore + 1, -1 do
                world.log[index] = nil
            end
        end

        NoErrors(world, "drawing")
        Check(splitAt > 5000, "drawing: the drawing was written down (" .. tostring(splitAt) .. " lines)")

        -- A small slot is a bag slot in miniature: each text three quarters the size, at the
        -- same place in its own units, which are three quarters the size too.
        do
            local full, small = results["the player's layout"].upgrade, results["the player's layout, on a small slot"].upgrade
            local function Near(a, b) return type(a) == "number" and type(b) == "number" and math.abs(a - b) < 1e-9 end
            Check(Near(full.textScale, 1.2) and Near(small.textScale, 0.9), "small slot: the text is smaller by the slot's scale (" ..
                tostring(full.textScale) .. ", " .. tostring(small.textScale) .. ")")
            Check(Near(full.gainScale, 0.8) and Near(small.gainScale, 0.6), "small slot: and the level gain (" ..
                tostring(full.gainScale) .. ", " .. tostring(small.gainScale) .. ")")
            Equal(small.gainAnchor, "BOTTOMRIGHT", "small slot: the level gain where the player put it")
            Check(Near(full.gainX, -3.75) and Near(small.gainX, -3.75) and Near(full.gainY, 6.25) and Near(small.gainY, 6.25),
                "small slot: the gain's space from the edge and its nudge smaller by as much (the same in its own units: " ..
                tostring(small.gainX) .. ", " .. tostring(small.gainY) .. ")")
            Equal(small.textAnchor, "BOTTOMRIGHT", "small slot: the text where the player put it")
            Check(type(full.textX) == "number" and Near(small.textX, full.textX) and Near(small.textY, full.textY),
                "small slot: the text's space from the edge and its nudge smaller by as much (the same in its own units: " ..
                tostring(small.textX) .. ", " .. tostring(small.textY) .. ")")
            Equal(small.text, full.text, "small slot: the same text")
            Equal(small.width, full.width, "small slot: the icon's size is the window's own word (statusProminentSize)")
        end

        -- An icon in a list that cuts off what hangs over its edge: inside and a fifth smaller
        -- where the list leaves it no room, with half a pixel let pass, or the share of the
        -- icon the window allows (options.clipCutAllowed). `room` is what the list leaves to
        -- the left of the slot; the star overhangs its corner by 6.
        do
            local function WidthIn(room, cutAllowed)
                rawset(world.client.env, "CaerdonWardrobeConfig", H.DeepCopy(world.defaults))
                local list = world.client:NewFrame("Frame")
                rawset(list, "DoesClipChildren", function() return true end)
                rawset(list, "GetScaledRect", function() return 100, 100, 400, 400 end)
                local button = world.client:NewFrame("Button", nil, list)
                button:SetSize(37, 37)
                button.icon = button:CreateTexture()
                local options = { keepInsideWhenClipped = true, clipCutAllowed = cutAllowed }
                local item = DrawnItem()
                core:SetupCaerdonButton(button, item, world.feature, nil, options)
                local overlay = core:GetCaerdonButton(button)
                rawset(overlay, "GetScaledRect", function() return 100 + room, 200, 37, 37 end)
                rawset(overlay, "GetEffectiveScale", function() return 1 end)
                core:SetItemButtonStatus(button, item, world.feature, nil, options, "own", nil, nil, nil, nil)
                -- The pass that measures the room comes a moment after the draw.
                world.client:Tick(4)
                return overlay.mogStatus:GetWidth(), core:GetClipNote(button), select(3, core:GetAskedOf(button))
            end
            Equal(WidthIn(8), 20, "clip: an icon with room to hang over its corner is drawn at its size")
            Equal(WidthIn(4), 16, "clip: one that would be cut off is drawn inside, a fifth smaller")
            Equal(WidthIn(4, 0.15), 20, "clip: where the window lets that much be cut off, it hangs over its corner")
            Equal(WidthIn(1, 0.15), 16, "clip: and is drawn inside where more would be cut off")
            Equal(WidthIn(5.6), 20, "clip: half a pixel cut off is let pass without a word of the window's")
            -- The export's line on it: the decision's own numbers, and what the least room was seen on.
            local _, inside, asked = WidthIn(4)
            Check(type(inside) == "string" and inside:find("TOPLEFT, 20.00 across and drawn 16.00, over the slot's edge by 6.00 of which 0.50 may be cut off; cut off by a Frame 1 above its button", 1, true) ~= nil,
                "clip note: the icon's size, how far it hangs over and what cuts it off (" .. tostring(inside) .. ")")
            Check(type(inside) == "string" and inside:find("which moves it inside; room now 4.00 left and 359.00 right (slot 37.00 wide, list 400.00 wide, scale 1.000); least room left 4.00 (0 s ago, slot 37.00 wide, list 400.00 wide, scale 1.000); least room right 359.00", 1, true) ~= nil,
                "clip note: the decision, the room now and the least room with what it was seen on (" .. tostring(inside) .. ")")
            local _, over = WidthIn(4, 0.15)
            Check(type(over) == "string" and over:find("of which 3.00 may be cut off", 1, true) ~= nil and
                over:find("which leaves it over the corner", 1, true) ~= nil,
                "clip note: with the window's allowance it says so (" .. tostring(over) .. ")")
            Equal(asked, nil, "clip note: none for a button no window asked for")
            do
                local plainButton = world.client:NewFrame("Button")
                plainButton:SetSize(37, 37)
                plainButton.icon = plainButton:CreateTexture()
                local item = DrawnItem()
                core:SetupCaerdonButton(plainButton, item, world.feature, nil, {})
                core:SetItemButtonStatus(plainButton, item, world.feature, nil, {}, "own", nil, nil, nil, nil)
                Equal(core:GetClipNote(plainButton), nil, "clip note: none where the window does not ask for clip-aware placement")
                -- Whose alpha the icon has: this addon's own, another's call, or neither's.
                local icon = core:GetCaerdonButton(plainButton).mogStatus
                local own = core:GetRequestNote(plainButton, world.feature)
                Check(own:find("; this addon last set its alpha to 1.00, ", 1, true) ~= nil and
                    own:find("; others set it 0 times; no fade of Daylight UI's on it", 1, true) ~= nil,
                    "alpha: after a draw the icon's alpha is this addon's (" .. tostring(own) .. ")")
                icon:SetAlpha(0)
                local other = core:GetRequestNote(plainButton, world.feature)
                Check(other:find("alpha 0.00; the client's silent changes of an alpha put back on this button: 0; this addon last set its alpha to 1.00, ", 1, true) ~= nil and
                    other:find("; others set it 1 times, last to 0.00, ", 1, true) ~= nil,
                    "alpha: a call of another's is counted, and this addon's own stays what it was (" .. tostring(other) .. ")")
                Check(other:find("; its last changes, oldest first: ", 1, true) ~= nil and
                    other:find(" s ago alpha: the icon was made 0.00 | ", 1, true) ~= nil and
                    other:find(" s ago alpha: drawn 1.00 | ", 1, true) ~= nil and
                    other:find(" s ago alpha by another's call 0.00", 1, true) ~= nil,
                    "alpha: the icon's last changes are listed with their causes, oldest first (" .. tostring(other) .. ")")
                core:SetItemButtonMogStatusFilter(plainButton, true)
                Check(core:GetRequestNote(plainButton, world.feature):find("; this addon last set its alpha to 0.30, ", 1, true) ~= nil,
                    "alpha: a dimmed icon's is this addon's too")
                -- An alpha the client changes without a call (a window's own fade-in ending) is
                -- put back for a while after a draw, on the icon and on the button's other parts.
                do
                    local watched = world.client:NewFrame("Button")
                    watched:SetSize(37, 37)
                    watched.icon = watched:CreateTexture()
                    local watchedItem = DrawnItem()
                    core:SetupCaerdonButton(watched, watchedItem, world.feature, nil, {})
                    core:SetItemButtonStatus(watched, watchedItem, world.feature, nil, {}, "own", nil, nil, nil, nil)
                    core:WatchDrawnAlphas(watched)
                    local overlay = core:GetCaerdonButton(watched)
                    local drawnIcon = overlay.mogStatus
                    Equal(drawnIcon:GetAlpha(), 1, "alpha watch: (drawn at 1)")
                    world.Value(drawnIcon).alpha = 0
                    world.Value(drawnIcon.mogStatusBackground).alpha = 0
                    world.client:Tick(1)
                    Equal(drawnIcon:GetAlpha(), 1, "alpha watch: an icon's alpha that changed with no call is put back")
                    Equal(drawnIcon.mogStatusBackground:GetAlpha(), 1, "alpha watch: its background's too")
                    Check(core:GetRequestNote(watched, world.feature):find("put back on this button: 2;", 1, true) ~= nil and
                        core:GetRequestNote(watched, world.feature):find("alpha: put back, the client had made it 0.00 without a call: 1.00", 1, true) ~= nil,
                        "alpha watch: the export says so (" .. tostring(core:GetRequestNote(watched, world.feature)) .. ")")
                    drawnIcon:SetAlpha(0.6)
                    world.client:Tick(1)
                    Equal(drawnIcon:GetAlpha(), 0.6, "alpha watch: an alpha a call gave it stands")
                    core:SetItemButtonStatus(watched)
                    world.client:Tick(1)
                    Equal(drawnIcon:GetAlpha(), 0, "alpha watch: a cleared icon stays cleared")
                    core:SetItemButtonStatus(watched, watchedItem, world.feature, nil, {}, "own", nil, nil, nil, nil)
                    core:WatchDrawnAlphas(watched)
                    -- The watch is over a second after the draw.
                    world.client:Tick(30)
                    world.Value(drawnIcon).alpha = 0
                    world.client:Tick(2)
                    Equal(drawnIcon:GetAlpha(), 0, "alpha watch: it ends a second after the draw")
                    world.Value(drawnIcon).alpha = 1
                end
                -- The same for a button drawn by the queue, as a host addon's slot is: asked for
                -- with nothing, with its item, shown by the host, and drawn some frames later.
                do
                    local slot = world.client:NewFrame("Button")
                    slot:SetSize(37, 37)
                    slot.icon = slot:CreateTexture()
                    local function SlotItem()
                        local item = world.client.env.CaerdonItem:CreateFromBagAndSlot(0, 7)
                        function item:GetCaerdonItemType() return "Miscellaneous" end
                        function item:IsItemEmpty() return false end
                        function item:IsItemDataCached() return true end
                        function item:GetItemID() return 3173 end
                        function item:GetCaerdonStatus() return true, "quest", nil, {}, nil end
                        return item
                    end
                    local hostOptions = { fixedStatusPosition = true, statusProminentSize = 16 }
                    core:UpdateButton(slot, nil, world.feature, nil, hostOptions)
                    core:UpdateButton(slot, SlotItem(), world.feature, { bag = 0, slot = 7 }, hostOptions)
                    local slotIcon = core:GetCaerdonButton(slot).mogStatus
                    slotIcon:SetShown(true)
                    world.client:Tick(3)
                    Equal(slotIcon:GetAlpha(), 1, "alpha watch, queued: (the slot's icon is drawn)")
                    -- The window's fade-in ends: the icon has the alpha of before its draw again.
                    world.Value(slotIcon).alpha = 0
                    world.client:Tick(1)
                    Equal(slotIcon:GetAlpha(), 1, "alpha watch, queued: a drawn slot's icon is put back when the client changes it")
                    NoErrors(world, "the alpha watch")
                end
            end
            -- A row that is cleared before the pass has come: a clear lays the overlay over the
            -- whole row, which has no room beside it, and that must not be taken for the list's.
            do
                rawset(world.client.env, "CaerdonWardrobeConfig", H.DeepCopy(world.defaults))
                local list = world.client:NewFrame("Frame")
                rawset(list, "DoesClipChildren", function() return true end)
                rawset(list, "GetScaledRect", function() return 100, 100, 400, 400 end)
                local row = world.client:NewFrame("Button", nil, list)
                row:SetSize(400, 37)
                row.icon = row:CreateTexture()
                local options = { keepInsideWhenClipped = true, relativeFrame = row.icon }
                local item = DrawnItem()
                core:SetupCaerdonButton(row, item, world.feature, nil, options)
                local overlay = core:GetCaerdonButton(row)
                local onIcon = true
                rawset(overlay, "GetScaledRect", function()
                    if onIcon then
                        return 108, 200, 37, 37
                    end
                    return 100, 200, 400, 37
                end)
                rawset(overlay, "GetEffectiveScale", function() return 1 end)
                core:SetItemButtonStatus(row, item, world.feature, nil, options, "own", nil, nil, nil, nil)
                overlay.caerdonHasUpgradeBadge = true
                core:SetItemButtonStatus(row)
                Equal(select(4, core:GetDrawnParts(row)), false, "upgrade on it: none on a button that was cleared")
                onIcon = false
                world.client:Tick(4)
                onIcon = true
                core:SetItemButtonStatus(row, item, world.feature, nil, options, "own", nil, nil, nil, nil)
                world.client:Tick(4)
                Equal(overlay.mogStatus:GetWidth(), 20, "clip: a row cleared before it was measured is not measured as the clear left it")
                local note = core:GetClipNote(row)
                Check(type(note) == "string" and note:find("least room left 8.00 (", 1, true) ~= nil,
                    "clip: and the list's least room is the icon's, measured at the next draw (" .. tostring(note) .. ")")
            end
            NoErrors(world, "the clip decision")
        end

        local RING = "Interface\\HUD\\UIUnitFrameBoss2x"
        local plain = results["plain"]
        Equal(plain.own.texture, "Interface\\Store\\category-icon-featured", "drawn: own is the star")
        Equal(plain.own.width, 20, "drawn: at the full size")
        Equal(plain.own.playing, true, "drawn: and it moves")
        Equal(plain.sellable.texture, "Interface\\Store\\category-icon-bag", "drawn: sellable is the bag")
        Equal(plain.sellable.width, 16, "drawn: as a minor icon")
        Equal(plain.sellable.alpha, 0.9, "drawn: a little see-through")
        Equal(plain.sellable.playing, false, "drawn: and still")
        Equal(plain.upgrade.texture, "Interface\\Buttons\\JumpUpArrow", "drawn: an upgrade is the arrow")
        Equal(plain.upgrade.background, RING, "drawn: on its ring")
        Equal(plain.notAStatus.hasIcon, false, "drawn: a status the drawing does not know leaves no icon")
        Equal(plain.own.gain, nil, "drawn: no level gain without one")

        local upgrade = results["upgrade"]
        Equal(upgrade.upgrade.gain, "+5", "gain: the upgrade shows its level gain")
        Equal(upgrade.upgrade.hasGain, true, "gain: and says so")
        Equal(upgrade.upgrade.badge, false, "gain: with no badge on the arrow itself")
        -- Whether an upgrade is on the button in any form, for a host that shows an arrow of
        -- its own in the slot (GetDrawnParts' fourth value).
        Equal(plain.upgrade.hasUpgrade, true, "upgrade on it: the arrow as the icon")
        Equal(plain.own.hasUpgrade, false, "upgrade on it: not a star")
        Equal(plain.sellable.hasUpgrade, false, "upgrade on it: nor the bag")
        Equal(upgrade.own.hasUpgrade, true, "upgrade on it: the arrow as the badge on another icon")
        Equal(upgrade.waiting.hasUpgrade, false, "upgrade on it: not while its verdict is waited for")
        Equal(upgrade.own.badge, true, "badge: a look to learn that is also an upgrade carries the arrow as a badge")
        Equal(upgrade.own.texture, "Interface\\Store\\category-icon-featured", "badge: on the star")
        Equal(upgrade.own.gain, "+5", "badge: with the level gain")
        Equal(upgrade.notAStatus.texture, "Interface\\Buttons\\JumpUpArrow", "badge: where there is no icon to carry it, the arrow is the icon")
        Equal(upgrade.own.text, "|cFF00FF00BoE|r", "text: the binding text beside it")
        Equal(upgrade.own.hasText, true, "text: and says so")
        Equal(upgrade.waiting.badge, false, "badge: none on the waiting icon")
        Equal(results["level gain switched off"].upgrade.gain, nil, "gain: none with the setting off, which is the default")
        Equal(results["level gain switched off"].own.badge, true, "gain: the badge does not depend on it")

        local equal = results["equal level"]
        Equal(equal.collected.texture, "Interface\\PaperDollInfoFrame\\StatSortArrows", "equal: a tie with the worn piece shows the balance")
        Equal(results["equal level, red text"].collected.hasIcon, false, "equal: not for a piece the toon cannot wear now")
        Equal(plain.collected.hasIcon, false, "equal: and not without the setting")
        Equal(results["gear set as icon"].collected.texture, "Interface\\Store\\category-icon-clothes", "sets: a set piece can show the clothes icon")
        Equal(results["gear set"].collected.text, "|cFFFFFFFFAlpha|r", "sets: or the set's name")

        -- A set's piece that is better than what is worn. The arrow on such pieces is a setting.
        local CLOTHES, ARROW = "Interface\\Store\\category-icon-clothes", "Interface\\Buttons\\JumpUpArrow"
        local named, withIcon = results["gear set, upgrade"], results["gear set as icon, upgrade"]
        Equal(named.upgrade.texture, ARROW, "sets: a set piece that is an upgrade gets the arrow")
        Equal(named.upgrade.gain, "+5", "sets: with the level gain")
        Equal(named.upgrade.text, "|cFFFFFFFFAlpha|r", "sets: beside the set's name")
        Equal(withIcon.upgrade.texture, CLOTHES, "sets: with the set's icon on, the piece keeps that icon")
        Equal(withIcon.upgrade.badge, true, "sets: and the arrow is the badge on it")
        Equal(withIcon.upgrade.gain, "+5", "sets: with the level gain")
        Equal(withIcon.upgradeLowSkill.texture, CLOTHES, "sets: the same below the piece's level")
        Equal(withIcon.upgradeLowSkill.badge, true, "sets: badge and all")
        Equal(results["gear set as icon"].collected.badge, false, "sets: no badge on a set piece that is no upgrade")
        local namedOff = results["gear set, upgrade, no arrow on sets"]
        local iconOff = results["gear set as icon, upgrade, no arrow on sets"]
        Equal(namedOff.upgrade.hasIcon, false, "sets, arrow off: a set piece is never drawn as an upgrade")
        Equal(namedOff.upgrade.hasUpgrade, false, "sets, arrow off: so no upgrade is on it, whatever its level gain")
        Equal(withIcon.upgrade.hasUpgrade, true, "sets: the badge on the set's icon is an upgrade on it")
        Equal(withIcon.upgradeLowSkill.hasUpgrade, true, "sets: the badge of an upgrade to come too")
        Equal(iconOff.upgrade.hasUpgrade, false, "sets, arrow off: nor on the set's icon without the badge")
        Equal(namedOff.upgrade.gain, "+5", "sets, arrow off: its level gain is")
        Equal(namedOff.own.badge, false, "sets, arrow off: and no other icon of it carries the badge")
        Equal(iconOff.upgrade.texture, CLOTHES, "sets, arrow off: the set's icon stays on a piece that is an upgrade")
        Equal(iconOff.upgrade.badge, false, "sets, arrow off: without the badge")
        Equal(iconOff.upgrade.gain, "+5", "sets, arrow off: with the level gain")
        local otherScale = results["gear set, other spec's scale"]
        local otherScaleIcon = results["gear set as icon, other spec's scale"]
        Equal(otherScale.upgrade.hasIcon, false, "sets, other spec: an upgrade for another spec's scale alone gets no arrow on a set piece")
        Equal(otherScale.own.badge, false, "sets, other spec: and no badge on another icon of it")
        Equal(otherScaleIcon.upgrade.texture, CLOTHES, "sets, other spec: with the set's icon on, that icon")
        Equal(otherScaleIcon.upgrade.badge, false, "sets, other spec: without the badge")
        Equal(results["gear set as icon, other loot spec"].upgrade.badge, false, "sets, other spec: nor for another loot spec's gear")
        Equal(results["off-tree"].upgrade.texture, ARROW, "sets, other spec: a piece of no set keeps that arrow")
        Equal(results["off-tree"].upgradeLowSkill.texture, "Interface\\WorldMap\\Gear_64Grey",
            "sets, other spec: and the mark of an upgrade to come where its level is not reached")

        -- A button for the upgrade alone: the arrow under every status where the piece is an
        -- upgrade, with its gain; nothing where it is none, but under the two statuses that
        -- are the upgrade; and a gain alone where the arrow is not earned.
        local alone, none, gainAlone = results["the upgrade alone"], results["the upgrade alone, where there is none"],
            results["the upgrade alone, a gain without the arrow"]
        for _, status in ipairs(STATUSES) do
            if status ~= "waiting" then
                -- Under the status of an upgrade to come it is that status that is drawn.
                local mark = status == "upgradeLowSkill" and "Interface\\WorldMap\\Gear_64Grey" or ARROW
                Check(alone[status].texture == mark and alone[status].gain == "+5" and alone[status].badge == false,
                    "alone: the arrow and its gain, and no badge, as " .. status .. " (" .. tostring(alone[status].texture) .. ")")
                -- An upgrade's arrow stands still, also under a status whose own icon moves.
                Equal(alone[status].playing, false, "alone: the arrow does not move, as " .. status)
                Equal(none[status].playing, false, "alone: nor does a button with nothing on it, as " .. status)
            end
            if status ~= "upgrade" and status ~= "upgradeLowSkill" then
                Check(none[status].hasIcon == false and none[status].gain == nil, "alone: nothing where the piece is no upgrade, as " .. status)
                Check(gainAlone[status].hasIcon == false and gainAlone[status].gain == "+3",
                    "alone: a gain without the arrow where the arrow is not earned, as " .. status)
            end
        end
        Equal(alone.waiting.hasIcon, false, "alone: no hourglass while the piece is waited for")

        local gainOnly = results["gain without the arrow"]
        Equal(gainOnly.collected.gain, "+3", "gain: a piece that is no upgrade shows a level gain it carries")
        Equal(gainOnly.collected.hasIcon, false, "gain: with no arrow")
        Equal(gainOnly.collected.badge, false, "gain: and no badge")

        -- Gear for another loot spec. What the played spec's scale calls an upgrade is one for
        -- what is worn: drawn whatever the setting says, in the other spec's red. What only its
        -- item level makes one is for another spec: by the setting.
        local RED, YELLOW = "1.00 0.35 0.35", "1.00 1.00 0.00"

        -- An upgrade to come has the mark the addon has for "not yet", the grey gear of the
        -- lowSkill status, in the arrow's place: with no ring, uncoloured and still, as the
        -- icon, as the badge on a look to learn, and alone in a list's column. One for now, of
        -- the same piece, has Pawn's yellow arrow on the upgrade's own ring.
        local GEAR, CYAN = "Interface\\WorldMap\\Gear_64Grey", "0.00 1.00 1.00"
        local function NoTexture(value) return value == nil or value == "" end
        local toCome, toComeAlone = results["an upgrade to come"], results["an upgrade to come, alone"]
        Check(toCome.upgradeLowSkill.texture == GEAR and NoTexture(toCome.upgradeLowSkill.background),
            "to come: the gear, with no ring (" .. tostring(toCome.upgradeLowSkill.texture) .. " on " ..
            tostring(toCome.upgradeLowSkill.background) .. ")")
        Equal(toCome.upgradeLowSkill.texture, plain.lowSkill.texture, "to come: the same mark as a look for later has")
        Equal(toCome.upgradeLowSkill.width, plain.lowSkill.width, "to come: at the same size")
        Equal(toCome.upgradeLowSkill.colour, plain.lowSkill.colour, "to come: and in no colour of an arrow's")
        Equal(toCome.upgradeLowSkill.playing, false, "to come: and still")
        Equal(toCome.upgradeLowSkill.gain, "+5", "to come: with its gain")
        Check(toCome.upgrade.texture == ARROW and toCome.upgrade.colour == YELLOW and toCome.upgrade.ringColour == CYAN,
            "to come: the same piece as an upgrade for now has Pawn's yellow arrow on the upgrade's ring (" ..
            tostring(toCome.upgrade.colour) .. " on " .. tostring(toCome.upgrade.ringColour) .. ")")
        Check(toCome.own.badge == true and toCome.own.badgeTexture == GEAR and NoTexture(toCome.own.ringTexture) and
            toCome.own.badgeColour == "1.00 1.00 1.00", "to come: on a look to learn the badge is the gear, with no ring (" ..
            tostring(toCome.own.badgeTexture) .. ", " .. tostring(toCome.own.ringTexture) .. ", " .. tostring(toCome.own.badgeColour) .. ")")
        Equal(toCome.own.playing, true, "to come: the look's own icon still moves")
        for _, status in ipairs({ "own", "other", "collected", "sellable", "upgradeLowSkill" }) do
            Check(toComeAlone[status].texture == GEAR and NoTexture(toComeAlone[status].background) and
                toComeAlone[status].badge == false and toComeAlone[status].gain == "+5",
                "to come, alone: the gear and its gain, as " .. status .. " (" .. tostring(toComeAlone[status].texture) .. ")")
            Equal(toComeAlone[status].width, plain.lowSkill.width, "to come, alone: at the mark's own size, as " .. status)
            Equal(toComeAlone[status].playing, false, "to come, alone: and still, as " .. status)
        end
        -- A button that had the badge of an upgrade for now and then has one of an upgrade to
        -- come: the ring and the arrow's colour of the first are gone.
        local reused = results["a badge for now, then one to come"]
        Check(reused.own.badgeTexture == ARROW and reused.own.ringTexture == "Interface\\HUD\\UIUnitFrameBoss2x" and
            reused.own.badgeColour == YELLOW, "to come: a button's badge for now is the yellow arrow in its ring")
        Check(reused.ownPlus.badgeTexture == GEAR and NoTexture(reused.ownPlus.ringTexture) and
            reused.ownPlus.badgeColour == "1.00 1.00 1.00",
            "to come: the same button's badge to come is the gear alone, with no ring and no colour left over (" ..
            tostring(reused.ownPlus.badgeTexture) .. ", " .. tostring(reused.ownPlus.ringTexture) .. ", " ..
            tostring(reused.ownPlus.badgeColour) .. ")")
        -- The badge of an upgrade for now is the arrow in its ring.
        Check(results["upgrade"].own.badge == true and results["upgrade"].own.badgeTexture == ARROW and
            results["upgrade"].own.ringTexture == "Interface\\HUD\\UIUnitFrameBoss2x" and
            results["upgrade"].own.badgeRingColour == CYAN,
            "to come: the badge of an upgrade for now is the arrow in the upgrade's ring (" ..
            tostring(results["upgrade"].own.badgeTexture) .. ")")
        local otherShown, otherAlways = results["other spec"], results["other spec, setting off"]
        Equal(otherShown.upgrade.texture, ARROW, "loot spec: with the setting on the piece has the arrow")
        Equal(otherShown.upgrade.gain, "+2", "loot spec: and its level gain")
        Equal(otherShown.own.badge, true, "loot spec: or the badge on another icon")
        Equal(otherShown.upgrade.colour, RED, "loot spec: in red")
        Equal(otherAlways.upgrade.texture, ARROW, "loot spec: with the setting off too, where the played spec's scale calls it an upgrade")
        Equal(otherAlways.upgrade.gain, "+2", "loot spec: with its level gain")
        Equal(otherAlways.upgrade.colour, RED, "loot spec: in red there too, not Pawn's yellow")
        Equal(otherAlways.own.badge, true, "loot spec: and the badge on another icon")
        Equal(otherAlways.own.badgeColour, RED, "loot spec: red as well")
        -- Under every status it is drawn as it is with the setting on.
        for _, status in ipairs(STATUSES) do
            local on, off = otherShown[status], otherAlways[status]
            if on and off then
                Check(on.texture == off.texture and on.badge == off.badge and on.gain == off.gain and
                    on.colour == off.colour and on.badgeColour == off.badgeColour and on.hasIcon == off.hasIcon,
                    "loot spec: drawn with the setting off as with it on, as " .. status)
            end
        end
        Equal(results["pawn"].upgrade.colour, YELLOW, "loot spec: an upgrade of Pawn's for the spec's own gear stays yellow")
        local otherLevel, otherHidden = results["other spec by item level"], results["other spec by item level, not shown"]
        Equal(otherLevel.upgrade.texture, ARROW, "loot spec: an upgrade by item level alone has the arrow with the setting on")
        Equal(otherLevel.upgrade.colour, RED, "loot spec: in red")
        Equal(otherHidden.upgrade.hasIcon, false, "loot spec: with it off, no arrow")
        Equal(otherHidden.upgrade.gain, nil, "loot spec: no level gain")
        Equal(otherHidden.own.badge, false, "loot spec: and no badge")
        local treeHidden = results["off-tree, not shown"]
        Equal(treeHidden.upgradeLowSkill.hasIcon, false, "other spec: the same for an upgrade only another spec's scale sees")
        Equal(treeHidden.upgradeLowSkill.gain, nil, "other spec: with no level gain")
        Equal(otherHidden.own.texture, "Interface\\Store\\category-icon-featured", "loot spec: the look to learn keeps its own icon")

        local off = results["icons switched off"]
        Equal(off.own.hasIcon, false, "rules: a window that shows no learnable icon gets none")
        Equal(off.sellable.hasIcon, false, "rules: nor a sell icon")
        Equal(off.upgrade.hasIcon, false, "rules: nor an upgrade arrow")
        Equal(off.own.badge, false, "rules: nor its badge")
        Equal(off.own.gain, nil, "rules: nor a level gain")
        Equal(off.own.text, "|cFF00FF00BoE|r", "rules: its text stays")
        -- The grey gear is the star's stand-in for something to learn later: drawn where the
        -- star is, and not where a window shows no learnable icon.
        Equal(results["plain"].lowSkill.texture, "Interface\\WorldMap\\Gear_64Grey", "rules: the gear of something to learn later, where the star is shown")
        Equal(results["plain"].lowSkillPlus.hasIcon, true, "rules: and its green form")
        Equal(off.lowSkill.hasIcon, false, "rules: no gear where a window shows no learnable icon")
        Equal(off.lowSkillPlus.hasIcon, false, "rules: nor its green form")
        Equal(results["look at the Catalyst, icons switched off"].lowSkill.hasIcon, false, "rules: with the star's icon alone switched off too")
        Equal(results["text switched off"].own.text, "", "rules: text switched off is no text")
        Equal(results["text switched off"].own.hasText, false, "rules: and says so")
        Equal(results["no window"].own.hasIcon, false, "rules: a draw with no window has no rules to show an icon by")
        local standIn = results["learnable icons off"].own
        Equal(standIn.texture, "Interface\\Buttons\\JumpUpArrow", "rules: an upgrade whose learnable icon is off is drawn as the upgrade")
        Equal(standIn.badge, false, "rules: with no badge, the arrow being the icon")
        Equal(standIn.width, plain.upgrade.width, "rules: at the upgrade arrow's size, not the star's")
        Equal(standIn.gain, "+5", "rules: and with its level gain")
        Equal(standIn.playing, false, "rules: and still, as an upgrade is, though a look to learn moves")
        Equal(results["in the bags"].auction.hasIcon, true, "rules: the auction icon shows in the bags")
        Equal(plain.auction.hasIcon, true, "rules: elsewhere an auction status falls back to the sell icon")
        Equal(plain.auction.texture, "Interface\\Store\\category-icon-bag", "rules: which is the bag")

        -- A weapon to train its skill with: the swords, as a minor icon, where the sell
        -- icon is shown. The mocked client has no atlas, so it is the file here.
        Equal(plain.train.texture, "Interface\\CharacterFrame\\UI-StateIcon", "train: the swords")
        -- In the store's gold ring, which lies over the mark as it does in the store, with
        -- a dark disc under the mark as the sell icon's bag has. The mocked client has no
        -- atlas, so the ring is its file here.
        local function Near(got, wanted, label)
            Check(math.abs(got - wanted) < 0.001, label .. ": expected " .. tostring(wanted) .. ", got " .. tostring(got))
        end
        -- The disc is the ring of what cannot be looted, whose inside is dark: 0.95 of the
        -- gold ring, where its own line is under the gold, and with nothing that cuts it.
        local STORE_RING, DISC = "Interface\\Store\\Shop", "Interface\\HUD\\UIUnitFrameBoss2x"
        -- The ring from gold edge to gold edge is 0.9 of a minor icon's size, as the bag's is
        -- (29 of the 32 px its icon is cut to), and 0.76 of its own texture.
        local RING_SIZE = plain.sellable.width * 0.9
        local DISC_SIZE = RING_SIZE * 0.95
        -- markShift: how far the ring's middle is from the mark's, as a share of the ring.
        local function InRing(drawn, label, markShift)
            Check(drawn.ringOver ~= nil, label .. ": the gold ring is on the button")
            if not drawn.ringOver then
                return
            end
            Equal(drawn.ringOver.texture, STORE_RING, label .. ": the store's ring")
            Equal(drawn.ringOver.cut, "0.291 0.436 0.480 0.770", label .. ": the ring's cut of that file")
            Equal(drawn.ringOver.over, true, label .. ": over the mark, not under it")
            Equal(drawn.ringOver.on, "background", label .. ": placed against what is under the mark")
            Near(drawn.ringOver.width, RING_SIZE / 0.76, label .. ": its texture as large as makes the ring that size")
            Equal(drawn.ringOver.alpha, drawn.alpha, label .. ": as faint as the mark")
            Equal(drawn.background, DISC, label .. ": a dark disc under the mark")
            Equal(drawn.ringColour, plain.otherNoLoot.ringColour, label .. ": which is not tinted")
            Near(drawn.backgroundWidth, DISC_SIZE, label .. ": its own line under the gold of the ring")
            Equal(drawn.discCut, false, label .. ": and nothing cuts it, it is round itself")
            -- The disc's circle is not in the middle of its texture: the texture is moved,
            -- and the ring is around the circle.
            Near(drawn.ringOver.x, DISC_SIZE * 0.015, label .. ": the ring around the disc's circle")
            Near(drawn.ringOver.y, DISC_SIZE * 0.015, label .. ": both ways")
            Near(drawn.ringX + drawn.ringOver.x, RING_SIZE * (markShift or 0), label .. ": the ring's middle against the mark's")
            Near(drawn.ringY + drawn.ringOver.y, 0, label .. ": and not above or below it")
            -- The ring clips what stands in it, around its own middle, under its gold.
            Equal(drawn.round, true, label .. ": the mark is cut by the ring")
            Equal(drawn.cutOn, "ring", label .. ": around the ring's middle")
            Near(drawn.cutWidth or 0, RING_SIZE * 0.88, label .. ": under the gold, which begins at 0.75 of the ring")
            Near(drawn.width * drawn.roundShare, RING_SIZE * 0.88, label .. ": which is the share the mark keeps")
        end
        local function NoRing(drawn, label)
            Equal(drawn.ringOver, nil, label)
        end
        InRing(plain.train, "train", -0.007)
        -- The ring clips what stands in it: the swords are larger than fits the circle with
        -- their tips and hilts, and are cut to the ring's hole around the ring's middle.
        Near(plain.train.width, RING_SIZE * 0.76, "train: the swords inside it, larger than fits with their corners")
        Equal(plain.other.round, false, "train: and the next icon is not cut")
        NoRing(plain.other, "train: nor has it the ring")
        Equal(off.train.round, false, "train: nor is anything where a window shows no sell icon")
        NoRing(off.train, "train: no ring there either")
        -- The swords are not quite in the middle of their picture: the ring is moved against
        -- them by a share of its size. The ring itself is in the middle of its texture.
        Near(plain.sellable.ringX, 0, "ring: an icon without one has its background where it was")
        NoRing(plain.sellable, "ring: and no gold ring over it")
        NoRing(plain.otherNoLoot, "ring: nor has what cannot be looted, whose ring is its background")
        NoRing(plain.upgrade, "ring: nor an arrow")
        Near(plain.otherNoLoot.ringX, -0.5, "ring: and what cannot be looted its own nudge")
        -- The coins stand in the same ring; the envelope, a square with a frame of its own,
        -- in none.
        local inBags = results["in the bags"]
        Equal(plain.send.background, "", "send: the envelope has no ring")
        Equal(plain.send.width, plain.sellable.width, "send: and a minor icon's size")
        for _, status in ipairs({ "auction", "auctionGoods" }) do
            InRing(inBags[status], status)
            Near(inBags[status].width, RING_SIZE * 0.86, status .. ": the coins inside it, whose picture is the smaller part of its texture")
        end
        NoRing(plain.send, "send: nor the gold ring over it")
        NoRing(plain.auction, "auction: no gold ring where it falls back to the sell icon")
        NoRing(plain.auctionGoods, "auctionGoods: no gold ring where it is not shown")
        Equal(plain.auction.background, "", "auction: no ring where it falls back to the sell icon")
        Equal(plain.auction.width, plain.sellable.width, "auction: which has its own size")
        Equal(plain.auctionGoods.background, "", "auctionGoods: no ring where it is not shown")
        -- The quest's small mark is the coins alone, as before.
        Equal(plain.quest.backgroundWidth, plain.sellable.width, "ring: an icon without one is sized as before")
        Equal(off.train.background, "", "train: no ring either where a window shows no sell icon")
        Equal(plain.train.playing, false, "train: and still")
        Equal(plain.train.badge, false, "train: with nothing on it")
        Equal(off.train.hasIcon, false, "train: not where a window shows no sell icon")
        -- An ingredient kept for a recipe: its profession's icon, as a minor icon and still,
        -- only on what the toon holds and where the player asked for it.
        local kept = results["an ingredient kept for a recipe"]
        Equal(kept.ingredient.texture, 134400, "ingredient: the profession's icon")
        Equal(kept.ingredient.hasIcon, true, "ingredient: which is an icon on the button")
        -- The disc is under a profession's icon too: an icon that fills the ring still leaves
        -- pixels of it open. The icon's sides are under the gold all around.
        InRing(kept.ingredient, "ingredient")
        Near(kept.ingredient.width, RING_SIZE * 0.82, "ingredient: the profession's icon reaches under the gold on every side")
        Near(kept.sellable.ringX, 0, "ingredient: and no other status's background with it")
        NoRing(kept.sellable, "ingredient: nor the gold ring on another status of such a button")
        NoRing(plain.ingredient, "ingredient: no gold ring where there is no mark")
        Equal(kept.sellable.round, false, "ingredient: no other status of such a button is cut round")
        Equal(plain.ingredient.background, "", "ingredient: no ring where there is no mark")
        Equal(plain.ingredient.round, false, "ingredient: and nothing cut")
        Equal(kept.ingredient.alpha, kept.sellable.alpha, "ingredient: as faint as the sell icon")
        Equal(kept.ingredient.playing, false, "ingredient: and still")
        Equal(kept.ingredient.badge, false, "ingredient: with nothing on it")
        Equal(kept.sellable.texture, plain.sellable.texture, "ingredient: another status of such an item has its own icon")
        Equal(plain.ingredient.hasIcon, false, "ingredient: nothing with the mark switched off and no icon handed over")
        Equal(results["an ingredient kept for a recipe, not held"].ingredient.hasIcon, false,
            "ingredient: not on what the toon does not hold")
        Equal(results["an ingredient kept for a recipe, the mark switched off"].ingredient.hasIcon, false,
            "ingredient: not with the mark switched off")
        Equal(results["an ingredient kept for a recipe, no icon for its profession"].ingredient.hasIcon, false,
            "ingredient: and not where the client names no icon for the profession")
        -- The cut is taken off again by the next draw of the button, and a ring icon's own cut
        -- (a window with a light background) is the share it was.
        do
            local config = H.DeepCopy(world.defaults)
            config.Icon.ShowKeptIngredients = true
            rawset(world.client.env, "CaerdonWardrobeConfig", config)
            world.hide = nil
            local button = world.client:NewFrame("Button")
            button:SetSize(37, 37)
            button.icon = button:CreateTexture()
            local held = DrawnItem({ inBags = true })
            local function Draw(status, options)
                core:SetupCaerdonButton(button, held, world.feature, nil, options)
                core:SetItemButtonStatus(button, held, world.feature, nil, options, status, nil, nil, nil, nil, 134400)
                world.client:Tick(3)
                local icon = core:GetCaerdonButton(button).mogStatus
                world.cutOnRing = icon.caerdonRingMaskOn == true and icon.caerdonMaskOnRing == true
                world.ringOver = world.RingOver(icon)
                world.disc = icon.mogStatusBackground:GetTexture()
                world.cutOn = icon.caerdonRingMaskOn == true and
                    ((world.Value(icon.caerdonRingMask).point or {})[2] == icon and "icon" or "ring") or nil
                return tostring(icon.caerdonRingMaskOn == true) .. " / " .. tostring(icon.caerdonMaskShare)
            end
            -- The gold ring over the mark comes and goes with the status, and so does the cut
            -- of what is under the mark; the ring goes where the background goes.
            Draw("train", {})
            Check(world.ringOver ~= nil and world.disc == DISC, "ring, then another: the swords have the ring and the disc")
            local ringed = core:GetCaerdonButton(button).mogStatus
            core:SetItemButtonMogStatusFilter(button, true)
            Equal((world.RingOver(ringed) or {}).alpha, 0.3, "ring, then another: dimmed with a filtered item's icon")
            core:SetItemButtonMogStatusFilter(button, false)
            Equal((world.RingOver(ringed) or {}).alpha, 0.9, "ring, then another: and back")
            ringed:Hide()
            ringed:GetScript("OnHide")(ringed)
            Equal(world.RingOver(ringed), nil, "ring, then another: off the screen with its icon")
            ringed:Show()
            ringed:GetScript("OnShow")(ringed)
            Check(world.RingOver(ringed) ~= nil, "ring, then another: and on it again")
            Equal((world.RingOver(ringed) or {}).alpha, 0.9, "ring, then another: as faint as it was")
            Draw("ingredient", {})
            Check(world.ringOver ~= nil and world.disc == DISC, "ring, then another: a profession's icon has both too")
            Draw("sellable", {})
            Check(world.ringOver == nil and world.disc == "", "ring, then another: the sell icon has neither")
            Draw("train", {})
            Check(world.ringOver ~= nil and world.disc == DISC, "ring, then another: and the swords have both again")
            Draw("upgrade", {})
            Check(world.ringOver == nil, "ring, then another: an arrow has no gold ring over it")
            Draw("train", {})
            core:ClearButton(button)
            Equal(world.RingOver(ringed), nil, "ring, then another: a cleared button has no ring")
            -- A button whose parts a host addon shows itself: the ring comes with the icon.
            do
                local hosted = world.client:NewFrame("Button")
                hosted:SetSize(37, 37)
                hosted.icon = hosted:CreateTexture()
                local hostOptions = { hostPlacesParts = true }
                core:SetupCaerdonButton(hosted, held, world.feature, nil, hostOptions)
                core:SetItemButtonStatus(hosted, held, world.feature, nil, hostOptions, "train")
                world.client:Tick(3)
                local hostedIcon = core:GetCaerdonButton(hosted).mogStatus
                Equal(world.RingOver(hostedIcon), nil, "ring, hosted: not on screen before the host shows the icon")
                hostedIcon:Show()
                hostedIcon:GetScript("OnShow")(hostedIcon)
                Check(world.RingOver(hostedIcon) ~= nil, "ring, hosted: on screen with the icon")
                Equal((world.RingOver(hostedIcon) or {}).alpha, 0.9, "ring, hosted: as faint as the icon")
                -- Nothing hides a part of such a button but its host, so the ring is taken
                -- off by name.
                core:ClearButton(hosted)
                Equal(world.RingOver(hostedIcon), nil, "ring, hosted: a cleared button has no ring")
            end
            -- A window that hands a frame over the button to lay the overlay on (one that is
            -- over art the button's own level is under) has the overlay a level over that
            -- frame, and the icon's other parts are in whatever frame the icon is in.
            do
                local slot = world.client:NewFrame("Button")
                slot:SetSize(37, 37)
                slot.icon = slot:CreateTexture()
                local above = world.client:NewFrame("Frame", nil, slot)
                above:SetFrameLevel(slot:GetFrameLevel() + 20)
                local raised = { relativeFrame = above }
                core:SetupCaerdonButton(slot, held, world.feature, nil, {})
                core:SetItemButtonStatus(slot, held, world.feature, nil, {}, "train")
                world.client:Tick(3)
                local overlay = core:GetCaerdonButton(slot)
                local slotIcon = overlay.mogStatus
                Equal(overlay:GetFrameLevel(), slot:GetFrameLevel() + 1, "raised: an overlay is a level over its button")
                -- The window keeps the icon in a frame of its own, under that art.
                local box = world.client:NewFrame("Frame", nil, slot)
                slotIcon:SetParent(box)
                core:SetItemButtonStatus(slot, held, world.feature, nil, {}, "train")
                world.client:Tick(3)
                Check(slotIcon.mogStatusBackground:GetParent() == box, "raised: the disc goes into the frame the icon is in")
                Check(slotIcon.mogStatusBackground.caerdonRingOver:GetParent() == box, "raised: and so does the ring")
                slotIcon:SetParent(overlay)
                core:SetupCaerdonButton(slot, held, world.feature, nil, raised)
                core:SetItemButtonStatus(slot, held, world.feature, nil, raised, "train")
                world.client:Tick(3)
                Equal(overlay:GetFrameLevel(), above:GetFrameLevel() + 1, "raised: laid on a frame over the button, a level over that")
                Check(slotIcon.mogStatusBackground:GetParent() == overlay, "raised: the disc is back in the overlay with the icon")
                Check(slotIcon.mogStatusBackground.caerdonRingOver:GetParent() == overlay, "raised: and the ring")
                core:SetItemButtonStatus(slot, held, world.feature, nil, {}, "train")
                world.client:Tick(3)
                Equal(overlay:GetFrameLevel(), slot:GetFrameLevel() + 1, "raised: and without it a level over the button again")
            end
            -- The one mask of a button is around the ring's middle for a mark the ring clips
            -- and around the icon's for a ring icon's own cut, whichever was drawn before.
            local CUT = tostring(0.88 / 0.82)
            Draw("train", {})
            Equal(world.cutOn, "ring", "train, then another: cut around the ring's middle")
            Draw("ingredient", {})
            Equal(world.cutOn, "ring", "train, then another: a profession's icon too")
            Draw("sellable", { roundStatusIcon = true })
            Equal(world.cutOn, "icon", "train, then another: a ring icon's cut around its own middle")
            Draw("train", {})
            Equal(world.cutOn, "ring", "train, then another: and back")
            Draw("sellable", {})
            Equal(Draw("ingredient", {}), "true / " .. CUT, "ingredient, then another: cut by the ring")
            Equal(Draw("sellable", {}), "false / nil", "ingredient, then another: the cut is taken off")
            Equal(Draw("sellable", { roundStatusIcon = true }), "true / nil", "ingredient, then another: a ring icon's cut is its own share")
            Equal(Draw("ingredient", { roundStatusIcon = true }), "true / " .. CUT, "ingredient, then another: and back")
            -- The ring's shift goes with the next draw as well, whatever that draws: an
            -- upgrade's ring is not from the table of icons.
            local drawn = core:GetCaerdonButton(button).mogStatus
            Draw("train", {})
            Check(drawn.caerdonBackgroundShift ~= nil, "train, then another: the ring is moved")
            Draw("upgrade", {})
            Equal(drawn.caerdonBackgroundShift, nil, "train, then another: an upgrade's ring is not")
            core:ClearButton(button)
        end

        -- A piece kept for a look it would gain says where it is taken.
        -- The mocked client has no atlas, so each mark is its plain texture here.
        local CATALYST, VENDOR = "Interface\\Buttons\\UI-RefreshButton", "Interface\\Icons\\Trade_BlackSmithing"
        Equal(plain.transform.texture, CATALYST, "looks: with no word of where, the Catalyst's mark as before")
        Equal(plain.transform.width, plain.sellable.width, "looks: as a minor icon")
        Equal(plain.transform.playing, false, "looks: and still")
        Equal(plain.transform.routeBadge, false, "looks: with nothing on it")
        local raised, both = results["look by raising"], results["look at the Catalyst and by raising"]
        Equal(raised.transform.texture, VENDOR, "looks: a piece that only has to be raised has the upgrade vendor's mark")
        Equal(raised.transform.width, plain.transform.width, "looks: at the Catalyst mark's size")
        Equal(raised.transform.routeBadge, false, "looks: with nothing on it")
        Equal(both.transform.texture, VENDOR, "looks: where both have a part, the vendor's mark is the icon")
        Equal(both.transform.routeBadge, true, "looks: and the Catalyst is the small mark on it")
        Equal(both.transform.badgeTexture, CATALYST, "looks: the Catalyst's mark, which reads at that size")
        Equal(both.transform.ringTexture, "", "looks: without the upgrade arrow's ring")
        Equal(both.transform.badge, false, "looks: and it is not taken for an upgrade's badge")
        Check(both.transform.badgeWidth > upgrade.own.badgeWidth, "looks: larger than the arrow, which sits inside a ring")
        Equal(both.own.routeBadge, false, "looks: no other status carries it")
        Equal(both.collected.badgeTexture, nil, "looks: and it is gone with the next draw")
        Equal(upgrade.own.badgeTexture, ARROW, "looks: an upgrade's badge is the arrow as it was")
        Equal(upgrade.own.ringTexture, RING, "looks: on its ring")
        Equal(upgrade.transform.badge, true, "looks: an upgrade's arrow comes first on the mark, were the two to meet")
        local met = results["look at the Catalyst and by raising, and an upgrade"].transform
        Equal(met.badge, true, "looks: were both to meet on one piece, the upgrade's arrow is the badge")
        Equal(met.routeBadge, false, "looks: and the Catalyst's mark is not drawn over it")
        Equal(met.badgeTexture, ARROW, "looks: the arrow")
        Equal(met.ringTexture, RING, "looks: on its ring")
        -- An upgrade keeps its arrow over the look's mark, and gives way to it where no arrow is drawn.
        Equal(raised.upgrade.texture, ARROW, "looks: an upgrade with a look to gain is drawn as the upgrade")
        Equal(raised.upgrade.routeBadge, false, "looks: with no mark of the look on the arrow")
        local noArrow = results["upgrade with a look to gain, arrows off"]
        Equal(noArrow.upgrade.texture, VENDOR, "looks: with the arrow switched off, the look's mark stands in its place")
        Equal(noArrow.upgrade.width, plain.transform.width, "looks: at the mark's own size")
        Equal(noArrow.upgrade.alpha, plain.transform.alpha, "looks: as see-through as the mark is")
        Equal(noArrow.upgrade.gain, "+5", "looks: with the level gain, which has a setting of its own")
        Equal(noArrow.upgrade.badge, false, "looks: and no arrow as a badge on it")
        Equal(noArrow.upgradeLowSkill.texture, VENDOR, "looks: the same below the piece's level")
        local noArrowBoth = results["upgrade with a look at the Catalyst and by raising, arrows off"]
        Equal(noArrowBoth.upgrade.texture, VENDOR, "looks: the vendor's mark for an upgrade with a look at both")
        Equal(noArrowBoth.upgrade.routeBadge, true, "looks: with the Catalyst's small mark on it")
        Equal(noArrowBoth.upgrade.badgeTexture, CATALYST, "looks: the Catalyst's mark")
        Equal(results["upgrade, arrows off"].upgrade.hasIcon, false, "looks: an upgrade with nothing to gain has no icon with the arrow off")
        Equal(results["upgrade with no look that counts, arrows off"].upgrade.hasIcon, false,
            "looks: nor one whose looks do not count")
        local hidden = results["look at the Catalyst, icons switched off"]
        Equal(hidden.transform.hasIcon, false, "looks: a window that shows no learnable icon shows no mark")
        Equal(hidden.transform.routeBadge, false, "looks: and no small mark without it")

        -- A quest's item that can be read: the quest icon with the readable mark as the small
        -- one, both ways of drawing.
        local QUEST, READ = "Interface\\MINIMAP\\MapQuestHub_Icon32", "Interface\\Store\\category-icon-services"
        for label, set in pairs({ queue = results, direct = direct }) do
            local read = set["a copy that can be read"]
            Equal(read.quest.texture, QUEST, "read, " .. label .. ": a quest's item keeps the quest icon")
            Equal(read.quest.readableBadge, true, "read, " .. label .. ": with the readable mark on it")
            Equal(read.quest.badgeTexture, READ, "read, " .. label .. ": the readable icon's texture")
            Check(NoTexture(read.quest.ringTexture), "read, " .. label .. ": with no ring of its own")
            Equal(read.quest.badge, false, "read, " .. label .. ": which is no upgrade's badge")
            Equal(read.quest.routeBadge, false, "read, " .. label .. ": and no mark of a look")
            Equal(read.quest.playing, false, "read, " .. label .. ": the icon stands still")
            for _, status in ipairs(STATUSES) do
                if status ~= "quest" then
                    Equal(read[status].readableBadge, false, "read, " .. label .. ": no other status carries the mark (" .. status .. ")")
                end
            end
            Equal(read.collected.badgeTexture, nil, "read, " .. label .. ": and it is gone with the next draw")
            Equal(set["plain"].quest.readableBadge, false, "read, " .. label .. ": a copy that cannot be read has none")
            Equal(set["plain"].quest.badgeTexture, nil, "read, " .. label .. ": and no badge at all")
            -- A window that draws no quest icon: the readable icon, as the copy had before.
            local off = set["a copy that can be read, quest icon off"]
            Equal(off.quest.texture, READ, "read, " .. label .. ": where the window draws no quest icon, the readable icon")
            Equal(off.quest.readableBadge, false, "read, " .. label .. ": with no small mark")
            Equal(off.quest.width, set["plain"].readable.width, "read, " .. label .. ": at the readable icon's size")
            Equal(set["a copy that can be read, no window"].quest.texture, READ, "read, " .. label .. ": the same with no window")
            -- An upgrade's arrow comes first.
            local both = set["a copy that can be read, and an upgrade"]
            Equal(both.quest.texture, QUEST, "read, " .. label .. ": an upgrade among them keeps the quest icon")
            Equal(both.quest.badge, true, "read, " .. label .. ": with the arrow as the badge")
            Equal(both.quest.readableBadge, false, "read, " .. label .. ": and not the readable mark")
        end

        -- An item with nothing else to it that a quest which can be done again still takes:
        -- the quest icon, with the bag or the auction house's mark as the small one.
        local BAG, GOLD = "Interface\\Store\\category-icon-bag", "Interface\\MoneyFrame\\UI-GoldIcon"
        for label, set in pairs({ queue = results, direct = direct }) do
            local sell = set["one to sell that a quest still takes"]
            Equal(sell.quest.texture, QUEST, "still taken, " .. label .. ": the quest icon")
            Equal(sell.quest.smallMark, "sellable", "still taken, " .. label .. ": with the mark of one to sell on it")
            Equal(sell.quest.badgeTexture, BAG, "still taken, " .. label .. ": the bag")
            Check(NoTexture(sell.quest.ringTexture), "still taken, " .. label .. ": with no ring of its own")
            Equal(sell.quest.badge, false, "still taken, " .. label .. ": which is no upgrade's badge")
            for _, status in ipairs(STATUSES) do
                if status ~= "quest" then
                    Equal(sell[status].smallMark, nil, "still taken, " .. label .. ": no other status carries the mark (" .. status .. ")")
                end
            end
            -- The mark goes by the window's rule for the icon it is.
            local sellOff = set["one to sell that a quest still takes, sellable icon off"]
            Equal(sellOff.quest.texture, QUEST, "still taken, " .. label .. ": where the window draws no sell icon, the quest icon")
            Equal(sellOff.quest.smallMark, nil, "still taken, " .. label .. ": alone")
            Equal(sellOff.quest.badgeTexture, nil, "still taken, " .. label .. ": with nothing on it")
            -- A window that draws no quest icon: the item as one to sell, as that status is drawn.
            local questOff = set["one to sell that a quest still takes, quest icon off"]
            Equal(questOff.quest.texture, BAG, "still taken, " .. label .. ": where the window draws no quest icon, the bag")
            Equal(questOff.quest.smallMark, nil, "still taken, " .. label .. ": with no small mark")
            Equal(questOff.quest.width, set["plain"].sellable.width, "still taken, " .. label .. ": at the sell icon's size")
            Equal(questOff.quest.alpha, set["plain"].sellable.alpha, "still taken, " .. label .. ": and as see-through")
            -- The auction house's mark where the window shows that icon, the bag where not.
            local auction = set["one to auction that a quest still takes"]
            Equal(auction.quest.texture, QUEST, "still taken, " .. label .. ": one to auction keeps the quest icon")
            Equal(auction.quest.smallMark, "auction", "still taken, " .. label .. ": with the auction house's mark")
            Equal(auction.quest.badgeTexture, GOLD, "still taken, " .. label .. ": its texture")
            local auctionOff = set["one to auction that a quest still takes, auction icon off"]
            Equal(auctionOff.quest.smallMark, "sellable", "still taken, " .. label .. ": where the window draws no auction icon, the bag's mark")
            Equal(auctionOff.quest.badgeTexture, BAG, "still taken, " .. label .. ": the bag")
        end

        -- An item that starts a quest: the star, or the grey gear below the quest's level,
        -- with the quest icon as the small mark.
        local STAR, GEAR = "Interface\\Store\\category-icon-featured", "Interface\\WorldMap\\Gear_64Grey"
        for label, set in pairs({ queue = results, direct = direct }) do
            local starts = set["one that starts a quest"]
            Equal(starts.own.texture, STAR, "starts, " .. label .. ": the star")
            Equal(starts.own.smallMark, "quest", "starts, " .. label .. ": with the quest's mark on it")
            Equal(starts.own.badgeTexture, QUEST, "starts, " .. label .. ": the quest icon's texture")
            Check(NoTexture(starts.own.ringTexture), "starts, " .. label .. ": with no ring of its own")
            Equal(starts.own.badge, false, "starts, " .. label .. ": which is no upgrade's badge")
            Equal(starts.own.routeBadge, false, "starts, " .. label .. ": and no mark of a look")
            Equal(starts.own.width, set["plain"].own.width, "starts, " .. label .. ": the star at its size")
            Equal(starts.own.playing, set["plain"].own.playing, "starts, " .. label .. ": and moving as the star does")
            Equal(starts.lowSkill.texture, GEAR, "starts, " .. label .. ": below the quest's level the grey gear")
            Equal(starts.lowSkill.smallMark, "quest", "starts, " .. label .. ": with the quest's mark too")
            Equal(starts.lowSkill.badgeTexture, QUEST, "starts, " .. label .. ": the quest icon's texture on the gear")
            for _, status in ipairs(STATUSES) do
                if status ~= "own" and status ~= "lowSkill" then
                    Equal(starts[status].smallMark, nil, "starts, " .. label .. ": no other status carries the mark (" .. status .. ")")
                end
            end
            Equal(starts.quest.texture, QUEST, "starts, " .. label .. ": the quest icon itself has no quest mark on it")
            Equal(starts.quest.badgeTexture, nil, "starts, " .. label .. ": and no badge")
            Equal(starts.ownPlus.badgeTexture, nil, "starts, " .. label .. ": the mark is gone with the next draw")
            Equal(set["plain"].own.smallMark, nil, "starts, " .. label .. ": a star of anything else has none")
            -- A window that draws no star: the quest icon alone, as that status is drawn.
            local noStar = set["one that starts a quest, learnable icons off"]
            Equal(noStar.own.texture, QUEST, "starts, " .. label .. ": where the window draws no star, the quest icon")
            Equal(noStar.own.smallMark, nil, "starts, " .. label .. ": alone")
            Equal(noStar.own.badgeTexture, nil, "starts, " .. label .. ": with nothing on it")
            Equal(noStar.own.width, set["plain"].quest.width, "starts, " .. label .. ": at the quest icon's size")
            Equal(noStar.own.playing, false, "starts, " .. label .. ": standing still as the quest icon does")
            Equal(noStar.lowSkill.texture, QUEST, "starts, " .. label .. ": the same below the quest's level")
            Equal(noStar.lowSkill.playing, false, "starts, " .. label .. ": standing still too")
            -- A window that draws no quest icon: the star alone.
            local noQuest = set["one that starts a quest, quest icon off"]
            Equal(noQuest.own.texture, STAR, "starts, " .. label .. ": where the window draws no quest icon, the star")
            Equal(noQuest.own.smallMark, nil, "starts, " .. label .. ": alone")
            Equal(noQuest.own.badgeTexture, nil, "starts, " .. label .. ": with nothing on it")
            Equal(noQuest.lowSkill.texture, GEAR, "starts, " .. label .. ": and the gear alone")
            Equal(noQuest.lowSkill.smallMark, nil, "starts, " .. label .. ": with no mark")
            -- An upgrade's arrow comes first.
            local both = set["one that starts a quest, and an upgrade"]
            Equal(both.own.texture, STAR, "starts, " .. label .. ": an upgrade among them keeps the star")
            Equal(both.own.badge, true, "starts, " .. label .. ": with the arrow as the badge")
            Equal(both.own.smallMark, nil, "starts, " .. label .. ": and not the quest's mark")
            -- No window: nothing says the star is shown, so nothing is drawn, as for any star.
            local alone = set["one that starts a quest, no window"]
            Equal(alone.own.hasIcon, set["a copy that can be read, no window"].own.hasIcon,
                "starts, " .. label .. ": with no window the star is as any star is")
            Equal(alone.own.smallMark, nil, "starts, " .. label .. ": and has no mark")
        end

        local searched = results["relative frame, small, searched"]
        Equal(searched.own.alpha, 0.3, "search: an icon on a slot the search has dimmed is dimmed")
        Equal(searched.own.width, 13, "search: at the window's own size")
        Equal(results["housing"].housingOwned.texture, "housing-decor", "housing: the decor's own icon")
        Equal(results["housing"].own.gain, "+10", "housing: the first-acquisition bonus as the gain")

        -- Drawn through the queue or by the two halves directly: the same on the button.
        local differing = {}
        for _, variant in ipairs(VARIANTS) do
            for _, status in ipairs(STATUSES) do
                local one, two = results[variant.name][status], direct[variant.name][status]
                for key, value in pairs(one) do
                    if two[key] ~= value then
                        differing[#differing + 1] = ("%s / %s: %s"):format(variant.name, status, key)
                    end
                end
            end
        end
        Equal(#differing, 0, "direct: the two halves called directly leave the same on the button as a queued draw ("
            .. table.concat(differing, "; ", 1, math.min(#differing, 5)) .. ")")

        local path = os.getenv("CAERDON_DRAW_TRANSCRIPT")
        if path and path ~= "" then
            local file = assert(io.open(path, "wb"))
            file:write(table.concat(world.log, "\n", splitAt + 1), "\n")
            file:close()
            print(("    drawing written to %s (%d lines, the two halves called directly)"):format(path, #world.log - splitAt))
        end
    end

    do
        -- The display rules once per draw, and one timer for a frame's search dimming.
        local world = Start()
        Recording(world)
        local core, client, env = world.core, world.client, world.env
        local timers = 0
        local after = env.C_Timer.After
        env.C_Timer.After = function(seconds, callback)
            timers = timers + 1
            return after(seconds, callback)
        end

        local function Draw(button, status, binding)
            local item = DrawnItem()
            function item:GetCaerdonStatus() return true, status, binding, {}, nil end
            core:SetupCaerdonButton(button, item, world.feature, nil, {})
            core:ProcessItem(button, item, world.feature, nil, {})
        end
        local function Slot(searched)
            local button = client:NewFrame("Button")
            button:SetSize(37, 37)
            if searched ~= nil then
                button.searchOverlay = button:CreateTexture()
                button.searchOverlay:SetShown(searched)
            end
            return button
        end

        local plain = Slot()
        world.displayInfos = 0
        Draw(plain, "own", "BoE")
        Equal(world.displayInfos, 1, "rules: one draw asks the window for its display rules once")
        world.displayInfos = 0
        Draw(plain, nil, nil)
        Equal(world.displayInfos, 0, "rules: a draw with no status and no text does not ask")
        world.displayInfos = 0
        Draw(plain, nil, "BoE")
        Equal(world.displayInfos, 1, "rules: text alone asks once")
        Equal(core:GetCaerdonButton(plain).bindsOnText:GetText(), "|cFF00FF00BoE|r", "rules: and is drawn")

        client:Tick(2)
        timers = 0
        Draw(plain, "own", nil)
        Draw(Slot(), "sellable", nil)
        Equal(timers, 0, "dim: buttons without a search overlay start no timer")

        local dimmed, clear, alsoDimmed = Slot(true), Slot(false), Slot(true)
        Draw(dimmed, "own", nil)
        Draw(clear, "own", nil)
        Draw(alsoDimmed, "sellable", nil)
        Equal(timers, 1, "dim: three draws in a frame on searchable slots start one timer")
        Equal(core:GetCaerdonButton(dimmed).mogStatus:GetAlpha(), 1, "dim: nothing is dimmed in the frame of the draw")
        client:Tick(1)
        Equal(core:GetCaerdonButton(dimmed).mogStatus:GetAlpha(), 0.3, "dim: a frame later the icon on a dimmed slot is dimmed")
        Equal(core:GetCaerdonButton(dimmed).mogStatus.mogStatusBackground:GetAlpha(), 0.3, "dim: with its background")
        Equal(core:GetCaerdonButton(alsoDimmed).mogStatus:GetAlpha(), 0.3, "dim: so is the other one")
        Equal(core:GetCaerdonButton(clear).mogStatus:GetAlpha(), 1, "dim: and not the one whose slot the search left alone")
        Draw(dimmed, "own", nil)
        Equal(timers, 2, "dim: the next frame's draws start a timer of their own")
        NoErrors(world, "rules")
    end

    do
        -- The journal, the vendor and crafting orders turn a look to learn into another icon
        -- after the verdict (ProcessItem). A quest's item is left alone there, and so is an
        -- item that starts a quest: its star says another thing than a look.
        local world = Start()
        Recording(world)
        local core, client = world.core, world.client
        local feature = world.feature
        feature.statusRules = { otherSpec = true, noLoot = true, noLootBindOnPickup = true }
        local function Drawn(status, smallMark)
            local button = client:NewFrame("Button")
            button:SetSize(37, 37)
            local item = DrawnItem()
            -- A look this toon needs, of another loot spec.
            local info = { isTransmog = true, needsItem = true, matchesLootSpec = false }
            function item:GetCaerdonStatus() return true, status, nil, {}, info, smallMark end
            core:SetupCaerdonButton(button, item, feature, nil, {})
            core:ProcessItem(button, item, feature, nil, {})
            client:Tick(3)
            local overlay = core:GetCaerdonButton(button)
            return overlay.mogStatus:GetAtlas() or overlay.mogStatus:GetTexture(), overlay.caerdonSmallMark
        end
        local STAR, NO_LOOT = "Interface\\Store\\category-icon-featured", "Interface\\COMMON\\icon-noloot"
        Equal((Drawn("own")), NO_LOOT, "journal: a look for another loot spec has that spec's icon")
        local texture, mark = Drawn("own", "quest")
        Equal(texture, STAR, "journal: an item that starts a quest keeps its star")
        Equal(mark, "quest", "journal: with the quest's mark")
        Equal((Drawn("quest")), "Interface\\MINIMAP\\MapQuestHub_Icon32", "journal: and a quest's item its quest icon")
        NoErrors(world, "journal")
    end
end
