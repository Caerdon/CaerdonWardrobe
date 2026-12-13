-- The test addon's probe of sales and mails made from code (/cwtest sell, /cwtest mail,
-- CaerdonWardrobe_Tests/Transfers.lua).
--
-- The probe acts on a client: it sells piles and sends one by mail. What a client does with
-- such a call is what it is there to find out, so the merchant and the mailbox here are
-- hand-made and prove nothing about a client. What is checked is the probe itself: that it
-- sells what it listed and nothing else, stops where a call does not take, never uses an
-- item once the merchant's window is gone, sends only to a toon the addon has a record of,
-- puts a pile back that was not sent, and writes down what the client did.
--
-- The client's ways are switches on the world: a call that goes through, one that is
-- refused (ADDON_ACTION_FORBIDDEN), one that goes through only with a key press behind it,
-- one the game asks about, one that does nothing. The bandages are the potion scenario's
-- (the Wool Bandage is a Forever client's own); the scraps are made up.
--
-- The Forever world's toons have two names, as a Forever client's have (1.60.1.71346: a mail
-- to the first name alone brought "Please enter a full character name." and no other answer),
-- and its client lists the account's characters by both. That the list a client hands out
-- reads like this one is not known.
--
-- Real code: the addon's item side, the test addon's Core.lua and Transfers.lua, Blizzard's
-- base files from the mirror.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local TOON = { name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER", race = "Dwarf",
        faction = "Alliance", level = 40 }

    local ON_USE, REQUIREMENT, SKILL = 44, 43, 2
    local function Bandage(name, rank, spellID)
        return { name = name, quality = 1, level = 1, minLevel = 0, type = "Consumable", subType = "Bandages",
            stack = 20, equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = 28, classID = 0, subClassID = 7,
            spell = { name = "First Aid", id = spellID },
            tooltip = { { text = "Use: Heals 161 damage over 7 sec.", type = ON_USE, r = 0, g = 1, b = 0, spellID = spellID },
                { text = "Requires First Aid (" .. rank .. ")", type = REQUIREMENT, requirementType = SKILL } } }
    end
    local WOOL, HEAVY_WOOL, SCRAP, SHARD, BOUND = 3530, 3531, 960301, 960302, 960303
    local function Scrap(name, price)
        return { name = name, quality = 1, level = 5, minLevel = 0, type = "Miscellaneous", subType = "Junk",
            stack = 20, equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = price, classID = 15, subClassID = 0, tooltip = {} }
    end
    local ITEMS = {
        [WOOL] = Bandage("Wool Bandage", 50, 3267),
        [HEAVY_WOOL] = Bandage("Heavy Wool Bandage", 75, 960207),
        [SCRAP] = Scrap("Test Scrap", 3),
        [SHARD] = Scrap("Test Shard", 0),
        [BOUND] = Scrap("Test Keepsake", 7),
    }

    -- world.sale, world.mail: what the client does with the call ("goes", "refused",
    -- "keyPress", "asks", "nothing"; a mail also "fails"). world.keyPress: a key press is
    -- behind the code that runs now.
    local function Start(flavor)
        local world = { bags = {}, money = 1000, buyback = {}, sale = "goes", mail = "goes", keyPress = false,
            used = {}, sent = {}, attached = {}, cursor = nil, friends = {},
            -- The account's characters as the client lists them, and whether a toon has two names.
            account = flavor == "forever" and { "Zzalt Farname", "Zzbank Othername" } or { "Zzalt", "Zzbank" },
            twoNames = flavor == "forever" }
        local game = H.StockGame(TOON, ITEMS)
        if flavor == "retail" then
            game:Set("GetBuildInfo", function() return "12.1.5", "70961", "Nov 1 2026", 120105 end)
            game:Set("WOW_PROJECT_ID", 1)
        end
        local client
        local function Pile(bag, slot)
            return bag == 0 and world.bags[slot] or nil
        end
        local function Place(location)
            if type(location) == "table" and location.IsBagAndSlot and location:IsBagAndSlot() then
                local pile = Pile(location:GetBagAndSlot())
                return pile and pile.id or nil
            end
        end
        local firstAid = 300
        local stockHyperlink = game.names["C_TooltipInfo.GetHyperlink"]
        game:Set("C_TooltipInfo.GetHyperlink", function(link)
            local data = stockHyperlink(link)
            for _, line in ipairs(data and data.lines or {}) do
                if line.type == REQUIREMENT and line.requirementType == SKILL then
                    line.usable = tonumber(line.leftText:match("%((%d+)%)")) <= firstAid
                end
            end
            return data
        end)
        local hyperlink = game.names["C_TooltipInfo.GetHyperlink"]
        game:Set("C_Item.DoesItemExist", function(location) return Place(location) ~= nil end)
        game:Set("C_Item.GetItemLink", function(location) return Place(location) and game.Link(Place(location)) end)
        game:Set("C_Item.GetItemID", function(location) return Place(location) end)
        game:Set("C_Item.GetItemQuality", function(location) return Place(location) and 1 end)
        game:Set("C_Item.GetItemName", function(location) return Place(location) and ITEMS[Place(location)].name end)
        game:Set("C_Item.IsBound", function(location) return Place(location) == BOUND end)
        game:Set("C_Item.GetItemGUID", function(location)
            local bag, slot = location:GetBagAndSlot()
            return Place(location) and ("Item-1-0-0000" .. bag .. "00" .. slot) or nil
        end)
        game:Set("C_Container.GetContainerNumSlots", function(bag) return bag == 0 and 16 or 0 end)
        game:Set("C_Container.GetContainerItemID", function(bag, slot) return Pile(bag, slot) and Pile(bag, slot).id or nil end)
        game:Set("C_Container.GetContainerItemLink", function(bag, slot)
            return Pile(bag, slot) and game.Link(Pile(bag, slot).id) or nil
        end)
        game:Set("C_Container.GetContainerItemInfo", function(bag, slot)
            local pile = Pile(bag, slot)
            return pile and { itemID = pile.id, stackCount = pile.count, hyperlink = game.Link(pile.id),
                isLocked = pile.locked == true, quality = 1, isReadable = false, hasLoot = false,
                isBound = pile.id == BOUND, hasNoValue = ITEMS[pile.id].price == 0 } or nil
        end)
        game:Set("C_Container.GetContainerItemPurchaseInfo", function() return nil end)
        game:Set("C_Container.GetContainerItemQuestInfo", function() return { isQuestItem = false, isActive = false } end)
        game:Set("C_TooltipInfo.GetBagItem", function(bag, slot)
            return Pile(bag, slot) and hyperlink(game.Link(Pile(bag, slot).id)) or nil
        end)
        game:Set("C_Item.GetItemCount", function(itemID)
            local count = 0
            for _, pile in pairs(world.bags) do
                count = count + (pile.id == itemID and pile.count or 0)
            end
            return count
        end)
        game:Set("C_AddOns.GetAddOnInfo", function(name) return name, name, "", true, nil, "INSECURE" end)
        game:Set("PLAYER_FACTION_GROUP", { [0] = "Horde", [1] = "Alliance" })
        game:Set("C_Spell.GetSpellDescription", function(spellID)
            for _, item in pairs(ITEMS) do
                if item.spell and item.spell.id == spellID then
                    return (item.tooltip[1].text:gsub("^Use: ", ""))
                end
            end
        end)
        game:Set("UnitName", function(unit)
            if unit == "npc" then
                return "Test Merchant"
            end
            return TOON.name, world.twoNames and "Ownname" or nil
        end)
        game:Set("UnitNameUnmodified", function() return TOON.name, world.twoNames and "Ownname" or nil end)
        game:Set("RegionalUniqueNamesEnabled", function() return world.twoNames end)
        game:Set("C_AutoComplete.GetAutoCompleteResults", function(text, _, _, _, include)
            local results = {}
            world.listAsked = include
            for _, name in ipairs(world.account) do
                if name:lower():sub(1, #text) == text:lower() then
                    results[#results + 1] = { name = name, priority = 5, bnetID = 0 }
                end
            end
            return results
        end)
        game:Set("GetMoney", function() return world.money end)
        game:Set("C_CurrencyInfo.GetCoinTextureString", function(amount) return amount .. "c" end)
        -- The addon's own sell list opens with the merchant's window and writes what its rows bring.
        game:Set("GetMoneyString", function(amount) return amount .. "c" end)

        -- The merchant: twelve buyback rows, the oldest first; a pile sold too many takes the
        -- oldest out.
        game:Set("GetNumBuybackItems", function() return #world.buyback end)
        game:Set("GetBuybackItemInfo", function(index)
            local row = world.buyback[index]
            if row then
                return ITEMS[row.id].name, 134400, ITEMS[row.id].price * row.count, row.count, 1, true
            end
        end)
        game:Set("GetBuybackItemLink", function(index)
            return world.buyback[index] and game.Link(world.buyback[index].id) or nil
        end)
        local function Refuse(name)
            client:Fire("ADDON_ACTION_FORBIDDEN", "CaerdonWardrobe_Tests", name)
        end
        game:Set("C_Container.UseContainerItem", function(bag, slot)
            local pile = Pile(bag, slot)
            world.used[#world.used + 1] = { slot = slot, id = pile and pile.id, merchant = world.merchantShown == true }
            local way = world.sale
            if way == "keyPress" then
                way = world.keyPress and "goes" or "refused"
            end
            if not pile or not world.merchantShown or way == "nothing" then
                return
            elseif way == "refused" then
                Refuse("UseContainerItem()")
            elseif way == "asks" then
                client:Fire("MERCHANT_CONFIRM_TRADE_TIMER_REMOVAL", game.Link(pile.id))
            else
                pile.locked = true
                client.env.C_Timer.After(0.1, function()
                    world.bags[slot] = nil
                    world.money = world.money + ITEMS[pile.id].price * pile.count
                    world.buyback[#world.buyback + 1] = { id = pile.id, count = pile.count }
                    if #world.buyback > 12 then
                        table.remove(world.buyback, 1)
                    end
                    client:Fire("BAG_UPDATE_DELAYED")
                    client:Fire("PLAYER_MONEY")
                    client:Fire("MERCHANT_UPDATE")
                end)
            end
        end)

        -- The mailbox: one mail being written, with what is attached to it.
        game:Set("ATTACHMENTS_MAX_SEND", 12)
        game:Set("CursorHasItem", function() return world.cursor ~= nil end)
        game:Set("ClearCursor", function()
            if world.cursor then
                world.bags[world.cursor].locked = nil
                world.cursor = nil
            end
        end)
        game:Set("C_Container.PickupContainerItem", function(bag, slot)
            local pile = Pile(bag, slot)
            if pile and world.mail ~= "refusedAtPickup" then
                pile.locked = true
                world.cursor = slot
            elseif pile then
                Refuse("PickupContainerItem()")
            end
        end)
        game:Set("HasSendMailItem", function(index) return world.attached[index] ~= nil end)
        game:Set("GetSendMailPrice", function()
            local count = 0
            for _ in pairs(world.attached) do
                count = count + 1
            end
            return 30 * math.max(count, 1)
        end)
        game:Set("ClickSendMailItemButton", function(index, clear)
            if clear then
                local slot = world.attached[index]
                if slot then
                    world.bags[slot].locked = nil
                    world.attached[index] = nil
                    client:Fire("MAIL_SEND_INFO_UPDATE")
                end
            elseif world.cursor and world.mailShown then
                world.attached[index or 1] = world.cursor
                world.cursor = nil
                client:Fire("MAIL_SEND_INFO_UPDATE")
            end
        end)
        local function Deliver(target)
            local slot = world.attached[1]
            world.sent[#world.sent + 1] = { target = target, id = world.bags[slot].id, count = world.bags[slot].count }
            world.bags[slot] = nil
            world.attached = {}
            world.money = world.money - 30
            client:Fire("MAIL_SEND_SUCCESS")
        end
        game:Set("SendMail", function(target, subject)
            world.sendCalls = (world.sendCalls or 0) + 1
            world.subject = subject
            local way = world.mail
            if way == "keyPress" then
                way = world.keyPress and "goes" or "refused"
            end
            if world.twoNames and not target:find(" ", 1, true) then
                client:Fire("UI_ERROR_MESSAGE", 457, "Please enter a full character name.")
            elseif way == "refused" then
                Refuse("SendMail()")
            elseif way == "fails" then
                client:Fire("UI_ERROR_MESSAGE", 1, "Cannot find mail recipient.")
                client:Fire("MAIL_FAILED")
            elseif way == "asks" then
                world.asked = target
                client:Fire("SECURE_TRANSFER_CONFIRM_SEND_MAIL")
            elseif way == "goes" then
                client.env.C_Timer.After(0.2, function() Deliver(target) end)
            end
        end)
        game:Set("C_FriendList.GetFriendInfo", function(name) return world.friends[name] and { name = name } or nil end)
        game:Set("IsInGuild", function() return false end)

        client = H.Client.New({ flavor = flavor, provider = game })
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
        Equal(#client.errors, 0, flavor .. ": no error reached the error handler at the start")

        -- Two other toons of the realm the addon has a record of.
        local learners = rawget(client.env, "CaerdonLearnerData")
        if type(learners) ~= "table" then
            learners = {}
            rawset(client.env, "CaerdonLearnerData", learners)
        end
        learners[TOON.realm] = learners[TOON.realm] or {}
        learners[TOON.realm].Zzalt = learners[TOON.realm].Zzalt or {}
        learners[TOON.realm].Zzbank = learners[TOON.realm].Zzbank or {}

        local wanted = { ["Core.lua"] = true, ["Transfers.lua"] = true }
        local T = H.LoadAddon(client, "CaerdonWardrobe_Tests", H.addonDir .. "/CaerdonWardrobe_Tests",
            function(relative) return not wanted[relative] end)
        client:Fire("ADDON_LOADED", "CaerdonWardrobe_Tests")
        client:Fire("PLAYER_LOGIN")
        world.T = T

        -- piles: { { itemID, count }, ... } in the backpack's slots in that order.
        function world.Carry(piles)
            world.bags = {}
            for index, pile in ipairs(piles) do
                world.bags[index] = { id = pile[1], count = pile[2] }
            end
            client:Fire("BAG_UPDATE_DELAYED")
            client:Tick(5)
        end
        function world.Merchant(shown)
            world.merchantShown = shown
            client:Fire(shown and "MERCHANT_SHOW" or "MERCHANT_CLOSED")
        end
        function world.Mailbox(shown)
            world.mailShown = shown
            client:Fire(shown and "MAIL_SHOW" or "MAIL_CLOSED")
        end
        -- A command typed: its handler runs with the key press behind it, what it starts not.
        function world.Type(command, rest, seconds)
            world.keyPress = true
            T[command](rest)
            world.keyPress = false
            client:TickUntil(function() return not T.IsBusy() end, seconds or 30)
        end
        -- The player's answer to the game's question about a mail.
        function world.Accept()
            Deliver(world.asked)
            world.asked = nil
        end
        function world.Held(slot)
            local pile = world.bags[slot]
            return pile and (pile.id .. ":" .. pile.count) or nil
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
                Check(false, label .. ": " .. tostring(entry.message) .. "\n" .. tostring(entry.stack))
            end
            Equal(#client.errors, 0, label .. ": no error reached the error handler")
            for _, message in ipairs(client.errors) do
                Check(false, label .. ": error: " .. tostring(message))
            end
        end
        return world
    end

    for _, flavor in ipairs({ "forever", "retail" }) do
        local label = flavor .. ", "
        -- The two other toons by the names their mails go to.
        local ALT = flavor == "forever" and "Zzalt Farname" or "Zzalt"
        local BANK = flavor == "forever" and "Zzbank Othername" or "Zzbank"

        ------------------------------------------------------------------------------------
        -- The list: the plain coin, the least worth first
        ------------------------------------------------------------------------------------
        do
            local world = Start(flavor)
            local T = world.T
            world.Carry({ { HEAVY_WOOL, 20 }, { WOOL, 20 }, { WOOL, 5 }, { SCRAP, 4 }, { SHARD, 2 } })
            world.Type("SellCommand", "")
            Equal(world.Printed("2 piles with the plain coin"), 1, label .. "list: the two outgrown piles and no other")
            Equal(world.Printed("the merchant's window is not open"), 1, label .. "list: and it says no merchant is open")
            Equal(#world.used, 0, label .. "list: listing uses nothing")

            world.Type("SellCommand", "2")
            Equal(#world.used, 0, label .. "no merchant: nothing is used")
            Equal(world.Printed("open a merchant's window first"), 1, label .. "no merchant: and it says so")

            world.Merchant(true)
            world.Type("SellCommand", "1")
            Equal(#world.used, 1, label .. "one: one call")
            Equal(world.used[1].slot, 3, label .. "one: for the pile worth least, the five")
            Equal(world.Held(3), nil, label .. "one: which is sold")
            Equal(world.Held(2), WOOL .. ":20", label .. "one: the other stays")
            local run = T.db.transfers.sells[1]
            Check(run ~= nil and run.how == "timer" and run.sold == 1 and run.asked == 1 and run.stopped == nil,
                label .. "one: the run is kept, sold from a timer")
            Equal(run.merchant, "Test Merchant", label .. "one: with the merchant's name")
            local sale = run.sales[1]
            Check(sale.result == "sold" and sale.gained == 140 and sale.countBefore == 0 and sale.countAfter == 1,
                label .. "one: what it gained and the rows before and after")
            Check(#sale.come == 1 and sale.come[1].at == 1 and sale.come[1].row == WOOL .. ":5" and #sale.gone == 0,
                label .. "one: the new row and its place")
            Equal(sale.startedMs, nil, label .. "one: the stopwatch's reading is not kept")
            Equal(run.names[tostring(WOOL)], "Wool Bandage", label .. "one: the item's name beside the rows")

            -- Everything left with the coin, and no more.
            world.Type("SellCommand", "9")
            Equal(#world.used, 2, label .. "rest: one more call, there being one more pile with the coin")
            Equal(world.Held(1), HEAVY_WOOL .. ":20", label .. "rest: the kept bandages are kept")
            Equal(world.Held(4), SCRAP .. ":4", label .. "rest: and what has no coin")
            world.Type("SellCommand", "3")
            Equal(world.Printed("nothing to sell"), 1, label .. "none left: it says so")
            Equal(#world.used, 2, label .. "none left: and calls nothing")
            world.Type("SellCommand", "item " .. SHARD)
            Equal(#world.used, 2, label .. "worthless: a pile no merchant pays for is not offered to one")
            Equal(world.Held(5), SHARD .. ":2", label .. "worthless: and stays")
            world.NoErrors(label .. "list")
        end

        ------------------------------------------------------------------------------------
        -- A sale too many: what leaves the rows
        ------------------------------------------------------------------------------------
        do
            local world = Start(flavor)
            local T = world.T
            local piles = {}
            for count = 1, 14 do
                piles[count] = { SCRAP, count }
            end
            piles[15] = { SHARD, 3 } -- worth nothing: never sold
            world.Carry(piles)
            world.Merchant(true)
            world.Type("SellCommand", "item " .. SCRAP .. " 13", 60)
            local run = T.db.transfers.sells[1]
            Equal(run.sold, 13, label .. "thirteen: all sold")
            Equal(world.Held(14), SCRAP .. ":14", label .. "thirteen: the fourteenth pile is left")
            Equal(world.Held(15), SHARD .. ":3", label .. "thirteen: and a pile of another item")
            for index = 1, 13 do
                Equal(world.used[index] and world.used[index].slot, index, label .. "thirteen: in order of worth, pile " .. index)
            end
            local twelfth, last = run.sales[12], run.sales[13]
            Check(twelfth.countAfter == 12 and #twelfth.gone == 0, label .. "thirteen: twelve rows after the twelfth, none gone")
            Check(last.countBefore == 12 and last.countAfter == 12, label .. "thirteen: twelve before and after the last")
            Check(#last.gone == 1 and last.gone[1].row == SCRAP .. ":1" and last.gone[1].at == 1,
                label .. "thirteen: the first pile sold has left the first row")
            Check(#last.come == 1 and last.come[1].row == SCRAP .. ":13" and last.come[1].at == 12,
                label .. "thirteen: and the new one is in the twelfth")
            Equal(world.Printed("gone from row 1: Test Scrap x1"), 1, label .. "thirteen: which is said once")

            -- By a link, with the number after it.
            world.Carry({ { SCRAP, 2 }, { SCRAP, 6 }, { SCRAP, 9 } })
            world.Type("SellCommand", "item " .. world.client.env.C_Container.GetContainerItemLink(0, 1) .. " 2")
            Equal(world.Held(1), nil, label .. "link: the pile of two is sold")
            Equal(world.Held(2), nil, label .. "link: and the pile of six")
            Equal(world.Held(3), SCRAP .. ":9", label .. "link: the third is over the number asked for")

            -- The rows at the next merchant, beside what the last one left.
            world.Merchant(false)
            world.Merchant(true)
            local seen = T.db.transfers.buyback[#T.db.transfers.buyback]
            Check(seen ~= nil and seen.same == true and seen.count == 12 and seen.sameSession == true,
                label .. "next merchant: the rows are as they were left")
            world.Merchant(false)
            table.remove(world.buyback)
            world.Merchant(true)
            seen = T.db.transfers.buyback[#T.db.transfers.buyback]
            Check(seen.same == false and seen.count == 11 and seen.lastCount == 12,
                label .. "next merchant: and rows that are not, with both counts")
            world.NoErrors(label .. "thirteen")
        end

        ------------------------------------------------------------------------------------
        -- A client that does not sell from code
        ------------------------------------------------------------------------------------
        do
            local world = Start(flavor)
            local T = world.T
            world.Carry({ { SCRAP, 1 }, { SCRAP, 2 }, { SCRAP, 3 } })
            world.Merchant(true)
            world.sale = "keyPress"
            world.Type("SellCommand", "item " .. SCRAP)
            local run = T.db.transfers.sells[1]
            Check(run.sold == 0 and #run.sales == 1 and run.sales[1].result == "refused",
                label .. "refused: the first sale is refused and the run stops there")
            Equal(run.sales[1].forbiddenCall, "CaerdonWardrobe_Tests: UseContainerItem()", label .. "refused: with what was refused")
            Equal(#world.used, 1, label .. "refused: no second call")
            Equal(world.Held(1), SCRAP .. ":1", label .. "refused: the pile is where it was")

            -- With the command's key press behind it.
            world.Type("SellCommand", "item " .. SCRAP .. " direct")
            run = T.db.transfers.sells[2]
            Check(run.how == "direct" and run.sold == 1 and #run.sales == 1, label .. "direct: one pile, sold")
            Equal(world.Held(1), nil, label .. "direct: the pile worth least")
            Equal(world.Held(2), SCRAP .. ":2", label .. "direct: and no other")

            -- From a listing.
            world.Carry({ { HEAVY_WOOL, 20 }, { WOOL, 20 } })
            world.Type("SellCommand", "direct")
            Equal(world.Held(2), WOOL .. ":20", label .. "direct: nothing is sold from the listing of other bags")
            world.Type("SellCommand", "")
            world.Type("SellCommand", "direct")
            Equal(world.Held(2), nil, label .. "direct: the first of the listing is sold")
            Equal(world.Held(1), HEAVY_WOOL .. ":20", label .. "direct: and nothing else")

            -- Nothing happens, and the game asks.
            world.Carry({ { SCRAP, 1 }, { SCRAP, 2 } })
            world.sale = "nothing"
            world.Type("SellCommand", "item " .. SCRAP)
            run = T.db.transfers.sells[#T.db.transfers.sells]
            Check(run.sold == 0 and run.sales[1].result == "nothing happened" and #run.sales == 1,
                label .. "nothing: said as that, and the run stops")
            world.sale = "asks"
            world.Type("SellCommand", "item " .. SCRAP)
            run = T.db.transfers.sells[#T.db.transfers.sells]
            Check(run.sold == 0 and run.sales[1].result == "confirm" and #run.sales == 1,
                label .. "asks: the game's question stops the run")
            Check(type(run.sales[1].slotLines) == "table", label .. "asks: with the lines of the slot's tooltip")
            Equal(world.Held(1), SCRAP .. ":1", label .. "asks: the pile is not sold")

            -- The window closes between two sales: the second pile is not used.
            world.sale = "goes"
            local before = #world.used
            world.keyPress = true
            T.SellCommand("item " .. SCRAP)
            world.keyPress = false
            world.client:TickUntil(function() return #world.used > before end, 10)
            world.Merchant(false)
            world.client:TickUntil(function() return not T.IsBusy() end, 30)
            Equal(#world.used, before + 1, label .. "closed: no call once the merchant's window is gone")
            run = T.db.transfers.sells[#T.db.transfers.sells]
            Equal(run.stopped, "the merchant's window closed", label .. "closed: and the run says why it stopped")
            for _, use in ipairs(world.used) do
                Check(use.merchant, label .. "closed: every call was made with a merchant open")
            end
            world.NoErrors(label .. "refused")
        end

        ------------------------------------------------------------------------------------
        -- Mail
        ------------------------------------------------------------------------------------
        do
            local world = Start(flavor)
            local T = world.T
            world.Carry({ { BOUND, 1 }, { SCRAP, 4 }, { SCRAP, 7 } })

            world.Type("MailCommand", "Zzalt " .. SCRAP)
            Equal(world.Printed("open a mailbox first"), 1, label .. "mail: not without a mailbox")
            world.Mailbox(true)
            world.Type("MailCommand", "")
            Equal(world.Printed("Zzalt (the client: " .. ALT .. "); Zzbank (the client: " .. BANK .. ")."), 1,
                label .. "mail: the realm's other toons are listed with the client's names for them, the played one not")
            Equal(world.listAsked, 128, label .. "mail: the client is asked for the account's characters alone")
            local names = T.db.transfers.names[T.GetToon().key]
            Check(names ~= nil and names.account.Zzalt[1] == ALT and names.unitName[1] == TOON.name and
                names.unitName[2] == (flavor == "forever" and "Ownname" or nil),
                label .. "mail: and what the client says of names is kept")
            world.Type("MailCommand", "Stranger " .. SCRAP)
            Equal(world.Printed("Stranger is no toon of this realm"), 1, label .. "mail: a name the addon has no record of is refused")
            world.Type("MailCommand", TOON.name .. " " .. SCRAP)
            Equal(world.Printed(TOON.name .. " is no toon of this realm"), 1, label .. "mail: and so is the toon that is played")
            world.Type("MailCommand", "Zzalt " .. BOUND)
            Equal(world.Printed("no unbound pile of item " .. BOUND), 1, label .. "mail: a bound pile is not taken")
            Equal(world.sendCalls, nil, label .. "mail: nothing was sent by any of these")
            Equal(#T.db.transfers.mails, 0, label .. "mail: and nothing recorded")

            -- Typed in small letters: sent by the record's spelling.
            world.Type("MailCommand", "zzalt " .. SCRAP)
            Equal(#world.sent, 1, label .. "sent: one mail")
            Check(world.sent[1].target == ALT and world.sent[1].id == SCRAP and world.sent[1].count == 4,
                label .. "sent: the first unbound pile, to the toon as the client names it")
            Equal(world.subject, "Test Scrap", label .. "sent: under the item's name")
            local record = T.db.transfers.mails[1]
            Check(record.result == "sent" and record.how == "timer" and record.confirm == nil and record.confirmed == nil,
                label .. "sent: recorded as sent from a timer with no question")
            Check(record.steps.pickup and record.steps.attach and record.steps.send, label .. "sent: every step took")
            Check(record.sentBefore == 0 and record.friend == false and record.targetRecords == 1 and record.postage == 30,
                label .. "sent: with what is known of the toon, and the postage")
            Check(record.target == ALT and record.targetFirst == "Zzalt" and record.nameBy == "client",
                label .. "sent: with the name it went to, the record's, and that the client gave it")
            Equal(record.startedMs, nil, label .. "sent: the stopwatch's reading is not kept")

            -- The game asks, and the player accepts.
            world.mail = "asks"
            world.friends[BANK] = true
            world.keyPress = true
            T.MailCommand("Zzbank " .. SCRAP)
            world.keyPress = false
            world.client:TickUntil(function() return world.asked ~= nil end, 10)
            Equal(world.asked, BANK, label .. "asks: the game's question came")
            world.client:Tick(40)
            Check(T.IsBusy(), label .. "asks: the probe waits for the answer")
            world.Accept()
            world.client:TickUntil(function() return not T.IsBusy() end, 10)
            record = T.db.transfers.mails[2]
            Check(record.result == "sent" and record.confirmed == true and type(record.confirm) == "number",
                label .. "asks: sent after the confirmation, with when it came")
            Check(record.friend == true and record.sentBefore == 0, label .. "asks: a friend, and nothing sent to it before")

            -- Declined: the pile is left where the game's question has it.
            world.Carry({ { SCRAP, 4 }, { SCRAP, 7 } })
            world.Type("MailCommand", "Zzalt " .. SCRAP, 90)
            record = T.db.transfers.mails[3]
            Equal(record.result, "confirmation declined or not answered", label .. "declined: said as that")
            Check(record.leftAttached == true and world.attached[1] ~= nil, label .. "declined: the pile is not taken from under the question")
            Equal(record.sentBefore, 1, label .. "declined: one mail went to that toon before")
            world.Type("MailCommand", "Zzalt " .. SCRAP)
            Equal(world.Printed("something is attached to the unsent mail"), 1, label .. "declined: no second mail over the first")
            world.Type("MailCommand", "clear")
            Equal(world.attached[1], nil, label .. "clear: the pile is taken back")
            Equal(world.Held(1), SCRAP .. ":4", label .. "clear: and is in its slot")

            -- A mail that fails, and one that is refused: the pile goes back.
            world.mail = "fails"
            world.Type("MailCommand", "Zzalt " .. SCRAP)
            record = T.db.transfers.mails[4]
            Check(record.result == "failed" and record.errorText == "Cannot find mail recipient." and record.detached == true,
                label .. "fails: with the game's words, and the pile taken back")
            Check(world.attached[1] == nil and world.bags[1].locked == nil, label .. "fails: nothing attached, nothing locked")
            world.mail = "keyPress"
            world.Type("MailCommand", "Zzalt " .. SCRAP)
            record = T.db.transfers.mails[5]
            Check(record.result == "refused at send" and record.forbiddenCall == "CaerdonWardrobe_Tests: SendMail()",
                label .. "refused: at the call that was refused")
            Check(world.attached[1] == nil and world.cursor == nil, label .. "refused: nothing attached, nothing on the cursor")
            world.Type("MailCommand", "Zzalt " .. SCRAP .. " direct")
            record = T.db.transfers.mails[6]
            Check(record.result == "sent" and record.how == "direct", label .. "direct: sent with the key press behind it")
            Equal(world.sent[#world.sent].count, 4, label .. "direct: the pile of four")
            world.mail = "refusedAtPickup"
            world.Type("MailCommand", "Zzalt " .. SCRAP)
            record = T.db.transfers.mails[7]
            Check(record.result == "refused at pickup" and record.steps.attach == nil and record.steps.send == nil,
                label .. "pickup: a refusal at the first call ends it there")

            -- The mailbox closes before the timer.
            world.mail = "goes"
            local calls = world.sendCalls
            world.keyPress = true
            T.MailCommand("Zzalt " .. SCRAP)
            world.keyPress = false
            world.Mailbox(false)
            world.client:TickUntil(function() return not T.IsBusy() end, 10)
            Equal(world.sendCalls, calls, label .. "closed: nothing is sent once the mailbox is gone")
            Equal(#T.db.transfers.mails, 7, label .. "closed: and nothing recorded")
            -- A mailbox that closes as WoW Forever's does, with the interaction manager's
            -- word and no MAIL_CLOSED, is closed all the same.
            world.Mailbox(true)
            world.mailShown = false
            world.client:Fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", world.client.env.Enum.PlayerInteractionType.Merchant)
            local before = world.Printed("open a mailbox first")
            world.client:Fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", world.client.env.Enum.PlayerInteractionType.MailInfo)
            world.keyPress = true
            T.MailCommand("Zzalt " .. SCRAP)
            world.keyPress = false
            world.client:TickUntil(function() return not T.IsBusy() end, 10)
            Equal(world.Printed("open a mailbox first"), before + 1, label .. "closed: a mailbox closed by the game's own word alone is closed")
            Equal(world.sendCalls, calls, label .. "closed: and nothing is sent after it")
            world.NoErrors(label .. "mail")
        end
    end

    -- Two names: which one a mail goes to.
    do
        local world = Start("forever")
        local T = world.T
        world.Carry({ { SCRAP, 1 }, { SCRAP, 2 }, { SCRAP, 3 }, { SCRAP, 4 }, { SCRAP, 5 }, { SCRAP, 6 } })
        world.Mailbox(true)

        -- A second name typed: the client's spelling of the one it lists.
        world.Type("MailCommand", "zzalt farname " .. SCRAP)
        Equal(world.sent[1] and world.sent[1].target, "Zzalt Farname", "names: a second name typed is sent as the client spells it")
        world.Type("MailCommand", "Zzalt-Farname " .. world.client.env.C_Container.GetContainerItemLink(0, 2))
        Equal(world.sent[2] and world.sent[2].target, "Zzalt Farname", "names: and so are the two joined as a link joins them, before a link")
        world.Type("MailCommand", "Zzalt Wrongname " .. SCRAP)
        Equal(#world.sent, 2, "names: a second name the client does not list for the toon is not sent to")
        Equal(world.Printed("the client lists no character of this account as Zzalt Wrongname; it has Zzalt Farname."), 1,
            "names: and it says what the client has")

        -- Two characters of one first name.
        world.account = { "Zzalt Farname", "Zzalt Elsename", "Zzbank Othername" }
        world.Type("MailCommand", "Zzalt " .. SCRAP)
        Equal(#world.sent, 2, "names: of two with one first name none is picked")
        Equal(world.Printed("the client lists several characters of this account for Zzalt: Zzalt Farname, Zzalt Elsename."), 1,
            "names: both are named")
        world.Type("MailCommand", "Zzalt Elsename " .. SCRAP)
        Equal(world.sent[3] and world.sent[3].target, "Zzalt Elsename", "names: the one that is said is sent to")

        -- A client that lists nothing: the second name is the player's word, and is asked for.
        world.account = {}
        world.Type("MailCommand", "Zzalt " .. SCRAP)
        Equal(#world.sent, 3, "names: with nothing listed and no second name nothing is sent")
        Equal(world.Printed("toons have a second name here and the client lists none of this account for Zzalt."), 1,
            "names: and the second name is asked for")
        world.Type("MailCommand", "Zzalt Farname " .. SCRAP)
        Equal(world.sent[4] and world.sent[4].target, "Zzalt Farname", "names: with it, the mail goes to the two as typed")
        Equal(T.db.transfers.mails[#T.db.transfers.mails].nameBy, "typed", "names: which the record says")
        world.Type("MailCommand", "Stranger Farname " .. SCRAP)
        Equal(#world.sent, 4, "names: a first name the addon has no record of is refused, whatever its second")

        -- Records filed under both names, as the addon files a toon that has two.
        local records = world.client.env.CaerdonLearnerData[TOON.realm]
        records["Zzthird Aname"], records["Zzthird Bname"] = {}, {}
        world.Type("MailCommand", "Zzthird " .. SCRAP)
        Equal(#world.sent, 4, "names: of two records of one first name none is picked")
        Equal(world.Printed("the addon has records of several toons called Zzthird: Zzthird Aname, Zzthird Bname."), 1,
            "names: both are named")
        world.account = { "Zzthird Othername" }
        world.Type("MailCommand", "Zzthird Bname " .. SCRAP)
        Equal(#world.sent, 4, "names: a record's second name the client does not list is not sent to")
        records["Zzthird Aname"] = nil
        world.Type("MailCommand", "Zzthird " .. SCRAP)
        Equal(#world.sent, 4, "names: nor where the record alone says it")
        Equal(world.Printed("the addon's record is of Zzthird Bname, and the client lists no character of this account by that name; it has Zzthird Othername."), 1,
            "names: and it says what the record and the client have")
        world.account = { "Zzthird Bname" }
        world.Type("MailCommand", "Zzthird " .. SCRAP)
        Equal(world.sent[5] and world.sent[5].target, "Zzthird Bname", "names: a record filed under both names needs no second name typed")
        Equal(T.db.transfers.mails[#T.db.transfers.mails].targetRecord, "Zzthird Bname", "names: and the mail's record says which record it was")
        records["Zzthird Bname"] = nil

        -- The first name alone, as the addon's records have it: what a Forever client answered.
        world.twoNames = false
        world.Type("MailCommand", "Zzalt " .. SCRAP)
        world.twoNames = true
        Equal(#world.sent, 6, "names: (the last pile went while toons had one name)")
        world.Carry({ { SCRAP, 6 } })
        local sendMail = world.client.env.SendMail
        world.client.env.SendMail("Zzalt", "Test Scrap", "")
        Equal(#world.sent, 6, "names: the world refuses a mail to a first name alone")
        world.NoErrors("names")
    end

    -- What left a list of rows and what came, where rows are alike.
    do
        local world = Start("forever")
        local Difference = world.T.BuybackDifference
        local gone, come = Difference({ "1:1", "1:1", "2:5" }, { "1:1", "2:5", "3:1" })
        Check(#gone == 1 and gone[1].row == "1:1" and #come == 1 and come[1].row == "3:1" and come[1].at == 3,
            "difference: one of two alike has gone, and the new one is named with its place")
        Check(gone[1].alike == 2 and come[1].alike == nil,
            "difference: the one that went says two were alike, so its place is no finding")
        gone, come = Difference({ "1:1", "1:1" }, { "1:1", "1:1" })
        Check(#gone == 0 and #come == 0, "difference: alike rows before and after are no difference")
        gone, come = Difference({}, { "4:2" })
        Check(#gone == 0 and #come == 1 and come[1].at == 1, "difference: a first row")
    end
end
