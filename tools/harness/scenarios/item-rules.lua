-- The player's Keep list (CaerdonItemRules.lua), and the name of the rule on a verdict that makes
-- an item one to sell or to send (CaerdonItem.lua, SPARE_RULES).
--
-- An item on the list is never "sellable", "send", "auction" or "auctionGoods": each rule that
-- would say so is left out, and the item shows what it would without it. An entry of an item
-- that stacks may carry an amount: then only the piles in the bags that are carried which
-- make the amount up are kept, the largest first, and every other copy is judged as before.
--
-- The game is hand-made: a hunter of 54, an auction addon with a price for the ore, another
-- toon whose recorded recipe takes the silk. The two potions have a Forever client's values
-- (as in potions.lua), the Wool Bandage a Forever client's too; the heavier bandage, the ore
-- (auction-piles.lua's), the silk (quest-piles.lua's), the trophy fish (made to what the junk
-- rule asks for: Miscellaneous / Junk, held in the off hand, a vendor price, no use), the toy
-- and every price are made up. Nothing here was seen in a client: the list, its key and its
-- page are new.
--
-- The settings page and the window to drop items on are run as far as their logic goes: the
-- frames are the harness's, the pointer's item, the settings window and the bags are the
-- scenario's stand-ins. How either looks, and what the game does when the settings close,
-- is not in it.
--
-- Real code: the addon's item side and core, features/Tooltip.lua, features/DebugFrame.lua,
-- config/Config.lua, ConfigPanel.lua, Icons.lua and Items.lua, Blizzard's base files from the
-- mirror.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local TOON = { name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER", race = "Dwarf",
        faction = "Alliance", level = 54 }

    local ON_USE, REQUIREMENT, SKILL = 44, 43, 2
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
    local SUPERIOR, MAJOR, WOOL, HEAVY_WOOL, ORE, SILK = 3928, 13446, 3530, 970201, 970101, 996007
    local FISH, TOY = 970301, 970302
    -- Two that no vendor buys; the auction house pays for the second (PRICES).
    local RELIC, CURIO = 970303, 970304
    local ITEMS = {
        [SUPERIOR] = Potion("Superior Healing Potion", 45, 35, 250, 4042, "Use: Restores 875 to 1,125 health."),
        [MAJOR] = Potion("Major Healing Potion", 55, 45, 1000, 17534, "Use: Restores 1,312 to 2,188 health."),
        [WOOL] = Bandage("Wool Bandage", 50, 3267),
        [HEAVY_WOOL] = Bandage("Heavy Wool Bandage", 75, 960207),
        [ORE] = { name = "Test Ore", quality = 1, level = 10, minLevel = 0, type = "Tradeskill", subType = "Metal & Stone",
            stack = 20, equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = 10, classID = 7, subClassID = 7, bindType = 0,
            tooltip = {} },
        [FISH] = { name = "Test Trophy Fish", quality = 1, level = 20, minLevel = 0, type = "Miscellaneous", subType = "Junk",
            stack = 1, equipLoc = "INVTYPE_HOLDABLE", price = 40, classID = 15, subClassID = 0, bindType = 0, tooltip = {} },
        [TOY] = { name = "Test Toy", quality = 1, level = 1, minLevel = 0, type = "Miscellaneous", subType = "Other",
            stack = 1, equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = 25, classID = 15, subClassID = 4, bindType = 0,
            tooltip = {} },
        [RELIC] = { name = "Test Relic", quality = 1, level = 1, minLevel = 0, type = "Miscellaneous", subType = "Other",
            stack = 1, equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = 0, classID = 15, subClassID = 4, bindType = 0,
            tooltip = {} },
        [CURIO] = { name = "Test Curio", quality = 1, level = 1, minLevel = 0, type = "Miscellaneous", subType = "Other",
            stack = 1, equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = 0, classID = 15, subClassID = 4, bindType = 0,
            tooltip = {} },
        [SILK] = { name = "Camp Silk", quality = 1, level = 20, minLevel = 0, type = "Tradeskill", subType = "Cloth",
            stack = 20, equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = 10, classID = 7, subClassID = 5, bindType = 0,
            tooltip = {} },
    }
    -- The ore at 64c: 32 of it pay more than the least profit, 12 do not (auction-piles.lua).
    local PRICES = { [ORE] = 64, [CURIO] = 50000 }
    local BANK = 6
    -- Another toon's recorded recipe that takes the silk (quest-piles.lua's).
    local SAVED = { globalRecipeNameToID = {}, Farrealm = {
        Mira = { knownRecipes = {}, scannedProfessions = {}, tools = {}, recipes = {
            Tailoring = { skillLine = 197, rank = 80, maxRank = 150, line = "Tailoring", complete = true, build = "70938",
                recipes = { [9101] = { name = "Camp Bag", learned = true, difficulty = 1, maxTrivialLevel = 120,
                    reagents = { [SILK] = 3 } } } } } },
    } }
    local PROFESSIONS = { Farrealm = { Mira = { Tailoring = { skillLevel = 80 } } } }

    -- slots: [bag] = { { id, count }, ... }, changed by the test as it goes.
    -- options: page (the settings pages are loaded and built), keep (the saved Keep list).
    local function World(flavor, slots, options)
        options = options or {}
        local world = { slots = slots, refreshes = {}, messages = {}, menu = {}, registrants = {}, tooltipRefreshes = 0 }
        local game = H.StockGame(TOON, ITEMS)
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
        game:Set("C_Item.GetItemQuality", function(location) return Place(location) and 1 end)
        game:Set("C_Item.GetItemName", function(location) return Place(location) and ITEMS[Place(location)[1]].name end)
        -- A pile is bound where the scenario says so ({ id, count, bound = true }).
        game:Set("C_Item.IsBound", function(location) return Place(location) ~= nil and Place(location).bound == true end)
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
        -- The toy box has the one toy, and the toon has it.
        game:Set("C_ToyBox.GetToyLink", function(itemID) return itemID == TOY and game.Link(TOY) or nil end)
        game:Set("C_ToyBox.GetToyInfo", function(itemID)
            if itemID == TOY then
                return TOY, ITEMS[TOY].name, 134400, false, false
            end
        end)
        game:Set("PlayerHasToy", function(itemID) return itemID == TOY end)

        game:Set("Auctionator.API.v1.GetAuctionPriceByItemLink", function(_, link)
            return PRICES[tonumber(tostring(link):match("item:(%d+)"))]
        end)
        game:Set("Auctionator.API.v1.GetAuctionAgeByItemLink", function() return 0 end)
        game:Set("Auctionator.API.v1.RegisterForDBUpdate", function() end)

        -- features/Tooltip.lua registers with it as it loads.
        game:Set("TooltipDataProcessor.AddTooltipPostCall", function() end)
        game:Set("TooltipDataProcessor.AddLinePreCall", function() end)
        game:Set("TooltipUtil.GetDisplayedItem", function(tooltip)
            if tooltip.shownID then
                return ITEMS[tooltip.shownID].name, game.Link(tooltip.shownID)
            end
        end)
        -- Where the game says what happened, and the game's tooltip as far as the key reads it
        -- and a page's option fills it.
        -- The pointer is on no frame: the debug key's finder, which the key falls back on, asks.
        game:Set("GetMouseFoci", function() return {} end)
        game:Set("UIErrorsFrame", { AddMessage = function(_, text) world.messages[#world.messages + 1] = text end })
        game:Set("GameTooltip", {
            IsShown = function() return world.hovered ~= nil end,
            GetPrimaryTooltipData = function() return world.hovered end,
            RefreshData = function() world.tooltipRefreshes = world.tooltipRefreshes + 1 end,
            SetOwner = function() end, GetOwner = function() end, SetText = function() end, AddLine = function() end,
            SetItemByID = function(_, itemID) world.tooltipItem = itemID end,
            Show = function() end, Hide = function() end,
        })
        -- The settings window and a dropdown's menu, as far as the entries it is given.
        -- The game's menu at the pointer: what it is given is kept, to be read as a dropdown's is.
        -- It is opened for the screen's own frame, which the stock game here has none of.
        game:Set("UIParent", { IsVisible = function() return true end })
        game:Set("MenuUtil", { CreateContextMenu = function(owner, generator)
            world.contextMenu = { owner = owner, generator = generator }
            return world.contextMenu
        end })
        game:Set("UIDropDownMenu_CreateInfo", function() return {} end)
        game:Set("UIDropDownMenu_AddButton", function(info) world.menu[#world.menu + 1] = info end)
        -- Each page a category with a number of its own.
        game:Set("Settings.RegisterCanvasLayoutSubcategory", function(_, _, title)
            world.categories = (world.categories or 0) + 1
            local id = 100 + world.categories
            world.categoryOf = world.categoryOf or {}
            world.categoryOf[title] = id
            return { GetID = function() return id end }, {}
        end)
        game:Set("Settings.OpenToCategory", function(id) world.openedCategory = id end)
        -- The game's settings window, as far as it is closed from code: it stays where the
        -- game has a question first (world.settingsAsk).
        game:Set("SettingsPanel", {
            IsShown = function() return world.settingsShown == true end,
            Close = function(_, skip)
                world.settingsClose = skip
                world.settingsShown = world.settingsAsk == true
            end,
        })
        game:Set("OpenAllBags", function() world.bagsOpened = (world.bagsOpened or 0) + 1 end)
        game:Set("UISpecialFrames", {})
        game:Set("InCombatLockdown", function() return world.inCombat == true end)
        -- What the pointer carries (world.cursor = { kind, itemID }), and its being put back.
        game:Set("GetCursorInfo", function()
            if world.cursor then
                return world.cursor[1], world.cursor[2]
            end
        end)
        game:Set("ClearCursor", function()
            world.cursor = nil
            world.cursorCleared = (world.cursorCleared or 0) + 1
        end)
        -- Money as text, for the auction icon's row.
        game:Set("GetMoneyString", function(copper) return tostring(copper) .. "c" end)
        -- A hover text's two parts, as the game's helpers are handed them.
        game:Set("GameTooltip_SetTitle", function(_, text) world.hoverLines = { text } end)
        game:Set("GameTooltip_AddNormalLine", function(_, text) world.hoverLines[#world.hoverLines + 1] = text end)
        -- Quality by item, and its colours: the toy is rare, everything else common.
        game:Set("C_Item.GetItemQualityByID", function(itemID) return itemID == TOY and 3 or (ITEMS[itemID] and 1 or nil) end)
        game:Set("ITEM_QUALITY_COLORS", { [1] = { r = 1, g = 1, b = 1 }, [3] = { r = 0, g = 0.44, b = 0.87 } })
        -- Where the client hands a shift-clicked link.
        game:Set("ChatFrameUtil.InsertLink", function() return false end)
        game:Set("SettingsRegistrar.AddRegistrant", function(_, registrant)
            world.registrants[#world.registrants + 1] = registrant
        end)
        game:Set("PlaySound", function() end)
        game:Set("SOUNDKIT", { IG_MAINMENU_OPTION_CHECKBOX_ON = 856, IG_MAINMENU_OPTION_CHECKBOX_OFF = 857 })

        local client = H.Client.New({ flavor = flavor, provider = game })
        game.client = client
        H.LoadBlizzardBase(client)
        local namespace = H.LoadAddon(client, "CaerdonWardrobe", H.addonDir)
        if options.page then
            -- A checkbox knows whether it is checked and usable, and both templates bring a text.
            local newFrame = client.env.CreateFrame
            rawset(client.env, "CreateFrame", function(frameType, name, parent, template)
                local frame = newFrame(frameType, name, parent, template)
                if frameType == "CheckButton" then
                    local checked, enabled = false, true
                    rawset(frame, "SetChecked", function(_, value) checked = value and true or false end)
                    rawset(frame, "GetChecked", function() return checked end)
                    rawset(frame, "SetEnabled", function(_, value) enabled = value and true or false end)
                    rawset(frame, "IsEnabled", function() return enabled end)
                end
                if frameType == "CheckButton" or template == "UIDropDownMenuTemplate" then
                    rawset(frame, "Text", newFrame("FontString", nil, frame))
                end
                -- The game's dropdown, as far as the addon uses it: the function that makes
                -- its menu, and the text its owner gives it.
                if template == "WowStyle1DropdownTemplate" then
                    rawset(frame, "SetupMenu", function(self, generator) rawset(self, "generator", generator) end)
                    rawset(frame, "OverrideText", function(self, text) rawset(self, "shownText", text) end)
                end
                -- A box has the keyboard where the scenario says so.
                if frameType == "EditBox" then
                    rawset(frame, "HasFocus", function() return world.boxFocus == true end)
                end
                return frame
            end)
        end
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/Config.lua", namespace)
        if options.page then
            client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/ConfigPanel.lua", namespace)
            client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/Icons.lua", namespace)
            client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/Items.lua", namespace)
        end
        rawset(client.env, "CaerdonWardrobeConfig", H.DeepCopy(namespace:GetDefaultConfig()))
        -- The row that says why a copy is one to sell is checked where it is asked for
        -- ("why sold"); the other rows here are read alone.
        client.env.CaerdonWardrobeConfig.Tooltip.ShowSellReason = false
        rawset(client.env, "CaerdonRecipeData", H.DeepCopy(SAVED))
        rawset(client.env, "CaerdonProfessionData", H.DeepCopy(PROFESSIONS))
        if options.keep then
            rawset(client.env, "CaerdonItemRulesData", H.DeepCopy(options.keep))
        end
        client:Fire("ADDON_LOADED", "CaerdonWardrobe")
        client:Fire("VARIABLES_LOADED")
        client:Fire("PLAYER_LOGIN")
        client:Fire("PLAYER_ENTERING_WORLD", true, false)
        client:Tick(40)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "features/DebugFrame.lua", namespace)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "features/Tooltip.lua", namespace)
        Equal(#client.errors, 0, flavor .. ": no error reached the error handler at the start")
        world.client, world.env, world.namespace = client, client.env, namespace
        world.config, world.keep = client.env.CaerdonWardrobeConfig, client.env.CaerdonItemRules

        local core = client.env.CaerdonWardrobe
        local refreshItems = core.RefreshItems
        function core:RefreshItems(reason, detail, changed)
            world.refreshes[#world.refreshes + 1] = tostring(reason)
            world.lastDetail = detail
            return refreshItems(self, reason, detail, changed)
        end
        -- How many refreshes the Keep list asked for.
        function world.KeepRefreshes()
            local count = 0
            for _, reason in ipairs(world.refreshes) do
                count = count + (reason == "item rules" and 1 or 0)
            end
            return count
        end

        if options.page then
            namespace.SettingsCategory = namespace.SettingsCategory or {}
            for _, registrant in ipairs(world.registrants) do
                registrant()
            end
            world.page, world.picker = namespace.ItemsPage, namespace.ItemPicker
            world.list = world.page.list
        end

        local function Loaded(item)
            local loaded = false
            item:ContinueOnItemLoad(function() loaded = true end)
            client:TickUntil(function() return loaded end, 10)
            return item
        end
        local function Judge(item)
            local ready, status, _, result
            client:TickUntil(function()
                ready, status, _, result = item:GetCaerdonStatus()
                return ready
            end, 10)
            return status, result or {}, item
        end
        -- The pile in a slot: its status, the verdict's binding result, the item.
        function world.At(bag, slot)
            return Judge(Loaded(client.env.CaerdonItem:CreateFromBagAndSlot(bag, slot)))
        end
        -- The item by its ID alone: a copy that lies in no bag slot.
        function world.ByLink(itemID)
            return Judge(Loaded(client.env.CaerdonItem:CreateFromItemID(itemID)))
        end
        function world.Refresh()
            core:RefreshItems("test")
            client:Tick(5)
        end
        -- A button of some window that the core was asked to draw a bag slot's pile on, and
        -- whether the core has it lit (CaerdonWardrobe:LightItem).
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
        world.core = core
        function world.BagsChanged()
            client:Fire("BAG_UPDATE_DELAYED")
            client:Tick(5)
        end
        -- The lines the addon adds when the client fills a tooltip with an item: of the copy in
        -- a slot (the tooltip's data names it by its GUID), or of the item's link. A row with
        -- two sides is "left => right"; world.rows has the rows' colours.
        local function Plain(line)
            line = tostring(line):gsub("|TInterface\\Common\\spacer:1:1|t", "(nothing)")
            line = line:gsub("|TInterface\\Common\\spacer:(%d+):(%d+)|t", "( )")
            return H.PlainRowIcons(line)
        end
        function world.Tooltip(itemID, bag, slot)
            local tooltip = { lines = {}, shownID = itemID }
            world.rows = {}
            function tooltip:AddLine(line, r, g, b)
                self.lines[#self.lines + 1] = Plain(line)
                world.rows[#world.rows + 1] = { left = { r, g, b } }
            end
            function tooltip:AddDoubleLine(left, right, r, g, b, rr, rg, rb)
                self.lines[#self.lines + 1] = Plain(left) .. " => " .. Plain(right)
                world.rows[#world.rows + 1] = { left = { r, g, b }, right = { rr, rg, rb } }
            end
            function tooltip:GetName() return "ScenarioTooltip" end
            function tooltip:GetPrimaryTooltipData()
                return { id = itemID, lines = {}, guid = bag and ("Item-1-0-0000" .. bag .. "00" .. slot) or nil }
            end
            namespace.Tooltip:OnTooltipSetItem(tooltip)
            return table.concat(tooltip.lines, " | ")
        end
        -- A section of the export, its lines joined: of an item, or of the pile in a slot.
        function world.Export(heading, itemID, bag, slot)
            local feature = core:GetFeature("DebugFrame")
            local item = bag and client.env.CaerdonItem:CreateFromBagAndSlot(bag, slot) or
                client.env.CaerdonItem:CreateFromItemID(itemID)
            local payload = feature:BuildClipboardPayload(Loaded(item))
            local section, inside = {}, false
            for line in (payload .. "\n"):gmatch("(.-)\n") do
                if line == heading then
                    inside = true
                elseif inside and (line == "" or line:sub(1, 1) == "[") then
                    break
                elseif inside then
                    section[#section + 1] = (line:gsub("^%s+", ""))
                end
            end
            return table.concat(section, "; ")
        end
        -- A menu of the game's as the addon filled it: its entries in world.menu, to click one
        -- of (func) or to read its hover text (tooltip), and as text: a title in brackets,
        -- the marked choice with a star, a grayed one with "(off)", a line as "--", and the
        -- entries of a menu within the menu after its own, each with ">".
        local function ReadMenu(fill)
            world.menu = {}
            local function Root(prefix)
                local root = {}
                local function Entry(entry)
                    world.menu[#world.menu + 1] = entry
                    return { SetTooltip = function(_, hover) entry.tooltip = hover end,
                        SetEnabled = function(_, enabled) entry.disabled = not enabled end }
                end
                function root:CreateTitle(text)
                    Entry({ text = prefix .. "[" .. text .. "]" })
                end
                function root:CreateDivider()
                    Entry({ text = prefix .. "--" })
                end
                function root:CreateRadio(text, isSelected, onSelect, data)
                    return Entry({ text = prefix .. text, checked = isSelected(data) and true or false,
                        func = function() onSelect(data) end })
                end
                function root:CreateButton(text, callback)
                    local description = Entry({ text = prefix .. text, func = callback })
                    for name, method in pairs(Root(prefix .. "> ")) do
                        description[name] = method
                    end
                    return description
                end
                return root
            end
            fill(Root(""))
            local titles = {}
            for _, entry in ipairs(world.menu) do
                titles[#titles + 1] = (entry.checked and "*" or "") .. (entry.disabled and "(off) " or "") .. entry.text
            end
            return table.concat(titles, " | ")
        end
        -- The key pressed with the pointer on an item (nil: on nothing): the menu that came,
        -- as text, or nil where none did.
        function world.Press(itemID)
            world.hovered = itemID and { type = client.env.Enum.TooltipDataType.Item, id = itemID } or nil
            world.contextMenu = nil
            world.menuItem = world.keep:ChooseHovered()
            client:Tick(5)
            if not world.contextMenu then
                return nil
            end
            local generator = world.contextMenu.generator
            return ReadMenu(function(root) generator(world.contextMenu.owner, root) end)
        end
        -- A click on the entry of the menu that is open by its text.
        function world.Pick(text)
            for _, entry in ipairs(world.menu) do
                if entry.text == text and entry.func and not entry.disabled then
                    entry.func()
                    client:Tick(5)
                    return true
                end
            end
            return false
        end
        -- A list's rows as text (the page's, or the window's), "name: rule", and ", amount"
        -- where the row has an amount to choose.
        function world.ListRows(list)
            list = list or world.list
            list:Refresh()
            local rows = {}
            for _, row in ipairs(list.rows) do
                if row.entry then
                    rows[#rows + 1] = row.entry.name .. ": " .. tostring(row.rule.shownText) ..
                        (row.amount:IsShown() and (", " .. tostring(row.amount.shownText)) or "")
                end
            end
            return table.concat(rows, " | ")
        end
        -- A dropdown opened: its choices as text, the one that is marked with a star, and
        -- world.menu to click one of (func) or to read its hover text (tooltip).
        function world.Menu(dropdown)
            return ReadMenu(function(root) dropdown.generator(dropdown, root) end)
        end
        -- A row's dropdown (which = "amount": the one of its amount), of the page's list or
        -- of the one that is given.
        function world.Choices(index, which, list)
            return world.Menu((list or world.list).rows[index][which or "rule"])
        end
        -- A hover text as the game would show it, its title and its lines joined.
        function world.Hover(fill)
            world.hoverLines = {}
            fill({})
            return table.concat(world.hoverLines, " | ")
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
        local label = flavor .. ": "

        ------------------------------------------------------------------------------------
        -- The rule's name on a verdict, and an item kept whole
        ------------------------------------------------------------------------------------
        do
            -- Five of the best potion: every pile of the next one is outgrown.
            local world = World(flavor, { [0] = { { MAJOR, 5 }, { SUPERIOR, 5 }, { SUPERIOR, 3 }, { HEAVY_WOOL, 20 },
                { WOOL, 20 }, { SILK, 20 } }, [BANK] = { { SUPERIOR, 5 } } })
            local plain, plainResult = world.At(0, 1)
            Check(plain ~= "sellable", label .. "the best potion is not outgrown (" .. tostring(plain) .. ")")
            Equal(plainResult.spareRule, nil, label .. "rule: a verdict that is neither to sell nor to send names no rule")
            local status, result = world.At(0, 2)
            Equal(status, "sellable", label .. "rule: an outgrown potion is one to sell")
            Equal(result.spareRule, "potion", label .. "rule: and the verdict names the rule")
            Equal((world.env.CaerdonItem:GetSpareRuleText(result.spareRule)), "A potion you have outgrown",
                label .. "rule: which has its words")
            Equal(select(2, world.env.CaerdonItem:GetSpareRuleText(result.spareRule)), "sellable",
                label .. "rule: and the status it gives")
            Equal((world.env.CaerdonItem:GetSpareRuleText("no such rule")), nil, label .. "rule: a name that is none has no words")
            status, result = world.At(0, 5)
            Equal(status, "sellable", label .. "rule: an outgrown bandage is one to sell")
            Equal(result.spareRule, "bandage", label .. "rule: by the bandages' rule")
            status, result = world.At(0, 6)
            Equal(status, "send", label .. "rule: silk another toon's recipe takes is one to send")
            Equal(result.spareRule, "ingredientForToon", label .. "rule: by the ingredients' rule for another toon")
            Equal(select(2, world.env.CaerdonItem:GetSpareRuleText(result.spareRule)), "send",
                label .. "rule: whose status is the mail icon's")
            Equal(world.Tooltip(SILK, 0, 6), "(mail) Mira => Tailoring 80", label .. "rule: the silk's tooltip names the toon")
            local section = world.Export("[Caerdon]", nil, 0, 2)
            Check(section:find("One To Sell Or Send By The Rule: potion (A potion you have outgrown)", 1, true) ~= nil,
                label .. "rule: the export names it (" .. section .. ")")
            section = world.Export("[Item Rules]", nil, 0, 2)
            Check(section:find("Items On The List: 0", 1, true) ~= nil and
                section:find("This Item: not on the list", 1, true) ~= nil,
                label .. "export: an item that is not on the list (" .. section .. ")")
            Equal(world.Tooltip(SUPERIOR, 0, 2), "", label .. "tooltip: an item that is not on the list has no row")

            -- Why it is one to sell: the rule's words, on the copy's tooltip, where asked for.
            local tooltipConfig = world.env.CaerdonWardrobeConfig.Tooltip
            tooltipConfig.ShowSellReason = true
            Equal(world.Tooltip(SUPERIOR, 0, 2), "(sellable) Sell => A potion you have outgrown",
                label .. "why sold: the icon, a word, and the rule's words")
            Equal(table.concat(world.rows[1].right, " "), "0.6 0.6 0.6", label .. "why sold: the rule's words in gray")
            Equal(world.Tooltip(SUPERIOR), "", label .. "why sold: a tooltip of the link has no row: no icon is drawn there")
            Equal(world.Tooltip(MAJOR, 0, 1), "", label .. "why sold: a copy that is not one to sell has none")
            tooltipConfig.ShowSellReason = false
            Equal(world.Tooltip(SUPERIOR, 0, 2), "", label .. "why sold: switched off, no row")

            -- The potion kept whole: no pile of it is one to sell, wherever it lies.
            local before = world.KeepRefreshes()
            Equal(world.keep:Set(SUPERIOR, nil), true, label .. "kept: the potion goes on the list")
            Equal(world.KeepRefreshes(), before + 1, label .. "kept: and every icon is judged again")
            Equal(world.lastDetail, "item 3928 kept, all of it", label .. "kept: the refresh says what changed")
            Equal(world.keep:IsListed(SUPERIOR), true, label .. "kept: it is on the list")
            Equal(world.env.CaerdonItemRulesData.items[SUPERIOR].name, "Superior Healing Potion", label .. "kept: saved with its name")
            Equal(world.env.CaerdonItemRulesData.items[SUPERIOR].amount, nil, label .. "kept: and no amount")
            status, result = world.At(0, 2)
            Equal(status, plain, label .. "kept: the full pile is as a potion that is not outgrown")
            Equal(result.spareRule, nil, label .. "kept: its verdict names no rule")
            Equal(result.keptFrom, "potion", label .. "kept: but says which rule was held back")
            Equal((world.At(0, 3)), plain, label .. "kept: so is the pile of three")
            Equal((world.At(BANK, 1)), plain, label .. "kept: and the pile in the bank")
            Equal((world.ByLink(SUPERIOR)), plain, label .. "kept: and a copy that lies in no slot")
            Equal((world.At(0, 5)), "sellable", label .. "kept: the bandage is not on the list and still one to sell")
            Equal(world.Tooltip(SUPERIOR, 0, 2), "(pin) Keep => (nothing)", label .. "kept: the pile's tooltip is the pin and a word")
            Equal(world.rows[1].left[1], 1, label .. "kept: in white")
            Equal(world.Tooltip(SUPERIOR), "(pin) Keep => (nothing)", label .. "kept: and so is a tooltip of its link")
            section = world.Export("[Item Rules]", nil, 0, 2)
            Check(section:find("Items On The List: 1", 1, true) ~= nil and
                section:find("This Item: rule: keep, all of it", 1, true) ~= nil and
                section:find("This Copy Is Kept: true", 1, true) ~= nil and
                section:find("The Rule Held Back For It: potion (A potion you have outgrown)", 1, true) ~= nil and
                section:find("Status Cache Key Part: nil", 1, true) ~= nil,
                label .. "kept: the export says all of it (" .. section .. ")")
            world.config.Tooltip.ShowItemRule = false
            Equal(world.Tooltip(SUPERIOR, 0, 2), "", label .. "kept: with the row switched off the tooltip has none")
            world.config.Tooltip.ShowItemRule = true

            -- The silk kept: no mail icon, and no row that names a toon to mail it to.
            world.keep:Set(SILK, nil)
            status, result = world.At(0, 6)
            Check(status == nil or status == "", label .. "kept: silk on the list is not one to send (" .. tostring(status) .. ")")
            Equal(result.keptFrom, "ingredientForToon", label .. "kept: the mail rule was held back")
            Equal(world.Tooltip(SILK, 0, 6), "(pin) Keep => (nothing)",
                label .. "kept: its tooltip names no toon, and says it is kept")

            -- Off the list again: as before.
            before = world.KeepRefreshes()
            Equal((world.keep:Remove(SUPERIOR)), true, label .. "kept: the potion is taken off the list")
            Equal(world.KeepRefreshes(), before + 1, label .. "kept: and the icons are judged again")
            Equal(world.lastDetail, "item 3928 has no rule any more", label .. "kept: the refresh says so")
            Equal((world.At(0, 2)), "sellable", label .. "kept: the pile is one to sell again")
            Equal(world.keep:Remove(SUPERIOR), false, label .. "kept: an item that is not on the list is not taken off it")
            Equal(world.keep:Set(SILK, nil), false, label .. "kept: an item kept as it is already changes nothing")
            Equal(world.KeepRefreshes(), before + 1, label .. "kept: and neither refreshes")
            world.NoErrors(label .. "kept: ")
        end

        ------------------------------------------------------------------------------------
        -- An amount: the piles in the bags that make it up
        ------------------------------------------------------------------------------------
        do
            local world = World(flavor, { [0] = { { MAJOR, 5 }, { SUPERIOR, 5 }, { SUPERIOR, 5 }, { SUPERIOR, 3 } },
                [BANK] = { { SUPERIOR, 5 } } })
            local plain = (world.At(0, 1))
            Equal((world.At(0, 2)), "sellable", label .. "amount: before, every pile of the potion is one to sell")

            -- Five: one full pile, the first of the two.
            world.keep:Set(SUPERIOR, 5)
            Equal(world.lastDetail, "item 3928 kept, 5", label .. "amount: the refresh says how many")
            -- A spare pile first: it must not hand its verdict to the pile that is kept.
            Equal((world.At(0, 3)), "sellable", label .. "amount 5: the second full pile is one to sell")
            local status, result, item = world.At(0, 2)
            Equal(status, plain, label .. "amount 5: the first full pile is kept")
            Equal(result.keptFrom, "potion", label .. "amount 5: the rule was held back for it")
            Check(item:GetStatusCacheKey():find("|h", 1, true) ~= nil, label .. "amount 5: its verdict has an entry of its own")
            Equal((world.At(0, 4)), "sellable", label .. "amount 5: the pile of three is one to sell")
            Equal((world.At(BANK, 1)), "sellable", label .. "amount 5: the bank's pile is none of them")
            Equal((world.ByLink(SUPERIOR)), "sellable", label .. "amount 5: nor is a copy that lies in no slot")
            -- And the other way round after a refresh.
            world.Refresh()
            Equal((world.At(0, 2)), plain, label .. "amount 5, judged first: the first full pile is kept")
            Equal((world.At(0, 3)), "sellable", label .. "amount 5, judged second: the other is one to sell")
            local info = world.keep:GetItemInfo(SUPERIOR, 0, 2)
            Equal(info.reason, "rule: keep, 5 kept; this pile is one that makes them up (5 kept of 13 in the bags)",
                label .. "amount 5: the kept pile says why")
            Equal(world.keep:GetItemInfo(SUPERIOR, 0, 4).reason,
                "rule: keep, 5 kept; larger piles make them up (5 kept of 13 in the bags)",
                label .. "amount 5: a pile beside it says why")
            Equal(world.keep:GetItemInfo(SUPERIOR, BANK, 1).reason,
                "rule: keep, 5 kept; only the bags that are carried are counted", label .. "amount 5: the bank's pile says why")
            Equal(world.keep:GetItemInfo(SUPERIOR).reason,
                "rule: keep, 5 kept; a copy that lies in no bag slot is none of them", label .. "amount 5: a link says why")
            Equal(world.keep:GetItemInfo(MAJOR), nil, label .. "amount 5: an item that is not on the list has no answer")

            -- The tooltip of each.
            Equal(world.Tooltip(SUPERIOR, 0, 2), "(pin) Keep => 1 stack (5)", label .. "amount 5: the kept pile's tooltip, with the amount")
            Equal(world.Tooltip(SUPERIOR, 0, 4), "(pin) Keep => 1 stack (5), not this pile",
                label .. "amount 5: the tooltip of a pile beside it")
            Equal(world.rows[1].left[1], 0.6, label .. "amount 5: which is gray")
            Equal(world.Tooltip(SUPERIOR), "", label .. "amount 5: a tooltip of the link has no row")
            local section = world.Export("[Item Rules]", nil, 0, 4)
            Check(section:find("Kept: 5 (the bags hold 13, the kept piles 5)", 1, true) ~= nil and
                section:find("This Copy Is Kept: false", 1, true) ~= nil and
                section:find("- bag 0 slot 2: x5, kept", 1, true) ~= nil and
                section:find("- bag 0 slot 3: x5, not one of them", 1, true) ~= nil and
                section:find("- bag 0 slot 4: x3, not one of them (this copy)", 1, true) ~= nil,
                label .. "amount 5: the export lists the piles (" .. section .. ")")
            section = world.Export("[Item Rules]", nil, 0, 2)
            Check(section:find("Status Cache Key Part: |h", 1, true) ~= nil, label .. "amount 5: and the key part of the kept one")

            -- What a pile beside the kept one is judged for the auction house on.
            local quantity, of = select(3, world.At(0, 3)):GetAuctionQuantity()
            Equal(quantity, 13, label .. "amount 5: a pile beside it is judged on what is owned less the kept pile")
            Equal(of, "everything owned, less what the item rules keep", label .. "amount 5: which the verdict says")

            -- Six: nothing is split, so two full piles.
            world.keep:Set(SUPERIOR, 6)
            Equal((world.At(0, 2)), plain, label .. "amount 6: the first full pile is kept")
            Equal((world.At(0, 3)), plain, label .. "amount 6: and the second")
            Equal((world.At(0, 4)), "sellable", label .. "amount 6: the pile of three is one to sell")
            -- More than the bags hold: every pile in them, and still not the bank's.
            world.keep:Set(SUPERIOR, 40)
            Equal((world.At(0, 4)), plain, label .. "amount 40: every pile in the bags is kept")
            Equal((world.At(BANK, 1)), "sellable", label .. "amount 40: the bank's is not")

            -- The bags change. A change that leaves the kept piles the same judges nothing again.
            world.keep:Set(SUPERIOR, 5)
            Equal((world.At(0, 2)), plain, label .. "bags: the first full pile is kept")
            local before = #world.refreshes
            world.slots[0][3] = { SUPERIOR, 4 }
            world.BagsChanged()
            Equal(#world.refreshes, before, label .. "bags: one drunk from a pile beside it judges nothing again")
            -- One that moves them does: the first pile is no longer the largest.
            world.slots[0][2] = { SUPERIOR, 3 }
            world.BagsChanged()
            Check(#world.refreshes > before, label .. "bags: two drunk from the kept pile judge the items again")
            Equal(world.refreshes[#world.refreshes], "item rules", label .. "bags: for the Keep list")
            Equal(world.lastDetail, "item 3928: the piles that make up what is kept are not the ones they were",
                label .. "bags: and the refresh says why")
            Equal((world.At(0, 3)), plain, label .. "bags: the pile of four is kept now")
            Equal((world.At(0, 2)), plain, label .. "bags: and the first pile of three, to make up five")
            Equal((world.At(0, 4)), "sellable", label .. "bags: the last pile of three is one to sell")
            world.NoErrors(label .. "amount: ")
        end

        ------------------------------------------------------------------------------------
        -- An amount beside the potions' own rule, and trade goods at auction
        ------------------------------------------------------------------------------------
        do
            -- Two of the best: a full pile of the next is kept by the potions' rule, the one
            -- beside it is outgrown. The Keep list's five are the full pile, chosen from the
            -- item alone.
            local world = World(flavor, { [0] = { { MAJOR, 2 }, { SUPERIOR, 5 }, { SUPERIOR, 1 }, { ORE, 20 }, { ORE, 12 } } })
            local plain = (world.At(0, 1))
            Equal((world.At(0, 3)), "sellable", label .. "both: the one potion beside a full pile is outgrown")
            world.keep:Set(SUPERIOR, 5)
            Equal((world.At(0, 2)), plain, label .. "both: the full pile is kept, by either")
            Equal((world.At(0, 3)), "sellable", label .. "both: the one beside it is still outgrown")
            world.keep:Set(SUPERIOR, 6)
            local status, _, item = world.At(0, 3)
            Equal(status, plain, label .. "both: with six kept it is kept too")
            local key = item:GetStatusCacheKey()
            Check(key:find("|o", 1, true) ~= nil and key:find("|h", 1, true) ~= nil,
                label .. "both: its entry says outgrown and kept (" .. key:gsub("|", "||") .. ")")

            -- Ore that pays at auction for the 32 owned, and not for 12.
            Equal((world.At(0, 4)), "auctionGoods", label .. "goods: the ore has the auction icon, 32 owned")
            Equal((world.At(0, 5)), "auctionGoods", label .. "goods: on both piles")
            world.keep:Set(ORE, nil)
            status = (world.At(0, 4))
            Check(status == nil or status == "", label .. "goods: kept whole it has none (" .. tostring(status) .. ")")
            status = (world.At(0, 5))
            Check(status == nil or status == "", label .. "goods: on neither pile (" .. tostring(status) .. ")")
            status = (world.ByLink(ORE))
            Check(status == nil or status == "", label .. "goods: nor on a copy that lies in no slot (" .. tostring(status) .. ")")
            -- A stack kept: the pile beside it is judged on its twelve, which do not pay.
            world.keep:Set(ORE, 20)
            status = (world.At(0, 4))
            Check(status == nil or status == "", label .. "goods: the stack that is kept has no auction icon (" .. tostring(status) .. ")")
            status, _, item = world.At(0, 5)
            Check(status == nil or status == "", label .. "goods: twelve beside it do not pay (" .. tostring(status) .. ")")
            local quantity, of = item:GetAuctionQuantity()
            Equal(quantity, 12, label .. "goods: the pile beside it is judged on twelve")
            Equal(of, "everything owned, less what the item rules keep", label .. "goods: which the verdict says")
            -- With twenty more beside it they pay again.
            world.slots[0][6] = { ORE, 20 }
            world.BagsChanged()
            world.Refresh()
            Equal((world.At(0, 5)), "auctionGoods", label .. "goods: 32 beside the kept stack pay")
            status = (world.At(0, 4))
            Check(status == nil or status == "", label .. "goods: and the kept stack still has none (" .. tostring(status) .. ")")
            world.NoErrors(label .. "both: ")
        end

        ------------------------------------------------------------------------------------
        -- An item that does not stack: junk that fills a slot, a toy the toon has
        ------------------------------------------------------------------------------------
        do
            local world = World(flavor, { [0] = { { FISH, 1 }, { TOY, 1 }, { FISH, 1 } } })
            local status, result = world.At(0, 1)
            Equal(status, "sellable", label .. "junk: a trophy fish is one to sell")
            Equal(result.spareRule, "junk", label .. "junk: by the junk rule")
            status, result = world.At(0, 2)
            Equal(status, "sellable", label .. "toy: a toy the toon has is one to sell")
            Equal(result.spareRule, "toy", label .. "toy: by the toys' rule")
            Equal(world.keep:GetItemInfo(FISH), nil, label .. "junk: it is not on the list")
            world.keep:Set(FISH, nil)
            world.keep:Set(TOY, nil)
            status, result = world.At(0, 1)
            Check(status == nil or status == "", label .. "junk: kept, the fish has no icon (" .. tostring(status) .. ")")
            Equal(result.keptFrom, "junk", label .. "junk: the junk rule was held back")
            Check((world.At(0, 3)) ~= "sellable", label .. "junk: and so has the second fish")
            status, result = world.At(0, 2)
            Check(status ~= "sellable", label .. "toy: kept, the toy is not one to sell (" .. tostring(status) .. ")")
            Equal(result.keptFrom, "toy", label .. "toy: the toys' rule was held back")
            -- An amount on an item that does not stack counts its copies.
            world.keep:Set(FISH, 1)
            Check((world.At(0, 1)) ~= "sellable", label .. "junk: with one kept the first fish is kept")
            Equal((world.At(0, 3)), "sellable", label .. "junk: and the second is one to sell")
            Equal(world.keep:GetAmountText(1, 1), "1", label .. "junk: an amount of an item that does not stack is a number")
            world.NoErrors(label .. "junk: ")
        end

        ------------------------------------------------------------------------------------
        -- An item to sell, and one to mail to a toon
        ------------------------------------------------------------------------------------
        do
            local world = World(flavor, { [0] = { { MAJOR, 5 }, { SUPERIOR, 5 }, { SUPERIOR, 3 }, { ORE, 20 }, { ORE, 12 },
                { SILK, 20 }, { RELIC, 1 }, { CURIO, 1 }, { FISH, 1, bound = true } }, [BANK] = { { SUPERIOR, 5 } } })
            local GRAY = "0.6 0.6 0.6"
            local function RowColour()
                local left = world.rows[1] and world.rows[1].left or {}
                return table.concat({ tostring(left[1]), tostring(left[2]), tostring(left[3]) }, " ")
            end
            local plain = (world.At(0, 1))
            local relicPlain, curioPlain = (world.At(0, 7)), (world.At(0, 8))
            local fishPlain = (world.At(0, 9))
            Check(plain ~= "sellable" and plain ~= "send", label .. "the best potion is neither to sell nor to send (" .. tostring(plain) .. ")")

            -- To sell, all of it: every copy, whatever it was.
            local before = world.KeepRefreshes()
            Equal(world.keep:SetRule(MAJOR, "sell"), true, label .. "sell: the potion gets the rule")
            Equal(world.KeepRefreshes(), before + 1, label .. "sell: and every icon is judged again")
            Equal(world.lastDetail, "item 13446 to sell, all of it", label .. "sell: the refresh says what changed")
            local status, result = world.At(0, 1)
            Equal(status, "sellable", label .. "sell: a potion that is not outgrown is one to sell")
            Equal(result.spareRule, "itemRuleSell", label .. "sell: by the player's rule")
            Equal((world.env.CaerdonItem:GetSpareRuleText("itemRuleSell")), "Your item rule: sell or auction",
                label .. "sell: which has its words")
            Equal((world.ByLink(MAJOR)), "sellable", label .. "sell: so is a copy that lies in no slot")
            Equal(world.Tooltip(MAJOR, 0, 1), "(sellable) Sell => (pin)", label .. "sell: the pile's tooltip has the icon, a word and the pin")
            Equal(RowColour(), "1 1 1", label .. "sell: in white")
            Equal(world.Tooltip(MAJOR), "(sellable) Sell => (pin)", label .. "sell: and so has a tooltip of its link")
            local section = world.Export("[Item Rules]", nil, 0, 1)
            Check(section:find("This Item: rule: sell, all of it", 1, true) ~= nil and
                section:find("The Rule On This Toon: sell", 1, true) ~= nil and
                section:find("Kept: none of it", 1, true) ~= nil and
                section:find("This Copy Is Kept: false", 1, true) ~= nil and
                section:find("This Copy Goes The Rule's Way: sell", 1, true) ~= nil,
                label .. "sell: the export says it (" .. section .. ")")
            section = world.Export("[Caerdon]", nil, 0, 1)
            Check(section:find("One To Sell Or Send By The Rule: itemRuleSell (Your item rule: sell or auction)", 1, true) ~= nil,
                label .. "sell: and names the rule on the verdict (" .. section .. ")")
            before = world.KeepRefreshes()
            Equal(world.keep:SetRule(MAJOR, "sell"), false, label .. "sell: the same rule again changes nothing")
            Equal(world.keep:SetRule(MAJOR, "burn"), false, label .. "sell: nor does a rule that is none")
            Equal(world.keep:SetRule(MAJOR, "mail"), false, label .. "sell: nor a mail that names no toon")
            Equal(world.KeepRefreshes(), before, label .. "sell: and none refreshes")
            world.keep:Remove(MAJOR)
            Equal((world.At(0, 1)), plain, label .. "sell: off the list it is as it was")

            -- To sell, all but five: the largest pile stays, every other copy goes.
            world.keep:Set(SUPERIOR, 5)
            world.keep:SetRule(SUPERIOR, "sell")
            Equal(world.lastDetail, "item 3928 to sell, all but 5", label .. "sell but 5: the refresh says how many stay")
            status, result = world.At(0, 2)
            Check(status ~= "sellable", label .. "sell but 5: the pile of five stays, outgrown as it is (" .. tostring(status) .. ")")
            Equal(result.keptFrom, "potion", label .. "sell but 5: the potions' rule is held back for it")
            Equal(result.spareRule, nil, label .. "sell but 5: and it names no rule")
            status, result = world.At(0, 3)
            Equal(status, "sellable", label .. "sell but 5: the pile of three goes")
            Equal(result.spareRule, "itemRuleSell", label .. "sell but 5: by the player's rule, not the potions'")
            status, result = world.At(BANK, 1)
            Equal(status, "sellable", label .. "sell but 5: so does the bank's pile")
            Equal(result.spareRule, "itemRuleSell", label .. "sell but 5: by the player's rule")
            Equal((world.ByLink(SUPERIOR)), "sellable", label .. "sell but 5: and a copy that lies in no slot")
            Equal(world.Tooltip(SUPERIOR, 0, 2), "(pin) Keep => 1 stack (5)",
                label .. "sell but 5: the kept pile's tooltip")
            Equal(world.Tooltip(SUPERIOR, 0, 3), "(sellable) Sell => All but 1 stack (5) (pin)",
                label .. "sell but 5: the tooltip of a pile that goes")
            Equal(world.Tooltip(SUPERIOR), "(sellable) Sell => All but 1 stack (5) (pin)",
                label .. "sell but 5: and of a link, which goes too")
            section = world.Export("[Item Rules]", nil, 0, 2)
            Check(section:find("This Item: rule: sell, 5 kept; this pile is one that makes them up (5 kept of 8 in the bags)", 1, true) ~= nil and
                section:find("This Copy Goes The Rule's Way: no", 1, true) ~= nil and
                section:find("Status Cache Key Part: |h", 1, true) ~= nil,
                label .. "sell but 5: the export of the kept pile (" .. section .. ")")
            world.keep:Remove(SUPERIOR)

            -- Trade goods to sell go to the auction house where it pays; an item no vendor buys
            -- goes there or is kept.
            world.keep:SetRule(ORE, "sell")
            status, result = world.At(0, 4)
            Equal(status, "auction", label .. "sell: ore the auction house pays for has the auction icon")
            Equal(result.spareRule, "itemRuleSell", label .. "sell: by the player's rule")
            world.keep:Remove(ORE)
            world.keep:SetRule(RELIC, "sell")
            status, result = world.At(0, 7)
            Equal(status, relicPlain, label .. "sell: an item no vendor buys and no auction pays for is as it was")
            Equal(result.spareRule, nil, label .. "sell: and names no rule")
            Equal(world.Tooltip(RELIC, 0, 7), "(sellable) Sell => no buyer (pin)",
                label .. "sell: its tooltip has the rule's row, with why it does not reach the copy")
            Equal(RowColour(), GRAY, label .. "sell: in gray")
            section = world.Export("[Item Rules]", nil, 0, 7)
            Check(section:find("This Copy Is Kept: false", 1, true) ~= nil and
                section:find("This Copy Goes The Rule's Way: no: no vendor buys it and the auction house does not pay for it", 1, true) ~= nil,
                label .. "sell: and so does the export (" .. section .. ")")
            world.keep:SetRule(CURIO, "sell")
            status, result = world.At(0, 8)
            Equal(status, "auction", label .. "sell: one the auction house pays for has the auction icon")
            Equal(result.spareRule, "itemRuleSell", label .. "sell: by the player's rule")
            -- Its row is the auction icon's own, which ends in the pin; with that row off it
            -- has the rule's, with the icon it shows.
            local auctionRow = world.Tooltip(CURIO, 0, 8)
            Check(auctionRow:find("^%(auction%) Auction at ") ~= nil and auctionRow:find(" %(pin%)$") ~= nil and
                not auctionRow:find(" | ", 1, true), label .. "sell: the auction row ends in the pin, and is the one row (" .. auctionRow .. ")")
            world.config.Tooltip.ShowItemRule = false
            Check(world.Tooltip(CURIO, 0, 8):find("(pin)", 1, true) == nil, label .. "sell: no pin with the rule's row switched off")
            world.config.Tooltip.ShowItemRule = true
            world.config.Tooltip.ShowAuctionValue = false
            Equal(world.Tooltip(CURIO, 0, 8), "(auction) Sell => (pin)", label .. "sell: with the auction row off, the rule's row has that icon")
            world.config.Tooltip.ShowAuctionValue = true
            world.config.Icon.ShowAuctionValue = false
            world.Refresh()
            Equal((world.At(0, 8)), curioPlain, label .. "sell: with the auction icon off it is as it was")
            world.config.Icon.ShowAuctionValue = true
            world.Refresh()
            world.keep:Remove(RELIC)
            world.keep:Remove(CURIO)

            -- To mail to another toon of the realm: the mail icon, whatever it was.
            before = world.KeepRefreshes()
            Equal(world.keep:SetRule(MAJOR, "mail", "Mira"), true, label .. "mail: the potion gets the rule")
            Equal(world.KeepRefreshes(), before + 1, label .. "mail: and every icon is judged again")
            Equal(world.lastDetail, "item 13446 to mail to Mira, all of it", label .. "mail: the refresh says what changed")
            status, result = world.At(0, 1)
            Equal(status, "send", label .. "mail: the potion is one to send")
            Equal(result.spareRule, "itemRuleMail", label .. "mail: by the player's rule")
            Equal(result.sendTo, "Mira", label .. "mail: and the verdict names the toon")
            Equal(select(2, world.env.CaerdonItem:GetSpareRuleText("itemRuleMail")), "send", label .. "mail: the rule's status is the mail icon's")
            Equal(world.Tooltip(MAJOR, 0, 1), "(mail) Mira => (pin)", label .. "mail: the tooltip has the mail icon, the toon and the pin")
            Equal((world.ByLink(MAJOR)), "send", label .. "mail: so is a copy that lies in no slot")
            world.keep:Remove(MAJOR)
            -- The silk another toon's recipe takes, with a rule: the rule's row, and no row of
            -- the toons whose recipes take it.
            world.keep:SetRule(SILK, "mail", "Mira")
            status, result = world.At(0, 6)
            Equal(status, "send", label .. "mail: silk with a rule is one to send")
            Equal(result.spareRule, "itemRuleMail", label .. "mail: by the player's rule, not the ingredients'")
            Equal(world.Tooltip(SILK, 0, 6), "(mail) Mira => (pin)", label .. "mail: its tooltip has the rule's row alone")
            -- On the toon the mail is for, the item is kept.
            world.keep:SetRule(SILK, "mail", "Zzyxa")
            status, result = world.At(0, 6)
            Check(status ~= "send", label .. "mail to this toon: the silk is kept here (" .. tostring(status) .. ")")
            Equal(result.keptFrom, "ingredientForToon", label .. "mail to this toon: the ingredients' rule is held back")
            Equal(world.Tooltip(SILK, 0, 6), "(pin) Keep => (nothing)",
                label .. "mail to this toon: the tooltip says so")
            section = world.Export("[Item Rules]", nil, 0, 6)
            Check(section:find("The Rule On This Toon: recipient", 1, true) ~= nil and
                section:find("This Copy Is Kept: true", 1, true) ~= nil,
                label .. "mail to this toon: and the export (" .. section .. ")")
            -- A toon the realm's records do not have: nothing is mailed to it.
            world.keep:SetRule(SILK, "mail", "Ghost")
            status, result = world.At(0, 6)
            Check(status ~= "send", label .. "mail to an unknown toon: the silk is kept (" .. tostring(status) .. ")")
            Equal(world.Tooltip(SILK, 0, 6), "(unknown) Ghost => (pin)",
                label .. "mail to an unknown toon: the tooltip says why")
            Equal(RowColour(), GRAY, label .. "mail to an unknown toon: in gray")
            -- A toon forgotten on the Toons page: its rule stays on the list and keeps the
            -- item, and is a mail again once a saved table has a record of the toon, which
            -- one has as soon as the toon is played.
            world.keep:SetRule(MAJOR, "mail", "Mira")
            local realmKey = world.env.CaerdonAPI:GetRealmKey()
            local held = {}
            for _, tableName in ipairs(world.env.CaerdonAPI:GetToonTables()) do
                local saved = world.env[tableName]
                if type(saved) == "table" and type(saved[realmKey]) == "table" then
                    held[tableName] = saved[realmKey].Mira
                end
            end
            Check(world.env.CaerdonToons:Forget("Mira") > 0, label .. "forgotten toon: its records are gone")
            status, result = world.At(0, 1)
            Check(status ~= "send", label .. "forgotten toon: the potion is kept (" .. tostring(status) .. ")")
            Equal(tostring(world.env.CaerdonItemRulesData.items[MAJOR].toon), "Mira", label .. "forgotten toon: its rule is still on the list")
            Equal(world.Tooltip(MAJOR, 0, 1), "(unknown) Mira => (pin)", label .. "forgotten toon: the tooltip says why")
            for tableName, record in pairs(held) do
                world.env[tableName][realmKey].Mira = record
            end
            -- The records come back in a later session (the toon was played between), which
            -- starts with nothing read: what the modules keep for a session is dropped here.
            world.env.CaerdonIngredients:OnToonsChanged()
            world.Refresh()
            status, result = world.At(0, 1)
            Equal(status, "send", label .. "forgotten toon: with a record again, the potion is one to send again")
            Equal(result.sendTo, "Mira", label .. "forgotten toon: to the same toon")
            world.keep:Remove(MAJOR)
            -- A rule of another realm does nothing here: the silk is judged as usual.
            world.env.CaerdonItemRulesData.items[SILK] = { name = "Camp Silk", rule = "mail", toon = "Mira", realm = "Otherrealm" }
            world.Refresh()
            status, result = world.At(0, 6)
            Equal(status, "send", label .. "another realm's rule: the silk is one to send as before")
            Equal(result.spareRule, "ingredientForToon", label .. "another realm's rule: by the ingredients' rule")
            Equal(world.Tooltip(SILK, 0, 6), "(mail) Mira => Tailoring 80", label .. "another realm's rule: and its tooltip has no row of the rule")
            section = world.Export("[Item Rules]", nil, 0, 6)
            Check(section:find("The Rule On This Toon: elsewhere", 1, true) ~= nil and
                section:find("This Copy Is Kept: false", 1, true) ~= nil,
                label .. "another realm's rule: the export says so (" .. section .. ")")
            world.keep:Remove(SILK)
            -- A bound copy cannot be mailed: it is kept, and a copy that is not bound goes.
            world.keep:SetRule(FISH, "mail", "Mira")
            status, result = world.At(0, 9)
            -- A bound copy is not the rule's: it is what it would be with no rule, here junk
            -- to sell, by the rule that makes it so.
            Equal(status, fishPlain, label .. "mail: a bound copy is as it was with no rule")
            Equal(status, "sellable", label .. "mail: which is one to sell")
            Equal(result.spareRule, "junk", label .. "mail: by the rule for junk")
            Equal(result.keptFrom, nil, label .. "mail: and nothing is held back for it")
            Equal(world.Tooltip(FISH, 0, 9), "(mail) Mira => bound (pin)",
                label .. "mail: its tooltip has the rule's row, with why it does not reach the copy")
            Equal(RowColour(), GRAY, label .. "mail: in gray")
            section = world.Export("[Item Rules]", nil, 0, 9)
            Check(section:find("This Copy Goes The Rule's Way: no: it is bound, and no mail takes it", 1, true) ~= nil,
                label .. "mail: and so does the export (" .. section .. ")")
            Equal((world.ByLink(FISH)), "send", label .. "mail: a copy that is not bound is one to send")
            world.keep:Remove(FISH)

            -- To mail, all but twenty: the pile of twenty stays, the pile of twelve goes; and
            -- when the bags change, the piles that stay are chosen again.
            world.keep:SetRule(ORE, "mail", "Mira")
            world.keep:Set(ORE, 20)
            Equal(world.lastDetail, "item 970101 to mail to Mira, all but 20", label .. "mail but 20: the refresh says how many stay")
            Equal(world.env.CaerdonItemRulesData.items[ORE].toon, "Mira", label .. "mail but 20: the amount leaves the rule's toon")
            status = (world.At(0, 4))
            Check(status ~= "send" and status ~= "auction" and status ~= "auctionGoods",
                label .. "mail but 20: the pile of twenty stays, and is not for sale (" .. tostring(status) .. ")")
            status, result = world.At(0, 5)
            Equal(status, "send", label .. "mail but 20: the pile of twelve goes")
            Equal(result.spareRule, "itemRuleMail", label .. "mail but 20: by the player's rule")
            Equal(world.Tooltip(ORE, 0, 4), "(pin) Keep => 1 stack (20)",
                label .. "mail but 20: the kept pile's tooltip")
            Equal(world.Tooltip(ORE, 0, 5), "(mail) Mira => All but 1 stack (20) (pin)",
                label .. "mail but 20: the tooltip of the pile that goes")
            before = world.KeepRefreshes()
            world.slots[0][4] = { ORE, 5 }
            world.slots[0][10] = { ORE, 20 }
            world.BagsChanged()
            Equal(world.KeepRefreshes(), before + 1, label .. "mail but 20: a change in the bags that moves the piles refreshes")
            Equal((world.At(0, 4)), "send", label .. "mail but 20: the pile that shrank goes")
            Check((world.At(0, 10)) ~= "send", label .. "mail but 20: and the new pile of twenty stays")
            -- Fewer in the bags than are to stay: every pile does.
            world.slots[0][10] = nil
            world.BagsChanged()
            Check((world.At(0, 4)) ~= "send" and (world.At(0, 5)) ~= "send",
                label .. "mail but 20: with seventeen in the bags none goes")
            -- On the toon the mail is for, no pile is told apart: all of it is kept.
            world.keep:SetRule(ORE, "mail", "Zzyxa")
            Equal(world.keep:KeyPart(ORE, 0, 5), nil, label .. "mail to this toon: no pile has the mark of an amount")
            Check((world.At(0, 4)) ~= "send", label .. "mail to this toon: every pile is kept")
            world.keep:Remove(ORE)
            Equal(next(world.env.CaerdonItemRulesData.items), nil, label .. "the list is empty again")
            world.NoErrors(label .. "rules: ")
        end

        ------------------------------------------------------------------------------------
        -- The key, and the list on the settings page
        ------------------------------------------------------------------------------------
        do
            local world = World(flavor, { [0] = { { MAJOR, 5 }, { SUPERIOR, 5 }, { SUPERIOR, 3 }, { WOOL, 20 },
                { RELIC, 1, bound = true }, { TOY, 1, bound = true }, { TOY, 1 } } },
                { page = true, keep = { items = { [WOOL] = { name = "Wool Bandage" }, [ORE] = { name = "Test Ore", amount = 30 },
                    [999999] = "not an entry" } } })
            Equal(world.config.Tooltip.ShowItemRule, true, label .. "page: the tooltip row is on by default")
            Check(world.list ~= nil and world.page ~= nil, label .. "page: the item rules have a page of their own with the list")
            Check(world.env.CaerdonWardrobeshowItemRule ~= nil, label .. "page: and the tooltip row's switch")
            -- The list is filled when the settings display the page, the first time too:
            -- they hand the page's frame to their own, show it and call its OnRefresh, and
            -- the frame was shown all along, so nothing on it is told that it is shown.
            Equal(#world.list.rows, 0, label .. "page: no row is made at login")
            world.page.frame:SetParent(world.env.CreateFrame("Frame"))
            world.page.frame.OnRefresh()
            Equal(world.list.rows[1] and world.list.rows[1].entry and world.list.rows[1].entry.name, "Test Ore",
                label .. "page: the settings displaying the page fill the list, the first time")
            Equal(world.list.empty:IsShown(), false, label .. "page: which then says nothing of being empty")
            world.page.frame:Hide()
            world.keep:Remove(ORE)
            world.page.frame.OnRefresh()
            Equal(world.list.rows[1].entry.name, "Test Ore", label .. "page: a page that is not the one displayed is left alone")
            world.page.frame:Show()
            world.keep:Set(ORE, 30)
            Equal(world.ListRows(), "Test Ore: Keep, 30 | Wool Bandage: Keep, All of it",
                label .. "page: a saved list by name, each with its rule and how much is kept")

            -- The key with the pointer on nothing, then on the potion.
            Equal(world.Press(nil), nil, label .. "key: with the pointer on no item no menu comes")
            Equal(world.menuItem, nil, label .. "key: and the key's answer is that none did")
            Equal(#world.messages, 0, label .. "key: and nothing is said")
            -- The game's tooltip shows no item, and the debug key's finder names one (a
            -- stand-in for it here: what it finds in a window is its own matter): by its ID, by
            -- a link, by a bag slot, by a copy's GUID. Each has its menu, is kept by it and
            -- taken off again.
            local RULES = "Keep | Sell or auction | Mail to Mira | Mail to Zzyxa (this toon)"
            local finder = world.env.CaerdonAPI.GetHoveredItemContext
            for _, case in ipairs({
                { "an ID", { itemID = MAJOR }, "Major Healing Potion", MAJOR },
                { "a link", { itemLink = world.game.Link(MAJOR) }, "Major Healing Potion", MAJOR },
                { "a bag slot", { bag = 0, slot = 3 }, "Superior Healing Potion", SUPERIOR },
                { "a copy's GUID", { guid = "Item-1-0-0000000" .. 1 }, "Major Healing Potion", MAJOR },
            }) do
                world.env.CaerdonAPI.GetHoveredItemContext = function() return case[2] end
                local refreshed = world.tooltipRefreshes
                Equal(world.Press(nil), "[" .. case[3] .. "] | " .. RULES,
                    label .. "key: an item found by " .. case[1] .. " has its menu: its name and the rules, none marked")
                Check(world.contextMenu.owner ~= nil and world.contextMenu.owner == world.env.UIParent,
                    label .. "key: " .. case[1] .. ": the menu is the screen's, at the pointer")
                Equal(world.menuItem, case[4], label .. "key: " .. case[1] .. ": and the key's answer is the item")
                Equal(world.keep:IsListed(case[4]), false, label .. "key: " .. case[1] .. ": the menu alone changes nothing")
                Equal(world.Pick("Keep"), true, label .. "key: " .. case[1] .. ": \"Keep\" is there to click")
                Equal(world.keep:IsListed(case[4]), true, label .. "key: " .. case[1] .. ": and the item is kept")
                Equal(world.messages[#world.messages], case[3] .. ": Keep", label .. "key: " .. case[1] .. ": said")
                Equal(world.tooltipRefreshes, refreshed, label .. "key: " .. case[1] .. ": the game's tooltip, which shows no item, is left")
                local menu = world.Press(nil)
                Check(menu:find("| *Keep | Sell or auction |", 1, true) ~= nil and menu:find("| -- | Set it back to the default", 1, true) ~= nil,
                    label .. "key: " .. case[1] .. ": pressed again, its rule is marked and there is a way off the list (" .. menu .. ")")
                Equal(world.Pick("Set it back to the default"), true, label .. "key: " .. case[1] .. ": which is there to click")
                Equal(world.keep:IsListed(case[4]), false, label .. "key: " .. case[1] .. ": and the item has no rule")
                Equal(world.messages[#world.messages], case[3] .. ": back to the default", label .. "key: " .. case[1] .. ": said too")
            end
            world.env.CaerdonAPI.GetHoveredItemContext = function() return { guid = "Item-1-0-000000099" } end
            Equal(world.Press(nil), nil, label .. "key: a copy that is no longer there has no menu")
            world.env.CaerdonAPI.GetHoveredItemContext = finder
            -- A game that has no such menu: nothing comes, and nothing fails.
            local openMenu = world.env.MenuUtil.CreateContextMenu
            world.env.MenuUtil.CreateContextMenu = nil
            Equal(world.Press(SUPERIOR), nil, label .. "key: a game with no menu at the pointer gives none")
            Equal(world.menuItem, nil, label .. "key: and the key's answer is that none came")
            world.env.MenuUtil.CreateContextMenu = openMenu
            world.messages = {}
            Equal((world.At(0, 2)), "sellable", label .. "key: before, the potion is one to sell")
            Equal(world.Press(SUPERIOR), "[Superior Healing Potion] | " .. RULES, label .. "key: on the potion, the menu")
            Equal(world.Pick("Keep"), true, label .. "key: \"Keep\" clicked")
            Equal(world.messages[#world.messages], "Superior Healing Potion: Keep", label .. "key: which the game says")
            Equal(world.tooltipRefreshes, 1, label .. "key: and the tooltip, which shows the potion, is filled again")
            Check((world.At(0, 2)) ~= "sellable", label .. "key: the potion is no longer one to sell")
            Equal(world.ListRows(), "Superior Healing Potion: Keep, All of it | Test Ore: Keep, 30 | Wool Bandage: Keep, All of it",
                label .. "page: the potion is on the list")

            -- The potion's amount: all of it and its stacks. Taking it off is no amount.
            Equal(world.Choices(1, "amount"), "*All of it | 1 stack (5) | 2 stacks (10) | 3 stacks (15) | 4 stacks (20) | 5 stacks (25)",
                label .. "page: a stackable item's amounts")
            world.menu[3].func()
            Equal(world.env.CaerdonItemRulesData.items[SUPERIOR].amount, 10, label .. "page: two stacks are saved in items")
            Equal(world.lastDetail, "item 3928 kept, 10", label .. "page: and the icons follow")
            Equal(world.ListRows(), "Superior Healing Potion: Keep, 2 stacks (10) | Test Ore: Keep, 30 | Wool Bandage: Keep, All of it",
                label .. "page: the row says it in stacks")
            Equal(world.Choices(1, "amount"), "All of it | 1 stack (5) | *2 stacks (10) | 3 stacks (15) | 4 stacks (20) | 5 stacks (25)",
                label .. "page: and the choice made is the one marked")
            -- An amount that is no number of stacks has a choice of its own.
            Equal(world.Choices(2, "amount"), "All of it | 1 stack (20) | 2 stacks (40) | 3 stacks (60) | 4 stacks (80) | 5 stacks (100) | *30",
                label .. "page: an amount that is no whole stacks is listed as it is")
            world.menu[1].func()
            Equal(world.env.CaerdonItemRulesData.items[ORE].amount, nil, label .. "page: all of it has no amount")

            -- What is to happen with the potion: keep, sell, or mail to a toon of the realm,
            -- this one among them. What each does is its hover text.
            Equal(world.Choices(1), "*Keep | Sell or auction | Mail to Mira | Mail to Zzyxa (this toon)",
                label .. "page: a row's rules, with the realm's toons")
            Check(world.menu[1].tooltip ~= nil and world.menu[2].tooltip ~= nil and world.menu[3].tooltip ~= nil and
                world.menu[4].tooltip ~= nil, label .. "page: every rule says what it does under the pointer")
            Check(world.Hover(world.menu[2].tooltip):find("Sell or auction | Always marked to sell", 1, true) ~= nil,
                label .. "page: to sell, with its name as the title (" .. world.Hover(world.menu[2].tooltip) .. ")")
            Check(world.Hover(world.menu[3].tooltip):find("Mira keeps it", 1, true) ~= nil,
                label .. "page: a mail, with who keeps it (" .. world.Hover(world.menu[3].tooltip) .. ")")
            world.menu[2].func()
            local saved = world.env.CaerdonItemRulesData.items[SUPERIOR]
            Equal(saved.rule, "sell", label .. "page: to sell is saved with the item")
            Equal(saved.amount, 10, label .. "page: and its amount stays")
            Equal(world.lastDetail, "item 3928 to sell, all but 10", label .. "page: and the icons follow")
            Equal(world.ListRows(), "Superior Healing Potion: Sell or auction, All but 2 stacks (10) | Test Ore: Keep, All of it | Wool Bandage: Keep, All of it",
                label .. "page: the row says what goes")
            Equal(world.Choices(1, "amount"), "All of it | All but 1 stack (5) | *All but 2 stacks (10) | All but 3 stacks (15) | All but 4 stacks (20) | All but 5 stacks (25)",
                label .. "page: and so do its amounts")
            Check(world.Hover(world.menu[2].tooltip):find("Every other pile goes", 1, true) ~= nil,
                label .. "page: an amount says what it does under the pointer (" .. world.Hover(world.menu[2].tooltip) .. ")")
            Equal(world.Choices(1), "Keep | *Sell or auction | Mail to Mira | Mail to Zzyxa (this toon)",
                label .. "page: the rule chosen is the one marked")
            world.menu[3].func()
            saved = world.env.CaerdonItemRulesData.items[SUPERIOR]
            Equal(saved.rule .. " " .. tostring(saved.toon) .. " " .. tostring(saved.realm), "mail Mira Farrealm",
                label .. "page: a mail is saved with its toon and the realm")
            Equal(world.lastDetail, "item 3928 to mail to Mira, all but 10", label .. "page: and the icons follow")
            Equal(world.ListRows(), "Superior Healing Potion: Mail to Mira, All but 2 stacks (10) | Test Ore: Keep, All of it | Wool Bandage: Keep, All of it",
                label .. "page: the row names the toon")
            Equal(world.Choices(1), "Keep | Sell or auction | *Mail to Mira | Mail to Zzyxa (this toon)",
                label .. "page: and its toon is the one marked")
            local before = world.KeepRefreshes()
            world.menu[3].func()
            Equal(world.KeepRefreshes(), before, label .. "page: the same choice again changes nothing")
            -- A mail of another realm, and one for a toon the realm's records do not have.
            world.env.CaerdonItemRulesData.items[SUPERIOR] = { name = "Superior Healing Potion", rule = "mail", toon = "Mira",
                realm = "Otherrealm" }
            world.env.CaerdonItemRulesData.items[WOOL] = { name = "Wool Bandage", rule = "mail", toon = "Ghost", realm = "Farrealm" }
            Equal(world.ListRows(), "Superior Healing Potion: Mail to Mira (another realm), All of it | Test Ore: Keep, All of it | Wool Bandage: Mail to Ghost (not a toon here), All of it",
                label .. "page: a mail that reaches no toon here says so")
            Equal(world.Choices(1), "Keep | Sell or auction | Mail to Mira | Mail to Zzyxa (this toon) | *Mail to Mira (another realm)",
                label .. "page: and is a choice of its own, which is the one marked")
            before = world.KeepRefreshes()
            world.menu[5].func()
            Equal(world.KeepRefreshes(), before, label .. "page: which changes nothing when clicked")
            Equal(world.Choices(3), "Keep | Sell or auction | Mail to Mira | Mail to Zzyxa (this toon) | *Mail to Ghost (not a toon here)",
                label .. "page: so is one for a toon that is not known")
            world.menu[1].func()
            Equal(world.env.CaerdonItemRulesData.items[WOOL].rule, nil, label .. "page: to keep is saved as no rule")
            Equal(world.env.CaerdonItemRulesData.items[WOOL].toon, nil, label .. "page: and no toon")
            Equal(world.lastDetail, "item 3530 kept, all of it", label .. "page: and the icons follow")
            world.env.CaerdonItemRulesData.items[SUPERIOR] = { name = "Superior Healing Potion", amount = 10 }
            world.keep:InvalidateCaches()

            -- A row shows the item's own tooltip under the pointer, and has the button that
            -- takes the item off the list.
            world.ListRows()
            local potionRow = world.list.rows[1]
            potionRow.item:GetScript("OnEnter")(potionRow.item)
            Equal(world.tooltipItem, SUPERIOR, label .. "page: a row shows its item's tooltip under the pointer")
            potionRow.item:GetScript("OnLeave")(potionRow.item)
            -- And lights the item's copies on the buttons the addon draws on, while the
            -- pointer is on it: the two piles of the potion, not the pile beside them, and
            -- not a button that is not on screen.
            local slots = {}
            for slot = 1, 4 do
                slots[slot] = world.SlotButton(0, slot)
            end
            potionRow.item:GetScript("OnEnter")(potionRow.item)
            Equal(tostring(world.Lit(slots[1])) .. " " .. tostring(world.Lit(slots[2])) .. " " .. tostring(world.Lit(slots[3])) ..
                " " .. tostring(world.Lit(slots[4])), "false true true false", label .. "light: the potion's two piles are lit, no other")
            potionRow.item:GetScript("OnLeave")(potionRow.item)
            Equal(world.Lit(slots[2]) or world.Lit(slots[3]), false, label .. "light: and not once the pointer has left")
            slots[3]:Hide()
            Equal(world.core:LightItem(SUPERIOR), 1, label .. "light: a button that is not on screen is not lit")
            Equal(world.core:LightItem(WOOL), 1, label .. "light: another item takes the light")
            Equal(tostring(world.Lit(slots[2])) .. " " .. tostring(world.Lit(slots[4])), "false true", label .. "light: one item at a time")
            Equal(world.core:LightItem(nil), 0, label .. "light: and none")
            Equal(world.Lit(slots[4]), false, label .. "light: puts it out")
            for slot = 1, 4 do
                world.core:ClearButton(slots[slot])
            end
            Equal(world.core:LightItem(SUPERIOR), 0, label .. "light: a button that was cleared shows no item to light")
            local remove = world.list.rows[3].remove
            Check(remove ~= nil and world.list.rows[1].remove ~= nil, label .. "page: every row has a button to take it off")
            -- Taken off at once, with no question; the line that says so has the way back,
            -- which puts the item on the list as it was, its amount with it.
            local undo = world.page.status.undo
            Equal(undo:IsShown(), false, label .. "undo: no button while nothing was taken off")
            world.list.rows[1].remove:GetScript("OnClick")(world.list.rows[1].remove)
            Equal(world.keep:IsListed(SUPERIOR), false, label .. "undo: the potion is off the list")
            Equal(world.page.status.text:GetText(), "Superior Healing Potion is off your list", label .. "undo: which the page says")
            Equal(undo:IsShown(), true, label .. "undo: with the button beside it")
            undo:GetScript("OnClick")(undo)
            Equal(world.env.CaerdonItemRulesData.items[SUPERIOR].amount, 10, label .. "undo: the button puts it back, its amount with it")
            Equal(world.lastDetail, "item 3928 kept, 10", label .. "undo: and the icons follow")
            Equal(world.page.status.text:GetText(), "Superior Healing Potion is back on your list", label .. "undo: which the page says")
            Equal(undo:IsShown(), false, label .. "undo: and the button is gone")
            Equal(world.list.lastAdded, SUPERIOR, label .. "undo: its row is the one marked")
            Equal(world.ListRows(), "Superior Healing Potion: Keep, 2 stacks (10) | Test Ore: Keep, All of it | Wool Bandage: Keep, All of it",
                label .. "undo: and the list is as it was")
            before = world.KeepRefreshes()
            undo:GetScript("OnClick")(undo)
            Equal(world.KeepRefreshes(), before, label .. "undo: pressed with nothing to take back, it does nothing")
            -- An item that has a rule again by the time the button is pressed keeps that one.
            remove:GetScript("OnClick")(remove)
            world.keep:SetRule(WOOL, "sell")
            undo:GetScript("OnClick")(undo)
            Equal(world.env.CaerdonItemRulesData.items[WOOL].rule, "sell", label .. "undo: a rule given since stays")
            Equal(world.page.status.text:GetText(), "", label .. "undo: and nothing is said")
            Equal(undo:IsShown(), false, label .. "undo: the button is gone then too")
            world.list.lastAdded = nil
            world.ListRows()
            remove:GetScript("OnClick")(remove)
            Equal(world.keep:IsListed(WOOL), false, label .. "page: the button takes the bandage off the list")
            Equal(world.lastDetail, "item 3530 has no rule any more", label .. "page: and the icons follow")
            Equal(undo:IsShown(), true, label .. "undo: offered for the bandage")
            Equal(world.ListRows(), "Superior Healing Potion: Keep, 2 stacks (10) | Test Ore: Keep, All of it",
                label .. "page: and its row is gone")

            -- An item's ID typed into the box, a link put into it, and what is no item.
            local box, add = world.page.itemBox, world.page.itemAdd
            local function Type(text)
                box:SetText(text)
                add:GetScript("OnClick")(add)
                return world.page.status.text:GetText()
            end
            Equal(Type(tostring(FISH)), "Wool Bandage is off your list", label .. "box: an item added is not spoken of: the removal's line stays")
            Equal(world.keep:IsListed(FISH), true, label .. "box: an ID puts the item on the list")
            Equal(undo:IsShown(), true, label .. "undo: and so does its button")
            Equal(box:GetText(), "", label .. "box: and the box is empty for the next")
            Equal(world.ListRows(), "Superior Healing Potion: Keep, 2 stacks (10) | Test Ore: Keep, All of it | Test Trophy Fish: Keep",
                label .. "box: an item that does not stack has a row with its rule alone")
            Equal(world.list.rows[3].amount:IsShown(), false, label .. "box: and no dropdown for an amount")
            Equal(world.list.rows[3].rule:IsShown(), true, label .. "box: beside the one for its rule")
            Equal(world.list.rows[1].amount:IsShown(), true, label .. "box: where a stackable item has both")
            Equal(world.list.rows[3].added:IsShown(), true, label .. "box: the row of the item added last is marked")
            Equal(world.list.rows[1].added:IsShown(), false, label .. "box: and no other")
            world.list.lastAdded = nil
            Equal(Type("  " .. FISH .. " "), "Test Trophy Fish is already on your list", label .. "box: an item that is on it is left")
            Equal(undo:IsShown(), false, label .. "undo: what is said next takes the button with it")
            Equal(world.keep:IsListed(WOOL), false, label .. "undo: and the bandage stays off")
            Equal(world.list.lastAdded, FISH, label .. "box: and its row is the one marked")
            Equal(box:GetText(), "  " .. FISH .. " ", label .. "box: and what was typed stays to be mended")
            Equal(Type(world.game.Link(TOY)), "", label .. "box: a link puts its item on the list, and the line about the fish is gone")
            Equal(world.keep:IsListed(TOY), true, label .. "box: the toy is on it")
            Equal(Type("item:" .. WOOL .. ":0:0"), "", label .. "box: an item string does")
            Equal(world.keep:IsListed(WOOL), true, label .. "box: the bandage is on it again")
            Equal(Type("424242"), "The game has no item 424242", label .. "box: an ID that is no item's is said")
            Equal(world.keep:IsListed(424242), false, label .. "box: and is not listed")
            Equal(Type("a potion"), "That names no item: an item's ID or a link of it does", label .. "box: text that names none is said")
            Equal(Type(""), "That names no item: an item's ID or a link of it does", label .. "box: so is an empty box")
            -- An item this toon can mail no copy of has its mails grayed, with why: the relic,
            -- whose one copy in the bags is bound. The toy has a copy that is not, and the
            -- potion's rule is not touched by it.
            local function RowOf(itemID)
                world.ListRows()
                for index, row in ipairs(world.list.rows) do
                    if row.entry and row.entry.itemID == itemID then
                        return index
                    end
                end
            end
            world.keep:Set(RELIC)
            Equal(world.Choices(RowOf(RELIC)), "*Keep | Sell or auction | (off) Mail to Mira | (off) Mail to Zzyxa (this toon)",
                label .. "bound: an item whose copies here are all bound cannot be chosen a mail for")
            Check(world.Hover(world.menu[3].tooltip):find("Your copies are soulbound", 1, true) ~= nil,
                label .. "bound: and says why under the pointer (" .. world.Hover(world.menu[3].tooltip) .. ")")
            Equal(world.Choices(RowOf(TOY)), "*Keep | Sell or auction | Mail to Mira | Mail to Zzyxa (this toon)",
                label .. "bound: one with a copy that is not bound can")
            Equal(world.Choices(RowOf(SUPERIOR)), "*Keep | Sell or auction | Mail to Mira | Mail to Zzyxa (this toon)",
                label .. "bound: and so can one with no bound copy")
            world.keep:Remove(RELIC)
            -- An item that binds when it is picked up: never, whatever the bags hold.
            ITEMS[WOOL].bindType = 1
            Equal(world.keep:GetMailBar(WOOL), "pickup", label .. "bound: an item that binds when picked up is never mailed")
            Check(world.Choices(RowOf(WOOL)):find("(off) Mail to Mira", 1, true) ~= nil and
                world.Hover(world.menu[3].tooltip):find("Binds when picked up", 1, true) ~= nil,
                label .. "bound: its mails are grayed, with that as the reason")
            ITEMS[WOOL].bindType = 0
            Equal(world.keep:GetMailBar(WOOL), nil, label .. "bound: the bandage is none")
            Equal(world.keep:GetMailBar(ORE), nil, label .. "bound: an item the bags do not hold may be another toon's to mail")
            -- A name has the colour of its item's quality.
            world.ListRows()
            local colours = {}
            for index, row in ipairs(world.list.rows) do
                rawset(row.name, "SetTextColor", function(_, r, g, b) colours[index] = r .. " " .. g .. " " .. b end)
            end
            world.ListRows()
            Equal(world.list.rows[3].entry.name, "Test Toy", label .. "page: the toy's row")
            Equal(colours[3], "0 0.44 0.87", label .. "page: a rare item's name is blue")
            Equal(colours[1], "1 1 1", label .. "page: a common one's is white")
            -- A link shift-clicked while the box has the keyboard, and while it has not.
            world.keep:Remove(TOY)
            world.env.ChatFrameUtil.InsertLink(world.game.Link(TOY))
            Equal(world.keep:IsListed(TOY), false, label .. "box: a link clicked while the box has not the keyboard is not its")
            world.boxFocus = true
            world.env.ChatFrameUtil.InsertLink(world.game.Link(TOY))
            Equal(world.keep:IsListed(TOY), true, label .. "box: one clicked while it has is added at once")
            Equal(world.list.lastAdded, TOY, label .. "box: and its row marked")
            world.boxFocus = nil

            -- An item dropped on the list, or on a row of it: added, and put back where it was
            -- picked up.
            world.keep:Remove(TOY)
            world.cursor = { "item", TOY }
            world.list:GetScript("OnReceiveDrag")(world.list)
            Equal(world.keep:IsListed(TOY), true, label .. "drop: an item dropped on the list is on it")
            Equal(world.cursor, nil, label .. "drop: and the pointer carries it no longer")
            Equal(world.list.lastAdded, TOY, label .. "drop: its row is the one marked")
            Equal(world.page.status.text:GetText(), "", label .. "drop: and nothing is said of it")
            Check(world.ListRows():find("Test Toy: Keep", 1, true) ~= nil, label .. "drop: and its row is there")
            world.keep:Remove(TOY)
            world.cursor = { "item", TOY }
            world.list.rows[1].item:GetScript("OnClick")(world.list.rows[1].item)
            Equal(world.keep:IsListed(TOY), true, label .. "drop: so is one dropped on a row")
            -- A pointer that carries something else is left alone.
            world.cursor = { "spell", 4042 }
            world.cursorCleared = 0
            world.list:GetScript("OnMouseUp")(world.list)
            Equal(world.cursorCleared, 0, label .. "drop: a spell on the pointer is not taken from it")
            Equal(world.page.status.text:GetText(), "", label .. "drop: and the page says nothing of it")
            Equal((world.keep:AddFromCursor()), "none", label .. "drop: the list itself takes no spell either")
            Equal(world.cursorCleared, 0, label .. "drop: and leaves it on the pointer")
            world.cursor = nil
            -- The list follows a change it did not make itself while the page is on screen.
            world.keep:Remove(TOY)
            Equal(#world.list.rows > 0 and world.list.rows[4].entry and world.list.rows[4].entry.name or nil, "Wool Bandage",
                label .. "page: the rows follow a change made elsewhere (the key)")
            world.keep:Remove(FISH)
            world.keep:Remove(WOOL)

            -- "Pick from my bags": the settings close, the window comes, the bags open on the
            -- next frame. It lists what is dropped on it and nothing else of the list.
            local window = world.picker
            world.settingsShown = true
            Equal(window:Open(), true, label .. "window: it opens from the page")
            Equal(world.settingsClose, true, label .. "window: the settings are closed, and not handed back to the game's menu")
            Equal(window.frame:IsShown(), true, label .. "window: and it is shown")
            Equal(world.bagsOpened, nil, label .. "window: the bags are not asked for within the click")
            world.client:Tick(2)
            Equal(world.bagsOpened, 1, label .. "window: but on the next frame")
            Equal(world.ListRows(), "Superior Healing Potion: Keep, 2 stacks (10) | Test Ore: Keep, All of it",
                label .. "window: the list has two items")
            Equal(world.ListRows(window.list), "", label .. "window: of which it shows none: nothing was dropped on it")
            Equal(window.list.empty:IsShown(), true, label .. "window: and it says what it is for")
            -- An item dropped on it goes on the list by the rule for new items, to keep at
            -- first, and is its row; one that is on the list is said, and its row marked.
            Equal(window.newRuleDropdown.shownText, "Keep", label .. "window: new items are kept at first")
            world.cursor = { "item", TOY }
            window.frame:GetScript("OnReceiveDrag")(window.frame)
            Equal(world.keep:IsListed(TOY), true, label .. "window: an item dropped on it is on the list")
            Equal(world.cursor, nil, label .. "window: and back in its slot")
            Equal(window.status.text:GetText(), "", label .. "window: of which it says nothing: the row is there")
            Equal(window.list.lastAdded, TOY, label .. "window: and its row is the one marked")
            Equal(world.ListRows(window.list), "Test Toy: Keep", label .. "window: the one row it has")
            Equal(window.list.empty:IsShown(), false, label .. "window: and no text in its place")
            window.list.lastAdded = nil
            world.cursor = { "item", TOY }
            window.list:GetScript("OnMouseUp")(window.list)
            Equal(window.status.text:GetText(), "Test Toy is already on your list", label .. "window: an item that is on the list is said")
            Equal(window.list.lastAdded, TOY, label .. "window: and its row marked")
            Equal(world.ListRows(window.list), "Test Toy: Keep", label .. "window: once")
            -- An item that had a rule before the window came is brought there by dropping it,
            -- as it is, and is the first row: the last dropped is the first.
            world.cursor = { "item", ORE }
            window.frame:GetScript("OnReceiveDrag")(window.frame)
            Equal(window.status.text:GetText(), "Test Ore is already on your list", label .. "window: an item with a rule from before is said")
            Equal(world.ListRows(window.list), "Test Ore: Keep, All of it | Test Toy: Keep", label .. "window: and is its first row, as it is")
            -- What new items are given: to sell, then to mail to a toon. A drop on a row counts.
            Equal(world.Menu(window.newRuleDropdown), "*Keep | Sell or auction | Mail to Mira | Mail to Zzyxa (this toon)",
                label .. "window: the rules for new items")
            world.menu[2].func()
            Equal(window.newRuleDropdown.shownText, "Sell or auction", label .. "window: to sell is what it shows")
            world.cursor = { "item", MAJOR }
            window.list.rows[1].item:GetScript("OnReceiveDrag")(window.list.rows[1].item)
            Equal(world.env.CaerdonItemRulesData.items[MAJOR].rule, "sell", label .. "window: an item dropped then is one to sell")
            Equal(world.lastDetail, "item 13446 to sell, all of it", label .. "window: in the one refresh")
            Equal(world.ListRows(window.list), "Major Healing Potion: Sell or auction, All of it | Test Ore: Keep, All of it | Test Toy: Keep",
                label .. "window: and its row says so")
            -- The toy again: it comes to the top and stays as it is, whatever new items get.
            world.cursor = { "item", TOY }
            window.frame:GetScript("OnReceiveDrag")(window.frame)
            Equal(world.ListRows(window.list), "Test Toy: Keep | Major Healing Potion: Sell or auction, All of it | Test Ore: Keep, All of it",
                label .. "window: an item dropped again is the first row, its rule as it was")
            world.Menu(window.newRuleDropdown)
            world.menu[3].func()
            world.cursor = { "item", FISH }
            window.frame:GetScript("OnMouseUp")(window.frame)
            saved = world.env.CaerdonItemRulesData.items[FISH]
            Equal(tostring(saved.rule) .. " " .. tostring(saved.toon), "mail Mira", label .. "window: with a toon chosen, a dropped item is its mail")
            Equal(world.ListRows(window.list), "Test Trophy Fish: Mail to Mira | Test Toy: Keep | Major Healing Potion: Sell or auction, All of it | Test Ore: Keep, All of it",
                label .. "window: the four that were dropped, the last first")
            Check(world.ListRows():find("Superior Healing Potion", 1, true) ~= nil and
                world.ListRows(window.list):find("Superior Healing Potion", 1, true) == nil,
                label .. "window: an item that was not dropped is on the page's list alone")
            -- With a toon chosen for new items, an item the toon can mail no copy of is not
            -- taken, and the line says why.
            world.cursor = { "item", RELIC }
            window.frame:GetScript("OnReceiveDrag")(window.frame)
            Equal(world.keep:IsListed(RELIC), false, label .. "bound: a bound relic dropped to be mailed is not put on the list")
            Equal(window.status.text:GetText(), "Test Relic is soulbound and can't be mailed", label .. "bound: and the line says why")
            Equal(world.cursor, nil, label .. "bound: it is back in its slot all the same")
            Check(world.ListRows(window.list):find("Test Relic", 1, true) == nil, label .. "bound: and has no row")
            -- A row in the window does all a row on the page does: the rule, the amount, the
            -- item's tooltip, the button.
            Equal(world.Choices(3, "rule", window.list), "Keep | *Sell or auction | Mail to Mira | Mail to Zzyxa (this toon)",
                label .. "window: a row's rules")
            Equal(world.Choices(3, "amount", window.list), "*All of it | All but 1 stack (5) | All but 2 stacks (10) | All but 3 stacks (15) | All but 4 stacks (20) | All but 5 stacks (25)",
                label .. "window: a row's amounts")
            world.menu[2].func()
            Equal(world.env.CaerdonItemRulesData.items[MAJOR].amount, 5, label .. "window: an amount chosen there is saved")
            Check(world.ListRows(window.list):find("Major Healing Potion: Sell or auction, All but 1 stack (5)", 1, true) ~= nil,
                label .. "window: and shown")
            window.list.rows[3].item:GetScript("OnEnter")(window.list.rows[3].item)
            Equal(world.tooltipItem, MAJOR, label .. "window: a row shows its item's tooltip under the pointer")
            -- The button takes the fish off, and the line's button puts it back with its toon.
            local back = window.status.undo
            Equal(window.list.rows[1].entry.name, "Test Trophy Fish", label .. "window: the fish's row")
            window.list.rows[1].remove:GetScript("OnClick")(window.list.rows[1].remove)
            Equal(world.keep:IsListed(FISH), false, label .. "window: its button takes the fish off the list")
            Equal(window.status.text:GetText(), "Test Trophy Fish is off your list", label .. "window: which it says")
            Equal(back:IsShown(), true, label .. "window: with the button that takes it back")
            Equal(window.list.rows[1].entry.name, "Test Toy", label .. "window: and its row is gone")
            back:GetScript("OnClick")(back)
            saved = world.env.CaerdonItemRulesData.items[FISH]
            Equal(tostring(saved and saved.rule) .. " " .. tostring(saved and saved.toon) .. " " .. tostring(saved and saved.realm),
                "mail Mira Farrealm", label .. "window: the button puts the fish back, to mail to its toon")
            Equal(world.lastDetail, "item 970301 to mail to Mira, all of it", label .. "window: and the icons follow")
            Equal(window.status.text:GetText(), "Test Trophy Fish is back on your list", label .. "window: which it says")
            Equal(back:IsShown(), false, label .. "window: the button is gone")
            Equal(window.list.rows[1].entry.name, "Test Trophy Fish", label .. "window: and the row is where it was")
            -- Taken off again, and something else dropped: the button goes with its line.
            window.list.rows[1].remove:GetScript("OnClick")(window.list.rows[1].remove)
            world.cursor = { "item", TOY }
            window.frame:GetScript("OnReceiveDrag")(window.frame)
            Equal(back:IsShown(), false, label .. "window: a drop takes the button of an earlier removal with it")
            Equal(world.keep:IsListed(FISH), false, label .. "window: and the fish stays off")
            world.cursor = { "money", 100 }
            window.frame:GetScript("OnMouseUp")(window.frame)
            Equal(world.cursor[1], "money", label .. "window: coins on the pointer are left there")
            Equal(window.status.text:GetText(), "Test Toy is already on your list", label .. "window: and it says nothing of them")
            world.cursor = nil
            -- To the page.
            window.back:GetScript("OnClick")(window.back)
            Equal(window.frame:IsShown(), false, label .. "window: its button hides it")
            Equal(world.openedCategory, world.categoryOf["Items"], label .. "window: and opens the settings on the Items page")
            -- The game's question keeps it away, and so does combat. Opened again it starts
            -- empty: nothing said, no row, and new items as they were chosen last.
            world.settingsShown, world.settingsAsk = true, true
            Equal(window:Open(), false, label .. "window: it waits while the game asks about settings that were not applied")
            Equal(window.frame:IsShown(), false, label .. "window: and is not shown")
            world.settingsShown, world.settingsAsk = false, nil
            world.inCombat = true
            Equal(window:Open(), false, label .. "window: nor does it open in combat")
            world.inCombat = nil
            Equal(window:Open(), true, label .. "window: with no settings open it opens as it is")
            Equal(window.status.text:GetText(), "", label .. "window: with nothing said yet")
            Equal(window.list.empty:IsShown(), true, label .. "window: and no row: what was dropped the last time is not its any more")
            Equal(world.ListRows(window.list), "", label .. "window: none at all")
            Equal(world.keep:IsListed(TOY), true, label .. "window: though those items keep their rules")
            Equal(window.newRuleDropdown.shownText, "Mail to Mira", label .. "window: new items are as they were chosen last")
            -- Asked for while it is on screen, it stays as it is.
            world.cursor = { "item", TOY }
            window.frame:GetScript("OnReceiveDrag")(window.frame)
            Equal(window:Open(), true, label .. "window: asked for again while it is shown")
            Equal(window.list.rows[1].entry and window.list.rows[1].entry.name, "Test Toy", label .. "window: its row stays")
            Equal(window.status.text:GetText(), "Test Toy is already on your list", label .. "window: and so does what it said")
            world.env.SlashCmdList["CAERDON"](" Keep ")
            world.client:Tick(2)
            Equal(world.bagsOpened, 4, label .. "window: /caerdon keep opens it with the bags")
            world.env.SlashCmdList["CAERDON"]("items")
            world.client:Tick(2)
            Equal(world.bagsOpened, 5, label .. "window: and so does /caerdon items")
            world.keep:Remove(TOY)
            world.keep:Remove(MAJOR)

            -- The key on an item that is to be sold: its rule is marked, its amount is a menu
            -- of its own, and "Keep" keeps it with the amount it had.
            world.keep:SetRule(SUPERIOR, "sell")
            Equal(world.Press(SUPERIOR), "[Superior Healing Potion] | Keep | *Sell or auction | Mail to Mira | Mail to Zzyxa (this toon) | " ..
                "Amount: All but 2 stacks (10) | > All of it | > All but 1 stack (5) | *> All but 2 stacks (10) | > All but 3 stacks (15) | " ..
                "> All but 4 stacks (20) | > All but 5 stacks (25) | -- | Set it back to the default",
                label .. "key: on an item to sell, the whole menu")
            Check(world.Hover(world.menu[3].tooltip):find("Sell or auction | Always marked to sell", 1, true) ~= nil,
                label .. "key: a rule says what it does under the pointer (" .. world.Hover(world.menu[3].tooltip) .. ")")
            Equal(world.Pick("Keep"), true, label .. "key: \"Keep\" clicked on it")
            Equal(world.env.CaerdonItemRulesData.items[SUPERIOR].rule, nil, label .. "key: its rule is to keep")
            Equal(world.env.CaerdonItemRulesData.items[SUPERIOR].amount, 10, label .. "key: and its amount stays")
            Equal(world.messages[#world.messages], "Superior Healing Potion: Keep, 2 stacks (10)", label .. "key: said with the amount")
            -- An amount from the menu.
            Check(world.Press(SUPERIOR):find("| Amount: 2 stacks (10) | > All of it | > 1 stack (5) | *> 2 stacks (10) |", 1, true) ~= nil,
                label .. "key: kept, the amounts are those of a kept item")
            Equal(world.Pick("> 1 stack (5)"), true, label .. "key: an amount clicked")
            Equal(world.env.CaerdonItemRulesData.items[SUPERIOR].amount, 5, label .. "key: is the item's amount")
            Equal(world.messages[#world.messages], "Superior Healing Potion: Keep, 1 stack (5)", label .. "key: and is said")
            -- A mail from the menu, for the potion and for an item that had no rule.
            world.Press(SUPERIOR)
            Equal(world.Pick("Mail to Mira"), true, label .. "key: a mail clicked")
            local chosen = world.env.CaerdonItemRulesData.items[SUPERIOR]
            Equal(tostring(chosen.rule) .. " " .. tostring(chosen.toon) .. " " .. tostring(chosen.amount), "mail Mira 5",
                label .. "key: the potion is to mail to that toon, its amount as it was")
            Equal(world.messages[#world.messages], "Superior Healing Potion: Mail to Mira, All but 1 stack (5)", label .. "key: said so")
            Check(world.Press(SUPERIOR):find("| *Mail to Mira |", 1, true) ~= nil, label .. "key: and marked the next time")
            Equal(world.keep:IsListed(MAJOR), false, label .. "key: an item with no rule")
            world.Press(MAJOR)
            Equal(world.Pick("Sell or auction"), true, label .. "key: given one to sell by the menu")
            Equal(world.env.CaerdonItemRulesData.items[MAJOR].rule, "sell", label .. "key: is on the list to sell")
            world.keep:Remove(MAJOR)
            -- The way off the list takes the potion off, amount and all.
            world.Press(SUPERIOR)
            Equal(world.Pick("Set it back to the default"), true, label .. "key: the way off the list clicked")
            Equal(world.keep:IsListed(SUPERIOR), false, label .. "key: the potion is off the list")
            Equal(world.messages[#world.messages], "Superior Healing Potion: back to the default",
                label .. "key: which the game says")
            Equal((world.At(0, 2)), "sellable", label .. "key: and it is one to sell again")
            world.keep:Remove(ORE)
            Equal(world.ListRows(), "", label .. "page: with no item the list has no rows")
            Equal(world.list.empty:IsShown(), true, label .. "page: and says so")
            world.NoErrors(label .. "page: ")
        end
    end
end
