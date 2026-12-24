-- What the toon's recipes take, recorded when a profession window opens (types/RecipeMixin.lua,
-- RecordRecipes) and read per item (CaerdonIngredients.lua, the export's [Ingredients]).
--
-- An ingredient has a use while a recipe that takes it gives skill, learned or not. One this
-- toon's recipes have outgrown is one to sell; one another toon's recipes take, and this
-- toon has no use for, is one to send (CaerdonItemMixin:GetIngredientStatus).
--
-- The game is hand-made from the client's documentation (both flavors describe the recipe
-- info and the schematic alike). No client has shown what it answers: whether the list holds
-- recipes the toon has not learned, what their difficulty reads, or what a classic recipe's
-- reagent slots are typed as.
--
-- Real code: the addon's item side, core and features/DebugFrame.lua, Blizzard's base files
-- from the mirror.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local TOON = { name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER", race = "Dwarf",
        faction = "Alliance", level = 33 }

    local function Goods(name)
        return { name = name, quality = 1, level = 20, minLevel = 0, type = "Tradeskill", subType = "Cooking",
            stack = 20, price = 10, classID = 7, subClassID = 8 }
    end
    local WOLF, BOAR, SPICE, SPIDER, ORE, CLAM, CLOTH = 970001, 970002, 970003, 970004, 970005, 970006, 970007
    local HIDE, DUST = 970008, 970009
    local ITEMS = {
        [WOLF] = Goods("Wolf Flank"), [BOAR] = Goods("Boar Meat"), [SPICE] = Goods("Mild Spices"),
        [SPIDER] = Goods("Spider Leg"), [ORE] = Goods("Odd Ore"), [CLAM] = Goods("Clam Meat"),
        [CLOTH] = Goods("Linen Cloth"), [HIDE] = Goods("Cursed Hide"), [DUST] = Goods("Bone Dust"),
    }
    ITEMS[HIDE].bindType = 1 -- binds when picked up
    local PATTERN = 970010
    ITEMS[PATTERN] = { name = "Recipe: Clam Bake", quality = 1, level = 20, minLevel = 0, type = "Recipe", subType = "Cooking",
        stack = 1, price = 50, classID = 9, subClassID = 5 }
    -- A book that raises the profession's cap: of class Recipe, and it teaches no recipe.
    local BOOK = 970012
    ITEMS[BOOK] = { name = "Expert Cookbook", quality = 1, level = 30, minLevel = 0, type = "Recipe", subType = "Cooking",
        stack = 1, price = 2500, classID = 9, subClassID = 5 }
    ITEMS[DUST].price = 0
    -- Ammunition a recipe takes: not a material to the client.
    local ARROW = 970011
    ITEMS[ARROW] = { name = "Sharp Arrow", quality = 1, level = 30, minLevel = 25, type = "Projectile", subType = "Arrow",
        stack = 200, price = 0, classID = 6, subClassID = 2, equipLoc = "INVTYPE_AMMO" }

    local ORANGE, GREEN, GRAY = 0, 2, 3
    local BASIC, MODIFYING = 1, 0
    local STEAK, ROAST, CAKE, RIBS, MYSTERY = 9001, 9002, 9003, 9004, 9005
    local COOKING, FIRST_AID = 185, 129

    local function Slot(itemIDs, quantity, reagentType, required)
        local reagents = {}
        for index, itemID in ipairs(itemIDs) do
            reagents[index] = { itemID = itemID }
        end
        return { reagents = reagents, quantityRequired = quantity, reagentType = reagentType or BASIC,
            required = required ~= false }
    end

    -- options: flavor, fullList (the client has GetAllRecipeIDs), saved (CaerdonRecipeData from
    -- an earlier session)
    local function Start(options)
        local world = { rank = 150, cap = 225, ready = false, linked = false, filtered = false, schematicsAsked = 0,
            build = "70938", professions = { { "Cooking", COOKING }, { "First Aid", FIRST_AID } } }
        world.recipes = {
            [STEAK] = { name = "Wolf Steak", learned = true, difficulty = GREEN, canSkillUp = true, skillUps = 1,
                trivial = 165, slots = { Slot({ WOLF }, 1), Slot({ SPICE }, 1) } },
            [ROAST] = { name = "Roasted Boar", learned = true, difficulty = GRAY, canSkillUp = false, skillUps = 0,
                trivial = 90, slots = { Slot({ BOAR }, 1), Slot({ DUST }, 1) } },
            [CAKE] = { name = "Spider Cake", learned = false, difficulty = ORANGE, canSkillUp = true, skillUps = 1,
                trivial = 215, slots = { Slot({ SPIDER }, 2), Slot({ SPICE }, 1) } },
            -- An optional slot is not what the recipe takes.
            [RIBS] = { name = "Boar Ribs", learned = true, difficulty = GRAY, canSkillUp = false, skillUps = 0,
                trivial = 120, slots = { Slot({ BOAR }, 1), Slot({ ORE }, 1, MODIFYING, false) } },
            -- A recipe the client gives no difficulty for.
            [MYSTERY] = { name = "Mystery Stew", learned = true, slots = { Slot({ CLAM }, 3) } },
        }
        world.listed = { STEAK, ROAST, CAKE, RIBS, MYSTERY }

        local game = H.StockGame(TOON, ITEMS)
        game:Set("GetBuildInfo", function() return "1.60.1", world.build, "Nov 1 2026", 16001 end)
        game:Set("GetProfessions", function()
            local indexes = {}
            for index in ipairs(world.professions) do
                indexes[index] = index
            end
            return unpack(indexes)
        end)
        game:Set("GetProfessionInfo", function(index)
            local profession = world.professions[index]
            if profession then
                return profession[1], profession[3] or 134400, world.rank, world.cap, 0, 0, profession[2]
            end
        end)
        game:Set("C_TradeSkillUI.IsTradeSkillReady", function() return world.ready end)
        game:Set("C_TradeSkillUI.IsTradeSkillLinked", function() return world.linked end)
        game:Set("C_TradeSkillUI.GetOnlyShowMakeableRecipes", function() return world.filtered end)
        game:Set("C_TradeSkillUI.GetAllProfessionTradeSkillLines", function() return { COOKING } end)
        game:Set("C_TradeSkillUI.GetProfessionInfoBySkillLineID", function(skillLine)
            if skillLine == COOKING then
                return { professionID = COOKING, professionName = "Cooking", skillLevel = world.rank, maxSkillLevel = world.cap }
            end
        end)
        -- A secondary profession as WoW Forever has it: no rank on the base, one child line of
        -- the same name that has it.
        game:Set("C_TradeSkillUI.GetBaseProfessionInfo", function()
            return { professionID = COOKING, professionName = "Cooking", skillLevel = 0, maxSkillLevel = 0 }
        end)
        game:Set("C_TradeSkillUI.GetChildProfessionInfo", function()
            return { professionID = 2548, professionName = options.line or "Cooking", skillLevel = world.rank, maxSkillLevel = world.cap,
                parentProfessionID = COOKING, parentProfessionName = "Cooking" }
        end)
        if options.fullList ~= false then
            game:Set("C_TradeSkillUI.GetAllRecipeIDs", function() return H.DeepCopy(world.listed) end)
        end
        game:Set("C_TradeSkillUI.GetFilteredRecipeIDs", function() return H.DeepCopy(world.listed) end)
        game:Set("C_TradeSkillUI.GetRecipeInfo", function(recipeID)
            local recipe = world.recipes[recipeID]
            if not recipe then
                return nil
            end
            -- Outside the profession window the client knows the recipe and not what it is to
            -- the toon (a retail recording shows that shape).
            if not world.ready then
                return { recipeID = recipeID, name = recipe.name, learned = false, relativeDifficulty = 0,
                    canSkillUp = false, numSkillUps = 0, maxTrivialLevel = 0 }
            end
            return { recipeID = recipeID, name = recipe.name, learned = recipe.learned,
                relativeDifficulty = recipe.difficulty, canSkillUp = recipe.canSkillUp or false,
                numSkillUps = recipe.skillUps or 0, maxTrivialLevel = recipe.trivial or 0,
                favorite = recipe.favorite == true }
        end)
        game:Set("C_TradeSkillUI.GetRecipeSchematic", function(recipeID)
            world.schematicsAsked = world.schematicsAsked + 1
            local recipe = world.recipes[recipeID]
            return recipe and { recipeID = recipeID, name = recipe.name, reagentSlotSchematics = recipe.slots,
                outputItemID = recipe.output } or nil
        end)
        game:Set("C_TradeSkillUI.GetRecipeRequirements", function() return {} end)
        game:Set("C_TradeSkillUI.GetProfessionInfoByRecipeID", function(recipeID)
            if world.recipes[recipeID] then
                return { professionID = 2548, professionName = options.line or "Cooking", skillLevel = world.rank,
                    maxSkillLevel = 225 }
            end
        end)
        game:Set("C_TradeSkillUI.GetRecipeSourceText", function(recipeID)
            return world.ready and recipeID == CAKE and "Sold by:\n  a cook" or nil
        end)
        game:Set("C_TradeSkillUI.IsRecipeProfessionLearned", function() return true end)
        -- What the rest of the export asks for and this client has no answer to.
        game:Set("C_AddOns.GetAddOnInfo", function(name) return name, name, "", true, nil, "INSECURE" end)
        game:Set("PLAYER_FACTION_GROUP", { [0] = "Horde", [1] = "Alliance" })
        -- features/Tooltip.lua registers with it as it loads.
        game:Set("TooltipDataProcessor.AddTooltipPostCall", function() end)
        game:Set("TooltipDataProcessor.AddTooltipPreCall", function() end)
        game:Set("TooltipDataProcessor.AddLinePreCall", function() end)
        -- QuestieDB, as far as the vendor goods module reads it: how many vendors sell an
        -- item (world.vendors). It has no quests, so the quest module leaves it alone.
        world.vendors = {}
        if options.vendors then
            game:Set("LibQuestieDB.RequireContract", function() return true end)
            game:Set("LibQuestieDB.Item.Get", function(itemID, field)
                world.vendorAsks = (world.vendorAsks or 0) + 1
                local count = field == "vendors" and world.vendors[itemID]
                if not count then
                    return nil
                end
                local npcs = {}
                for index = 1, count do
                    npcs[index] = 1000 + index
                end
                return npcs
            end)
        end
        -- AllTheThings, as far as the vendor goods module reads it: an item under the world's
        -- Common Vendor Items header (world.common), one under a holiday's header of that
        -- number (world.holiday) and one it has elsewhere (world.elsewhere). The shapes are
        -- its own (5.5.3): the headers' numbers in a table of constants that fails on a name
        -- it does not have, a header's ID a raw field, a filter between the world's header
        -- and the item, the holiday's under its vendors and the holiday as Winter Veil's is,
        -- every group with its parent. It has no quests to speak of.
        world.common, world.holiday, world.elsewhere, world.listReady, world.listHandlers = {}, {}, {}, true, {}
        if options.allTheThings then
            world.constants = setmetatable({ COMMON_VENDOR_ITEMS = -22, OUTDOOR_ZONES = -732 }, { __index = function(_, name)
                error("no header constant " .. tostring(name))
            end })
            local database = { key = "headerID" }
            local root = { key = "headerID", headerID = -732, parent = database }
            local commonHeader = { key = "headerID", headerID = -22, parent = root }
            local supplies = { key = "filterID", filterID = 56, parent = commonHeader }
            local crafted = { key = "headerID", headerID = -23, parent = root }
            local holidays = { key = "headerID", headerID = -36, parent = database }
            local winterVeil = { key = "headerID", headerID = -574, e = 14, parent = holidays }
            local holidayVendors = { key = "headerID", headerID = -58, e = 14, parent = winterVeil }
            local holidayCommon = { key = "headerID", headerID = -22, e = 14, parent = holidayVendors }
            local app = { HeaderConstants = world.constants }
            function app.GetRawField(field, id)
                if not world.listReady or field ~= "itemID" then
                    return nil
                end
                local groups = {}
                if world.elsewhere[id] then
                    groups[#groups + 1] = { key = "itemID", itemID = id, parent = crafted }
                end
                if world.holiday[id] then
                    groups[#groups + 1] = { key = "itemID", itemID = id, e = 14, parent = holidayCommon }
                end
                if world.common[id] then
                    groups[#groups + 1] = { key = "itemID", itemID = id, parent = supplies }
                end
                return #groups > 0 and groups or nil
            end
            function app.GetRawFieldContainer(field)
                -- One quest, so that its data counts as built.
                return world.listReady and field == "questID" and { [1] = {} } or {}
            end
            function app.GetRelativeValue() return nil end
            function app.AddEventHandler(name, handler)
                world.listHandlers[#world.listHandlers + 1] = { name = name, handler = handler }
            end
            game:Set("AllTheThings", app)
        end

        local client = H.Client.New({ flavor = options.flavor, provider = game })
        game.client = client
        local env = client.env
        H.LoadBlizzardBase(client)
        local namespace = H.LoadAddon(client, "CaerdonWardrobe", H.addonDir)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/Config.lua", namespace)
        rawset(env, "CaerdonWardrobeConfig", H.DeepCopy(namespace:GetDefaultConfig()))
        if options.saved then
            rawset(env, "CaerdonRecipeData", H.DeepCopy(options.saved))
        end
        if options.professions then
            rawset(env, "CaerdonProfessionData", H.DeepCopy(options.professions))
        end
        client:Fire("ADDON_LOADED", "CaerdonWardrobe")
        client:Fire("VARIABLES_LOADED")
        client:Fire("PLAYER_LOGIN")
        client:Fire("PLAYER_ENTERING_WORLD", true, false)
        client:Tick(40)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "features/DebugFrame.lua", namespace)
        if options.tooltip then
            client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "features/Tooltip.lua", namespace)
        end
        Equal(#client.errors, 0, options.label .. ": no error reached the error handler at the start")

        world.client, world.env, world.game, world.namespace = client, env, game, namespace
        -- How often the items were judged again, by the reason given.
        -- And what the newest refresh of each reason said had changed.
        world.reasons, world.details = {}, {}
        local core = env.CaerdonWardrobe
        local refreshItems = core.RefreshItems
        function core:RefreshItems(reason, detail, ...)
            world.reasons[tostring(reason)] = (world.reasons[tostring(reason)] or 0) + 1
            world.details[tostring(reason)] = detail
            return refreshItems(self, reason, detail, ...)
        end
        -- The rows the addon adds to the item's tooltip about other toons: "icon name => fact",
        -- the icons as words (H.PlainRowIcons). world.rowGreen: whether the last row's name was
        -- green.
        function world.TooltipLines(itemID)
            local tooltip = { lines = {} }
            function tooltip:AddLine(line) self.lines[#self.lines + 1] = H.PlainRowIcons(line) end
            function tooltip:AddDoubleLine(left, right, r, g, b)
                self.lines[#self.lines + 1] = H.PlainRowIcons(left) .. " => " .. H.PlainRowIcons(right)
                world.rowGreen = g == 1 and r ~= 1
            end
            namespace.Tooltip:AddIngredientUsers(tooltip, world.Item(itemID))
            return table.concat(tooltip.lines, " | ")
        end

        -- The row the addon adds to the tooltip of a copy the toon keeps for a recipe of its
        -- own. noCopy: the tooltip is of a link, so there is no copy to ask.
        function world.KeptRow(itemID, noCopy)
            local tooltip = { lines = {} }
            function tooltip:AddLine(line) self.lines[#self.lines + 1] = H.PlainRowIcons(line) end
            function tooltip:AddDoubleLine(left, right, r, g, b, rightR, rightG, rightB)
                self.lines[#self.lines + 1] = H.PlainRowIcons(left) .. " => " .. H.PlainRowIcons(right)
                world.rowWhite = r == 1 and g == 1 and b == 1
                world.rowRightGray = rightR == 0.6 and rightG == 0.6 and rightB == 0.6
            end
            namespace.Tooltip:AddIngredientKeptFor(tooltip, not noCopy and world.Item(itemID) or nil)
            return table.concat(tooltip.lines, " | ")
        end

        -- The lines the addon adds to a recipe item's tooltip about other toons.
        -- known: the tooltip carries the client's "Already known" line.
        function world.TooltipLinesFor(itemID, known)
            local tooltip = { lines = {} }
            function tooltip:AddLine(line) self.lines[#self.lines + 1] = H.PlainRowIcons(line) end
            function tooltip:AddDoubleLine(left, right, r, g, b)
                self.lines[#self.lines + 1] = H.PlainRowIcons(left) .. " => " .. H.PlainRowIcons(right)
                world.rowGreen = g == 1 and r ~= 1
            end
            function tooltip:GetPrimaryTooltipData()
                return { lines = known and { { type = env.Enum.TooltipDataLineType.UsageRequirement,
                    requirementType = env.Enum.TooltipDataUsageRequirementType.NotAlreadyKnown } } or {} }
            end
            namespace.Tooltip:AddRecipeLearners(tooltip, world.Item(itemID))
            return table.concat(tooltip.lines, " | ")
        end

        -- The profession window opens on Cooking, stays open a moment and closes.
        function world.Open()
            world.ready = true
            client:Fire("TRADE_SKILL_DATA_SOURCE_CHANGED")
            client:Tick(10)
            world.ready = false
        end
        function world.Item(itemID)
            local item = env.CaerdonItem:CreateFromItemID(itemID)
            local loaded = false
            item:ContinueOnItemLoad(function() loaded = true end)
            client:TickUntil(function() return loaded end, 10)
            return item
        end
        function world.Info(itemID)
            return world.Item(itemID):GetIngredientInfo()
        end
        function world.Status(itemID)
            local item = world.Item(itemID)
            local ready, status
            client:TickUntil(function()
                ready, status = item:GetCaerdonStatus()
                return ready
            end, 10)
            return status
        end
        function world.Saved()
            local data = env.CaerdonRecipeData
            return data and data[TOON.realm] and data[TOON.realm][TOON.name] and data[TOON.realm][TOON.name].recipes
        end
        -- The rows of the export's section, from its title to the blank line after it.
        function world.Section(itemID, title)
            title = title or "[Ingredients]"
            local feature = env.CaerdonWardrobe:GetFeature("DebugFrame")
            local payload = feature:BuildClipboardPayload(world.Item(itemID))
            local rows, inside = {}, false
            for line in (payload .. "\n"):gmatch("(.-)\n") do
                if line == title then
                    inside = true
                elseif inside and line == "" then
                    break
                elseif inside then
                    rows[#rows + 1] = line
                end
            end
            return inside and table.concat(rows, "\n") or nil
        end
        function world.Errors(label)
            Equal(#client.errors, 0, label .. ": no error reached the error handler")
            for _, message in ipairs(client.errors) do
                print("        error: " .. tostring(message))
            end
        end
        return world
    end

    local function Has(text, piece)
        return type(text) == "string" and text:find(piece, 1, true) ~= nil
    end

    ------------------------------------------------------------------------------------
    -- Both flavors: the recording and what an item reads from it
    ------------------------------------------------------------------------------------
    for _, flavor in ipairs({ "forever", "retail" }) do
        local world = Start({ flavor = flavor, label = flavor })
        local function Label(text) return flavor .. ": " .. text end

        -- Nothing was recorded: nothing is known, and the export says which professions lack it.
        Equal(world.Info(WOLF), nil, Label("before the window was open, no recipe is known to take an item"))
        local section = world.Section(WOLF)
        Check(Has(section, "  Has A Use: no recorded recipe takes it"), Label("the export says so (" .. tostring(section) .. ")"))
        Check(Has(section, "  Recorded Professions: none"), Label("and that nothing is recorded"))
        Check(Has(section, "  Not Recorded (open the profession once): Cooking, First Aid"),
            Label("and which professions were never opened"))
        Check(Has(section, "  Vendors That Sell It: not known (QuestieDB is not loaded)"),
            Label("and that nothing says who sells it, without QuestieDB"))
        Equal(world.Item(WOLF):GetVendorInfo(), nil, Label("which the item reads as nothing known"))
        local statusBefore = world.Status(BOAR)

        world.Open()
        local saved = world.Saved()
        local cooking = saved and saved.Cooking
        Check(type(cooking) == "table", Label("the window open: the profession is recorded under its name"))
        if type(cooking) ~= "table" then
            return
        end
        Equal(cooking.rank, 150, Label("with the rank the difficulties were said at, the child line's"))
        Equal(cooking.maxRank, 225, Label("and its maximum"))
        Equal(cooking.skillLine, COOKING, Label("and the base skill line"))
        Equal(cooking.complete, true, Label("as the whole list"))
        Equal(cooking.build, "70938", Label("with the build the reagents were read in"))
        Equal(world.schematicsAsked, 5, Label("one schematic per recipe"))
        Equal(cooking.recipes[STEAK].reagents[WOLF], 1, Label("a recipe's reagent with its quantity"))
        Equal(cooking.recipes[CAKE].reagents[SPIDER], 2, Label("a recipe that is not learned is recorded too"))
        Equal(cooking.recipes[CAKE].learned, false, Label("as not learned"))
        Equal(cooking.recipes[RIBS].reagents[ORE], nil, Label("an optional slot is not recorded"))
        Equal(cooking.recipes[STEAK].maxTrivialLevel, 165, Label("the client's trivial level is kept as it was said"))

        -- What the recording makes of the items.
        Equal(statusBefore, "", Label("marked: nothing before a recording"))
        Equal(world.reasons["recipes recorded"], nil,
            Label("marked: the skills watch refreshed for the ranks this opening saved, so the recording asks for nothing more"))
        Equal(world.Status(BOAR), "sellable", Label("marked: an ingredient every recipe has outgrown is one to sell"))
        Equal(world.Status(WOLF), "", Label("marked: one a recipe still gives skill for is kept"))
        Equal(world.Status(SPIDER), "", Label("marked: one only a recipe not learned gives skill for is kept"))
        Equal(world.Status(CLAM), "", Label("marked: one with a recipe the client gave no difficulty for is left alone"))
        Equal(world.Status(ORE), "", Label("marked: one no recorded recipe takes is left alone"))
        Equal(world.Status(DUST), "", Label("marked: an outgrown one no vendor pays for is left alone"))
        -- A quest's item is not marked, with the quest icon on or off (the quest module's
        -- answer, stood in for here): a quest in the log, then one still to come whose icon
        -- is switched off.
        local getItemQuestInfo = world.env.CaerdonQuestItems.GetItemQuestInfo
        local questAnswer
        world.env.CaerdonQuestItems.GetItemQuestInfo = function(_, itemID) return itemID == BOAR and questAnswer or nil end
        questAnswer = { hasQuestValue = true, isActive = true, isUpcoming = false, quests = {} }
        world.env.CaerdonWardrobe:RefreshItems("test")
        Equal(world.Status(BOAR), "quest", Label("marked: an ingredient a quest takes has the quest's icon"))
        questAnswer = { hasQuestValue = false, isActive = false, isUpcoming = true, quests = {} }
        world.env.CaerdonWardrobe:RefreshItems("test")
        Equal(world.Status(BOAR), "", Label("marked: nor one for a quest still to come whose icon is off"))
        world.env.CaerdonQuestItems.GetItemQuestInfo = getItemQuestInfo
        world.env.CaerdonWardrobe:RefreshItems("test")
        Check(Has(world.Section(BOAR), "  Status From This Rule: sellable"), Label("marked: and the export says what the rule gave"))
        -- Food kept for a hunter's pet is not outgrown (the food module's answer, stood in for here).
        local isKeptForPet = world.env.CaerdonFoodDrink.IsKeptForPet
        world.env.CaerdonFoodDrink.IsKeptForPet = function(_, itemID) return itemID == BOAR end
        world.env.CaerdonWardrobe:RefreshItems("test")
        Equal(world.Status(BOAR), "", Label("marked: not what is kept for the pet"))
        world.env.CaerdonFoodDrink.IsKeptForPet = isKeptForPet
        world.env.CaerdonWardrobe:RefreshItems("test")
        local iconConfig = world.env.CaerdonWardrobeConfig.Icon
        iconConfig.ShowOutgrownIngredients = false
        world.env.CaerdonWardrobe:RefreshItems("test")
        Equal(world.Status(BOAR), "", Label("marked: not with the setting off"))
        iconConfig.ShowOutgrownIngredients = true
        world.env.CaerdonWardrobe:RefreshItems("test")

        -- Which trade goods the auction icon leaves alone.
        local function Kept(itemID) return world.Item(itemID):IsIngredientKeptFromAuction() end
        Equal(iconConfig.AuctionTradeGoods, "skill", Label("auction: the default leaves out what still gives skill"))
        Check(Kept(WOLF) and Kept(CLAM) and not Kept(BOAR) and not Kept(ORE),
            Label("auction: an ingredient with a use is kept from it, an outgrown one and one no recipe takes are not"))
        -- A choice that is none any more is read as none of the two that keep something.
        iconConfig.AuctionTradeGoods = "professions"
        Check(not Kept(WOLF) and not Kept(BOAR), Label("auction: a value that is no choice keeps nothing"))
        -- Saved by a version that had it, it is the choice of what the toon keeps: the settings
        -- frame's handler for the saved variables (the frame itself is the client's to build).
        do
            local frame = world.env.CreateFrame("Frame")
            for key, value in pairs(world.env.CaerdonWardrobeConfigMixin) do
                rawset(frame, key, value)
            end
            rawset(world.env, "IsLoggedIn", function() return false end)
            frame:OnEvent("VARIABLES_LOADED")
            Equal(iconConfig.AuctionTradeGoods, "skill", Label("auction: a saved choice of every ingredient is read as what the toon keeps"))
            Check(Kept(WOLF) and not Kept(BOAR), Label("auction: and judged so"))
        end
        iconConfig.AuctionTradeGoods = "none"
        Check(Kept(ORE), Label("auction: or every trade good"))
        iconConfig.AuctionTradeGoods = "all"
        Check(not Kept(WOLF) and not Kept(ORE), Label("auction: or none"))
        iconConfig.AuctionTradeGoods = "skill"

        -- A known recipe that gives skill.
        local info = world.Info(WOLF)
        Check(info ~= nil and info.hasUse == true, Label("a green recipe is a use"))
        Equal(info and #info.recipes, 1, Label("one recipe takes the flank"))
        Equal(info and info.recipes[1].reading, "known, gives skill until rank 165", Label("and reads so, by the rank now"))
        Equal(info and info.recipes[1].difficultyName, "green", Label("with the colour it had"))
        Equal(info and info.recipes[1].quantity, 1, Label("with its quantity"))
        Equal(info and info.recipes[1].recordedRank, 150, Label("and the rank it was said at"))
        -- Every recipe gray.
        info = world.Info(BOAR)
        Check(info ~= nil and info.hasUse == false and info.undecided == 0, Label("two gray recipes are no use"))
        Equal(info and #info.recipes, 2, Label("both are listed"))
        Equal(info and info.recipes[1].reading, "known, gray from rank 120", Label("as gray"))
        Equal(info and info.recipes[1].name, "Boar Ribs", Label("sorted by name"))
        -- A recipe still to be learned.
        info = world.Info(SPIDER)
        Check(info ~= nil and info.hasUse == true, Label("a recipe not learned that would give skill is a use"))
        Equal(info and info.recipes[1].reading, "not learned, would give skill until rank 215", Label("and reads so"))
        Equal(info and info.recipes[1].quantity, 2, Label("with its quantity"))
        info = world.Info(SPICE)
        Equal(info and #info.recipes, 2, Label("an item two recipes take lists both"))
        -- No difficulty from the client: not counted either way.
        info = world.Info(CLAM)
        Check(info ~= nil and info.hasUse == false and info.undecided == 1, Label("a recipe without a difficulty is undecided"))
        Equal(world.Info(ORE), nil, Label("an item only an optional slot takes is no ingredient"))
        Equal(world.Info(CLOTH), nil, Label("an item of a profession that was not opened is not known"))

        -- The export.
        section = world.Section(BOAR)
        Check(Has(section, "  Has A Use: false (no recipe that takes it counts)"), Label("export: all gray (" .. tostring(section) .. ")"))
        Check(Has(section, "    - Cooking: Boar Ribs (recipe 9004) x1: does not count: known, gray from rank 120"), Label("export: the recipe's line"))
        Check(Has(section, "      recorded: difficulty 3, canSkillUp false, numSkillUps 0, maxTrivialLevel 120, sourceType nil, " ..
            "favorite false, said at rank 150; read by the rank now, 150 of 225"), Label("export: what was recorded, as the client said it"))
        Check(Has(section, "      client now: learned false, favorite nil, difficulty 0, canSkillUp false, numSkillUps 0, maxTrivialLevel 0, " ..
            "sourceType nil, disabled nil (nil); line: Cooking (2548) rank 150 of 225"),
            Label("export: and what the client says with the window closed, the recipe's skill line with it"))
        Check(Has(world.Section(SPIDER), "; source: no answer"), Label("export: a recipe not learned is asked where it comes from"))
        world.ready = true
        Check(Has(world.Section(SPIDER), "; source: Sold by: a cook"), Label("export: and the answer is on one line"))
        Check(not Has(world.Section(BOAR), "; source:"), Label("export: a known recipe is not asked"))
        world.ready = false
        Check(Has(section, "    - Cooking: 5 recipes, 4 known, 0 favorites, the whole list, said at rank 150 of 225 (Cooking), rank now 150; " ..
            "this session: 5 recipes and 5 schematics read in "), Label("export: the recording"))
        Check(Has(section, "  Not Recorded (open the profession once): First Aid"), Label("export: the profession still to open"))
        section = world.Section(CLAM)
        Check(Has(section, "  Has A Use: not known (the client gave no difficulty for 1 of its recipes)"), Label("export: undecided"))
        Check(Has(world.Section(WOLF), "  Has A Use: true"), Label("export: a use"))

        -- The list of what the recipes take is kept over a refresh that changed no profession,
        -- rank or recording, and not asked about at all after one about what is worn.
        local Ingredients = world.env.CaerdonIngredients
        local made = Ingredients:GetDebugState(WOLF)
        world.env.CaerdonWardrobe:RefreshItems("test")
        Check(world.Info(WOLF).hasUse == true, Label("kept: the wolf meat is a use after a refresh as before"))
        local kept = Ingredients:GetDebugState(WOLF)
        Equal(kept.indexBuilds, made.indexBuilds, Label("kept: the list was not made again for a refresh that changed nothing"))
        Equal(kept.indexKept, made.indexKept + 1, Label("kept: it was held against the professions and ranks once"))
        world.env.CaerdonWardrobe:RefreshItems("test", nil, "worn")
        local worn = Ingredients:GetDebugState(WOLF)
        Equal(worn.indexBuilds, kept.indexBuilds, Label("kept: nor for a refresh about what is worn"))
        Equal(worn.indexKept, kept.indexKept, Label("kept: which does not ask either"))
        Check(Has(world.Section(WOLF), ("  The List Of What The Recipes Take: made %d times this session; kept over %d refreshes that changed no profession, rank or recording")
            :format(worn.indexBuilds, worn.indexKept)), Label("kept: the export says both"))

        -- The rank rises to the recipe's gray rank. The window stays closed: the refresh the
        -- skills watch asks for at a point gained is enough.
        world.rank = 164
        world.env.CaerdonWardrobe:RefreshItems("test")
        Check(world.Info(WOLF).hasUse == true, Label("a point below the gray rank: still a use"))
        Equal(Ingredients:GetDebugState(WOLF).indexBuilds, worn.indexBuilds + 1, Label("a rank that moved has the list made again"))
        world.rank = 165
        world.env.CaerdonWardrobe:RefreshItems("test")
        info = world.Info(WOLF)
        Check(info ~= nil and info.hasUse == false, Label("the gray rank reached: no use any more, with the window closed"))
        Equal(info and info.recipes[1].reading, "known, gray from rank 165", Label("and reads so"))
        Equal(info and info.recipes[1].recordedRank, 150, Label("on a recording as old as it was"))
        Equal(world.Status(WOLF), "sellable", Label("and it is one to sell"))

        -- Open again: the reagents are not read again, the difficulties are.
        world.rank = 166
        world.recipes[STEAK].difficulty = GRAY
        world.Open()
        Equal(world.schematicsAsked, 5, Label("opened again: no schematic is asked for a second time"))
        Equal(world.Saved().Cooking.recipes[STEAK].difficulty, GRAY, Label("opened again: the difficulty is read again"))
        info = world.Info(WOLF)
        Check(info ~= nil and info.hasUse == false, Label("opened again: a recipe gone gray is no use"))
        Equal(info and info.recipes[1].recordedRank, 166, Label("opened again: with the new rank"))
        Equal(world.reasons["recipes recorded"], nil, Label("opened again: the recording says nothing new, so nothing is judged again"))
        Equal(info and info.recipes[1].quantity, 1, Label("opened again: and the reagents it had"))

        -- A point gained by crafting, the window open. The client has the new rank when its
        -- event comes, and the watcher's frame hears the event before the recipe code's does:
        -- one refresh, made from the toon's rank and the rank saved for it alike.
        local function SkillRefreshes() return world.reasons.skills or 0 end
        local function SavedRank() return world.env.CaerdonRecipe:GetSavedRank("Cooking") end
        -- The window's events from before are a burst that is over, so the point is one of its own.
        world.client:Tick(20)
        local skillRefreshes = SkillRefreshes()
        world.ready = true
        world.rank = 167
        world.client:Fire("SKILL_LINES_CHANGED")
        world.client:Tick(20)
        Equal(SkillRefreshes() - skillRefreshes, 1, Label("a point with the window open: one refresh, not a second when the burst is over"))
        Check(Has(world.details.skills, "profession 185: 166 -> 167"), Label("a point with the window open: it names the toon's rank (" ..
            tostring(world.details.skills) .. ")"))
        Check(Has(world.details.skills, "saved Cooking: 166 -> 167"), Label("a point with the window open: and the saved rank with it"))
        Equal(SavedRank(), 167, Label("a point with the window open: the rank is saved"))
        world.ready = false

        -- The window closed, the client says nothing of the profession's own lines: the toon's
        -- rank refreshes, and the saved one follows when the window opens, at its event.
        skillRefreshes = SkillRefreshes()
        world.rank = 168
        world.client:Fire("SKILL_LINES_CHANGED")
        world.client:Tick(20)
        Equal(SkillRefreshes() - skillRefreshes, 1, Label("a point with the window closed: one refresh"))
        Equal(SavedRank(), 167, Label("a point with the window closed: the saved rank is as it was"))
        world.ready = true
        world.client:Fire("TRADE_SKILL_DATA_SOURCE_CHANGED")
        Equal(SkillRefreshes() - skillRefreshes, 2, Label("the window opened after it: the saved rank refreshes at the event"))
        Equal(world.details.skills, "saved Cooking: 167 -> 168", Label("the window opened after it: and is named"))
        world.client:Tick(20)
        Equal(SkillRefreshes() - skillRefreshes, 2, Label("the window opened after it: once"))
        world.ready = false

        -- A recipe learned between two openings.
        world.recipes[CAKE].learned = true
        world.client:Fire("NEW_RECIPE_LEARNED", CAKE)
        world.client:Tick(5)
        info = world.Info(SPIDER)
        Equal(info and info.recipes[1].reading, "known, gives skill until rank 215", Label("a recipe learned reads as known at once"))

        -- Another build: the client's data may have changed, so the reagents are read again.
        -- And a recipe's gray rank: what a recording says about an item is no longer what the
        -- last one said, with no event beside it, so the recording asks for the refresh.
        Equal(world.Status(BOAR), "sellable", Label("another build: before it, the boar meat is outgrown"))
        world.build = "70999"
        world.recipes[STEAK].slots = { Slot({ WOLF }, 2) }
        world.recipes[RIBS].trivial = 300
        world.Open()
        Equal(world.reasons["recipes recorded"], 1, Label("another build: a recording that changes an item's use judges the items again"))
        Equal(world.Status(BOAR), "", Label("another build: and the boar meat is kept"))
        Equal(world.schematicsAsked, 10, Label("another build: every schematic is read again"))
        info = world.Info(WOLF)
        Equal(info and info.recipes[1].quantity, 2, Label("another build: and the new reagents are the ones kept"))
        Equal(world.Info(SPICE) and #world.Info(SPICE).recipes, 1, Label("another build: a reagent a recipe dropped is gone"))

        -- Someone else's recipes say nothing about this toon.
        world.linked = true
        world.recipes[STEAK].difficulty = ORANGE
        world.Open()
        Equal(world.Saved().Cooking.recipes[STEAK].difficulty, GRAY, Label("a linked profession is not recorded"))
        world.linked = false

        -- A refresh about what is worn keeps the index; the profession dropped is found by the
        -- next refresh about anything, which is what the skills watch asks for.
        world.professions = { { "First Aid", FIRST_AID } }
        world.env.CaerdonWardrobe:RefreshItems("test", nil, "worn")
        Check(world.Info(WOLF) ~= nil, Label("a refresh about what is worn reads no profession again"))
        world.env.CaerdonWardrobe:RefreshItems("test")
        Equal(world.Info(WOLF), nil, Label("a profession dropped: its recipes no longer count"))
        section = world.Section(WOLF)
        Check(Has(section, "  Recorded But No Longer A Profession: Cooking"), Label("export: and the export says why"))
        world.professions = { { "Cooking", COOKING }, { "First Aid", FIRST_AID } }
        world.env.CaerdonWardrobe:RefreshItems("test")
        world.client:Tick(10)
        world.Errors(flavor)
    end

    ------------------------------------------------------------------------------------
    -- A client without the whole list, and another toon's recording
    ------------------------------------------------------------------------------------
    do
        local saved = {
            globalRecipeNameToID = {},
            Farrealm = {
                Dorn = {
                    knownRecipes = {}, scannedProfessions = {}, tools = {},
                    recipes = {
                        Cooking = { skillLine = COOKING, rank = 200, maxRank = 225, line = "Cooking", complete = true,
                            build = "70938", recipes = {
                                [STEAK] = { name = "Wolf Steak", learned = true, difficulty = GRAY, canSkillUp = false,
                                    skillUps = 0, maxTrivialLevel = 165, reagents = { [WOLF] = 1, [SPICE] = 1 } },
                            } },
                    },
                },
            },
        }
        local world = Start({ flavor = "forever", label = "filtered", fullList = false, saved = saved })

        -- The list as a filter left it.
        world.filtered = true
        world.listed = { STEAK }
        world.Open()
        local cooking = world.Saved().Cooking
        Equal(cooking and cooking.complete, false, "filtered: a filtered list is not the whole one")
        Check(world.Info(WOLF) ~= nil, "filtered: what it shows is recorded")
        Equal(world.Info(BOAR), nil, "filtered: what it hides is not")
        Check(Has(world.Section(WOLF), "    - Cooking: 1 recipes, 1 known, 0 favorites, a filtered list, "), "filtered: and the export says so")

        -- The filter off: the whole list.
        world.filtered = false
        world.listed = { STEAK, ROAST, CAKE, RIBS, MYSTERY }
        world.Open()
        Equal(world.Saved().Cooking.complete, true, "unfiltered: the whole list")
        Check(world.Info(BOAR) ~= nil, "unfiltered: every recipe is recorded")

        -- Filtered again: the recipes it hides stay as they were recorded.
        world.filtered = true
        world.listed = { STEAK }
        world.recipes[STEAK].difficulty = GRAY
        world.Open()
        Equal(world.Saved().Cooking.complete, true, "filtered after the whole list: still the whole one")
        Check(world.Info(BOAR) ~= nil, "filtered after the whole list: a hidden recipe is kept")
        Equal(world.Saved().Cooking.recipes[STEAK].difficulty, GRAY, "filtered after the whole list: a shown one is read again")

        -- The other toon's recording is in the export, and is not this toon's use.
        local section = world.Section(WOLF)
        Check(Has(section, "  Other Toons' Recipes That Take It:"), "other toon: listed in the export (" .. tostring(section) .. ")")
        Check(Has(section, "    - Dorn, Cooking (rank 200, auto): Wolf Steak (recipe 9001) x1: does not count: known, gray from rank 165"),
            "other toon: with its recipe and how it read there")
        Equal(#world.Info(WOLF).recipes, 1, "other toon: its recipe is not among this toon's")
        world.Errors("filtered")
    end

    ------------------------------------------------------------------------------------
    -- Other toons: what this toon has no use for and one of them does is one to send
    ------------------------------------------------------------------------------------
    do
        local function Recording(rank, recipes)
            return { skillLine = COOKING, rank = rank, maxRank = 225, line = "Cooking", complete = true, build = "70938",
                recipes = recipes }
        end
        local function Toon(recipes) return { knownRecipes = {}, scannedProfessions = {}, tools = {}, recipes = recipes } end
        local saved = {
            globalRecipeNameToID = {},
            Farrealm = {
                -- Still gets skill from the boar recipe; knows a wolf recipe that is gray to it.
                Dorn = Toon({ Cooking = Recording(90, {
                    [ROAST] = { name = "Roasted Boar", learned = true, difficulty = GREEN, maxTrivialLevel = 120,
                        reagents = { [BOAR] = 1, [SPICE] = 1 } },
                    [STEAK] = { name = "Wolf Steak", learned = true, difficulty = GRAY, maxTrivialLevel = 95,
                        reagents = { [WOLF] = 1 } },
                    -- In its list and not learned: what the recipe item PATTERN teaches.
                    [9401] = { name = "Clam Bake", learned = false, difficulty = ORANGE, maxTrivialLevel = 150,
                        reagents = {} },
                }) }),
                -- A profession this toon does not have, a recipe not learned yet.
                Mira = Toon({ Tailoring = { skillLine = 197, rank = 80, maxRank = 150, line = "Tailoring", complete = true,
                    build = "70938", recipes = {
                        [9101] = { name = "Linen Bag", learned = false, difficulty = ORANGE, maxTrivialLevel = 120,
                            reagents = { [CLOTH] = 3, [HIDE] = 1, [ARROW] = 100 } },
                    } } }),
                -- This toon's own recording of an earlier session.
                Zzyxa = Toon({ Cooking = Recording(150, {
                    [9301] = { name = "Old Stew", learned = true, difficulty = GREEN, maxTrivialLevel = 200,
                        reagents = { [CLAM] = 1 } },
                }) }),
                -- Dropped the profession since its recording.
                Olaf = Toon({ Cooking = Recording(40, {
                    [9201] = { name = "Ore Soup", learned = true, difficulty = ORANGE, maxTrivialLevel = 300,
                        reagents = { [ORE] = 1 } },
                }) }),
            },
        }
        -- Dorn has gained ten points since its recording; Olaf's profession reads 0.
        local professions = { Farrealm = {
            Dorn = { Cooking = { skillLevel = 100 } },
            Olaf = { Cooking = { skillLevel = 0 } },
        } }
        local world = Start({ flavor = "forever", label = "send", saved = saved, professions = professions, tooltip = true,
            vendors = true })
        local iconConfig = world.env.CaerdonWardrobeConfig.Icon
        Equal(iconConfig.ShowIngredientsForOtherToons, true, "send: on by default")
        Equal(iconConfig.IngredientsForOtherToons, nil, "send: which of its recipes count is each toon's to say, and no setting")

        -- What this toon recorded itself is its own and not another toon's.
        local own = world.Info(CLAM)
        Check(own ~= nil and own.hasUse and #own.recipes == 1 and #own.others == 0,
            "send: this toon's own recording is read as its own, from the session before")
        -- What it has no recipe for and another toon's recipes take is one to send.
        -- A recipe item another toon can learn has the same status (it had the icon for
        -- learning by another toon before): Dorn's list is recorded and lacks it.
        world.env.CaerdonRecipeData.Farrealm.Dorn.scannedProfessions.Cooking = true
        Equal(world.Item(PATTERN):GetUnneededRecipeStatus({ alreadyKnown = true }), "send",
            "send: a recipe this toon knows and another toon has not learned")
        iconConfig.ShowRecipesForOtherToons = false
        Equal(world.Item(PATTERN):GetUnneededRecipeStatus({ alreadyKnown = true }), "sellable", "send: sold with that option off")
        iconConfig.ShowRecipesForOtherToons = true
        -- A book that raises the profession's cap is of class Recipe and no recipe of any list
        -- (Expert Cookbook 16072 in a Forever client): the other toon's recorded whole list has
        -- no such name, before it learns the book or after, so nothing says it can learn it.
        do
            local lineTypes = world.env.Enum.TooltipDataLineType
            local SKILL = world.env.Enum.TooltipDataUsageRequirementType.Skill
            local REQUIRES = { text = "Requires Cooking (125)", type = lineTypes.UsageRequirement, requirementType = SKILL }
            local RAISES = { text = "Use: Teaches you how to be an Expert Cook, allowing a maximum of 225 cooking skill.",
                type = lineTypes.ItemSpellTriggerOnUse }
            local dornRecording = world.env.CaerdonRecipeData.Farrealm.Dorn.recipes.Cooking
            local dornRank = world.env.CaerdonProfessionData.Farrealm.Dorn.Cooking
            local book = world.Item(BOOK)
            local function Lists()
                local others = book:GetRecipeOtherToonInfo()
                return others and ("missing %d, too low %d, unknown %d, not in list %d"):format(#others.missing, #others.tooLow,
                    #others.unknown, #others.notInList), others
            end

            -- Nothing in its tooltip says what it gives: nothing is said about the toon.
            Equal(Lists(), "missing 0, too low 0, unknown 0, not in list 1",
                "book: a toon whose recorded list has no such recipe is not one that can learn it")
            Equal(book:GetUnneededRecipeStatus({ alreadyKnown = true }), nil,
                "book: so a book this toon knows is neither one to send nor one to sell")
            Equal(book:GetUnneededRecipeStatus({ alreadyKnown = false }), nil, "book: nor is one it does not know")
            Equal(world.TooltipLinesFor(BOOK, true), "", "book: and its tooltip names nobody")
            local recipeSection = world.Section(BOOK, "[Recipe]")
            Check(Has(recipeSection, "    Dorn (rank 100): not known (its recorded list has no recipe of this name: " ..
                "the item teaches no recipe of that list; its recorded cap 225, the cap the item gives nil)"),
                "book: the export says why (" .. tostring(recipeSection) .. ")")
            Check(Has(recipeSection, "  Toons Whose List Has No Such Recipe: 1"), "book: and counts the toon")

            -- The book as the client has it: the rank it asks for and the cap it gives.
            ITEMS[BOOK].tooltip = { RAISES, REQUIRES }
            local requirement = book:GetSkillRequirement()
            Check(requirement ~= nil and requirement.skillName == "Cooking" and requirement.rank == 125 and requirement.useNumber == 225,
                "caps: the tooltip's skill, rank and the one number of its use line are read")
            -- The other toon's cap is at the book's: it has learned it.
            Equal(Lists(), "missing 0, too low 0, unknown 0, not in list 0", "caps: a toon at the cap the book gives has learned it")
            Equal(book:GetUnneededRecipeStatus({ alreadyKnown = true }), "sellable",
                "caps: so a book this toon knows and nobody else wants is one to sell")
            Check(Has(world.Section(BOOK, "[Recipe]"), "    Dorn (rank 100): has learned it (its recorded cap 225 is at the cap " ..
                "the item gives, 225)"), "caps: and the export says so")
            -- Below the book's cap and below the rank the book asks for: not yet.
            dornRecording.maxRank = 150
            Equal(Lists(), "missing 0, too low 1, unknown 0, not in list 0",
                "caps: a toon below the cap lacks it, and below the rank the book asks for cannot learn it yet")
            Equal(book:GetUnneededRecipeStatus({ alreadyKnown = true }), "send",
                "caps: one to send all the same: the ledger keeps a second copy from being sent while the toon waits")
            Equal(world.TooltipLinesFor(BOOK, true), "(gear) Dorn => Cooking 100/125",
                "caps: the tooltip of a book this toon knows says what the other toon needs")
            Equal(world.TooltipLinesFor(BOOK, false), "(gear) Dorn => Cooking 100/125",
                "caps: and so does the tooltip of one it does not know, since it is why the icon is there")
            recipeSection = world.Section(BOOK, "[Recipe]")
            Check(Has(recipeSection, "    Dorn (rank 100): lacks it (its recorded cap 150 is below the cap the item gives, 225): " ..
                "rank too low (Cooking 100, the item asks for 125)"), "caps: the export says both (" .. tostring(recipeSection) .. ")")
            Check(Has(recipeSection, "  Item Asks For: Cooking 125") and Has(recipeSection, "  Cap The Item Gives: 225") and
                Has(recipeSection, "  Toons Whose Rank Is Too Low: 1"), "caps: with what the item asks for and gives")
            -- At the rank the book asks for: one to send.
            dornRank.skillLevel = 125
            Equal(Lists(), "missing 1, too low 0, unknown 0, not in list 0", "caps: at the rank the book asks for it can learn it")
            Equal(book:GetUnneededRecipeStatus({ alreadyKnown = true }), "send", "caps: and the book is one to send")
            Equal(world.TooltipLinesFor(BOOK, true), "(mail) Dorn => Cooking 125", "caps: with the toon in the tooltip")
            -- A recording made on one of several skill lines says nothing about the profession's cap.
            dornRecording.line = "Outland Cooking"
            Equal(Lists(), "missing 0, too low 0, unknown 0, not in list 1", "caps: a cap of one skill line of several is not compared")
            dornRecording.line = "Cooking"
            -- A use line whose number is not above the rank asked for is no cap.
            ITEMS[BOOK].tooltip = { { text = "Use: Teaches you 5 ways to burn a steak.", type = lineTypes.ItemSpellTriggerOnUse }, REQUIRES }
            Equal(Lists(), "missing 0, too low 0, unknown 0, not in list 1", "caps: a number that is not above the rank asked for is no cap")
            -- Nor is one of two numbers.
            ITEMS[BOOK].tooltip = { { text = "Use: Teaches 2 ways to reach 225 cooking skill.", type = lineTypes.ItemSpellTriggerOnUse },
                REQUIRES }
            Equal(Lists(), "missing 0, too low 0, unknown 0, not in list 1", "caps: a use line with two numbers gives no cap")
            ITEMS[BOOK].tooltip = nil
            dornRecording.maxRank = 225

            -- A recipe of the list asks for a rank too.
            dornRank.skillLevel = 100
            local pattern = world.Item(PATTERN)
            Check(Has(world.Section(PATTERN, "[Recipe]"), "    Dorn (rank 100): lacks it (in its recorded list, not learned): " ..
                "can learn it (the item asks for no rank)"), "rank: a recipe that asks for no rank is one the toon can learn")
            ITEMS[PATTERN].tooltip = { { text = "Requires Cooking (120)", type = lineTypes.UsageRequirement, requirementType = SKILL } }
            Equal(pattern:GetUnneededRecipeStatus({ alreadyKnown = true }), "send",
                "rank: a recipe the other toon's rank is too low for is one to send as well")
            Equal(world.TooltipLinesFor(PATTERN, true), "(gear) Dorn => Cooking 100/120", "rank: and its tooltip says what it waits for")
            -- The ledger: the other toon has a copy in its bags as they were last seen, so a
            -- second one is not sent. This toon knows the recipe, so the spare is one to sell.
            local realmKey = world.env.CaerdonAPI:GetRealmKey()
            rawset(world.env, "CaerdonLedgerData", { [realmKey] = { Dorn = { bags = { [PATTERN] = 1 }, mail = {}, sent = {} } } })
            Equal(pattern:GetUnneededRecipeStatus({ alreadyKnown = true }), "sellable",
                "ledger: a recipe the other toon already carries is not one to send, and a known one is a spare to sell")
            Equal(pattern:GetUnneededRecipeStatus({ alreadyKnown = false }), nil, "ledger: one this toon does not know is left as it is")
            -- A toon that has a copy has no row as the settings start: it only says why the
            -- item has no mail icon.
            Equal(world.TooltipLinesFor(PATTERN, true), "", "ledger: and the tooltip has no row for the toon that has one")
            world.env.CaerdonWardrobeConfig.Tooltip.ShowToonsWithCopy = true
            Equal(world.TooltipLinesFor(PATTERN, true), "(has) Dorn => has one", "ledger: with those rows switched on it says the toon has one")
            Check(Has(world.Section(PATTERN, "[Recipe]"), "    Ledger, Dorn: 1 in its bags, 0 in its bank, 0 in its mailbox, 0 sent to it: it has a copy"),
                "ledger: the export says what the ledger has of it with that toon")
            local ledgerSection = world.Section(PATTERN, "[Ledger]")
            Check(Has(ledgerSection, "  Counts This Item: yes") and tostring(ledgerSection):find("Client's Count Of It: ", 1, true) ~= nil,
                "ledger: and the export of any item has the ledger's section, with what the client counts of the item")
            dornRank.skillLevel = 120
            Equal(pattern:GetUnneededRecipeStatus({ alreadyKnown = true }), "sellable", "ledger: the same for a toon at the rank")
            Equal(world.TooltipLinesFor(PATTERN, true), "(has) Dorn => has one", "ledger: with the same line")
            -- One on its way counts as one it has; a note older than a mail lives does not.
            world.env.CaerdonLedgerData[realmKey].Dorn = { bags = {}, mail = {}, sent = { [PATTERN] = { { count = 1, at = world.env.time(), from = "Zzyxa" } } } }
            Equal(pattern:GetUnneededRecipeStatus({ alreadyKnown = true }), "sellable", "ledger: a copy sent to it counts")
            world.env.CaerdonLedgerData[realmKey].Dorn.sent[PATTERN][1].at = world.env.time() - 31 * 24 * 60 * 60
            Equal(pattern:GetUnneededRecipeStatus({ alreadyKnown = true }), "send", "ledger: one sent longer ago than a mail lives does not")
            rawset(world.env, "CaerdonLedgerData", nil)
            Equal(pattern:GetUnneededRecipeStatus({ alreadyKnown = true }), "send", "rank: at the rank it asks for it is one to send")
            -- Enough to send: this toon has a copy on its way for the one toon that lacks it,
            -- so a copy it does not hold is left as it is, and is no spare to sell either. A
            -- copy it keeps to learn itself is not one of those to send.
            local ownName = world.env.UnitName("player")
            rawset(world.env, "CaerdonLedgerData", { [realmKey] = { [ownName] = { bags = {}, bank = {}, mail = {}, asked = {},
                sent = { [PATTERN] = { { count = 1, at = world.env.time(), from = "the auction house" } } } } } })
            local verdict = { alreadyKnown = true }
            Equal(pattern:GetUnneededRecipeStatus(verdict), nil, "enough: with a copy for the one toon that lacks it, another is not one to get")
            Check(verdict.spareCopies ~= nil and verdict.spareCopies.spare == 1 and verdict.spareCopies.wanting == 1,
                "enough: and the verdict says what it has for whom")
            verdict = { alreadyKnown = false, ownCopies = world.env.CaerdonLedger:GetOwnCopies(PATTERN) }
            Equal(pattern:GetUnneededRecipeStatus(verdict), "send", "enough: the copy it keeps to learn itself is not one to send")
            rawset(world.env, "CaerdonLedgerData", nil)
            -- A skill the toon has no saved rank for is not held against it.
            ITEMS[PATTERN].tooltip = { { text = "Requires Outland Cooking (50)", type = lineTypes.UsageRequirement, requirementType = SKILL } }
            Equal(pattern:GetUnneededRecipeStatus({ alreadyKnown = true }), "send",
                "rank: a skill line the toon has no saved rank for holds nothing back")
            Check(Has(world.Section(PATTERN, "[Recipe]"), ": can learn it (no rank saved for Outland Cooking, so none is held against 50)"),
                "rank: and the export says so")
            ITEMS[PATTERN].tooltip = nil
            dornRank.skillLevel = 100

            -- A toon whose recipes were read before whole lists were recorded: judged as
            -- before, by the recipes it knows, until its profession is opened again.
            world.env.CaerdonProfessionData.Farrealm.Bera = { Cooking = { skillLevel = 60 } }
            world.env.CaerdonRecipeData.Farrealm.Bera = { knownRecipes = {}, scannedProfessions = { Cooking = true }, tools = {} }
            local _, others = Lists()
            Check(others ~= nil and #others.missing == 1 and others.missing[1].name == "Bera" and #others.notInList == 1,
                "book: a toon with no recording of its whole list is judged by the recipes it knows")
            Check(Has(world.Section(BOOK, "[Recipe]"), "    Bera (rank 60): lacks it (not among the recipes it knows; " ..
                "its whole list is not recorded, open the profession on that toon)"), "book: and the export says which it was")
            world.env.CaerdonProfessionData.Farrealm.Bera = nil
            world.env.CaerdonRecipeData.Farrealm.Bera = nil
        end
        Equal(world.Status(CLOTH), "send", "send: an ingredient of a profession this toon lacks, for a recipe not learned there")
        Equal(world.Status(BOAR), "send", "send: an ingredient the other toon still gets skill from")
        Equal(world.Status(SPICE), "send", "send: and another one of the same recipe")
        Equal(world.Status(WOLF), "", "send: not one whose recipe is gray to the other toon")
        Equal(world.Status(ORE), "", "send: not for a toon that dropped the profession")
        Equal(world.Status(HIDE), "", "send: not one that binds when picked up")
        -- A hunter's arrows, which an engineer's recipe takes: seen in a Forever client.
        Check(world.Info(ARROW) ~= nil and #world.Info(ARROW).wantedBy == 1, "arrows: another toon's recipe takes them")
        Equal(world.Status(ARROW), "", "arrows: an item that is no trade good and no crafting reagent is not one to send")
        Equal(world.TooltipLines(ARROW), "", "arrows: and its tooltip names nobody")
        -- What vendors everywhere sell, the other toon buys where it stands (Star Wood, which
        -- 75 vendors sell, had the mail icon in a Forever client). What a few vendors sell is
        -- still sent: their stock may be a handful.
        do
            local vendorInfo = world.Item(SPICE):GetVendorInfo()
            Check(vendorInfo ~= nil and vendorInfo.vendorCount == 0 and vendorInfo.isCommon == false,
                "vendors: with QuestieDB, an item no vendor sells reads as that")
            world.vendors[SPICE] = 19
            world.env.CaerdonWardrobe:RefreshItems("test")
            Equal(world.Status(SPICE), "send", "vendors: an ingredient a few vendors sell is still one to send")
            world.vendors[SPICE] = 20
            world.env.CaerdonWardrobe:RefreshItems("test")
            Equal(world.Status(SPICE), "", "vendors: one that vendors everywhere sell is not")
            Equal(world.TooltipLines(SPICE), "", "vendors: and its tooltip names nobody")
            Equal(world.Status(BOAR), "send", "vendors: the other ingredient of the same recipe still is")
            local section = world.Section(SPICE)
            Check(Has(section, "  Vendors That Sell It: 20 (QuestieDB)"), "vendors: the export says how many sell it (" ..
                tostring(section) .. ")")
            Check(Has(section, "  Common Vendor Good: true (from 20 vendors on; never one to send)"),
                "vendors: and what that makes it")
            Check(Has(section, "  Status From This Rule: none"), "vendors: and that the rule gave nothing")
            world.env.CaerdonToons:SetProfessionMode("Dorn", "Cooking", "known")
            Equal(world.Status(SPICE), "", "vendors: nor with every recipe the other toon knows counting")
            world.env.CaerdonToons:SetProfessionMode("Dorn", "Cooking", nil)
            world.vendors[SPICE] = nil
            world.env.CaerdonWardrobe:RefreshItems("test")
            Equal(world.Status(SPICE), "send", "vendors: without the vendors it is one to send again")
        end
        -- A quest of this toon's comes before another toon.
        do
            local getItemQuestInfo = world.env.CaerdonQuestItems.GetItemQuestInfo
            local questAnswer = { hasQuestValue = true, isActive = false, isUpcoming = true, quests = {} }
            world.env.CaerdonQuestItems.GetItemQuestInfo = function(_, itemID)
                return (itemID == BOAR or itemID == PATTERN) and questAnswer or nil
            end
            world.env.CaerdonWardrobe:RefreshItems("test")
            Equal(world.Status(BOAR), "quest", "send: an ingredient a quest still to come takes has the quest's icon")
            Equal(world.Status(PATTERN), "quest", "send: and so has a recipe another toon could learn")
            questAnswer = { hasQuestValue = false, isActive = false, isUpcoming = true, quests = {} }
            world.env.CaerdonWardrobe:RefreshItems("test")
            Equal(world.Status(BOAR), "", "send: and is not one to send with that icon switched off")
            world.env.CaerdonQuestItems.GetItemQuestInfo = getItemQuestInfo
            world.env.CaerdonWardrobe:RefreshItems("test")
            Equal(world.Status(BOAR), "send", "send: without the quest it is one to send again")
            Equal(world.Status(PATTERN), "send", "send: and so is the recipe")
        end
        Equal(world.TooltipLines(BOAR), "(mail) Dorn => Cooking 100", "send: the tooltip names the toon, with its saved rank")
        Equal(world.TooltipLines(WOLF), "", "send: and says nothing where nothing is to send")
        local info = world.Info(BOAR)
        Equal(info and info.others[1].reading, "known, gives skill until rank 120", "send: read by the other toon's saved rank")

        -- This toon's own recipes come first.
        world.Open()
        Equal(world.Status(SPICE), "", "own use: an ingredient this toon still gets skill from is kept, whoever else does")
        Equal(world.TooltipLines(SPICE), "", "own use: and its tooltip names nobody")
        Equal(#world.Info(WOLF).others, 1, "own use: this toon's own recording is not among the other toons'")
        Equal(world.Status(BOAR), "send", "outgrown here: sent rather than sold while another toon gets skill from it")
        local section = world.Section(BOAR)
        Check(Has(section, "  Status From This Rule: send"), "export: what the rule gave (" .. tostring(section) .. ")")
        Check(Has(section, "  Wanted By: Dorn (Cooking 100, for Roasted Boar)"), "export: for whom")
        Check(Has(section, "    - Dorn, Cooking (rank 100, auto): Roasted Boar (recipe 9002) x1: counts: known, gives skill until rank 120"),
            "export: and by which recipe")

        -- A profession set aside (CaerdonToons, the Toons settings page): the player says a
        -- toon is not working on it, and it counts for nothing, as though the toon did not
        -- have it. Another toon's first: nothing is sent to it for that profession.
        do
            local toons = world.env.CaerdonToons
            local realmKey = world.env.CaerdonAPI:GetRealmKey()
            local pattern = world.Item(PATTERN)
            Equal(toons:CountsProfession("Dorn", "Cooking"), true, "set aside: a profession counts until the player says otherwise")
            Check(world.env.CaerdonToonData == nil or world.env.CaerdonToonData[realmKey].Dorn == nil,
                "set aside: and nothing is saved for a toon nothing is chosen for")
            Equal(pattern:GetUnneededRecipeStatus({ alreadyKnown = true }), "send", "set aside: before, the recipe is one to send")
            local before = world.reasons.toons or 0
            Equal(toons:SetProfessionMode("Dorn", "Cooking", "none"), true, "set aside: the choice is taken")
            Equal(world.reasons.toons, before + 1, "set aside: and the icons are judged again once")
            Equal(world.details.toons, "Dorn's Cooking: none", "set aside: with what was chosen as the reason")
            Equal(world.env.CaerdonToonData[realmKey].Dorn.keeps.Cooking, "none", "set aside: saved by realm and toon")
            Equal(toons:SetProfessionMode("Dorn", "Cooking", "none"), false, "set aside: the same choice again changes nothing")
            Equal(world.reasons.toons, before + 1, "set aside: and refreshes nothing")
            Equal(world.Status(BOAR), "sellable", "set aside: an outgrown ingredient the toon's profession took is sold, not sent")
            Equal(world.TooltipLines(BOAR), "", "set aside: its tooltip names nobody")
            local info = world.Info(BOAR)
            Check(info ~= nil and #info.others == 0 and #info.wantedBy == 0 and #info.othersSetAside == 1,
                "set aside: the toon's recipe is in none of the lists that count")
            local aside = world.Section(BOAR)
            Check(Has(aside, "  Other Toons' Recipes Of A Profession That Counts For Nothing (Toons page; not counted):") and
                Has(aside, "    - Dorn, Cooking (rank 100): Roasted Boar (recipe 9002) x1: known, gives skill until rank 120"),
                "set aside: the export names the recipe that was left out (" .. tostring(aside) .. ")")
            Check(not Has(aside, "Wanted By"), "set aside: and nobody that wants it")
            -- A recipe of that profession is not one to send to it either.
            Equal(pattern:GetUnneededRecipeStatus({ alreadyKnown = true }), "sellable",
                "set aside: a known recipe of that profession is a spare to sell, not one to send")
            Equal(pattern:GetUnneededRecipeStatus({ alreadyKnown = false }), nil, "set aside: one this toon does not know is left as it is")
            Equal(world.TooltipLinesFor(PATTERN, true), "", "set aside: and the recipe's tooltip names nobody")
            Check(Has(world.Section(PATTERN, "[Recipe]"), "  Toons Left Out, Profession Set Aside (Toons page): Dorn"),
                "set aside: the recipe's export says which toon was not asked")
            Equal(world.Status(CLOTH), "send", "set aside: another toon's other profession still counts")
            -- Taken back: as before, and nothing is left in the saved data.
            Equal(toons:SetProfessionMode("Dorn", "Cooking", nil), true, "set aside: taken back")
            Equal(world.details.toons, "Dorn's Cooking: the default", "set aside: which the refresh names")
            Equal(world.env.CaerdonToonData[realmKey].Dorn, nil, "set aside: a toon with nothing set aside has no record")
            Equal(world.Status(BOAR), "send", "set aside: the ingredient is one to send again")
            Equal(pattern:GetUnneededRecipeStatus({ alreadyKnown = true }), "send", "set aside: and so is the recipe")
            Check(not Has(world.Section(PATTERN, "[Recipe]"), "Toons Left Out"), "set aside: and the export names nobody left out")

            -- This toon's own: its recipes keep nothing. Spice was kept for a recipe that
            -- gives skill; with that not counting, another toon's recipe that takes it does.
            local own = world.env.UnitName("player")
            -- A recipe it could learn: the star, and the gear below the rank the item asks for.
            local lineTypes = world.env.Enum.TooltipDataLineType
            local SKILL = world.env.Enum.TooltipDataUsageRequirementType.Skill
            local function Asks(rank, met)
                ITEMS[PATTERN].tooltip = { { text = ("Requires Cooking (%d)"):format(rank), type = lineTypes.UsageRequirement,
                    requirementType = SKILL, usable = met, leftColor = met and nil or { r = 1, g = 0.125, b = 0.125 } } }
                world.env.CaerdonWardrobe:RefreshItems("scenario")
            end
            Asks(1, true)
            Equal(world.Status(PATTERN), "own", "own aside: before, a recipe this toon could learn has the star")
            Check(not Has(world.Section(PATTERN, "[Recipe]"), "Nothing To Learn Here"), "own aside: and the export says nothing of it")
            Asks(300, false)
            Equal(world.Status(PATTERN), "lowSkill", "own aside: and the gear below the rank it asks for")
            -- Set aside: nothing to learn here, as on a toon without the profession, and
            -- what comes next decides: another toon that works on it wants the recipe.
            toons:SetProfessionMode(own, "Cooking", "none")
            Equal(world.Status(PATTERN), "send", "own aside: a recipe below its rank has no gear, and is one to send")
            Asks(1, true)
            Equal(world.Status(PATTERN), "send", "own aside: a recipe it could learn now has no star, and is one to send")
            Check(Has(world.Section(PATTERN, "[Recipe]"),
                "  Nothing To Learn Here, Profession Set Aside For This Toon (Toons page): Cooking"),
                "own aside: the recipe's export says why")
            -- With nobody to send it to it is a spare to sell, as a known recipe is.
            toons:SetProfessionMode("Dorn", "Cooking", "none")
            Equal(world.Status(PATTERN), "sellable", "own aside: with no toon that wants it, it is one to sell")
            -- But for a toon with the profession whose recipes were never recorded: it may
            -- want this one.
            world.env.CaerdonProfessionData.Farrealm.Bera = { Cooking = { skillLevel = 60 } }
            world.env.CaerdonWardrobe:RefreshItems("scenario")
            Equal(world.Status(PATTERN), "collected", "own aside: not while a toon that was never recorded may want it")
            world.env.CaerdonProfessionData.Farrealm.Bera = nil
            world.env.CaerdonWardrobe:RefreshItems("scenario")
            Equal(world.Status(PATTERN), "sellable", "own aside: and one to sell again without that toon")
            toons:SetProfessionMode("Dorn", "Cooking", nil)
            toons:SetProfessionMode(own, "Cooking", nil)
            Equal(world.Status(PATTERN), "own", "own aside: taken back, the recipe has its star again")
            ITEMS[PATTERN].tooltip = nil
            world.env.CaerdonWardrobe:RefreshItems("scenario")
            Equal(world.Status(SPICE), "", "own aside: before, an ingredient this toon gets skill from is kept")
            Equal(world.Item(WOLF):IsIngredientKeptFromAuction(), true, "own aside: and kept from the auction icon")
            toons:SetProfessionMode(own, "Cooking", "none")
            Equal(world.Status(SPICE), "send", "own aside: an ingredient of a profession set aside is one to send to a toon that uses it")
            Equal(world.Item(WOLF):IsIngredientKeptFromAuction(), false, "own aside: and is not kept from the auction icon")
            info = world.Info(WOLF)
            Check(info ~= nil and #info.recipes == 0 and #info.setAside == 1 and info.hasUse == false and
                info.isOutgrown == false and info.undecided == 0, "own aside: its recipes are counted nowhere")
            Equal(world.Status(WOLF), "", "own aside: one nobody else gets skill from has no icon, as one no recipe takes")
            Equal(world.Status(BOAR), "send", "own aside: one another toon gets skill from is still one to send")
            aside = world.Section(WOLF)
            Check(Has(aside, "  This Toon's Professions That Count For Nothing (Toons page): Cooking"),
                "own aside: the export names the profession (" .. tostring(aside) .. ")")
            Check(Has(aside, "  Has A Use: no recorded recipe takes it"), "own aside: says that no recipe counts")
            Check(Has(aside, "  Recipes Of A Profession That Counts For Nothing That Take It (not counted):") and
                Has(aside, "    - Cooking: Wolf Steak (recipe 9001) x1: known, gives skill until rank 165"),
                "own aside: and which recipe would have")
            -- The window opened meanwhile: the recording is made and changes nothing.
            before = world.reasons["recipes recorded"] or 0
            world.Open()
            Equal(world.reasons["recipes recorded"] or 0, before, "own aside: a recording of a profession set aside refreshes nothing")
            Equal(world.Status(SPICE), "send", "own aside: and the ingredient is still one to send")
            -- A profession that was never opened is no longer one to open.
            Check(Has(aside, "  Not Recorded (open the profession once): First Aid"), "own aside: a profession not recorded is named as one to open")
            toons:SetProfessionMode(own, "First Aid", "none")
            aside = world.Section(WOLF)
            Check(not Has(aside, "Not Recorded") and
                Has(aside, "  This Toon's Professions That Count For Nothing (Toons page): Cooking, First Aid"),
                "own aside: and not once it is set aside")
            toons:SetProfessionMode(own, "First Aid", nil)
            toons:SetProfessionMode(own, "Cooking", nil)
            Equal(world.Status(SPICE), "", "own aside: taken back, the ingredient is kept again")
            Equal(world.Item(WOLF):IsIngredientKeptFromAuction(), true, "own aside: from the auction icon as well")
            Equal(next(world.env.CaerdonToonData[realmKey]), nil, "own aside: and nothing is left in the saved data")
            world.Errors("set aside")
        end
        -- Outgrown here and sold by vendors everywhere: not sent, so it is one to sell.
        world.vendors[BOAR] = 75
        world.env.CaerdonWardrobe:RefreshItems("test")
        Equal(world.Status(BOAR), "sellable", "vendors: an outgrown ingredient vendors everywhere sell is sold, not sent")
        world.vendors[BOAR] = nil
        world.env.CaerdonWardrobe:RefreshItems("test")
        Equal(world.Status(BOAR), "send", "vendors: and sent again without them")

        -- Outgrown here and gray there: sold, unless a recipe the other toon knows is enough.
        world.rank = 170
        world.env.CaerdonWardrobe:RefreshItems("test")
        Equal(world.Status(WOLF), "sellable", "gray there: an ingredient nobody gets skill from is one to sell")
        world.env.CaerdonToons:SetProfessionMode("Dorn", "Cooking", "known")
        Equal(world.Status(WOLF), "send", "any use: one the other toon knows a recipe for is one to send, where it keeps all it knows")
        Equal(world.TooltipLines(WOLF), "(mail) Dorn => Cooking 100, no skill", "any use: and the tooltip says which kind of use")
        Check(world.rowGreen == false, "any use: in gray")
        Equal(world.TooltipLines(BOAR), "(mail) Dorn => Cooking 100", "any use: a toon that gets skill is named once")
        Check(world.rowGreen == true, "any use: in green")
        world.env.CaerdonToons:SetProfessionMode("Dorn", "Cooking", nil)

        -- The option off: other toons are not looked at.
        iconConfig.ShowIngredientsForOtherToons = false
        world.env.CaerdonWardrobe:RefreshItems("test")
        Equal(world.Status(BOAR), "sellable", "send off: an outgrown ingredient is one to sell")
        Equal(world.Status(CLOTH), "", "send off: one of another toon's profession is left alone")
        Equal(world.TooltipLines(BOAR), "", "send off: and the tooltip names nobody")
        iconConfig.ShowIngredientsForOtherToons = true
        world.env.CaerdonWardrobe:RefreshItems("test")

        -- A toon forgotten (CaerdonToons:Forget, the Toons page's button): what was saved
        -- about it is gone from every table filed by realm and toon, and with it every
        -- reason to send it something.
        do
            local toons = world.env.CaerdonToons
            local realmKey = world.env.CaerdonAPI:GetRealmKey()
            local own = world.env.UnitName("player")
            toons:SetProfessionMode("Dorn", "Cooking", "known")
            Equal(world.Status(WOLF), "send", "forget: before, an ingredient the toon uses is one to send")
            rawset(world.env, "CaerdonLedgerData", { [realmKey] = { Dorn = { bags = { [PATTERN] = 1 }, mail = {}, sent = {} },
                [own] = { bags = {}, bank = {}, mail = {}, asked = {}, sent = {} } } })
            rawset(world.env, "CaerdonLearnerData", { [realmKey] = { Dorn = { answers = { [BOOK] = "own" }, spells = {} } } })
            toons:SetProfessionMode("Dorn", "Cooking", "none")
            toons:SetProfessionMode("Dorn", "Cooking", nil)
            toons:SetProfessionMode("Dorn", "Fishing", "none")
            Equal(toons:Forget(own), 0, "forget: the toon that is played is never forgotten")
            Check(world.env.CaerdonRecipeData[realmKey][own] ~= nil and world.env.CaerdonLedgerData[realmKey][own] ~= nil,
                "forget: and its records stay")
            local before = world.reasons.toons or 0
            Equal(toons:Forget("Dorn"), 5, "forget: a toon is removed from every saved table that had it")
            Equal(world.reasons.toons, before + 1, "forget: with one refresh")
            Equal(world.details.toons, "Dorn forgotten (5 records)", "forget: that says so")
            for _, name in ipairs({ "CaerdonProfessionData", "CaerdonRecipeData", "CaerdonLedgerData", "CaerdonLearnerData",
                "CaerdonToonData" }) do
                Equal(world.env[name][realmKey].Dorn, nil, "forget: nothing is left of it in " .. name)
            end
            Check(world.env.CaerdonRecipeData[realmKey].Mira ~= nil, "forget: another toon's records stay")
            Equal(world.Status(WOLF), "sellable", "forget: nothing is sent to a toon that was forgotten")
            Equal(world.Status(CLOTH), "send", "forget: what another toon uses still is")
            Equal(world.Item(PATTERN):GetUnneededRecipeStatus({ alreadyKnown = true }), "sellable",
                "forget: and a recipe it could have learned is a spare to sell")
            Equal(world.env.CaerdonLearners:GetSavedAnswers(BOOK), nil, "forget: nor is it one that could learn a book")
            Equal(toons:Forget("Dorn"), 0, "forget: a toon nothing is saved about is not forgotten twice")
            Equal(world.reasons.toons, before + 1, "forget: and refreshes nothing")
        end
        world.Errors("send")

        -- Which recipes count (CaerdonToons' modes, the Toons page), on a toon of its own:
        -- a cook at the cap, where no recipe gives a point.
        do
            local PIE, BROTH, STOCK, FEAST = 9011, 9012, 9013, 9014
            local BONE, HERB, STOCKPOT, TRUFFLE, ROOT = 970021, 970022, 970023, 970024, 970025
            for itemID, name in pairs({ [BONE] = "Old Bone", [HERB] = "Kitchen Herb", [STOCKPOT] = "Pot of Stock",
                [TRUFFLE] = "Truffle", [ROOT] = "Bitter Root" }) do
                ITEMS[itemID] = Goods(name)
            end
            local capped = Start({ flavor = "forever", label = "modes", tooltip = true })
            capped.rank, capped.cap = 225, 225
            capped.recipes = {
                -- Known and not gray at the cap: one of its best.
                [PIE] = { name = "Truffle Pie", learned = true, difficulty = GREEN, canSkillUp = false, skillUps = 1,
                    trivial = 240, slots = { Slot({ TRUFFLE }, 1), Slot({ STOCKPOT }, 1) } },
                -- Not learned and not gray: nothing it can make, and no skill to gain by it.
                [FEAST] = { name = "Root Feast", learned = false, difficulty = ORANGE, canSkillUp = false, skillUps = 1,
                    trivial = 260, slots = { Slot({ ROOT }, 2) } },
                -- Known and gray.
                [BROTH] = { name = "Herb Broth", learned = true, difficulty = GRAY, canSkillUp = false, skillUps = 1,
                    trivial = 90, slots = { Slot({ HERB }, 1) } },
                -- Known and gray, and it makes what the pie takes.
                [STOCK] = { name = "Pot of Stock", learned = true, difficulty = GRAY, canSkillUp = false, skillUps = 1,
                    trivial = 60, output = STOCKPOT, slots = { Slot({ BONE }, 3) } },
            }
            capped.listed = { PIE, FEAST, BROTH, STOCK }
            capped.Open()
            local toons = capped.env.CaerdonToons
            local own = capped.env.UnitName("player")
            local saved = capped.Saved().Cooking
            Equal(saved.version, 4, "modes: a recording says which version it is")
            Equal(saved.recipes[STOCK].output, STOCKPOT, "modes: it has what a recipe makes")
            Equal(saved.recipes[PIE].output, false, "modes: and that a recipe makes no item the client names")
            Equal(saved.recipes[PIE].favorite, nil, "modes: no recipe is a favorite yet")
            local function Uses(itemID)
                local info = capped.Info(itemID)
                if not info or #info.recipes == 0 then
                    return "no recipe"
                end
                return info.hasUse and "use" or info.isOutgrown and "none counts" or "undecided"
            end
            local function All()
                return string.format("truffle %s, root %s, herb %s, bone %s", Uses(TRUFFLE), Uses(ROOT), Uses(HERB), Uses(BONE))
            end
            Equal(toons:GetOwnProfessionMode("Cooking"), "auto", "modes: nothing chosen is the first mode")
            Equal(All(), "truffle use, root none counts, herb none counts, bone use",
                "auto at the cap: what it knows that is not gray, and what makes an ingredient of that")
            local info = capped.Info(ROOT)
            Equal(info.recipes[1].state, "capped", "auto at the cap: a recipe that is not gray gives no skill there")
            Equal(info.recipes[1].reading, "not learned, gray from rank 260, no skill at the cap of 225", "auto at the cap: which the reading says")
            Equal(capped.Info(BONE).recipes[1].reading, "known, gray from rank 60; makes an ingredient of Truffle Pie",
                "auto at the cap: a recipe that makes an ingredient says what for")
            Equal(capped.Info(BONE).recipes[1].feeds, "Truffle Pie", "auto at the cap: by its name")
            Equal(capped.Status(ROOT), "sellable", "auto at the cap: what only a recipe it has not learned takes is one to sell")
            Equal(capped.Status(TRUFFLE), "", "auto at the cap: what one of its best takes is kept")
            Equal(capped.Status(BONE), "", "auto at the cap: and so is what makes its ingredient")
            Check(Has(capped.Section(BONE), "    - Cooking: Pot of Stock (recipe 9013) x3: counts: known, gray from rank 60; makes an ingredient of Truffle Pie"),
                "auto at the cap: the export says why it counts (" .. tostring(capped.Section(BONE)) .. ")")
            Check(Has(capped.Section(ROOT), "  Recipes That Count (Toons page): Cooking: auto"), "auto at the cap: and the mode")
            -- Below the cap the same recipes give skill, learned or not.
            capped.cap = 300
            capped.env.CaerdonWardrobe:RefreshItems("test")
            Equal(All(), "truffle use, root use, herb none counts, bone use", "auto below the cap: what would give skill, learned or not")
            Equal(capped.Info(ROOT).recipes[1].state, "skill", "auto below the cap: a recipe not learned would give skill")
            capped.cap = 225
            capped.env.CaerdonWardrobe:RefreshItems("test")
            Equal(Uses(ROOT), "none counts", "auto: and at the cap again it does not")
            Check(Has(capped.Section(ROOT), ", at a cap of 225, the last by its list (no recipe is gray from 300 or above)"),
                "auto at the cap: the export says the cap is read as the last (" .. tostring(capped.Section(ROOT)) .. ")")
            -- A cap the toon can still have raised: the list has a recipe for a rank the cap
            -- does not reach, which is one that turns gray a step of the ranks above it. The
            -- toon is read as one that is leveling.
            local GRAND, PEPPER = 9015, 970026
            ITEMS[PEPPER] = Goods("Far Pepper")
            capped.recipes[GRAND] = { name = "Grand Roast", learned = false, difficulty = ORANGE, canSkillUp = false, skillUps = 1,
                trivial = 299, slots = { Slot({ PEPPER }, 1) } }
            capped.listed = { PIE, FEAST, BROTH, STOCK, GRAND }
            capped.Open()
            Equal(Uses(ROOT), "none counts", "a cap to raise: a recipe gray from less than a step above the cap says nothing")
            capped.recipes[GRAND].trivial = 300
            capped.Open()
            Equal(All(), "truffle use, root use, herb none counts, bone use",
                "a cap to raise: what would give skill once it is raised counts, learned or not")
            Equal(capped.Info(ROOT).recipes[1].state, "skill", "a cap to raise: a recipe that is not gray is read as giving skill")
            Equal(capped.Info(ROOT).recipes[1].reading, "not learned, would give skill until rank 260 once the cap of 225 is raised",
                "a cap to raise: which the reading says")
            Equal(capped.Info(HERB).recipes[1].state, "gray", "a cap to raise: a gray recipe is gray")
            Equal(capped.Status(ROOT), "", "a cap to raise: what a recipe still to learn takes is kept")
            Check(Has(capped.Section(ROOT), ", at a cap of 225 that can still be raised (a recipe is gray from 300 or above)"),
                "a cap to raise: the export says so (" .. tostring(capped.Section(ROOT)) .. ")")
            capped.recipes[GRAND] = nil
            capped.listed = { PIE, FEAST, BROTH, STOCK }
            capped.Open()
            Equal(Uses(ROOT), "none counts", "a cap to raise: a list without such a recipe is at its last cap again")
            -- The other modes.
            local before = capped.reasons.toons or 0
            toons:SetProfessionMode(own, "Cooking", "known")
            Equal(capped.reasons.toons, before + 1, "modes: a choice judges the icons again once")
            Equal(All(), "truffle use, root none counts, herb use, bone use", "known: every recipe it knows, gray or not")
            toons:SetProfessionMode(own, "Cooking", "all")
            Equal(All(), "truffle use, root use, herb use, bone use", "all: every recipe of the list, known or not")
            toons:SetProfessionMode(own, "Cooking", "autoFavorites")
            Equal(All(), "truffle none counts, root none counts, herb none counts, bone none counts",
                "leveling, then its favorites, at the cap: nothing while it has no favorite")
            capped.cap = 300
            capped.env.CaerdonWardrobe:RefreshItems("test")
            Equal(All(), "truffle use, root use, herb none counts, bone use",
                "leveling, then its favorites, below the cap: what would give skill, learned or not")
            capped.cap = 225
            capped.env.CaerdonWardrobe:RefreshItems("test")
            -- A mode there was once (the recipes it knows that are not gray), still saved: it
            -- is the first mode, which is what it was at the cap.
            local ownRecord = capped.env.CaerdonToonData[capped.env.CaerdonAPI:GetRealmKey()][own]
            ownRecord.keeps.Cooking = "best"
            capped.env.CaerdonWardrobe:RefreshItems("test")
            Equal(toons:GetOwnProfessionMode("Cooking"), "auto", "a mode there was once: read as leveling, then its best")
            Equal(All(), "truffle use, root none counts, herb none counts, bone use", "a mode there was once: and judged so")
            -- Nothing chosen: the player's default says it, and a change of it judges anew.
            toons:SetProfessionMode(own, "Cooking", nil)
            Equal(toons:GetProfessionChoice(own, "Cooking"), nil, "default: a choice taken back is none")
            Equal(All(), "truffle use, root none counts, herb none counts, bone use", "default: the first mode until the player changes it")
            before = capped.reasons.toons or 0
            capped.env.CaerdonWardrobeConfig.Toons.DefaultMode = "known"
            toons:OnDefaultModeChanged()
            Equal(capped.reasons.toons, before + 1, "default: a change of it judges the icons again once")
            Equal(All(), "truffle use, root none counts, herb use, bone use", "default: a profession nothing was chosen for goes by it")
            Check(Has(capped.Section(ROOT), "  Recipes That Count (Toons page): Cooking: known (the default)"),
                "default: the export says the mode is the default's (" .. tostring(capped.Section(ROOT)) .. ")")
            capped.env.CaerdonWardrobeConfig.Toons.DefaultMode = "auto"
            toons:OnDefaultModeChanged()
            toons:SetProfessionMode(own, "Cooking", "favorites")
            Equal(All(), "truffle none counts, root none counts, herb none counts, bone none counts", "favorites: none yet, so nothing")
            -- A favorite, marked in the recipe list: the client says so with the recipe.
            before = capped.reasons["recipes recorded"] or 0
            capped.recipes[BROTH].favorite = true
            capped.client:Fire("TRADE_SKILL_FAVORITES_CHANGED", true, BROTH)
            Equal(capped.Saved().Cooking.recipes[BROTH].favorite, true, "favorites: a recipe marked in the list is saved as one")
            Equal(capped.reasons["recipes recorded"], before + 1, "favorites: and the icons are judged again")
            Equal(All(), "truffle none counts, root none counts, herb use, bone none counts", "favorites: only what a favorite takes")
            Equal(capped.Info(HERB).recipes[1].reading, "known, gray from rank 90; a favorite", "favorites: the reading says so")
            toons:SetProfessionMode(own, "Cooking", "autoFavorites")
            Equal(All(), "truffle none counts, root none counts, herb use, bone none counts",
                "leveling, then its favorites, at the cap: only what a favorite takes")
            toons:SetProfessionMode(own, "Cooking", "auto")
            Equal(All(), "truffle use, root none counts, herb use, bone use", "favorites: a favorite counts with the other modes too")
            capped.recipes[FEAST].favorite = true
            capped.client:Fire("TRADE_SKILL_FAVORITES_CHANGED", true, FEAST)
            Equal(Uses(ROOT), "use", "favorites: one it has not learned as well")
            toons:SetProfessionMode(own, "Cooking", "none")
            Equal(All(), "truffle no recipe, root no recipe, herb no recipe, bone no recipe", "none: not even a favorite")
            Equal(#capped.Info(HERB).setAside, 1, "none: its recipes are named as ones that count for nothing")
            toons:SetProfessionMode(own, "Cooking", "auto")
            capped.client:Fire("TRADE_SKILL_FAVORITES_CHANGED", false, BROTH)
            Equal(capped.Saved().Cooking.recipes[BROTH].favorite, nil, "favorites: one no longer marked is none")
            Equal(Uses(HERB), "none counts", "favorites: and counts no more")
            -- The window opened again reads the favorites with the list, and no schematic twice.
            local asked = capped.schematicsAsked
            capped.Open()
            Equal(capped.schematicsAsked, asked, "modes: a recording of this version and build keeps what its recipes take and make")
            Equal(capped.Saved().Cooking.recipes[FEAST].favorite, true, "favorites: the list says which they are when it is read")
            -- The tooltip's row for a kept ingredient: a recipe that counts only for what it
            -- makes is named with the recipe it is for.
            capped.recipes[FEAST].favorite = nil
            capped.client:Fire("TRADE_SKILL_FAVORITES_CHANGED", false, FEAST)
            Equal(capped.KeptRow(TRUFFLE), "(profession 134400) Kept for Truffle Pie => (nothing)",
                "kept for, at the cap: a recipe it knows that is not gray is named")
            Equal(capped.KeptRow(BONE), "(profession 134400) Kept for Pot of Stock => for Truffle Pie",
                "kept for: a recipe that makes an ingredient is named with the recipe that takes what it makes")
            Equal(capped.KeptRow(ROOT), "", "kept for, at the cap: an ingredient to sell has no row")
            capped.Errors("modes")
        end

        -- The tooltip's row that names the recipe an ingredient is kept for
        -- (features/Tooltip.lua, AddIngredientKeptFor): on a copy that has no icon because a
        -- recipe of the toon's that counts takes it.
        for _, flavor in ipairs({ "forever", "retail" }) do
            local function Label(text) return "kept for, " .. flavor .. ": " .. text end
            local STEW = 9006
            local kept = Start({ flavor = flavor, label = "kept for, " .. flavor, tooltip = true })
            -- A recipe that takes what is no material to the client.
            kept.recipes[STEW] = { name = "Arrow Stew", learned = true, difficulty = GREEN, canSkillUp = true, skillUps = 1,
                trivial = 200, slots = { Slot({ ARROW }, 1) } }
            kept.listed = { STEAK, ROAST, CAKE, RIBS, MYSTERY, STEW }
            Equal(kept.KeptRow(WOLF), "", Label("nothing before a recording"))
            kept.Open()
            local config = kept.env.CaerdonWardrobeConfig
            local function Refresh()
                kept.env.CaerdonWardrobe:RefreshItems("test")
            end

            Equal(kept.KeptRow(WOLF), "(profession 134400) Kept for Wolf Steak => (nothing)",
                Label("the recipe that takes it, behind its profession's icon"))
            Check(kept.rowWhite == true, Label("in white"))
            Equal(kept.env.CaerdonIngredients:GetProfessionIcon("Cooking"), 134400, Label("the icon is the client's for the profession"))
            Equal(kept.env.CaerdonIngredients:GetProfessionIcon("Smelting"), nil, Label("and none for what is no profession of the toon's"))
            Equal(kept.KeptRow(SPICE), "(profession 134400) Kept for Wolf Steak and 1 more => (nothing)",
                Label("of two that count the one it knows is named, and how many more"))
            Equal(kept.KeptRow(SPIDER), "(profession 134400) Kept for Spider Cake => not learned",
                Label("a recipe still to learn is named as one"))
            Check(kept.rowRightGray == true, Label("with that in gray"))
            Equal(kept.KeptRow(BOAR), "", Label("an outgrown ingredient, which has the sell icon, has no row"))
            Equal(kept.KeptRow(CLAM), "", Label("nor one nothing says counts"))
            Equal(kept.KeptRow(ORE), "", Label("nor one no recorded recipe takes"))
            Equal(kept.Info(ARROW) ~= nil and kept.Info(ARROW).hasUse, true, Label("what is no material has a recipe that counts"))
            Equal(kept.KeptRow(ARROW), "", Label("and no row: the rule keeps only materials"))
            Equal(kept.KeptRow(WOLF, true), "", Label("a tooltip of a link has no row"))

            local section = kept.Section(SPICE)
            Check(Has(section, "  Kept For: Cooking: Wolf Steak (recipe 9001), and 1 more that count; the profession's icon 134400"),
                Label("the export names the recipe and the icon (" .. tostring(section) .. ")"))
            Check(Has(section, "  Kept For: Tooltip Rows: switched on"), Label("and that the rows are on"))
            Check(Has(section, "  Kept For: Mark On The Item: switched off"), Label("and that the mark on the item is not"))
            Check(Has(kept.Section(SPIDER), "  Kept For: Cooking: Spider Cake (recipe 9003), not learned, and 0 more that count"),
                Label("and of a recipe still to learn that it is one"))
            Check(Has(kept.Section(BOAR), "  Kept For: nothing the tooltip would name"), Label("and where there is none"))

            -- A favorite before the rest: with every known recipe counting, two take the meat.
            kept.env.CaerdonToons:SetProfessionMode(kept.env.UnitName("player"), "Cooking", "known")
            Equal(kept.KeptRow(BOAR), "(profession 134400) Kept for Boar Ribs and 1 more => (nothing)",
                Label("of two alike the first by name"))
            kept.recipes[ROAST].favorite = true
            kept.client:Fire("TRADE_SKILL_FAVORITES_CHANGED", true, ROAST)
            Equal(kept.KeptRow(BOAR), "(profession 134400) Kept for Roasted Boar and 1 more => (nothing)",
                Label("a favorite is named before another it knows"))
            Check(Has(kept.Section(BOAR), "  Kept For: Cooking: Roasted Boar (recipe 9002), a favorite, and 1 more that count"),
                Label("which the export says"))
            kept.recipes[ROAST].favorite = nil
            kept.client:Fire("TRADE_SKILL_FAVORITES_CHANGED", false, ROAST)
            kept.env.CaerdonToons:SetProfessionMode(kept.env.UnitName("player"), "Cooking", nil)

            -- The mark on the item (Icon.ShowKeptIngredients): the status "ingredient" on a
            -- material a recipe that counts takes, with the profession's icon beside the
            -- verdict for the drawing. Off as the addon comes.
            local function Verdict(itemID)
                local item = kept.Item(itemID)
                local ready, status, result
                kept.client:TickUntil(function()
                    ready, status, _, result = item:GetCaerdonStatus()
                    return ready
                end, 10)
                return tostring(status) .. " / " .. tostring(result and result.keptIcon), result and result.keptLine
            end
            local plainWolf, plainBoar, plainClam, plainOre, plainArrow =
                Verdict(WOLF), Verdict(BOAR), Verdict(CLAM), Verdict(ORE), Verdict(ARROW)
            Check(not plainWolf:find("ingredient", 1, true) and plainWolf:find(" / nil", 1, true) ~= nil,
                Label("the mark is off as the addon comes: a kept ingredient has no status for it (" .. plainWolf .. ")"))
            config.Icon.ShowKeptIngredients = true
            Refresh()
            Equal(Verdict(WOLF), "ingredient / 134400", Label("the mark: a kept ingredient has it, with its profession's icon"))
            Equal(select(2, Verdict(WOLF)), COOKING, Label("the mark: and with the profession's skill line, for a theme's picture of it"))
            Equal(kept.env.CaerdonIngredients:GetProfessionSkillLine("Cooking"), COOKING, Label("the skill line is the client's for the profession"))
            Equal(kept.env.CaerdonIngredients:GetProfessionSkillLine("Smelting"), nil, Label("and none for what is no profession of the toon's"))
            -- With an icon theme the row's icon is the theme's small picture of the profession.
            config.Icon.Theme = "ink"
            Equal(kept.KeptRow(WOLF), "|TInterface\\AddOns\\CaerdonWardrobe\\art\\ink\\profCooking-s.tga:12:12:0:0:32:32:0:32:0:32|t Kept for Wolf Steak => (nothing)",
                Label("a theme: the row has the theme's picture of the profession"))
            config.Icon.Theme = "classic"
            Equal(kept.KeptRow(WOLF), "(profession 134400) Kept for Wolf Steak => (nothing)", Label("Classic again: the game's"))
            Equal(Verdict(SPIDER), "ingredient / 134400", Label("the mark: so has one kept for a recipe still to learn"))
            Equal(Verdict(BOAR), plainBoar, Label("the mark: an outgrown ingredient is one to sell as before"))
            Equal(Verdict(CLAM), plainClam, Label("the mark: one nothing says counts is as before"))
            Equal(Verdict(ORE), plainOre, Label("the mark: one no recorded recipe takes is as before"))
            Equal(Verdict(ARROW), plainArrow, Label("the mark: what is no material is as before"))
            Equal(kept.KeptRow(WOLF), "(profession 134400) Kept for Wolf Steak => (nothing)",
                Label("the mark: the row is under an item that has it"))
            Check(Has(kept.Section(WOLF), "  Kept For: Mark On The Item: switched on: the icon of Cooking"),
                Label("the mark: the export says whose icon it is"))
            Check(Has(kept.Section(BOAR), "  Kept For: Mark On The Item: switched on"), Label("the mark: and that it is on where there is none"))
            -- The mark alone keeps the row: with the sell, the mail and the auction icon's
            -- rules off, the mark is still what says the item is kept.
            config.Icon.ShowIngredientsForOtherToons, config.Icon.ShowOutgrownIngredients = false, false
            config.Icon.AuctionTradeGoods = "all"
            Refresh()
            Equal(Verdict(WOLF), "ingredient / 134400", Label("the mark: with every other rule off as well"))
            Equal(kept.KeptRow(WOLF), "(profession 134400) Kept for Wolf Steak => (nothing)", Label("the mark: and its row"))
            Equal(Verdict(BOAR), plainClam, Label("the mark: an outgrown ingredient has no icon with the sell icon's rule off"))
            -- The auction icon on every trade good that pays, kept ones too, is the player's
            -- word for those: it comes before the mark, as it came before no icon.
            local mixin = kept.env.CaerdonItemMixin
            local getAuctionValueInfo = mixin.GetAuctionValueInfo
            mixin.GetAuctionValueInfo = function() return { shouldAuction = true } end
            config.Icon.ShowAuctionValue = true
            Refresh()
            Equal(Verdict(WOLF):match("^%S+"), "auctionGoods", Label("the mark: the auction icon on every trade good comes first"))
            config.Icon.AuctionTradeGoods = "skill"
            Refresh()
            Equal(Verdict(WOLF), "ingredient / 134400", Label("the mark: and not where kept trade goods have no auction icon"))
            config.Icon.AuctionTradeGoods = "none"
            Refresh()
            Equal(Verdict(WOLF), "ingredient / 134400", Label("the mark: nor where no trade good has one"))
            mixin.GetAuctionValueInfo = getAuctionValueInfo
            config.Icon.ShowAuctionValue = kept.namespace:GetDefaultConfig().Icon.ShowAuctionValue
            config.Icon.ShowIngredientsForOtherToons, config.Icon.ShowOutgrownIngredients = true, true
            config.Icon.AuctionTradeGoods = "skill"
            Refresh()

            -- More than one profession: a row for each, the one with the most recipes that
            -- count first, and the mark is that one's icon. A second profession recorded as
            -- the first was, with recipes of its own.
            local BANDAGE_ICON = 135966
            local function Wrap(name, reagents, learned)
                local recipe = H.DeepCopy(kept.Saved().Cooking.recipes[STEAK])
                recipe.name, recipe.reagents, recipe.learned = name, reagents, learned ~= false
                return recipe
            end
            local firstAid = H.DeepCopy(kept.Saved().Cooking)
            firstAid.skillLine, firstAid.line = FIRST_AID, "First Aid"
            firstAid.recipes = {
                [9101] = Wrap("Wolf Wrap", { [WOLF] = 1 }),
                [9102] = Wrap("Heavy Wolf Wrap", { [WOLF] = 2 }),
                [9103] = Wrap("Spiced Wrap", { [SPICE] = 1 }),
                [9104] = Wrap("Spider Wrap", { [SPIDER] = 1 }),
            }
            kept.Saved()["First Aid"] = firstAid
            kept.professions = { { "Cooking", COOKING }, { "First Aid", FIRST_AID, BANDAGE_ICON } }
            -- As the recorder says it: the list of what the recipes take is made again.
            local function Recorded()
                kept.env.CaerdonIngredients:OnRecipesRecorded()
                Refresh()
            end
            Recorded()
            Equal(kept.KeptRow(WOLF),
                "(profession 135966) Kept for Heavy Wolf Wrap and 1 more => (nothing) | (profession 134400) Kept for Wolf Steak => (nothing)",
                Label("two professions: a row for each, the one with more recipes first"))
            Equal(Verdict(WOLF), "ingredient / 135966", Label("two professions: the mark is the icon of the one with more"))
            Equal(kept.KeptRow(SPICE),
                "(profession 134400) Kept for Wolf Steak and 1 more => (nothing) | (profession 135966) Kept for Spiced Wrap => (nothing)",
                Label("two professions: each counts its own recipes"))
            Equal(Verdict(SPICE), "ingredient / 134400", Label("two professions: and the mark follows"))
            Equal(kept.KeptRow(SPIDER),
                "(profession 135966) Kept for Spider Wrap => (nothing) | (profession 134400) Kept for Spider Cake => not learned",
                Label("two professions with as many: the one with a recipe it knows first"))
            Equal(Verdict(SPIDER), "ingredient / 135966", Label("two professions with as many: and the mark is its icon"))
            firstAid.recipes[9104] = Wrap("Spider Wrap", { [SPIDER] = 1 }, false)
            Recorded()
            Equal(kept.KeptRow(SPIDER),
                "(profession 134400) Kept for Spider Cake => not learned | (profession 135966) Kept for Spider Wrap => not learned",
                Label("two professions alike: by name"))
            local both = kept.Section(WOLF)
            Check(Has(both, "  Kept For: First Aid: Heavy Wolf Wrap (recipe 9102), and 1 more that count; the profession's icon 135966") and
                Has(both, "  Kept For: Cooking: Wolf Steak (recipe 9001), and 0 more that count; the profession's icon 134400"),
                Label("two professions: the export has a line for each (" .. tostring(both) .. ")"))
            Check(Has(both, "  Kept For: Mark On The Item: switched on: the icon of First Aid"),
                Label("two professions: and says whose icon the mark is"))
            -- A profession the player chose nothing for counts for nothing here too.
            kept.env.CaerdonToons:SetProfessionMode(kept.env.UnitName("player"), "First Aid", "none")
            Equal(kept.KeptRow(WOLF), "(profession 134400) Kept for Wolf Steak => (nothing)",
                Label("two professions, one set to nothing: the other's row alone"))
            Equal(Verdict(WOLF), "ingredient / 134400", Label("two professions, one set to nothing: and the other's icon"))
            kept.env.CaerdonToons:SetProfessionMode(kept.env.UnitName("player"), "First Aid", nil)
            kept.Saved()["First Aid"] = nil
            kept.professions = { { "Cooking", COOKING }, { "First Aid", FIRST_AID } }
            Recorded()
            Equal(Verdict(WOLF), "ingredient / 134400", Label("one profession again: its icon"))

            -- A copy with an icon of its own has that icon's rows: a quest takes it, and the
            -- quest's icon comes before the mark of a kept ingredient.
            local getItemQuestInfo = kept.env.CaerdonQuestItems.GetItemQuestInfo
            kept.env.CaerdonQuestItems.GetItemQuestInfo = function(_, itemID)
                return itemID == WOLF and { hasQuestValue = true, isActive = true, isUpcoming = false, quests = {} } or nil
            end
            Refresh()
            Equal(kept.Status(WOLF), "quest", Label("the mark: an ingredient a quest takes has the quest's icon"))
            kept.env.CaerdonQuestItems.GetItemQuestInfo = getItemQuestInfo
            config.Icon.ShowKeptIngredients = false
            Refresh()
            Equal(Verdict(WOLF), plainWolf, Label("the mark switched off: as before"))

            local getItemQuestInfo = kept.env.CaerdonQuestItems.GetItemQuestInfo
            kept.env.CaerdonQuestItems.GetItemQuestInfo = function(_, itemID)
                return itemID == WOLF and { hasQuestValue = true, isActive = true, isUpcoming = false, quests = {} } or nil
            end
            Refresh()
            Equal(kept.Status(WOLF), "quest", Label("an ingredient a quest takes has the quest's icon"))
            Equal(kept.KeptRow(WOLF), "", Label("and no row"))
            kept.env.CaerdonQuestItems.GetItemQuestInfo = getItemQuestInfo
            Refresh()

            -- The switch.
            config.Tooltip.ShowIngredientKeptFor = false
            Equal(kept.KeptRow(WOLF), "", Label("switched off: no row"))
            Check(Has(kept.Section(WOLF), "  Kept For: Tooltip Rows: switched off"), Label("switched off: which the export says"))
            config.Tooltip.ShowIngredientKeptFor = true

            -- Nothing is kept from anything with the three icons' rules off.
            config.Icon.ShowIngredientsForOtherToons, config.Icon.ShowOutgrownIngredients = false, false
            Refresh()
            Equal(kept.KeptRow(WOLF), "(profession 134400) Kept for Wolf Steak => (nothing)",
                Label("with the auction icon alone leaving kept trade goods out, the row is there"))
            config.Icon.AuctionTradeGoods = "all"
            Refresh()
            Equal(kept.KeptRow(WOLF), "", Label("with no rule that keeps an ingredient, no row"))
            config.Icon.ShowOutgrownIngredients = true
            Refresh()
            Equal(kept.KeptRow(WOLF), "(profession 134400) Kept for Wolf Steak => (nothing)",
                Label("with the sell icon's rule on again, the row is back"))
            kept.Errors("kept for, " .. flavor)
        end

        -- The same for another toon: what is sent to it follows its mode, its cap and its
        -- favorites, from its saved data alone.
        do
            local realm = "Farrealm"
            local function Other(mode, rank, cap, recordedRank, farGrayFrom)
                local saved = { globalRecipeNameToID = {}, [realm] = { Dorn = { knownRecipes = {}, scannedProfessions = {}, tools = {},
                    recipes = { Cooking = { skillLine = COOKING, rank = recordedRank or rank, maxRank = cap, line = "Cooking",
                        complete = true, build = "70938", version = 2, recipes = {
                            [STEAK] = { name = "Wolf Steak", learned = true, difficulty = GREEN, canSkillUp = true,
                                maxTrivialLevel = 240, reagents = { [WOLF] = 1 } },
                            [CAKE] = { name = "Spider Cake", learned = false, difficulty = ORANGE, canSkillUp = true,
                                maxTrivialLevel = 260, reagents = { [SPIDER] = 2 } },
                            [ROAST] = { name = "Roasted Boar", learned = true, difficulty = GRAY, canSkillUp = true,
                                maxTrivialLevel = 90, favorite = mode == "favorite" or nil, reagents = { [BOAR] = 1 } },
                            -- A recipe for a rank far above, where the list is to have one.
                            [9499] = farGrayFrom and { name = "Far Dish", learned = false, difficulty = ORANGE, canSkillUp = false,
                                maxTrivialLevel = farGrayFrom, reagents = { [SPICE] = 1 } } or nil,
                        } } } } } }
                local professions = { [realm] = { Dorn = { Cooking = { childSkillLines = { Cooking = { skillLevel = rank } } } } } }
                local there = Start({ flavor = "forever", label = "other " .. mode, saved = saved, professions = professions })
                if mode ~= "auto" and mode ~= "favorite" then
                    there.env.CaerdonToons:SetProfessionMode("Dorn", "Cooking", mode)
                end
                local function Wanted(itemID)
                    local info = there.Info(itemID)
                    local who = info and info.wantedBy[1]
                    return who and (who.givesSkill and "skill" or "no skill") or "-"
                end
                local result = string.format("wolf %s, spider %s, boar %s", Wanted(WOLF), Wanted(SPIDER), Wanted(BOAR))
                there.Errors("other " .. mode)
                return result, there
            end
            Equal(Other("auto", 200, 300), "wolf skill, spider skill, boar -", "other toon, leveling: what would give it skill, learned or not")
            local atCap, there = Other("auto", 225, 225)
            Equal(atCap, "wolf no skill, spider -, boar -", "other toon, at its cap: what it knows that is not gray")
            Equal(there.Status(WOLF), "send", "other toon, at its cap: which is one to send")
            Equal(there.Status(SPIDER), "", "other toon, at its cap: what only a recipe it has not learned takes is not")
            Equal(Other("auto", 226, 225, 225), "wolf skill, spider skill, boar -",
                "other toon: a cap older than its rank is not its cap (it trained the next and was not recorded since)")
            Equal(Other("auto", 225, 225, nil, 300), "wolf skill, spider skill, boar -",
                "other toon, at a cap it can still have raised (its list has a recipe gray from a step above): read as leveling")
            Equal(Other("auto", 225, 225, nil, 299), "wolf no skill, spider -, boar -",
                "other toon: a recipe gray from less than a step above its cap leaves the cap its last")
            Equal(Other("favorite", 225, 225), "wolf no skill, spider -, boar no skill", "other toon: its favorite counts with what its mode keeps")
            Equal(Other("favorites", 225, 225), "wolf -, spider -, boar -", "other toon, favorites alone: nothing while it has none")
            Equal(Other("known", 200, 300), "wolf skill, spider -, boar no skill", "other toon, every recipe it knows")
            Equal(Other("autoFavorites", 200, 300), "wolf skill, spider skill, boar -",
                "other toon, leveling, then its favorites: what would give it skill while it is leveling")
            Equal(Other("autoFavorites", 225, 225), "wolf -, spider -, boar -", "other toon, leveling, then its favorites: nothing at its cap without one")
            Equal(Other("all", 225, 225), "wolf no skill, spider no skill, boar no skill", "other toon, every recipe")
            Equal(Other("none", 200, 300), "wolf -, spider -, boar -", "other toon, nothing")
        end

        -- AllTheThings' word on what vendors everywhere sell: its list. Alone, as on retail
        -- and for a WoW Forever player without QuestieDB.
        for _, flavor in ipairs({ "forever", "retail" }) do
            local label = "list, " .. flavor
            local alone = Start({ flavor = flavor, label = label, saved = saved, professions = professions, tooltip = true,
                allTheThings = true })
            Equal(alone.Status(SPICE), "send", label .. ": an ingredient AllTheThings does not list is one to send")
            local vendorInfo = alone.Item(SPICE):GetVendorInfo()
            Check(vendorInfo ~= nil and vendorInfo.isCommon == false and vendorInfo.source == "AllTheThings" and
                vendorInfo.listed == false and vendorInfo.vendorCount == nil,
                label .. ": which the item reads as not common, by AllTheThings, with no count")
            local section = alone.Section(SPICE)
            Check(Has(section, "  Under AllTheThings' Common Vendor Items: false"), label .. ": the export has its word (" ..
                tostring(section) .. ")")
            Check(Has(section, "  Vendors That Sell It: not known (QuestieDB is not loaded)"), label .. ": and that nothing counts the vendors")
            Check(Has(section, "  Common Vendor Good: false (not in AllTheThings' list, and nothing counts its vendors)"),
                label .. ": and what that comes to")

            alone.common[SPICE] = true
            alone.env.CaerdonWardrobe:RefreshItems("test")
            Equal(alone.Status(SPICE), "", label .. ": one under its Common Vendor Items is not one to send")
            Equal(alone.TooltipLines(SPICE), "", label .. ": and its tooltip names nobody")
            Equal(alone.Status(BOAR), "send", label .. ": the other ingredient of the same recipe still is")
            vendorInfo = alone.Item(SPICE):GetVendorInfo()
            Check(vendorInfo ~= nil and vendorInfo.isCommon == true and vendorInfo.source == "AllTheThings" and vendorInfo.listed == true,
                label .. ": the item reads it as common, by AllTheThings")
            section = alone.Section(SPICE)
            Check(Has(section, "  Under AllTheThings' Common Vendor Items: true"), label .. ": the export says it is listed")
            Check(Has(section, "  Common Vendor Good: true (by AllTheThings' list; never one to send)"),
                label .. ": and whose word makes it common (" .. tostring(section) .. ")")
            Check(Has(section, "  Status From This Rule: none"), label .. ": and that the rule gave nothing")

            -- Listed elsewhere in its data as well: the list still has it.
            alone.elsewhere[SPICE] = true
            alone.env.CaerdonWardrobe:RefreshItems("test")
            Equal(alone.Status(SPICE), "", label .. ": an item it also has elsewhere is common all the same")
            -- Elsewhere alone: no word.
            alone.common[SPICE] = nil
            alone.env.CaerdonWardrobe:RefreshItems("test")
            Equal(alone.Status(SPICE), "send", label .. ": one it has elsewhere and not under that header is one to send")
            alone.elsewhere[SPICE] = nil

            -- Under a holiday's header of that number (Holiday Spices, which Winter Veil's
            -- vendors sell while it lasts): not the world's list, so no word.
            alone.holiday[SPICE] = true
            alone.env.CaerdonWardrobe:RefreshItems("test")
            Equal(alone.Status(SPICE), "send", label .. ": what a holiday's vendors have in common is still one to send")
            vendorInfo = alone.Item(SPICE):GetVendorInfo()
            Check(vendorInfo ~= nil and vendorInfo.isCommon == false and vendorInfo.listed == false,
                label .. ": the item reads it as not listed")
            Check(Has(alone.Section(SPICE), "  Under AllTheThings' Common Vendor Items: false"), label .. ": and the export says so")
            -- Under both, the holiday's group asked first: the world's list has it.
            alone.common[SPICE] = true
            alone.env.CaerdonWardrobe:RefreshItems("test")
            Equal(alone.Status(SPICE), "", label .. ": one the world's list has too is common")
            alone.common[SPICE], alone.holiday[SPICE] = nil, nil

            -- Its data comes after the first question: nothing is known, then the icons are
            -- drawn again by its ready call.
            alone.common[SPICE] = true
            alone.listReady = false
            alone.env.CaerdonWardrobe:RefreshItems("test")
            Equal(alone.Item(SPICE):GetVendorInfo(), nil, label .. ": while AllTheThings has no data nothing is known")
            Equal(alone.Status(SPICE), "send", label .. ": and the ingredient is one to send")
            Check(Has(alone.Section(SPICE), "  Under AllTheThings' Common Vendor Items: not known (AllTheThings has no data yet)"),
                label .. ": the export says why")
            alone.listReady = true
            Check(#alone.listHandlers > 0, label .. ": its ready call is listened for")
            for _, entry in ipairs(alone.listHandlers) do
                if entry.name == "OnReady" then
                    entry.handler()
                end
            end
            alone.client:Tick(60)
            Equal(alone.Status(SPICE), "", label .. ": its ready call brings the answer, with no other refresh")

            -- An AllTheThings with no such header: nothing is known of it, and nothing fails.
            alone.constants.COMMON_VENDOR_ITEMS = nil
            alone.env.CaerdonWardrobe:RefreshItems("test")
            Equal(alone.Item(SPICE):GetVendorInfo(), nil, label .. ": an AllTheThings without the header says nothing")
            Check(Has(alone.Section(SPICE), "  Under AllTheThings' Common Vendor Items: not known (this AllTheThings is not one the addon can read)"),
                label .. ": and the export says so")
            Equal(alone.Status(SPICE), "send", label .. ": the ingredient is one to send then")
            alone.constants.COMMON_VENDOR_ITEMS = -22
            -- Nor does one that does not name Outdoor Zones, which says which header is the
            -- world's.
            alone.constants.OUTDOOR_ZONES = nil
            alone.env.CaerdonWardrobe:RefreshItems("test")
            Equal(alone.Item(SPICE):GetVendorInfo(), nil, label .. ": an AllTheThings that does not name Outdoor Zones says nothing")
            Equal(alone.Status(SPICE), "send", label .. ": and the ingredient is one to send")
            alone.constants.OUTDOOR_ZONES = -732

            -- Outgrown here, once this toon's own recipes are recorded, and common: sold, not
            -- sent.
            alone.Open()
            Equal(alone.Status(BOAR), "send", label .. ": an outgrown ingredient another toon uses is one to send")
            alone.common[BOAR] = true
            alone.env.CaerdonWardrobe:RefreshItems("test")
            Equal(alone.Status(BOAR), "sellable", label .. ": and one to sell where AllTheThings lists it as common")
            alone.Errors(label)
        end

        -- Beside QuestieDB: AllTheThings' list first, QuestieDB's count for an item the list
        -- does not have.
        do
            local label = "list and count"
            local both = Start({ flavor = "forever", label = label, saved = saved, professions = professions, tooltip = true,
                vendors = true, allTheThings = true })
            -- Listed, and few vendors by QuestieDB: the list's word stands, and the count is
            -- not asked for it.
            both.common[SPICE], both.vendors[SPICE] = true, 3
            both.env.CaerdonWardrobe:RefreshItems("test")
            Equal(both.Status(SPICE), "", label .. ": an item AllTheThings lists is common, whatever the count")
            both.vendorAsks = 0
            local vendorInfo = both.Item(SPICE):GetVendorInfo()
            Check(vendorInfo ~= nil and vendorInfo.source == "AllTheThings" and vendorInfo.isCommon == true and vendorInfo.vendorCount == nil,
                label .. ": by AllTheThings' word")
            Equal(both.vendorAsks, 0, label .. ": and QuestieDB is not asked")
            local section = both.Section(SPICE)
            Check(Has(section, "  Under AllTheThings' Common Vendor Items: true") and Has(section, "  Vendors That Sell It: 3 (QuestieDB)") and
                Has(section, "  Common Vendor Good: true (by AllTheThings' list; never one to send)"),
                label .. ": the export has both words and whose it was (" .. tostring(section) .. ")")

            -- Not listed, in its data elsewhere, and many vendors by QuestieDB (Flint and
            -- Tinder in WoW Forever's data): the count is asked, and makes it common.
            both.common[SPICE], both.elsewhere[SPICE], both.vendors[SPICE] = nil, true, 88
            both.env.CaerdonWardrobe:RefreshItems("test")
            Equal(both.Status(SPICE), "", label .. ": an item the list does not have is common by QuestieDB's count")
            vendorInfo = both.Item(SPICE):GetVendorInfo()
            Check(vendorInfo ~= nil and vendorInfo.source == "QuestieDB" and vendorInfo.vendorCount == 88 and vendorInfo.listed == false,
                label .. ": by QuestieDB's word, with AllTheThings' beside it")
            section = both.Section(SPICE)
            Check(Has(section, "  Under AllTheThings' Common Vendor Items: false") and Has(section, "  Vendors That Sell It: 88 (QuestieDB)") and
                Has(section, "  Common Vendor Good: true (from 20 vendors on; never one to send)"),
                label .. ": and the export says so (" .. tostring(section) .. ")")
            -- Not listed and few vendors: one to send.
            both.vendors[SPICE] = 5
            both.env.CaerdonWardrobe:RefreshItems("test")
            Equal(both.Status(SPICE), "send", label .. ": an item neither calls common is one to send")
            -- Under a holiday's header and few vendors (Holiday Spices: 5 by QuestieDB): the
            -- count is asked and answers.
            both.elsewhere[SPICE], both.holiday[SPICE] = nil, true
            both.env.CaerdonWardrobe:RefreshItems("test")
            Equal(both.Status(SPICE), "send", label .. ": what a holiday's vendors sell is one to send by the count")
            vendorInfo = both.Item(SPICE):GetVendorInfo()
            Check(vendorInfo ~= nil and vendorInfo.source == "QuestieDB" and vendorInfo.vendorCount == 5 and vendorInfo.listed == false,
                label .. ": by QuestieDB's word, the holiday's header being none")
            both.holiday[SPICE] = nil
            -- An AllTheThings that cannot be read leaves the count to answer.
            both.constants.COMMON_VENDOR_ITEMS = nil
            both.vendors[SPICE] = 40
            both.env.CaerdonWardrobe:RefreshItems("test")
            Equal(both.Status(SPICE), "", label .. ": without AllTheThings' header the count answers alone")
            both.Errors(label)
        end
    end

    ------------------------------------------------------------------------------------
    -- A profession with a skill line per expansion: the recorded colour decides
    ------------------------------------------------------------------------------------
    do
        local world = Start({ flavor = "retail", label = "lines", line = "Outland Cooking" })
        world.Open()
        Equal(world.Saved().Cooking.line, "Outland Cooking", "lines: the open line is recorded by its name")
        local info = world.Info(WOLF)
        Equal(info and info.recipes[1].reading, "known, gives skill (green)", "lines: a recipe is read by its recorded colour")
        Equal(info and info.recipes[1].rankNow, nil, "lines: and no rank is held against it")
        info = world.Info(BOAR)
        Check(info ~= nil and info.hasUse == false and info.recipes[1].reading == "known, gray", "lines: gray is no use")
        info = world.Info(SPIDER)
        Equal(info and info.recipes[1].reading, "not learned, would give skill (orange)", "lines: a recipe not learned likewise")
        -- The profession's rank is not the rank of the recipe's line, so it changes nothing.
        world.rank = 300
        world.env.CaerdonWardrobe:RefreshItems("test")
        Check(world.Info(WOLF).hasUse == true, "lines: the profession's rank is not held against a recipe's gray rank")
        Check(Has(world.Section(WOLF), "said at rank 150; read by the recorded colour"), "lines: and the export says how it was read")
        world.Errors("lines")
    end
    ------------------------------------------------------------------------------------
    -- A trade good no toon has a use for: sold where the player asked for that, and only
    -- once every profession of every toon is read
    ------------------------------------------------------------------------------------
    do
        -- A material as a WoW Forever client has it (Raptor Hide 4461, a recorded fixture):
        -- class Trade Goods, a crafting reagent to the client, a vendor price, no use.
        local function Material(name)
            return { name = name, quality = 1, level = 30, minLevel = 0, type = "Trade Goods", subType = "Leather",
                stack = 10, equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = 208, classID = 7, subClassID = 6,
                craftingReagent = true }
        end
        local RAPTOR, BOMB, PELT, FREE, SALT, LARD, TALLOW, FAT = 970021, 970022, 970023, 970024, 970025, 970026, 970027, 970028
        ITEMS[RAPTOR], ITEMS[SALT], ITEMS[LARD] = Material("Raptor Hide"), Material("Coarse Salt"), Material("Lard")
        ITEMS[TALLOW], ITEMS[FAT] = Material("Tallow"), Material("Bear Fat")
        -- A trade good with a use of its own, one the client does not call a crafting
        -- reagent, and one no vendor pays for.
        ITEMS[BOMB] = Material("Rough Bomb")
        ITEMS[BOMB].spell = { name = "Rough Bomb", id = 4064 }
        ITEMS[PELT] = Material("Odd Pelt")
        ITEMS[PELT].craftingReagent = nil
        ITEMS[FREE] = Material("Worthless Scale")
        ITEMS[FREE].price = 0
        -- A crafting reagent to the client that is of another class: a gem to socket.
        local GEM = 970029
        ITEMS[GEM] = Material("Plain Gem")
        ITEMS[GEM].type, ITEMS[GEM].subType, ITEMS[GEM].classID, ITEMS[GEM].subClassID = "Gem", "Red", 3, 0

        local saved = {
            globalRecipeNameToID = {},
            Farrealm = {
                -- Another toon's whole list, from before optional slots were written down:
                -- a recipe gray to it, and one that still gives it skill.
                Dorn = { knownRecipes = {}, scannedProfessions = {}, tools = {}, recipes = {
                    Cooking = { skillLine = COOKING, rank = 100, maxRank = 225, line = "Cooking", complete = true,
                        build = "70938", version = 2, recipes = {
                            [9501] = { name = "Tallow Candle", learned = true, difficulty = GRAY, maxTrivialLevel = 60,
                                reagents = { [TALLOW] = 1 } },
                            [9502] = { name = "Bear Stew", learned = true, difficulty = GREEN, maxTrivialLevel = 160,
                                reagents = { [FAT] = 1 } },
                        } },
                } },
            },
        }
        -- And a profession it has that was never opened.
        -- Archaeology has no recipe list to record: never waited for, on this toon or another.
        local professions = { Farrealm = { Dorn = { Cooking = { skillLevel = 100 }, Leatherworking = { skillLevel = 50 },
            Archaeology = { skillLevel = 75, skillLineID = 794 } } } }
        local world = Start({ flavor = "forever", label = "unused", saved = saved, professions = professions })
        world.professions[#world.professions + 1] = { "Archaeology", 794 }
        local env = world.env
        local iconConfig = env.CaerdonWardrobeConfig.Icon
        local ingredients, toons = env.CaerdonIngredients, env.CaerdonToons
        local player = env.CaerdonAPI:GetToonKey()
        -- An optional slot that takes a material, and a gray recipe of the toon's own.
        world.recipes[RIBS].slots[2] = Slot({ SALT }, 1, MODIFYING, false)
        world.recipes[ROAST].slots[2] = Slot({ LARD }, 1)

        local function Judged(itemID)
            local item = world.Item(itemID)
            local ready, status, result
            world.client:TickUntil(function()
                ready, status, _, result = item:GetCaerdonStatus()
                return ready
            end, 10)
            return status, result or {}
        end
        local function Refresh()
            env.CaerdonWardrobe:RefreshItems("test")
        end
        -- What is still to read, as "toon: profession (why)" in its order.
        local function Unread()
            local parts = {}
            for _, entry in ipairs(ingredients:GetUnreadProfessions()) do
                parts[#parts + 1] = string.format("%s: %s (%s)", entry.isPlayer and "player" or entry.toon, entry.professionName, entry.why)
            end
            return table.concat(parts, "; ")
        end

        Equal(iconConfig.ShowUnusedTradeGoods, false, "unused: off by default")
        Equal(Judged(RAPTOR), "", "unused: off, a material no recipe takes has no status")
        Equal(world.Info(RAPTOR), nil, "unused: no recorded recipe takes it")

        iconConfig.ShowUnusedTradeGoods = true
        Refresh()
        Equal(Unread(), "player: Cooking (never); player: First Aid (never); Dorn: Cooking (old); Dorn: Leatherworking (never)",
            "unused: every profession of every toon that is not read whole is named, the played toon's first")
        Equal(ingredients:GetUnusedFacts(RAPTOR).heldBack, 4, "unused: and a verdict gets their number")
        Equal(Judged(RAPTOR), "", "unused: nothing is said while a profession is still to read")

        -- The two ways out for a profession: the player says it counts for nothing, or its
        -- window is opened. Dorn's Leatherworking and this toon's First Aid go the first way.
        Equal(toons:SetProfessionMode("Dorn", "Leatherworking", "none"), true, "unused: a profession is set aside")
        Equal(toons:SetProfessionMode(player, "First Aid", "none"), true, "unused: and one of the played toon's")
        Equal(Unread(), "player: Cooking (never); Dorn: Cooking (old)", "unused: a profession that counts for nothing is not waited for")
        -- Dorn's list as its next session with the window open leaves it.
        env.CaerdonRecipeData.Farrealm.Dorn.recipes.Cooking.version = 3
        ingredients:OnToonsChanged()
        Refresh()
        Equal(Unread(), "player: Cooking (never)", "unused: a recording with its optional slots is read")
        Equal(Judged(RAPTOR), "", "unused: still nothing with one profession left")

        -- The window opens on the last one: the items are judged again for that.
        local before = world.reasons["recipes recorded"] or 0
        world.Open()
        Equal(world.Saved().Cooking.version, 4, "unused: a recording says it has the optional slots")
        Equal(world.Saved().Cooking.recipes[RIBS].optional and world.Saved().Cooking.recipes[RIBS].optional[SALT], true,
            "unused: an optional slot's item is written down with its recipe")
        Equal(world.Saved().Cooking.recipes[RIBS].reagents[SALT], nil, "unused: and is not what the recipe takes")
        Equal(world.Saved().Cooking.recipes[STEAK].optional, nil, "unused: a recipe with no optional slot has none")
        Equal(Unread(), "", "unused: nothing is left to read")
        Equal((world.reasons["recipes recorded"] or 0) - before, 1, "unused: the recording that leaves nothing to read asks again")
        Equal(world.details["recipes recorded"], "professions still to read: 1 -> 0", "unused: and says why")

        local status, result = Judged(RAPTOR)
        Equal(status, "sellable", "unused: a material no toon has a use for is one to sell")
        Equal(result.spareRule, "ingredientUnused", "unused: by its own rule")
        Equal((env.CaerdonItem:GetSpareRuleText(result.spareRule)), "No toon has a use for it", "unused: which has its words")
        -- Another toon's recipe takes it and is gray to it: no toon has a use for it.
        status, result = Judged(TALLOW)
        Equal(status, "sellable", "unused: one only a recipe that does not count takes")
        Equal(result.spareRule, "ingredientUnused", "unused: by the same rule")
        -- One that still counts for another toon is that toon's.
        Equal(Judged(FAT), "send", "unused: one another toon has a use for is one to send")
        iconConfig.ShowIngredientsForOtherToons = false
        Refresh()
        Equal(Judged(FAT), "", "unused: and not one to sell with the mail icon off")
        iconConfig.ShowIngredientsForOtherToons = true
        -- A recipe of the toon's own takes it and is gray: the other option's to say.
        status, result = Judged(LARD)
        Equal(status, "sellable", "unused: one the toon's own recipes have outgrown is one to sell")
        Equal(result.spareRule, "ingredientOutgrown", "unused: by the rule for those")
        iconConfig.ShowOutgrownIngredients = false
        Refresh()
        Equal(Judged(LARD), "", "unused: and has no status with that option off")
        iconConfig.ShowOutgrownIngredients = true
        -- What the rule leaves alone.
        Equal(ingredients:GetUnusedFacts(SALT).optional, true, "unused: an optional slot of a recipe takes it")
        Equal(Judged(SALT), "", "unused: which is a place for it")
        Equal(Judged(BOMB), "", "unused: a trade good with a use of its own")
        Equal(Judged(PELT), "", "unused: one the client does not call a crafting reagent")
        Equal(Judged(FREE), "", "unused: one no vendor pays for")
        Equal(Judged(GEM), "", "unused: a crafting reagent that is no trade good")
        Equal(Judged(WOLF), "", "unused: one a recipe of the toon's counts for")

        local section = world.Section(RAPTOR)
        Check(Has(section, "  Show Unused Trade Goods: true") and Has(section, "  Status From This Rule: sellable (unused)") and
            Has(section, "  In An Optional Slot Of A Recorded Recipe: false") and
            Has(section, "  Professions Still To Read (any toon): none"), "unused: the export says all of it (" .. tostring(section) .. ")")

        -- A profession learned since: waited for again, and the items are as before.
        world.professions[#world.professions + 1] = { "Alchemy", 171 }
        Refresh()
        Equal(Unread(), "player: Alchemy (never)", "unused: a profession the toon learned is still to read")
        Equal(Judged(RAPTOR), "", "unused: and nothing is said again")
        section = world.Section(RAPTOR)
        Check(Has(section, "  Professions Still To Read (any toon): 1") and Has(section, "    - this toon: Alchemy (no recording)"),
            "unused: the export names it (" .. tostring(section) .. ")")
        world.Errors("unused")
    end

    ------------------------------------------------------------------------------------
    -- A junk item a recorded recipe takes: a material, where it has no use and goes in
    -- no slot
    ------------------------------------------------------------------------------------
    do
        -- As a WoW Forever client has Coarse Gorilla Hair 4096 (an export): Miscellaneous /
        -- Junk, no slot, a vendor price, not a crafting reagent to the client. One
        -- Leatherworking recipe takes it.
        local function Junk(name)
            return { name = name, quality = 1, level = 1, minLevel = 0, type = "Miscellaneous", subType = "Junk",
                stack = 10, equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = 608, classID = 15, subClassID = 0 }
        end
        local HAIR, MANE, TUFT, STONE, FISH, LOOSE = 970041, 970042, 970043, 970044, 970045, 970046
        ITEMS[HAIR], ITEMS[MANE], ITEMS[TUFT] = Junk("Coarse Hair"), Junk("Shaggy Mane"), Junk("Matted Tuft")
        ITEMS[LOOSE] = Junk("Loose Fur")
        -- What the class holds beside materials: one with a use, one that goes in a slot.
        ITEMS[STONE] = Junk("Odd Stone")
        ITEMS[STONE].spell = { name = "Odd Stone", id = 4065 }
        ITEMS[FISH] = Junk("Trophy Fish")
        ITEMS[FISH].equipLoc = "INVTYPE_HOLDABLE"
        local STEW = 9601

        local saved = {
            globalRecipeNameToID = {},
            Farrealm = {
                -- Another toon's whole Leatherworking: a recipe that gives it skill, one gray to it.
                Dorn = { knownRecipes = {}, scannedProfessions = {}, tools = {}, recipes = {
                    Leatherworking = { skillLine = 165, rank = 50, maxRank = 75, line = "Leatherworking", complete = true,
                        build = "70938", version = 3, recipes = {
                            [9611] = { name = "Hairy Belt", learned = true, difficulty = GREEN, maxTrivialLevel = 90,
                                reagents = { [HAIR] = 2 } },
                            [9612] = { name = "Tufted Boots", learned = true, difficulty = GRAY, maxTrivialLevel = 30,
                                reagents = { [TUFT] = 1 } },
                        } },
                } },
            },
        }
        local professions = { Farrealm = { Dorn = { Leatherworking = { skillLevel = 50 } } } }
        local world = Start({ flavor = "forever", label = "junk", saved = saved, professions = professions, tooltip = true })
        local env = world.env
        local iconConfig = env.CaerdonWardrobeConfig.Icon
        local player = env.CaerdonAPI:GetToonKey()
        -- A recipe of the toon's own that gives it skill takes three of them.
        world.recipes[STEW] = { name = "Mane Stew", learned = true, difficulty = GREEN, canSkillUp = true, skillUps = 1,
            trivial = 200, slots = { Slot({ MANE }, 1), Slot({ STONE }, 1), Slot({ FISH }, 1) } }
        world.listed[#world.listed + 1] = STEW
        env.CaerdonToons:SetProfessionMode(player, "First Aid", "none")
        world.Open()

        local function Judged(itemID)
            local item = world.Item(itemID)
            local ready, status, result
            world.client:TickUntil(function()
                ready, status, _, result = item:GetCaerdonStatus()
                return ready
            end, 10)
            return status, result or {}
        end
        local function Refresh()
            env.CaerdonWardrobe:RefreshItems("test")
        end

        Equal(env.CaerdonIngredients:GetUnreadProfessions()[1], nil, "junk: every profession is read")
        Equal(world.Item(HAIR):IsJunkMaterial(), true, "junk: one a recipe takes is a material")
        Equal(world.Item(LOOSE):IsJunkMaterial(), false, "junk: one no recipe takes is not")
        Equal(world.Item(STONE):IsJunkMaterial(), false, "junk: nor one with a use")
        Equal(world.Item(FISH):IsJunkMaterial(), false, "junk: nor one that goes in a slot")
        Equal(Judged(HAIR), "send", "junk: one another toon's recipe counts for is one to send")
        Equal(Judged(LOOSE), "", "junk: one no recipe takes has no status")
        Check(Has(world.Section(HAIR), "  A Material To The Rules: yes: junk with no use and no slot that a recorded recipe takes"),
            "junk: the export says why it is a material (" .. tostring(world.Section(HAIR)) .. ")")
        Check(Has(world.Section(LOOSE), "  A Material To The Rules: no (class 15, subclass 0)"),
            "junk: and why one is not (" .. tostring(world.Section(LOOSE)) .. ")")

        -- The mark of a kept ingredient, and its row.
        local plainStone, plainFish = Judged(STONE), Judged(FISH)
        iconConfig.ShowKeptIngredients = true
        Refresh()
        Equal(Judged(MANE), "ingredient", "junk: one the toon's own recipe counts for has the mark")
        Equal(world.KeptRow(MANE), "(profession 134400) Kept for Mane Stew => (nothing)", "junk: and the row that says why")
        Equal(Judged(STONE), plainStone, "junk: one with a use is as before")
        Equal(world.KeptRow(STONE), "", "junk: and has no row")
        Equal(Judged(FISH), plainFish, "junk: one that goes in a slot is as before")
        Equal(world.KeptRow(FISH), "", "junk: and has no row")
        iconConfig.ShowKeptIngredients = false

        -- No toon has a use for it: the opt-in rule, on what the recordings say.
        Equal(Judged(TUFT), "", "junk: one only a recipe that does not count takes has no status with the option off")
        iconConfig.ShowUnusedTradeGoods = true
        Refresh()
        local status, result = Judged(TUFT)
        Equal(status, "sellable", "junk: and is one to sell with it on")
        Equal(result.spareRule, "ingredientUnused", "junk: by the rule for unused goods")
        Equal(Judged(LOOSE), "", "junk: one no recipe takes is still nothing: nothing says it is a material")
        iconConfig.ShowUnusedTradeGoods = false

        -- The auction icon on goods that pay.
        local mixin = env.CaerdonItemMixin
        local getAuctionValueInfo = mixin.GetAuctionValueInfo
        mixin.GetAuctionValueInfo = function() return { shouldAuction = true } end
        iconConfig.ShowAuctionValue = true
        Refresh()
        Equal(Judged(TUFT), "auctionGoods", "junk: a material that pays has the auction icon")
        Equal(Judged(LOOSE), "", "junk: one no recipe takes has none")
        mixin.GetAuctionValueInfo = getAuctionValueInfo
        world.Errors("junk")
    end

    ------------------------------------------------------------------------------------
    -- A filtered list over a recording from before the optional slots: still an old one
    ------------------------------------------------------------------------------------
    do
        local saved = {
            globalRecipeNameToID = {},
            Farrealm = {
                Zzyxa = { knownRecipes = {}, scannedProfessions = {}, tools = {}, recipes = {
                    Cooking = { skillLine = COOKING, rank = 150, maxRank = 225, line = "Cooking", complete = true,
                        build = "70938", version = 2, recipes = {
                            [ROAST] = { name = "Roasted Boar", learned = true, difficulty = GRAY, maxTrivialLevel = 90,
                                reagents = { [BOAR] = 1 } },
                        } },
                } },
            },
        }
        local world = Start({ flavor = "forever", label = "old recording", fullList = false, saved = saved })
        world.professions = { { "Cooking", COOKING } }
        world.filtered = true
        world.listed = { STEAK }
        world.Open()
        local cooking = world.Saved().Cooking
        Equal(cooking.complete, true, "old recording: a filtered list leaves it the whole one")
        Equal(cooking.version, 2, "old recording: and of the version it was, the hidden recipes being as they were")
        Check(cooking.recipes[ROAST] ~= nil and cooking.recipes[STEAK] ~= nil, "old recording: with the shown recipe read")
        local unread = world.env.CaerdonIngredients:GetUnreadProfessions()
        Check(#unread == 1 and unread[1].professionName == "Cooking" and unread[1].why == "old",
            "old recording: so its profession is still to read")
        world.filtered = false
        world.listed = { STEAK, ROAST, CAKE, RIBS, MYSTERY }
        world.Open()
        Equal(world.Saved().Cooking.version, 4, "old recording: the whole list makes it a new one")
        Equal(#world.env.CaerdonIngredients:GetUnreadProfessions(), 0, "old recording: and nothing is left to read")
        world.Errors("old recording")
    end
end
