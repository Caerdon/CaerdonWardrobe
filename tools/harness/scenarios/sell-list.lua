-- The sell list (CaerdonSellList.lua) and its window (CaerdonSellWindow.lua): what the toon
-- carries that has the plain coin, listed at a vendor and sold on a click.
--
-- The list takes a pile whose verdict is "sellable" as the copy in its slot has it, and
-- nothing else: not one worth auctioning, not one to mail, not a verdict that is not made, not
-- a pile no vendor buys, one that is locked, or a piece the game would ask about before the
-- sale. A click sells as many as the buyback holds, the most worth first, each judged again
-- right before its own sale and waited for until it has left its slot. A batch ends at the
-- first pile that does not leave, at the game's question, where the client refuses the call
-- and when the vendor's window closes; and nothing is ever used where no vendor's window is.
--
-- The game is hand-made: item-rules.lua's hunter of 54 with its potions and bandages (a
-- Forever client's values), its trophy fish, toy and silk, a second fish the auction house
-- pays for and a toy no vendor buys (made up). The vendor is the scenario's: a pile used
-- while its window is open leaves its slot a tenth of a second later, or the game asks, or
-- refuses, or nothing happens, as the test says. Nothing here was seen in a client: what a
-- client does with a sale made from code is the test addon's record (/cwtest sell), which
-- this follows (a pile is gone within half a second, with no click behind the call).
--
-- Automatic, the sale is made without the click, once a visit; what was sold stays in the
-- window with a button that buys it back, and a pile that comes back is asked about once an
-- item. The vendor's buyback is the scenario's too: twelve rows, the oldest pushed out, a row
-- bought back a tenth of a second after it was asked for, into the backpack's first free slot.
--
-- The window is run as far as its logic goes: the frames are the harness's. How it looks is
-- not in it.
--
-- Real code: the addon's item side and core, features/Tooltip.lua, features/DebugFrame.lua,
-- config/Config.lua, ConfigPanel.lua and Icons.lua, Blizzard's base files from the mirror.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local TOON = { name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER", race = "Dwarf",
        faction = "Alliance", level = 54 }

    local ON_USE, REQUIREMENT, SKILL, TRADE_TIME = 44, 43, 2, 36
    local function Potion(name, level, minLevel, price, spellID, line)
        return { name = name, quality = 1, level = level, minLevel = minLevel, type = "Consumable", subType = "Potions",
            stack = 5, equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = price, classID = 0, subClassID = 1, bindType = 0,
            spell = { name = "Healing Potion", id = spellID },
            tooltip = { { text = line, type = ON_USE, r = 0, g = 1, b = 0, spellID = spellID } } }
    end
    local function Bandage(name, rank, spellID)
        return { name = name, quality = 1, level = 1, minLevel = 0, type = "Consumable", subType = "Bandages",
            stack = 20, equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = 28, classID = 0, subClassID = 7,
            spell = { name = "First Aid", id = spellID },
            tooltip = { { text = "Use: Heals 161 damage over 7 sec.", type = ON_USE, r = 0, g = 1, b = 0, spellID = spellID },
                { text = "Requires First Aid (" .. rank .. ")", type = REQUIREMENT, requirementType = SKILL } } }
    end
    local function Fish(name)
        return { name = name, quality = 1, level = 20, minLevel = 0, type = "Miscellaneous", subType = "Junk",
            stack = 1, equipLoc = "INVTYPE_HOLDABLE", price = 40, classID = 15, subClassID = 0, bindType = 0, tooltip = {} }
    end
    local function Toy(name, price)
        return { name = name, quality = 3, level = 1, minLevel = 0, type = "Miscellaneous", subType = "Other",
            stack = 1, equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = price, classID = 15, subClassID = 4, bindType = 0,
            tooltip = {} }
    end
    -- A piece of armor with a look (equipment.lua's): the appearance says who can learn it.
    local function Armor(name, slot, appearance, more)
        local item = { name = name, quality = 2, level = 25, minLevel = 20, type = "Armor", subType = "Leather",
            stack = 1, equipLoc = slot, price = 500, classID = 4, subClassID = 2, bindType = 1,
            tooltip = { { text = "Soulbound", type = 20, bonding = 4 } }, appearance = appearance }
        for key, value in pairs(more or {}) do
            item[key] = value
        end
        return item
    end
    local SHIRT, WORN_SHIRT, HELM, VEST, FAMILY_SHIRT = 970401, 970402, 970403, 970404, 970405
    local SUPERIOR, MAJOR, WOOL, HEAVY_WOOL, SILK = 3928, 13446, 3530, 970201, 996007
    local FISH, PIKE, TOY, GIFT = 970301, 970305, 970302, 970306
    local ITEMS = {
        [SUPERIOR] = Potion("Superior Healing Potion", 45, 35, 250, 4042, "Use: Restores 875 to 1,125 health."),
        [MAJOR] = Potion("Major Healing Potion", 55, 45, 1000, 17534, "Use: Restores 1,312 to 2,188 health."),
        [WOOL] = Bandage("Wool Bandage", 50, 3267),
        [HEAVY_WOOL] = Bandage("Heavy Wool Bandage", 75, 960207),
        [FISH] = Fish("Test Trophy Fish"),
        -- The auction house pays for this one (PRICES).
        [PIKE] = Fish("Test Trophy Pike"),
        [TOY] = Toy("Test Toy", 25),
        -- A toy no vendor buys.
        [GIFT] = Toy("Test Gift", 0),
        -- A shirt whose look nobody has learned, one whose look is known, a helm of plate
        -- that only another class learns, and a vest this toon could put on.
        [SHIRT] = Armor("Test Shirt", "INVTYPE_BODY", { appearanceID = 5401, sourceID = 7401 },
            { subType = "Miscellaneous", subClassID = 0, minLevel = 0, level = 10, price = 60 }),
        [WORN_SHIRT] = Armor("Test Known Shirt", "INVTYPE_BODY", { appearanceID = 5402, sourceID = 7402, collected = true },
            { subType = "Miscellaneous", subClassID = 0, minLevel = 0, level = 10, price = 70 }),
        [HELM] = Armor("Test Plate Helm", "INVTYPE_HEAD",
            { appearanceID = 5403, sourceID = 7403, valid = false, canCollect = false, account = true },
            { subType = "Plate", subClassID = 4, price = 300 }),
        -- A shirt bound to the account (Enum.ItemBind.ToWoWAccount).
        [FAMILY_SHIRT] = Armor("Test Family Shirt", "INVTYPE_BODY", { appearanceID = 5405, sourceID = 7405 },
            { subType = "Miscellaneous", subClassID = 0, minLevel = 0, level = 10, price = 80, bindType = 7,
                tooltip = { { text = "Account bound", type = 20, bonding = 2 } } }),
        [VEST] = Armor("Test Vest", "INVTYPE_CHEST", { appearanceID = 5404, sourceID = 7404 }, { price = 200 }),
        [SILK] = { name = "Camp Silk", quality = 1, level = 20, minLevel = 0, type = "Tradeskill", subType = "Cloth",
            stack = 20, equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = 10, classID = 7, subClassID = 5, bindType = 0,
            tooltip = {} },
    }
    local PRICES = { [PIKE] = 50000 }
    local BANK = 6
    -- Another toon's recorded recipe that takes the silk (quest-piles.lua's).
    local SAVED = { globalRecipeNameToID = {}, Farrealm = {
        Mira = { knownRecipes = {}, scannedProfessions = {}, tools = {}, recipes = {
            Tailoring = { skillLine = 197, rank = 80, maxRank = 150, line = "Tailoring", complete = true, build = "70938",
                recipes = { [9101] = { name = "Camp Bag", learned = true, difficulty = 1, maxTrivialLevel = 120,
                    reagents = { [SILK] = 3 } } } } } },
    } }
    local PROFESSIONS = { Farrealm = { Mira = { Tailoring = { skillLevel = 80 } } } }

    -- slots: [bag] = { [slot] = { id, count, locked = true, tradeTimer = true, sale = how the
    -- vendor takes it } }, changed by the vendor and by the test as it goes.
    -- options: page (the settings pages are loaded and built), config(saved) (changes the
    -- saved settings before they are loaded), merchantFrame (the game's vendor window is on
    -- screen).
    local function World(flavor, slots, options)
        options = options or {}
        local world = { slots = slots, used = {}, usedAway = 0, money = 0, registrants = {}, retrieving = {},
            vendor = false, sale = "sell", buyback = {}, backAsked = 0, dialogs = {} }
        local game = H.StockGame(TOON, ITEMS)
        -- The stock game says it is WoW Forever, whichever client's listings are used. One
        -- that says it is retail, where the test asks for it.
        if options.retailGame then
            game:Set("WOW_PROJECT_ID", 1)
            game:Set("GetBuildInfo", function() return "12.1.5", "70961", "Nov 1 2026", 120105 end)
        end
        world.game = game
        local function Pile(bag, slot)
            return world.slots[bag] and world.slots[bag][slot] or nil
        end
        local function Place(location)
            if type(location) == "table" and location.IsBagAndSlot and location:IsBagAndSlot() then
                return Pile(location:GetBagAndSlot())
            end
        end
        local stockHyperlink = game.names["C_TooltipInfo.GetHyperlink"]
        game:Set("C_TooltipInfo.GetHyperlink", function(link)
            local itemID = tonumber(tostring(link):match("item:(%d+)"))
            -- The client has no tooltip for it yet, where the test says so.
            if world.retrieving[itemID] then
                return { dataInstanceID = 7000 + itemID, lines = { { leftText = world.env.RETRIEVING_ITEM_INFO, type = 0 } } }
            end
            local data = stockHyperlink(link)
            for _, line in ipairs(data and data.lines or {}) do
                if line.type == REQUIREMENT and line.requirementType == SKILL then
                    line.usable = true
                end
            end
            return data
        end)
        local hyperlink = game.names["C_TooltipInfo.GetHyperlink"]
        game:Set("C_Item.DoesItemExist", function(location) return Place(location) ~= nil end)
        game:Set("C_Item.GetItemLink", function(location) return Place(location) and game.Link(Place(location)[1]) end)
        game:Set("C_Item.GetItemID", function(location) return Place(location) and Place(location)[1] end)
        game:Set("C_Item.GetItemQuality", function(location) return Place(location) and ITEMS[Place(location)[1]].quality end)
        game:Set("C_Item.GetItemName", function(location) return Place(location) and ITEMS[Place(location)[1]].name end)
        game:Set("C_Item.IsBound", function(location) return Place(location) ~= nil and Place(location).bound == true end)
        game:Set("C_Item.GetCurrentItemLevel", function(location) return Place(location) and ITEMS[Place(location)[1]].level end)
        game:Set("C_Item.GetItemGUID", function(location)
            local bag, slot = location:GetBagAndSlot()
            return Place(location) and ("Item-1-0-0000" .. bag .. "00" .. slot) or nil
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
        game:Set("C_Item.GetItemIconByID", function(itemID) return ITEMS[itemID] and (134000 + itemID % 100) or nil end)
        game:Set("C_Item.GetItemQualityByID", function(itemID) return ITEMS[itemID] and ITEMS[itemID].quality or nil end)
        game:Set("C_Container.GetContainerNumSlots", function(bag) return world.slots[bag] and 20 or 0 end)
        game:Set("C_Container.GetContainerItemID", function(bag, slot) return Pile(bag, slot) and Pile(bag, slot)[1] or nil end)
        game:Set("C_Container.GetContainerItemLink", function(bag, slot)
            return Pile(bag, slot) and game.Link(Pile(bag, slot)[1]) or nil
        end)
        game:Set("C_Container.GetContainerItemInfo", function(bag, slot)
            local pile = Pile(bag, slot)
            return pile and { itemID = pile[1], stackCount = pile[2], hyperlink = game.Link(pile[1]),
                isLocked = pile.locked == true, quality = ITEMS[pile[1]].quality, isReadable = false, hasLoot = false,
                isBound = pile.bound == true, hasNoValue = ITEMS[pile[1]].price == 0, iconFileID = 134000 + pile[1] % 100 } or nil
        end)
        game:Set("C_Container.GetContainerItemPurchaseInfo", function() return nil end)
        game:Set("C_Container.GetContainerItemQuestInfo", function() return { isQuestItem = false, isActive = false } end)
        -- A slot's tooltip: the link's, and for a piece that can still be traded the line that
        -- says for how long, which the client gives a type of its own.
        game:Set("C_TooltipInfo.GetBagItem", function(bag, slot)
            local pile = Pile(bag, slot)
            if not pile then
                return nil
            end
            world.slotTooltips = (world.slotTooltips or 0) + 1
            local data = hyperlink(game.Link(pile[1]))
            if pile.tradeTimer then
                data = { lines = { unpack(data.lines) } }
                data.lines[#data.lines + 1] = { type = TRADE_TIME,
                    leftText = "You may trade this item with players that were also eligible to loot this item for the next 1 hour 58 min." }
            end
            return data
        end)
        -- The vendor. A pile used while the window is open leaves its slot a moment later with
        -- its coins, unless the pile or the test says what else the game does with it. Used
        -- while no window is open, the game would use the item: counted, and never to happen.
        game:Set("C_Container.UseContainerItem", function(bag, slot)
            local pile = Pile(bag, slot)
            if not world.vendor then
                world.usedAway = world.usedAway + 1
                return
            end
            world.used[#world.used + 1] = pile and (ITEMS[pile[1]].name .. " x" .. pile[2]) or "nothing"
            if not pile then
                return
            end
            local how = pile.sale or world.sale
            if how == "sell" then
                world.client.env.C_Timer.After(world.answerAfter or 0.1, function()
                    if world.slots[bag][slot] == pile then
                        world.slots[bag][slot] = nil
                        world.money = world.money + ITEMS[pile[1]].price * pile[2]
                        -- The buyback's newest row; the oldest goes where there is no room.
                        -- A vendor whose rows are slow has it a moment after the bags changed.
                        local function Row()
                            world.buyback[#world.buyback + 1] = { pile[1], pile[2] }
                            if #world.buyback > (options.buyback or 12) then
                                table.remove(world.buyback, 1)
                            end
                            world.client:Fire("MERCHANT_UPDATE")
                        end
                        if world.rowLag then
                            world.client:Fire("BAG_UPDATE_DELAYED")
                            world.client.env.C_Timer.After(world.rowLag, Row)
                        else
                            world.buyback[#world.buyback + 1] = { pile[1], pile[2] }
                            if #world.buyback > (options.buyback or 12) then
                                table.remove(world.buyback, 1)
                            end
                            world.client:Fire("BAG_UPDATE_DELAYED")
                            world.client:Fire("MERCHANT_UPDATE")
                        end
                    end
                end)
            elseif how == "confirm" then
                world.client:Fire("MERCHANT_CONFIRM_TRADE_TIMER_REMOVAL", game.Link(pile[1]))
            elseif how == "refuse" then
                world.client:Fire("ADDON_ACTION_FORBIDDEN", "CaerdonWardrobe", "UseContainerItem()")
            elseif how == "another addon's" then
                world.client:Fire("ADDON_ACTION_FORBIDDEN", "SomeOtherAddon", "CastSpellByName()")
            end
            -- "nothing": the pile stays where it is.
        end)
        game:Set("BUYBACK_ITEMS_PER_PAGE", options.buyback or 12)
        game:Set("GetNumBuybackItems", function() return #world.buyback end)
        game:Set("GetBuybackItemLink", function(index)
            return world.buyback[index] and game.Link(world.buyback[index][1]) or nil
        end)
        game:Set("GetBuybackItemInfo", function(index)
            local row = world.buyback[index]
            if row then
                return ITEMS[row[1]].name, 134000 + row[1] % 100, ITEMS[row[1]].price * row[2], row[2], 1, true
            end
        end)
        -- A row bought back: gone from the rows and in the backpack's first free slot a moment
        -- later, unless the bags have no room, where the game does nothing but say so.
        game:Set("BuybackItem", function(index)
            world.backAsked = world.backAsked + 1
            local row = world.buyback[index]
            if not row or world.bagsFull then
                return
            end
            world.client.env.C_Timer.After(0.1, function()
                for at, other in ipairs(world.buyback) do
                    if other == row then
                        table.remove(world.buyback, at)
                        local slot = 1
                        while world.slots[0][slot] do
                            slot = slot + 1
                        end
                        world.slots[0][slot] = { row[1], row[2] }
                        world.money = world.money - ITEMS[row[1]].price * row[2]
                        world.client:Fire("MERCHANT_UPDATE")
                        world.client:Fire("BAG_UPDATE_DELAYED")
                        return
                    end
                end
            end)
        end)
        -- The game's dialogs: which was shown, with what.
        game:Set("StaticPopup_Show", function(which, text, _, data)
            world.dialogs[#world.dialogs + 1] = { which = which, text = text, data = data }
            return {}
        end)
        game:Set("C_Spell.GetSpellDescription", function(spellID)
            for _, item in pairs(ITEMS) do
                if item.spell and item.spell.id == spellID then
                    return (item.tooltip[1].text:gsub("^Use: ", ""))
                end
            end
        end)
        game:Set("C_Bank.FetchPurchasedBankTabIDs", function(bankType) return bankType == 0 and { BANK } or {} end)
        game:Set("C_AddOns.GetAddOnInfo", function(name) return name, name, "", true, nil, "INSECURE" end)
        game:Set("PLAYER_FACTION_GROUP", { [0] = "Horde", [1] = "Alliance" })
        -- The toy box has both toys, and the toon has them.
        game:Set("C_ToyBox.GetToyLink", function(itemID) return (itemID == TOY or itemID == GIFT) and game.Link(itemID) or nil end)
        game:Set("C_ToyBox.GetToyInfo", function(itemID)
            if itemID == TOY or itemID == GIFT then
                return itemID, ITEMS[itemID].name, 134400, false, false
            end
        end)
        game:Set("PlayerHasToy", function(itemID) return itemID == TOY or itemID == GIFT end)

        game:Set("Auctionator.API.v1.GetAuctionPriceByItemLink", function(_, link)
            return PRICES[tonumber(tostring(link):match("item:(%d+)"))]
        end)
        game:Set("Auctionator.API.v1.GetAuctionAgeByItemLink", function() return 0 end)
        game:Set("Auctionator.API.v1.RegisterForDBUpdate", function() end)

        -- features/Tooltip.lua registers with it as it loads.
        game:Set("TooltipDataProcessor.AddTooltipPostCall", function() end)
        game:Set("TooltipDataProcessor.AddTooltipPreCall", function() end)
        game:Set("TooltipDataProcessor.AddLinePreCall", function() end)
        game:Set("GetMouseFoci", function() return {} end)
        game:Set("UIErrorsFrame", { AddMessage = function() end })
        -- The game's tooltip, as far as a row and a button fill it.
        game:Set("GameTooltip", {
            IsShown = function() return false end,
            SetOwner = function() end, GetOwner = function() end, SetText = function() end, AddLine = function() end,
            SetBagItem = function(_, bag, slot) world.tooltipSlot = bag .. ":" .. slot end,
            SetHyperlink = function(_, link) world.tooltipLink = link end,
            Show = function() end, Hide = function() world.tooltipSlot = nil end,
        })
        game:Set("GameTooltip_SetTitle", function(_, text) world.hoverLines = { text } end)
        game:Set("GameTooltip_AddNormalLine", function(_, text) world.hoverLines[#world.hoverLines + 1] = text end)
        game:Set("UIDropDownMenu_CreateInfo", function() return {} end)
        game:Set("UIDropDownMenu_AddButton", function() end)
        game:Set("Settings.RegisterCanvasLayoutSubcategory", function(_, _, title)
            world.categories = (world.categories or 0) + 1
            local id = 100 + world.categories
            return { GetID = function() return id end }, {}
        end)
        game:Set("Settings.OpenToCategory", function(id) world.openedCategory = id end)
        game:Set("SettingsPanel", { IsShown = function() return false end, Close = function() end })
        game:Set("OpenAllBags", function() end)
        game:Set("UISpecialFrames", {})
        game:Set("InCombatLockdown", function() return world.inCombat == true end)
        -- What the pointer carries.
        game:Set("GetCursorInfo", function()
            if world.cursor then
                return world.cursor[1], world.cursor[2]
            end
        end)
        game:Set("ClearCursor", function() world.cursor = nil end)
        game:Set("GetMoneyString", function(copper) return tostring(copper) .. "c" end)
        game:Set("ITEM_QUALITY_COLORS", { [1] = { r = 1, g = 1, b = 1 }, [3] = { r = 0, g = 0.44, b = 0.87 } })
        game:Set("ChatFrameUtil.InsertLink", function() return false end)
        game:Set("SettingsRegistrar.AddRegistrant", function(_, registrant)
            world.registrants[#world.registrants + 1] = registrant
        end)
        game:Set("PlaySound", function() end)
        game:Set("SOUNDKIT", { IG_MAINMENU_OPTION_CHECKBOX_ON = 856, IG_MAINMENU_OPTION_CHECKBOX_OFF = 857 })

        local client = H.Client.New({ flavor = flavor, provider = game })
        game.client = client
        world.client, world.env = client, client.env
        H.LoadBlizzardBase(client)
        -- A frame knows what the window asks of it: whether a button can be clicked, how
        -- faint a row is, where the window was put, and a checkbox whether it is checked.
        local newFrame = client.env.CreateFrame
        rawset(client.env, "CreateFrame", function(frameType, name, parent, template)
            local frame = newFrame(frameType, name, parent, template)
            local enabled, alpha, checked = true, 1, false
            rawset(frame, "SetEnabled", function(_, value) enabled = value and true or false end)
            rawset(frame, "IsEnabled", function() return enabled end)
            rawset(frame, "SetAlpha", function(_, value) alpha = value end)
            rawset(frame, "GetAlpha", function() return alpha end)
            rawset(frame, "ClearAllPoints", function(self) rawset(self, "points", {}) end)
            rawset(frame, "SetPoint", function(self, point, relativeTo, relativePoint, x, y)
                local points = rawget(self, "points") or {}
                rawset(self, "points", points)
                points[#points + 1] = { point, relativeTo, relativePoint, x, y }
            end)
            rawset(frame, "GetPoint", function(self, index)
                local point = (rawget(self, "points") or {})[index or 1]
                if type(point) == "table" then
                    return point[1], point[2], point[3], point[4], point[5]
                end
            end)
            if frameType == "CheckButton" then
                rawset(frame, "SetChecked", function(_, value) checked = value and true or false end)
                rawset(frame, "GetChecked", function() return checked end)
            end
            if frameType == "CheckButton" or template == "UIDropDownMenuTemplate" then
                rawset(frame, "Text", newFrame("FontString", nil, frame))
            end
            if template == "WowStyle1DropdownTemplate" then
                rawset(frame, "SetupMenu", function() end)
                rawset(frame, "OverrideText", function() end)
            end
            return frame
        end)
        if options.merchantFrame then
            world.merchantFrame = client:NewFrame("Frame", "MerchantFrame")
        end
        local namespace = H.LoadAddon(client, "CaerdonWardrobe", H.addonDir)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/Config.lua", namespace)
        if options.page then
            client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/ConfigPanel.lua", namespace)
            client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/Icons.lua", namespace)
        end
        local config = H.DeepCopy(namespace:GetDefaultConfig())
        if options.config then
            options.config(config)
        end
        rawset(client.env, "CaerdonWardrobeConfig", config)
        rawset(client.env, "CaerdonRecipeData", H.DeepCopy(SAVED))
        rawset(client.env, "CaerdonProfessionData", H.DeepCopy(PROFESSIONS))
        client:Fire("ADDON_LOADED", "CaerdonWardrobe")
        client:Fire("VARIABLES_LOADED")
        client:Fire("PLAYER_LOGIN")
        client:Fire("PLAYER_ENTERING_WORLD", true, false)
        client:Tick(40)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "features/DebugFrame.lua", namespace)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "features/Tooltip.lua", namespace)
        Equal(#client.errors, 0, flavor .. ": no error reached the error handler at the start")
        world.namespace = namespace
        world.config, world.keep = client.env.CaerdonWardrobeConfig, client.env.CaerdonItemRules
        world.sell, world.window = client.env.CaerdonSellList, namespace.SellWindow
        local core = client.env.CaerdonWardrobe
        world.core = core

        if options.page then
            namespace.SettingsCategory = namespace.SettingsCategory or {}
            for _, registrant in ipairs(world.registrants) do
                registrant()
            end
        end

        -- A vendor's window opens, and closes.
        -- The game's own word of being at a vendor: none to ask where the test says so.
        game:Set("C_PlayerInteractionManager.IsInteractingWithNpcOfType", function(kind)
            if world.noWord then
                return nil
            end
            return world.vendor == true and kind == client.env.Enum.PlayerInteractionType.Merchant
        end)
        function world.OpenVendor()
            world.vendor = true
            client:Fire("MERCHANT_SHOW")
            client:Tick(3)
        end
        function world.CloseVendor()
            world.vendor = false
            client:Fire("MERCHANT_CLOSED")
            client:Tick(3)
        end
        function world.BagsChanged()
            client:Fire("BAG_UPDATE_DELAYED")
            client:Tick(3)
        end
        function world.Shown()
            return world.window.frame ~= nil and world.window.frame:IsShown() == true
        end
        -- The list's rows as the module has them: "name xcount worth", a star before one that
        -- is in the batch.
        function world.List()
            local rows = {}
            for _, row in ipairs(world.sell:GetState().rows) do
                rows[#rows + 1] = ("%s%s x%d %dc"):format(row.inBatch and "*" or "", row.name, row.count, row.worth)
            end
            return table.concat(rows, " | ")
        end
        -- The window's rows as they are drawn: "(dim) name [count]: why, price".
        function world.Rows()
            local rows = {}
            for _, row in ipairs(world.window.rows or {}) do
                if row.entry and row:IsShown() then
                    local count = row.count:GetText()
                    rows[#rows + 1] = ("%s%s%s: %s, %s"):format(row:GetAlpha() < 1 and "(dim) " or "", row.name:GetText(),
                        count ~= "" and (" [" .. count .. "]") or "", H.PlainRowIcons(row.reason:GetText()),
                        row.price:GetText())
                end
            end
            return table.concat(rows, " | ")
        end
        function world.Click(button)
            button:GetScript("OnClick")(button)
        end
        -- The window's rows of what was sold, as the module has them: "name xcount".
        function world.Sold()
            local rows = {}
            for _, record in ipairs(world.sell:GetState().sold) do
                rows[#rows + 1] = ("%s x%d"):format(record.name, record.count)
            end
            return table.concat(rows, " | ")
        end
        -- The window's row of a pile that was sold, by its item.
        function world.SoldRow(itemID, count)
            for _, row in ipairs(world.window.rows or {}) do
                if row.entry and row.entry.sold and row:IsShown() and row.entry.itemID == itemID and
                    (count == nil or row.entry.count == count) then
                    return row
                end
            end
        end
        -- A tick of a checkbox, as a click makes it.
        function world.Tick(checkbox, on)
            checkbox:SetChecked(on)
            checkbox:GetScript("OnClick")(checkbox)
        end
        function world.Printed()
            local lines = {}
            for _, line in ipairs(client.printed or {}) do
                lines[#lines + 1] = tostring(line)
            end
            return table.concat(lines, " // ")
        end
        -- The window's own button and Escape: it leaves the screen with no word to the addon.
        function world.CloseWindow()
            client:SetFrameShown(world.window.frame, false)
            client:Tick(2)
        end
        -- Ticks until no batch is being sold.
        function world.UntilSold(seconds)
            return client:TickUntil(function() return not world.sell:IsSelling() end, seconds or 30)
        end
        -- A hover text as the game would show it, its title and its lines joined.
        function world.Hover(frame)
            world.hoverLines = {}
            frame:GetScript("OnEnter")(frame)
            return table.concat(world.hoverLines, " | ")
        end
        -- What the window says: the strip at the list's foot where it has what the player did
        -- or is asked; else what went wrong there, then the foot's line.
        function world.Foot()
            return world.window.status:GetText() or ""
        end
        function world.Notice()
            return world.window.notice:IsShown() and (world.window.noticeText:GetText() or "") or ""
        end
        function world.Status()
            local notice, foot = world.Notice(), world.Foot()
            if notice ~= "" and world.window.note then
                return notice
            elseif notice ~= "" and foot ~= "" then
                return notice .. " " .. foot
            end
            return notice ~= "" and notice or foot
        end
        local function Loaded(item)
            local loaded = false
            item:ContinueOnItemLoad(function() loaded = true end)
            client:TickUntil(function() return loaded end, 10)
            return item
        end
        -- The pile in a slot: what the sell list makes of it.
        -- The verdict of the copy in a slot: its status and what was noted with it.
        function world.Verdict(bag, slot)
            local item = Loaded(client.env.CaerdonItem:CreateFromBagAndSlot(bag, slot))
            local _, status, _, result = item:GetCaerdonStatus(core:GetFeature("Bags"), { bag = bag, slot = slot })
            return status, result or {}
        end
        function world.Info(bag, slot)
            return Loaded(client.env.CaerdonItem:CreateFromBagAndSlot(bag, slot)):GetSellInfo()
        end
        function world.Export(bag, slot)
            local feature = core:GetFeature("DebugFrame")
            local payload = feature:BuildClipboardPayload(Loaded(client.env.CaerdonItem:CreateFromBagAndSlot(bag, slot)))
            local section, inside = {}, false
            for line in (payload .. "\n"):gmatch("(.-)\n") do
                if line == "[Sell List]" then
                    inside = true
                elseif inside and (line == "" or line:sub(1, 1) == "[") then
                    break
                elseif inside then
                    section[#section + 1] = (line:gsub("^%s+", ""))
                end
            end
            return table.concat(section, "; ")
        end
        -- A button of some window that shows a bag slot's pile, and whether it is lit.
        function world.SlotButton(bag, slot)
            local button = client.env.CreateFrame("Button", nil, client.env.UIParent)
            rawset(button, "GetFrameLevel", function() return 3 end)
            core:UpdateButton(button, Loaded(client.env.CaerdonItem:CreateFromBagAndSlot(bag, slot)),
                core:GetFeature("DebugFrame"), { bag = bag, slot = slot }, {})
            return button
        end
        function world.Lit(button)
            local overlay = core:GetCaerdonButton(button)
            return overlay ~= nil and overlay.caerdonLight ~= nil and overlay.caerdonLight:IsShown()
        end
        function world.NoErrors(label)
            Equal(#client.errors, 0, label .. "no error reached the error handler")
            for _, message in ipairs(client.errors) do
                print("        error: " .. tostring(message))
            end
        end
        return world
    end

    -- The bags most of the tests begin with. Five of the best potion, so every pile of the
    -- next one is outgrown; the heavier bandage, so the wool one is.
    local function Bags()
        return { [0] = {
            { MAJOR, 5 },        -- 1: kept
            { SUPERIOR, 5 },     -- 2: to sell, 1250c
            { SUPERIOR, 3 },     -- 3: to sell, 750c
            { HEAVY_WOOL, 20 },  -- 4: kept
            { WOOL, 20 },        -- 5: to sell, 560c
            { SILK, 20 },        -- 6: to mail
            { FISH, 1 },         -- 7: to sell, 40c
            { PIKE, 1 },         -- 8: to auction
            { TOY, 1 },          -- 9: to sell, 25c
            { GIFT, 1 },         -- 10: to sell, and no vendor buys it
        }, [BANK] = { { SUPERIOR, 5 } } }
    end
    local WHOLE = "*Superior Healing Potion x5 1250c | *Superior Healing Potion x3 750c | *Wool Bandage x20 560c | " ..
        "*Test Trophy Fish x1 40c | *Test Toy x1 25c"

    for _, flavor in ipairs({ "forever", "retail" }) do
        local label = flavor .. ": "

        ------------------------------------------------------------------------------------
        -- What the list takes
        ------------------------------------------------------------------------------------
        do
            local world = World(flavor, Bags())
            Equal(world.sell:GetState().open, false, label .. "list: no vendor's window is open at the start")
            Equal(world.List(), "", label .. "list: and the list is empty")
            local builds = world.sell:GetDebugState().builds
            world.BagsChanged()
            world.core:RefreshItems("test")
            world.client:Tick(5)
            Equal(world.sell:GetDebugState().builds, builds, label .. "list: nothing is made of the bags away from a vendor")
            Equal(world.Shown(), false, label .. "list: and no window is there")

            world.OpenVendor()
            Equal(world.List(), WHOLE, label .. "list: at a vendor, the piles with the plain coin, the most worth first")
            local state = world.sell:GetState()
            Equal(state.batch, 5, label .. "list: all five are one batch")
            Equal(state.worth, 2625, label .. "list: which brings what they sell for")
            Equal(state.waiting, 0, label .. "list: and no verdict is waited for")
            Equal(state.rows[1].rule, "potion", label .. "list: a row has its rule's name")
            Equal(state.rows[1].ruleText, "Outgrown potion", label .. "list: and its words")
            Equal(state.rows[4].rule, "junk", label .. "list: the fish by the junk rule")
            Equal(state.rows[1].byRule, false, label .. "list: none of them by a rule of the player's")

            -- Each copy, asked of the item.
            local info = world.Info(0, 2)
            Equal(info.listed, true, label .. "copy: the outgrown potion is one the list sells")
            Equal(info.worth, 1250, label .. "copy: for five times a vendor's price")
            info = world.Info(0, 1)
            Equal(info.listed, false, label .. "copy: the best potion is not")
            Equal(info.why, "status", label .. "copy: it has no coin")
            info = world.Info(0, 6)
            Equal(info.why, "status", label .. "copy: nor is silk for another toon")
            Equal(info.status, "send", label .. "copy: which has the mail icon")
            info = world.Info(0, 8)
            Equal(info.status, "auction", label .. "copy: a fish the auction house pays for has that icon")
            Equal(info.listed, false, label .. "copy: and is not sold to a vendor")
            Equal(info.rule, "junk", label .. "copy: though the junk rule made it one to get rid of")
            info = world.Info(0, 10)
            Equal(info.status, "sellable", label .. "copy: a toy the toon has, that no vendor buys, has the coin")
            Equal(info.why, "noPrice", label .. "copy: and is left out for that")
            Equal(world.Info(BANK, 1), nil, label .. "copy: a pile in the bank is none of the list's")
            local outside = world.env.CaerdonItem:CreateFromItemID(SUPERIOR)
            Equal(outside:GetSellInfo(), nil, label .. "copy: nor is a copy that lies in no slot")
            -- A verdict as the module is handed it.
            local potion = world.env.CaerdonItem:CreateFromBagAndSlot(0, 2)
            info = world.sell:JudgeCopy(potion, 0, 2, false, "its tooltip")
            Equal(info.why, "waiting", label .. "copy: a verdict that is not made is waited for")
            Equal(info.waitsFor, "its tooltip", label .. "copy: and says for what")
            info = world.sell:JudgeCopy(potion, 0, 2, true, "quest", { spareRule = "questDone" })
            Equal(info.why, "status", label .. "copy: a quest's item with the coin as its small mark is not the plain coin")
            info = world.sell:JudgeCopy(potion, 0, 2, true, "refundable", { spareRule = "potion" })
            Equal(info.why, "status", label .. "copy: nor is a copy that can be refunded")

            -- A pile that is locked, and a piece the game would ask about.
            world.slots[0][7].locked = true
            world.slots[0][9].tradeTimer = true
            world.BagsChanged()
            Equal(world.List(), "*Superior Healing Potion x5 1250c | *Superior Healing Potion x3 750c | *Wool Bandage x20 560c",
                label .. "list: a locked pile and a piece that can still be traded are left out")
            Equal(world.Info(0, 7).why, "locked", label .. "copy: the one for its lock")
            Equal(world.Info(0, 9).why, "tradeTimer", label .. "copy: the other for the game's question")
            local section = world.Export(0, 9)
            Check(section:find("This Copy: not on the list: the game would ask before the sale", 1, true) ~= nil and
                section:find("One To Sell By The Rule: toy (Toy you already have)", 1, true) ~= nil and
                section:find("A Vendor Pays: 25c for the pile of 1 (25c each)", 1, true) ~= nil,
                label .. "export: a piece the game would ask about (" .. section .. ")")
            world.slots[0][7].locked = nil
            world.slots[0][9].tradeTimer = nil
            world.BagsChanged()
            Equal(world.List(), WHOLE, label .. "list: without the lock and the timer they are back")

            -- Only the slots of the coin are asked for their tooltip.
            world.slotTooltips = 0
            world.sell:Look()
            Equal(world.slotTooltips, 5, label .. "list: a slot's tooltip is asked only of a pile that would be sold")

            section = world.Export(0, 2)
            Check(section:find("Opens By Itself At A Vendor: true", 1, true) ~= nil and
                section:find("A Vendor's Window Is Open: true", 1, true) ~= nil and
                section:find("Piles On The List: 5, worth 2625c (a batch: 5 of at most 12, worth 2625c; 0 without a verdict yet)", 1, true) ~= nil and
                section:find("This Copy: one the list sells", 1, true) ~= nil and
                section:find("One To Sell By The Rule: potion (Outgrown potion)", 1, true) ~= nil and
                section:find("A Vendor Pays: 1250c for the pile of 5 (250c each)", 1, true) ~= nil and
                section:find("Sold This Session: 0 piles in 0 batches, for 0c", 1, true) ~= nil,
                label .. "export: a pile on the list (" .. section .. ")")
            section = world.Export(0, 8)
            Check(section:find("This Copy: not on the list: it has not the plain coin (its status is \"auction\")", 1, true) ~= nil,
                label .. "export: a pile that is not (" .. section .. ")")
            section = world.Export(BANK, 1)
            Check(section:find("This Copy: not one for the list: it lies in no bag the toon carries", 1, true) ~= nil,
                label .. "export: a pile in the bank (" .. section .. ")")

            -- A verdict that is not made yet: waited for, and looked at again.
            world.retrieving[FISH] = true
            world.core:RefreshItems("test")
            world.client:Tick(3)
            state = world.sell:GetState()
            Equal(state.waiting, 1, label .. "waiting: a pile whose tooltip the client has not is waited for")
            Equal(#state.rows, 4, label .. "waiting: and is not on the list meanwhile")
            world.retrieving[FISH] = nil
            world.client:Tick(15)
            Equal(world.List(), WHOLE, label .. "waiting: it is there once its verdict is")
            Equal(world.sell:GetState().waiting, 0, label .. "waiting: and nothing is waited for")

            -- A refresh at a vendor makes the list again; the coin switched off for one rule.
            world.config.Icon.ShowOutgrownBandages = false
            world.core:RefreshItems("settings")
            world.client:Tick(5)
            Equal(world.List(), "*Superior Healing Potion x5 1250c | *Superior Healing Potion x3 750c | " ..
                "*Test Trophy Fish x1 40c | *Test Toy x1 25c", label .. "refresh: a rule switched off takes its pile off the list")
            world.config.Icon.ShowOutgrownBandages = true
            world.core:RefreshItems("settings")
            world.client:Tick(5)
            Equal(world.List(), WHOLE, label .. "refresh: and back on, puts it back")

            world.CloseVendor()
            Equal(world.List(), "", label .. "list: with the vendor's window closed it is empty")
            Equal(world.usedAway, 0, label .. "list: nothing was used")
            Equal(#world.used, 0, label .. "list: and nothing sold: no one clicked")
            world.NoErrors(label .. "list: ")
        end

        ------------------------------------------------------------------------------------
        -- The window
        ------------------------------------------------------------------------------------
        do
            local world = World(flavor, Bags())
            Equal(world.window.frame, nil, label .. "window: it is not made before a vendor is met")
            world.OpenVendor()
            Equal(world.Shown(), true, label .. "window: it opens with a vendor's window where the list has a row")
            Equal(world.Rows(), "Superior Healing Potion [5]: Outgrown potion, 1250c | " ..
                "Superior Healing Potion [3]: Outgrown potion, 750c | " ..
                "Wool Bandage [20]: Outgrown bandage, 560c | " ..
                "Test Trophy Fish: Does nothing when worn, 40c | " ..
                "Test Toy: Toy you already have, 25c", label .. "window: a row per pile, with why and what it brings")
            Equal(world.window.sell:GetText(), "Sell 5", label .. "window: the button says how many it sells")
            Equal(world.window.sell:IsEnabled(), true, label .. "window: and can be clicked")
            Equal(world.window.worth:GetText(), "2625c", label .. "window: beside it what they bring")
            Equal(world.Status(), "", label .. "window: the line at the foot says nothing yet")
            Equal(world.window.noteButton:IsShown(), false, label .. "window: and has no way back to offer")
            Equal(world.window.empty:IsShown(), false, label .. "window: the list is not empty")
            Equal(world.window.frame.points[1][1], "CENTER", label .. "window: with no vendor window of the game's, left of the middle")
            Check(world.Hover(world.window.sell):find("Sell 5 | Sells the rows at the top to this vendor", 1, true) ~= nil and
                world.Hover(world.window.sell):find("buyback holds 12 piles", 1, true) ~= nil and
                world.Hover(world.window.sell):find("dimmed", 1, true) == nil,
                label .. "window: the button's hover text (" .. world.Hover(world.window.sell) .. ")")
            Check(world.Hover(world.window.rows[1].action):find("Keep | Never marked to sell or to mail again", 1, true) ~= nil,
                label .. "window: a row's button says what it does (" .. world.Hover(world.window.rows[1].action) .. ")")

            -- A row under the pointer: the slot's own tooltip, and its copies lit.
            local button = world.SlotButton(0, 5)
            local item = world.window.rows[3].item
            item:GetScript("OnEnter")(item)
            Equal(world.tooltipSlot, "0:5", label .. "window: a row shows its slot's tooltip")
            Equal(world.Lit(button), true, label .. "window: and lights the pile in the bags")
            item:GetScript("OnLeave")(item)
            Equal(world.tooltipSlot, nil, label .. "window: which ends when the pointer leaves")
            Equal(world.Lit(button), false, label .. "window: with the light")

            -- Keep on a row: the item is on the player's list, and its piles are off this one.
            world.Click(world.window.rows[1].action)
            world.client:Tick(5)
            Equal(world.keep:IsListed(SUPERIOR), true, label .. "keep: the potion is on the player's list")
            Equal(world.env.CaerdonItemRulesData.items[SUPERIOR].rule, nil, label .. "keep: to keep")
            Equal(world.List(), "*Wool Bandage x20 560c | *Test Trophy Fish x1 40c | *Test Toy x1 25c",
                label .. "keep: and neither of its piles is on the list")
            Equal(world.Status(), "Superior Healing Potion is kept", label .. "keep: the line says so")
            Equal(world.window.noteButton:IsShown(), true, label .. "keep: with the way back")
            Equal(world.window.sell:GetText(), "Sell 3", label .. "keep: the button counts what is left")
            world.Click(world.window.noteButton)
            world.client:Tick(5)
            Equal(world.keep:IsListed(SUPERIOR), false, label .. "keep: taken back, the potion has no rule")
            Equal(world.List(), WHOLE, label .. "keep: and its piles are on the list again")
            Equal(world.Status(), "", label .. "keep: the line is empty")
            Equal(world.window.noteButton:IsShown(), false, label .. "keep: and the button gone")

            -- An item the player's own rule sells: the pin on its row. Kept from there, and
            -- taken back, it has that rule again.
            world.keep:SetRule(MAJOR, "sell")
            world.client:Tick(5)
            Equal(world.Rows():match("^[^|]+"), "Major Healing Potion [5]: (pin) Your rule: sell, 5000c ",
                label .. "rule: an item the player's rule sells is on the list with the pin")
            Equal(world.sell:GetState().rows[1].byRule, true, label .. "rule: and the row says it is the player's")
            world.keep:Set(MAJOR, 5)
            world.client:Tick(5)
            Equal(world.List(), WHOLE, label .. "rule: all but a stack of one stack sells none of it")
            world.keep:Set(MAJOR, nil)
            world.client:Tick(5)
            world.Click(world.window.rows[1].action)
            world.client:Tick(5)
            Equal(world.env.CaerdonItemRulesData.items[MAJOR].rule, nil, label .. "rule: kept from its row, it is to keep")
            world.Click(world.window.noteButton)
            world.client:Tick(5)
            Equal(world.env.CaerdonItemRulesData.items[MAJOR].rule, "sell", label .. "rule: taken back, it is to sell again")
            world.keep:Remove(MAJOR)
            world.client:Tick(5)

            -- Off the screen with the whole interface, and back: nobody closed it.
            world.window.frame:GetScript("OnHide")(world.window.frame)
            Equal(world.sell:GetDebugState().dismissed, false, label .. "hidden: off the screen with everything else, it was not closed")
            Equal(world.sell:GetDebugState().watched, true, label .. "hidden: and its list is still kept up")

            -- Closed by the player: it stays away for this visit, and is back at the next.
            world.CloseWindow()
            Equal(world.Shown(), false, label .. "closed: the player's own close")
            world.BagsChanged()
            world.core:RefreshItems("test")
            world.client:Tick(5)
            Equal(world.Shown(), false, label .. "closed: it does not come back while the vendor's window is open")
            local builds = world.sell:GetDebugState().builds
            world.BagsChanged()
            Equal(world.sell:GetDebugState().builds, builds, label .. "closed: and the list is not made for nobody")
            Check(world.Export(0, 2):find("Opens By Itself At A Vendor: true (closed by the player during this visit)", 1, true) ~= nil,
                label .. "closed: the export says so (" .. world.Export(0, 2) .. ")")
            world.env.SlashCmdList["CAERDON"](" Sell ")
            world.client:Tick(3)
            Equal(world.Shown(), true, label .. "closed: /caerdon sell brings it back")
            Equal(world.Rows():match("^[^:]+"), "Superior Healing Potion [5]", label .. "closed: with its rows")
            world.CloseWindow()
            world.CloseVendor()
            world.OpenVendor()
            Equal(world.Shown(), true, label .. "closed: at the next vendor it opens again")
            world.CloseVendor()
            Equal(world.Shown(), false, label .. "window: it goes with the vendor's window")

            -- Away from a vendor the command says so, and opens nothing.
            world.client.printed = {}
            world.env.SlashCmdList["CAERDON"]("sell")
            Equal(world.Shown(), false, label .. "command: away from a vendor the window stays away")
            Check(tostring(world.client.printed[1]):find("Open a vendor's window first", 1, true) ~= nil,
                label .. "command: and the chat says why (" .. tostring(world.client.printed[1]) .. ")")

            -- Switched off, it does not open by itself; the command still shows it.
            world.config.Merchant.ShowSellList = false
            world.OpenVendor()
            Equal(world.Shown(), false, label .. "off: with the switch off it does not open")
            Equal(world.List(), "", label .. "off: and no list is made")
            world.env.SlashCmdList["CAERDON"]("sell")
            world.client:Tick(3)
            Equal(world.Shown(), true, label .. "off: the command opens it all the same")
            Equal(world.List(), WHOLE, label .. "off: with the list")
            world.BagsChanged()
            Equal(world.List(), WHOLE, label .. "off: which is kept up while it is on screen")
            world.CloseVendor()
            world.config.Merchant.ShowSellList = true
            -- Where the icon is shown is no part of it: with the icon off in the bags the list
            -- comes all the same.
            world.config.Icon.ShowSellable.BankAndBags = false
            world.OpenVendor()
            Equal(world.Shown(), true, label .. "icon: with the sell icon off in the bags the list opens all the same")
            Equal(world.List(), WHOLE, label .. "icon: with what the icon would be on")
            world.CloseVendor()
            world.config.Icon.ShowSellable.BankAndBags = true

            -- Nothing to sell: no window.
            world.slots[0] = { { MAJOR, 5 }, { HEAVY_WOOL, 20 }, { SILK, 20 }, { PIKE, 1 } }
            world.core:RefreshItems("test")
            world.OpenVendor()
            Equal(world.Shown(), false, label .. "empty: with nothing to sell it does not open")
            -- Something to sell turns up while the vendor's window is open.
            world.slots[0][5] = { FISH, 1 }
            world.BagsChanged()
            Equal(world.Shown(), true, label .. "empty: it opens when a pile to sell turns up")
            world.slots[0][5] = nil
            world.BagsChanged()
            Equal(world.Shown(), true, label .. "empty: and stays once the list is empty again")
            Equal(world.window.empty:IsShown(), true, label .. "empty: saying so")
            Equal(world.window.empty:GetText(), "Nothing to sell.", label .. "empty: in these words")
            Equal(world.window.sell:IsEnabled(), false, label .. "empty: with a button that cannot be clicked")
            Equal(world.window.worth:GetText(), "", label .. "empty: and no sum")
            world.CloseVendor()
            Equal(#world.used, 0, label .. "window: nothing was sold by any of this")
            Equal(world.usedAway, 0, label .. "window: and nothing used")
            world.NoErrors(label .. "window: ")
        end

        ------------------------------------------------------------------------------------
        -- Beside the game's vendor window, and where the player put it
        ------------------------------------------------------------------------------------
        do
            local world = World(flavor, Bags(), { merchantFrame = true })
            world.OpenVendor()
            local points = world.window.frame.points
            Equal(points[1][1], "TOPLEFT", label .. "place: beside the game's vendor window where that is on screen")
            Equal(points[1][2], world.merchantFrame, label .. "place: by that window")
            Equal(points[1][3], "TOPRIGHT", label .. "place: at its right")
            world.window.frame:GetScript("OnDragStop")(world.window.frame)
            world.CloseVendor()
            world.window.frame.points = { "the player's" }
            world.OpenVendor()
            Equal(world.window.frame.points[1], "the player's", label .. "place: once the player has moved it, it is left there")
            world.CloseVendor()
            -- Where a drag left it is kept with the settings: there again after a reload.
            world.window.frame:ClearAllPoints()
            world.window.frame:SetPoint("TOPLEFT", nil, "BOTTOMLEFT", 300, 500)
            world.window.frame:GetScript("OnDragStop")(world.window.frame)
            local kept = world.config.Merchant.WindowPlace
            Equal(kept and table.concat(kept, " "), "TOPLEFT BOTTOMLEFT 300 500", label .. "place: where a drag left it is kept with the settings")
            world = World(flavor, Bags(), { merchantFrame = true, config = function(config)
                config.Merchant.WindowPlace = { "TOPLEFT", "BOTTOMLEFT", 300, 500 }
            end })
            world.OpenVendor()
            points = world.window.frame.points
            Equal(#points, 1, label .. "place: after a reload the window has one place")
            Check(points[1][1] == "TOPLEFT" and points[1][2] == world.env.UIParent and points[1][3] == "BOTTOMLEFT" and
                points[1][4] == 300 and points[1][5] == 500, label .. "place: the one the player gave it, and not beside the vendor")
            world.CloseVendor()
            world = World(flavor, Bags(), { merchantFrame = true, config = function(config)
                config.Merchant.WindowPlace = { "TOPLEFT", 300 }
            end })
            world.OpenVendor()
            Equal(world.window.frame.points[1][2], world.merchantFrame, label .. "place: a kept place that is none is not gone by")
            world.CloseVendor()
            world.NoErrors(label .. "place: ")
        end

        ------------------------------------------------------------------------------------
        -- A batch sold
        ------------------------------------------------------------------------------------
        do
            local world = World(flavor, Bags())
            Equal((world.sell:SellBatch()), false, label .. "sale: no batch away from a vendor")
            Equal(select(2, world.sell:SellBatch()), "noVendor", label .. "sale: for that reason")
            world.OpenVendor()
            world.Click(world.window.sell)
            Equal(world.sell:IsSelling(), true, label .. "sale: a click begins the batch")
            Equal(world.window.sell:GetText(), "Stop", label .. "sale: the button is the way to stop it")
            Equal(world.window.rows[1].action:IsEnabled(), false, label .. "sale: nothing is kept from under it")
            Equal(select(2, world.sell:SellBatch()), "selling", label .. "sale: and no second batch beside it")
            world.Click(world.window.rows[1].action)
            Equal(world.keep:IsListed(SUPERIOR), false, label .. "sale: a click that reaches a row's button all the same keeps nothing")
            world.client:Tick(1)
            Equal(#world.used, 1, label .. "sale: the first pile is sold")
            Equal(world.Status(), "Selling 1 of 5", label .. "sale: the line counts")
            world.client:Tick(1)
            Equal(#world.used, 1, label .. "sale: the second waits for the first to leave its slot")
            Equal(world.UntilSold(), true, label .. "sale: the batch comes to its end")
            Equal(table.concat(world.used, " | "), "Superior Healing Potion x5 | Superior Healing Potion x3 | " ..
                "Wool Bandage x20 | Test Trophy Fish x1 | Test Toy x1", label .. "sale: every pile of the list, in its order, once")
            Equal(world.money, 2625, label .. "sale: for what the list said")
            Equal(world.slots[0][1][1], MAJOR, label .. "sale: the best potion is where it was")
            Equal(world.slots[0][6][1], SILK, label .. "sale: so is the silk")
            Equal(world.slots[0][8][1], PIKE, label .. "sale: and the fish for the auction house")
            Equal(world.slots[0][10][1], GIFT, label .. "sale: and the toy no vendor buys")
            world.client:Tick(3)
            Equal(world.Status(), "Sold 5 for 2625c", label .. "sale: the line says what it came to")
            Equal(world.List(), "", label .. "sale: the list is empty")
            Equal(world.Shown(), true, label .. "sale: and the window still there to say so")
            Equal(world.window.sell:GetText(), "Sell 0", label .. "sale: the button has nothing left")
            Equal(world.window.sell:IsEnabled(), false, label .. "sale: and cannot be clicked")
            local last = world.sell:GetState().last
            Equal(last.reason, "done", label .. "sale: the batch ended by itself")
            Equal(last.skipped, 0, label .. "sale: with nothing left out")
            local section = world.Export(0, 1)
            Check(section:find("Sold This Session: 5 piles in 1 batches, for 2625c", 1, true) ~= nil and
                section:find("The Last Batch Of This Visit: done: 5 of 5 sold for 2625c, 0 left out as they had changed", 1, true) ~= nil,
                label .. "sale: the export has it (" .. section .. ")")
            world.CloseVendor()
            world.OpenVendor()
            Equal(world.sell:GetState().last, nil, label .. "sale: the next visit begins with no result")
            Equal(world.usedAway, 0, label .. "sale: nothing was used away from the vendor")
            world.NoErrors(label .. "sale: ")
        end

        ------------------------------------------------------------------------------------
        -- More than the buyback holds
        ------------------------------------------------------------------------------------
        do
            local slots = { [0] = { { MAJOR, 5 }, { SUPERIOR, 5 } } }
            for _ = 1, 13 do
                slots[0][#slots[0] + 1] = { FISH, 1 }
            end
            local world = World(flavor, slots)
            world.OpenVendor()
            local state = world.sell:GetState()
            Equal(#state.rows, 14, label .. "batch: fourteen piles to sell")
            Equal(state.batch, 12, label .. "batch: twelve of them a batch, as many as the buyback holds")
            Equal(state.worth, 1250 + 11 * 40, label .. "batch: the button's sum is the batch's")
            Equal(state.total, 1250 + 13 * 40, label .. "batch: not the whole list's")
            Equal(world.window.sell:GetText(), "Sell 12", label .. "batch: the button says twelve")
            Equal(world.window.rows[12]:GetAlpha(), 1, label .. "batch: the twelfth row is one of them")
            Check(world.window.rows[13]:GetAlpha() < 1 and world.window.rows[14]:GetAlpha() < 1,
                label .. "batch: the two after it are dimmed")
            Check(world.Hover(world.window.sell):find("The dimmed rows wait for the next batch.", 1, true) ~= nil,
                label .. "batch: and the button's hover text says what that means")
            Equal(world.sell:GetState().lastChance, 0, label .. "batch: with nothing sold no pile is at its last chance")
            world.Click(world.window.sell)
            world.client:Tick(2)
            Equal(world.window.rows[1]:GetAlpha(), 1, label .. "batch: while it sells, its rows are not dimmed")
            Equal(world.UntilSold(), true, label .. "batch: it ends")
            Equal(#world.used, 12, label .. "batch: after twelve sales")
            world.client:Tick(3)
            -- Twelve sold and two to go: the two rows to sell, then the twelve that were sold,
            -- of which the next click pushes the first two out of the buyback.
            Equal(world.sell:GetState().lastChance, 2, label .. "batch: the next click would push two sold piles out of the buyback")
            Equal(world.Rows(), "Test Trophy Fish: Does nothing when worn, 40c | " ..
                "Test Trophy Fish: Does nothing when worn, 40c | " ..
                "Superior Healing Potion [5]: Last chance: Outgrown potion, 1250c | " ..
                "Test Trophy Fish: Last chance: Does nothing when worn, 40c" ..
                (" | Test Trophy Fish: Sold: Does nothing when worn, 40c"):rep(10),
                label .. "batch: the rows to sell first, then what was sold, the two at their last chance marked")
            Check(world.Hover(world.window.sell):find("This batch pushes 2 of the piles sold before out of the buyback", 1, true) ~= nil,
                label .. "batch: the button says what its click costs (" .. world.Hover(world.window.sell) .. ")")
            Check(world.Hover(world.SoldRow(SUPERIOR).action):find("the next sale pushes this pile out of it", 1, true) ~= nil,
                label .. "batch: and so does the marked row's button")
            Check(world.Hover(world.window.rows[5].action):find("pushes this pile out", 1, true) == nil,
                label .. "batch: a row that stays says no such thing")
            Equal(world.List(), "*Test Trophy Fish x1 40c | *Test Trophy Fish x1 40c", label .. "batch: the list is the two that waited")
            Equal(world.window.sell:GetText(), "Sell 2", label .. "batch: which the next click sells")
            Equal(world.Status(), "Sold 12 for 1690c", label .. "batch: the line says what the first came to")
            world.Click(world.window.sell)
            Equal(world.UntilSold(), true, label .. "batch: the second ends")
            Equal(#world.used, 14, label .. "batch: with everything sold")
            world.NoErrors(label .. "batch: ")

            -- A client whose buyback holds three.
            world = World(flavor, Bags(), { buyback = 3 })
            world.OpenVendor()
            Equal(world.List(), "*Superior Healing Potion x5 1250c | *Superior Healing Potion x3 750c | *Wool Bandage x20 560c | " ..
                "Test Trophy Fish x1 40c | Test Toy x1 25c", label .. "batch: the batch is as large as the client's buyback")
        end

        ------------------------------------------------------------------------------------
        -- A pile is judged again right before its own sale
        ------------------------------------------------------------------------------------
        do
            local world = World(flavor, Bags())
            world.OpenVendor()
            world.Click(world.window.sell)
            world.client:Tick(1)
            Equal(#world.used, 1, label .. "again: the first pile is on its way")
            -- Meanwhile the player keeps the bandage (the key), and uses up part of the toy's pile.
            world.keep:KeepAll(WOOL)
            world.slots[0][9] = { TOY, 1, changed = true }
            world.slots[0][7] = { FISH, 1 }
            world.slots[0][7][2] = 2
            Equal(world.UntilSold(), true, label .. "again: the batch ends")
            Equal(table.concat(world.used, " | "), "Superior Healing Potion x5 | Superior Healing Potion x3 | Test Toy x1",
                label .. "again: a pile kept meanwhile and one that is no longer the pile listed are not sold")
            local last = world.sell:GetState().last
            Equal(last.sold, 3, label .. "again: three sold")
            Equal(last.skipped, 2, label .. "again: two left out")
            world.client:Tick(3)
            Equal(world.List(), "*Test Trophy Fish x2 80c", label .. "again: the pile that changed is on the next list as it is now")
            world.NoErrors(label .. "again: ")
        end

        ------------------------------------------------------------------------------------
        -- What ends a batch
        ------------------------------------------------------------------------------------
        do
            -- The game asks about a piece.
            local world = World(flavor, Bags())
            world.slots[0][3].sale = "confirm"
            world.OpenVendor()
            world.Click(world.window.sell)
            Equal(world.UntilSold(), true, label .. "asks: the batch ends")
            Equal(table.concat(world.used, " | "), "Superior Healing Potion x5 | Superior Healing Potion x3",
                label .. "asks: nothing is sold after a piece the game asks about")
            Equal(world.sell:GetState().last.reason, "confirm", label .. "asks: the result says why")
            world.client:Tick(3)
            Equal(world.Status(), "The game asks about Superior Healing Potion first. Sold 1 for 1250c",
                label .. "asks: and so does the line")
            world.NoErrors(label .. "asks: ")

            -- The client refuses the call.
            world = World(flavor, Bags())
            world.slots[0][2].sale = "refuse"
            world.OpenVendor()
            world.Click(world.window.sell)
            Equal(world.UntilSold(), true, label .. "refused: the batch ends")
            Equal(#world.used, 1, label .. "refused: at the first call the client refuses")
            Equal(world.sell:GetState().last.reason, "refused", label .. "refused: the result says why")
            world.client:Tick(3)
            Equal(world.Status(), "The game refused the sale.", label .. "refused: and so does the line")
            -- A call of another addon's that was refused meanwhile is none of this one's.
            world = World(flavor, Bags())
            world.slots[0][2].sale = "another addon's"
            world.OpenVendor()
            world.Click(world.window.sell)
            world.client:Tick(10)
            Equal(world.sell:IsSelling(), true, label .. "refused: another addon's refused call does not end the batch")

            -- Nothing happens: the pile stays.
            Equal(world.UntilSold(), true, label .. "stays: the batch ends")
            Equal(#world.used, 5, label .. "stays: the piles after one that does not leave its slot are sold meanwhile")
            Equal(world.sell:GetState().last.reason, "timeout", label .. "stays: and the batch ends with the wait for that one")
            world.client:Tick(3)
            Equal(world.Status(), "Superior Healing Potion did not sell. Sold 4 for 1375c", label .. "stays: the window names it, and what was sold")
            Equal(world.Notice(), "Superior Healing Potion did not sell.", label .. "stays: what went wrong in the strip at the list's foot")
            Equal(world.Foot(), "Sold 4 for 1375c", label .. "stays: what was sold in the foot's line")
            Equal(world.window.noteButton:IsShown(), false, label .. "stays: the strip has no button for it")
            Equal(world.List(), "*Superior Healing Potion x5 1250c", label .. "stays: and the pile is still on the list")
            -- The strip's own close button: read.
            world.Click(world.window.noticeClose)
            Equal(world.Notice(), "", label .. "stays: closed, the strip is gone")
            Equal(world.Foot(), "Sold 4 for 1375c", label .. "stays: and the foot's line stays")
            world.NoErrors(label .. "stays: ")

            -- The pace: the sales are sent one after another without each being waited for,
            -- four under way at the most. A vendor that takes a second to answer.
            local slots = { [0] = { { MAJOR, 5 } } }
            for _ = 1, 9 do
                slots[0][#slots[0] + 1] = { FISH, 1 }
            end
            world = World(flavor, slots)
            world.answerAfter = 1
            world.OpenVendor()
            world.Click(world.window.sell)
            world.client:Tick(1)
            Equal(#world.used, 1, label .. "pace: the first sale is sent")
            world.client:Tick(2)
            Equal(#world.used, 1, label .. "pace: the second not at once")
            world.client:Tick(2)
            Equal(#world.used, 2, label .. "pace: but before the first is answered")
            world.client:Tick(13)
            Equal(#world.used, 4, label .. "pace: four are under way at the most")
            Equal(world.Sold(), "", label .. "pace: and none of them counts as sold before it left its slot")
            Equal(world.Foot(), "Selling 1 of 9", label .. "pace: the foot's line counts what was answered")
            -- Stopped with four under way: no further sale is sent, and those four are waited
            -- for and counted.
            world.Click(world.window.sell)
            world.client:Tick(4)
            Equal(world.sell:IsSelling(), true, label .. "pace: stopped, the batch waits for what is under way")
            Equal(world.UntilSold(), true, label .. "pace: and ends")
            world.client:Tick(3)
            Equal(#world.used, 4, label .. "pace: with no sale sent after the stop")
            Equal(world.sell:GetState().last.reason, "stopped", label .. "pace: as a batch that was stopped")
            Equal(world.sell:GetState().last.sold, 4, label .. "pace: with the four counted")
            Equal(#world.sell:GetState().sold, 4, label .. "pace: and each of them a row that can be bought back")
            Equal(world.Status(), "Stopped. Sold 4 for 160c", label .. "pace: the foot's line says so")
            Equal(world.Notice(), "", label .. "pace: a stop is nothing for the strip")
            -- The game asks about the third pile while two are under way: those two count.
            world.slots[0][8].sale = "confirm"
            world.Click(world.window.sell)
            world.client:Tick(9)
            Equal(#world.used, 7, label .. "pace: the piece the game asks about is the third sent")
            -- A stop after it changes nothing about why the batch ends.
            world.sell:Stop()
            Equal(world.UntilSold(2), true, label .. "pace: the batch ends with the two before it, not with a wait for the piece")
            world.client:Tick(3)
            Equal(#world.used, 7, label .. "pace: with nothing sent after that piece")
            Equal(world.sell:GetState().last.reason, "confirm", label .. "pace: because of it")
            Equal(world.sell:GetState().last.sold, 2, label .. "pace: and the two sent before it are counted")
            Equal(world.Notice(), "The game asks about Test Trophy Fish first.", label .. "pace: the strip says what the game asks")
            Equal(world.Foot(), "Sold 2 for 80c", label .. "pace: the foot's line what was sold")
            world.NoErrors(label .. "pace: ")

            -- The vendor's window closes under the batch.
            world = World(flavor, Bags())
            world.OpenVendor()
            world.Click(world.window.sell)
            world.client:Tick(1)
            world.CloseVendor()
            world.client:Tick(40)
            Equal(world.sell:IsSelling(), false, label .. "closes: the batch ends with the vendor's window")
            Equal(#world.used, 1, label .. "closes: one pile was sold")
            Equal(world.usedAway, 0, label .. "closes: and nothing is used once the window is gone")
            Equal(world.Shown(), false, label .. "closes: the list's window goes too")
            world.NoErrors(label .. "closes: ")

            -- The vendor's window is gone and no event said so: the game is asked before
            -- every sale, and says the toon is at no vendor. A sale there would use the pile.
            world = World(flavor, Bags())
            world.OpenVendor()
            world.vendor = false
            Equal(world.sell:GetState().open, true, label .. "silent: a vendor that closed with no event is taken to be open")
            local began, why = world.sell:SellBatch()
            Check(began == false and why == "noVendor", label .. "silent: a batch asks the game first, and does not begin")
            Equal(world.sell:GetState().open, false, label .. "silent: the vendor's window is closed from there on")
            Equal(world.Shown(), false, label .. "silent: and the list's window gone")
            Equal(world.usedAway, 0, label .. "silent: nothing was used")
            world.OpenVendor()
            Equal(world.Shown(), true, label .. "silent: the next vendor is one")
            world.Click(world.window.sell)
            world.client:Tick(1)
            Equal(#world.used, 1, label .. "silent: a batch begins")
            world.vendor = false
            world.client:Tick(40)
            Equal(world.sell:IsSelling(), false, label .. "silent: the batch ends when the game says the toon is at no vendor")
            Equal(world.sell:GetState().last.reason, "closed", label .. "silent: as closed")
            Equal(#world.used, 1, label .. "silent: with no pile sent after it")
            Equal(world.usedAway, 0, label .. "silent: and nothing used")
            -- A buyback is not asked for there either.
            world.OpenVendor()
            world.vendor = false
            local asked, whyNot = world.sell:BuyBack(world.sell:GetState().sold[1] or {})
            Check(asked == false and whyNot == "noVendor", label .. "silent: nor is a pile bought back")
            world.NoErrors(label .. "silent: ")
            -- Where the game cannot be asked, the events alone say: a batch is sold as before.
            world = World(flavor, Bags())
            world.noWord = true
            world.OpenVendor()
            world.Click(world.window.sell)
            Equal(world.UntilSold(), true, label .. "no word: with nothing to ask, the batch is sold by the events")
            Equal(world.sell:GetState().last.reason, "done", label .. "no word: to its end")
            Check(#world.used > 1 and world.usedAway == 0, label .. "no word: at the vendor")
            world.NoErrors(label .. "no word: ")

            -- The player stops it.
            world = World(flavor, Bags())
            world.OpenVendor()
            world.Click(world.window.sell)
            world.client:Tick(1)
            world.Click(world.window.sell)
            Equal(world.UntilSold(), true, label .. "stop: a click on Stop ends the batch")
            Equal(#world.used, 1, label .. "stop: after the sale that was under way")
            world.client:Tick(3)
            Equal(world.Status(), "Stopped. Sold 1 for 1250c", label .. "stop: the line says so")
            Equal(world.window.sell:GetText(), "Sell 4", label .. "stop: and the rest is there to sell")

            -- Something on the pointer.
            world.cursor = { "item", SILK }
            world.Click(world.window.sell)
            Equal(world.UntilSold(), true, label .. "pointer: the batch ends")
            Equal(#world.used, 1, label .. "pointer: with nothing sold while the pointer carries something")
            world.client:Tick(3)
            Equal(world.Status(), "Something is on your pointer.", label .. "pointer: the line says so")
            world.cursor = nil

            -- In combat.
            world.inCombat = true
            world.Click(world.window.sell)
            Equal(world.sell:IsSelling(), false, label .. "combat: no batch begins in combat")
            Equal(world.Status(), "Not in combat.", label .. "combat: the line says so")
            world.inCombat = false
            world.Click(world.window.sell)
            world.client:Tick(1)
            world.inCombat = true
            Equal(world.UntilSold(), true, label .. "combat: a batch ends where a fight begins")
            Equal(world.sell:GetState().last.reason, "combat", label .. "combat: for that reason")
            Equal(#world.used, 2, label .. "combat: after the sale that was under way")
            world.inCombat = false
            world.NoErrors(label .. "ends: ")
        end

        ------------------------------------------------------------------------------------
        -- A verdict that is not there when its pile's turn comes
        ------------------------------------------------------------------------------------
        do
            local world = World(flavor, Bags())
            world.OpenVendor()
            world.Click(world.window.sell)
            world.client:Tick(1)
            -- Every verdict is thrown away, and the fish's tooltip is not there.
            world.retrieving[FISH] = true
            world.core:RefreshItems("test")
            Equal(world.UntilSold(), true, label .. "unmade: the batch ends")
            Equal(table.concat(world.used, " | "), "Superior Healing Potion x5 | Superior Healing Potion x3 | " ..
                "Wool Bandage x20 | Test Toy x1", label .. "unmade: a pile whose verdict does not come is not sold")
            Equal(world.sell:GetState().last.skipped, 1, label .. "unmade: it is left out")
            world.NoErrors(label .. "unmade: ")
        end

        ------------------------------------------------------------------------------------
        -- What was sold stays, with a button that buys it back
        ------------------------------------------------------------------------------------
        do
            local world = World(flavor, Bags())
            world.OpenVendor()
            Equal(world.window.rows[1].item.bagID, 0, label .. "sold: a row to sell tells the debug key its bag")
            Equal(world.window.rows[1].item.slotID, 2, label .. "sold: and its slot")
            Equal(world.Sold(), "", label .. "sold: nothing is sold yet")
            -- Where the strip's text ends, as the window last said.
            rawset(world.window.noticeText, "SetPoint", function(_, point, relativeTo)
                if point == "RIGHT" then
                    world.noticeEnds = relativeTo
                end
            end)
            world.Click(world.window.sell)
            Equal(world.UntilSold(), true, label .. "sold: the batch ends")
            world.client:Tick(3)
            Equal(world.Sold(), "Superior Healing Potion x5 | Superior Healing Potion x3 | Wool Bandage x20 | " ..
                "Test Trophy Fish x1 | Test Toy x1", label .. "sold: what was sold is remembered, in its order")
            Equal(world.sell:GetState().lastChance, 0, label .. "sold: with nothing left to sell no pile is at its last chance")
            Equal(world.Rows(), "Superior Healing Potion [5]: Sold: Outgrown potion, 1250c | " ..
                "Superior Healing Potion [3]: Sold: Outgrown potion, 750c | " ..
                "Wool Bandage [20]: Sold: Outgrown bandage, 560c | " ..
                "Test Trophy Fish: Sold: Does nothing when worn, 40c | " ..
                "Test Toy: Sold: Toy you already have, 25c", label .. "sold: and stays in the window, each row saying so")
            Equal(world.window.empty:IsShown(), false, label .. "sold: so the list is not empty")
            local row = world.SoldRow(FISH)
            Equal(row.action:GetText(), "Buy back", label .. "sold: where Keep was is Buy back")
            Equal(row.action:IsEnabled(), true, label .. "sold: which can be clicked")
            Check(world.Hover(row.action):find("Buy back | Buys the pile back from this vendor", 1, true) ~= nil,
                label .. "sold: and says what it does (" .. world.Hover(row.action) .. ")")
            Equal(row.item.bagID, nil, label .. "sold: a sold row names no bag")
            Equal(row.item.caerdonDebugItemLink, world.game.Link(FISH), label .. "sold: but its link, for the debug key")
            row.item:GetScript("OnEnter")(row.item)
            Equal(world.tooltipLink, world.game.Link(FISH), label .. "sold: under the pointer it shows the item's tooltip")
            row.item:GetScript("OnLeave")(row.item)

            -- Bought back from its row: the pile is in the bags again, and the player is asked.
            world.Click(row.action)
            Equal(world.backAsked, 1, label .. "back: the game is asked for the row")
            Equal(world.SoldRow(FISH).action:IsEnabled(), false, label .. "back: once, while it is waited for")
            world.client:Tick(6)
            Equal(world.slots[0][2] and world.slots[0][2][1], FISH, label .. "back: the fish is in the bags again")
            Equal(world.SoldRow(FISH), nil, label .. "back: its sold row is gone")
            Equal(world.List(), "*Test Trophy Fish x1 40c", label .. "back: and it is a pile to sell again")
            Equal(world.sell:WasBoughtBack(FISH), true, label .. "back: the module knows it was bought back")
            Equal(world.Status(), "Test Trophy Fish is back. Keep it from now on?", label .. "back: the line asks whether to keep it")
            Equal(world.window.notice:IsShown(), true, label .. "back: in the strip at the list's foot")
            Equal(world.Foot(), "Sold 5 for 2625c", label .. "back: the foot's line keeps what the batch came to")
            do
                -- The rows end where the strip begins, and the question ends where its button begins.
                local bottom
                for _, point in ipairs(world.window.scroll.points or {}) do
                    if point[1] == "BOTTOMRIGHT" then
                        bottom = point[5]
                    end
                end
                Equal(bottom, 43, label .. "back: the rows make room for the strip")
                Equal(world.noticeEnds, world.window.noteButton, label .. "back: the question ends at its button")
            end
            Equal(world.window.noteButton:IsShown(), true, label .. "back: with a button")
            Equal(world.window.noteButton:GetText(), "Keep", label .. "back: that keeps it")
            Equal(#world.dialogs, 0, label .. "back: no dialog comes while the window is there")
            world.Click(world.window.noteButton)
            world.client:Tick(5)
            Equal(world.keep:IsListed(FISH), true, label .. "back: clicked, the fish is on the player's list")
            Equal(world.List(), "", label .. "back: and no pile to sell")
            Equal(world.Status(), "Test Trophy Fish is kept", label .. "back: the line says so")
            Equal(world.window.noteButton:GetText(), "Undo", label .. "back: with the way back")
            world.Click(world.window.noteButton)
            world.client:Tick(5)
            Equal(world.keep:IsListed(FISH), false, label .. "back: taken back, it has no rule")
            Equal(world.window.notice:IsShown(), false, label .. "back: and the strip is gone")
            do
                local bottom
                for _, point in ipairs(world.window.scroll.points or {}) do
                    if point[1] == "BOTTOMRIGHT" then
                        bottom = point[5]
                    end
                end
                Equal(bottom, 3, label .. "back: the rows have their room again")
            end

            -- A second pile of an item that was asked about is not asked about again.
            world.Click(world.window.sell)
            Equal(world.UntilSold(), true, label .. "back: the fish is sold a second time")
            world.client:Tick(3)
            world.Click(world.SoldRow(FISH).action)
            world.client:Tick(6)
            Equal(world.slots[0][2] and world.slots[0][2][1], FISH, label .. "back: and bought back a second time")
            Equal(world.Status(), "Sold 1 for 40c", label .. "back: with no question the second time")
            -- Another item: asked about, and the strip's close button is the "no".
            world.Click(world.SoldRow(SUPERIOR, 5).action)
            world.client:Tick(6)
            Equal(world.Notice(), "Superior Healing Potion is back. Keep it from now on?", label .. "back: a potion bought back is asked about")
            world.Click(world.window.noticeClose)
            Equal(world.Notice(), "", label .. "back: closed, the question is gone")
            Equal(world.keep:IsListed(SUPERIOR), false, label .. "back: and the potion is not kept")
            world.Click(world.window.sell)
            Equal(world.UntilSold(), true, label .. "back: the fish and the potion are sold again")
            world.client:Tick(3)

            -- No room in the bags: the row stays, and its button comes back.
            world.bagsFull = true
            world.Click(world.SoldRow(TOY).action)
            Equal(world.SoldRow(TOY).action:IsEnabled(), false, label .. "full: the toy is asked for")
            world.client:Tick(120)
            Check(world.SoldRow(TOY) ~= nil, label .. "full: with no room in the bags its row stays")
            Equal(world.SoldRow(TOY).action:IsEnabled(), true, label .. "full: and can be clicked again after a while")
            Equal(world.sell:WasBoughtBack(TOY), false, label .. "full: it was not bought back")
            world.bagsFull = false

            -- A row that has left the buyback meanwhile.
            for index, bought in ipairs(world.buyback) do
                if bought[1] == WOOL then
                    table.remove(world.buyback, index)
                    break
                end
            end
            local asked = world.backAsked
            world.Click(world.SoldRow(WOOL).action)
            Equal(world.backAsked, asked, label .. "gone: a pile that is no longer in the buyback is not asked for")
            Equal(world.Status(), "Wool Bandage is no longer in the buyback.", label .. "gone: the line says so")
            Equal(world.window.noteButton:IsShown(), false, label .. "gone: with no button")
            Equal(world.noticeEnds, world.window.noticeClose, label .. "gone: so its text runs to the strip's close button")
            Equal(world.SoldRow(WOOL), nil, label .. "gone: and its row goes")

            -- The next visit begins with no sold rows.
            world.CloseVendor()
            world.OpenVendor()
            Equal(world.Sold(), "", label .. "sold: what was sold at another visit is not listed")
            world.NoErrors(label .. "sold: ")

            -- A buyback with room left: five piles sold, one more to sell, and nothing is pushed out.
            world = World(flavor, Bags())
            world.OpenVendor()
            world.Click(world.window.sell)
            Equal(world.UntilSold(), true, label .. "room left: the batch ends")
            world.slots[0][11] = { FISH, 1 }
            world.BagsChanged()
            Equal(world.sell:GetState().batch, 1, label .. "room left: one more pile to sell")
            Equal(world.sell:GetState().lastChance, 0, label .. "room left: a buyback with room loses no row by it")
            Check(world.Rows():find("Last chance", 1, true) == nil, label .. "room left: and no row says so")

            -- Rows that were in the buyback before this visit go first: with ten of them, five
            -- piles sold and one more to sell, none of the five is at its last chance.
            world = World(flavor, Bags())
            for _ = 1, 10 do
                world.buyback[#world.buyback + 1] = { SILK, 20 }
            end
            world.OpenVendor()
            world.Click(world.window.sell)
            Equal(world.UntilSold(), true, label .. "older rows: the batch ends")
            world.slots[0][11] = { FISH, 1 }
            world.BagsChanged()
            Equal(#world.sell:GetState().sold, 5, label .. "older rows: five piles sold beside ten older rows")
            Equal(world.sell:GetState().lastChance, 0, label .. "older rows: one more sale pushes out an older row, none of these")
            for slot = 12, 19 do
                world.slots[0][slot] = { FISH, 1 }
            end
            world.BagsChanged()
            Equal(world.sell:GetState().lastChance, 2, label .. "older rows: nine more push out the seven older rows and two of these")

            -- A vendor whose buyback rows come a moment after the bags changed: three piles
            -- alike, and none of them is taken for one that was pushed out.
            world = World(flavor, { [0] = { { MAJOR, 5 }, { FISH, 1 }, { FISH, 1 }, { FISH, 1 } } })
            world.rowLag = 0.3
            world.OpenVendor()
            world.Click(world.window.sell)
            Equal(world.UntilSold(), true, label .. "slow rows: the batch ends")
            world.client:Tick(40)
            Equal(world.Sold(), "Test Trophy Fish x1 | Test Trophy Fish x1 | Test Trophy Fish x1",
                label .. "slow rows: all three piles are remembered")
            Equal(world.sell:GetDebugState().pushedOut, 0, label .. "slow rows: none counts as pushed out")
            world.Click(world.SoldRow(FISH).action)
            world.client:Tick(6)
            Equal(world.sell:GetDebugState().back, 1, label .. "slow rows: and one can be bought back")
            world.NoErrors(label .. "slow rows: ")
        end

        ------------------------------------------------------------------------------------
        -- Automatic
        ------------------------------------------------------------------------------------
        do
            local function Automatic(config)
                config.Merchant.AutoSell = true
            end
            local world = World(flavor, Bags())
            Equal(world.sell:IsAutomatic(), false, label .. "auto: off as the addon comes")
            world = World(flavor, Bags(), { config = Automatic })
            Equal(world.sell:IsAutomatic(), true, label .. "auto: switched on")
            world.OpenVendor()
            Equal(world.sell:IsSelling(), true, label .. "auto: the batch begins with the vendor's window, with no click")
            Equal(world.Shown(), true, label .. "auto: the list is there to show it")
            Equal(world.window.auto:GetChecked(), true, label .. "auto: with its switch ticked")
            Equal(world.window.sell:GetText(), "Stop", label .. "auto: with its button to stop it")
            Equal(world.UntilSold(), true, label .. "auto: the batch ends")
            world.client:Tick(3)
            Equal(table.concat(world.used, " | "), "Superior Healing Potion x5 | Superior Healing Potion x3 | " ..
                "Wool Bandage x20 | Test Trophy Fish x1 | Test Toy x1", label .. "auto: what a click would have sold")
            Equal(world.sell:GetState().last.automatic, true, label .. "auto: the result says it was automatic")
            Equal(world.Status(), "Sold 5 for 2625c", label .. "auto: the line says what it came to")
            Equal(world.Sold():match("^[^|]+"), "Superior Healing Potion x5 ", label .. "auto: and the rows what was sold")
            Equal(world.Printed():find("Sold 5", 1, true), nil, label .. "auto: nothing is said in the chat beside the window")
            local section = world.Export(0, 1)
            Check(section:find("Sells Automatically: true, and this visit's automatic sale is behind it; 1 batches this session were", 1, true) ~= nil and
                section:find("Sold Piles Followed In The Buyback: 5 now; 0 were bought back, 0 pushed out by later sales (the hook on BuybackItem: set)", 1, true) ~= nil and
                section:find("Bought Back, So Not Sold Automatically Again: none", 1, true) ~= nil,
                label .. "auto: the export has it (" .. section .. ")")

            -- Once a visit: a pile that turns up later waits for a click.
            world.slots[0][11] = { FISH, 1 }
            world.BagsChanged()
            world.client:Tick(20)
            Equal(#world.used, 5, label .. "auto: a pile that turns up later in the visit is not sold by itself")
            Equal(world.List(), "*Test Trophy Fish x1 40c", label .. "auto: it is on the list")

            -- Bought back: not sold automatically again while the game runs.
            world.Click(world.SoldRow(TOY).action)
            world.client:Tick(6)
            Equal(world.sell:WasBoughtBack(TOY), true, label .. "auto: the toy is bought back")
            Check(world.Export(0, 1):find("Bought Back, So Not Sold Automatically Again: items " .. TOY, 1, true) ~= nil,
                label .. "auto: the export names it (" .. world.Export(0, 1) .. ")")
            world.CloseVendor()
            world.OpenVendor()
            Equal(world.UntilSold(), true, label .. "auto: the next visit's batch ends")
            world.client:Tick(3)
            Equal(#world.used, 6, label .. "auto: at the next vendor one pile is sold")
            Equal(world.used[6], "Test Trophy Fish x1", label .. "auto: the fish, not the toy that was bought back")
            Equal(world.List(), "*Test Toy x1 25c", label .. "auto: the toy is on the list")
            world.Click(world.window.sell)
            Equal(world.UntilSold(), true, label .. "auto: and a click sells it")
            Equal(world.used[7], "Test Toy x1", label .. "auto: as any pile")
            world.NoErrors(label .. "auto: ")

            -- More than the buyback holds: twelve, and the rest waits for a click.
            local slots = { [0] = { { MAJOR, 5 }, { SUPERIOR, 5 } } }
            for _ = 1, 13 do
                slots[0][#slots[0] + 1] = { FISH, 1 }
            end
            world = World(flavor, slots, { config = Automatic })
            world.OpenVendor()
            Equal(world.UntilSold(), true, label .. "auto: with fourteen piles the batch ends")
            world.client:Tick(40)
            Equal(#world.used, 12, label .. "auto: after twelve, and no second batch follows")
            Equal(world.window.sell:GetText(), "Sell 2", label .. "auto: the rest is the button's")
            world.Click(world.window.sell)
            Equal(select(2, world.sell:BuyBack(world.sell:GetState().sold[1])), "selling",
                label .. "auto: nothing is bought back beside a batch that is being sold")
            Equal(world.backAsked, 0, label .. "auto: the game is not asked")
            Equal(world.UntilSold(), true, label .. "auto: which sells it")
            world.client:Tick(40)
            Equal(#world.sell:GetState().sold, 12, label .. "pushed out: the rows are the twelve the buyback still holds")
            Equal(world.SoldRow(SUPERIOR), nil, label .. "pushed out: the first one sold is none of them")
            Equal(world.sell:GetDebugState().pushedOut, 2, label .. "pushed out: two were pushed out")
            Equal(world.sell:GetDebugState().back, 0, label .. "pushed out: and none of them counts as bought back")
            Equal(world.sell:WasBoughtBack(SUPERIOR), false, label .. "pushed out: nor is its item held back")
            Equal(world.Status(), "Sold 2 for 80c", label .. "pushed out: and nobody is asked anything")
            world.NoErrors(label .. "pushed out: ")

            -- With the list switched off: no window, a line in the chat, and a dialog for a
            -- pile bought back at the vendor's own tab.
            world = World(flavor, Bags(), { config = function(config)
                config.Merchant.AutoSell = true
                config.Merchant.ShowSellList = false
            end })
            world.OpenVendor()
            Equal(world.UntilSold(), true, label .. "quiet: the batch ends")
            world.client:Tick(3)
            Equal(#world.used, 5, label .. "quiet: with the list off the piles are sold all the same")
            Equal(world.Shown(), false, label .. "quiet: and no window comes")
            Check(world.Printed():find("Sold 5 for 2625c", 1, true) ~= nil, label .. "quiet: the chat says what was sold (" .. world.Printed() .. ")")
            local builds = world.sell:GetDebugState().builds
            world.BagsChanged()
            Equal(world.sell:GetDebugState().builds, builds, label .. "quiet: after it the list is made for nobody")
            -- The vendor's own window buys the fish back (row 4).
            Equal(world.buyback[4][1], FISH, label .. "quiet: the fish is the buyback's fourth row")
            world.env.BuybackItem(4)
            world.client:Tick(6)
            Equal(#world.dialogs, 1, label .. "quiet: bought back at the vendor's tab, the player is asked by a dialog")
            Equal(world.dialogs[1].data, FISH, label .. "quiet: about the fish")
            Equal(world.dialogs[1].text, world.game.Link(FISH), label .. "quiet: by its link")
            Equal(world.sell:WasBoughtBack(FISH), true, label .. "quiet: and the fish is not sold automatically again")
            local dialog = world.env.StaticPopupDialogs[world.dialogs[1].which]
            Check(dialog.text:find("Keep it from now on?", 1, true) ~= nil, label .. "quiet: the dialog asks whether to keep it")
            dialog.OnAccept(nil, world.dialogs[1].data)
            Equal(world.keep:IsListed(FISH), true, label .. "quiet: accepted, the fish is on the player's list")
            -- A row the list did not sell is nobody's business.
            world.buyback[#world.buyback + 1] = { SILK, 20 }
            world.env.BuybackItem(#world.buyback)
            world.client:Tick(6)
            Equal(#world.dialogs, 1, label .. "quiet: a pile the player sold by hand and bought back is not asked about")
            Equal(world.sell:WasBoughtBack(SILK), false, label .. "quiet: nor held back")
            -- The toy: asked about once, not twice.
            world.env.BuybackItem(#world.buyback)
            world.client:Tick(6)
            Equal(#world.dialogs, 2, label .. "quiet: the toy bought back is asked about")
            Equal(world.dialogs[2].data, TOY, label .. "quiet: by its own dialog")
            world.env.SlashCmdList["CAERDON"]("sell")
            world.client:Tick(3)
            world.Click(world.window.sell)
            Equal(world.UntilSold(), true, label .. "quiet: sold again from the list")
            world.client:Tick(3)
            world.CloseWindow()
            world.env.BuybackItem(#world.buyback)
            world.client:Tick(6)
            Equal(world.sell:GetDebugState().back, 3, label .. "quiet: and bought back again")
            Equal(#world.dialogs, 2, label .. "quiet: it is not asked about a second time")
            world.NoErrors(label .. "quiet: ")

            -- A verdict that is not there yet: waited for, and then sold.
            world = World(flavor, Bags(), { config = Automatic })
            world.retrieving[FISH] = true
            world.core:RefreshItems("test")
            world.OpenVendor()
            world.client:Tick(10)
            Equal(world.sell:IsSelling(), false, label .. "auto, waiting: nothing is sold while a verdict is waited for")
            world.retrieving[FISH] = nil
            world.client:Tick(15)
            Equal(world.sell:IsSelling() or #world.used > 0, true, label .. "auto, waiting: with every verdict there the batch begins")
            Equal(world.UntilSold(), true, label .. "auto, waiting: and ends")
            Equal(#world.used, 5, label .. "auto, waiting: with every pile sold")
            -- One that does not come in time: left to the button.
            world = World(flavor, Bags(), { config = Automatic })
            world.retrieving[FISH] = true
            world.core:RefreshItems("test")
            world.OpenVendor()
            world.client:Tick(120)
            world.retrieving[FISH] = nil
            world.client:Tick(30)
            Equal(#world.used, 0, label .. "auto, late: a list that is whole only seconds after the window opened is not sold by itself")
            Equal(world.window.sell:GetText(), "Sell 5", label .. "auto, late: it is the button's")

            -- Bought while the first list waits for a verdict: listed, and left to a click. So
            -- is a pile of the window's first moments that grew since.
            world = World(flavor, Bags(), { config = Automatic })
            world.retrieving[FISH] = true
            world.core:RefreshItems("test")
            world.OpenVendor()
            world.client:Tick(5)
            world.slots[0][11] = { TOY, 1 }
            world.slots[0][3] = { SUPERIOR, 4 }
            world.retrieving[FISH] = nil
            world.BagsChanged()
            world.client:Tick(15)
            Equal(world.UntilSold(), true, label .. "auto, bought: the batch ends")
            world.client:Tick(3)
            Equal(table.concat(world.used, " | "), "Superior Healing Potion x5 | Wool Bandage x20 | Test Trophy Fish x1 | Test Toy x1",
                label .. "auto, bought: only the piles that lay in the bags as the window opened are sold by themselves")
            Equal(world.slots[0][9], nil, label .. "auto, bought: the toy of before is sold")
            Equal(world.List(), "*Superior Healing Potion x4 1000c | *Test Toy x1 25c",
                label .. "auto, bought: the bought toy and the pile that grew are on the list")
            Check(world.Export(0, 11):find("Piles On The List Since The Window Opened: 2 (", 1, true) ~= nil,
                label .. "auto, bought: the export counts them (" .. world.Export(0, 11) .. ")")
            world.Click(world.window.sell)
            Equal(world.UntilSold(), true, label .. "auto, bought: a click's batch ends")
            Equal(#world.used, 6, label .. "auto, bought: and sells them")
            world.CloseVendor()
            world.NoErrors(label .. "auto, bought: ")

            -- In combat as the window opens: not then, and not later in the visit.
            world = World(flavor, Bags(), { config = Automatic })
            world.inCombat = true
            world.OpenVendor()
            world.client:Tick(10)
            world.inCombat = false
            world.BagsChanged()
            world.client:Tick(20)
            Equal(#world.used, 0, label .. "auto, combat: a vendor's window opened in combat sells nothing by itself")

            -- Where the icon is shown is no part of this either.
            world = World(flavor, Bags(), { config = function(config)
                config.Merchant.AutoSell = true
                config.Icon.ShowSellable.BankAndBags = false
            end })
            Equal(world.sell:IsAutomatic(), true, label .. "auto, icon: with the sell icon off in the bags it is still on")
            world.OpenVendor()
            Equal(world.UntilSold(), true, label .. "auto, icon: the batch ends")
            Equal(#world.used, 5, label .. "auto, icon: with the piles sold")
            world.NoErrors(label .. "auto, more: ")
        end

        ------------------------------------------------------------------------------------
        -- The window's own switch and its button to the settings
        ------------------------------------------------------------------------------------
        do
            local world = World(flavor, Bags(), { page = true })
            world.OpenVendor()
            Equal(world.window.auto:GetChecked(), false, label .. "switch: unticked as the addon comes")
            Check(world.Hover(world.window.auto):find("Sell automatically | From your next visit to a vendor on", 1, true) ~= nil,
                label .. "switch: its hover text (" .. world.Hover(world.window.auto) .. ")")
            world.Tick(world.window.auto, true)
            Equal(world.config.Merchant.AutoSell, true, label .. "switch: ticked, the setting is on")
            world.client:Tick(20)
            world.BagsChanged()
            world.client:Tick(10)
            Equal(#world.used, 0, label .. "switch: the list on screen is not sold by the tick")
            Equal(world.window.auto:GetChecked(), true, label .. "switch: it stays ticked")
            world.CloseVendor()
            world.OpenVendor()
            Equal(world.sell:IsSelling(), true, label .. "switch: at the next vendor the batch begins by itself")
            Equal(world.UntilSold(), true, label .. "switch: and ends")
            world.Tick(world.window.auto, false)
            Equal(world.config.Merchant.AutoSell, false, label .. "switch: unticked, the setting is off")

            -- To the settings: the Icons page, which has the sell icon's rules.
            local icons = world.namespace.IconsPage
            Check(icons ~= nil and icons.category ~= nil, label .. "settings: the Icons page is kept for the button")
            Check(icons.anchors and icons.anchors.sellable ~= nil, label .. "settings: the page has a place for the sell icon's block")
            Equal(icons:ScrollTo("no such place"), false, label .. "settings: a place the page has not is not scrolled to")
            Equal(icons:ScrollTo("sellable"), false, label .. "settings: nor one of a page that has no place on screen yet")
            -- On screen: the block's distance from the page's top, as far as the page scrolls.
            local scrolled
            rawset(icons.scrollChild, "GetTop", function() return 900 end)
            rawset(icons.anchors.sellable, "GetTop", function() return 500 end)
            rawset(icons.scrollFrame, "SetVerticalScroll", function(_, offset) scrolled = offset end)
            rawset(icons.scrollFrame, "GetVerticalScrollRange", function() return 1000 end)
            Equal(icons:ScrollTo("sellable"), true, label .. "settings: a page on screen is scrolled")
            Equal(scrolled, 400, label .. "settings: by the block's distance from the page's top")
            rawset(icons.scrollFrame, "GetVerticalScrollRange", function() return 250 end)
            icons:ScrollTo("sellable")
            Equal(scrolled, 250, label .. "settings: and no further than the page scrolls")
            rawset(icons, "ScrollTo", function(_, name)
                world.scrolledTo = (world.scrolledTo or "") .. name .. ";"
                return true
            end)
            world.openedCategory = nil
            world.Click(world.window.settings)
            Equal(world.openedCategory, icons and icons.category:GetID(), label .. "settings: the button opens the Icons page")
            world.client:Tick(10)
            Equal(world.scrolledTo, "sellable;", label .. "settings: scrolled to the sell icon's block, once")
            -- A page that has no place on screen yet is asked a second time.
            world.scrolledTo = nil
            local calls = 0
            rawset(icons, "ScrollTo", function()
                calls = calls + 1
                return calls > 1
            end)
            world.Click(world.window.settings)
            world.client:Tick(10)
            Equal(calls, 2, label .. "settings: a page with no place on screen yet is asked again")
            rawset(icons, "ScrollTo", function() return true end)
            world.openedCategory = nil
            world.inCombat = true
            world.client.printed = {}
            world.Click(world.window.settings)
            Equal(world.openedCategory, nil, label .. "settings: not in combat")
            Check(world.Printed():find("can't be opened in combat", 1, true) ~= nil, label .. "settings: which the chat says")
            world.inCombat = false
            world.NoErrors(label .. "switch: ")
        end

        ------------------------------------------------------------------------------------
        -- A bound piece with a look to learn, where a sale teaches the look
        ------------------------------------------------------------------------------------
        do
            local world = World(flavor, { [0] = {
                { SHIRT, 1, bound = true }, { SHIRT, 1 }, { WORN_SHIRT, 1, bound = true },
                { HELM, 1, bound = true }, { VEST, 1, bound = true }, { FAMILY_SHIRT, 1, bound = true } } })
            world.OpenVendor()
            -- The shirt bound to the toon: it keeps its star, and the list takes it.
            local info = world.Info(0, 1)
            Equal(info.status, "own", label .. "look: a bound shirt with a look to learn keeps its star")
            Equal(info.listed, true, label .. "look: and is one the list sells")
            Equal(info.rule, "lookBySale", label .. "look: for the look the sale teaches")
            Equal(select(2, world.Verdict(0, 1)).spareRule, nil, label .. "look: no rule made it one to sell")
            -- The same shirt not bound can still be worn, mailed or auctioned.
            info = world.Info(0, 2)
            Equal(info.status, "own", label .. "look: the same shirt not bound has the star")
            Equal(info.listed, false, label .. "look: and is none for the list")
            Equal(info.why, "status", label .. "look: by its status")
            -- One whose look is known is gear to sell, as before.
            info = world.Info(0, 3)
            Equal(info.status, "sellable", label .. "look: a bound shirt whose look is known has the coin")
            Equal(info.rule, "gear", label .. "look: by the rule for gear")
            -- An upgrade with a look to learn is kept.
            info = world.Info(0, 5)
            Equal(info.status, "own", label .. "look: a bound vest with a look to learn has the star")
            Check(select(2, world.Verdict(0, 5)).upgradeStatus ~= nil, label .. "look: it is an upgrade")
            Equal(info.listed, false, label .. "look: and an upgrade is none for the list")
            Equal(select(2, world.Verdict(0, 5)).lookBySale, nil, label .. "look: its verdict has no such mark")

            -- One bound to the account can still go to another toon.
            info = world.Info(0, 6)
            Equal(info.status, "own", label .. "look: a shirt bound to the account has the star")
            Equal(info.listed, false, label .. "look: and is none for the list")
            Equal(world.List(), "*Test Plate Helm x1 300c | *Test Known Shirt x1 70c | *Test Shirt x1 60c",
                label .. "look: the list has the bound shirt among the gear")
            Check(world.Rows():find("Test Shirt: Selling teaches its look, 60c", 1, true) ~= nil,
                label .. "look: its row says why (" .. world.Rows() .. ")")
            local section = world.Export(0, 1)
            Check(section:find("This Copy: one the list sells", 1, true) ~= nil and
                section:find("One To Sell By The Rule: lookBySale (Selling teaches its look)", 1, true) ~= nil,
                label .. "look: the export has it (" .. section .. ")")

            -- Kept by the player's own rule: the star stays, and the list leaves it.
            world.keep:KeepAll(SHIRT)
            world.client:Tick(5)
            info = world.Info(0, 1)
            Equal(info.status, "own", label .. "look: kept by the player's rule, the shirt has its star")
            Equal(info.listed, false, label .. "look: and is none for the list")
            Equal(select(2, world.Verdict(0, 1)).keptFrom, "lookBySale", label .. "look: the verdict says what the rule held back")
            world.keep:Replace(SHIRT, nil)
            world.client:Tick(5)
            Equal(world.Info(0, 1).listed, true, label .. "look: with the rule gone it is one the list sells again")

            -- Sold with the rest of the batch, and bought back like any pile.
            world.Click(world.window.sell)
            Equal(world.UntilSold(), true, label .. "look: the batch ends")
            world.client:Tick(3)
            Equal(table.concat(world.used, " | "), "Test Plate Helm x1 | Test Known Shirt x1 | Test Shirt x1",
                label .. "look: the bound shirt is sold with it, the other is not")
            Equal(world.slots[0][2] and world.slots[0][2][1], SHIRT, label .. "look: the shirt that is not bound is still in the bags")
            Check(world.Rows():find("Test Shirt: Sold: Selling teaches its look, 60c", 1, true) ~= nil,
                label .. "look: its sold row says why (" .. world.Rows() .. ")")
            world.NoErrors(label .. "look: ")

            -- A game where a sale is not known to teach a look: the star, and nothing for the list.
            world = World(flavor, { [0] = { { SHIRT, 1, bound = true }, { WORN_SHIRT, 1, bound = true } } },
                { retailGame = true })
            world.OpenVendor()
            info = world.Info(0, 1)
            Equal(info.status, "own", label .. "look, elsewhere: the bound shirt has its star")
            Equal(info.listed, false, label .. "look, elsewhere: and is none for the list")
            Equal(select(2, world.Verdict(0, 1)).lookBySale, nil, label .. "look, elsewhere: its verdict has no such mark")
            Equal(world.List(), "*Test Known Shirt x1 70c", label .. "look, elsewhere: the list has the gear whose look is known")
            world.NoErrors(label .. "look, elsewhere: ")
        end

        ------------------------------------------------------------------------------------
        -- The item rules' two calls for a row's button
        ------------------------------------------------------------------------------------
        do
            local world = World(flavor, Bags())
            local changed, before = world.keep:KeepAll(SUPERIOR)
            Equal(changed, true, label .. "rules: an item with no rule is kept")
            Equal(before, nil, label .. "rules: and had none")
            Equal((world.keep:KeepAll(SUPERIOR)), false, label .. "rules: kept whole already, nothing changes")
            Equal(world.keep:Replace(SUPERIOR, nil), true, label .. "rules: put back to none")
            Equal(world.keep:IsListed(SUPERIOR), false, label .. "rules: it is off the list")
            Equal(world.keep:Replace(SUPERIOR, nil), false, label .. "rules: which changes nothing a second time")
            world.keep:SetRule(SUPERIOR, "mail", "Mira")
            world.keep:Set(SUPERIOR, 10)
            changed, before = world.keep:KeepAll(SUPERIOR)
            Equal(changed, true, label .. "rules: an item to mail, all but ten, is kept whole")
            Equal(world.env.CaerdonItemRulesData.items[SUPERIOR].rule, nil, label .. "rules: to keep")
            Equal(world.env.CaerdonItemRulesData.items[SUPERIOR].amount, nil, label .. "rules: all of it")
            Equal(before.toon, "Mira", label .. "rules: what it had is handed back")
            world.keep:Replace(SUPERIOR, before)
            local entry = world.env.CaerdonItemRulesData.items[SUPERIOR]
            Equal(entry.rule .. " " .. entry.toon .. " " .. entry.amount, "mail Mira 10", label .. "rules: and put back as it was")
            world.NoErrors(label .. "rules: ")
        end

        ------------------------------------------------------------------------------------
        -- The setting
        ------------------------------------------------------------------------------------
        do
            local world = World(flavor, Bags(), { page = true })
            -- Settings saved before the setting was there: on, as they are read and once the
            -- settings' own load has been through them.
            world.config.Merchant.ShowSellList = nil
            Equal(world.sell:IsEnabled(), true, label .. "setting: settings saved before it read as on")
            rawset(world.env, "IsLoggedIn", function() return false end)
            local loader = world.env.Mixin({ UnregisterEvent = function() end, RegisterEvent = function() end },
                world.env.CaerdonWardrobeConfigMixin)
            loader:OnEvent("VARIABLES_LOADED")
            Equal(world.env.CaerdonWardrobeConfig.Merchant.ShowSellList, true, label .. "setting: and have it on once they are loaded")
            world.env.CaerdonWardrobeConfig.Merchant.ShowSellList = false
            loader:OnEvent("VARIABLES_LOADED")
            Equal(world.env.CaerdonWardrobeConfig.Merchant.ShowSellList, false, label .. "setting: one that is off stays off")
            world.env.CaerdonWardrobeConfig.Merchant.ShowSellList = true
            Equal(world.namespace:GetDefaultConfig().Merchant.ShowSellList, true, label .. "setting: as a new install has")
            world.env.CaerdonWardrobeConfig.Merchant.AutoSell = nil
            Equal(world.sell:IsAutomatic(), false, label .. "setting: settings saved before the automatic sale read as off")
            loader:OnEvent("VARIABLES_LOADED")
            Equal(world.env.CaerdonWardrobeConfig.Merchant.AutoSell, false, label .. "setting: and have it off once they are loaded")
            Equal(world.namespace:GetDefaultConfig().Merchant.AutoSell, false, label .. "setting: as a new install has")
            local automatic = world.env.CaerdonWardrobeautoSell
            Check(automatic ~= nil, label .. "setting: the Icons page has the automatic sale's checkbox")
            Equal(automatic and automatic.caerdonDependsOn, nil, label .. "setting: which hangs on no other switch")
            local checkbox = world.env.CaerdonWardrobeshowSellList
            Check(checkbox ~= nil, label .. "setting: the Icons page has its checkbox")
            Equal(checkbox and checkbox.caerdonDependsOn, nil, label .. "setting: which hangs on no other switch either")
            -- Both stand before the switches for where the icon is shown.
            local function Top(frame)
                local point = frame and frame.points and frame.points[1]
                return point and point[5]
            end
            Check(Top(checkbox) and Top(automatic) and Top(world.env.CaerdonWardrobesellableInBankAndBags) and
                Top(checkbox) > Top(automatic) and Top(automatic) > Top(world.env.CaerdonWardrobesellableInBankAndBags),
                label .. "setting: the list, then the automatic sale, then where the icon is shown")
            world.NoErrors(label .. "setting: ")
        end
    end
end
