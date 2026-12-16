-- Waylaid Crates and the bundle of goods kept to fill each one (CaerdonCrates.lua).
--
-- A crate is filled with one bundle out of its list. The crates the toon owns are planned
-- together: a bundle it has whole comes first, the cheapest at auction of several, and a
-- crate left without one keeps the bundle that costs least to finish. The crate has the quest
-- icon, or the star with the quest icon small on it once a whole bundle is owned; the piles
-- that make the kept bundle up have the quest icon, and the rest is judged as though there
-- were no crate.
--
-- The game is hand-made: a hunter of 54 with crates and cloth in its bags and its bank, and an
-- auction addon with a price for each cloth. The crate has a Forever client's values (the
-- fixture of Waylaid Crate: Journeyman Ore 248687 and an export of Journeyman Textiles 248688,
-- 1.60.1.71346); the cloth, the leather and every price are made up. No quest data is loaded,
-- so nothing says whether the sealed crate is wanted; where a case needs that said, the quest
-- module's answer for the sealed crate is put in its place, which tests how the answer is
-- read and not how it is made.
--
-- Real code: the addon's item side and core, features/Tooltip.lua and the export, Blizzard's
-- base files from the mirror.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local ON_USE = 44
    local CRATE, SEALED, SPELL = 248688, 248766, 1247432
    local WOOL, SILK, LEATHER = 2592, 4306, 2319
    local LIST = "Use: Fill the crate with any bundle from the following list:|cnIQ1:\r\n- 20 Wool Cloth\r\n- 40 Silk Cloth\r\n- 20 Medium Leather"
    local function Goods(name, subType, subClassID, price)
        return { name = name, quality = 1, level = 20, minLevel = 0, type = "Tradeskill", subType = subType, stack = 20,
            equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = price, classID = 7, subClassID = subClassID, bindType = 0,
            tooltip = {} }
    end
    local function Items(vendor)
        return {
            [CRATE] = { name = "Waylaid Crate: Journeyman Textiles", quality = 1, level = 1, minLevel = 10,
                type = "Consumable", subType = "Other", stack = 5, equipLoc = "INVTYPE_NON_EQUIP_IGNORE", icon = 236994,
                price = 0, classID = 0, subClassID = 8, bindType = 0, spell = { name = "Stock Crate", id = SPELL },
                tooltip = { { text = LIST, type = ON_USE, r = 0, g = 1, b = 0, spellID = SPELL } } },
            [WOOL] = Goods("Wool Cloth", "Cloth", 5, vendor and 33 or 0),
            [SILK] = Goods("Silk Cloth", "Cloth", 5, vendor and 150 or 0),
            [LEATHER] = Goods("Medium Leather", "Leather", 6, vendor and 50 or 0),
        }
    end
    -- A bundle of wool goes for 6s, of leather for 20s, of silk for 80s.
    local PRICES = { [WOOL] = 30, [SILK] = 200, [LEATHER] = 100 }
    local BANK = 6
    local WOOL_QUEST, SILK_QUEST = 8301, 8302

    -- slots: [bag] = { { id, count }, ... }, changed by the test as it goes.
    -- options: flavor, level, prices (false for no auction addon's word), vendor (false for
    -- goods no vendor pays for), otherItem (another item under the crate's ID), onQuest
    local function World(slots, options)
        options = options or {}
        local world = { slots = slots, onQuest = options.onQuest or {}, description = (LIST:gsub("^Use: ", "")),
            counted = {} }
        local items = Items(options.vendor ~= false)
        if options.otherItem then
            items[CRATE] = Goods("Something Else", "Other", 11, 10)
        end
        local prices = options.prices == false and {} or PRICES
        local toon = { name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER", race = "Dwarf",
            faction = "Alliance", level = options.level or 54 }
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
        -- The client counts the bank while it is closed.
        game:Set("C_Item.GetItemCount", function(itemID, includeBank)
            world.counted[itemID] = (world.counted[itemID] or 0) + 1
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
            return spellID == SPELL and world.description or ""
        end)
        game:Set("C_Spell.IsSpellDataCached", function() return true end)
        game:Set("C_Bank.FetchPurchasedBankTabIDs", function(bankType) return bankType == 0 and { BANK } or {} end)

        if options.prices ~= false then
            game:Set("Auctionator.API.v1.GetAuctionPriceByItemLink", function(_, link)
                return prices[tonumber(tostring(link):match("item:(%d+)"))]
            end)
            game:Set("Auctionator.API.v1.GetAuctionAgeByItemLink", function() return 0 end)
            game:Set("Auctionator.API.v1.RegisterForDBUpdate", function() end)
        end
        -- The client's own money text has its coins as icons; here in letters.
        game:Set("GetMoneyString", function(copper)
            local parts = {}
            if copper >= 10000 then parts[#parts + 1] = math.floor(copper / 10000) .. "g" end
            if math.floor(copper / 100) % 100 > 0 then parts[#parts + 1] = (math.floor(copper / 100) % 100) .. "s" end
            if copper % 100 > 0 or #parts == 0 then parts[#parts + 1] = (copper % 100) .. "c" end
            return table.concat(parts, " ")
        end)

        local LOG = {
            { questID = WOOL_QUEST, objectives = { { type = "item", text = "Wool Cloth: 0/10", numRequired = 10,
                numFulfilled = 0 } } },
            { questID = SILK_QUEST, objectives = { { type = "item", text = "Silk Cloth: 0/60", numRequired = 60,
                numFulfilled = 0 } } },
        }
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
                return items[tooltip.shownID].name, game.Link(tooltip.shownID)
            end
        end)
        game:Set("C_AddOns.GetAddOnInfo", function(name) return name, name, "", true, nil, "INSECURE" end)
        game:Set("PLAYER_FACTION_GROUP", { [0] = "Horde", [1] = "Alliance" })

        local client = H.Client.New({ flavor = options.flavor or "forever", provider = game })
        game.client = client
        world.client = client
        H.LoadBlizzardBase(client)
        local namespace = H.LoadAddon(client, "CaerdonWardrobe", H.addonDir)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/Config.lua", namespace)
        rawset(client.env, "CaerdonWardrobeConfig", H.DeepCopy(namespace:GetDefaultConfig()))
        -- The goods are judged for themselves, without the auction icon: what a pile the crates
        -- leave over comes out as is then nothing at all.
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

        local function Loaded(item)
            local loaded = false
            item:ContinueOnItemLoad(function() loaded = true end)
            client:TickUntil(function() return loaded end, 10)
            return item
        end
        -- The status, with the verdict's small mark behind a plus.
        local function Judge(item)
            local ready, status, mark
            client:TickUntil(function()
                local _
                ready, status, _, _, _, mark = item:GetCaerdonStatus()
                return ready
            end, 10)
            if not ready then
                return "<not ready>"
            end
            return (status or "") .. (mark and ("+" .. mark) or "")
        end
        function world.At(bag, slot)
            local item = Loaded(env.CaerdonItem:CreateFromBagAndSlot(bag, slot))
            return Judge(item), item
        end
        function world.ByLink(itemID)
            local item = Loaded(env.CaerdonItem:CreateFromItemID(itemID))
            return Judge(item), item
        end
        -- The statuses of a bag's piles, in the order of their slots.
        function world.Bags(bag)
            local statuses = {}
            for slot = 1, #world.slots[bag or 0] do
                statuses[slot] = (world.At(bag or 0, slot))
            end
            return table.concat(statuses, ", ")
        end
        -- One line of the export's crate section for an item.
        function world.Line(item, label)
            local payload = core:GetFeature("DebugFrame"):BuildClipboardPayload(item)
            local inside = false
            for line in (payload .. "\n"):gmatch("(.-)\n") do
                if line == "[Crates]" then
                    inside = true
                elseif inside and (line == "" or line:sub(1, 1) == "[") then
                    break
                elseif inside and line:find(label, 1, true) then
                    return (line:gsub("^%s+", ""))
                end
            end
            return "<no line with " .. label .. ">"
        end
        -- A row's icons in words: the quest icon, and the blank that stands where none is.
        local function Plain(text)
            text = H.PlainRowIcons(text)
            text = text:gsub("|TInterface\\MINIMAP\\MapQuestHub_Icon32[:%-%d]*|t", "(quest)")
            return (text:gsub("%( %)", "(none)"))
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

    ----------------------------------------------------------------------------------------------
    -- One crate, every bundle whole: the cheapest is kept
    ----------------------------------------------------------------------------------------------
    local world = World({ [0] = { { CRATE, 1 }, { WOOL, 20 }, { WOOL, 14 }, { SILK, 20 }, { SILK, 20 }, { LEATHER, 20 } } })
    Equal(world.Bags(), "own+quest, quest, , , , ",
        "one crate: the star with the quest icon small on it, and the wool that makes a bundle up kept")
    Equal(world.ByLink(WOOL), "", "one crate: wool that lies in no slot is not wanted, with a bundle whole")
    Equal((world.At(0, 2)), "quest", "one crate: and the kept pile has its icon beside that copy")
    Equal(world.ByLink(CRATE), "quest", "one crate: a crate the toon does not hold has the quest icon alone")
    Equal((world.At(0, 1)), "own+quest", "one crate: and the held one its star beside that copy")
    local _, spare = world.At(0, 3)
    local quantity, of = spare:GetAuctionQuantity()
    Equal(tostring(quantity) .. " " .. tostring(of), "14 the piles its quests leave over",
        "one crate: the pile left over is judged for the auction house on what the crates leave")
    local _, crateItem = world.At(0, 1)
    Equal(world.Line(crateItem, "Wanted"), "Wanted: true (no quest is known for the sealed crate)",
        "export: why the crate is wanted")
    Equal(world.Line(crateItem, "Its List Against"), "Its List Against The Use Spell's Text: its amounts are in the text, in their order",
        "export: the list holds")
    Check(world.Line(crateItem, "- bundle 1"):find("20 x Wool Cloth (item 2592); owned 34; 30c each by its auction price, 6s the bundle; kept for 1 of them: 20 of what is owned, 0 missing", 1, true) ~= nil,
        "export: the bundle kept, got " .. world.Line(crateItem, "- bundle 1"))
    Check(world.Line(crateItem, "- bundle 2"):find("not kept", 1, true) ~= nil, "export: and one not kept")
    local _, woolItem = world.At(0, 2)
    Equal(world.Line(woolItem, "Kept Of What Is Owned"), "Kept Of What Is Owned: 20", "export: the goods' side")

    Equal(world.Tooltip(CRATE, 0, 1),
        "(quest) Wool Cloth => 6s  34/20 | (none) Silk Cloth => 80s  40/40 | (none) Medium Leather => 20s  20/20",
        "tooltip: a crate's bundles, the kept one marked")
    -- Daylight UI's own price lines on: it prices each bundle under the crate's tooltip, so
    -- the rows have what the toon has alone. Auctionator's lines price no bundle, and leave
    -- the rows as they are.
    do
        local daylightOn = true
        rawset(world.env, "DaylightUI", { API = { major = 1 }, AuctionPrices = {
            Item = function() return nil end,
            Shown = function() return nil, nil, daylightOn end,
        } })
        Equal(world.Tooltip(CRATE, 0, 1), "(quest) Wool Cloth => 34/20 | (none) Silk Cloth => 40/40 | (none) Medium Leather => 20/20",
            "tooltip: with Daylight UI's price lines on the rows have no prices")
        daylightOn = false
        Equal(world.Tooltip(CRATE, 0, 1),
            "(quest) Wool Cloth => 6s  34/20 | (none) Silk Cloth => 80s  40/40 | (none) Medium Leather => 20s  20/20",
            "tooltip: and have them with its lines switched off")
        rawset(world.env, "DaylightUI", nil)
        rawset(world.env.Auctionator, "Config", {
            Options = { AUCTION_TOOLTIPS = "auction_tooltips", VENDOR_TOOLTIPS = "vendor_tooltips" },
            Get = function() return true end,
        })
        Equal(world.Tooltip(CRATE, 0, 1),
            "(quest) Wool Cloth => 6s  34/20 | (none) Silk Cloth => 80s  40/40 | (none) Medium Leather => 20s  20/20",
            "tooltip: Auctionator's own lines take no price off the crate's rows")
        rawset(world.env.Auctionator, "Config", nil)
    end
    Equal(world.Tooltip(WOOL, 0, 2), "(quest) Waylaid Crate: Journeyman Textiles => 20/20",
        "tooltip: a kept pile names its crate")
    Equal(world.Tooltip(WOOL, 0, 3), "", "tooltip: a pile left over has no row")
    Equal(world.Tooltip(SILK, 0, 4), "", "tooltip: nor have goods no crate keeps")
    world.config.Tooltip.ShowQuestNames = false
    Equal(world.Tooltip(CRATE, 0, 1) .. world.Tooltip(WOOL, 0, 2), "", "tooltip: switched off with the quests' rows")
    world.config.Tooltip.ShowQuestNames = true

    -- More wool looted: the bundle was whole, and the plan is the one it was.
    world.refreshes = {}
    world.slots[0][3] = { WOOL, 19 }
    world.BagsChanged()
    Equal(#world.refreshes, 0, "refresh: wool beyond a whole bundle refreshes nothing")
    -- The wool is used up for something else: it is no longer whole, and leather is. The piles
    -- the wool's own plan chose are gone with it, so the quest piles ask for the refresh, and
    -- the crates do not ask for a second.
    table.remove(world.slots[0], 3)
    table.remove(world.slots[0], 2)
    world.BagsChanged()
    Equal(#world.refreshes, 1, "refresh: a plan that comes out another way refreshes the icons, once, got " ..
        table.concat(world.refreshes, ", "))
    Equal(world.Bags(), "own+quest, , , quest", "refresh: without the wool the leather is kept, the cheaper of the two left")
    -- A second crate: no pile of the leather's changes, and the silk is kept from here on.
    world.refreshes = {}
    world.slots[0][1] = { CRATE, 2 }
    world.BagsChanged()
    Equal(table.concat(world.refreshes, ", "), "crates", "refresh: another crate refreshes the icons, by the crates' own word")
    Equal(world.Bags(), "own+quest, quest, quest, quest", "refresh: and the silk is kept for it")
    world.NoErrors("one crate: ")

    ----------------------------------------------------------------------------------------------
    -- Several crates: each takes a bundle, the cheapest first
    ----------------------------------------------------------------------------------------------
    world = World({ [0] = { { CRATE, 2 }, { WOOL, 20 }, { WOOL, 14 }, { SILK, 20 }, { SILK, 20 }, { LEATHER, 20 } } })
    Equal(world.Bags(), "own+quest, quest, , , , quest", "two crates: the wool for one and the leather for the other")
    -- The rows are of the two crates: a kept bundle for the crates it is kept for, the silk
    -- kept for none for both; with Shift held, for one crate, as the use line has it.
    local twoCrates = world.Tooltip(CRATE, 0, 1)
    Check(twoCrates:find("Silk Cloth => 1g 60s  40/80", 1, true) ~= nil,
        "two crates: a bundle kept for none has what both would take, got " .. twoCrates)
    rawset(world.env, "IsShiftKeyDown", function() return true end)
    local oneCrate = world.Tooltip(CRATE, 0, 1)
    rawset(world.env, "IsShiftKeyDown", nil)
    Check(oneCrate:find("Silk Cloth => 80s  40/40", 1, true) ~= nil and oneCrate:find("Wool Cloth => 6s  34/20", 1, true) ~= nil,
        "two crates, Shift: each row for one crate, got " .. oneCrate)
    world.slots[0][1] = { CRATE, 3 }
    world.BagsChanged()
    Equal(world.Bags(), "own+quest, quest, , quest, quest, quest", "three crates: and the silk for the third")
    -- A fourth has no bundle whole: what is left of the wool is the cheapest to finish.
    world.slots[0][1] = { CRATE, 4 }
    world.BagsChanged()
    Equal(world.Bags(), "own+quest, quest, quest, quest, quest, quest", "four crates: the wool left over is kept for the fourth")
    Equal(world.ByLink(WOOL), "quest", "four crates: and wool anywhere else is wanted, six short")
    Equal(world.Tooltip(WOOL, 0, 2), "(quest) Waylaid Crate: Journeyman Textiles => 34/40",
        "four crates: the wool's row has what two crates take")
    Equal(world.Tooltip(CRATE, 0, 1),
        "(quest) Wool Cloth => 12s  34/40 | (quest) Silk Cloth => 80s  40/40 | (quest) Medium Leather => 20s  20/20",
        "four crates: the crate's rows have each bundle as often as it is kept")
    world.NoErrors("several crates: ")

    ----------------------------------------------------------------------------------------------
    -- No bundle whole
    ----------------------------------------------------------------------------------------------
    -- Fifteen wool missing cost 4s 50c, ten silk 20s, twenty leather 20s.
    world = World({ [0] = { { CRATE, 1 }, { WOOL, 5 }, { SILK, 20 }, { SILK, 10 } } })
    Equal(world.Bags(), "quest, quest, , ", "no bundle whole: the quest icon, and the bundle that costs least to finish kept")
    Equal(world.ByLink(WOOL), "quest", "no bundle whole: more of it is wanted")
    Equal(world.ByLink(SILK), "", "no bundle whole: and nothing of the others")
    -- No auction addon: what a vendor pays stands in (fifteen wool 4s 95c, ten silk 15s).
    world = World({ [0] = { { CRATE, 1 }, { WOOL, 5 }, { SILK, 20 }, { SILK, 10 } } }, { prices = false })
    Equal(world.Bags(), "quest, quest, , ", "no price: what a vendor pays decides")
    -- Nor a vendor's price: the bundle the toon has the larger share of.
    world = World({ [0] = { { CRATE, 1 }, { WOOL, 5 }, { SILK, 20 }, { SILK, 10 } } }, { prices = false, vendor = false })
    Equal(world.Bags(), "quest, , quest, quest", "no worth at all: the bundle the toon has most of")
    local _, crateOnly = world.At(0, 1)
    Check(world.Line(crateOnly, "- bundle 2"):find("no worth known; kept for 1 of them: 30 of what is owned, 10 missing", 1, true) ~= nil,
        "export: a bundle with no worth, got " .. world.Line(crateOnly, "- bundle 2"))
    -- Nothing of any bundle: the cheapest whole one is the one to get.
    world = World({ [0] = { { CRATE, 1 } } })
    Equal(world.Bags(), "quest", "nothing held: the quest icon")
    Equal(world.ByLink(WOOL) .. "/" .. world.ByLink(SILK), "quest/", "nothing held: the cheapest bundle is the one wanted")
    world.NoErrors("no bundle whole: ")

    ----------------------------------------------------------------------------------------------
    -- The bank
    ----------------------------------------------------------------------------------------------
    world = World({ [0] = { { CRATE, 1 }, { WOOL, 6 } }, [BANK] = { { WOOL, 20 }, { WOOL, 20 } } })
    Equal(world.Bags(), "own+quest, quest", "bank: wool in the closed bank makes the bundle whole, and what is carried comes first")
    world.OpenBank()
    Equal(world.Bags(BANK), "quest, ", "bank: open, one of its piles makes the number up and the other is left over")
    -- The crate itself in the bank.
    world = World({ [0] = { { WOOL, 20 } }, [BANK] = { { CRATE, 1 } } })
    Equal(world.Bags(), "quest", "bank: a crate in the closed bank keeps its bundle in the bags")
    world.NoErrors("bank: ")

    ----------------------------------------------------------------------------------------------
    -- A quest that takes the same goods
    ----------------------------------------------------------------------------------------------
    world = World({ [0] = { { CRATE, 1 }, { WOOL, 20 }, { WOOL, 14 }, { WOOL, 20 } } }, { onQuest = { [WOOL_QUEST] = true } })
    -- Thirty of the fifty-four: a pile of twenty and the fourteen (the largest, then the smallest
    -- that covers the rest; CaerdonQuestPiles).
    Equal(world.Bags(), "own+quest, , quest, quest", "with a quest: ten for the quest and twenty for the crate are kept")
    world.NoErrors("with a quest: ")

    ----------------------------------------------------------------------------------------------
    -- A quest and a crate after the same goods: the quest's part comes off first
    ----------------------------------------------------------------------------------------------
    -- A quest takes sixty silk and nothing else; the crate has a list. Sixty silk are the
    -- quest's, and the crate has no bundle: the cheapest to get is the wool.
    local SILK_ON = { onQuest = { [SILK_QUEST] = true } }
    world = World({ [0] = { { CRATE, 1 }, { SILK, 20 }, { SILK, 20 }, { SILK, 20 } } }, SILK_ON)
    Equal(world.Bags(), "quest, quest, quest, quest", "contested: the silk is its quest's, and the crate has no whole bundle")
    Equal(world.ByLink(WOOL), "quest", "contested: the crate keeps the bundle that costs least to get, the wool")
    Equal(world.Tooltip(CRATE, 0, 1),
        "(quest) Wool Cloth => 6s  0/20 | (none) Silk Cloth => 80s  0/40 | (none) Medium Leather => 20s  0/20",
        "contested: the crate's row has none of the silk for it")
    Equal(world.Tooltip(SILK, 0, 2):find("Waylaid", 1, true), nil, "contested: and the silk names no crate")
    local _, contested = world.At(0, 1)
    Check(world.Line(contested, "- bundle 2"):find("owned 60, of which its quests in the log take 60 first", 1, true) ~= nil,
        "contested: the export says what the quests take first, got " .. world.Line(contested, "- bundle 2"))
    local _, contestedSilk = world.At(0, 2)
    Equal(world.Line(contestedSilk, "This Item"), "This Item: goods of a bundle no crate keeps", "contested: the silk's side of the export")
    Equal(world.Line(contestedSilk, "Its Quests In The Log Take First"), "Its Quests In The Log Take First: 60 of what is owned (they take 60)",
        "contested: with the quests' number")
    -- Enough for both: forty more make the crate's bundle, and all hundred are kept.
    world.slots[0][5], world.slots[0][6] = { SILK, 20 }, { SILK, 20 }
    world.BagsChanged()
    Equal(world.Bags(), "own+quest, quest, quest, quest, quest, quest", "enough for both: the quest's sixty and the crate's forty")
    Equal(world.Tooltip(CRATE, 0, 1),
        "(none) Wool Cloth => 6s  0/20 | (quest) Silk Cloth => 80s  40/40 | (none) Medium Leather => 20s  0/20",
        "enough for both: the crate's row has what the quest leaves")
    Check(world.Tooltip(SILK, 0, 2):find("(quest) Waylaid Crate: Journeyman Textiles => 40/40", 1, true) ~= nil,
        "enough for both: the silk names the crate beside its quest, got " .. world.Tooltip(SILK, 0, 2))
    -- A pile beyond both is left over.
    world.slots[0][7] = { SILK, 7 }
    world.BagsChanged()
    Equal((world.At(0, 7)), "", "enough for both: a pile beyond the hundred is left over")
    world.NoErrors("contested: ")

    -- Less silk than the quest takes: all of it is the quest's, and none the crate's.
    world = World({ [0] = { { CRATE, 1 }, { SILK, 20 }, { SILK, 20 }, { SILK, 5 } } }, SILK_ON)
    Equal(world.Bags(), "quest, quest, quest, quest", "short of the quest: the silk is the quest's until it has its sixty")
    Equal(world.ByLink(WOOL), "quest", "short of the quest: and the crate is to be filled with the wool")
    Equal(world.Tooltip(CRATE, 0, 1),
        "(quest) Wool Cloth => 6s  0/20 | (none) Silk Cloth => 80s  0/40 | (none) Medium Leather => 20s  0/20",
        "short of the quest: the crate's row has none of the silk, and no less than none")

    -- The cheapest bundle is the contested one, and another is whole: the crate takes that.
    world = World({ [0] = { { CRATE, 1 }, { WOOL, 20 }, { WOOL, 5 }, { LEATHER, 20 } } }, { onQuest = { [WOOL_QUEST] = true } })
    Equal(world.Bags(), "own+quest, quest, , quest",
        "another bundle whole: fifteen wool are left by the quest, so the leather fills the crate and the quest keeps its ten")
    Equal(world.Tooltip(LEATHER, 0, 4), "(quest) Waylaid Crate: Journeyman Textiles => 20/20", "another bundle whole: the leather names the crate")
    world.NoErrors("another bundle whole: ")

    -- The client's word on a quest that comes late: a plan made without it is made again when
    -- it is there, and only for a quest it waited for. The quest module's answer for the silk
    -- is put in its place.
    world = World({ [0] = { { CRATE, 1 }, { SILK, 20 }, { SILK, 20 } } })
    local lateItems = world.env.CaerdonQuestItems
    local lateInfo = lateItems.GetItemQuestInfo
    local late = { hasQuestValue = true, isActive = true, isUpcoming = false, isOver = false, waitingFor = 777,
        quests = { { questID = 777, counts = true, isActive = true, countPending = true } } }
    function lateItems:GetItemQuestInfo(itemID, ...)
        if itemID == SILK then
            return late
        end
        return lateInfo(self, itemID, ...)
    end
    world.Refresh()
    Equal((world.At(0, 1)), "own+quest", "late answer: without the quest's number the silk is a whole bundle")
    local _, waitingCrate = world.At(0, 1)
    Check(world.Line(waitingCrate, "Waiting For The Client's Word On"):find("quest 777", 1, true) ~= nil,
        "late answer: the export names the quest waited for")
    late = { hasQuestValue = true, isActive = true, isUpcoming = false, isOver = false, needed = 60,
        quests = { { questID = 777, counts = true, isActive = true, count = 60 } } }
    world.refreshes = {}
    world.env.CaerdonCrates:OnQuestAnswered(778)
    world.client:Tick(5)
    Equal(#world.refreshes, 0, "late answer: a quest the plan did not wait for changes nothing")
    world.env.CaerdonCrates:OnQuestAnswered(777)
    world.client:Tick(5)
    Equal(table.concat(world.refreshes, ", "), "crates", "late answer: the plan is made again and refreshes the icons")
    Equal((world.At(0, 1)), "quest", "late answer: the silk is the quest's, and the crate has no bundle")
    world.NoErrors("late answer: ")

    -- A quest not taken comes after the crates: the silk fills the crate, and both piles keep
    -- the quest icon, the crate's forty and the quest's sixty being more than is owned. A
    -- quest not taken that the client has not answered for is waited for by the item alone.
    world = World({ [0] = { { CRATE, 1 }, { SILK, 20 }, { SILK, 20 } } })
    local upcomingItems = world.env.CaerdonQuestItems
    local upcomingInfo = upcomingItems.GetItemQuestInfo
    local upcoming = { hasQuestValue = true, isActive = false, isUpcoming = true, isOver = false, needed = 60,
        quests = { { questID = 900, counts = true, isActive = false, eligible = true, count = 60 } } }
    function upcomingItems:GetItemQuestInfo(itemID, ...)
        if itemID == SILK then
            return upcoming
        end
        return upcomingInfo(self, itemID, ...)
    end
    world.Refresh()
    Equal(world.Bags(), "own+quest, quest, quest", "not taken: the silk fills the crate, and its piles keep the quest icon")
    local _, upcomingCrate = world.At(0, 1)
    Check(world.Line(upcomingCrate, "- bundle 2"):find("owned 40; ", 1, true) ~= nil,
        "not taken: the quest takes nothing first, got " .. world.Line(upcomingCrate, "- bundle 2"))
    upcoming = { hasQuestValue = true, isActive = false, isUpcoming = true, isOver = false, waitingFor = 901,
        quests = { { questID = 901, counts = true, isActive = false, eligible = true, countPending = true } } }
    world.Refresh()
    Equal((world.At(0, 1)), "own+quest", "not taken, unanswered: the silk still fills the crate")
    world.refreshes = {}
    world.env.CaerdonCrates:OnQuestAnswered(901)
    world.client:Tick(5)
    Equal(#world.refreshes, 0, "not taken, unanswered: the plan does not wait for it")
    -- Taken, it comes first again.
    upcoming = { hasQuestValue = true, isActive = true, isUpcoming = false, isOver = false, needed = 60,
        quests = { { questID = 900, counts = true, isActive = true, count = 60 } } }
    world.Refresh()
    Equal(world.Bags(), "quest, quest, quest", "taken: the silk is the quest's, and the crate has no bundle")
    world.NoErrors("not taken: ")

    ----------------------------------------------------------------------------------------------
    -- Not wanted, switched off, a list that no longer holds, a toon below the crate's level
    ----------------------------------------------------------------------------------------------
    local FULL = { [0] = { { CRATE, 1 }, { WOOL, 20 } } }
    world = World(H.DeepCopy(FULL))
    Equal(world.Bags(), "own+quest, quest", "the base for what follows")
    -- The quest module's word on the sealed crate, put in its place.
    local questItems = world.env.CaerdonQuestItems
    local getItemQuestInfo = questItems.GetItemQuestInfo
    local answer
    function questItems:GetItemQuestInfo(itemID, ...)
        if itemID == SEALED then
            return answer
        end
        return getItemQuestInfo(self, itemID, ...)
    end
    answer = { hasQuestValue = false, isOver = true, quests = {} }
    world.Refresh()
    Equal(world.Bags(), "collected, ", "not wanted: every quest for the sealed crate behind the toon, and nothing is marked")
    local _, unwanted = world.At(0, 1)
    Equal(world.Line(unwanted, "Wanted"), "Wanted: false (every quest for the sealed crate is behind the toon)",
        "not wanted: the export says why")
    Equal(world.Tooltip(CRATE, 0, 1), "", "not wanted: no rows")
    answer = { hasQuestValue = false, isOver = false, keptOutByOptions = true, quests = {} }
    world.Refresh()
    Equal(world.Bags(), "collected, ", "not wanted: nor where the player's options keep its quests out")
    answer = { hasQuestValue = false, isOver = false, quests = {} }
    world.Refresh()
    Equal(world.Bags(), "own+quest, quest", "wanted: a quest for the sealed crate that is not behind the toon")

    -- The faction the crates are handed in for, moved to Inactive in the reputation window:
    -- the toon is not working on it, and its crates and their goods are judged as though
    -- there were no crates. The toon's own faction's, and not the other's.
    local inactive = {}
    local readInactive = world.env.CaerdonQuestItems.IsFactionInactive
    world.env.CaerdonQuestItems.IsFactionInactive = function(_, factionID) return inactive[factionID] == true end
    inactive[2587] = true
    world.Refresh()
    Equal(world.Bags(), "own+quest, quest", "inactive: the other side's trade faction says nothing of this toon's crates")
    inactive[2586] = true
    world.Refresh()
    Equal(world.Bags(), "collected, ", "inactive: its own trade faction set to inactive, and nothing is marked")
    local _, inactiveCrate = world.At(0, 1)
    Equal(world.Line(inactiveCrate, "Wanted"),
        "Wanted: false (the faction the crates are handed in for is set to inactive in the reputation window)",
        "inactive: the export says why")
    Equal(world.Tooltip(CRATE, 0, 1), "", "inactive: no rows")
    inactive[2586] = nil
    world.env.CaerdonQuestItems.IsFactionInactive = readInactive
    world.Refresh()
    Equal(world.Bags(), "own+quest, quest", "inactive: active again, the crate and its bundle are marked as before")

    world.config.Icon.ShowCrates = false
    world.Refresh()
    Equal(world.Bags(), "collected, ", "switched off: as though there were no crates")
    world.config.Icon.ShowCrates = true
    world.config.Icon.ShowQuestItems = false
    world.Refresh()
    Equal(world.Bags(), "collected, ", "the quest icon switched off: the same")
    world.config.Icon.ShowQuestItems = true

    -- A hotfix: the crate takes thirty wool now, and the list written down is not gone by.
    world.description = "Fill the crate with any bundle from the following list:\r\n- 30 Wool Cloth\r\n- 40 Silk Cloth\r\n- 20 Medium Leather"
    world.Refresh()
    Equal(world.Bags(), "quest, ", "list: amounts that are not in the spell's text leave the crate its quest icon and no bundle")
    local _, changedCrate = world.At(0, 1)
    Check(world.Line(changedCrate, "Its List Against"):find("NOT in the text", 1, true) ~= nil, "list: the export says so")
    Equal(world.Tooltip(CRATE, 0, 1), "", "list: no rows for a list that does not hold")
    -- No text yet: the list is gone by as written.
    world.description = ""
    world.Refresh()
    Equal(world.Bags(), "own+quest, quest", "list: with no text for the spell the list stands")
    world.NoErrors("not wanted: ")

    world = World(H.DeepCopy(FULL), { level = 8 })
    Equal(world.Bags(), "lowSkill+quest, quest", "below the crate's level: the grey gear")

    ----------------------------------------------------------------------------------------------
    -- A client that has another item under the crate's ID
    ----------------------------------------------------------------------------------------------
    world = World(H.DeepCopy(FULL), { flavor = "retail", otherItem = true })
    local before = world.Bags()
    Check(not before:find("quest", 1, true), "another client: nothing is a quest's, got " .. before)
    Equal(world.counted[CRATE + 1], nil, "another client: no crate is counted")
    world.NoErrors("another client: ")
end
