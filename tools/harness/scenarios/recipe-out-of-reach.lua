-- A recipe bound to the toon, of a primary profession it has not, is one to sell once both
-- of its primary profession slots are taken (CaerdonItem.lua, IsRecipeOutOfReach and
-- GetUnneededRecipeStatus).
--
-- Plans: Shining Mithril Helm 251395 lay soulbound in the bank of a hunter with Tailoring and
-- Alchemy: it cannot learn the plans and cannot hand them over, and they were "collected",
-- with no icon. While a slot is open the toon may yet take the profession, and a secondary
-- profession can always be learned, so neither is marked; and a player may keep such recipes
-- for a change of profession (Icon.ShowUnlearnableRecipes).
--
-- The game is hand-made. What is a Forever client's (build 1.60.1.71309, one export): the
-- plans' quality, level, class, subclass, price, bind type and the lines of their link's
-- tooltip with their types (the made item's lines above the teaching line), and the layout
-- of GetProfessions (two primary slots first, in Blizzard's own profession frame). Not the
-- client's: every other recipe, and what the client answers for the taught spell's
-- profession, which the test addon has seen as true for the toon's professions alone. Not
-- seen: retail.
--
-- Real code: the addon, Blizzard's base files from the mirror.

return function(H, S)
    local Equal = S.Equal

    local TOON = { name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER", race = "Dwarf",
        faction = "Alliance", level = 54 }

    local NAME, NESTED, BINDING, SLOT_LINE, LEARN, REQUIREMENT, PRICE = 22, 19, 20, 21, 38, 43, 11
    local RED = { r = 1, g = 0.125, b = 0.125 }
    local function Requires(text)
        return { text = text, type = REQUIREMENT, usable = false, r = RED.r, g = RED.g, b = RED.b, skill = true }
    end
    local PLANS, LOOSE_PLANS, HARD_PATTERN, COOKING, WORTHLESS = 251395, 995001, 995002, 995003, 995004
    -- The profession of the spell each recipe teaches, for the client's own word on it.
    local SPELL_PROFESSION = { [1252292] = "Blacksmithing", [74001] = "Blacksmithing", [74002] = "Tailoring",
        [74003] = "Cooking", [74004] = "Blacksmithing" }

    local function Recipe(name, subType, subClassID, spellID, requirement, more)
        local item = { name = name, quality = 3, level = 48, minLevel = 0, type = "Recipe", subType = subType,
            stack = 1, price = 2500, classID = 9, subClassID = subClassID, bindType = 1, tooltip = {
                { text = "Binds when picked up", type = BINDING, bonding = 6 },
                { text = "Use: Teaches you how to craft it.", type = LEARN, spellID = spellID },
                { text = "Mithril Bar (8)" },
                Requires(requirement),
                { text = "", type = PRICE },
            } }
        for key, value in pairs(more or {}) do
            item[key] = value
        end
        return item
    end

    local ITEMS = {
        -- The plans of the export, with the made item's lines above their own.
        [PLANS] = Recipe("Plans: Shining Mithril Helm", "Blacksmithing", 4, 1252292, "Requires Blacksmithing (215)", {
            tooltip = {
                { text = "Binds when picked up", type = BINDING, bonding = 6 },
                { text = "", type = NESTED },
                { text = "\nShining Mithril Helm", type = NAME },
                { text = "Binds when equipped", type = BINDING, bonding = 7 },
                { text = "Head", type = SLOT_LINE, right = "Plate", rightRed = true },
                { text = "376 Armor" },
                { text = "+14 Strength" },
                { text = "Equip: Increases damage and healing done by magical spells and effects by up to 15.",
                    r = 0, g = 1, b = 0 },
                { text = "Requires Level 43", type = REQUIREMENT, usable = true, level = true },
                { text = "You haven't collected this appearance", r = 0.53, g = 0.67, b = 1 },
                { text = "Use: Teaches you how to craft Shining Mithril Helm.", type = LEARN, spellID = 1252292 },
                { text = "Mithril Bar (8), Truesilver Bar (9), Heavy Grinding Stone (2), Core of Earth" },
                Requires("Requires Blacksmithing (215)"),
                { text = "", type = PRICE },
            } }),
        -- Plans that bind when used and lie unbound in the bags: they can be handed over.
        [LOOSE_PLANS] = Recipe("Plans: Loose Helm", "Blacksmithing", 4, 74001, "Requires Blacksmithing (215)",
            { bindType = 2 }),
        -- A bound pattern of a profession the toon has, above its rank.
        [HARD_PATTERN] = Recipe("Pattern: Hard Robe", "Tailoring", 2, 74002, "Requires Tailoring (300)"),
        -- A bound recipe of a secondary profession the toon has not.
        [COOKING] = Recipe("Recipe: Odd Stew", "Cooking", 5, 74003, "Requires Cooking (100)"),
        -- Bound plans no vendor pays for.
        [WORTHLESS] = Recipe("Plans: Worthless Helm", "Blacksmithing", 4, 74004, "Requires Blacksmithing (215)",
            { price = 0 }),
    }
    local BAG = { PLANS, LOOSE_PLANS, HARD_PATTERN, COOKING, WORTHLESS }
    local SLOT = {}
    for slot, id in ipairs(BAG) do
        SLOT[id] = slot
    end
    local UNBOUND = { [LOOSE_PLANS] = true }

    -- professions: the client's five slots by position, the two primary ones first; false for
    -- an empty one.
    -- clientHas: professions the client calls learned for a taught spell beside those.
    local function Start(flavor, professions, change, clientHas)
        local saved = { CaerdonProfessionData = { Farrealm = { Zzyxa = {
            Tailoring = { skillLineID = 197, skillName = "Tailoring", skillLevel = 208,
                childSkillLines = { Tailoring = { skillLineID = 2948, skillName = "Tailoring", skillLevel = 208 } } },
            Alchemy = { skillLineID = 171, skillName = "Alchemy", skillLevel = 150,
                childSkillLines = { Alchemy = { skillLineID = 2946, skillName = "Alchemy", skillLevel = 150 } } },
        } } } }
        local has = {}
        for _, name in ipairs(professions) do
            if name then
                has[name] = true
            end
        end
        for name in pairs(clientHas or {}) do
            has[name] = true
        end

        local game = H.StockGame(TOON, ITEMS)
        local function Place(location)
            if type(location) == "table" and location.IsBagAndSlot and location:IsBagAndSlot() then
                local bag, slot = location:GetBagAndSlot()
                return bag == 0 and BAG[slot] or nil
            end
        end
        local hyperlink = game.names["C_TooltipInfo.GetHyperlink"]
        game:Set("C_Item.DoesItemExist", function(location) return Place(location) ~= nil end)
        game:Set("C_Item.GetItemLink", function(location) return Place(location) and game.Link(Place(location)) end)
        game:Set("C_Item.GetItemID", function(location) return Place(location) end)
        game:Set("C_Item.GetItemQuality", function(location) return Place(location) and ITEMS[Place(location)].quality end)
        game:Set("C_Item.GetItemName", function(location) return Place(location) and ITEMS[Place(location)].name end)
        game:Set("C_Item.IsBound", function(location) return Place(location) ~= nil and not UNBOUND[Place(location)] end)
        game:Set("C_Item.GetItemGUID", function(location)
            return Place(location) and ("Item-1-0-00000000" .. select(2, location:GetBagAndSlot())) or nil
        end)
        game:Set("C_Item.GetStackCount", function() return 1 end)
        game:Set("C_Container.GetContainerNumSlots", function(bag) return bag == 0 and #BAG or 0 end)
        game:Set("C_Container.GetContainerItemID", function(bag, slot) return bag == 0 and BAG[slot] or nil end)
        game:Set("C_Container.GetContainerItemLink", function(bag, slot)
            return bag == 0 and BAG[slot] and game.Link(BAG[slot]) or nil
        end)
        game:Set("C_Container.GetContainerItemInfo", function(bag, slot)
            local id = bag == 0 and BAG[slot]
            return id and { itemID = id, stackCount = 1, hyperlink = game.Link(id), isLocked = false, quality = 3,
                isReadable = false, hasLoot = false, isBound = not UNBOUND[id] } or nil
        end)
        game:Set("C_Container.GetContainerItemPurchaseInfo", function() return nil end)
        game:Set("C_Container.GetContainerItemQuestInfo", function() return { isQuestItem = false, isActive = false } end)
        game:Set("C_TooltipInfo.GetBagItem", function(bag, slot) return BAG[slot] and hyperlink(game.Link(BAG[slot])) end)
        game:Set("GetProfessions", function()
            return professions[1] and 1 or nil, professions[2] and 2 or nil, professions[3] and 3 or nil,
                professions[4] and 4 or nil, professions[5] and 5 or nil
        end)
        game:Set("GetProfessionInfo", function(index)
            return professions[index] or nil, nil, 208, 225
        end)
        game:Set("C_TradeSkillUI.GetRecipeInfo", function() return nil end)
        game:Set("C_TradeSkillUI.IsRecipeProfessionLearned", function(spellID)
            return has[SPELL_PROFESSION[spellID]] == true
        end)
        game:Set("C_SpellBook.IsSpellKnown", function() return false end)

        local client = H.Client.New({ flavor = flavor, provider = game })
        game.client = client
        H.LoadBlizzardBase(client)
        local namespace = H.LoadAddon(client, "CaerdonWardrobe", H.addonDir)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/Config.lua", namespace)
        local config = H.DeepCopy(namespace:GetDefaultConfig())
        if change then
            change(config)
        end
        rawset(client.env, "CaerdonWardrobeConfig", config)
        for name, value in pairs(saved) do
            rawset(client.env, name, H.DeepCopy(value))
        end
        local requirements = client.env.Enum.TooltipDataUsageRequirementType
        for _, item in pairs(ITEMS) do
            for _, line in ipairs(item.tooltip) do
                if line.skill then
                    line.requirementType = requirements.Skill
                elseif line.level then
                    line.requirementType = requirements.Level
                end
            end
        end
        client:Fire("ADDON_LOADED", "CaerdonWardrobe")
        client:Fire("VARIABLES_LOADED")
        client:Fire("PLAYER_LOGIN")
        client:Fire("PLAYER_ENTERING_WORLD", true, false)
        client:Tick(40)
        Equal(#client.errors, 0, flavor .. ": no error reached the error handler at the start (" .. tostring(client.errors[1]) .. ")")
        return client
    end

    local function Judge(client, item, slot)
        local loaded = false
        item:ContinueOnItemLoad(function() loaded = true end)
        client:TickUntil(function() return loaded end, 10)
        local ready, status
        client:TickUntil(function()
            ready, status = item:GetCaerdonStatus(nil, slot and { bag = 0, slot = slot } or nil)
            return ready
        end, 10)
        return ready and (status or "") or "<not ready>", item
    end
    local function InBag(client, id)
        return Judge(client, client.env.CaerdonItem:CreateFromBagAndSlot(0, SLOT[id]), SLOT[id])
    end
    local function ByLink(client, id)
        return Judge(client, client.env.CaerdonItem:CreateFromItemID(id))
    end

    local FULL = { "Tailoring", "Alchemy", "First Aid", "Fishing", false }
    for _, flavor in ipairs({ "forever", "retail" }) do
        local label = flavor .. ", "

        -- Both primary slots taken, neither by Blacksmithing; no Cooking.
        local client = Start(flavor, FULL)
        local status, plans = InBag(client, PLANS)
        Equal(plans:IsSoulbound(), true, label .. "plans: the copy in the bags is bound to the toon")
        Equal((plans:IsRecipeOutOfReach(select(4, plans:GetCaerdonStatus(nil, { bag = 0, slot = SLOT[PLANS] })))), true,
            label .. "plans: out of reach for this toon")
        Equal(status, "sellable", label .. "plans: bound, of a profession not had, both slots taken: sellable")
        Equal((ByLink(client, PLANS)), "collected", label .. "plans: by their link alone, no copy of the toon's, nothing is said")
        Equal((InBag(client, LOOSE_PLANS)), "collected", label .. "plans that are not bound can be handed over and are not marked")
        Equal((InBag(client, HARD_PATTERN)), "lowSkill",
            label .. "a bound pattern of a profession the toon has, above its rank, is one for later")
        Equal((InBag(client, COOKING)), "collected", label .. "a bound recipe of a secondary profession can always be learned")
        Equal((InBag(client, WORTHLESS)), "collected", label .. "bound plans no vendor pays for are not marked")
        Equal(#client.errors, 0, label .. "no error reached the error handler (" .. tostring(client.errors[1]) .. ")")

        -- A primary slot open, the first or the second: the toon may yet take the profession.
        client = Start(flavor, { "Tailoring", false, "First Aid", "Fishing", false })
        Equal((InBag(client, PLANS)), "collected", label .. "plans: the second primary slot open, nothing is said")
        client = Start(flavor, { false, "Alchemy", "First Aid", "Fishing", false })
        Equal((InBag(client, PLANS)), "collected", label .. "plans: the first primary slot open, nothing is said")

        -- The toon is a blacksmith below the rank: the plans are for later, as before.
        client = Start(flavor, { "Tailoring", "Blacksmithing", "First Aid", "Fishing", false })
        Equal((InBag(client, PLANS)) ~= "sellable", true, label .. "plans: a blacksmith's own are never marked for sale")

        -- The client calls the spell's profession learned where the saved ranks have none of
        -- the skill the line names (a line of a profession that is not the one it is filed
        -- under): its word stands, and nothing is said.
        client = Start(flavor, FULL, nil, { Blacksmithing = true })
        Equal((InBag(client, PLANS)), "collected", label .. "plans: the client calls their profession learned, nothing is said")

        -- The player keeps such recipes.
        client = Start(flavor, FULL, function(config) config.Icon.ShowUnlearnableRecipes = false end)
        Equal((InBag(client, PLANS)), "collected", label .. "plans: with the option off, nothing is said")
        Equal(#client.errors, 0, label .. "no error reached the error handler at the end (" .. tostring(client.errors[1]) .. ")")
    end
end
