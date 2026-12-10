-- Spare bags kept for the bank's bag slots (CaerdonBagSlots.lua).
--
-- On WoW Forever the bank's tabs after the first are bag slots that are bought and hold one of
-- the toon's bags. An ordinary bag that is a spare for the worn slots is no spare while the
-- bank has a place for it. A bought slot with no bag or with a smaller ordinary bag is a
-- place to fill now, and the bag has the star for it. A slot still to be bought, for a bag as
-- big as the smallest ordinary bag worn, keeps it with no icon. One bag for a place, the
-- biggest first. Like against like: the reagent bag, a quiver and a
-- profession bag are no measure and no place.
--
-- The first case is a Forever client's own (one export of 2026-12-09, a hunter of 60, the bank
-- closed and never opened that session): the worn bags and their kinds and sizes, the bank's
-- four tabs bought of nine with the bag in each as the client named it, and the Explorer's
-- Knapsack with its item values and tooltip lines. Of the other bags of that export only the
-- item ID, class, subclass and size are the client's; their levels and prices are made up,
-- and so is a quiver's equip location, which nothing here reads. The bags from TEST_SMALL on
-- are made up altogether. Every other state of the bank (a slot emptied, every slot bought, a
-- smaller bag, a herb bag or a bag with no size line in one) is made up from that one reading.
--
-- Nothing here was seen in a retail client; the retail run says that the rule asks nothing a
-- retail client lacks and leaves the verdict as it was.
--
-- Real code: the addon's item side, core and features/DebugFrame.lua, Blizzard's base files
-- from the mirror.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local function Bag(name, slots, more)
        local item = { name = name, quality = 1, level = 35, minLevel = 0, type = "Container", subType = "Bag",
            stack = 1, equipLoc = "INVTYPE_BAG", price = 2500, classID = 1, subClassID = 0, slots = slots,
            tooltip = { { text = slots .. " Slot Bag", type = 0 } } }
        for key, value in pairs(more or {}) do
            item[key] = value
        end
        return item
    end

    local KNAPSACK, MAGEWEAVE, SATCHEL, JOURNEYMAN, QUIVER, REAGENT, BANK_TAB = 11324, 10051, 260307, 3914, 7371, 253664, 242709
    local TEST_SMALL, TEST_TWELVE, TEST_HERB, TEST_HERB_BIG, TEST_UNREAD = 960301, 960302, 960303, 960304, 960305
    local ITEMS = {
        [KNAPSACK] = Bag("Explorer's Knapsack", 14, { level = 45, bindType = 1, price = 6250,
            tooltip = { { text = "Unique", type = 0 }, { text = "14 Slot Bag", type = 0 } } }),
        [MAGEWEAVE] = Bag("Red Mageweave Bag", 14),
        [SATCHEL] = Bag("Hyjal Postal Satchel", 18),
        [JOURNEYMAN] = Bag("Journeyman's Backpack", 14),
        [QUIVER] = Bag("Heavy Quiver", 14, { type = "Quiver", subType = "Quiver", equipLoc = "INVTYPE_QUIVER",
            classID = 11, subClassID = 2, tooltip = { { text = "14 Slot Quiver", type = 0 } } }),
        [REAGENT] = Bag("Linen Reagent Bag", 6, { subType = "Reagent Bag", subClassID = 11,
            tooltip = { { text = "6 Slot Reagent Bag", type = 0 } } }),
        -- The bank's own tab, as the client names what is in the first tab's bag slot.
        [BANK_TAB] = Bag("Character Bank Tab Bag (DNT)", 48),
        -- Made up from here on.
        [TEST_SMALL] = Bag("Test Small Bag", 8),
        [TEST_TWELVE] = Bag("Test Twelve Bag", 12),
        [TEST_HERB] = Bag("Test Herb Bag", 12, { subType = "Herb Bag", subClassID = 2,
            tooltip = { { text = "12 Slot Herb Bag", type = 0 } } }),
        [TEST_HERB_BIG] = Bag("Test Big Herb Bag", 20, { subType = "Herb Bag", subClassID = 2,
            tooltip = { { text = "20 Slot Herb Bag", type = 0 } } }),
        -- A bag whose tooltip does not say its room (as while its text is not loaded).
        [TEST_UNREAD] = Bag("Test Unread Bag", 14, { tooltip = { { text = "Unique", type = 0 } } }),
    }

    -- The hunter's worn bags: three ordinary ones, a quiver, and the reagent bag.
    local WORN = { MAGEWEAVE, MAGEWEAVE, SATCHEL, QUIVER, REAGENT }
    local BANK_SLOTS_BAG = -2

    -- bankTakesBags: false for a client whose bank's tabs take no bag (retail).
    local function Start(flavor, bankTakesBags)
        local carried, worn = {}, WORN
        -- The bank: tabs bought, the most there are, and the bag in each bought tab's slot.
        local bank = { tabs = 4, most = 9, bags = { BANK_TAB, MAGEWEAVE, MAGEWEAVE, JOURNEYMAN } }
        local toon = { name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER", race = "Dwarf",
            faction = "Alliance", level = 60 }
        local game = H.StockGame(toon, ITEMS)
        local hyperlink = game.names["C_TooltipInfo.GetHyperlink"]

        local function Place(location)
            if type(location) == "table" and location.IsBagAndSlot and location:IsBagAndSlot() then
                local bag, slot = location:GetBagAndSlot()
                if bag == 0 then
                    return carried[slot]
                elseif bag == BANK_SLOTS_BAG and bankTakesBags and slot <= bank.tabs then
                    return bank.bags[slot]
                end
            end
        end
        game:Set("C_Item.DoesItemExist", function(location) return Place(location) ~= nil end)
        game:Set("C_Item.GetItemLink", function(location) return Place(location) and game.Link(Place(location)) end)
        game:Set("C_Item.GetItemID", function(location) return Place(location) end)
        game:Set("C_Item.GetItemQuality", function(location) return Place(location) and 1 end)
        game:Set("C_Item.GetItemName", function(location) return Place(location) and ITEMS[Place(location)].name end)
        game:Set("C_Item.IsBound", function() return false end)
        game:Set("C_Item.GetItemGUID", function(location)
            local bag, slot = location:GetBagAndSlot()
            return Place(location) and ("Item-1-0-0000" .. bag .. "00" .. slot) or nil
        end)
        -- The worn bags are containers 1 to 5; what lies in the bags is in the backpack.
        game:Set("GetInventoryItemID", function(_, inventorySlot) return worn[inventorySlot - 30] end)
        game:Set("C_Container.GetContainerNumSlots", function(bag)
            if bag == 0 then
                return 16
            end
            return worn[bag] and ITEMS[worn[bag]].slots or 0
        end)
        game:Set("C_Container.GetContainerNumFreeSlots", function(bag)
            return 0, worn[bag] == QUIVER and 1 or 0
        end)
        game:Set("C_Container.GetContainerItemID", function(bag, slot) return bag == 0 and carried[slot] or nil end)
        game:Set("C_Container.GetContainerItemLink", function(bag, slot)
            return bag == 0 and carried[slot] and game.Link(carried[slot]) or nil
        end)
        game:Set("C_Container.GetContainerItemInfo", function(bag, slot)
            local id = bag == 0 and carried[slot] or nil
            return id and { itemID = id, stackCount = 1, hyperlink = game.Link(id), isLocked = false,
                quality = 1, isReadable = false, hasLoot = false, isBound = false } or nil
        end)
        game:Set("C_Container.GetContainerItemPurchaseInfo", function() return nil end)
        game:Set("C_Container.GetContainerItemQuestInfo", function() return { isQuestItem = false, isActive = false } end)
        game:Set("C_TooltipInfo.GetBagItem", function(bag, slot)
            return bag == 0 and carried[slot] and hyperlink(game.Link(carried[slot])) or nil
        end)
        game:Set("C_Item.GetItemCount", function(itemID)
            local count = 0
            for _, id in pairs(carried) do
                count = count + (id == itemID and 1 or 0)
            end
            return count
        end)
        game:Set("CONTAINER_SLOTS", "%d Slot %s")
        -- The bank, as a client answers with its window closed: the numbers, and no tab's data.
        game:Set("C_Bank.FetchNumPurchasedBankTabs", function(bankType) return bankType == 0 and bank.tabs or 0 end)
        game:Set("C_Bank.FetchPurchasedBankTabData", function() return {} end)
        game:Set("C_Bank.FetchPurchasedBankTabIDs", function() return {} end)
        game:Set("C_Bank.FetchNextPurchasableBankTabData", function() return nil end)
        game:Set("C_Bank.CanViewBank", function() return false end)
        game:Set("C_Bank.CanUseBank", function() return false end)
        game:Set("C_Bank.HasMaxBankTabs", function() return bank.tabs >= bank.most end)
        game:Set("C_Bank.CanPurchaseBankTab", function() return false end)
        if bankTakesBags then
            game:Set("C_Bank.ShouldUsePlayerBagsInBank", function() return true end)
            game:Set("C_Bank.FetchMaxNumBankTabs", function(bankType) return bankType == 0 and bank.most or 0 end)
            game:Set("C_Bank.BankBagTypeAndIDToInvSlot", function(_, index) return 62 + index end)
        end
        -- What the rest of the export asks for and this client has no answer to.
        game:Set("C_AddOns.GetAddOnInfo", function(name) return name, name, "", true, nil, "INSECURE" end)
        game:Set("PLAYER_FACTION_GROUP", { [0] = "Horde", [1] = "Alliance" })

        local client = H.Client.New({ flavor = flavor, provider = game })
        game.client = client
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
        Equal(#client.errors, 0, flavor .. ": no error reached the error handler at the start")

        local world = { client = client, refreshes = 0, config = client.env.CaerdonWardrobeConfig, bank = bank }
        local core = client.env.CaerdonWardrobe
        local refreshItems = core.RefreshItems
        function core:RefreshItems(...)
            world.refreshes = world.refreshes + 1
            return refreshItems(self, ...)
        end

        local function Loaded(item)
            local loaded = false
            item:ContinueOnItemLoad(function() loaded = true end)
            client:TickUntil(function() return loaded end, 10)
            return item
        end
        local function Judge(item)
            local ready, status
            client:TickUntil(function()
                ready, status = item:GetCaerdonStatus()
                return ready
            end, 10)
            return status, item:GetBagSlotInfo(), item:GetStatusCacheKey()
        end
        -- The bags lying in the backpack's slots, in that order.
        function world.Carry(ids)
            carried = ids
            client:Fire("BAG_UPDATE_DELAYED")
            client:Tick(5)
        end
        function world.Wear(ids)
            worn = ids
            client:Fire("BAG_UPDATE_DELAYED")
            client:Tick(5)
        end
        -- The bank changed while its window was open: the event a slot's change brings.
        function world.BankChanged(event)
            client:Fire(event or "PLAYERBANKSLOTS_CHANGED", 1)
            client:Tick(5)
        end
        -- The item by its ID alone: a copy that lies in no slot (a vendor's, an auction).
        function world.Status(itemID)
            return Judge(Loaded(client.env.CaerdonItem:CreateFromItemID(itemID)))
        end
        function world.Slot(slot)
            return Judge(Loaded(client.env.CaerdonItem:CreateFromBagAndSlot(0, slot)))
        end
        function world.Refresh()
            core:RefreshItems("test")
            client:Tick(5)
        end
        -- The export's [Bag Slots] section of the bag in a slot, its lines joined.
        function world.Export(slot)
            local feature = core:GetFeature("DebugFrame")
            local payload = feature:BuildClipboardPayload(Loaded(client.env.CaerdonItem:CreateFromBagAndSlot(0, slot)))
            local section, inside = {}, false
            for line in (payload .. "\n"):gmatch("(.-)\n") do
                if line == "[Bag Slots]" then
                    inside = true
                elseif inside and (line == "" or line:sub(1, 1) == "[") then
                    break
                elseif inside then
                    section[#section + 1] = (line:gsub("^%s+", ""))
                end
            end
            return table.concat(section, "; ")
        end
        function world.NoErrors(label)
            Equal(#client.errors, 0, label .. ": no error reached the error handler")
            for _, message in ipairs(client.errors) do
                print("        error: " .. tostring(message))
            end
        end
        return world
    end

    ------------------------------------------------------------------------------------
    -- Forever: the hunter's bags and bank, as the client said them
    ------------------------------------------------------------------------------------
    do
        local world = Start("forever", true)
        local bank = world.bank
        Equal(world.config.Icon.ShowSpareBags, true, "the option is on by default")

        world.Carry({ KNAPSACK })
        local status, info, key = world.Slot(1)
        Check(status ~= "sellable", "a bag as big as the smallest worn is kept while a bank slot is to be bought (" ..
            tostring(status) .. ")")
        Equal(info.isSpare, false, "it is no spare")
        Equal(info.isUpgrade, false, "and no upgrade: it gets no icon from this")
        Check(status ~= "own", "so it has no star (" .. tostring(status) .. ")")
        Equal(info.bankPlace, "unbought", "kept for a slot still to be bought")
        Equal(info.reason, "a spare for the worn slots, kept for the bank: a bag slot there is still to be bought, " ..
            "and it is as big as the smallest bag worn (14 slots)", "and says why")
        Equal(key:sub(-3), "|bl", "the kept bag's slot is marked in its key")
        local export = world.Export(1)
        Check(export:find("The Bank's Place For It: kept for a bag slot still to be bought (held as the spare bag in this slot)", 1, true),
            "the export says it is kept: " .. export)
        Check(export:find("Bank's Bag Slots, As The Rule Reads Them: 3 bought (0 with no bag, 0 with one not known yet), " ..
            "5 still to buy; the smallest ordinary bag worn: 14 slots", 1, true), "and what the rule read of the bank")
        Check(not export:find("Character Bank Tab Bag", 1, true) or
            not export:find("As The Rule Reads Them[^;]*; %- bag slot 1:"), "the bank's own tab is no bag slot")

        -- The reagent bag of 6 is no measure: a bag of 8 or 12 is smaller than the bags worn.
        world.Carry({ TEST_SMALL, TEST_TWELVE })
        status, info, key = world.Slot(1)
        Equal(status, "sellable", "a bag of 8 is not kept for a slot to be bought, whatever the reagent bag holds")
        Equal(info.reason, "would improve none of the slots it fits (the smallest bag there: bag, 14 slots); " ..
            "and the bank has no place for it", "and says why")
        Check(not key:find("|b", 1, true), "and its key has no mark")
        Equal((world.Slot(2)), "sellable", "nor is a bag of 12")

        -- Every slot bought, a bag as big in each: nothing is kept.
        bank.tabs, bank.bags = 9, { BANK_TAB, MAGEWEAVE, MAGEWEAVE, JOURNEYMAN, MAGEWEAVE, MAGEWEAVE, MAGEWEAVE, MAGEWEAVE,
            MAGEWEAVE }
        world.Carry({ KNAPSACK })
        Equal((world.Slot(1)), "sellable", "with every bank slot bought and filled as well, the bag is a spare")

        -- A bag taken out of a bank slot: the bank's event refreshes, and the bag has a place.
        local before = world.refreshes
        bank.bags[5] = nil
        world.BankChanged()
        Check(world.refreshes > before, "a bank slot emptied refreshes")
        status, info, key = world.Slot(1)
        Equal(status, "own", "a bought slot with no bag is a place to fill now: the bag has the star")
        Equal(info.bankPlace, "free", "and the place is named")
        Equal(info.isUpgrade, true, "it belongs in a slot")
        Equal(info.reason, "a spare for the worn slots that belongs in the bank: a bag slot bought there has no bag in it",
            "and says why")
        Equal(key:sub(-3), "|bn", "with a mark of its own in its key")
        Check(world.Export(1):find("The Bank's Place For It: a bought bag slot with no bag in it, to fill now", 1, true),
            "the export says so")
        -- The option for bags that belong in a slot off: no star, and no sale either.
        world.config.Icon.ShowBagUpgrades = false
        world.Refresh()
        status = world.Slot(1)
        Check(status ~= "own" and status ~= "sellable", "the upgrade option off: neither star nor sale (" ..
            tostring(status) .. ")")
        world.config.Icon.ShowBagUpgrades = true
        world.Refresh()

        -- One place, two bags: the bigger has it.
        world.Carry({ TEST_SMALL, KNAPSACK })
        status, info = world.Slot(2)
        Equal(info.bankPlace, "free", "of two bags the bigger has the one place")
        Equal(status, "own", "and the star")
        Equal((world.Slot(1)), "sellable", "and the smaller is a spare")
        -- A small bag alone has it: an empty slot bought takes any bag.
        world.Carry({ TEST_SMALL })
        status, info = world.Slot(1)
        Equal(info.bankPlace, "free", "a bought slot with no bag takes a bag of any size")
        Equal(status, "own", "with the star")
        -- A copy in no slot (a vendor's) has the star for the empty slot once nothing carried takes it.
        Equal((world.Status(TEST_SMALL)), "sellable", "a vendor's bag as big comes after the carried one that takes the slot")
        Equal((world.Status(MAGEWEAVE)), "own", "a bigger one comes before it: it would be the bag for the slot")
        world.Carry({})
        Equal((world.Status(MAGEWEAVE)), "own", "with none carried, a vendor's bag has the star for the empty bank slot")

        -- A smaller ordinary bag in a bank slot is a place; a herb bag is none.
        bank.bags[5] = TEST_TWELVE
        world.Carry({ KNAPSACK })
        world.BankChanged()
        status, info = world.Slot(1)
        Equal(status, "own", "a bank slot with a smaller bag is a place to fill now: the star")
        Equal(info.bankPlace, "smaller", "and the place is named")
        Equal(info.replacesBankSlot, 5, "with the slot")
        Equal(info.reason, "a spare for the worn slots that belongs in the bank: bigger than the bag in its bag slot 5 (12 slots)",
            "in the reason too")
        bank.bags[5] = TEST_HERB
        world.BankChanged()
        Equal((world.Slot(1)), "sellable", "a herb bag in a bank slot is no place for an ordinary bag, smaller or not")
        -- A bag there whose room is not known yet: the carried bag is kept, and no star is claimed.
        bank.bags[5] = TEST_UNREAD
        world.BankChanged()
        status, info = world.Slot(1)
        Equal(info.bankPlace, "unknown", "a bank slot whose bag's room is not known keeps the bag")
        Check(status ~= "own" and status ~= "sellable", "with neither star nor sale (" .. tostring(status) .. ")")

        -- Two bags of one link and one slot to buy: the first has it, and the two do not
        -- share a verdict. A copy in no slot comes after both.
        bank.tabs, bank.bags = 8, { BANK_TAB, MAGEWEAVE, MAGEWEAVE, JOURNEYMAN, MAGEWEAVE, MAGEWEAVE, MAGEWEAVE, MAGEWEAVE }
        world.Carry({ MAGEWEAVE })
        world.BankChanged("BANK_TABS_CHANGED")
        Check((world.Slot(1)) ~= "sellable", "one bag carried has the one slot to be bought")
        Equal((world.Status(MAGEWEAVE)), "sellable", "and a copy of it in no slot comes after the carried one")
        world.Carry({ MAGEWEAVE, MAGEWEAVE })
        local first, _, firstKey = world.Slot(1)
        local second, _, secondKey = world.Slot(2)
        Check(first ~= "sellable" and first ~= "own", "of two bags of one link, the first is kept for the one slot to be bought")
        Equal(second, "sellable", "and the second is a spare")
        Check(firstKey ~= secondKey, "the two have a cache entry each")
        Equal((world.Status(MAGEWEAVE)), "sellable", "a copy in no slot comes after the carried ones")
        world.Carry({})
        status, info = world.Status(MAGEWEAVE)
        Check(status ~= "sellable", "with none carried, a copy in no slot is held for the slot to be bought")
        Equal(info.bankPlace, "unbought", "and says so")
        Equal(info.bankJudged, "one more bag, after the spare bags carried", "as one more bag")

        -- Two bags of one link, an empty slot and a slot to buy: a star and a bag kept, an
        -- entry each.
        bank.bags[5] = nil
        world.Carry({ MAGEWEAVE, MAGEWEAVE })
        world.BankChanged()
        first, _, firstKey = world.Slot(1)
        second, _, secondKey = world.Slot(2)
        Equal(first, "own", "of two bags of one link, the first has the star for the empty slot")
        Check(second ~= "own" and second ~= "sellable", "and the second is kept for the slot to be bought (" ..
            tostring(second) .. ")")
        Equal(firstKey:sub(-3), "|bn", "the first is marked as one with a place now")
        Equal(secondKey:sub(-3), "|bl", "the second as one kept for later")
        bank.bags[5] = MAGEWEAVE
        world.BankChanged()

        -- No ordinary bag worn: nothing says what a bought slot is worth a bag of.
        world.Wear({ TEST_HERB_BIG, TEST_HERB_BIG, TEST_HERB_BIG, QUIVER, REAGENT })
        world.Carry({ KNAPSACK })
        status, info = world.Slot(1)
        Equal(info.bankPlace, nil, "with no ordinary bag worn, no bag is kept for a slot to be bought")
        Equal(status, "sellable", "and it is the spare the worn slots make it")

        -- The option off: no sell icon either way.
        world.Wear(WORN)
        world.config.Icon.ShowSpareBags = false
        bank.tabs = 9
        bank.bags[9] = MAGEWEAVE
        world.BankChanged("BANK_TABS_CHANGED")
        world.Refresh()
        Check((world.Slot(1)) ~= "sellable", "the option off: no spare is marked")
        world.config.Icon.ShowSpareBags = true

        world.NoErrors("forever")
    end

    ------------------------------------------------------------------------------------
    -- Retail: the bank's tabs take no bag, and the verdict is the worn slots'
    ------------------------------------------------------------------------------------
    do
        local world = Start("retail", false)
        world.Carry({ KNAPSACK })
        local status, info, key = world.Slot(1)
        Equal(status, "sellable", "retail: a bag no bigger than the worn ones is a spare")
        Equal(info.bankJudged, nil, "retail: the bank is not asked")
        Check(not key:find("|b", 1, true), "retail: and no key is marked")
        Check(world.Export(1):find("Bank's Bag Slots, As The Rule Reads Them: none (this client's bank takes no bags)", 1, true),
            "retail: the export says so")
        world.NoErrors("retail")
    end
end
