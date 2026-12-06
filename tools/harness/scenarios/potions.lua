-- Healing and mana potions the toon has outgrown (CaerdonFoodDrink.lua).
--
-- Five potions of a kind are kept, the best first: every pile of the best potion carried, then
-- piles of the next ones, the largest first, until five are kept. A pile after those gets the
-- sellable icon, so the verdict belongs to a pile in its bag slot. Of one kind are the potions
-- whose use is the same spell by name.
--
-- The first eight items are a Forever client's own: their item values, use lines and use
-- spells are what a hunter's fixtures of 2026-11-16 and 2026-11-23 and two exports of
-- 2026-12-05 hold (the Superior Healing Potion's line is the later one; it restored 700 to
-- 900 in November). Two cases are bags that hunter carried: at 37 with three tiers of healing
-- potion, and at 54 with two of the best, a full stack of the next and one more beside it,
-- which is the case the piles are for. The other items are made up for what no recording
-- holds: a potion for both pools, one whose line names health and is no healing potion, two
-- ranks of one potion at one level. Nothing here was seen in a retail client; the retail run
-- only says that the rule asks nothing a retail client lacks.
--
-- Real code: the addon's item side, core and features/DebugFrame.lua, Blizzard's base files
-- from the mirror.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local ON_USE = 44
    local function Potion(name, level, minLevel, price, spellName, spellID, line)
        return { name = name, quality = 1, level = level, minLevel = minLevel, type = "Consumable", subType = "Potions",
            stack = 5, equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = price, classID = 0, subClassID = 1,
            spell = { name = spellName, id = spellID },
            tooltip = { { text = line, type = ON_USE, r = 0, g = 1, b = 0, spellID = spellID } } }
    end

    local HEALING, GREATER, SUPERIOR, MAJOR = 929, 1710, 3928, 13446
    local LESSER_MANA, MANA, DISCOLORED, SWIM = 3385, 3827, 4596, 6372
    local REJUVENATION, VIGOR, RANK_ONE, RANK_TWO, BREAD = 960102, 960103, 960104, 960105, 960106
    local ITEMS = {
        [HEALING] = Potion("Healing Potion", 22, 12, 75, "Healing Potion", 441, "Use: Restores 280 to 360 health."),
        [GREATER] = Potion("Greater Healing Potion", 31, 21, 125, "Healing Potion", 2024, "Use: Restores 455 to 585 health."),
        [SUPERIOR] = Potion("Superior Healing Potion", 45, 35, 250, "Healing Potion", 4042, "Use: Restores 875 to 1,125 health."),
        [MAJOR] = Potion("Major Healing Potion", 55, 45, 1000, "Healing Potion", 17534, "Use: Restores 1,312 to 2,188 health."),
        [LESSER_MANA] = Potion("Lesser Mana Potion", 24, 14, 30, "Restore Mana", 438, "Use: Restores 280 to 360 mana."),
        [MANA] = Potion("Mana Potion", 32, 22, 120, "Restore Mana", 2023, "Use: Restores 455 to 585 mana."),
        [DISCOLORED] = Potion("Minor Discolored Healing Potion", 15, 5, 25, "Minor Discolored Healing Potion", 1244863,
            "Use: Restores 150 to 170 health instantly; however you also suffer 75% of that amount over time.\r\n\r\n" ..
            "The symptoms of this effect can manifest as either a 6 sec poison or a 12 sec disease."),
        [SWIM] = Potion("Swim Speed Potion", 20, 10, 35, "Swim Speed", 7840, "Use: Increases swim speed by 100% for 20 sec."),
        -- Made up from here on.
        [REJUVENATION] = Potion("Test Rejuvenation Potion", 22, 12, 75, "Rejuvenation", 960202,
            "Use: Restores 90 to 150 mana and health."),
        [VIGOR] = Potion("Test Vigor Potion", 15, 5, 25, "Vigor", 960203, "Use: Increases your health by 300 for 60 sec."),
        [RANK_ONE] = Potion("Test Ranked Potion", 22, 12, 75, "Ranked Potion", 960204, "Use: Restores 1,200 health."),
        [RANK_TWO] = Potion("Test Ranked Potion", 22, 12, 75, "Ranked Potion", 960205, "Use: Restores 1,500 health."),
        [BREAD] = { name = "Test Bread", quality = 1, level = 15, minLevel = 5, type = "Consumable",
            subType = "Food & Drink", stack = 20, equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = 6, classID = 0, subClassID = 5,
            tooltip = { { text = "Use: Restores 243 health over 21 sec.  Must remain seated while eating.", type = ON_USE,
                r = 0, g = 1, b = 0 } } },
    }

    local function Start(flavor, level)
        local bags = {}
        local toon = { name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER", race = "Dwarf",
            faction = "Alliance", level = level }
        local game = H.StockGame(toon, ITEMS)
        local hyperlink = game.names["C_TooltipInfo.GetHyperlink"]
        local function Pile(bag, slot)
            return bag == 0 and bags[slot] or nil
        end
        local function Place(location)
            if type(location) == "table" and location.IsBagAndSlot and location:IsBagAndSlot() then
                local pile = Pile(location:GetBagAndSlot())
                return pile and pile.id or nil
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
        game:Set("C_Container.GetContainerNumSlots", function(bag) return bag == 0 and #bags or 0 end)
        game:Set("C_Container.GetContainerItemID", function(bag, slot) return Pile(bag, slot) and Pile(bag, slot).id or nil end)
        game:Set("C_Container.GetContainerItemLink", function(bag, slot)
            return Pile(bag, slot) and game.Link(Pile(bag, slot).id) or nil
        end)
        game:Set("C_Container.GetContainerItemInfo", function(bag, slot)
            local pile = Pile(bag, slot)
            return pile and { itemID = pile.id, stackCount = pile.count, hyperlink = game.Link(pile.id), isLocked = false,
                quality = 1, isReadable = false, hasLoot = false, isBound = false } or nil
        end)
        game:Set("C_Container.GetContainerItemPurchaseInfo", function() return nil end)
        game:Set("C_Container.GetContainerItemQuestInfo", function() return { isQuestItem = false, isActive = false } end)
        game:Set("C_TooltipInfo.GetBagItem", function(bag, slot)
            return Pile(bag, slot) and hyperlink(game.Link(Pile(bag, slot).id)) or nil
        end)
        game:Set("C_Item.GetItemCount", function(itemID)
            local count = 0
            for _, stack in ipairs(bags) do
                count = count + (stack.id == itemID and stack.count or 0)
            end
            return count
        end)
        -- What the rest of the export asks for and this client has no answer to.
        game:Set("C_AddOns.GetAddOnInfo", function(name) return name, name, "", true, nil, "INSECURE" end)
        game:Set("PLAYER_FACTION_GROUP", { [0] = "Horde", [1] = "Alliance" })
        game:Set("C_Spell.GetSpellDescription", function(spellID)
            for _, item in pairs(ITEMS) do
                if item.spell and item.spell.id == spellID then
                    return (item.tooltip[1].text:gsub("^Use: ", ""))
                end
            end
        end)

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

        local world = { client = client, refreshes = 0, config = client.env.CaerdonWardrobeConfig }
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
            return status, item:GetPotionInfo()
        end
        -- bags: { { itemID, count }, ... }, the piles in the backpack's slots in that order.
        function world.Carry(stacks)
            bags = {}
            for index, stack in ipairs(stacks) do
                bags[index] = { id = stack[1], count = stack[2] }
            end
            client:Fire("BAG_UPDATE_DELAYED")
            client:Tick(5)
        end
        -- The item by its ID alone: a copy that lies in no bag slot.
        function world.Status(itemID)
            return Judge(Loaded(client.env.CaerdonItem:CreateFromItemID(itemID)))
        end
        -- The pile in a slot of the backpack.
        function world.Slot(slot)
            return Judge(Loaded(client.env.CaerdonItem:CreateFromBagAndSlot(0, slot)))
        end
        function world.Refresh()
            core:RefreshItems("test")
            client:Tick(5)
        end
        -- The export's potion section, its lines joined: of an item, or of the pile in a slot.
        function world.Export(itemID, slot)
            local feature = core:GetFeature("DebugFrame")
            local item = slot and client.env.CaerdonItem:CreateFromBagAndSlot(0, slot) or
                client.env.CaerdonItem:CreateFromItemID(itemID)
            local payload = feature:BuildClipboardPayload(Loaded(item))
            local section, inside = {}, false
            for line in (payload .. "\n"):gmatch("(.-)\n") do
                if line == "[Potions]" then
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
    -- Forever, level 54: two of the best, a full stack of the next, one more beside it
    ------------------------------------------------------------------------------------
    do
        local world = Start("forever", 54)
        Equal(world.config.Icon.ShowOutgrownPotions, true, "the option is on by default")
        world.Carry({ { MAJOR, 2 }, { SUPERIOR, 5 }, { SUPERIOR, 1 }, { BREAD, 4 } })

        -- The spare pile first: it must not hand its verdict to the pile that is kept.
        local plain = (world.Slot(1))
        Check(plain ~= "sellable", "the two Major are kept (" .. tostring(plain) .. ")")
        local status, info = world.Slot(3)
        Equal(status, "sellable", "the one Superior beside a full stack is outgrown")
        Equal(info.reason, "2 better of this kind in the bags, and larger piles of its own make up the 5 kept",
            "and says why")
        status, info = world.Slot(2)
        Equal(status, plain, "the full stack of Superior is kept")
        Equal(info.reason, "2 better of this kind in the bags; this pile is one that makes up the 5 kept", "and says why")
        Equal(info.amount, 1125, "an amount with a separator is read whole")
        -- And the other way round after a refresh.
        world.Refresh()
        Equal((world.Slot(2)), plain, "judged first: the full stack is kept")
        Equal((world.Slot(3)), "sellable", "judged second: the one beside it is outgrown")
        -- A copy that lies in no bag slot is the item, which two better do not make outgrown.
        status, info = world.Status(SUPERIOR)
        Equal(status, plain, "a Superior that is no pile in the bags is not outgrown by two better")
        Equal(info.reason, "2 better of this kind in the bags, and it takes 5", "and says how many it takes")

        -- The export of the spare pile.
        local section = world.Export(nil, 3)
        Check(section:find("Better Pieces Carried: 2", 1, true) ~= nil, "export: the better pieces (" .. section .. ")")
        Check(section:find("Major Healing Potion x2 (item 13446, requires 45, restores 2188)", 1, true) ~= nil,
            "export: each better potion")
        Check(section:find("bag 0 slot 2: x5, kept", 1, true) ~= nil, "export: the pile that is kept")
        Check(section:find("bag 0 slot 3: x1, outgrown (this copy)", 1, true) ~= nil, "export: the pile that is not")
        Check(section:find("Outdated: true", 1, true) ~= nil, "export: the verdict")

        -- A potion drunk that moves no pile's verdict judges nothing again.
        local before = world.refreshes
        world.Carry({ { MAJOR, 2 }, { SUPERIOR, 4 }, { SUPERIOR, 1 }, { BREAD, 4 } })
        Equal(world.refreshes, before, "a Superior drunk from the stack: nothing is judged again")
        world.Carry({ { MAJOR, 1 }, { SUPERIOR, 4 }, { SUPERIOR, 1 }, { BREAD, 4 } })
        Equal(world.refreshes, before, "a Major drunk, one and four are five: nothing is judged again")
        Equal((world.Slot(3)), "sellable", "and the one Superior is still outgrown")

        -- One more, and the stack no longer makes up five: the pile beside it is kept again.
        world.Carry({ { MAJOR, 1 }, { SUPERIOR, 3 }, { SUPERIOR, 1 }, { BREAD, 4 } })
        Check(world.refreshes > before, "one and three are four: the items are judged again")
        Equal((world.Slot(3)), plain, "one and three are four: the one Superior is kept")

        -- The best potion carried is kept, however much of it there is.
        before = world.refreshes
        world.Carry({ { SUPERIOR, 5 }, { SUPERIOR, 5 }, { SUPERIOR, 1 }, { BREAD, 4 } })
        Equal((world.Slot(1)), plain, "the best potion: its first stack is kept")
        Equal((world.Slot(3)), plain, "the best potion: and so is an eleventh piece")

        -- Two piles of one size: the one in the earlier slot is kept.
        world.Carry({ { MAJOR, 2 }, { SUPERIOR, 3 }, { SUPERIOR, 3 }, { BREAD, 4 } })
        Equal((world.Slot(2)), plain, "two piles of three: the first is kept")
        Equal((world.Slot(3)), "sellable", "two piles of three: the second is outgrown")

        -- The larger pile is kept wherever it lies.
        world.Carry({ { MAJOR, 2 }, { SUPERIOR, 1 }, { SUPERIOR, 5 }, { BREAD, 4 } })
        Equal((world.Slot(2)), "sellable", "the small pile first in the bags: it is the one outgrown")
        Equal((world.Slot(3)), plain, "the small pile first in the bags: the full stack is kept")

        -- A full stack of the best: every pile below it is outgrown, and so is the item.
        world.Carry({ { MAJOR, 5 }, { SUPERIOR, 5 }, { SUPERIOR, 1 }, { BREAD, 4 } })
        Equal((world.Slot(2)), "sellable", "five better: the full stack below is outgrown")
        Equal((world.Slot(3)), "sellable", "five better: and the one beside it")
        status, info = world.Status(SUPERIOR)
        Equal(status, "sellable", "five better: and a Superior that is no pile in the bags")
        Equal(info.reason, "5 better of this kind in the bags", "five better: and says why")

        -- The option.
        world.Carry({ { MAJOR, 2 }, { SUPERIOR, 5 }, { SUPERIOR, 1 }, { BREAD, 4 } })
        Equal((world.Slot(3)), "sellable", "option on: outgrown")
        world.config.Icon.ShowOutgrownPotions = false
        world.Refresh()
        status, info = world.Slot(3)
        Equal(status, plain, "option off: no sellable icon")
        Equal(info.isOutdated, true, "option off: the export still has the rule's answer")
        world.config.Icon.ShowOutgrownPotions = true
        world.Refresh()
        Equal((world.Slot(3)), "sellable", "option on again: outgrown")
        Equal((world.Slot(2)), plain, "option on again: and the full stack kept")

        world.NoErrors("forever, 54")
    end

    ------------------------------------------------------------------------------------
    -- Forever, level 37: three tiers of healing potion and two of mana potion
    ------------------------------------------------------------------------------------
    do
        local world = Start("forever", 37)
        world.Carry({ { HEALING, 5 }, { HEALING, 3 }, { GREATER, 3 }, { SUPERIOR, 3 }, { LESSER_MANA, 5 }, { MANA, 1 },
            { SWIM, 2 }, { BREAD, 4 } })

        local plain = (world.Slot(4))
        Check(plain ~= "sellable", "the best healing potion is not for sale (" .. tostring(plain) .. ")")

        local status, info = world.Slot(1)
        Equal(status, "sellable", "a stack of Healing Potions with six better carried is outgrown")
        Equal((world.Slot(2)), "sellable", "and so is the pile beside it")
        Equal(info.betterPieces, 6, "the six are counted: three Superior, three Greater")
        Equal(info.betterItems[1].potion.itemID, SUPERIOR, "the best of them is named first")
        Equal(info.reason, "6 better of this kind in the bags", "and the reason says so")
        Equal(info.kind, "healing", "a healing potion by its line")
        Equal(info.amount, 360, "its amount is the upper end of what it restores")
        Equal(info.spellName, "Healing Potion", "its kind is its use spell's name")
        Equal((world.Status(HEALING)), "sellable", "a Healing Potion that is no pile in the bags is outgrown as well")

        status, info = world.Slot(3)
        Equal(status, plain, "three Greater with three Superior carried are kept: the two make up the five")
        Equal(info.isOutdated, false, "and are not outgrown")

        status, info = world.Slot(5)
        Equal(status, plain, "five Lesser Mana with one Mana Potion carried are kept")
        Equal(info.kind, "mana", "a mana potion by its line")
        Equal(info.betterPieces, 1, "the one better potion is counted")
        Equal((world.Slot(6)), plain, "the best mana potion is kept")
        Equal(select(2, world.Slot(6)).reason, "nothing better of this kind in the bags", "and says why")

        -- What is no healing or mana potion has no verdict here.
        status, info = world.Slot(7)
        Equal(info, nil, "a potion with no restore line is none of this rule's")
        Equal(status, plain, "and reads as before")
        status, info = world.Slot(8)
        Equal(info, nil, "food is none of this rule's")
        Check(status ~= "sellable", "and a healing potion is no better food")
        local bread = world.client.env.CaerdonItem:CreateFromItemID(BREAD):GetFoodDrinkInfo()
        Equal(bread and bread.reason, "nothing better of this kind in the bags", "the food rule sees no potion")
        Equal(world.client.env.CaerdonItem:CreateFromItemID(HEALING):GetFoodDrinkInfo(), nil,
            "and a potion is no food to it")

        -- The export.
        local section = world.Export(HEALING)
        Check(section:find("Kind: healing", 1, true) ~= nil, "export: the kind (" .. section .. ")")
        Check(section:find("Use Spell: Healing Potion (spell 441)", 1, true) ~= nil, "export: the use spell")
        Check(section:find("Better Pieces Carried: 6", 1, true) ~= nil, "export: the pieces")
        Check(section:find("Superior Healing Potion x3 (item 3928, requires 35, restores 1125)", 1, true) ~= nil,
            "export: each better potion")
        Check(section:find("This Copy: in no bag slot that is carried; judged as the item", 1, true) ~= nil,
            "export: a copy that is no pile says so")
        Check(section:find("Mana Pool", 1, true) == nil, "export: nothing about mana on a healing potion")
        section = world.Export(LESSER_MANA)
        Check(section:find("Toon's Mana Pool (UnitPowerMax, Mana): 1000", 1, true) ~= nil,
            "export: a mana potion says what the client answers for the toon's mana (" .. section .. ")")
        Check(section:find("Toon's Power Type (UnitPowerType): MANA", 1, true) ~= nil, "export: and its power type")
        section = world.Export(SWIM)
        Check(section:find("Kind: none", 1, true) ~= nil, "export: a potion of another sort says it has no restore line (" ..
            section .. ")")

        -- Four more Mana Potions are bought: the Lesser ones are outgrown.
        local before = world.refreshes
        world.Carry({ { HEALING, 5 }, { HEALING, 3 }, { GREATER, 3 }, { SUPERIOR, 3 }, { LESSER_MANA, 5 }, { MANA, 5 },
            { SWIM, 2 }, { BREAD, 4 } })
        Check(world.refreshes > before, "a stack of Mana Potions: the items are judged again")
        Equal((world.Slot(5)), "sellable", "a stack of Mana Potions: the Lesser ones are outgrown")
        Equal((world.Slot(3)), plain, "a stack of Mana Potions: mana potions are nothing to a healing potion")

        -- A potion the toon cannot drink yet is not better, and is not outgrown.
        world.Carry({ { HEALING, 5 }, { HEALING, 2 }, { MAJOR, 5 } })
        status, info = world.Slot(2)
        Equal(status, plain, "a stack for later: potions the toon cannot drink yet make nothing outgrown")
        Equal(info.betterPieces, 0, "a stack for later: and are not counted")
        Equal(select(2, world.Slot(3)).reason, "not usable yet", "a stack for later: and has its own reason")

        -- Only potions with the same use spell are of one kind.
        world.Carry({ { DISCOLORED, 5 }, { VIGOR, 2 }, { REJUVENATION, 2 }, { SUPERIOR, 5 }, { MANA, 5 } })
        status, info = world.Slot(1)
        Equal(status, plain, "another use spell: a potion with a drawback is not a lesser Healing Potion")
        Equal(info.betterPieces, 0, "another use spell: nothing is better than it")
        status, info = world.Slot(2)
        Equal(info and info.kind, "healing", "a line that names health reads as one that restores it")
        Equal(status, plain, "another use spell: and such a potion is still compared with nothing")
        status, info = world.Slot(3)
        Equal(status, plain, "both pools: left alone")
        Equal(info.reason, "restores health and mana; left alone", "both pools: and says so")

        world.NoErrors("forever, 37")
    end

    ------------------------------------------------------------------------------------
    -- Retail: two ranks of one potion at one level
    ------------------------------------------------------------------------------------
    do
        local world = Start("retail", 37)
        world.Carry({ { RANK_ONE, 10 }, { RANK_ONE, 2 }, { RANK_TWO, 4 } })
        local plain = (world.Slot(3))
        local status, info = world.Slot(1)
        Equal(info.amount, 1200, "retail: an amount with a separator is read whole")
        Equal(status, plain, "retail: four of the better rank keep the larger pile of the lesser")
        Equal((world.Slot(2)), "sellable", "retail: and the smaller pile is outgrown")
        world.Carry({ { RANK_ONE, 10 }, { RANK_ONE, 2 }, { RANK_TWO, 5 } })
        status, info = world.Slot(1)
        Equal(status, "sellable", "retail: five of the better rank at the same level make every pile of the lesser outgrown")
        Equal(info.betterItems[1].potion.amount, 1500, "retail: better by its amount")
        Check((world.Slot(3)) ~= "sellable", "retail: the better rank is kept")
        world.NoErrors("retail")
    end
end
