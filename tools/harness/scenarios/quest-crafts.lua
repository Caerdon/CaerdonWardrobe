-- What a quest in the log takes by way of a recipe of the toon's (CaerdonQuestCrafts.lua).
--
-- A writ in the log asks for an Elixir of Lesser Agility, which the toon's alchemist knows how
-- to make from a Wild Steelbloom and a Swiftthistle. The two herbs are the quest's then, as
-- many as the elixirs still to make take: the quest icon, the count in the export and the
-- tooltip, and neither the sell icon nor the mail icon.
--
-- The game is hand-made: a hunter of 60 with the herbs in its bags and a recording of its
-- alchemy. The herbs have a WoW Forever client's values (exports of Wild Steelbloom 3355 and
-- Swiftthistle 2452, 1.60.1.71346); the elixir's, the recipe's and the quest's are made up
-- after the writ's export of the same build (quest 94216, recipe 2333).
--
-- Real code: the addon's item side and core, features/Tooltip.lua and the export, Blizzard's
-- base files from the mirror.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local STEELBLOOM, THISTLE, ELIXIR = 3355, 2452, 3390
    local WRIT_QUEST, RECIPE = 94216, 2333
    local ELIXIR_NAME = "Elixir of Lesser Agility"
    local function Herb(name, level, price)
        return { name = name, quality = 1, level = level, minLevel = 0, type = "Trade Goods", subType = "Herb", stack = 20,
            equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = price, classID = 7, subClassID = 9, bindType = 0, tooltip = {} }
    end
    local ITEMS = {
        [STEELBLOOM] = Herb("Wild Steelbloom", 22, 50),
        [THISTLE] = Herb("Swiftthistle", 15, 15),
        [ELIXIR] = { name = ELIXIR_NAME, quality = 1, level = 28, minLevel = 18, type = "Consumable", subType = "Elixir",
            stack = 5, equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = 100, classID = 0, subClassID = 2, bindType = 0,
            tooltip = {} },
    }

    -- slots: [bag] = { { id, count }, ... }, changed by the test as it goes.
    -- options: onQuest ({ [questID] = true }), asks (how many elixirs the writ asks for),
    -- learned (false: the recipe is recorded as not learned), made (what one making gives)
    local function World(slots, options)
        options = options or {}
        local world = { slots = slots, onQuest = options.onQuest or { [WRIT_QUEST] = true } }
        local items = H.DeepCopy(ITEMS)
        local toon = { name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER", race = "Dwarf",
            faction = "Alliance", level = 60 }
        local game = H.StockGame(toon, items)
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
        game:Set("C_Item.GetItemName", function(location) return Place(location) and items[Place(location)[1]].name end)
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
        game:Set("C_Item.GetItemCount", function(itemID)
            local count = 0
            for _, piles in pairs(world.slots) do
                for _, pile in pairs(piles) do
                    if pile[1] == itemID then
                        count = count + pile[2]
                    end
                end
            end
            return count
        end)
        game:Set("C_Container.GetContainerNumSlots", function(bag) return world.slots[bag] and 20 or 0 end)
        game:Set("C_Container.GetContainerItemID", function(bag, slot) return Pile(bag, slot) and Pile(bag, slot)[1] or nil end)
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
        game:Set("C_Bank.FetchPurchasedBankTabIDs", function() return {} end)

        local asks = options.asks or 1
        local LOG = {
            { questID = WRIT_QUEST, objectives = { { type = "item", text = ELIXIR_NAME .. ": 0/" .. asks, numRequired = asks,
                numFulfilled = 0 } } },
        }
        game:Set("C_QuestLog.IsOnQuest", function(questID) return world.onQuest[questID] == true end)
        game:Set("C_QuestLog.IsQuestFlaggedCompleted", function() return false end)
        game:Set("C_QuestLog.GetTitleForQuestID", function(questID)
            return questID == WRIT_QUEST and ("Craftsman's Writ: " .. ELIXIR_NAME) or ("Quest " .. tostring(questID))
        end)
        game:Set("C_QuestLog.IsQuestTrivial", function() return false end)
        game:Set("C_QuestLog.GetQuestDifficultyLevel", function() return 20 end)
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
        game:Set("TooltipDataProcessor.AddTooltipPostCall", function() end)
        game:Set("TooltipDataProcessor.AddTooltipPreCall", function() end)
        game:Set("TooltipDataProcessor.AddLinePreCall", function() end)
        game:Set("TooltipUtil.GetDisplayedItem", function(tooltip)
            if tooltip.shownID then
                return items[tooltip.shownID].name, game.Link(tooltip.shownID)
            end
        end)
        game:Set("C_AddOns.GetAddOnInfo", function(name) return name, name, "", true, nil, "INSECURE" end)
        game:Set("PLAYER_FACTION_GROUP", { [0] = "Horde", [1] = "Alliance" })

        local client = H.Client.New({ flavor = "forever", provider = game })
        game.client = client
        world.client = client
        H.LoadBlizzardBase(client)
        local namespace = H.LoadAddon(client, "CaerdonWardrobe", H.addonDir)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/Config.lua", namespace)
        rawset(client.env, "CaerdonWardrobeConfig", H.DeepCopy(namespace:GetDefaultConfig()))
        client.env.CaerdonWardrobeConfig.Icon.ShowAuctionValue = false
        client:Fire("ADDON_LOADED", "CaerdonWardrobe")
        client:Fire("VARIABLES_LOADED")
        client:Fire("PLAYER_LOGIN")
        client:Fire("PLAYER_ENTERING_WORLD", true, false)
        client:Fire("QUEST_LOG_UPDATE")
        client:Tick(40)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "features/DebugFrame.lua", namespace)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "features/Tooltip.lua", namespace)
        Equal(#client.errors, 0, "no error reached the error handler at the start")

        local env = client.env
        world.env, world.config, world.refreshes = env, env.CaerdonWardrobeConfig, {}
        local core = env.CaerdonWardrobe
        local refreshItems = core.RefreshItems
        function core:RefreshItems(reason, ...)
            world.refreshes[#world.refreshes + 1] = tostring(reason)
            return refreshItems(self, reason, ...)
        end

        -- The toon's alchemy as its last recording has it.
        local recorded = env.CaerdonRecipe:GetRecordedRecipes()
        recorded.Alchemy = { rank = 285, maxRank = 300, complete = true, version = 4, recipes = {
            [RECIPE] = { name = ELIXIR_NAME, learned = options.learned ~= false, difficulty = 3, canSkillUp = true,
                skillUps = 1, maxTrivialLevel = 205, output = ELIXIR, made = options.made,
                reagents = { [STEELBLOOM] = 1, [THISTLE] = 1 } },
        } }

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
        function world.Bags()
            local statuses = {}
            for slot = 1, #world.slots[0] do
                statuses[slot] = (world.At(0, slot))
            end
            return table.concat(statuses, ", ")
        end
        -- The first line of the export that has the label.
        function world.Line(item, label)
            local payload = core:GetFeature("DebugFrame"):BuildClipboardPayload(item)
            for line in (payload .. "\n"):gmatch("(.-)\n") do
                if line:find(label, 1, true) then
                    return (line:gsub("^%s+", ""))
                end
            end
            return "<no line with " .. label .. ">"
        end
        local function Plain(text)
            text = H.PlainRowIcons(text)
            return (text:gsub("|T[^|]*|t", "(icon)"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
        end
        function world.Tooltip(itemID, bag, slot)
            local tooltip = { lines = {}, shownID = itemID }
            function tooltip:AddLine(line) self.lines[#self.lines + 1] = Plain(line) end
            function tooltip:AddDoubleLine(left, right)
                self.lines[#self.lines + 1] = Plain(left) .. " => " .. Plain(right)
            end
            function tooltip:GetName() return "ScenarioTooltip" end
            function tooltip:GetPrimaryTooltipData()
                return { id = itemID, lines = {}, guid = bag and ("Item-1-0-0000" .. bag .. "00" .. slot) or nil }
            end
            namespace.Tooltip:OnTooltipSetItem(tooltip)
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
        function world.NoErrors(label)
            Equal(#client.errors, 0, label .. "no error reached the error handler")
            for _, message in ipairs(client.errors) do
                print("        error: " .. tostring(message))
            end
        end
        world.Refresh()
        return world
    end

    ----------------------------------------------------------------------------------------------
    -- The writ in the log, the herbs for one elixir in the bags
    ----------------------------------------------------------------------------------------------
    local world = World({ [0] = { { STEELBLOOM, 1 }, { THISTLE, 1 } } })
    Equal(world.Bags(), "quest, quest", "writ: both herbs the recipe takes are the quest's")
    local _, steelbloom = world.At(0, 1)
    local info = steelbloom:GetQuestItemInfo()
    Equal(info and info.needed, 1, "writ: the quest takes one of each, for one making")
    Check(world.Line(steelbloom, "- 94216"):find("made into Elixir of Lesser Agility (item 3390) by Elixir of Lesser Agility (recipe 2333", 1, true) ~= nil,
        "export: the quest's row says what it is made into, got " .. world.Line(steelbloom, "- 94216"))
    Check(world.Line(steelbloom, "Quests That Ask For What The Toon Makes"):find("quest 94216 asks for 1 Elixir of Lesser Agility (item 3390): 0 held for it, 1 making(s) of recipe 2333", 1, true) ~= nil,
        "export: the plan, got " .. world.Line(steelbloom, "Quests That Ask For What The Toon Makes"))
    local tooltip = world.Tooltip(STEELBLOOM, 0, 1)
    Check(tooltip:find("Craftsman's Writ: Elixir of Lesser Agility", 1, true) ~= nil,
        "tooltip: the herb names the writ, got " .. tooltip)
    -- A copy at the auction house: still wanted while the toon has fewer than the quest takes.
    world.slots[0] = { { THISTLE, 1 } }
    world.BagsChanged()
    world.Refresh()
    Equal(world.ByLink(STEELBLOOM), "quest", "auction: a herb the toon lacks for the writ has the quest icon")
    world.NoErrors("writ: ")

    ----------------------------------------------------------------------------------------------
    -- More than the quest takes: the pile beyond it is judged as though there were no quest
    ----------------------------------------------------------------------------------------------
    world = World({ [0] = { { STEELBLOOM, 1 }, { STEELBLOOM, 5 }, { THISTLE, 1 } } })
    local bags = world.Bags()
    Check(bags:sub(1, 6) == "quest," and bags:find(", quest$") ~= nil and select(2, bags:gsub("quest", "")) == 2,
        "more: one pile of the steelbloom and the thistle kept, the other left over, got " .. bags)
    world.NoErrors("more: ")

    ----------------------------------------------------------------------------------------------
    -- Three elixirs asked, a recipe that makes two at a time: two makings
    ----------------------------------------------------------------------------------------------
    world = World({ [0] = { { STEELBLOOM, 5 }, { THISTLE, 5 } } }, { asks = 3, made = 2 })
    local _, three = world.At(0, 1)
    Equal(three:GetQuestItemInfo().needed, 2, "makings: three elixirs, two a making, take two of each herb")
    world.NoErrors("makings: ")

    ----------------------------------------------------------------------------------------------
    -- The elixir made: the herbs are no longer the quest's
    ----------------------------------------------------------------------------------------------
    world = World({ [0] = { { STEELBLOOM, 1 }, { THISTLE, 1 } } })
    Equal(world.Bags(), "quest, quest", "made: before")
    world.slots[0][3] = { ELIXIR, 1 }
    world.refreshes = {}
    world.BagsChanged()
    Equal(table.concat(world.refreshes, ", "), "quest crafts", "made: the elixir in the bags makes the plan again, and refreshes")
    Check((world.At(0, 1)) ~= "quest" and (world.At(0, 2)) ~= "quest", "made: the herbs left are not the quest's")
    Equal((world.At(0, 3)), "quest", "made: the elixir is, by the quest log")
    -- Another change of the bags that leaves the elixir as it was refreshes nothing.
    world.refreshes = {}
    world.slots[0][4] = { THISTLE, 3 }
    world.BagsChanged()
    Equal(#world.refreshes, 0, "made: a change that leaves what is held of the elixir refreshes nothing for it")
    world.NoErrors("made: ")

    ----------------------------------------------------------------------------------------------
    -- No quest in the log, or a recipe not learned: nothing of it
    ----------------------------------------------------------------------------------------------
    world = World({ [0] = { { STEELBLOOM, 1 }, { THISTLE, 1 } } }, { onQuest = {} })
    Check(not world.Bags():find("quest", 1, true), "no quest: the herbs are not the quest's, got " .. world.Bags())
    world = World({ [0] = { { STEELBLOOM, 1 }, { THISTLE, 1 } } }, { learned = false })
    Check(not world.Bags():find("quest", 1, true), "not learned: nor for a recipe the toon does not know, got " .. world.Bags())
    world.NoErrors("none: ")
end
