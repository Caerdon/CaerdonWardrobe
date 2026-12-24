-- The auction verdict of a pile that is spare while other piles of its item are kept, and the
-- tooltip row that says what an auction icon goes by.
--
-- A stackable item is judged for the auction house on everything the toon owns. A pile the
-- item's quests leave over, or an outgrown pile of potions beside piles that are kept, was
-- judged that way too, with the kept piles counted in, and they lifted it over the profit the
-- verdict asks for. Such a pile is judged on the spare piles alone
-- (CaerdonItemMixin:GetAuctionQuantity).
--
-- The game is hand-made: a hunter of 54 whose least profit is 13s 50c, an auction addon with a
-- price for each item, a quest in the log that takes ten of an ore. The two potions have a
-- Forever client's values (as in potions.lua); the ore, the quests and every price are made up.
-- The numbers are chosen so that the spare piles alone do not pay and everything owned would:
--   Superior Healing Potion, vendor 2s 50c, seen at 6s: one clears 2s 20c, six 16s 95c
--   Test Ore, vendor 10c, seen at 64c: 22 clear 10s, 34 clear 16s
--
-- Real code: the addon's item side and core, features/Tooltip.lua and the export, Blizzard's
-- base files from the mirror.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local TOON = { name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER", race = "Dwarf",
        faction = "Alliance", level = 54 }

    local ON_USE = 44
    local function Potion(name, level, minLevel, price, spellID, line)
        return { name = name, quality = 1, level = level, minLevel = minLevel, type = "Consumable", subType = "Potions",
            stack = 5, equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = price, classID = 0, subClassID = 1, bindType = 0,
            spell = { name = "Healing Potion", id = spellID },
            tooltip = { { text = line, type = ON_USE, r = 0, g = 1, b = 0, spellID = spellID } } }
    end
    local SUPERIOR, MAJOR, ORE = 3928, 13446, 970101
    local ITEMS = {
        [SUPERIOR] = Potion("Superior Healing Potion", 45, 35, 250, 4042, "Use: Restores 875 to 1,125 health."),
        [MAJOR] = Potion("Major Healing Potion", 55, 45, 1000, 17534, "Use: Restores 1,312 to 2,188 health."),
        [ORE] = { name = "Test Ore", quality = 1, level = 10, minLevel = 0, type = "Tradeskill", subType = "Metal & Stone",
            stack = 20, equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = 10, classID = 7, subClassID = 7, bindType = 0,
            tooltip = {} },
    }
    local PRICES = { [SUPERIOR] = 600, [MAJOR] = 2000, [ORE] = 64 }
    local BANK = 6
    local ORE_QUEST, POTION_QUEST = 8201, 8202
    local LOG = {
        { questID = ORE_QUEST, objectives = { { type = "item", text = "Test Ore: 0/10", numRequired = 10, numFulfilled = 0 } } },
        { questID = POTION_QUEST, objectives = { { type = "item", text = "Superior Healing Potion: 0/1", numRequired = 1,
            numFulfilled = 0 } } },
    }

    -- slots: [bag] = { { id, count }, ... }, changed by the test as it goes.
    -- quests: which of the log's two quests the toon is on.
    local function World(flavor, slots, quests)
        local world = { slots = slots, onQuest = quests or {} }
        local game = H.StockGame(TOON, ITEMS)
        local function Pile(bag, slot)
            return world.slots[bag] and world.slots[bag][slot] or nil
        end
        local function Place(location)
            if type(location) == "table" and location.IsBagAndSlot and location:IsBagAndSlot() then
                return Pile(location:GetBagAndSlot())
            end
        end
        local hyperlink = game.names["C_TooltipInfo.GetHyperlink"]
        game:Set("C_Item.DoesItemExist", function(location) return Place(location) ~= nil end)
        game:Set("C_Item.GetItemLink", function(location) return Place(location) and game.Link(Place(location)[1]) end)
        game:Set("C_Item.GetItemID", function(location) return Place(location) and Place(location)[1] end)
        game:Set("C_Item.GetItemQuality", function(location) return Place(location) and 1 end)
        game:Set("C_Item.GetItemName", function(location) return Place(location) and ITEMS[Place(location)[1]].name end)
        game:Set("C_Item.IsBound", function() return false end)
        game:Set("C_Item.GetItemGUID", function(location)
            local bag, slot = location:GetBagAndSlot()
            return Place(location) and ("Item-1-0-0000" .. bag .. "00" .. slot) or nil
        end)
        game:Set("C_Item.GetItemLocation", function(guid)
            local bag, slot = tostring(guid):match("^Item%-1%-0%-0000(%d)00(%d+)$")
            if bag and Pile(tonumber(bag), tonumber(slot)) then
                return world.client.env.ItemLocation:CreateFromBagAndSlot(tonumber(bag), tonumber(slot))
            end
        end)
        game:Set("C_Item.GetStackCount", function(location) return Place(location) and Place(location)[2] or 0 end)
        game:Set("C_Item.GetItemCount", function(itemID, includeBank)
            local count = 0
            for bag, piles in pairs(world.slots) do
                if bag ~= BANK or includeBank then
                    for _, pile in pairs(piles) do
                        if pile[1] == itemID then
                            count = count + pile[2]
                        end
                    end
                end
            end
            return count
        end)
        game:Set("C_Container.GetContainerNumSlots", function(bag) return world.slots[bag] and 20 or 0 end)
        game:Set("C_Container.GetContainerItemID", function(bag, slot)
            -- The bank's slots answer only while it is open.
            if bag == BANK and not world.bankOpen then
                return nil
            end
            return Pile(bag, slot) and Pile(bag, slot)[1] or nil
        end)
        game:Set("C_Container.GetContainerItemLink", function(bag, slot)
            return Pile(bag, slot) and game.Link(Pile(bag, slot)[1]) or nil
        end)
        game:Set("C_Container.GetContainerItemInfo", function(bag, slot)
            local pile = Pile(bag, slot)
            return pile and { itemID = pile[1], stackCount = pile[2], hyperlink = game.Link(pile[1]), isLocked = false,
                quality = 1, isReadable = false, hasLoot = false, isBound = false } or nil
        end)
        game:Set("C_Container.GetContainerItemPurchaseInfo", function() return nil end)
        game:Set("C_Container.GetContainerItemQuestInfo", function() return { isQuestItem = false, isActive = false } end)
        game:Set("C_TooltipInfo.GetBagItem", function(bag, slot)
            return Pile(bag, slot) and hyperlink(game.Link(Pile(bag, slot)[1])) or nil
        end)
        game:Set("C_Spell.GetSpellDescription", function(spellID)
            for _, item in pairs(ITEMS) do
                if item.spell and item.spell.id == spellID then
                    return (item.tooltip[1].text:gsub("^Use: ", ""))
                end
            end
        end)
        game:Set("C_Bank.FetchPurchasedBankTabIDs", function(bankType) return bankType == 0 and { BANK } or {} end)

        game:Set("Auctionator.API.v1.GetAuctionPriceByItemLink", function(_, link)
            return PRICES[tonumber(tostring(link):match("item:(%d+)"))]
        end)
        game:Set("Auctionator.API.v1.GetAuctionAgeByItemLink", function() return 0 end)
        game:Set("Auctionator.API.v1.RegisterForDBUpdate", function() end)
        -- The client's own money text has its coins as icons; here in letters.
        game:Set("GetMoneyString", function(copper)
            local parts = {}
            if copper >= 10000 then parts[#parts + 1] = math.floor(copper / 10000) .. "g" end
            if math.floor(copper / 100) % 100 > 0 then parts[#parts + 1] = (math.floor(copper / 100) % 100) .. "s" end
            if copper % 100 > 0 or #parts == 0 then parts[#parts + 1] = (copper % 100) .. "c" end
            return table.concat(parts, " ")
        end)

        game:Set("C_QuestLog.IsOnQuest", function(questID) return world.onQuest[questID] == true end)
        game:Set("C_QuestLog.IsQuestFlaggedCompleted", function() return false end)
        game:Set("C_QuestLog.GetTitleForQuestID", function(questID) return "Quest " .. tostring(questID) end)
        game:Set("C_QuestLog.IsQuestTrivial", function() return false end)
        game:Set("C_QuestLog.GetQuestDifficultyLevel", function() return 54 end)
        game:Set("GetQuestDifficultyColor", function() return { r = 1, g = 1, b = 0 } end)
        game:Set("HaveQuestData", function() return true end)
        game:Set("C_QuestLog.RequestLoadQuestByID", function() end)
        game:Set("C_QuestLog.GetNumQuestLogEntries", function() return #LOG end)
        game:Set("C_QuestLog.GetInfo", function(index)
            local entry = LOG[index]
            return entry and world.onQuest[entry.questID] and { questID = entry.questID, isHeader = false } or nil
        end)
        game:Set("C_QuestLog.GetQuestObjectives", function(questID)
            for _, entry in ipairs(LOG) do
                if entry.questID == questID then
                    return entry.objectives
                end
            end
        end)
        game:Set("C_QuestLog.IsWorldQuest", function() return false end)
        game:Set("QuestInfoFrame", {})
        game:Set("GetNumQuestRewards", function() return 0 end)
        game:Set("GetNumQuestChoices", function() return 0 end)
        game:Set("GetInstanceInfo", function() return "Elsewhere", "none" end)
        -- features/Tooltip.lua registers with it as it loads.
        game:Set("TooltipDataProcessor.AddTooltipPostCall", function() end)
        game:Set("TooltipDataProcessor.AddTooltipPreCall", function() end)
        game:Set("TooltipDataProcessor.AddLinePreCall", function() end)
        game:Set("TooltipUtil.GetDisplayedItem", function(tooltip)
            if tooltip.shownID then
                return ITEMS[tooltip.shownID].name, game.Link(tooltip.shownID)
            end
        end)
        game:Set("C_AddOns.GetAddOnInfo", function(name) return name, name, "", true, nil, "INSECURE" end)
        game:Set("PLAYER_FACTION_GROUP", { [0] = "Horde", [1] = "Alliance" })

        local client = H.Client.New({ flavor = flavor, provider = game })
        game.client = client
        world.client = client
        H.LoadBlizzardBase(client)
        local namespace = H.LoadAddon(client, "CaerdonWardrobe", H.addonDir)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/Config.lua", namespace)
        rawset(client.env, "CaerdonWardrobeConfig", H.DeepCopy(namespace:GetDefaultConfig()))
        -- Read alone: the row that says why a copy is one to sell is item-rules.lua's to check,
        -- and the one case here, above the auction row, is asked for where it is.
        client.env.CaerdonWardrobeConfig.Tooltip.ShowSellReason = false
        client:Fire("ADDON_LOADED", "CaerdonWardrobe")
        client:Fire("VARIABLES_LOADED")
        client:Fire("PLAYER_LOGIN")
        client:Fire("PLAYER_ENTERING_WORLD", true, false)
        client:Fire("QUEST_LOG_UPDATE")
        client:Tick(40)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "features/DebugFrame.lua", namespace)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "features/Tooltip.lua", namespace)
        Equal(#client.errors, 0, flavor .. ": no error reached the error handler at the start")

        local env = client.env
        world.env, world.config, world.refreshes = env, env.CaerdonWardrobeConfig, {}
        world.tooltips = namespace.Tooltip
        function world.Fire(...)
            client:Fire(...)
            client:Tick(1)
        end
        local core = env.CaerdonWardrobe
        local refreshItems = core.RefreshItems
        function core:RefreshItems(reason, ...)
            world.refreshes[#world.refreshes + 1] = tostring(reason)
            return refreshItems(self, reason, ...)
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
            return ready and (status or "") or "<not ready>"
        end
        function world.At(bag, slot)
            local item = Loaded(env.CaerdonItem:CreateFromBagAndSlot(bag, slot))
            return Judge(item), item
        end
        function world.ByLink(itemID)
            local item = Loaded(env.CaerdonItem:CreateFromItemID(itemID))
            return Judge(item), item
        end
        -- The statuses of the backpack's piles, in the order of their slots.
        function world.Bags()
            local statuses = {}
            for slot = 1, #world.slots[0] do
                statuses[slot] = (world.At(0, slot))
            end
            return table.concat(statuses, ", ")
        end
        -- One line of the export's auction section for the copy in a slot.
        function world.Line(bag, slot, label)
            local payload = core:GetFeature("DebugFrame"):BuildClipboardPayload(select(2, world.At(bag, slot)))
            local inside = false
            for line in (payload .. "\n"):gmatch("(.-)\n") do
                if line == "[Auction Value]" then
                    inside = true
                elseif inside and (line == "" or line:sub(1, 1) == "[") then
                    break
                elseif inside and line:find(label, 1, true) then
                    return (line:gsub("^%s+", ""))
                end
            end
            return "<no line with " .. label .. ">"
        end
        -- The rows the addon adds when the client fills a tooltip: of the copy in a slot (the
        -- tooltip's data names it by its GUID), or of the item's link.
        function world.Tooltip(itemID, bag, slot)
            local tooltip = { lines = {}, shownID = itemID }
            function tooltip:AddLine(line) self.lines[#self.lines + 1] = H.PlainRowIcons(line) end
            function tooltip:AddDoubleLine(left, right, r, g, b, rr, rg, rb)
                self.lines[#self.lines + 1] = H.PlainRowIcons(left) .. " => " .. H.PlainRowIcons(right)
                world.rightColour = ("%.1f %.1f %.1f"):format(rr, rg, rb)
            end
            function tooltip:GetName() return "ScenarioTooltip" end
            function tooltip:GetPrimaryTooltipData()
                return { id = itemID, lines = {}, guid = bag and ("Item-1-0-0000" .. bag .. "00" .. slot) or nil }
            end
            -- The client's own sell price line, where a case has one (world.sellLine: its
            -- price): asked about before the line is added, as the client asks, and added
            -- with its coins where the addon does not keep it off.
            local data = { type = env.Enum.TooltipDataType.Item, id = itemID }
            function tooltip:GetProcessingTooltipInfo() return { tooltipData = data } end
            if world.sellLine then
                if namespace.Tooltip:OnSellPriceLine(tooltip, { price = world.sellLine, maxPrice = world.sellLineMost }) ~= true then
                    tooltip.lines[#tooltip.lines + 1] = "(the client's coins) " .. world.sellLine
                end
            end
            namespace.Tooltip:OnTooltipSetItem(tooltip)
            -- The call that adds the price rows after every other addon's.
            namespace.Tooltip:OnPricesDue(tooltip)
            return table.concat(tooltip.lines, " | ")
        end
        function world.BagsChanged()
            client:Fire("BAG_UPDATE_DELAYED")
            client:Tick(5)
        end
        function world.Refresh()
            core:RefreshItems("test")
            client:Tick(5)
            world.refreshes = {}
        end
        function world.OpenBank()
            world.bankOpen = true
            client:Fire("BANKFRAME_OPENED")
            client:Tick(5)
        end
        function world.NoErrors(label)
            Equal(#client.errors, 0, label .. "no error reached the error handler")
            for _, message in ipairs(client.errors) do
                print("        error: " .. tostring(message))
            end
        end
        return world
    end

    for _, flavor in ipairs({ "forever", "retail" }) do
        local label = flavor .. ", "

        ------------------------------------------------------------------------------------------
        -- Potions: an outgrown pile beside piles that are kept
        ------------------------------------------------------------------------------------------
        -- Two of the best and a stack of the next make up the five kept; the one more is spare.
        local world = World(flavor, { [0] = { { MAJOR, 2 }, { SUPERIOR, 5 }, { SUPERIOR, 1 } } })
        Equal(world.Bags(), "collected, collected, sellable",
            label .. "potions: one spare potion does not pay, whatever the kept stack beside it would add")
        Equal(world.Line(0, 3, "Quantity Judged"), "Quantity Judged: 1 (the outgrown piles)",
            label .. "potions: the export says what was counted")
        Equal(world.Line(0, 3, "Should Auction"), "Should Auction: false", label .. "potions: and the verdict for it")
        Equal(world.Line(0, 2, "Quantity Judged"), "Quantity Judged: 6 (everything owned)",
            label .. "potions: a kept pile is asked about as the item is")
        Equal(world.Tooltip(SUPERIOR, 0, 3), "", label .. "potions: a pile with the sell icon has no auction row")

        -- A second stack beside it: six spare, which pay.
        world.slots[0] = { { MAJOR, 2 }, { SUPERIOR, 5 }, { SUPERIOR, 5 }, { SUPERIOR, 1 } }
        world.BagsChanged()
        Equal(world.Bags(), "collected, collected, auction, auction", label .. "potions: six spare ones are worth listing")
        Equal(world.Line(0, 4, "Quantity Judged"), "Quantity Judged: 6 (the outgrown piles)",
            label .. "potions: six of the eleven owned are counted")
        Equal(world.Tooltip(SUPERIOR, 0, 4), "(auction) Auction 6 at 6s each => +16s 95c over vendor",
            label .. "tooltip: the row of a spare pile has the spare piles' number")
        Equal(world.rightColour, "0.1 1.0 0.1", label .. "tooltip: the gain in green")
        Equal(world.Tooltip(SUPERIOR, 0, 2), "", label .. "tooltip: a kept pile has no row")
        -- Why the pile is spare stands above the price, with the icon the button shows.
        world.config.Tooltip.ShowSellReason = true
        Equal(world.Tooltip(SUPERIOR, 0, 4), "(auction) Sell => Outgrown potion | (auction) Auction 6 at 6s each => +16s 95c over vendor",
            label .. "tooltip: why it is spare, above the price")
        Equal(world.Tooltip(SUPERIOR, 0, 2), "", label .. "tooltip: and a kept pile has neither")
        world.config.Tooltip.ShowSellReason = false
        Equal(world.Tooltip(SUPERIOR), "", label .. "tooltip: nor has a link that is no copy")
        world.config.Tooltip.ShowAuctionValue = false
        Equal(world.Tooltip(SUPERIOR, 0, 4), "", label .. "tooltip: switched off, no row")
        world.config.Tooltip.ShowAuctionValue = true
        Check(world.Line(0, 4, "Tooltip Row") == "Tooltip Row: switched on", label .. "tooltip: the export has the switch")

        -- The plain prices on every item, where the player asked for them: a row for the
        -- auction's and one for the vendor's, each for one.
        Equal(world.Tooltip(SUPERIOR, 0, 2), "", label .. "prices: off unless asked for")
        world.config.Tooltip.ShowPrices = true
        -- Of the whole pile (five in the slot), each with its icon; of one while Shift is held.
        local PILE, ONE = "(auction) Auction => 30s | (sellable) Vendor => 12s 50c", "(auction) Auction => 6s | (sellable) Vendor => 2s 50c"
        Equal(world.Tooltip(SUPERIOR, 0, 2), PILE, label .. "prices: a pile in a slot has both, for the pile")
        rawset(world.env, "IsShiftKeyDown", function() return true end)
        Equal(world.Tooltip(SUPERIOR, 0, 2), "(auction) Auction => 6s each | (sellable) Vendor => 2s 50c each",
            label .. "prices: and for one of it while Shift is held")
        Equal(world.Tooltip(SUPERIOR), ONE, label .. "prices: Shift says nothing new of a link, which is one")
        rawset(world.env, "IsShiftKeyDown", nil)
        Equal(world.Tooltip(SUPERIOR), ONE, label .. "prices: a link has both, for one")
        Equal(world.Tooltip(SUPERIOR, 0, 4), "(auction) Auction 6 at 6s each => +16s 95c over vendor | (sellable) Vendor => 2s 50c",
            label .. "prices: a copy with the auction icon has the icon's row for the auction's")
        -- The client's own sell price line is kept off where the rows stand in its place,
        -- and its price is the vendor row's.
        world.sellLine = 1250
        Equal(world.Tooltip(SUPERIOR, 0, 2), PILE, label .. "sell line: kept off, the rows in its place")
        Equal(world.Tooltip(SUPERIOR), "(auction) Auction => 30s | (sellable) Vendor => 12s 50c",
            label .. "sell line: a tooltip of no slot has the pile's size from the client's price")
        world.sellLine = 1300
        Equal(world.Tooltip(SUPERIOR), "(auction) Auction => 6s | (sellable) Vendor => 13s",
            label .. "sell line: a price that is no number of the item's is the row's as it is")
        world.sellLine, world.sellLineMost = 1250, 2000
        Equal(world.Tooltip(SUPERIOR, 0, 2), "(the client's coins) 1250 | (auction) Auction => 30s",
            label .. "sell line: a range of prices is left to the client, with no vendor row")
        world.sellLineMost = nil
        world.config.Tooltip.ShowPrices = false
        Equal(world.Tooltip(SUPERIOR, 0, 2), "(the client's coins) 1250", label .. "sell line: left alone with the rows off")
        world.config.Tooltip.ShowPrices = true
        -- A line kept off whose rows do not come after all: the client's coins are added.
        do
            local added
            rawset(world.env, "GameTooltip_OnTooltipAddMoney", function(_, price) added = price end)
            local tooltip = { lines = {} }
            local data = { type = world.env.Enum.TooltipDataType.Item, id = SUPERIOR }
            function tooltip:GetProcessingTooltipInfo() return { tooltipData = data } end
            Equal(world.tooltips:OnSellPriceLine(tooltip, { price = 1250 }), true, label .. "sell line: kept off for an item's tooltip")
            world.tooltips:OnPricesDue(tooltip)
            Equal(added, 1250, label .. "sell line: with no row after all, the client's coins are added")
            -- And what is left of a filling that never ended is not the next one's.
            added = nil
            world.tooltips:OnSellPriceLine(tooltip, { price = 1250 })
            data = { type = world.env.Enum.TooltipDataType.Item, id = SUPERIOR }
            world.tooltips:OnPricesDue(tooltip)
            Equal(added, nil, label .. "sell line: a filling that never ended leaves nothing for the next")
            local unit = { lines = {} }
            function unit:GetProcessingTooltipInfo() return { tooltipData = { type = world.env.Enum.TooltipDataType.Unit } } end
            Equal(world.tooltips:OnSellPriceLine(unit, { price = 1250 }), nil, label .. "sell line: no tooltip but an item's")
            Equal(world.tooltips:OnSellPriceLine({ isShopping = true, GetProcessingTooltipInfo = tooltip.GetProcessingTooltipInfo },
                { price = 1250 }), nil, label .. "sell line: nor a comparison tooltip")
            rawset(world.env, "GameTooltip_OnTooltipAddMoney", nil)
        end
        world.sellLine = nil
        -- The rows come by a call of their own, registered a frame after login, so after the
        -- calls other addons registered: until then with the addon's other rows.
        do
            local function Filled(bag, slot)
                local tooltip = { lines = {}, refreshed = 0, shownID = SUPERIOR }
                function tooltip:AddLine(line) self.lines[#self.lines + 1] = H.PlainRowIcons(line) end
                function tooltip:AddDoubleLine(left, right) self.lines[#self.lines + 1] = H.PlainRowIcons(left) .. " => " .. H.PlainRowIcons(right) end
                function tooltip:GetName() return "ScenarioTooltip" end
                function tooltip:IsShown() return true end
                function tooltip:RefreshData() self.refreshed = self.refreshed + 1 end
                function tooltip:GetPrimaryTooltipData()
                    return { type = world.env.Enum.TooltipDataType.Item, id = SUPERIOR, lines = {},
                        guid = bag and ("Item-1-0-0000" .. bag .. "00" .. slot) or nil }
                end
                world.tooltips:OnTooltipSetItem(tooltip)
                return tooltip
            end
            if not world.tooltips:PricesComeLate() then
                Equal(table.concat(Filled(0, 2).lines, " | "), PILE, label .. "late: before login the rows come with the others")
                world.Fire("PLAYER_LOGIN")
            end
            Equal(world.tooltips:PricesComeLate(), true, label .. "late: a frame after login the rows' own call is registered")
            local pile = Filled(0, 2)
            Equal(#pile.lines, 0, label .. "late: and the addon's other rows come without them")
            world.tooltips:OnPricesDue(pile)
            Equal(table.concat(pile.lines, " | "), PILE, label .. "late: which that call adds")
            -- Shift pressed or let go: the tooltip of a pile is filled again, no other.
            local one = Filled()
            world.tooltips:OnPricesDue(one)
            world.Fire("MODIFIER_STATE_CHANGED", "LCTRL", 1)
            Equal(pile.refreshed, 0, label .. "shift: another key fills nothing again")
            world.Fire("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
            Equal(pile.refreshed, 1, label .. "shift: a pile's tooltip is filled again")
            Equal(one.refreshed, 0, label .. "shift: a tooltip of one is not")
            world.Fire("MODIFIER_STATE_CHANGED", "LSHIFT", 0)
            Equal(pile.refreshed, 1, label .. "shift: nor one that was not filled since")
        end
        -- Another addon's own price lines on: the rows are left out, and the icon's row stays.
        local others = world.env.CaerdonAuctionValue
        Equal(#others:GetOtherPriceLines(), 0, label .. "prices: no other addon's price lines are on")
        local auctionatorOn = { auction_tooltips = true, vendor_tooltips = false }
        rawset(world.env.Auctionator, "Config", {
            Options = { AUCTION_TOOLTIPS = "auction_tooltips", VENDOR_TOOLTIPS = "vendor_tooltips" },
            Get = function(name) return auctionatorOn[name] end,
        })
        Equal(table.concat(others:GetOtherPriceLines(), ","), "Auctionator", label .. "prices: Auctionator's auction line is on")
        Equal(world.Tooltip(SUPERIOR, 0, 2), "", label .. "prices: and the rows are left out")
        Equal(world.Tooltip(SUPERIOR, 0, 4), "(auction) Auction 6 at 6s each => +16s 95c over vendor",
            label .. "prices: the icon's row is not one of them")
        world.sellLine = 1250
        Equal(world.Tooltip(SUPERIOR, 0, 2), "(the client's coins) 1250", label .. "prices: nor is the client's sell price line kept off then")
        world.sellLine = nil
        Equal(others:HasOtherPriceLines("Daylight UI"), false, label .. "prices: which says nothing of Daylight UI's")
        auctionatorOn.auction_tooltips = false
        Equal(world.Tooltip(SUPERIOR, 0, 2), PILE, label .. "prices: with both of its lines off the rows are back")
        -- Its settings gone by another name: counted as off, with no error.
        world.env.Auctionator.Config.Get = function() error("no such setting") end
        Equal(#others:GetOtherPriceLines(), 0, label .. "prices: settings that cannot be read count as off")
        -- Daylight UI's, by its own word: the third value of AuctionPrices.Shown.
        rawset(world.env.Auctionator, "Config", nil)
        local daylightOn = true
        rawset(world.env, "DaylightUI", { API = { major = 1 }, AuctionPrices = {
            Item = function() return nil end,
            Shown = function() return nil, nil, daylightOn end,
        } })
        Equal(table.concat(others:GetOtherPriceLines(), ","), "Daylight UI", label .. "prices: Daylight UI's price lines are on")
        Equal(world.Tooltip(SUPERIOR), "", label .. "prices: and the rows are left out for it too")
        daylightOn = false
        Equal(world.Tooltip(SUPERIOR), ONE, label .. "prices: switched off there, they are back")
        rawset(world.env, "DaylightUI", nil)
        world.config.Tooltip.ShowPrices = false

        -- Two of the spare stack are drunk: the piles are the ones they were, and four do not
        -- pay. Only the slot that changed is drawn again, so the stacks watched say so.
        world.refreshes = {}
        world.slots[0][3] = { SUPERIOR, 3 }
        world.BagsChanged()
        Equal(table.concat(world.refreshes, ", "), "auction stacks", label .. "potions: fewer in a spare pile refreshes the icons, once")
        Equal(world.Bags(), "collected, collected, sellable, sellable", label .. "potions: four spare ones do not pay")
        world.refreshes = {}
        world.BagsChanged()
        Equal(#world.refreshes, 0, label .. "potions: and a change in the bags with the piles as they are refreshes nothing")

        -- Enough of the best carried: every pile of the next is outgrown, wherever it lies, and
        -- the item is judged on everything owned.
        world.slots[0] = { { MAJOR, 5 }, { SUPERIOR, 5 }, { SUPERIOR, 1 } }
        world.BagsChanged()
        Equal(world.Bags(), "collected, auction, auction", label .. "potions: wholly outgrown, six pay")
        Equal(world.Line(0, 3, "Quantity Judged"), "Quantity Judged: 6 (everything owned)",
            label .. "potions: wholly outgrown, everything owned is counted")
        world.NoErrors(label .. "potions: ")

        ------------------------------------------------------------------------------------------
        -- A pile the item's quests leave over
        ------------------------------------------------------------------------------------------
        -- Ten are taken: the twelve keep the quest icon, twenty and two are left over.
        world = World(flavor, { [0] = { { ORE, 12 }, { ORE, 20 }, { ORE, 2 } }, [BANK] = {} }, { [ORE_QUEST] = true })
        local _, ore = world.At(0, 1)
        Equal(ore:GetQuestItemInfo() and ore:GetQuestItemInfo().needed, 10, label .. "ore: its quest takes ten")
        Equal(world.Bags(), "quest, , ", label .. "ore: twenty-two left over do not pay, whatever the twelve would add")
        Equal(world.Line(0, 2, "Quantity Judged"), "Quantity Judged: 22 (the piles its quests leave over)",
            label .. "ore: the export says what was counted")
        Equal((world.ByLink(ORE)), "quest", label .. "ore: a copy that lies in no slot is no pile")

        -- Ten more land on the small pile: the piles left over are the same two, and thirty-two
        -- pay. Only the slot that changed is drawn again, so the stacks watched say so.
        world.refreshes = {}
        world.slots[0][3] = { ORE, 12 }
        world.BagsChanged()
        Equal(table.concat(world.refreshes, ", "), "auction stacks", label .. "ore: more in a pile left over refreshes the icons, once")
        Equal(world.Bags(), "quest, auctionGoods, auctionGoods", label .. "ore: thirty-two left over are worth listing")
        Equal(world.Tooltip(ORE, 0, 2), "(auction) Auction 32 at 64c each => +15s over vendor",
            label .. "tooltip: the row of a pile left over")
        Check(not world.Tooltip(ORE, 0, 1):find("(auction)", 1, true), label .. "tooltip: the quests' pile has no auction row")
        world.refreshes = {}
        world.BagsChanged()
        world.BagsChanged()
        Equal(#world.refreshes, 0, label .. "ore: and a change in the bags with the piles as they are refreshes nothing")

        -- With the quest icon off no pile is the quests': everything owned is counted.
        world.config.Icon.ShowQuestItems = false
        world.Refresh()
        Equal(world.Bags(), "auctionGoods, auctionGoods, auctionGoods", label .. "ore: quest icon off, every pile is one to list")
        Equal(world.Line(0, 2, "Quantity Judged"), "Quantity Judged: 44 (everything owned)",
            label .. "ore: quest icon off, everything owned is counted")
        world.config.Icon.ShowQuestItems = true
        world.NoErrors(label .. "ore: ")

        -- The bank: its ore is left over too, counted by the client's word while it is shut
        -- and by its piles once it is open.
        world = World(flavor, { [0] = { { ORE, 12 }, { ORE, 20 }, { ORE, 2 } }, [BANK] = { { ORE, 8 } } }, { [ORE_QUEST] = true })
        Equal(world.Bags(), "quest, auctionGoods, auctionGoods", label .. "bank shut: thirty left over with the bank's eight pay")
        Equal(world.Line(0, 2, "Quantity Judged"), "Quantity Judged: 30 (the piles its quests leave over)",
            label .. "bank shut: the eight are counted by the client's word")
        world.OpenBank()
        Equal(world.Bags(), "quest, auctionGoods, auctionGoods", label .. "bank open: as before")
        Equal((world.At(BANK, 1)), "auctionGoods", label .. "bank open: the bank's pile is one left over")
        Equal(world.Line(BANK, 1, "Quantity Judged"), "Quantity Judged: 30 (the piles its quests leave over)",
            label .. "bank open: counted by its piles")
        world.NoErrors(label .. "bank: ")

        ------------------------------------------------------------------------------------------
        -- A pile that is both
        ------------------------------------------------------------------------------------------
        -- A quest takes one Superior: the pile of one is the quest's. Of the two stacks one is
        -- kept as potions; the other is outgrown and left over, and alone it pays.
        world = World(flavor, { [0] = { { MAJOR, 2 }, { SUPERIOR, 5 }, { SUPERIOR, 5 }, { SUPERIOR, 1 } } },
            { [POTION_QUEST] = true })
        Equal(world.Bags(), "collected, collected, auction, quest", label .. "both: the outgrown stack the quest leaves over")
        Equal(world.Line(0, 3, "Quantity Judged"), "Quantity Judged: 5 (the outgrown piles its quests leave over)",
            label .. "both: only the piles that are both are counted")
        Equal(world.Tooltip(SUPERIOR, 0, 3), "(auction) Auction 5 at 6s each => +14s 12c over vendor",
            label .. "both: and the row has their number")
        world.NoErrors(label .. "both: ")
    end
end
