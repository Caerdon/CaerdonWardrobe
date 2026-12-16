-- The mail list (CaerdonMailList.lua) and its window (CaerdonMailWindow.lua): what the toon
-- carries that has the mail icon, listed at a mailbox by the toon each pile goes to and
-- mailed on a click.
--
-- The list takes a pile whose verdict is "send" as the copy in its slot has it, and nothing
-- else. A rule picks one toon for a pile, the first of those it names, and the player can
-- give it to another of them; of a thing a toon learns once each toon gets one pile. A mail
-- goes only to a name the game lists among the account's characters, or to a toon the ledger
-- saw played lately where the game lists none of that name. A click mails a toon's piles,
-- twelve to a mail, each judged again right before it is picked up and each mail waited for;
-- a toon whose mail fails gets no more during the visit, and the others still get theirs.
-- Nothing is picked up or sent where no mailbox is open. What went stays listed for the
-- visit. Switched on, the mailing begins by itself as the mailbox opens: once a visit, only
-- to the toons the game lists, and never again to a toon such a mail failed for.
--
-- The game is hand-made: sell-list.lua's hunter of 54 with silk three other toons' recipes
-- take, a mage's tome two of them can learn, a potion and a fish. The mailbox is the
-- scenario's: a pile picked up is on the pointer, put into the unsent mail a moment later,
-- and a mail sent is answered a third of a second later as the test says: it goes, fails,
-- is refused for its name with a line and no event, is asked about, or nothing happens. The
-- timings follow the test addon's record of a Forever client (/cwtest mail: a mail answered
-- after about 0.35 s, a name refused after about 0.03 s with no event); a mail of several
-- piles was not seen in a client.
--
-- A mailbox opens with MAIL_SHOW and the interaction manager's word of it. It closes as a
-- WoW Forever client was seen to close one, with the interaction manager's word alone and no
-- MAIL_CLOSED, on "forever"; with both on "retail", which was not seen; and each way by itself
-- where the test says so.
--
-- Both flavors: on "forever" the toons have two names and the realm none, on "retail" one
-- name and a realm. The window is run as far as its logic goes: the frames are the harness's.
--
-- Real code: the addon's item side and core, features/Tooltip.lua, features/DebugFrame.lua,
-- config/Config.lua, ConfigPanel.lua and Icons.lua, Blizzard's base files from the mirror.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local ON_USE, LEARN_LINE, REQUIREMENT = 44, 38, 43
    local SILK, BOOK, MAJOR, FISH = 996007, 994001, 13446, 970301
    local BOOK_SPELL = 73001
    local ITEMS = {
        [SILK] = { name = "Camp Silk", quality = 1, level = 20, minLevel = 0, type = "Tradeskill", subType = "Cloth",
            stack = 20, equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = 10, classID = 7, subClassID = 5, bindType = 0,
            tooltip = {} },
        -- A mage's tome (learners.lua's): the hunter cannot learn it.
        [BOOK] = { name = "Tome of Test Ward", quality = 2, level = 30, minLevel = 12, type = "Recipe", subType = "Book",
            stack = 1, equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = 500, classID = 9, subClassID = 0, bindType = 0,
            tooltip = { { text = "Use: Teaches you something.", type = LEARN_LINE, spellID = BOOK_SPELL },
                { text = "Classes: Mage", type = REQUIREMENT, kind = "RaceClass", usable = false, r = 1, g = 0.125, b = 0.125 },
                { text = "Requires Level 12", type = REQUIREMENT, kind = "Level", usable = true } } },
        [MAJOR] = { name = "Major Healing Potion", quality = 1, level = 55, minLevel = 45, type = "Consumable",
            subType = "Potions", stack = 5, equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = 1000, classID = 0, subClassID = 1,
            bindType = 0, spell = { name = "Healing Potion", id = 17534 },
            tooltip = { { text = "Use: Restores 1,312 to 2,188 health.", type = ON_USE, r = 0, g = 1, b = 0, spellID = 17534 } } },
        [FISH] = { name = "Test Trophy Fish", quality = 1, level = 20, minLevel = 0, type = "Miscellaneous", subType = "Junk",
            stack = 1, equipLoc = "INVTYPE_HOLDABLE", price = 40, classID = 15, subClassID = 0, bindType = 0, tooltip = {} },
    }
    local BANK = 6
    local POSTAGE = 30
    local DAY = 24 * 60 * 60

    -- slots: [bag] = { [slot] = { id, count, locked = true, pickup = "nothing", attach = how the
    --   mail takes it } }, changed by the mailbox and by the test as it goes.
    -- options: page (the settings pages are loaded and built), config(saved) (changes the
    --   saved settings before they are loaded), mailFrame (the game's mail window is on
    --   screen), seen (toon -> days since the ledger saw it played; false for a toon it has
    --   no stamp of; every other toon was seen today), account (the names the game lists
    --   among the account's characters; the three other toons where nil), legacy (a first
    --   name with a record of the recipes filed under it alone, as from before two names).
    local function World(flavor, slots, options)
        options = options or {}
        local forever = flavor == "forever"
        local TOON = { name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER", race = "Dwarf",
            faction = "Alliance", level = 54 }
        local REALM = forever and "server 6928" or "Farrealm"
        local function Name(first)
            return forever and (first .. " Zzalt") or first
        end
        local OWN = forever and "Zzyxa Farname" or "Zzyxa"
        local world = { slots = slots, money = 5000, away = 0, calls = {}, sends = {}, attached = {}, answers = {},
            registrants = {}, retrieving = {}, open = false, Name = Name, OWN = OWN, REALM = REALM,
            account = options.account or { Name("Dorn"), Name("Mira"), Name("Vex") } }
        local game = H.StockGame(TOON, ITEMS)
        if forever then
            game:Set("UnitName", function() return TOON.name, "Farname" end)
            game:Set("GetRealmName", function() return "" end)
            game:Set("UnitGUID", function() return "Player-6928-0000ABCD" end)
        else
            game:Set("WOW_PROJECT_ID", 1)
            game:Set("GetBuildInfo", function() return "12.1.5", "70961", "Nov 1 2026", 120105 end)
            game:Set("GetNormalizedRealmName", function() return "Farrealm" end)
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
        game:Set("C_Container.GetContainerNumSlots", function(bag) return world.slots[bag] and 30 or 0 end)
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
        local stockHyperlink = game.names["C_TooltipInfo.GetHyperlink"]
        game:Set("C_TooltipInfo.GetHyperlink", function(link)
            local itemID = tonumber(tostring(link):match("item:(%d+)"))
            -- The client has no tooltip for it yet, where the test says so.
            if world.retrieving[itemID] then
                return { dataInstanceID = 7000 + itemID, lines = { { leftText = world.env.RETRIEVING_ITEM_INFO, type = 0 } } }
            end
            return stockHyperlink(link)
        end)
        local hyperlink = game.names["C_TooltipInfo.GetHyperlink"]
        game:Set("C_TooltipInfo.GetBagItem", function(bag, slot)
            local pile = Pile(bag, slot)
            return pile and hyperlink(game.Link(pile[1])) or nil
        end)
        game:Set("C_SpellBook.IsSpellKnown", function() return false end)
        game:Set("C_TradeSkillUI.GetRecipeInfo", function() return nil end)
        game:Set("C_Spell.GetSpellDescription", function(spellID)
            return spellID == 17534 and "Restores 1,312 to 2,188 health." or nil
        end)

        -- The mailbox. Every call is written down; one made while no mailbox is open is
        -- counted, and never to happen.
        local function Called(what)
            world.calls[#world.calls + 1] = what
            if not world.open then
                world.away = world.away + 1
            end
        end
        local function Words(pile)
            return ITEMS[pile[1]].name .. " x" .. pile[2]
        end
        -- What the pointer carries: the pile this code picked up, or what the test put there.
        game:Set("GetCursorInfo", function()
            if world.cursor then
                return "item", world.cursor.pile and world.cursor.pile[1] or 1
            end
        end)
        game:Set("CursorHasItem", function() return world.cursor ~= nil end)
        game:Set("ClearCursor", function()
            if world.cursor and world.cursor.pile then
                world.cursor.pile.locked = nil
                world.cleared = (world.cleared or 0) + 1
            end
            world.cursor = nil
        end)
        game:Set("C_Container.PickupContainerItem", function(bag, slot)
            local pile = Pile(bag, slot)
            Called("pickup " .. (pile and Words(pile) or "nothing"))
            if not pile or pile.locked or world.cursor then
                return
            end
            if pile.pickup == "refuse" then
                world.client:Fire("ADDON_ACTION_FORBIDDEN", "CaerdonWardrobe", "PickupContainerItem()")
            elseif pile.pickup == "another addon's" then
                world.client:Fire("ADDON_ACTION_FORBIDDEN", "SomeOtherAddon", "CastSpellByName()")
                pile.locked = true
                world.cursor = { pile = pile, bag = bag, slot = slot }
            elseif pile.pickup ~= "nothing" then
                pile.locked = true
                world.cursor = { pile = pile, bag = bag, slot = slot }
            end
        end)
        game:Set("ATTACHMENTS_MAX_SEND", options.attachments or 12)
        game:Set("HasSendMailItem", function(index) return world.attached[index] ~= nil end)
        game:Set("GetSendMailItem", function(index)
            local entry = world.attached[index]
            if entry then
                return ITEMS[entry.pile[1]].name, entry.pile[1], 134400, entry.pile[2]
            end
        end)
        game:Set("GetSendMailPrice", function()
            local count = 0
            for _ in pairs(world.attached) do
                count = count + 1
            end
            -- A client that names no price for a mail with nothing in it, where the test says so.
            if count == 0 and world.noPrice then
                return 0
            end
            return POSTAGE * math.max(1, count)
        end)
        game:Set("GetMoney", function() return world.money end)
        game:Set("ClickSendMailItemButton", function(index, clear)
            if clear then
                local entry = world.attached[index]
                Called("detach " .. (entry and Words(entry.pile) or "nothing"))
                if entry and not world.stuck then
                    entry.pile.locked = nil
                    world.attached[index] = nil
                end
                return
            end
            local held = world.cursor
            Called("attach " .. (held and held.pile and Words(held.pile) or "nothing") .. " at " .. tostring(index))
            if not (held and held.pile) or world.attached[index] then
                return
            end
            local how = held.pile.attach
            if how == "refuse" then
                -- It stays on the pointer, and the game says why.
                world.client:Fire("UI_ERROR_MESSAGE", 50, "You can't mail soulbound items.")
            elseif how ~= "nothing" then
                world.client.env.C_Timer.After(0.02, function()
                    if world.cursor == held and world.open then
                        world.cursor = nil
                        world.attached[index] = held
                        world.client:Fire("MAIL_SEND_INFO_UPDATE")
                        if how == "ask" then
                            world.client:Fire("MAIL_LOCK_SEND_ITEMS", index, game.Link(held.pile[1]))
                        end
                    end
                end)
            end
        end)
        -- The mail that is being written leaves: its piles are out of the bags, its postage paid.
        local function Leaves()
            local price = world.env.GetSendMailPrice()
            for index, entry in pairs(world.attached) do
                world.slots[entry.bag][entry.slot] = nil
                world.attached[index] = nil
            end
            world.money = world.money - price
            world.client:Fire("MAIL_SEND_SUCCESS")
            world.client:Fire("BAG_UPDATE_DELAYED")
        end
        -- Whether a mail command of the toon's is under way (world.pending).
        game:Set("C_Mail.IsCommandPending", function() return world.pending == true end)
        game:Set("SendMail", function(recipient, subject, body)
            local piles = {}
            for index = 1, 12 do
                if world.attached[index] then
                    piles[#piles + 1] = Words(world.attached[index].pile)
                end
            end
            Called("send to " .. tostring(recipient))
            world.sends[#world.sends + 1] = { to = recipient, subject = subject, body = body, piles = piles }
            -- Sent while a mail command is under way: dropped, with no word of it (as the
            -- WoW Forever client did with the inbox of a mailbox that had just opened).
            if world.pending then
                world.dropped = (world.dropped or 0) + 1
                return
            end
            local how = world.answers[recipient] or world.answer or "send"
            local After = world.client.env.C_Timer.After
            if how == "send" then
                After(world.answerAfter or 0.35, function()
                    if world.open then
                        Leaves()
                    end
                end)
            elseif how == "fail" then
                After(0.3, function()
                    world.client:Fire("UI_ERROR_MESSAGE", 51, "Recipient is self-found and cannot receive mail.")
                    world.client:Fire("MAIL_FAILED")
                end)
            elseif how == "name" then
                After(0.03, function()
                    world.client:Fire("UI_ERROR_MESSAGE", 457, "Please enter a full character name.")
                end)
            elseif how == "confirm" then
                world.client:Fire("SECURE_TRANSFER_CONFIRM_SEND_MAIL")
                function world.Answer(yes)
                    world.Answer = nil
                    if yes then
                        Leaves()
                    else
                        world.client:Fire("SECURE_TRANSFER_CANCEL")
                    end
                end
            elseif how == "refuse" then
                world.client:Fire("ADDON_ACTION_FORBIDDEN", "CaerdonWardrobe", "SendMail()")
            end
            -- "nothing": no word of the mail.
        end)
        game:Set("GetSendMailMoney", function() return 0 end)
        -- The game's own word of being at a mailbox.
        game:Set("C_PlayerInteractionManager.IsInteractingWithNpcOfType", function(kind)
            return world.open and kind == world.env.Enum.PlayerInteractionType.MailInfo
        end)
        -- The account's characters as the game lists them for what was typed.
        game:Set("C_AutoComplete.GetAutoCompleteResults", function(text)
            world.asked = (world.asked or 0) + 1
            local results = {}
            for _, name in ipairs(world.account) do
                if name:lower():sub(1, #text) == text:lower() then
                    results[#results + 1] = { name = name, priority = 5 }
                end
            end
            return results
        end)

        game:Set("C_Bank.FetchPurchasedBankTabIDs", function(bankType) return bankType == 0 and { BANK } or {} end)
        game:Set("C_AddOns.GetAddOnInfo", function(name) return name, name, "", true, nil, "INSECURE" end)
        game:Set("PLAYER_FACTION_GROUP", { [0] = "Horde", [1] = "Alliance" })
        game:Set("TooltipDataProcessor.AddTooltipPostCall", function() end)
        game:Set("TooltipDataProcessor.AddTooltipPreCall", function() end)
        game:Set("TooltipDataProcessor.AddLinePreCall", function() end)
        game:Set("GetMouseFoci", function() return {} end)
        game:Set("UIErrorsFrame", { AddMessage = function() end })
        game:Set("GameTooltip", {
            IsShown = function() return false end,
            SetOwner = function() end, GetOwner = function() end, SetText = function() end, AddLine = function() end,
            SetBagItem = function(_, bag, slot) world.tooltipSlot = bag .. ":" .. slot end,
            SetHyperlink = function(_, link) world.tooltipLink = link end,
            Show = function() end, Hide = function() world.tooltipSlot, world.tooltipLink = nil, nil end,
        })
        game:Set("GameTooltip_SetTitle", function(_, text) world.hoverLines = { text } end)
        game:Set("GameTooltip_AddNormalLine", function(_, text) world.hoverLines[#world.hoverLines + 1] = text end)
        game:Set("UIDropDownMenu_CreateInfo", function() return {} end)
        game:Set("UIDropDownMenu_AddButton", function() end)
        game:Set("Settings.RegisterCanvasLayoutSubcategory", function()
            world.categories = (world.categories or 0) + 1
            local id = 100 + world.categories
            return { GetID = function() return id end }, {}
        end)
        game:Set("Settings.OpenToCategory", function(id) world.openedCategory = id end)
        game:Set("SettingsPanel", { IsShown = function() return false end, Close = function() end })
        game:Set("OpenAllBags", function() end)
        game:Set("UISpecialFrames", {})
        game:Set("InCombatLockdown", function() return world.inCombat == true end)
        game:Set("GetMoneyString", function(copper) return tostring(copper) .. "c" end)
        game:Set("ITEM_QUALITY_COLORS", { [1] = { r = 1, g = 1, b = 1 }, [2] = { r = 0.12, g = 1, b = 0 } })
        game:Set("ChatFrameUtil.InsertLink", function() return false end)
        game:Set("SettingsRegistrar.AddRegistrant", function(_, registrant)
            world.registrants[#world.registrants + 1] = registrant
        end)
        game:Set("PlaySound", function() end)
        game:Set("SOUNDKIT", { IG_MAINMENU_OPTION_CHECKBOX_ON = 856, IG_MAINMENU_OPTION_CHECKBOX_OFF = 857 })
        game:Set("StaticPopup_Show", function() return {} end)

        local client = H.Client.New({ flavor = flavor, provider = game })
        game.client = client
        world.client, world.env = client, client.env
        H.LoadBlizzardBase(client)
        -- A frame knows what the window asks of it, and a dropdown the function that makes
        -- its menu and the text its owner gives it.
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
                rawset(frame, "SetupMenu", function(self, generator) rawset(self, "generator", generator) end)
                rawset(frame, "OverrideText", function(self, text) rawset(self, "shownText", text) end)
            end
            return frame
        end)
        if options.mailFrame then
            world.mailFrame = client:NewFrame("Frame", "MailFrame")
            world.letter = client:NewFrame("Frame", "OpenMailFrame")
            client:SetFrameShown(world.letter, false)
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
        -- A requirement line's kind as this client's enum has it.
        local kinds = client.env.Enum.TooltipDataUsageRequirementType
        for _, item in pairs(ITEMS) do
            for _, line in ipairs(item.tooltip) do
                if line.kind then
                    line.requirementType = kinds[line.kind]
                end
            end
        end

        -- The other toons. Three tailors whose recipe takes the silk: Dorn and Mira would gain
        -- skill by it, Dorn the higher of the two; Vex is past it and keeps materials for
        -- every recipe it knows, so it merely counts. Mira and Vex said they can learn the tome.
        local function Tailor(rank)
            return { knownRecipes = {}, scannedProfessions = {}, tools = {}, recipes = {
                Tailoring = { skillLine = 197, rank = rank, maxRank = 150, line = "Tailoring", complete = true, build = "70938",
                    recipes = { [9101] = { name = "Camp Bag", learned = true, difficulty = 1, maxTrivialLevel = 120,
                        reagents = { [SILK] = 3 } } } } } }
        end
        local recipes = { globalRecipeNameToID = {}, [REALM] = {
            [Name("Mira")] = Tailor(80), [Name("Dorn")] = Tailor(100), [Name("Vex")] = Tailor(150) } }
        local ranks = { [REALM] = { [Name("Mira")] = { Tailoring = { skillLevel = 80 } },
            [Name("Dorn")] = { Tailoring = { skillLevel = 100 } }, [Name("Vex")] = { Tailoring = { skillLevel = 150 } } } }
        if options.legacy then
            recipes[REALM][options.legacy] = Tailor(110)
            ranks[REALM][options.legacy] = { Tailoring = { skillLevel = 110 } }
        end
        rawset(client.env, "CaerdonRecipeData", recipes)
        rawset(client.env, "CaerdonProfessionData", ranks)
        rawset(client.env, "CaerdonToonData", { [REALM] = { [Name("Vex")] = { keeps = { Tailoring = "known" } } } })
        rawset(client.env, "CaerdonLearnerData", { [REALM] = {
            [Name("Mira")] = { answers = { [BOOK] = "own" }, spells = {}, level = 30 },
            [Name("Vex")] = { answers = { [BOOK] = "own" }, spells = {}, level = 40 } } })
        -- When the ledger last saw each of them played.
        local now = client.env.time()
        local ledger = {}
        for _, first in ipairs({ "Dorn", "Mira", "Vex" }) do
            local days = options.seen and options.seen[first]
            if days == nil then
                days = 0
            end
            ledger[Name(first)] = { bags = {}, bank = {}, mail = {}, sent = {}, asked = {},
                seenAt = days and (now - days * DAY) or nil }
        end
        rawset(client.env, "CaerdonLedgerData", { [REALM] = ledger })

        client:Fire("ADDON_LOADED", "CaerdonWardrobe")
        client:Fire("VARIABLES_LOADED")
        client:Fire("PLAYER_LOGIN")
        client:Fire("PLAYER_ENTERING_WORLD", true, false)
        client:Tick(40)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "features/DebugFrame.lua", namespace)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "features/Tooltip.lua", namespace)
        Equal(#client.errors, 0, flavor .. ": no error reached the error handler at the start (" .. tostring(client.errors[1]) .. ")")
        world.namespace = namespace
        world.config, world.keep = client.env.CaerdonWardrobeConfig, client.env.CaerdonItemRules
        world.mail, world.window = client.env.CaerdonMailList, namespace.MailWindow
        local core = client.env.CaerdonWardrobe
        world.core = core
        if options.page then
            namespace.SettingsCategory = namespace.SettingsCategory or {}
            for _, registrant in ipairs(world.registrants) do
                registrant()
            end
        end

        function world.OpenMailbox()
            world.open = true
            client:Fire("MAIL_SHOW")
            client:Fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", client.env.Enum.PlayerInteractionType.MailInfo)
            client:Tick(3)
        end
        -- The mailbox closes: what the unsent mail holds is back in the bags. `by` is how the
        -- client says so: "word" (the interaction manager alone, as WoW Forever was seen to),
        -- "event" (MAIL_CLOSED alone), "both", "silent" (neither); the flavor's way where none
        -- is given.
        function world.CloseMailbox(by)
            by = by or (forever and "word" or "both")
            world.open = false
            for index, entry in pairs(world.attached) do
                entry.pile.locked = nil
                world.attached[index] = nil
            end
            if by == "word" or by == "both" then
                client:Fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", client.env.Enum.PlayerInteractionType.MailInfo)
            end
            if by == "event" or by == "both" then
                client:Fire("MAIL_CLOSED")
            end
            client:Tick(3)
        end
        function world.BagsChanged()
            client:Fire("BAG_UPDATE_DELAYED")
            client:Tick(3)
        end
        function world.Shown()
            return world.window.frame ~= nil and world.window.frame:IsShown() == true
        end
        -- The list as the module has it: "toon: pile, pile" a group, the name a mail goes to
        -- or why none does in brackets after the toon.
        function world.List()
            local groups = {}
            for _, group in ipairs(world.mail:GetState().groups) do
                local piles = {}
                for _, row in ipairs(group.rows) do
                    piles[#piles + 1] = ("%s%s x%d"):format(row.chosen and "+" or "", row.name, row.count)
                end
                local how = group.blocked and ("no: " .. group.blocked) or group.how
                if group.stopped then
                    how = how .. ", stopped: " .. group.stopped.reason
                end
                groups[#groups + 1] = ("%s [%s]: %s"):format(group.toon, how, table.concat(piles, ", "))
            end
            return table.concat(groups, " | ")
        end
        -- The window's lines as they are drawn, from the top down: a toon's "name: fact (Send)",
        -- a pile's "name [count]: why <the toon in its menu>", with "(sent)" after one that went.
        function world.Rows()
            local window = world.window
            local drawn = {}
            local function Top(frame)
                return (rawget(frame, "points") or {})[1][5]
            end
            for _, line in ipairs(window.headers or {}) do
                if line:IsShown() then
                    drawn[#drawn + 1] = { top = Top(line), text = ("%s: %s%s"):format(line.name:GetText(),
                        (line.fact:GetText():gsub("|A:common%-icon%-checkmark:%d+:%d+|a ", "(check) ")),
                        line.action:IsShown() and (line.action:IsEnabled() and " (Send)" or " (Send, off)") or "") }
                end
            end
            for _, pile in ipairs(window.rows or {}) do
                if pile:IsShown() then
                    local count = pile.count:GetText()
                    drawn[#drawn + 1] = { top = Top(pile), text = ("%s%s: %s%s%s"):format(pile.name:GetText(),
                        count ~= "" and (" [" .. count .. "]") or "", H.PlainRowIcons(pile.reason:GetText()),
                        pile.toon:IsShown() and (" <" .. tostring(rawget(pile.toon, "shownText")) .. ">") or "",
                        pile.done:IsShown() and " (sent)" or "") }
                end
            end
            table.sort(drawn, function(a, b) return a.top > b.top end)
            local lines = {}
            for index, line in ipairs(drawn) do
                lines[index] = line.text
            end
            return table.concat(lines, " | ")
        end
        -- What went during this visit, as the module has it: "toon: pile, pile" a toon.
        function world.Went()
            local toons = {}
            for _, went in ipairs(world.mail:GetState().sent) do
                local piles = {}
                for _, row in ipairs(went.rows) do
                    piles[#piles + 1] = ("%s x%d"):format(row.name, row.count)
                end
                toons[#toons + 1] = ("%s: %s"):format(went.toon, table.concat(piles, ", "))
            end
            return table.concat(toons, " | ")
        end
        -- The window's row of a pile that went, by its item: the first.
        function world.SentRow(itemID)
            for _, row in ipairs(world.window.rows or {}) do
                if row.entry and row:IsShown() and row.entry.sent and row.entry.itemID == itemID then
                    return row
                end
            end
        end
        -- The window's row of a pile, by its slot.
        function world.Row(bag, slot)
            for _, row in ipairs(world.window.rows or {}) do
                if row.entry and row:IsShown() and row.entry.bag == bag and row.entry.slot == slot then
                    return row
                end
            end
        end
        function world.HeaderOf(toon)
            for _, header in ipairs(world.window.headers or {}) do
                if header.group and header:IsShown() and header.group.toon == toon then
                    return header
                end
            end
        end
        -- A dropdown opened: its choices as text, the one that is marked with a star, and
        -- world.menu to click one of (func).
        function world.Menu(dropdown)
            world.menu = {}
            local root = {}
            function root:CreateRadio(text, isSelected, onSelect, data)
                world.menu[#world.menu + 1] = { text = text, value = data, checked = isSelected(data) and true or false,
                    func = function() onSelect(data) end }
                return {}
            end
            dropdown.generator(dropdown, root)
            local titles = {}
            for _, entry in ipairs(world.menu) do
                titles[#titles + 1] = (entry.checked and "*" or "") .. (entry.text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
            end
            return table.concat(titles, " | ")
        end
        function world.Click(button)
            button:GetScript("OnClick")(button)
        end
        function world.Printed()
            local lines = {}
            for _, line in ipairs(client.printed or {}) do
                lines[#lines + 1] = tostring(line)
            end
            return table.concat(lines, " // ")
        end
        function world.CloseWindow()
            client:SetFrameShown(world.window.frame, false)
            client:Tick(2)
        end
        -- Ticks until no mail is being sent.
        function world.UntilSent(seconds)
            return client:TickUntil(function() return not world.mail:IsSending() end, seconds or 30)
        end
        function world.Hover(frame)
            world.hoverLines = {}
            frame:GetScript("OnEnter")(frame)
            return table.concat(world.hoverLines, " | ")
        end
        function world.Foot()
            return world.window.status:GetText() or ""
        end
        function world.Notice()
            return world.window.notice:IsShown() and (world.window.noticeText:GetText() or "") or ""
        end
        -- The mails that were sent: "to name (subject): pile, pile".
        function world.Sent(from)
            local mails = {}
            for index = from or 1, #world.sends do
                local mail = world.sends[index]
                mails[#mails + 1] = ("to %s (%s): %s"):format(mail.to, mail.subject, table.concat(mail.piles, ", "))
            end
            return table.concat(mails, " | ")
        end
        local function Loaded(item)
            local loaded = false
            item:ContinueOnItemLoad(function() loaded = true end)
            client:TickUntil(function() return loaded end, 10)
            return item
        end
        function world.Item(bag, slot)
            return Loaded(client.env.CaerdonItem:CreateFromBagAndSlot(bag, slot))
        end
        function world.Verdict(bag, slot)
            local _, status, _, result = world.Item(bag, slot):GetCaerdonStatus(core:GetFeature("Bags"), { bag = bag, slot = slot })
            return status, result or {}
        end
        function world.Info(bag, slot)
            return world.Item(bag, slot):GetMailInfo()
        end
        -- The toons a copy's rule names, in their order: "toon (fact), toon".
        function world.Candidates(bag, slot)
            local names = {}
            for _, candidate in ipairs(world.Info(bag, slot).candidates or {}) do
                names[#names + 1] = candidate.fact and ("%s (%s)"):format(candidate.toon, candidate.fact) or candidate.toon
            end
            return table.concat(names, ", ")
        end
        function world.Export(bag, slot)
            local feature = core:GetFeature("DebugFrame")
            local payload = feature:BuildClipboardPayload(world.Item(bag, slot))
            local section, inside = {}, false
            for line in (payload .. "\n"):gmatch("(.-)\n") do
                if line == "[Mail List]" then
                    inside = true
                elseif inside and (line == "" or line:sub(1, 1) == "[") then
                    break
                elseif inside then
                    section[#section + 1] = (line:gsub("^%s+", ""))
                end
            end
            return table.concat(section, "; ")
        end
        -- The tooltip's rows that name toons, for a copy in a slot: "name => fact" a row.
        function world.TooltipToons(bag, slot)
            local lines = {}
            local tooltip = { AddDoubleLine = function(_, left, right) lines[#lines + 1] = H.PlainRowIcons(left) .. " => " .. tostring(right) end,
                AddLine = function(_, text) lines[#lines + 1] = H.PlainRowIcons(text) end,
                GetName = function() return "ScenarioTooltip" end }
            namespace.Tooltip:AddIngredientUsers(tooltip, world.Item(bag, slot))
            return table.concat(lines, " | ")
        end
        function world.NoErrors(label)
            Equal(#client.errors, 0, label .. "no error reached the error handler")
            for _, message in ipairs(client.errors) do
                print("        error: " .. tostring(message))
            end
        end
        return world
    end

    -- The bags most of the tests begin with.
    local function Bags()
        return { [0] = {
            { SILK, 20 },  -- 1: for Dorn, the highest rank a recipe gives skill
            { SILK, 5 },   -- 2: the same
            { BOOK, 1 },   -- 3: for Mira, who can learn it
            { BOOK, 1 },   -- 4: for Vex, who can too
            { BOOK, 1 },   -- 5: a third one, which nobody is left for
            { MAJOR, 5 },  -- 6: kept
            { FISH, 1 },   -- 7: to sell
        }, [BANK] = { { SILK, 20 } } }
    end

    for _, flavor in ipairs({ "forever", "retail" }) do
        local label = flavor .. ": "
        local forever = flavor == "forever"
        local function Name(first)
            return forever and (first .. " Zzalt") or first
        end
        local DORN, MIRA, VEX = Name("Dorn"), Name("Mira"), Name("Vex")
        local WHOLE = ("%s [client]: Camp Silk x20, Camp Silk x5 | %s [client]: Tome of Test Ward x1 | %s [client]: Tome of Test Ward x1")
            :format(DORN, MIRA, VEX)

        ------------------------------------------------------------------------------------
        -- What the list takes, and whom it is for
        ------------------------------------------------------------------------------------
        do
            local world = World(flavor, Bags())
            Equal(world.mail:GetState().open, false, label .. "list: no mailbox is open at the start")
            Equal(world.List(), "", label .. "list: and the list is empty")
            local builds = world.mail:GetDebugState().builds
            world.BagsChanged()
            world.core:RefreshItems("test")
            world.client:Tick(5)
            Equal(world.mail:GetDebugState().builds, builds, label .. "list: nothing is made of the bags away from a mailbox")
            Equal(world.Shown(), false, label .. "list: and no window is there")
            Equal(world.asked, nil, label .. "list: nor is the game asked for a name")

            world.OpenMailbox()
            Equal(world.List(), WHOLE, label .. "list: at a mailbox, the piles with the mail icon under the toon each goes to")
            local state = world.mail:GetState()
            Equal(state.sendable, 4, label .. "list: four piles would be sent")
            Equal(state.toons, 3, label .. "list: to three toons")
            Equal(state.waiting, 0, label .. "list: and no verdict is waited for")
            Equal(state.rows[1].rule, "ingredientForToon", label .. "list: a row has its rule's name")
            Equal(state.rows[1].ruleText, "Another toon's recipes take it", label .. "list: and its words")
            Equal(state.rows[1].number, 20, label .. "list: and a number, which is the pile's")
            Equal(state.rows[3].rule, "taughtForToon", label .. "list: the tome by the rule of what a toon learns")
            Equal(state.groups[1].mails, 1, label .. "list: a toon's piles fit one mail")

            -- Each copy, asked of the item.
            local info = world.Info(0, 1)
            Equal(info.listed, true, label .. "copy: silk for another toon is one the list sends")
            Equal(info.count, 20, label .. "copy: the whole pile")
            Equal(world.Candidates(0, 1), ("%s (Tailoring 100), %s (Tailoring 80), %s (Tailoring 150)"):format(DORN, MIRA, VEX),
                label .. "copy: its toons, those it gives skill first, the highest rank first, then one it merely counts for")
            Equal(world.TooltipToons(0, 1), ("(mail) %s => Tailoring 100 | (mail) %s => Tailoring 80 | (mail) %s => Tailoring 150, no skill")
                :format(DORN, MIRA, VEX), label .. "copy: the tooltip's rows are in the same order")
            Equal(world.Candidates(0, 3), MIRA .. ", " .. VEX, label .. "copy: the tome's toons are the two that can learn it")
            info = world.Info(0, 6)
            Equal(info.listed, false, label .. "copy: a potion that is kept is not")
            Equal(info.why, "status", label .. "copy: it has no mail icon")
            info = world.Info(0, 7)
            Equal(info.status, "sellable", label .. "copy: nor is a fish to sell")
            Equal(world.Info(BANK, 1), nil, label .. "copy: a pile in the bank is none of the list's")
            Equal(world.env.CaerdonItem:CreateFromItemID(SILK):GetMailInfo(), nil, label .. "copy: nor is a copy that lies in no slot")
            -- A verdict as the module is handed it.
            local silk = world.Item(0, 1)
            info = world.mail:JudgeCopy(silk, 0, 1, false, "its tooltip")
            Equal(info.why, "waiting", label .. "copy: a verdict that is not made is waited for")
            Equal(info.waitsFor, "its tooltip", label .. "copy: and says for what")
            info = world.mail:JudgeCopy(silk, 0, 1, true, "readable", { spareRule = "ingredientForToon" })
            Equal(info.why, "status", label .. "copy: a copy that is something else where it lies is not the mail icon")
            info = world.mail:JudgeCopy(silk, 0, 1, true, "send", { spareRule = "itemRuleMail" })
            Equal(info.why, "noToon", label .. "copy: a rule that names no toon sends nothing")
            info = world.mail:JudgeCopy(silk, 0, 1, true, "send", { spareRule = "itemRuleMail", sendTo = MIRA })
            Check(info.listed and #info.candidates == 1 and info.candidates[1].toon == MIRA,
                label .. "copy: the player's rule names its one toon")

            -- A pile that is locked.
            world.slots[0][2].locked = true
            world.BagsChanged()
            Equal(world.List(), WHOLE:gsub(", Camp Silk x5", ""), label .. "list: a locked pile is left out")
            Equal(world.Info(0, 2).why, "locked", label .. "copy: for its lock")
            world.slots[0][2].locked = nil
            world.BagsChanged()
            Equal(world.List(), WHOLE, label .. "list: without the lock it is back")

            -- A verdict that is not made yet: waited for, and looked at again.
            world.retrieving[SILK] = true
            world.core:RefreshItems("test")
            world.client:Tick(3)
            Equal(world.mail:GetState().waiting, 2, label .. "waiting: piles whose tooltip the client has not are waited for")
            Equal(world.List(), ("%s [client]: Tome of Test Ward x1 | %s [client]: Tome of Test Ward x1"):format(MIRA, VEX),
                label .. "waiting: and are not on the list meanwhile")
            Equal(world.Info(0, 1).why, "waiting", label .. "waiting: the copy says so")
            world.retrieving[SILK] = nil
            world.client:Tick(15)
            Equal(world.List(), WHOLE, label .. "waiting: they are there once their verdict is")
            Equal(world.mail:GetState().waiting, 0, label .. "waiting: and nothing is waited for")

            -- Of a thing learned once each toon gets one pile; the third is left off.
            Equal(world.Info(0, 5).listed, true, label .. "one a toon: the third tome has the mail icon as the others")
            local copy = world.mail:GetCopyState(0, 5)
            Equal(copy and copy.left, "spare", label .. "one a toon: and is left off the list, the two toons having theirs")
            Equal(world.mail:GetCopyState(0, 3).toon, MIRA, label .. "one a toon: the first is the first toon's")
            Equal(world.mail:GetCopyState(0, 4).toon, VEX, label .. "one a toon: the second the second's")
            Equal(world.mail:GetCopyState(0, 6), nil, label .. "one a toon: a pile that is not one to send is neither")
            local section = world.Export(0, 5)
            Check(section:find("This Copy: one the list sends", 1, true) ~= nil and
                section:find("On The List As It Stands: left off: every toon that wants one gets another pile of it", 1, true) ~= nil,
                label .. "export: a pile left off (" .. section .. ")")
            section = world.Export(0, 1)
            Check(section:find("Opens By Itself At A Mailbox: true", 1, true) ~= nil and
                section:find("A Mailbox Is Open: true", 1, true) ~= nil and
                section:find("Piles On The List: 4 for 3 toons (4 would be sent, to 3 toons; 0 without a verdict yet; 1 left off as spare)", 1, true) ~= nil and
                section:find("One To Send By The Rule: ingredientForToon (Another toon's recipes take it)", 1, true) ~= nil and
                section:find(("The Toons Its Rule Names, The First First: %s (Tailoring 100), %s (Tailoring 80), %s (Tailoring 150)")
                    :format(DORN, MIRA, VEX), 1, true) ~= nil and
                section:find(("On The List As It Stands: for %s; mailed as \"%s\" (as the game lists the toon among the account's characters)")
                    :format(DORN, DORN), 1, true) ~= nil and
                section:find("Sent This Session: 0 piles in 0 mails", 1, true) ~= nil,
                label .. "export: a pile on the list (" .. section .. ")")
            section = world.Export(0, 7)
            Check(section:find("This Copy: not on the list: it has not the mail icon (its status is \"sellable\")", 1, true) ~= nil,
                label .. "export: a pile that is not (" .. section .. ")")
            section = world.Export(BANK, 1)
            Check(section:find("This Copy: not one for the list: it lies in no bag the toon carries", 1, true) ~= nil,
                label .. "export: a pile in the bank (" .. section .. ")")

            -- The player gives a pile to another of its toons: for as long as the mailbox is open.
            Equal(world.mail:SetToon(state.rows[2], world.OWN), false, label .. "choice: not to a toon the rule does not name")
            Equal(world.mail:SetToon(world.mail:GetState().rows[2], MIRA), true, label .. "choice: the smaller pile of silk goes to the second toon")
            Equal(world.List(), ("%s [client]: Camp Silk x20 | %s [client]: +Camp Silk x5, Tome of Test Ward x1 | %s [client]: Tome of Test Ward x1")
                :format(DORN, MIRA, VEX), label .. "choice: and is under that toon")
            world.BagsChanged()
            world.core:RefreshItems("test")
            world.client:Tick(5)
            Equal(world.mail:GetCopyState(0, 2).toon, MIRA, label .. "choice: it holds when the list is made again")
            Equal(world.mail:GetCopyState(0, 2).chosen, true, label .. "choice: and is known as the player's")
            -- The first tome to the second toon: the other tome goes to the first.
            Equal(world.mail:SetToon(world.mail:GetState().rows[3], VEX), true, label .. "choice: the first tome to the toon that had the second")
            Equal(world.mail:GetCopyState(0, 3).toon, VEX, label .. "choice: it is that toon's")
            Equal(world.mail:GetCopyState(0, 4).toon, MIRA, label .. "choice: and the second tome is the other's: one a toon still")
            Equal(world.mail:GetCopyState(0, 5).left, "spare", label .. "choice: with the third left off as before")
            -- Another pile in the slot is not the pile that was chosen for.
            world.slots[0][2] = { SILK, 7 }
            world.BagsChanged()
            Equal(world.mail:GetCopyState(0, 2).toon, DORN, label .. "choice: a pile of another count in the slot goes by its rule")
            world.CloseMailbox()
            Equal(world.List(), "", label .. "list: with the mailbox closed it is empty")
            world.OpenMailbox()
            Equal(world.mail:GetCopyState(0, 3).toon, MIRA, label .. "choice: at the next mailbox every pile goes by its rule again")

            -- The player's own rule for an item: its one toon, whatever the rule before.
            world.keep:SetRule(SILK, "mail", VEX)
            world.client:Tick(5)
            Equal(world.Candidates(0, 1), VEX, label .. "own rule: the silk's toon is the rule's alone")
            Equal(world.mail:GetCopyState(0, 1).toon, VEX, label .. "own rule: and it is listed under it")
            Equal(world.mail:GetState().groups[#world.mail:GetState().groups].rows[1].byRule, true,
                label .. "own rule: marked as the player's")
            world.keep:Remove(SILK)
            world.client:Tick(5)

            -- A refresh at a mailbox makes the list again; the mail icon switched off for one rule.
            world.config.Icon.ShowIngredientsForOtherToons = false
            world.core:RefreshItems("settings")
            world.client:Tick(5)
            Equal(world.List(), ("%s [client]: Tome of Test Ward x1 | %s [client]: Tome of Test Ward x1"):format(MIRA, VEX),
                label .. "refresh: a rule switched off takes its piles off the list")
            world.config.Icon.ShowIngredientsForOtherToons = true
            world.core:RefreshItems("settings")
            world.client:Tick(5)
            Equal(world.List(), WHOLE:gsub("x5", "x7"), label .. "refresh: and back on, puts them back")

            world.CloseMailbox()
            Equal(world.away, 0, label .. "list: nothing was picked up or sent away from a mailbox")
            Equal(#world.calls, 0, label .. "list: nor at one: no one clicked")
            world.NoErrors(label .. "list: ")
        end

        ------------------------------------------------------------------------------------
        -- The name a mail goes to
        ------------------------------------------------------------------------------------
        do
            -- The game's own spelling is the one used.
            local world = World(flavor, Bags(), { account = { Name("Dorn"):upper(), Name("Mira"), Name("Vex") } })
            world.OpenMailbox()
            local group = world.mail:GetState().groups[1]
            Equal(group.recipient, Name("Dorn"):upper(), label .. "name: a toon the game lists is mailed as the game names it")
            Equal(group.how, "client", label .. "name: and that is by the game's list")
            local asked = world.asked
            world.BagsChanged()
            world.BagsChanged()
            Equal(world.asked, asked, label .. "name: a name found is not asked for again while the mailbox is open")
            world.mail:Send(DORN)
            world.UntilSent()
            Equal(world.sends[1] and world.sends[1].to, Name("Dorn"):upper(), label .. "name: and that is the name its mail is sent to")
            world.CloseMailbox()
            -- The toon that is played has the ledger's stamp of today: the others go by it.
            local stamp = world.env.CaerdonLedger:GetSeenAt(world.OWN)
            Check(type(stamp) == "number" and math.abs(world.env.time() - stamp) < 600,
                label .. "name: the played toon is stamped as seen when its bags are read (" .. tostring(stamp) .. ")")
            Equal(world.env.CaerdonLedger:GetSeenAt("Nobody Here"), nil, label .. "name: a toon with no record has no stamp")

            -- The game lists none of that name: the ledger's stamp decides.
            world = World(flavor, Bags(), { account = { Name("Mira") }, seen = { Dorn = 3, Vex = 45 } })
            world.OpenMailbox()
            Equal(world.List(), ("%s [record]: Camp Silk x20, Camp Silk x5 | %s [client]: Tome of Test Ward x1 | %s [no: unseen]: Tome of Test Ward x1")
                :format(DORN, MIRA, VEX), label .. "name: a toon the game does not list goes by when it was last played")
            local state = world.mail:GetState()
            Equal(state.groups[1].recipient, DORN, label .. "name: one played three days ago is mailed by the name of its records")
            Equal(state.groups[3].recipient, nil, label .. "name: one played 45 days ago has no name a mail goes to")
            Equal(state.sendable, 3, label .. "name: its pile is listed and would not be sent")
            Equal(state.toons, 2, label .. "name: which leaves two toons")
            local section = world.Export(0, 4)
            Check(section:find(("On The List As It Stands: for %s; not sent: the game lists no character of this account by that name, and the addon has not seen the toon played lately")
                :format(VEX), 1, true) ~= nil, label .. "export: a toon not seen lately (" .. section .. ")")
            section = world.Export(0, 1)
            Check(section:find("the name its records have: the game lists none of that name, and it was played within 30 days", 1, true) ~= nil,
                label .. "export: a toon mailed by its record (" .. section .. ")")
            world.CloseMailbox()

            -- No stamp at all: a toon not played since the ledger keeps one.
            world = World(flavor, Bags(), { account = {}, seen = { Dorn = false } })
            world.OpenMailbox()
            Equal(world.mail:GetState().groups[1].blocked, "unseen", label .. "name: a toon with no stamp has none either")
            Equal(world.mail:GetState().groups[2].how, "record", label .. "name: beside one that was played today")
            world.CloseMailbox()

            if forever then
                -- The game lists a character of that first name, and it is another: the toon
                -- was renamed or is gone, however lately it was played.
                world = World(flavor, Bags(), { account = { "Dorn Otherly", MIRA, VEX } })
                world.OpenMailbox()
                Equal(world.mail:GetState().groups[1].blocked, "notListed",
                    label .. "name: a toon whose first name the game lists with another second name gets no mail")
                world.CloseMailbox()
                -- A record under the first name alone, from before both were kept.
                world = World(flavor, Bags(), { legacy = "Erle", account = { "Erle Zzalt", MIRA, VEX, DORN } })
                world.OpenMailbox()
                local erle = world.mail:GetState().groups[1]
                Equal(erle.toon, "Erle", label .. "name: a toon filed under its first name is the silk's (Tailoring 110)")
                Equal(erle.recipient, "Erle Zzalt", label .. "name: and is mailed as the one character the game lists by it")
                world.CloseMailbox()
                world = World(flavor, Bags(), { legacy = "Erle", account = { "Erle Zzalt", "Erle Zzother", MIRA, VEX, DORN } })
                world.OpenMailbox()
                Equal(world.mail:GetState().groups[1].blocked, "ambiguous", label .. "name: of two such characters neither is picked")
                world.CloseMailbox()
                world = World(flavor, Bags(), { legacy = "Erle", account = { MIRA, VEX, DORN } })
                world.OpenMailbox()
                Equal(world.mail:GetState().groups[1].blocked, "incomplete",
                    label .. "name: and with none listed a first name alone is no name, though the toon was seen")
                world.CloseMailbox()
            else
                -- A character of that name on another realm is not the toon.
                world = World(flavor, Bags(), { account = { "Dorn-Otherrealm", MIRA, VEX } })
                world.OpenMailbox()
                Equal(world.mail:GetState().groups[1].blocked, "notListed",
                    label .. "name: a character of that name on another realm is not the toon")
                world.CloseMailbox()
                world = World(flavor, Bags(), { account = { "Dorn-Farrealm", MIRA, VEX } })
                world.OpenMailbox()
                Equal(world.mail:GetState().groups[1].recipient, "Dorn-Farrealm",
                    label .. "name: one the game lists with this realm's name is")
                world.CloseMailbox()
            end
            -- The played toon is never mailed, whatever names it. No rule does today: the
            -- scenario puts it among the silk's toons itself.
            world = World(flavor, Bags())
            local mixin = world.env.CaerdonItemMixin
            local candidates = mixin.GetMailCandidates
            mixin.GetMailCandidates = function(self, rule, result)
                if rule == "ingredientForToon" then
                    return { { toon = world.OWN } }
                end
                return candidates(self, rule, result)
            end
            world.OpenMailbox()
            local groups = world.mail:GetState().groups
            Equal(groups[#groups].toon, world.OWN, label .. "name: piles a rule would send to the played toon are under it")
            Equal(groups[#groups].blocked, "self", label .. "name: and no mail goes to it")
            Equal(world.mail:Send(world.OWN), false, label .. "name: nor does a call for it send one")
            world.mail:Send()
            world.UntilSent()
            Equal(#world.sends, 2, label .. "name: the other toons' mails go")
            Equal(world.slots[0][1][2], 20, label .. "name: and its piles stay in the bags")
            world.CloseMailbox()
            world.NoErrors(label .. "name: ")
        end

        ------------------------------------------------------------------------------------
        -- The window
        ------------------------------------------------------------------------------------
        do
            local world = World(flavor, Bags(), { mailFrame = true, page = true })
            Equal(world.window.frame, nil, label .. "window: it is not made before a mailbox is met")
            world.OpenMailbox()
            Equal(world.Shown(), true, label .. "window: it opens with a mailbox where the list has a row")
            Equal(world.Rows(), ("%s: 2 piles (Send) | Camp Silk [20]: Another toon's recipes take it <%s> | " ..
                "Camp Silk [5]: Another toon's recipes take it <%s> | %s: 1 pile (Send) | " ..
                "Tome of Test Ward: Another toon can learn it <%s> | %s: 1 pile (Send) | Tome of Test Ward: Another toon can learn it <%s>")
                :format(DORN, DORN, DORN, MIRA, MIRA, VEX, VEX), label .. "window: a line a toon, a row a pile, the toon in the pile's menu")
            Equal(world.window.send:GetText(), "Send all", label .. "window: the button sends all")
            Equal(world.window.send:IsEnabled(), true, label .. "window: and can be clicked")
            Equal(world.window.amount:GetText(), "4 to 3 toons", label .. "window: beside it how much goes")
            Equal(world.window.empty:IsShown(), false, label .. "window: with rows there is no word in their place")
            local points = rawget(world.window.frame, "points")
            Check(points and points[1][2] == world.mailFrame, label .. "window: it stands beside the game's mail window")
            -- A letter that is read opens there: the window makes room, and comes back.
            world.client:SetFrameShown(world.letter, true)
            world.letter:GetScript("OnShow")(world.letter)
            points = rawget(world.window.frame, "points")
            Check(points and points[1][2] == world.letter, label .. "window: beside the letter while one is read")
            world.client:SetFrameShown(world.letter, false)
            world.letter:GetScript("OnHide")(world.letter)
            points = rawget(world.window.frame, "points")
            Check(points and points[1][2] == world.mailFrame, label .. "window: and beside the mail window again after")

            -- A pile's menu: the toons its rule names, the one it goes to marked.
            local row = world.Row(0, 2)
            Equal(world.Menu(row.toon), ("*%s  Tailoring 100 | %s  Tailoring 80 | %s  Tailoring 150"):format(DORN, MIRA, VEX),
                label .. "menu: the silk's toons with what the tooltip says of each")
            world.menu[2].func()
            Equal(world.mail:GetCopyState(0, 2).toon, MIRA, label .. "menu: picked, the pile is the other toon's")
            row = world.Row(0, 2)
            Equal(rawget(row.toon, "shownText"), MIRA, label .. "menu: and its row says so")
            Equal(world.Menu(row.toon):sub(1, #DORN + 2), DORN .. "  ", label .. "menu: with the menu's mark on that toon now")
            Check(world.Menu(row.toon):find("*" .. MIRA, 1, true) ~= nil, label .. "menu: the star is on the toon picked")
            world.menu[1].func()
            Equal(world.mail:GetCopyState(0, 2).toon, DORN, label .. "menu: and back")

            -- The pointer on a row: the slot's tooltip.
            row.item:GetScript("OnEnter")(row.item)
            Equal(world.tooltipSlot, "0:2", label .. "hover: a row shows its slot's tooltip")
            row.item:GetScript("OnLeave")(row.item)
            Equal(world.tooltipSlot, nil, label .. "hover: and takes it away")
            Check(world.Hover(world.HeaderOf(DORN).words):find("Mailed as " .. DORN, 1, true) ~= nil,
                label .. "hover: a toon's line says the name its mail goes to")

            -- "Keep" on a row: the item has the player's rule, and the line takes it back.
            world.Click(world.Row(0, 1).action)
            world.client:Tick(5)
            Equal(world.keep:IsListed(SILK), true, label .. "keep: the silk is on the player's list of item rules")
            Equal(world.List(), ("%s [client]: Tome of Test Ward x1 | %s [client]: Tome of Test Ward x1"):format(MIRA, VEX),
                label .. "keep: and neither pile of it is one to send")
            Equal(world.Notice(), "Camp Silk is kept", label .. "keep: the strip says so")
            Equal(world.window.noteButton:IsShown(), true, label .. "keep: with a button")
            world.Click(world.window.noteButton)
            world.client:Tick(5)
            Equal(world.keep:IsListed(SILK), false, label .. "undo: the rule is gone again")
            Equal(world.List(), (WHOLE:gsub("Camp Silk x5", "+Camp Silk x5")), label .. "undo: and the piles are back, the one the player gave a toon as given")
            Equal(world.Notice(), "", label .. "undo: the strip is gone")

            -- Closed by the player it stays away until the next mailbox.
            world.CloseWindow()
            Equal(world.Shown(), false, label .. "closed: the window is gone")
            world.BagsChanged()
            Equal(world.Shown(), false, label .. "closed: and does not come back with a change in the bags")
            Equal(world.namespace.MailWindow:Open(), true, label .. "closed: /caerdon mail opens it")
            Equal(world.Shown(), true, label .. "closed: and it is there")
            world.CloseWindow()
            world.CloseMailbox()
            world.OpenMailbox()
            Equal(world.Shown(), true, label .. "closed: at the next mailbox it opens by itself again")
            world.CloseMailbox()
            Equal(world.Shown(), false, label .. "window: it goes with the mailbox")
            Equal(world.namespace.MailWindow:Open(), false, label .. "window: /caerdon mail away from a mailbox opens nothing")
            Check(world.Printed():find("Open a mailbox first", 1, true) ~= nil, label .. "window: and says why")

            -- The settings: the page of the icons, at the mail icon's block.
            world.OpenMailbox()
            local icons = world.namespace.IconsPage
            Check(icons.anchors and icons.anchors.send ~= nil, label .. "settings: the page has a place for the mail icon's block")
            local scrolled = {}
            rawset(icons, "ScrollTo", function(_, name)
                scrolled[#scrolled + 1] = name
                return true
            end)
            world.Click(world.window.settings)
            world.client:Tick(8)
            Equal(world.openedCategory, icons.category:GetID(), label .. "settings: the button opens the page of the icons")
            Equal(table.concat(scrolled, ","), "send", label .. "settings: at the mail icon's block, once")
            -- A page that has no place on screen yet is tried once more.
            scrolled = {}
            rawset(icons, "ScrollTo", function(_, name)
                scrolled[#scrolled + 1] = name
                return #scrolled > 1
            end)
            world.Click(world.window.settings)
            world.client:Tick(8)
            Equal(table.concat(scrolled, ","), "send,send", label .. "settings: a second time where the page had no place yet")
            world.inCombat = true
            world.openedCategory = nil
            world.Click(world.window.settings)
            Equal(world.openedCategory, nil, label .. "settings: not in combat")
            world.inCombat = nil
            world.CloseMailbox()
            world.NoErrors(label .. "window: ")

            -- Switched off, the list does not open by itself, and can be opened by hand.
            world = World(flavor, Bags(), { config = function(config) config.Mail.ShowMailList = false end })
            world.OpenMailbox()
            Equal(world.Shown(), false, label .. "off: with the switch off no window comes")
            Equal(world.mail:GetDebugState().builds, 0, label .. "off: and no list is made")
            Equal(world.namespace.MailWindow:Open(), true, label .. "off: /caerdon mail opens it all the same")
            Equal(world.List(), WHOLE, label .. "off: with the list")
            world.CloseMailbox()
            -- Nothing to send: no window.
            world = World(flavor, { [0] = { { MAJOR, 5 }, { FISH, 1 } } })
            world.OpenMailbox()
            Equal(world.Shown(), false, label .. "empty: with nothing to mail no window comes")
            world.namespace.MailWindow:Open()
            Equal(world.window.empty:GetText(), "Nothing to mail.", label .. "empty: opened by hand it says so")
            Equal(world.window.send:IsEnabled(), false, label .. "empty: and its button is off")
            world.CloseMailbox()
            world.NoErrors(label .. "off: ")
        end

        ------------------------------------------------------------------------------------
        -- Where the window stands, and what the export says of the mailbox
        ------------------------------------------------------------------------------------
        do
            local world = World(flavor, Bags(), { mailFrame = true })
            world.OpenMailbox()
            Equal(world.config.Mail.WindowPlace, nil, label .. "place: a window that was not moved keeps no place")
            -- Dragged: where it was left is kept with the settings, and it is left there.
            local frame = world.window.frame
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", nil, "BOTTOMLEFT", 300, 500)
            frame:GetScript("OnDragStop")(frame)
            local kept = world.config.Mail.WindowPlace
            Equal(kept and table.concat(kept, " "), "TOPLEFT BOTTOMLEFT 300 500", label .. "place: where a drag left it is kept with the settings")
            world.CloseMailbox()
            Equal(world.Shown(), false, label .. "place: the window goes with the mailbox")
            world.OpenMailbox()
            Equal(world.Shown(), true, label .. "place: and is back with the next, moved or not")
            Equal(frame.points[1][4], 300, label .. "place: where the player left it")
            -- The same mailbox said to open twice is one; one said to close twice is closed once.
            world.client:Fire("MAIL_SHOW")
            world.client:Fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", world.env.Enum.PlayerInteractionType.MailInfo)
            world.client:Fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", world.env.Enum.PlayerInteractionType.Merchant)
            world.client:Tick(3)
            Equal(world.mail:GetDebugState().visit, 2, label .. "heard: a mailbox that opens while one is open is not another")
            local section = world.Export(0, 1)
            Check(section:find("A Mailbox Is Open: true by the events", 1, true) ~= nil and
                section:find("2 opened this session", 1, true) ~= nil and
                section:find("The List Is Kept Up: true (somebody wants it: true; a window shows it: true)", 1, true) ~= nil and
                section:find("The Window's Place: the player's, kept with the settings: TOPLEFT to the screen's BOTTOMLEFT, 300 / 500 (dragged this session)", 1, true) ~= nil and
                section:find("The Game's Mail Window: on screen", 1, true) ~= nil and
                section:find("A Letter That Is Read: hidden", 1, true) ~= nil,
                label .. "export: the mailbox, the window and its place (" .. section .. ")")
            local order = {}
            for what in section:gmatch("s ago: ([^;]+)") do
                order[#order + 1] = what
            end
            local twice = "the game's own word, not counted: a mailbox was open already"
            Equal(table.concat(order, " | "), "MAIL_SHOW: mailbox 1 | " .. twice .. " | a window shows the list | " ..
                "the game's own word: mailbox 1 closed | no window shows the list | " ..
                (forever and "" or "MAIL_CLOSED, not counted: none was open | ") ..
                "MAIL_SHOW: mailbox 2 | " .. twice .. " | a window shows the list | " ..
                "MAIL_SHOW, not counted: a mailbox was open already | " .. twice,
                label .. "export: what was heard of the mailbox, in its order")
            -- Closed by the player, and the mailbox after it: the export has both.
            world.CloseWindow()
            world.CloseMailbox("event")
            world.client:Fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", world.env.Enum.PlayerInteractionType.MailInfo)
            section = world.Export(0, 1)
            Check(section:find("the window was closed with mailbox 2 open: it stays away until the next", 1, true) ~= nil and
                section:find("MAIL_CLOSED: mailbox 2 closed", 1, true) ~= nil and
                section:find("the game's own word, not counted: none was open", 1, true) ~= nil and
                section:find("A Mailbox Is Open: false by the events, false by the game's own word", 1, true) ~= nil and
                section:find("The Window: hidden", 1, true) ~= nil,
                label .. "export: the window closed, the mailbox closed (" .. section .. ")")
            world.OpenMailbox()
            Equal(world.Shown(), true, label .. "heard: the window is back at the mailbox after one it was closed at")
            world.CloseMailbox()
            world.NoErrors(label .. "place: ")

            -- After a reload: the kept place, and no other, whatever opens beside it.
            world = World(flavor, Bags(), { mailFrame = true, config = function(config)
                config.Mail.WindowPlace = { "TOPLEFT", "BOTTOMLEFT", 300, 500 }
            end })
            world.OpenMailbox()
            local points = world.window.frame.points
            Equal(#points, 1, label .. "place: after a reload the window has one place")
            Check(points[1][1] == "TOPLEFT" and points[1][2] == world.env.UIParent and points[1][3] == "BOTTOMLEFT" and
                points[1][4] == 300 and points[1][5] == 500, label .. "place: the one the player gave it, and not beside the mailbox")
            world.client:SetFrameShown(world.letter, true)
            world.letter:GetScript("OnShow")(world.letter)
            Equal(world.window.frame.points[1][2], world.env.UIParent, label .. "place: a letter that is read does not move it")
            section = world.Export(0, 1)
            Check(section:find("The Window's Place: the player's, kept with the settings: TOPLEFT to the screen's BOTTOMLEFT, 300 / 500;", 1, true) ~= nil,
                label .. "export: a place kept from an earlier session (" .. section .. ")")
            world.CloseMailbox()
            world = World(flavor, Bags(), { mailFrame = true, config = function(config)
                config.Mail.WindowPlace = { "TOPLEFT", 300 }
            end })
            world.OpenMailbox()
            Equal(world.window.frame.points[1][2], world.mailFrame, label .. "place: a kept place that is none is not gone by")
            world.CloseMailbox()
            world = World(flavor, Bags())
            section = world.Export(0, 1)
            Check(section:find("The Window: not made yet", 1, true) ~= nil and
                section:find("The Window's Place: where the addon puts it", 1, true) ~= nil and
                section:find("Heard Of The Mailbox: nothing yet", 1, true) ~= nil,
                label .. "export: before any mailbox (" .. section .. ")")
            world.NoErrors(label .. "place: ")
        end

        ------------------------------------------------------------------------------------
        -- A mailbox that closes: by either word of it, and by neither
        ------------------------------------------------------------------------------------
        do
            -- Whichever word comes, the mailbox is closed once and the next one is another.
            for _, by in ipairs({ "word", "event", "both" }) do
                local how = label .. "closing (" .. by .. "): "
                local world = World(flavor, Bags())
                world.OpenMailbox()
                Equal(world.Shown(), true, how .. "the window comes with the mailbox")
                world.CloseMailbox(by)
                Equal(world.mail:GetState().open, false, how .. "the mailbox is closed")
                Equal(world.Shown(), false, how .. "and the window goes with it")
                Equal(world.List(), "", how .. "with its list")
                world.OpenMailbox()
                Equal(world.mail:GetDebugState().visit, 2, how .. "the next mailbox is another")
                Equal(world.Shown(), true, how .. "and the window is back")
                Equal(world.List(), WHOLE, how .. "with the list")
                -- Escape takes the window first and the mailbox after it: back at the next all the same.
                world.CloseWindow()
                world.CloseMailbox(by)
                world.OpenMailbox()
                Equal(world.Shown(), true, how .. "closed just before its mailbox, the window is back at the next")
                -- The mailbox closes under mails that are being sent.
                world.Click(world.window.send)
                world.client:TickUntil(function() return world.cursor ~= nil end, 5)
                world.CloseMailbox(by)
                Equal(world.mail:IsSending(), false, how .. "mails that are being sent end with the mailbox")
                Equal(world.mail:GetState().last.reason, "closed", how .. "and say so")
                Equal(world.cursor, nil, how .. "the pile on the pointer is back in its slot")
                local calls = #world.calls
                world.client:Tick(40)
                Equal(#world.calls, calls, how .. "and nothing more is picked up or sent")
                Equal(world.away, 0, how .. "nothing was done away from a mailbox")
                world.NoErrors(how)
            end

            -- No word at all of the mailbox closing: the game is asked before a mailing and at
            -- each of its steps, and says it is at none.
            local world = World(flavor, Bags())
            world.OpenMailbox()
            world.CloseMailbox("silent")
            Equal(world.mail:GetState().open, true, label .. "silent: a mailbox that closed with no word is taken to be open")
            local began, why = world.mail:Send()
            Check(began == false and why == "noMailbox", label .. "silent: a mailing asks the game first, and does not begin")
            Equal(world.mail:GetState().open, false, label .. "silent: the mailbox is closed from there on")
            Equal(world.Shown(), false, label .. "silent: and the window gone")
            Equal(#world.calls, 0, label .. "silent: nothing was picked up")
            world.OpenMailbox()
            Equal(world.Shown(), true, label .. "silent: the next mailbox is one")
            world.Click(world.window.send)
            world.client:TickUntil(function() return world.attached[1] ~= nil end, 5)
            Check(world.attached[1] ~= nil, label .. "silent: a pile is in the unsent mail")
            world.CloseMailbox("silent")
            local calls = #world.calls
            Equal(world.UntilSent(), true, label .. "silent: mails under way end when the game says it is at no mailbox")
            Equal(world.mail:GetState().last.reason, "closed", label .. "silent: as closed")
            Equal(#world.calls, calls, label .. "silent: with nothing picked up or sent after it")
            Equal(world.away, 0, label .. "silent: nothing was done away from a mailbox")
            local section = world.Export(0, 6)
            Check(section:find("asked at a step of the mailing: the game is at no mailbox: mailbox 2 closed", 1, true) ~= nil and
                section:find("asked before a mailing: the game is at no mailbox: mailbox 1 closed", 1, true) ~= nil,
                label .. "export: a mailbox closed by asking (" .. section .. ")")
            world.NoErrors(label .. "silent: ")
        end

        ------------------------------------------------------------------------------------
        -- The mailing
        ------------------------------------------------------------------------------------
        do
            local world = World(flavor, Bags())
            -- Away from a mailbox nothing begins.
            local began, why = world.mail:Send()
            Check(began == false and why == "noMailbox", label .. "send: away from a mailbox nothing begins")
            world.OpenMailbox()
            world.Click(world.window.send)
            Equal(world.mail:IsSending(), true, label .. "send: a click begins the mails")
            Equal(world.window.send:GetText(), "Stop", label .. "send: and the button stops them")
            Equal(world.HeaderOf(DORN).action:IsEnabled(), false, label .. "send: a toon's own button is off meanwhile")
            Equal(world.Row(0, 1).action:IsEnabled(), false, label .. "send: and so is a row's")
            Equal(world.UntilSent(), true, label .. "send: they end")
            Equal(world.Sent(), ("to %s (Camp Silk and 1 more): Camp Silk x20, Camp Silk x5 | to %s (Tome of Test Ward): Tome of Test Ward x1 | " ..
                "to %s (Tome of Test Ward): Tome of Test Ward x1"):format(DORN, MIRA, VEX),
                label .. "send: a mail a toon, with its piles, to the name the game lists")
            Equal(world.sends[1].body, "", label .. "send: with no letter")
            local last = world.mail:GetState().last
            Check(last.reason == "done" and last.sent == 4 and last.mails == 3 and last.skipped == 0 and #last.failed == 0,
                label .. "send: four piles in three mails")
            Equal(last.postage, 2 * POSTAGE + POSTAGE + POSTAGE, label .. "send: for the postage the game named")
            Equal(world.money, 5000 - 4 * POSTAGE, label .. "send: which the toon paid")
            Equal(world.slots[0][1], nil, label .. "send: the piles are out of the bags")
            Equal(world.slots[0][6][1], MAJOR, label .. "send: the potion is where it was")
            world.client:Tick(5)
            Equal(world.Foot(), ("Sent 4 in 3 mailings, postage %dc"):format(4 * POSTAGE), label .. "send: the foot's line says what went")
            Equal(world.Notice(), "", label .. "send: and there is nothing to notice")
            -- The ledger heard the mails: each toon has its tome, so the third is nobody's.
            Equal(world.env.CaerdonLedger:GetHeld(MIRA, BOOK).covered, true, label .. "send: the ledger has the tome on its way")
            Check(world.Verdict(0, 5) ~= "send", label .. "send: and the third tome is no longer one to send")
            Equal(world.List(), "", label .. "send: the list is empty")
            Equal(world.window.send:IsEnabled(), false, label .. "send: and its button is off")
            local section = world.Export(0, 6)
            Check(section:find(("Sent This Session: 4 piles in 3 mails, postage %dc; 0 mails failed, 0 piles were left out"):format(4 * POSTAGE), 1, true) ~= nil and
                section:find("The Last Mailing Of This Visit: done: 4 of 4 sent in 3 mails", 1, true) ~= nil,
                label .. "export: what was sent (" .. section .. ")")
            world.CloseMailbox()
            Equal(world.away, 0, label .. "send: nothing was done away from a mailbox")
            world.NoErrors(label .. "send: ")

            -- Twelve piles to a mail: fourteen for one toon are two mails.
            local slots = { [0] = {} }
            for _ = 1, 14 do
                slots[0][#slots[0] + 1] = { SILK, 2 }
            end
            world = World(flavor, slots)
            world.OpenMailbox()
            Equal(world.mail:GetState().groups[1].mails, 2, label .. "twelve: fourteen piles are two mails")
            Equal(world.HeaderOf(DORN).fact:GetText(), "14 piles, 2 mailings", label .. "twelve: the toon's line says so")
            world.Click(world.window.send)
            world.client:Tick(8)
            Check(world.Foot():find("Sending to " .. DORN, 1, true) ~= nil, label .. "twelve: the foot's line names the toon meanwhile (" .. world.Foot() .. ")")
            Equal(world.UntilSent(60), true, label .. "twelve: they end")
            Equal(#world.sends, 2, label .. "twelve: two mails were sent")
            Equal(#world.sends[1].piles, 12, label .. "twelve: the first with twelve piles")
            Equal(#world.sends[2].piles, 2, label .. "twelve: the second with the rest")
            Equal(world.sends[1].subject, "Camp Silk and 11 more", label .. "twelve: the subject counts them")
            Equal(world.sends[2].subject, "Camp Silk and 1 more", label .. "twelve: each mail its own")
            Equal(world.mail:GetState().last.postage, 14 * POSTAGE, label .. "twelve: the postage is every pile's")
            world.CloseMailbox()
            world.NoErrors(label .. "twelve: ")

            -- One toon's button: its piles alone.
            world = World(flavor, Bags())
            world.OpenMailbox()
            world.Click(world.HeaderOf(MIRA).action)
            Equal(world.UntilSent(), true, label .. "one toon: its mail ends")
            Equal(world.Sent(), ("to %s (Tome of Test Ward): Tome of Test Ward x1"):format(MIRA), label .. "one toon: only its pile went")
            world.client:Tick(5)
            -- The tome Mira has on its way is no longer hers: the next goes to Vex, the last to nobody.
            Equal(world.List(), ("%s [client]: Camp Silk x20, Camp Silk x5 | %s [client]: Tome of Test Ward x1"):format(DORN, VEX),
                label .. "one toon: the others' piles are still on the list")
            world.CloseMailbox()
            world.NoErrors(label .. "one toon: ")
        end

        ------------------------------------------------------------------------------------
        -- A mail that does not go
        ------------------------------------------------------------------------------------
        do
            -- The game says it failed: that toon gets no more, the others get theirs.
            local world = World(flavor, Bags())
            world.answers[DORN] = "fail"
            world.OpenMailbox()
            world.Click(world.window.send)
            Equal(world.UntilSent(), true, label .. "failed: the mails end")
            Equal(#world.sends, 3, label .. "failed: every toon's mail was tried")
            local last = world.mail:GetState().last
            Check(last.reason == "done" and last.sent == 2 and last.mails == 2 and #last.failed == 1 and last.failed[1].toon == DORN,
                label .. "failed: two went, one toon's did not")
            Equal(last.failed[1].text, "Recipient is self-found and cannot receive mail.", label .. "failed: with what the game said")
            Equal(last.leftAttached, false, label .. "failed: nothing is left in the unsent mail")
            Equal(world.slots[0][1].locked, nil, label .. "failed: its piles are back in the bags")
            Equal(world.slots[0][1][2], 20, label .. "failed: as they were")
            world.client:Tick(5)
            Equal(world.List(), ("%s [client, stopped: failed]: Camp Silk x20, Camp Silk x5"):format(DORN),
                label .. "failed: its piles stay on the list, the toon stopped")
            Equal(world.Rows():sub(1, #DORN + 50), (DORN .. ": Recipient is self-found and cannot receive mail."):sub(1, #DORN + 50),
                label .. "failed: the toon's line says what the game said, and has no button")
            Equal(world.HeaderOf(DORN).action:IsShown(), false, label .. "failed: no button to send to it")
            Check(world.Notice():find("Not sent to " .. DORN, 1, true) ~= nil, label .. "failed: the strip names the toon (" .. world.Notice() .. ")")
            Equal(world.Foot(), ("Sent 2 in 2 mailings, postage %dc"):format(2 * POSTAGE), label .. "failed: the foot has what went")
            Equal(world.window.send:IsEnabled(), false, label .. "failed: nothing is left that would be sent")
            local sends = #world.sends
            began = world.mail:Send()
            Equal(began, false, label .. "failed: a second click sends nothing to it")
            Equal(world.mail:Send(DORN), false, label .. "failed: nor does its own button's call")
            Equal(#world.sends, sends, label .. "failed: no mail was tried")
            local section = world.Export(0, 1)
            Check(section:find("stopped for this visit: failed (the game said: Recipient is self-found and cannot receive mail.)", 1, true) ~= nil and
                section:find("Toons No Mail Goes To: 0 with no name the game takes, 1 stopped after a mail that failed", 1, true) ~= nil,
                label .. "export: a toon stopped (" .. section .. ")")
            -- At the next mailbox it is tried again.
            world.CloseMailbox()
            world.answers[DORN] = nil
            world.OpenMailbox()
            Equal(world.List(), ("%s [client]: Camp Silk x20, Camp Silk x5"):format(DORN), label .. "failed: at the next mailbox the toon is not stopped")
            world.Click(world.window.send)
            world.UntilSent()
            Equal(world.slots[0][1], nil, label .. "failed: and its piles go")
            world.CloseMailbox()
            world.NoErrors(label .. "failed: ")

            -- The game refuses the name with a line and no event: the same, after a moment.
            world = World(flavor, Bags())
            world.answers[DORN] = "name"
            world.OpenMailbox()
            world.Click(world.window.send)
            Equal(world.UntilSent(), true, label .. "name refused: the mails end")
            last = world.mail:GetState().last
            Check(last.reason == "done" and last.sent == 2 and #last.failed == 1 and last.failed[1].reason == "said",
                label .. "name refused: the toon is stopped by what the game said, the others have theirs")
            Equal(last.failed[1].text, "Please enter a full character name.", label .. "name refused: with the line")
            Equal(world.slots[0][2].locked, nil, label .. "name refused: its piles are back in the bags")
            world.CloseMailbox()

            -- No word at all: the mails end there, and nothing more is sent.
            world = World(flavor, Bags())
            world.answers[DORN] = "nothing"
            world.OpenMailbox()
            world.Click(world.window.send)
            Equal(world.UntilSent(), true, label .. "no answer: the mails end")
            last = world.mail:GetState().last
            Equal(last.reason, "timeout", label .. "no answer: with the wait for the game")
            Equal(#world.sends, 1, label .. "no answer: and no other toon's mail was begun")
            Equal(last.leftAttached, false, label .. "no answer: the piles were taken back out of the mail")
            world.client:Tick(5)
            Equal(world.Notice(), "The game did not answer.", label .. "no answer: the strip says so")
            -- The export has the mailing step by step: what was sent, what the game said
            -- meanwhile and whether a mail command was under way.
            local traces = world.mail:GetDebugState().traces
            local trace = traces[#traces]
            local said = {}
            for _, step in ipairs(trace and trace.steps or {}) do
                said[#said + 1] = step.what
            end
            said = table.concat(said, " / ")
            Check(trace ~= nil and trace.reason == "timeout" and trace.automatic == false and trace.visit == world.mail:GetDebugState().visit,
                label .. "no answer: the mailing's record ends with the wait, at this mailbox, by a click")
            Check(said:find("^began by a click: %d+ piles for %d+ toons; no mail command under way") ~= nil,
                label .. "no answer: the record begins with the mailing: " .. said)
            Check(said:find("picked up from bag %d+ slot %d+, for mail slot 1 / on the pointer: into mail slot 1 / heard MAIL_SEND_INFO_UPDATE / in the unsent mail") ~= nil,
                label .. "no answer: then each pile into the mail: " .. said)
            Check(said:find("SendMail to " .. DORN .. ": %d+ piles, postage %d+c; no mail command under way", 1) ~= nil,
                label .. "no answer: the mail sent, with its postage: " .. said)
            Check(said:find("waiting for word of the mail: no mail command under way", 1, true) ~= nil,
                label .. "no answer: the wait for the game: " .. said)
            Check(said:find("no word of the mail for 8 s: no mail command under way; piles still in the unsent mail / this code's piles taken back out of the unsent mail", 1, true) ~= nil,
                label .. "no answer: then the end of the wait, with what the unsent mail held: " .. said)
            Check(said:find("ended: timeout$") ~= nil, label .. "no answer: and the end: " .. said)
            Check(said:find("heard MAIL_SEND_SUCCESS", 1, true) == nil and said:find("heard MAIL_FAILED", 1, true) == nil,
                label .. "no answer: no word of the mail is in it")
            world.CloseMailbox()

            -- A mail command under way as the mailbox opens (its inbox): the mail waits for it.
            local function Said(inWorld)
                local all = inWorld.mail:GetDebugState().traces
                local words = {}
                for _, step in ipairs(all[#all] and all[#all].steps or {}) do
                    words[#words + 1] = step.what
                end
                return table.concat(words, " / "), all
            end
            world = World(flavor, Bags())
            world.pending = true
            world.OpenMailbox()
            world.client.env.C_Timer.After(0.6, function() world.pending = false end)
            world.Click(world.window.send)
            Equal(world.UntilSent(), true, label .. "pending: the mails end")
            last = world.mail:GetState().last
            Equal(last.reason, "done", label .. "pending: every mail went once the command was done")
            Equal(world.dropped or 0, 0, label .. "pending: none was sent while it was under way")
            local saidNow, traces = Said(world)
            Check(saidNow:find("; a mail command under way / ", 1, true) ~= nil, label .. "pending: the record says a mail command was under way: " .. saidNow)
            Check(saidNow:find("waiting for the mail command under way / SendMail to [^;]+; no mail command under way") ~= nil,
                label .. "pending: and that the mail waited for it: " .. saidNow)
            Check(saidNow:find("heard MAIL_SEND_SUCCESS", 1, true) ~= nil and saidNow:find("went", 1, true) ~= nil,
                label .. "pending: and has the game's word of the mail: " .. saidNow)
            Check(#traces <= 4, label .. "pending: no more than four mailings are kept")
            world.CloseMailbox()

            -- A command that stays under way: nothing is sent, and the toon is not stopped.
            world = World(flavor, Bags())
            world.pending = true
            world.OpenMailbox()
            world.Click(world.window.send)
            Equal(world.UntilSent(), true, label .. "busy: the mails end")
            last = world.mail:GetState().last
            Equal(last.reason, "busy", label .. "busy: as busy")
            Equal(#world.sends, 0, label .. "busy: no mail was sent")
            Equal(last.leftAttached, false, label .. "busy: the piles were taken back out of the mail")
            Equal(#last.failed, 0, label .. "busy: and no toon is counted as one a mail failed for")
            world.client:Tick(5)
            Equal(world.Notice(), "The mailbox stayed busy.", label .. "busy: the strip says so")
            world.pending = false
            world.Click(world.window.send)
            Equal(world.UntilSent(), true, label .. "busy: a click later")
            Equal(world.mail:GetState().last.reason, "done", label .. "busy: sends them")
            world.CloseMailbox()
            -- With the piles stuck in the unsent mail the run says so.
            world = World(flavor, Bags())
            world.answers[DORN] = "fail"
            world.stuck = true
            world.OpenMailbox()
            world.Click(world.window.send)
            Equal(world.UntilSent(), true, label .. "stuck: the mails end")
            last = world.mail:GetState().last
            Equal(last.reason, "attached", label .. "stuck: with the unsent mail not empty")
            Equal(last.leftAttached, true, label .. "stuck: which the result says")
            Equal(#world.sends, 1, label .. "stuck: no other mail was begun on top of it")
            world.stuck = nil
            world.CloseMailbox()
            world.NoErrors(label .. "no answer: ")

            -- The game asks about the recipient: the mail is left alone until it is answered.
            world = World(flavor, Bags())
            world.answers[DORN] = "confirm"
            world.OpenMailbox()
            world.Click(world.window.send)
            world.client:Tick(200)
            Equal(world.mail:IsSending(), true, label .. "asked: ten seconds on the mails still wait for the answer")
            Equal(#world.sends, 1, label .. "asked: nothing else was sent")
            local calls = #world.calls
            world.Answer(true)
            Equal(world.UntilSent(), true, label .. "asked: answered with yes, they go on")
            last = world.mail:GetState().last
            Check(last.reason == "done" and last.sent == 4 and #last.failed == 0, label .. "asked: and every pile went")
            Check(#world.calls > calls, label .. "asked: the other toons' after it")
            world.CloseMailbox()
            world = World(flavor, Bags())
            world.answers[DORN] = "confirm"
            world.OpenMailbox()
            world.Click(world.window.send)
            world.client:Tick(20)
            world.Answer(false)
            Equal(world.UntilSent(), true, label .. "asked: answered with no, they go on")
            last = world.mail:GetState().last
            Check(last.sent == 2 and #last.failed == 1 and last.failed[1].reason == "cancelled",
                label .. "asked: without that toon, which is stopped")
            Equal(world.slots[0][1].locked, nil, label .. "asked: and its piles are back in the bags")
            world.client:Tick(5)
            Equal(world.HeaderOf(DORN).fact:GetText(), "Not confirmed", label .. "asked: its line says so")
            world.CloseMailbox()
            -- Not answered for a minute: the mails end, and the mail is left as it is.
            world = World(flavor, Bags())
            world.answers[DORN] = "confirm"
            world.OpenMailbox()
            world.Click(world.window.send)
            Equal(world.UntilSent(90), true, label .. "asked: not answered, the mails end after a minute")
            last = world.mail:GetState().last
            Equal(last.reason, "confirm", label .. "asked: with the game's question")
            Equal(last.leftAttached, true, label .. "asked: and the mail is left as it is")
            for _, call in ipairs(world.calls) do
                Check(call:sub(1, 6) ~= "detach", label .. "asked: nothing was taken out of it (" .. call .. ")")
            end
            world.CloseMailbox()
            world.NoErrors(label .. "asked: ")

            -- The client refuses a call of this addon's.
            world = World(flavor, Bags())
            world.answers[DORN] = "refuse"
            world.OpenMailbox()
            world.Click(world.window.send)
            Equal(world.UntilSent(), true, label .. "refused: the mails end")
            Equal(world.mail:GetState().last.reason, "refused", label .. "refused: with the client's refusal")
            Equal(#world.sends, 1, label .. "refused: and nothing more is tried")
            world.client:Tick(5)
            Equal(world.Notice(), "The game refused the mailing.", label .. "refused: the strip says so")
            world.CloseMailbox()
            world = World(flavor, Bags())
            world.slots[0][1].pickup = "refuse"
            world.OpenMailbox()
            world.Click(world.window.send)
            world.UntilSent()
            Equal(world.mail:GetState().last.reason, "refused", label .. "refused: a pile that may not be picked up ends them as well")
            Equal(#world.sends, 0, label .. "refused: before any mail")
            world.CloseMailbox()
            -- Another addon's refused call is none of this.
            world = World(flavor, Bags())
            world.slots[0][1].pickup = "another addon's"
            world.OpenMailbox()
            world.Click(world.window.send)
            world.UntilSent()
            Check(world.mail:GetState().last.reason == "done" and world.mail:GetState().last.sent == 4,
                label .. "refused: another addon's refused call ends nothing")
            world.CloseMailbox()
            world.NoErrors(label .. "refused: ")
        end

        ------------------------------------------------------------------------------------
        -- A pile that is not sent
        ------------------------------------------------------------------------------------
        do
            -- Each pile is judged again right before it is picked up.
            local world = World(flavor, Bags())
            world.OpenMailbox()
            world.Click(world.window.send)
            -- The second pile changes while the first is on its way into the mail.
            world.slots[0][2][2] = 4
            Equal(world.UntilSent(), true, label .. "changed: the mails end")
            local last = world.mail:GetState().last
            Check(last.sent == 3 and last.skipped == 1, label .. "changed: a pile that is not as it was is left out")
            Equal(world.sends[1].piles[2], nil, label .. "changed: the first mail has the one pile")
            Equal(world.slots[0][2][2], 4, label .. "changed: and the other is where it was")
            world.client:Tick(5)
            Equal(world.List(), ("%s [client]: Camp Silk x4"):format(DORN), label .. "changed: on the list again, as it is now")
            world.CloseMailbox()

            -- A verdict that changed: the item kept while the mails are under way.
            world = World(flavor, Bags())
            world.answers[DORN] = nil
            world.OpenMailbox()
            world.mail:Send(MIRA)
            world.keep:KeepAll(BOOK)
            Equal(world.UntilSent(), true, label .. "kept: the mail ends")
            last = world.mail:GetState().last
            Check(last.sent == 0 and last.skipped == 1 and last.mails == 0, label .. "kept: an item kept since the list was made is not sent")
            Equal(#world.sends, 0, label .. "kept: no mail went")
            world.keep:Remove(BOOK)
            world.CloseMailbox()

            -- The game does not take a pile into the mail: back from the pointer, the rest goes.
            world = World(flavor, Bags())
            world.slots[0][1].attach = "refuse"
            world.OpenMailbox()
            world.Click(world.window.send)
            Equal(world.UntilSent(), true, label .. "not taken: the mails end")
            last = world.mail:GetState().last
            Check(last.reason == "done" and last.sent == 3 and last.skipped == 1, label .. "not taken: the pile is left out, the others go")
            Equal(last.skippedText, "You can't mail soulbound items.", label .. "not taken: with what the game said")
            Equal(world.cleared, 1, label .. "not taken: it went back from the pointer to its slot")
            Equal(world.slots[0][1].locked, nil, label .. "not taken: where it lies as before")
            Equal(world.sends[1].piles[1], "Camp Silk x5", label .. "not taken: the toon's other pile is in its mail")
            world.client:Tick(5)
            Equal(world.Notice(), "1 not sent: You can't mail soulbound items.", label .. "not taken: the strip says so")
            world.CloseMailbox()
            -- A pile that does not come onto the pointer.
            world = World(flavor, Bags())
            world.slots[0][3].pickup = "nothing"
            world.OpenMailbox()
            world.Click(world.window.send)
            Equal(world.UntilSent(), true, label .. "not picked up: the mails end")
            last = world.mail:GetState().last
            Check(last.reason == "done" and last.sent == 3 and last.skipped == 1, label .. "not picked up: the pile is left out, the others go")
            world.CloseMailbox()
            -- The game asks about a pile in the mail: the answer is the player's.
            world = World(flavor, Bags())
            world.slots[0][1].attach = "ask"
            world.OpenMailbox()
            world.Click(world.window.send)
            Equal(world.UntilSent(), true, label .. "pile asked about: the mails end")
            last = world.mail:GetState().last
            Equal(last.reason, "asked", label .. "pile asked about: with the game's question")
            Equal(#world.sends, 0, label .. "pile asked about: nothing was sent")
            Equal(last.leftAttached, true, label .. "pile asked about: and the mail is left as it is")
            world.client:Tick(5)
            Equal(world.Notice(), "The game asks about Camp Silk first.", label .. "pile asked about: the strip names it")
            world.CloseMailbox()
            world.NoErrors(label .. "not sent: ")

            -- What keeps the mails from beginning.
            world = World(flavor, Bags())
            world.OpenMailbox()
            world.cursor = {}
            local began, why = world.mail:Send()
            Check(began == false and why == "cursor", label .. "begin: not with something on the pointer")
            world.Click(world.window.send)
            Equal(world.Notice(), "Something is on your pointer.", label .. "begin: the strip says so")
            world.cursor = nil
            world.attached[1] = { pile = world.slots[0][7], bag = 0, slot = 7 }
            began, why = world.mail:Send()
            Check(began == false and why == "attached", label .. "begin: not with something in the unsent mail")
            world.attached[1] = nil
            world.inCombat = true
            began, why = world.mail:Send()
            Check(began == false and why == "combat", label .. "begin: not in combat")
            world.inCombat = nil
            Equal(#world.calls, 0, label .. "begin: and nothing was picked up")
            -- Something comes onto the pointer while the mails are sent.
            world.Click(world.window.send)
            world.client:Tick(4)
            Equal(world.mail:IsSending(), true, label .. "pointer: the mails are under way")
            world.client:TickUntil(function() return #world.sends == 1 end, 5)
            world.client:TickUntil(function() return world.attached[1] == nil and #world.sends == 1 and world.cursor == nil end, 5)
            world.cursor = {}
            Equal(world.UntilSent(), true, label .. "pointer: with something on the pointer they end")
            Equal(world.mail:GetState().last.reason, "cursor", label .. "pointer: and say so")
            world.cursor = nil
            world.CloseMailbox()

            -- Combat, the player's stop and the mailbox closing.
            world = World(flavor, Bags())
            world.OpenMailbox()
            world.Click(world.window.send)
            world.client:TickUntil(function() return #world.sends == 1 end, 5)
            world.Click(world.window.send)
            Equal(world.UntilSent(), true, label .. "stop: the mails end")
            last = world.mail:GetState().last
            Check(last.reason == "stopped" and last.sent == 2 and last.mails == 1, label .. "stop: after the mail that was under way")
            world.client:Tick(5)
            Equal(world.Foot(), ("Stopped. Sent 2 in 1 mailing, postage %dc"):format(2 * POSTAGE), label .. "stop: the foot's line says so")
            world.inCombat = true
            world.window.note = nil
            world.Click(world.window.send)
            Equal(world.Notice(), "Not in combat.", label .. "combat: no mails begin in combat")
            world.inCombat = nil
            world.Click(world.window.send)
            world.client:TickUntil(function() return world.attached[1] ~= nil end, 5)
            world.inCombat = true
            Equal(world.UntilSent(), true, label .. "combat: combat ends them")
            last = world.mail:GetState().last
            Equal(last.reason, "combat", label .. "combat: and they say so")
            Equal(last.leftAttached, false, label .. "combat: with nothing left in the unsent mail")
            world.inCombat = nil
            world.CloseMailbox()

            world = World(flavor, Bags())
            world.OpenMailbox()
            world.Click(world.window.send)
            world.client:TickUntil(function() return world.cursor ~= nil end, 5)
            Check(world.cursor ~= nil, label .. "closing: a pile is on the pointer")
            world.CloseMailbox()
            Equal(world.mail:IsSending(), false, label .. "closing: the mailbox closing ends the mails")
            Equal(world.cursor, nil, label .. "closing: the pile on the pointer is back in its slot")
            local calls = #world.calls
            world.client:Tick(40)
            Equal(#world.calls, calls, label .. "closing: and nothing more is picked up or sent")
            Equal(world.away, 0, label .. "closing: nothing was done away from a mailbox")

            -- Not enough money for the postage.
            world = World(flavor, Bags())
            world.money = 40
            world.OpenMailbox()
            world.Click(world.window.send)
            Equal(world.UntilSent(), true, label .. "money: the mails end")
            last = world.mail:GetState().last
            Equal(last.reason, "money", label .. "money: for want of the postage")
            Equal(#world.sends, 0, label .. "money: no mail was tried")
            Equal(last.leftAttached, false, label .. "money: and the piles are back in the bags")
            world.client:Tick(5)
            Equal(world.Notice(), "Not enough money for the postage.", label .. "money: the strip says so")
            world.CloseMailbox()
            world.NoErrors(label .. "ends: ")
        end

        ------------------------------------------------------------------------------------
        -- What went stays listed for the visit
        ------------------------------------------------------------------------------------
        do
            local world = World(flavor, Bags())
            local TAUGHT = (world.env.CaerdonItem:GetSpareRuleText("taughtForToon"))
            world.OpenMailbox()
            Equal(world.Went(), "", label .. "went: nothing went yet")
            world.Click(world.HeaderOf(MIRA).action)
            Equal(world.UntilSent(), true, label .. "went: one toon's mail ends")
            world.client:Tick(5)
            Equal(world.Went(), MIRA .. ": Tome of Test Ward x1", label .. "went: its pile is kept as one that went")
            Equal(world.Foot(), ("Sent 1 in 1 mailing, postage %dc"):format(POSTAGE), label .. "went: the foot's line counts one mailing as one")
            Equal(world.mail:GetState().sentPiles, 1, label .. "went: and counted")
            Equal(world.mail:GetState().sent[1].rows[1].automatic, false, label .. "went: as one a click sent")
            Equal(world.Rows(), ("%s: 2 piles (Send) | Camp Silk [20]: Another toon's recipes take it <%s> | " ..
                "Camp Silk [5]: Another toon's recipes take it <%s> | %s: (check) 1 sent | Tome of Test Ward: %s (sent) | " ..
                "%s: 1 pile (Send) | Tome of Test Ward: %s"):format(DORN, DORN, DORN, MIRA, TAUGHT, VEX, TAUGHT),
                label .. "went: the window keeps the toon's line and its pile, with the mark of one that went")
            local row = world.SentRow(BOOK)
            Equal(row.action:IsShown(), false, label .. "went: such a row has no button")
            Equal(row.toon:IsShown(), false, label .. "went: and no menu")
            Equal(world.HeaderOf(DORN).action:IsShown(), true, label .. "went: the others have theirs")
            Check(row.done:GetText():find("Sent", 1, true) ~= nil, label .. "went: its mark says it went (" .. tostring(row.done:GetText()) .. ")")
            row.item:GetScript("OnEnter")(row.item)
            Equal(world.tooltipLink, world.game.Link(BOOK), label .. "went: under the pointer it shows the item, which lies in no slot")
            Equal(world.tooltipSlot, nil, label .. "went: and no slot's tooltip")
            row.item:GetScript("OnLeave")(row.item)
            Equal(row.item.bagID, nil, label .. "went: the debug key gets no slot of it")
            Equal(row.item.caerdonDebugItemLink, world.game.Link(BOOK), label .. "went: and its link")
            local toGo = world.Row(0, 1)
            Check(toGo.item.bagID == 0 and toGo.item.slotID == 1 and toGo.item.caerdonDebugItemLink == nil,
                label .. "went: a pile still to go has its slot")
            local hover = world.Hover(world.window.headers[2].words)
            Check(hover:find("Mailed as " .. MIRA .. " during this visit", 1, true) ~= nil, label .. "went: the toon's line says what it was mailed as (" .. hover .. ")")
            Check(world.Export(0, 6):find("Piles That Went During This Visit: " .. MIRA .. " 1", 1, true) ~= nil,
                label .. "went: the export has it (" .. world.Export(0, 6) .. ")")
            -- The rest goes: every toon's line is of what went, and the list is not "empty".
            world.Click(world.window.send)
            Equal(world.UntilSent(), true, label .. "went: the rest ends")
            world.client:Tick(5)
            Equal(world.Went(), ("%s: Camp Silk x20, Camp Silk x5 | %s: Tome of Test Ward x1 | %s: Tome of Test Ward x1"):format(DORN, MIRA, VEX),
                label .. "went: every pile that went, by toon")
            Equal(world.Rows(), ("%s: (check) 2 sent | Camp Silk [20]: Another toon's recipes take it (sent) | " ..
                "Camp Silk [5]: Another toon's recipes take it (sent) | %s: (check) 1 sent | Tome of Test Ward: %s (sent) | " ..
                "%s: (check) 1 sent | Tome of Test Ward: %s (sent)"):format(DORN, MIRA, TAUGHT, VEX, TAUGHT),
                label .. "went: the window has them all, and no button")
            Equal(world.List(), "", label .. "went: the list of what is to go is empty")
            Equal(world.window.empty:IsShown(), false, label .. "went: the window does not say there is nothing")
            -- A pile that turns up for a toon something went to: before what went.
            world.slots[0][11] = { SILK, 7 }
            world.BagsChanged()
            Equal(world.Rows():sub(1, #DORN + 120), ("%s: 1 pile (Send) | Camp Silk [7]: Another toon's recipes take it <%s> | " ..
                "Camp Silk [20]: Another toon's recipes take it (sent)"):format(DORN, DORN):sub(1, #DORN + 120),
                label .. "went: a toon's piles to go come before what went to it")
            -- The next mailbox begins anew.
            world.CloseMailbox()
            world.OpenMailbox()
            Equal(world.Went(), "", label .. "went: at the next mailbox nothing is listed as gone")
            Equal(world.Rows(), ("%s: 1 pile (Send) | Camp Silk [7]: Another toon's recipes take it <%s>"):format(DORN, DORN),
                label .. "went: and the window has what is to go alone")
            world.CloseMailbox()
            world.NoErrors(label .. "went: ")

            -- A mail that failed left nothing that went.
            world = World(flavor, Bags())
            world.answers[DORN] = "fail"
            world.OpenMailbox()
            world.Click(world.HeaderOf(DORN).action)
            Equal(world.UntilSent(), true, label .. "went: a mail that fails ends")
            Equal(world.Went(), "", label .. "went: and nothing of it is listed as gone")
            Equal(world.mail:HasAutomaticFailed(DORN), false, label .. "went: a click's failure is none of the automatic mailing's")
            world.CloseMailbox()
        end

        ------------------------------------------------------------------------------------
        -- Automatic
        ------------------------------------------------------------------------------------
        do
            local function Automatic(config)
                config.Mail.AutoSend = true
            end
            local ALL = ("to %s (Camp Silk and 1 more): Camp Silk x20, Camp Silk x5 | to %s (Tome of Test Ward): Tome of Test Ward x1 | " ..
                "to %s (Tome of Test Ward): Tome of Test Ward x1"):format(DORN, MIRA, VEX)
            local world = World(flavor, Bags())
            Equal(world.mail:IsAutomatic(), false, label .. "auto: off as the addon comes")
            world.OpenMailbox()
            world.client:Tick(120)
            Equal(#world.calls, 0, label .. "auto: and nothing is mailed by itself")
            Equal(world.window.auto:GetChecked(), false, label .. "auto: the window's switch is not ticked")
            Check(world.Export(0, 6):find("Mails Automatically: false; 0 mailings this session were", 1, true) ~= nil,
                label .. "auto: the export says so (" .. world.Export(0, 6) .. ")")
            world.CloseMailbox()

            -- As seen in the WoW Forever client: the mailbox's inbox still loading as the
            -- automatic mailing begins. The mails wait for it, and everything goes.
            world = World(flavor, Bags(), { config = Automatic })
            world.pending = true
            world.client.env.C_Timer.After(0.4, function() world.pending = false end)
            world.OpenMailbox()
            Equal(world.UntilSent(), true, label .. "auto, inbox loading: the mails end")
            world.client:Tick(5)
            Equal(world.Sent(), ALL, label .. "auto, inbox loading: everything went once the inbox was in")
            Equal(world.dropped or 0, 0, label .. "auto, inbox loading: nothing was sent while it loaded")
            Equal(world.env.CaerdonMailList:GetDebugState().automaticFailed[DORN], nil,
                label .. "auto, inbox loading: and no toon is left out of later automatic mailings")
            world.CloseMailbox()

            world = World(flavor, Bags(), { config = Automatic })
            Equal(world.mail:IsAutomatic(), true, label .. "auto: switched on")
            world.OpenMailbox()
            Equal(world.mail:IsSending(), true, label .. "auto: the mails begin with the mailbox, with no click")
            Equal(world.Shown(), true, label .. "auto: the list is there to show it")
            Equal(world.window.auto:GetChecked(), true, label .. "auto: with its switch ticked")
            Equal(world.window.send:GetText(), "Stop", label .. "auto: with its button to stop them")
            Equal(world.UntilSent(), true, label .. "auto: they end")
            world.client:Tick(5)
            Equal(world.Sent(), ALL, label .. "auto: what a click on Send all would have sent")
            local last = world.mail:GetState().last
            Check(last.automatic == true and last.reason == "done" and last.sent == 4 and last.mails == 3,
                label .. "auto: the result says it was automatic")
            Equal(world.Foot(), ("Sent 4 in 3 mailings, postage %dc"):format(4 * POSTAGE), label .. "auto: the foot's line says what went")
            Equal(world.Went(), ("%s: Camp Silk x20, Camp Silk x5 | %s: Tome of Test Ward x1 | %s: Tome of Test Ward x1"):format(DORN, MIRA, VEX),
                label .. "auto: and the rows what went to whom")
            Equal(world.mail:GetState().sent[1].rows[1].automatic, true, label .. "auto: as piles that went by themselves")
            Equal(select(2, world.Rows():gsub("%(sent%)", "")), 4, label .. "auto: four rows of what went (" .. world.Rows() .. ")")
            Equal(world.Printed():find("Sent 4", 1, true), nil, label .. "auto: nothing is said in the chat beside the window")
            local section = world.Export(0, 6)
            Check(section:find("Mails Automatically: true, and this visit's automatic mailing is behind it; 1 mailings this session were", 1, true) ~= nil and
                section:find("An Automatic Mail Failed, So None Again This Session: none", 1, true) ~= nil and
                section:find(("Piles That Went During This Visit: %s 2, %s 1, %s 1"):format(DORN, MIRA, VEX), 1, true) ~= nil and
                section:find("begun by itself as the mailbox opened", 1, true) ~= nil,
                label .. "auto: the export has it (" .. section .. ")")
            Equal(world.away, 0, label .. "auto: nothing was done away from a mailbox")

            -- Once a visit: a pile that turns up later waits for a click.
            world.slots[0][11] = { SILK, 7 }
            world.BagsChanged()
            world.client:Tick(120)
            Equal(#world.sends, 3, label .. "auto: a pile that turns up later in the visit is not mailed by itself")
            Equal(world.List(), ("%s [client]: Camp Silk x7"):format(DORN), label .. "auto: it is on the list")
            -- At the next mailbox it goes.
            world.CloseMailbox()
            world.OpenMailbox()
            Equal(world.UntilSent(), true, label .. "auto: the next visit's mails end")
            world.client:Tick(5)
            Equal(world.Sent(4), ("to %s (Camp Silk (7)): Camp Silk x7"):format(DORN), label .. "auto: at the next mailbox it goes")
            Equal(world.Went(), DORN .. ": Camp Silk x7", label .. "auto: and is what went during that visit")
            Check(world.Export(0, 6):find("2 mailings this session were", 1, true) ~= nil, label .. "auto: the export counts the mailings")
            world.CloseMailbox()
            world.NoErrors(label .. "auto: ")

            -- No cap: fourteen piles for one toon are two mails, with no click.
            local slots = { [0] = {} }
            for _ = 1, 14 do
                slots[0][#slots[0] + 1] = { SILK, 2 }
            end
            world = World(flavor, slots, { config = Automatic })
            world.money = 100000
            world.OpenMailbox()
            Equal(world.UntilSent(60), true, label .. "auto: fourteen piles end")
            Equal(#world.sends, 2, label .. "auto: in two mails")
            Equal(world.mail:GetState().last.sent, 14, label .. "auto: every one of them")
            world.CloseMailbox()

            -- Only to a toon the game lists: one mailed by its record waits for its button.
            world = World(flavor, Bags(), { config = Automatic, account = { Name("Mira") }, seen = { Dorn = 3, Vex = 45 } })
            world.OpenMailbox()
            Equal(world.UntilSent(), true, label .. "auto, record: the mails end")
            world.client:Tick(5)
            Equal(world.Sent(), ("to %s (Tome of Test Ward): Tome of Test Ward x1"):format(MIRA),
                label .. "auto, record: only the toon the game lists got its mail")
            Equal(world.mail:GetState().groups[1].how, "record", label .. "auto, record: the toon mailed by its record is on the list")
            Equal(world.HeaderOf(DORN).action:IsShown(), true, label .. "auto, record: with its button")
            Check(world.Hover(world.HeaderOf(DORN).words):find("An automatic mailing leaves this toon to its button", 1, true) ~= nil,
                label .. "auto, record: whose line says why nothing went by itself")
            world.Click(world.HeaderOf(DORN).action)
            Equal(world.UntilSent(), true, label .. "auto, record: a click on it ends")
            Equal(world.slots[0][1], nil, label .. "auto, record: and its piles went")
            world.CloseMailbox()
            -- With no toon the game lists there is nothing to begin.
            world = World(flavor, Bags(), { config = Automatic, account = {} })
            world.OpenMailbox()
            world.client:Tick(120)
            Equal(#world.calls, 0, label .. "auto, record: with every toon by its record nothing is mailed by itself")
            Equal(world.mail:GetState().sendable, 4, label .. "auto, record: though a click would send four piles")
            world.CloseMailbox()
            world.NoErrors(label .. "auto, record: ")

            -- A toon whose automatic mail failed: none again while the game runs.
            world = World(flavor, Bags(), { config = Automatic })
            world.answers[DORN] = "fail"
            world.OpenMailbox()
            Equal(world.UntilSent(), true, label .. "auto, failed: the mails end")
            world.client:Tick(5)
            Equal(#world.sends, 3, label .. "auto, failed: every toon's mail was tried")
            Equal(world.mail:HasAutomaticFailed(DORN), true, label .. "auto, failed: the toon is kept as one an automatic mail failed for")
            Equal(world.mail:HasAutomaticFailed(MIRA), false, label .. "auto, failed: the others are not")
            Check(world.Notice():find("Not sent to " .. DORN, 1, true) ~= nil, label .. "auto, failed: the strip names the toon")
            Check(world.Export(0, 1):find("An Automatic Mail Failed, So None Again This Session: " .. DORN .. " (failed)", 1, true) ~= nil,
                label .. "auto, failed: the export names it (" .. world.Export(0, 1) .. ")")
            world.CloseMailbox()
            world.answers[DORN] = nil
            world.OpenMailbox()
            world.client:Tick(120)
            Equal(#world.sends, 3, label .. "auto, failed: at the next mailbox nothing is mailed to it by itself")
            Equal(world.List(), ("%s [client]: Camp Silk x20, Camp Silk x5"):format(DORN), label .. "auto, failed: its piles are on the list, the toon not stopped")
            Check(world.Hover(world.HeaderOf(DORN).words):find("An automatic mail to it did not go", 1, true) ~= nil,
                label .. "auto, failed: its line says why")
            world.Click(world.HeaderOf(DORN).action)
            Equal(world.UntilSent(), true, label .. "auto, failed: a click on its button ends")
            Equal(world.slots[0][1], nil, label .. "auto, failed: and mails them")
            -- Even after a click's mail went: not until the game is started again.
            world.slots[0][11] = { SILK, 7 }
            world.CloseMailbox()
            world.OpenMailbox()
            world.client:Tick(120)
            Equal(#world.sends, 4, label .. "auto, failed: nor at the mailbox after that")
            Equal(world.mail:HasAutomaticFailed(DORN), true, label .. "auto, failed: it stays so while the game runs")
            world.CloseMailbox()
            world.NoErrors(label .. "auto, failed: ")

            -- The other ways a mail does not go: a name refused, no word, the game's question
            -- answered with no, and never answered.
            for _, case in ipairs({ { "name", "said" }, { "nothing", "timeout" }, { "confirm", "cancelled" }, { "confirm", "confirm" } }) do
                world = World(flavor, Bags(), { config = Automatic })
                world.answers[DORN] = case[1]
                world.OpenMailbox()
                if case[2] == "cancelled" then
                    world.client:TickUntil(function() return world.Answer ~= nil end, 5)
                    world.Answer(false)
                end
                Equal(world.UntilSent(90), true, label .. "auto, " .. case[2] .. ": the mails end")
                Equal(world.env.CaerdonMailList:GetDebugState().automaticFailed[DORN], case[2],
                    label .. "auto, " .. case[2] .. ": the toon gets no automatic mail again")
                world.CloseMailbox()
            end

            -- A verdict that is not made yet: the mailing waits for it, and begins once it is.
            world = World(flavor, Bags(), { config = Automatic })
            world.retrieving[SILK] = true
            world.OpenMailbox()
            world.client:Tick(40)
            Equal(world.mail:GetState().waiting, 2, label .. "auto, waiting: two piles have no verdict yet")
            Equal(#world.calls, 0, label .. "auto, waiting: nothing is mailed while a verdict is waited for, not the piles that have theirs either")
            world.retrieving[SILK] = nil
            world.client:TickUntil(function() return world.mail:IsSending() end, 3)
            Equal(world.mail:IsSending(), true, label .. "auto, waiting: with the verdicts there the mails begin")
            Equal(world.UntilSent(), true, label .. "auto, waiting: and end")
            Equal(world.Sent(), ALL, label .. "auto, waiting: with every pile")
            world.CloseMailbox()
            -- One that takes longer than the player would expect: left to the button.
            world = World(flavor, Bags(), { config = Automatic })
            world.retrieving[SILK] = true
            world.OpenMailbox()
            world.client:Tick(120)
            world.retrieving[SILK] = nil
            world.client:Tick(60)
            Equal(world.List(), WHOLE, label .. "auto, late: the list is whole after six seconds")
            Equal(#world.calls, 0, label .. "auto, late: and nothing is mailed by itself any more")
            Check(world.Export(0, 6):find("Mails Automatically: true, and this visit's automatic mailing is behind it; 0 mailings", 1, true) ~= nil,
                label .. "auto, late: the export says the visit's is behind it")
            local section = world.Export(0, 6)
            Check(section:find("Automatic Mailings Of The Last Mailboxes: 1, the oldest first", 1, true) ~= nil and
                section:find("mailbox 1: not begun: verdicts were still waited for, 5.", 1, true) ~= nil and
                section:find("; at %d+%.%d s a list had 2 more piles it would have taken") ~= nil,
                label .. "auto, late: the export says why, and that the piles came after (" .. section .. ")")
            world.Click(world.window.send)
            Equal(world.UntilSent(), true, label .. "auto, late: a click still sends")
            world.CloseMailbox()
            world.NoErrors(label .. "auto, waiting: ")

            -- Taken out of the inbox while the first list waits for a verdict: listed, and left
            -- to a click. So is a pile of the mailbox's first moments that grew since.
            world = World(flavor, Bags(), { config = Automatic })
            world.retrieving[BOOK] = true
            world.OpenMailbox()
            world.client:Tick(5)
            world.slots[0][11] = { SILK, 7 }
            world.slots[0][2] = { SILK, 9 }
            world.retrieving[BOOK] = nil
            world.BagsChanged()
            world.client:TickUntil(function() return world.mail:IsSending() end, 3)
            Equal(world.UntilSent(), true, label .. "auto, inbox: the mails end")
            world.client:Tick(5)
            Equal(world.Sent(), ("to %s (Camp Silk (20)): Camp Silk x20 | to %s (Tome of Test Ward): Tome of Test Ward x1 | " ..
                "to %s (Tome of Test Ward): Tome of Test Ward x1"):format(DORN, MIRA, VEX),
                label .. "auto, inbox: only the piles that lay in the bags as the mailbox opened went by themselves")
            Equal(world.List(), ("%s [client]: Camp Silk x9, Camp Silk x7"):format(DORN),
                label .. "auto, inbox: the pile out of the inbox and the one that grew are on the list")
            section = world.Export(0, 11)
            Check(section:find("Piles On The List Since The Mailbox Opened: 2 (", 1, true) ~= nil and
                section:find(("mailbox 1: began, %%d+%%.%%d s after it opened; took 3 of 5 piles listed, 0 without a verdict yet; %s %%(the game lists it, took 1 of 3; 2 since the mailbox opened%%)")
                    :format(DORN:gsub("%W", "%%%0"))) ~= nil,
                label .. "auto, inbox: the export has them (" .. section .. ")")
            world.Click(world.window.send)
            Equal(world.UntilSent(), true, label .. "auto, inbox: a click's mails end")
            Equal(world.Sent(4), ("to %s (Camp Silk and 1 more): Camp Silk x9, Camp Silk x7"):format(DORN), label .. "auto, inbox: and send them")
            world.CloseMailbox()
            world.NoErrors(label .. "auto, inbox: ")

            -- The game's list of the account's characters, empty as the mailbox opens and
            -- whole a moment later: a toon mailed by its record is asked about again with every
            -- list, and the export says that names came after the automatic mailing looked.
            world = World(flavor, Bags(), { config = Automatic, account = {} })
            world.OpenMailbox()
            world.client:Tick(10)
            Equal(#world.calls, 0, label .. "auto, names late: nothing is mailed by itself with every toon by its record")
            world.account = { DORN, MIRA, VEX }
            world.BagsChanged()
            Equal(world.List(), WHOLE, label .. "auto, names late: once the game lists them, the toons are mailed as it does")
            section = world.Export(0, 1)
            Check(section:find("mailbox 1: not begun: nothing to take, ", 1, true) ~= nil and
                section:find("by its record: the game listed none of that name, took 0 of 2", 1, true) ~= nil and
                section:find("; at %d+%.%d s a list had 4 more piles it would have taken") ~= nil,
                label .. "auto, names late: the export has it (" .. section .. ")")
            world.CloseMailbox()
            world.NoErrors(label .. "auto, names late: ")

            -- What keeps a click's mails from beginning keeps these, and they are not begun
            -- later in the visit.
            for _, case in ipairs({ "combat", "pointer", "unsent mail" }) do
                world = World(flavor, Bags(), { config = Automatic })
                if case == "combat" then
                    world.inCombat = true
                elseif case == "pointer" then
                    world.cursor = {}
                else
                    world.attached[1] = { pile = world.slots[0][7], bag = 0, slot = 7 }
                end
                world.OpenMailbox()
                world.client:Tick(10)
                Equal(world.mail:IsSending(), false, label .. "auto, " .. case .. ": no mails begin")
                world.inCombat, world.cursor, world.attached[1] = nil, nil, nil
                world.BagsChanged()
                world.client:Tick(60)
                Equal(#world.calls, 0, label .. "auto, " .. case .. ": nor later in the visit")
                Equal(world.Shown(), true, label .. "auto, " .. case .. ": the list is there")
                world.Click(world.window.send)
                Equal(world.UntilSent(), true, label .. "auto, " .. case .. ": for a click")
                Equal(world.Sent(), ALL, label .. "auto, " .. case .. ": which sends")
                world.CloseMailbox()
            end

            -- Stopped by the player: the rest waits for a click.
            world = World(flavor, Bags(), { config = Automatic })
            world.OpenMailbox()
            world.Click(world.window.send)
            Equal(world.UntilSent(), true, label .. "auto, stop: the mails end")
            last = world.mail:GetState().last
            Check(last.reason == "stopped" and last.automatic == true and last.sent < 4, label .. "auto, stop: by the player's stop")
            local sends = #world.sends
            world.client:Tick(120)
            Equal(#world.sends, sends, label .. "auto, stop: and do not begin again by themselves")
            world.CloseMailbox()

            -- With the list switched off: no window, and a line in the chat.
            world = World(flavor, Bags(), { config = function(config)
                config.Mail.AutoSend = true
                config.Mail.ShowMailList = false
            end })
            world.OpenMailbox()
            Equal(world.UntilSent(), true, label .. "auto, quiet: the mails end")
            world.client:Tick(5)
            Equal(world.Sent(), ALL, label .. "auto, quiet: with the list off the piles are mailed all the same")
            Equal(world.Shown(), false, label .. "auto, quiet: and no window comes")
            Check(world.Printed():find(("Sent 4 in 3 mailings, postage %dc"):format(4 * POSTAGE), 1, true) ~= nil,
                label .. "auto, quiet: the chat says what was mailed (" .. world.Printed() .. ")")
            local printed = world.Printed()
            local builds = world.mail:GetDebugState().builds
            world.slots[0][11] = { SILK, 7 }
            world.BagsChanged()
            world.client:Tick(20)
            Equal(world.mail:GetDebugState().builds, builds, label .. "auto, quiet: with the mailing behind it the list is not kept up for nobody")
            Equal(world.Printed(), printed, label .. "auto, quiet: and the line is said once")
            -- Whatever else the list tells its window of.
            world.mail:SetAutomatic(true)
            Equal(world.Printed(), printed, label .. "auto, quiet: also when the list changes after it")
            world.CloseMailbox()
            -- A mailing that was asked for says nothing in the chat: the one who asked has the list.
            world = World(flavor, Bags(), { config = function(config) config.Mail.ShowMailList = false end })
            world.OpenMailbox()
            world.mail:Look()
            Equal(world.mail:Send(), true, label .. "auto, quiet: with the list off, mails that were asked for begin")
            Equal(world.UntilSent(), true, label .. "auto, quiet: and end")
            world.client:Tick(5)
            Equal(world.mail:GetState().last.automatic, false, label .. "auto, quiet: their result is not an automatic one")
            Equal(world.Printed():find("Sent 4", 1, true), nil, label .. "auto, quiet: and the chat has no line of them")
            world.CloseMailbox()
            world.NoErrors(label .. "auto, quiet: ")

            -- Only where the postage is a small share of the toon's money: four piles at 30c
            -- are 120c, which is 6% of 2000c.
            world = World(flavor, Bags(), { config = Automatic })
            world.money = 2000
            world.OpenMailbox()
            world.client:Tick(20)
            Equal(world.mail:IsSending(), false, label .. "auto, postage: with postage above the share no mails begin")
            Equal(#world.calls, 0, label .. "auto, postage: and nothing is picked up")
            local held = world.mail:GetState().held
            Check(held ~= nil and held.piles == 4 and held.postage == 4 * POSTAGE and held.money == 2000 and held.share == 0.05,
                label .. "auto, postage: the list says what kept them")
            Equal(world.Shown(), true, label .. "auto, postage: the list is there")
            Equal(world.Notice(), ("Not mailed automatically: the postage (%dc) is more than 5%% of your money."):format(4 * POSTAGE),
                label .. "auto, postage: and its strip says why nothing went")
            Equal(world.window.send:IsEnabled(), true, label .. "auto, postage: with its button")
            Equal(world.Printed():find("Not mailed automatically", 1, true), nil, label .. "auto, postage: nothing is said in the chat beside the window")
            local section = world.Export(0, 6)
            Check(section:find(("This Visit's Automatic Mailing Held Back For Its Postage: yes: %dc for 4 piles is more than 5%% of the toon's 2000c")
                :format(4 * POSTAGE), 1, true) ~= nil and
                section:find("Mails Automatically: true, and this visit's automatic mailing is behind it; 0 mailings", 1, true) ~= nil,
                label .. "auto, postage: the export has it (" .. section .. ")")
            -- Once a visit all the same: more money later in the visit begins nothing.
            world.money = 100000
            world.BagsChanged()
            world.client:Tick(60)
            Equal(#world.calls, 0, label .. "auto, postage: more money later in the visit begins nothing")
            -- The strip's own button closes it; a click sends, and then nothing is held.
            world.Click(world.window.noticeClose)
            Equal(world.Notice(), "", label .. "auto, postage: the strip can be closed")
            world.money = 2000
            world.Click(world.window.send)
            Equal(world.mail:GetState().held, nil, label .. "auto, postage: once a click begins the mails nothing is held")
            Equal(world.UntilSent(), true, label .. "auto, postage: a click's mails end")
            Equal(world.Sent(), ALL, label .. "auto, postage: a click sends them whatever the share")
            Equal(world.money, 2000 - 4 * POSTAGE, label .. "auto, postage: for their postage")
            world.client:Tick(5)
            Equal(world.Notice(), "", label .. "auto, postage: and the strip does not come back")
            Check(world.Export(0, 6):find("Held Back For Its Postage: no (1 this session were; the postage may come to 5% of the toon's money)", 1, true) ~= nil,
                label .. "auto, postage: the export counts it (" .. world.Export(0, 6) .. ")")
            world.CloseMailbox()
            -- At the next mailbox it is asked anew.
            world.slots[0][11] = { SILK, 7 }
            world.OpenMailbox()
            Equal(world.UntilSent(), true, label .. "auto, postage: at the next mailbox one pile is within the share")
            Equal(world.Sent(4), ("to %s (Camp Silk (7)): Camp Silk x7"):format(DORN), label .. "auto, postage: and goes by itself")
            world.CloseMailbox()
            world.NoErrors(label .. "auto, postage: ")
            -- Exactly the share is within it.
            world = World(flavor, Bags(), { config = Automatic })
            world.money = 2400
            world.OpenMailbox()
            Equal(world.UntilSent(), true, label .. "auto, postage: postage of exactly the share ends")
            Equal(world.Sent(), ALL, label .. "auto, postage: with every pile sent")
            world.CloseMailbox()
            -- A copper less is not.
            world = World(flavor, Bags(), { config = Automatic })
            world.money = 2399
            world.OpenMailbox()
            world.client:Tick(20)
            Equal(#world.calls, 0, label .. "auto, postage: a copper less of money and nothing goes")
            -- What was held is the visit's: gone with the mailbox.
            world.CloseMailbox()
            world.config.Mail.AutoSend = false
            world.OpenMailbox()
            Equal(world.mail:GetState().held, nil, label .. "auto, postage: at the next mailbox nothing is held from the one before")
            Equal(world.Notice(), "", label .. "auto, postage: and the strip is not there")
            world.CloseMailbox()
            -- Only the piles it would take count: two toons' are left to their buttons here.
            world = World(flavor, Bags(), { config = Automatic, account = { Name("Mira") }, seen = { Dorn = 3, Vex = 45 } })
            world.money = 1000
            world.OpenMailbox()
            Equal(world.UntilSent(), true, label .. "auto, postage: with one pile to go by itself the mails end")
            Equal(world.Sent(), ("to %s (Tome of Test Ward): Tome of Test Ward x1"):format(MIRA),
                label .. "auto, postage: its postage alone is held against the money")
            world.CloseMailbox()
            -- A client that names no price for an empty mail: a pile is taken to cost 30c.
            world = World(flavor, Bags(), { config = Automatic })
            world.noPrice = true
            world.money = 2000
            world.OpenMailbox()
            world.client:Tick(20)
            Equal(#world.calls, 0, label .. "auto, postage: with no price named for an empty mail a pile still counts")
            Equal(world.mail:GetState().held.postage, 120, label .. "auto, postage: at thirty copper")
            world.CloseMailbox()
            -- With something in the unsent mail nothing is reckoned: no mailing begins anyway.
            world = World(flavor, Bags(), { config = Automatic })
            world.money = 10
            world.attached[1] = { pile = world.slots[0][7], bag = 0, slot = 7 }
            world.OpenMailbox()
            world.client:Tick(20)
            Equal(world.mail:GetState().held, nil, label .. "auto, postage: with something in the unsent mail nothing is held for postage")
            Equal(#world.calls, 0, label .. "auto, postage: and nothing begins")
            world.attached[1] = nil
            world.CloseMailbox()
            -- With the list off: one line in the chat, once while the game runs.
            world = World(flavor, Bags(), { config = function(config)
                config.Mail.AutoSend = true
                config.Mail.ShowMailList = false
            end })
            world.money = 2000
            world.OpenMailbox()
            world.client:Tick(20)
            Equal(#world.calls, 0, label .. "auto, postage, quiet: nothing goes")
            Equal(world.Shown(), false, label .. "auto, postage, quiet: and no window comes")
            Check(world.Printed():find(("Not mailed automatically: the postage (%dc) is more than 5%% of your money. /caerdon mail opens the list.")
                :format(4 * POSTAGE), 1, true) ~= nil, label .. "auto, postage, quiet: the chat says why (" .. world.Printed() .. ")")
            printed = world.Printed()
            world.CloseMailbox()
            world.OpenMailbox()
            world.client:Tick(20)
            Equal(#world.calls, 0, label .. "auto, postage, quiet: nor at the next mailbox")
            Equal(world.Printed(), printed, label .. "auto, postage, quiet: where the line is not said again")
            world.CloseMailbox()
            world.NoErrors(label .. "auto, postage, quiet: ")

            -- The window's switch: ticked during a visit it holds from the next mailbox on.
            world = World(flavor, Bags())
            world.OpenMailbox()
            Check(world.Hover(world.window.auto):find("once a visit", 1, true) ~= nil, label .. "switch: its hover says what it does")
            Check(world.Hover(world.window.auto):find("more than 5% of this toon's money", 1, true) ~= nil, label .. "switch: and what keeps it from mailing")
            world.window.auto:SetChecked(true)
            world.Click(world.window.auto)
            Equal(world.config.Mail.AutoSend, true, label .. "switch: ticked, the setting is on")
            world.BagsChanged()
            world.client:Tick(60)
            Equal(#world.calls, 0, label .. "switch: the list on screen is not mailed by it")
            Equal(world.window.auto:GetChecked(), true, label .. "switch: it stays ticked")
            world.CloseMailbox()
            world.OpenMailbox()
            Equal(world.UntilSent(), true, label .. "switch: at the next mailbox the mails end")
            Equal(world.Sent(), ALL, label .. "switch: which were begun by themselves")
            world.window.auto:SetChecked(false)
            world.Click(world.window.auto)
            Equal(world.config.Mail.AutoSend, false, label .. "switch: unticked, the setting is off")
            world.CloseMailbox()
            world.NoErrors(label .. "switch: ")
        end

        ------------------------------------------------------------------------------------
        -- The settings
        ------------------------------------------------------------------------------------
        do
            local world = World(flavor, Bags(), { page = true })
            Equal(world.namespace:GetDefaultConfig().Mail.ShowMailList, true, label .. "setting: the list opens by itself as the addon comes")
            Equal(world.mail:IsEnabled(), true, label .. "setting: and the module says so")
            world.config.Mail.ShowMailList = false
            Equal(world.mail:IsEnabled(), false, label .. "setting: switched off, it does not")
            -- Settings saved before there was a mail list: on, as they are read and once the
            -- settings' own load has been through them.
            world.config.Mail = nil
            Equal(world.mail:IsEnabled(), true, label .. "setting: settings saved before it read as on")
            rawset(world.env, "IsLoggedIn", function() return false end)
            local loader = world.env.Mixin({ UnregisterEvent = function() end, RegisterEvent = function() end },
                world.env.CaerdonWardrobeConfigMixin)
            loader:OnEvent("VARIABLES_LOADED")
            Equal(type(world.env.CaerdonWardrobeConfig.Mail), "table", label .. "setting: and get the section once they are loaded")
            Equal(world.env.CaerdonWardrobeConfig.Mail.ShowMailList, true, label .. "setting: with the list on")
            world.env.CaerdonWardrobeConfig.Mail.ShowMailList = false
            loader:OnEvent("VARIABLES_LOADED")
            Equal(world.env.CaerdonWardrobeConfig.Mail.ShowMailList, false, label .. "setting: one that is off stays off")
            world.env.CaerdonWardrobeConfig.Mail = {}
            loader:OnEvent("VARIABLES_LOADED")
            Equal(world.env.CaerdonWardrobeConfig.Mail.ShowMailList, true, label .. "setting: a section without the switch gets it, on")
            local checkbox = world.env.CaerdonWardrobeshowMailList
            Check(checkbox ~= nil, label .. "setting: the Icons page has the list's checkbox")
            -- The automatic mailing: off as the addon comes, and for settings saved before it.
            Equal(world.namespace:GetDefaultConfig().Mail.AutoSend, false, label .. "setting: nothing is mailed by itself as the addon comes")
            world.env.CaerdonWardrobeConfig.Mail = { ShowMailList = true }
            Equal(world.mail:IsAutomatic(), false, label .. "setting: settings saved before it read as off")
            loader:OnEvent("VARIABLES_LOADED")
            Equal(world.env.CaerdonWardrobeConfig.Mail.AutoSend, false, label .. "setting: and have it off once they are loaded")
            world.env.CaerdonWardrobeConfig.Mail.AutoSend = true
            loader:OnEvent("VARIABLES_LOADED")
            Equal(world.env.CaerdonWardrobeConfig.Mail.AutoSend, true, label .. "setting: one that is on stays on")
            Equal(world.mail:IsAutomatic(), true, label .. "setting: and the module says so")
            world.env.CaerdonWardrobeConfig.Mail = nil
            Equal(world.mail:IsAutomatic(), false, label .. "setting: with no section at all it is off")
            Check(world.env.CaerdonWardrobeautoSend ~= nil, label .. "setting: the Icons page has the automatic mailing's checkbox")
            world.NoErrors(label .. "setting: ")
        end
    end
end
