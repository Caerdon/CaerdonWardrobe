-- The food a hunter keeps for the pet (CaerdonFoodDrink.lua).
--
-- A hunter's food used to be kept whenever it sat within 20 item levels of the toon, however
-- much of it there was and whatever the pet eats. On a client that says what the pet eats
-- (C_PetInfo.CanPetEatItem, WoW Forever) the kinds kept for it are chosen instead from all
-- that is carried and that it eats, raw meat included: the best 4 pieces that fit in one or
-- two kinds, a piece counting for the square of its item level, so a second kind only while
-- the best is down to its last few. A kind that would be sent to another toon as an ingredient
-- is not taken as the second one. Any other food is judged as for another class. Without the
-- answer (retail, or no pet seen yet) the level gap still decides.
--
-- The game is hand-made. Seen in a Forever client (1.60.1.70959, a hunter with a level 32 pet
-- that eats meat and fish): that the client answers true for a raw meat, and the bags of the
-- last case below. Not seen: what it answers for bread, or with no pet out.
--
-- Real code: the addon's item side and core, Blizzard's base files from the mirror.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local TOON = { name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER", race = "Dwarf",
        faction = "Alliance", level = 33 }

    local ON_USE = 44
    local function Food(name, level, minLevel, amount)
        return { name = name, quality = 1, level = level, minLevel = minLevel, type = "Consumable",
            subType = "Food & Drink", stack = 20, price = 25, classID = 0, subClassID = 5,
            tooltip = { { text = ("Use: Restores %d health over 27 sec.  Must remain seated while eating."):format(amount),
                type = ON_USE, r = 0, g = 1, b = 0 } } }
    end
    local function Meat(name, level)
        return { name = name, quality = 1, level = level, minLevel = 0, type = "Tradeskill", subType = "Cooking",
            stack = 20, price = 10, classID = 7, subClassID = 8 }
    end

    -- Food with an extra effect: more numbers on its line than an amount and a duration.
    local function BuffFood(name, level, minLevel, amount, effect)
        local food = Food(name, level, minLevel, amount)
        food.tooltip[1].text = ("Use: Restores %d health over 27 sec.  Must remain seated while eating.  If you spend at least 10 seconds eating you will become well fed and gain %s for 15 min.")
            :format(amount, effect)
        return food
    end

    local BREAD, OLD_BREAD, KABOB = 960001, 960002, 960003
    local PIE, ROLL, QUAIL, CONJURED, STEW, SOUP = 960004, 960005, 960006, 960007, 960008, 960009
    local LEG, CROC, BEAR, BOAR = 960011, 960012, 960013, 960014
    local TIGER, WOLF, SPIDER, CLAM = 960015, 960016, 960017, 960018
    local ITEMS = {
        [BREAD] = Food("Spice Bread", 35, 25, 841),
        [OLD_BREAD] = Food("Old Bread", 15, 5, 243),
        [KABOB] = Food("Rat Kabob", 15, 5, 234),
        -- As good as each other: the same required level and amount.
        [PIE] = Food("Cherry Pie", 35, 25, 841),
        [ROLL] = Food("Sweet Roll", 35, 25, 841),
        [QUAIL] = Food("Roast Quail", 35, 25, 841),
        [CONJURED] = Food("Conjured Roll", 35, 25, 841),
        [STEW] = BuffFood("Hearty Stew", 35, 25, 841, "6 Stamina"),
        [SOUP] = BuffFood("Clear Soup", 35, 25, 841, "6 Spirit"),
        [LEG] = Meat("Spider Leg", 25),
        [CROC] = Meat("Crocolisk Meat", 23),
        [BEAR] = Meat("Bear Meat", 21),
        [BOAR] = Meat("Boar Meat", 5),
        [TIGER] = Meat("Tiger Meat", 30),
        [WOLF] = Meat("Wolf Flank", 19),
        [SPIDER] = Meat("Spider Meat", 15),
        [CLAM] = Meat("Clam Meat", 14),
    }
    -- The pet eats meat: the kabob and the raw meats, not bread.
    ITEMS[CONJURED].price = 0
    local EATS = { [KABOB] = true, [QUAIL] = true, [LEG] = true, [CROC] = true, [BEAR] = true, [BOAR] = true, [TIGER] = true,
        [WOLF] = true, [SPIDER] = true, [CLAM] = true }

    -- saved, professions: another toon's recordings and ranks from its own sessions
    -- (CaerdonRecipeData, CaerdonProfessionData).
    local function Start(flavor, saved, professions, toon)
        local bags, petOut, asked = {}, false, 0
        local game = H.StockGame(toon or TOON, ITEMS)
        -- A stack in its bag slot, for the item the food module makes of a kind it asks about.
        local function Place(location)
            if type(location) == "table" and location.IsBagAndSlot and location:IsBagAndSlot() then
                local bag, slot = location:GetBagAndSlot()
                return bag == 0 and bags[slot] and bags[slot].id or nil
            end
        end
        game:Set("C_Item.DoesItemExist", function(location) return Place(location) ~= nil end)
        game:Set("C_Item.GetItemLink", function(location) return Place(location) and game.Link(Place(location)) end)
        game:Set("C_Item.GetItemID", function(location) return Place(location) end)
        game:Set("C_Item.GetItemName", function(location) return Place(location) and ITEMS[Place(location)].name end)
        game:Set("C_Item.IsBound", function() return false end)
        game:Set("C_Container.GetContainerNumSlots", function(bag) return bag == 0 and #bags or 0 end)
        game:Set("C_Container.GetContainerItemID", function(bag, slot) return bag == 0 and bags[slot] and bags[slot].id or nil end)
        game:Set("C_Container.GetContainerItemLink", function(bag, slot)
            return bag == 0 and bags[slot] and game.Link(bags[slot].id) or nil
        end)
        game:Set("C_Item.GetItemCount", function(itemID)
            local count = 0
            for _, stack in ipairs(bags) do
                count = count + (stack.id == itemID and stack.count or 0)
            end
            return count
        end)
        game:Set("UnitExists", function(unit) return unit ~= "pet" or petOut end)
        if flavor == "forever" then
            game:Set("C_PetInfo.CanPetEatItem", function(itemID)
                asked = asked + 1
                return petOut and EATS[itemID] == true
            end)
            game:Set("C_PetInfo.GetPetFoodTypes", function() return petOut and { "Meat" } or {} end)
            game:Set("C_PetInfo.GetPetHappiness", function()
                if petOut then
                    return 3, 125, 20
                end
            end)
        end

        local client = H.Client.New({ flavor = flavor, provider = game })
        game.client = client
        H.LoadBlizzardBase(client)
        local namespace = H.LoadAddon(client, "CaerdonWardrobe", H.addonDir)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/Config.lua", namespace)
        rawset(client.env, "CaerdonWardrobeConfig", H.DeepCopy(namespace:GetDefaultConfig()))
        if saved then
            rawset(client.env, "CaerdonRecipeData", H.DeepCopy(saved))
            rawset(client.env, "CaerdonProfessionData", H.DeepCopy(professions))
        end
        client:Fire("ADDON_LOADED", "CaerdonWardrobe")
        client:Fire("VARIABLES_LOADED")
        client:Fire("PLAYER_LOGIN")
        client:Fire("PLAYER_ENTERING_WORLD", true, false)
        client:Tick(40)
        Equal(#client.errors, 0, flavor .. ": no error reached the error handler at the start")

        local world = { client = client, refreshes = 0 }
        local core = client.env.CaerdonWardrobe
        local refreshItems = core.RefreshItems
        function core:RefreshItems(...)
            world.refreshes = world.refreshes + 1
            return refreshItems(self, ...)
        end

        -- bags: { { itemID, count }, ... }, as the toon carries them.
        function world.Carry(stacks)
            bags = {}
            for index, stack in ipairs(stacks) do
                bags[index] = { id = stack[1], count = stack[2] }
            end
            client:Fire("BAG_UPDATE_DELAYED")
            client:Tick(5)
        end
        function world.Pet(out)
            petOut = out
            client:Fire("UNIT_PET", "player")
            client:Tick(5)
        end
        function world.Asked() return asked end
        function world.Status(itemID)
            local item = client.env.CaerdonItem:CreateFromItemID(itemID)
            local loaded = false
            item:ContinueOnItemLoad(function() loaded = true end)
            client:TickUntil(function() return loaded end, 10)
            local ready, status
            client:TickUntil(function()
                ready, status = item:GetCaerdonStatus()
                return ready
            end, 10)
            return status, item:GetFoodDrinkInfo()
        end
        function world.Kept(itemID)
            local state = client.env.CaerdonFoodDrink:GetPetFoodDebugState(itemID)
            return state and state.judged and state.kept
        end
        -- The export's rows of what is carried that the pet eats.
        function world.Carried()
            local state = client.env.CaerdonFoodDrink:GetPetFoodDebugState(nil)
            return state and state.carried and table.concat(state.carried, "; ") or ""
        end
        return world
    end

    local BAGS = { { BREAD, 11 }, { OLD_BREAD, 4 }, { KABOB, 7 }, { LEG, 7 }, { CROC, 6 }, { BEAR, 2 }, { BOAR, 12 } }

    ------------------------------------------------------------------------------------
    -- Forever: the client says what the pet eats
    ------------------------------------------------------------------------------------
    do
        local world = Start("forever")
        world.Carry(BAGS)

        -- No pet has been out: the level gap decides, as before (15 is within 20 of 33).
        local status, info = world.Status(KABOB)
        Equal(status, "collected", "no pet seen: food within the level gap is kept")
        Check(info.reason:find("hunter's pet still eats this", 1, true) ~= nil, "no pet seen: and the level gap is the reason")
        Equal((world.Status(OLD_BREAD)), "collected", "no pet seen: bread within the gap is kept too")
        Equal(world.Asked(), 0, "no pet seen: the client is not asked what a pet eats")

        -- The pet comes out. The best meat is kept; the kabob is no longer needed.
        local before = world.refreshes
        world.Pet(true)
        Check(world.refreshes > before, "pet out: the kinds kept for it are new, so the items are judged again")
        status, info = world.Status(KABOB)
        Equal(status, "sellable", "pet out: food the pet has better than is outdated")
        Equal(info.reason, "better one carried, and the pet has better food", "pet out: and says why")
        status, info = world.Status(OLD_BREAD)
        Equal(status, "sellable", "pet out: food the pet does not eat is judged as for another class")
        Equal(info.reason, "better one carried, and the pet does not eat it", "pet out: and says why")
        Equal((world.Status(BREAD)), "collected", "pet out: the toon's best food stays")
        Equal(world.Kept(LEG), true, "pet out: the highest meat is kept")
        Equal(world.Kept(CROC), false, "pet out: and not the next one, since there are pieces enough of the first")
        Equal(world.Kept(BEAR), false, "pet out: nor a third kind")
        Equal(world.Kept(BOAR), false, "pet out: nor twelve pieces far below")
        -- The ingredient rule asks this before it calls a raw meat outgrown.
        local food = world.client.env.CaerdonFoodDrink
        Check(food:IsKeptForPet(LEG) == true and food:IsKeptForPet(BEAR) == false and food:IsKeptForPet(BREAD) == false,
            "pet out: the kept kinds are told to the ingredient rule")
        -- Raw meat is not food to this module and gets no verdict from it, kept or not.
        Check((world.Status(BEAR)) ~= "sellable", "pet out: raw meat that is not kept is not marked by this rule")

        -- The pet goes away (dismissed, or the toon mounts): nothing changes.
        before = world.refreshes
        world.Pet(false)
        Equal(world.refreshes, before, "pet away: what it eats is remembered, nothing is judged again")
        Equal((world.Status(KABOB)), "sellable", "pet away: the verdict stays")
        Equal(world.Kept(LEG), true, "pet away: and so do the kept kinds")
        world.Pet(true)
        Equal(world.refreshes, before, "pet back: the same kinds, nothing is judged again")

        -- The meats are used up: the kabob is the best the pet has, and is kept.
        before = world.refreshes
        world.Carry({ { BREAD, 11 }, { OLD_BREAD, 4 }, { KABOB, 7 }, { BOAR, 12 } })
        Check(world.refreshes > before, "meats gone: the kept kinds changed, so the items are judged again")
        status, info = world.Status(KABOB)
        Equal(status, "collected", "meats gone: the kabob is kept for the pet")
        Equal(info.reason, "better food carried, but this is kept for the pet", "meats gone: and says why")
        Equal(world.Kept(BOAR), false, "meats gone: and there is enough of it, so nothing beside it")

        -- A second kind is kept only while the best is down to its last few pieces.
        world.Carry({ { BREAD, 11 }, { LEG, 4 }, { CROC, 6 } })
        Equal(world.Kept(LEG), true, "four pieces: kept")
        Equal(world.Kept(CROC), false, "four pieces: and they are enough, nothing beside them")
        world.Carry({ { BREAD, 11 }, { LEG, 3 }, { CROC, 6 } })
        Equal(world.Kept(LEG), true, "three pieces: kept")
        Equal(world.Kept(CROC), true, "three pieces: with a second kind beside them")

        -- A full stack needs no second kind.
        world.Carry({ { BREAD, 11 }, { KABOB, 7 }, { LEG, 20 }, { CROC, 6 } })
        Equal(world.Kept(LEG), true, "a full stack: kept")
        Equal(world.Kept(CROC), false, "a full stack: and nothing beside it")
        Equal((world.Status(KABOB)), "sellable", "a full stack: the kabob is outdated")

        -- A piece or two of the best food does not cost a stack of good food its place.
        world.Carry({ { BREAD, 11 }, { LEG, 1 }, { CROC, 2 }, { BEAR, 20 } })
        Equal(world.Kept(LEG), true, "crumbs: the single best piece is kept")
        Equal(world.Kept(BEAR), true, "crumbs: with the stack below it")
        Equal(world.Kept(CROC), false, "crumbs: and not the two pieces between")

        -- A change in the bags that leaves the kept kinds as they are judges nothing again.
        before = world.refreshes
        world.Carry({ { BREAD, 11 }, { LEG, 1 }, { CROC, 2 }, { BEAR, 19 } })
        Equal(world.refreshes, before, "a piece fed: the same kinds, nothing is judged again")

        -- The level outweighs the count. These are a Forever hunter's bags, where a plain count
        -- of item levels kept ten pieces of level 14 and dropped the four of level 30.
        world.Carry({ { BREAD, 11 }, { TIGER, 4 }, { CROC, 6 }, { BEAR, 2 }, { WOLF, 5 }, { SPIDER, 9 }, { KABOB, 7 },
            { CLAM, 10 }, { BOAR, 12 } })
        Equal(world.Kept(TIGER), true, "level before count: four pieces of the best food are kept")
        Equal(world.Kept(CROC), false, "level before count: and are enough, so the six of the next are not")
        Equal(world.Kept(CLAM), false, "level before count: ten pieces far below take no place")
        -- The second kind is the higher one too, where it has the pieces to fill up with.
        world.Carry({ { BREAD, 11 }, { TIGER, 2 }, { CROC, 6 }, { BEAR, 20 } })
        Equal(world.Kept(TIGER), true, "the second kind: the best food is kept")
        Equal(world.Kept(CROC), true, "the second kind: with the six of the next level")
        Equal(world.Kept(BEAR), false, "the second kind: and not the stack below them")

        Equal(#world.client.errors, 0, "forever: no error reached the error handler")
        for _, message in ipairs(world.client.errors) do
            print("        error: " .. tostring(message))
        end
    end

    ------------------------------------------------------------------------------------
    -- Forever: a kind another toon gets skill from is not kept as the second one
    ------------------------------------------------------------------------------------
    do
        -- Another toon of the realm cooks: a recipe not learned yet takes the clam meat, one
        -- that still gives it skill takes the spider leg.
        local saved = {
            globalRecipeNameToID = {},
            Farrealm = {
                Dorn = { knownRecipes = {}, scannedProfessions = {}, tools = {}, recipes = {
                    Cooking = { skillLine = 185, rank = 5, maxRank = 75, line = "Cooking", complete = true, build = "70938",
                        recipes = {
                            [9501] = { name = "Clam Chowder", learned = false, difficulty = 0, maxTrivialLevel = 170,
                                reagents = { [CLAM] = 1 } },
                            [9502] = { name = "Spider Cake", learned = true, difficulty = 0, maxTrivialLevel = 150,
                                reagents = { [LEG] = 1 } },
                        } },
                } },
            },
        }
        local professions = { Farrealm = { Dorn = { Cooking = { skillLevel = 5 } } } }
        local world = Start("forever", saved, professions)
        local iconConfig = world.client.env.CaerdonWardrobeConfig.Icon
        world.Carry({ { BREAD, 11 }, { LEG, 14 }, { CLAM, 10 } })
        world.Pet(true)

        -- Enough of the best food: the clam meat is no pet food, in the bags as in the bank.
        Equal(world.Kept(LEG), true, "enough: the best food is kept")
        Equal(world.Kept(CLAM), false, "enough: and the meat far below takes no place beside it")
        Equal((world.Status(CLAM)), "send", "enough: so it is one to send to the toon that gets skill from it")
        Equal((world.Status(LEG)), "", "enough: the pet's best food is not, whatever another toon would make of it")

        -- The best food is down to two pieces. The clam meat would fill them up best, and goes
        -- to the other toon instead; the next kind takes the place.
        world.Carry({ { BREAD, 11 }, { LEG, 2 }, { CLAM, 10 }, { BOAR, 12 } })
        Equal(world.Kept(LEG), true, "the last few: the best food is kept")
        Equal(world.Kept(CLAM), false, "the last few: a kind to send is not the second one")
        Equal(world.Kept(BOAR), true, "the last few: the next kind is")
        Equal((world.Status(CLAM)), "send", "the last few: and the kind to send has the mail icon")
        Check(world.Carried():find("one to send to another toon, so not the second kind: Clam Meat x10", 1, true) ~= nil,
            "the last few: the export says why it was passed over (" .. world.Carried() .. ")")

        -- With nothing sent to other toons it is the pet's again.
        iconConfig.ShowIngredientsForOtherToons = false
        world.client.env.CaerdonWardrobe:RefreshItems("test")
        Equal(world.Kept(CLAM), true, "option off: the clam meat is the second kind")
        Equal(world.Kept(BOAR), false, "option off: and the meat below it is not")
        Equal((world.Status(CLAM)), "", "option off: with no icon")
        iconConfig.ShowIngredientsForOtherToons = true
        world.client.env.CaerdonWardrobe:RefreshItems("test")
        Equal(world.Kept(CLAM), false, "option on again: one to send once more")

        -- The pet's best kind stays its food, though another toon would take it.
        world.Carry({ { BREAD, 11 }, { CLAM, 2 }, { BOAR, 12 } })
        Equal(world.Kept(CLAM), true, "the best kind: kept for the pet")
        Equal(world.Kept(BOAR), true, "the best kind: with the next one beside its two pieces")
        Equal((world.Status(CLAM)), "", "the best kind: and not one to send")

        Equal(#world.client.errors, 0, "another toon: no error reached the error handler")
        for _, message in ipairs(world.client.errors) do
            print("        error: " .. tostring(message))
        end
    end

    ------------------------------------------------------------------------------------
    -- Food as good as each other: one is kept, the one there is most of
    ------------------------------------------------------------------------------------
    do
        -- A Forever hunter's bags: three foods of one level and amount, and the pet eats one.
        local world = Start("forever")
        world.Carry({ { QUAIL, 19 }, { PIE, 2 }, { ROLL, 1 } })
        world.Pet(true)
        local status, info = world.Status(PIE)
        Equal(status, "sellable", "as good: two pieces beside nineteen as good are outdated")
        Equal(info.reason, "one as good carried, and the pet does not eat it", "as good: and say why")
        Equal(info.betterItem and info.betterItem.itemID, QUAIL, "as good: the one kept in their place is named")
        Equal(info.asGoodWhy, "more of it is carried", "as good: with why it is that one")
        Equal((world.Status(ROLL)), "sellable", "as good: so is the single piece")
        status, info = world.Status(QUAIL)
        Equal(status, "collected", "as good: the one there is most of is kept")
        Equal(info.reason, "nothing better of this kind in the bags, and of those as good this is the one kept",
            "as good: and says so")
        Equal(info.keptBefore and #info.keptBefore, 2, "as good: with the two it is kept in the place of")

        -- A piece eaten leaves the same one first: nothing is judged again.
        local before = world.refreshes
        world.Carry({ { QUAIL, 18 }, { PIE, 2 }, { ROLL, 1 } })
        Equal(world.refreshes, before, "a piece eaten: the same one is kept, nothing is judged again")

        -- More of another: that one is the toon's, and the pet's food stays the pet's.
        world.Carry({ { QUAIL, 3 }, { PIE, 20 }, { ROLL, 1 } })
        Check(world.refreshes > before, "more of another: the one kept changed, so the items are judged again")
        Equal((world.Status(PIE)), "collected", "more of another: the stack is kept")
        status, info = world.Status(QUAIL)
        Equal(status, "collected", "more of another: the pet's food is kept beside it")
        Equal(info.reason, "food as good carried, but this is kept for the pet", "more of another: and says why")
        Equal((world.Status(ROLL)), "sellable", "more of another: the single piece is outdated still")

        -- As much of each: the one kept for the pet, then the lower item ID.
        world.Carry({ { QUAIL, 5 }, { PIE, 5 } })
        status, info = world.Status(PIE)
        Equal(status, "sellable", "as much of each: the pet's food is the one kept")
        Equal(info.asGoodWhy, "as much of it is carried, and it is kept for the pet", "as much of each: and says why")
        world.Carry({ { LEG, 8 }, { PIE, 5 }, { ROLL, 5 } })
        Equal((world.Status(PIE)), "collected", "as much of each, neither the pet's: the lower item ID is kept")
        Equal((world.Status(ROLL)), "sellable", "as much of each, neither the pet's: the other is outdated")

        -- Food a vendor pays nothing for is as good as nothing: it is gone at the next login.
        world.Carry({ { LEG, 8 }, { CONJURED, 20 }, { PIE, 2 } })
        Equal((world.Status(PIE)), "collected", "conjured: a stack of it marks nothing that was bought")
        Equal((world.Status(CONJURED)), "collected", "conjured: and is not marked for sale itself")
        world.Carry({ { LEG, 8 }, { CONJURED, 2 }, { PIE, 20 } })
        Equal((world.Status(CONJURED)), "collected", "conjured: nor beside a stack that was bought")

        -- Buff food of one level and amount may differ in the effect, which is not read.
        world.Carry({ { LEG, 8 }, { STEW, 20 }, { SOUP, 2 } })
        status, info = world.Status(SOUP)
        Equal(info and info.isBuff, true, "buff food: read as food with an extra effect")
        Equal(status, "collected", "buff food: two of one level and amount are both kept")
        Equal((world.Status(STEW)), "collected", "buff food: the other as well")

        Equal(#world.client.errors, 0, "as good: no error reached the error handler")
        for _, message in ipairs(world.client.errors) do
            print("        error: " .. tostring(message))
        end
    end

    -- Another class: no pet, the plain rule.
    for _, flavor in ipairs({ "forever", "retail" }) do
        local world = Start(flavor, nil, nil, { name = "Zzyxb", realm = "Farrealm", class = "Warrior", classFile = "WARRIOR",
            race = "Dwarf", faction = "Alliance", level = 33 })
        world.Carry({ { PIE, 2 }, { ROLL, 7 }, { OLD_BREAD, 4 } })
        local status, info = world.Status(PIE)
        Equal(status, "sellable", flavor .. " warrior: two pieces beside seven as good are outdated")
        Equal(info.reason, "one as good carried", flavor .. " warrior: and say why")
        Equal((world.Status(ROLL)), "collected", flavor .. " warrior: the seven are kept")
        status, info = world.Status(OLD_BREAD)
        Equal(status, "sellable", flavor .. " warrior: lesser food is outdated as before")
        Equal(info.reason, "better one carried", flavor .. " warrior: by the better one")
        Equal(info.betterItem and info.betterItem.itemID, ROLL, flavor .. " warrior: which is the one kept of the two as good")
        Equal(#world.client.errors, 0, flavor .. " warrior: no error reached the error handler")
    end

    ------------------------------------------------------------------------------------
    -- Retail: the client cannot say, so the level gap decides whatever pet is out
    ------------------------------------------------------------------------------------
    do
        local world = Start("retail")
        world.Carry(BAGS)
        world.Pet(true)
        local status, info = world.Status(KABOB)
        Equal(status, "collected", "retail: food within the level gap is kept")
        Check(info.reason:find("hunter's pet still eats this", 1, true) ~= nil, "retail: and the level gap is the reason")
        Equal(world.client.env.CaerdonFoodDrink:GetPetFoodDebugState(KABOB), nil, "retail: the export has no pet food section")
        world.Carry({ { QUAIL, 19 }, { PIE, 2 } })
        status, info = world.Status(PIE)
        Equal(status, "collected", "retail: food as good as another is within the level gap too")
        Check(info.reason:find("food as good carried, but a hunter's pet still eats this", 1, true) ~= nil,
            "retail: and the level gap is the reason (" .. tostring(info.reason) .. ")")
        Equal(#world.client.errors, 0, "retail: no error reached the error handler")
        for _, message in ipairs(world.client.errors) do
            print("        error: " .. tostring(message))
        end
    end
end
