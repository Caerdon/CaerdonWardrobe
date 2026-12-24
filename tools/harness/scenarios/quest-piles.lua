-- Of the piles of an item the toon holds, only those that make up what its quests take keep
-- the quest icon (CaerdonQuestPiles.lua; the quest info's needed in CaerdonQuestItems.lua).
--
-- A Forever client showed the case: Elixir of Minor Defense 5997 in the bank as a stack of
-- twenty and a stack of three, both with the quest icon for "Elixirs for the Bladeleafs" 1581,
-- which takes two. QuestieDB names the elixir as the quest's objective with no count;
-- AllTheThings has it as the quest's cost with one ({ "i", 5997, 2 }); and the client itself
-- has the quest's objectives while the quest is not in the log ("0/6 Elixir of Minor
-- Strength", "0/2 Elixir of Minor Defense", by the test addon's quest probe), which is asked
-- first.
--
-- The game, the quest database and AllTheThings are hand-made. What is a Forever client's
-- (build 1.60.1.71309, one export): the elixir's quality, level, class, stack size, price,
-- bind type and its use line with its spell; the quest's ID and levels; the cost as
-- AllTheThings 5.5.1 has it in its data file; the two objectives of the quest with their
-- texts and counts. Not the client's: every other item and quest,
-- and what a pile left over is drawn as there. The stand-in for AllTheThings is the one of
-- quest-source-att.lua, cut down to what is read here.
--
-- Real code: the addon's item side and features/DebugFrame.lua, Blizzard's base files from
-- the mirror.

return function(H, S)
    local Check, Equal = S.Check, S.Equal

    local TOON = { name = "Zzyxa", realm = "Farrealm", class = "Hunter", classFile = "HUNTER", race = "Dwarf",
        faction = "Alliance", level = 8 }

    local ON_USE = 44
    local ELIXIR, PLAIN, CLOTH, CHARM, TOKEN, FANG, RELIC = 5997, 996001, 996002, 996003, 996004, 996005, 996006
    local SILK = 996007
    local HIDE, NOTE, BEAD = 996008, 996009, 996010
    -- Soil that one quest takes five of and that another quest's grain is made of, two a try:
    -- the grain comes out of a casing, the casing out of a pouch that costs two soil.
    local SOIL, GRAIN, POUCH, CASING, SEEDS = 996011, 996012, 996013, 996014, 996015
    local function Elixir(name)
        return { name = name, quality = 1, level = 5, minLevel = 1, type = "Consumable", subType = "Elixirs",
            stack = 20, equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = 5, classID = 0, subClassID = 2, bindType = 0,
            spell = { name = name, id = 673, friendly = true },
            tooltip = { { text = "Use: Increases armor by 50 for 1 hour.", type = ON_USE, r = 0, g = 1, b = 0,
                spellID = 673 } } }
    end
    local function Goods(name)
        return { name = name, quality = 1, level = 10, minLevel = 0, type = "Miscellaneous", subType = "Other",
            stack = 20, equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = 10, classID = 15, subClassID = 4, bindType = 0,
            tooltip = {} }
    end
    local ITEMS = {
        -- The elixir of the export, and the same thing no quest takes.
        [ELIXIR] = Elixir("Elixir of Minor Defense"),
        [PLAIN] = Elixir("Elixir of No Quest"),
        -- Taken by a quest in the log, whose objective says how many.
        [CLOTH] = Goods("Bolt of Cloth"),
        -- Taken by two quests still to come: one no source has a count for, one that takes one.
        [CHARM] = Goods("Fur Charm"),
        -- Taken by a quest in the log that can be done again.
        [TOKEN] = Goods("Camp Token"),
        -- Four of it are taken, and no single pile holds four.
        [FANG] = Goods("Wolf Fang"),
        -- A quest's item by its class, of which one is taken.
        [RELIC] = { name = "Old Relic", quality = 1, level = 1, minLevel = 0, type = "Quest", subType = "Quest",
            stack = 1, equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = 0, classID = 12, subClassID = 0, bindType = 4,
            tooltip = { { text = "Quest Item", type = 20, bonding = 0 } } },
    }

    ITEMS[SOIL] = Goods("Marsh Soil")
    ITEMS[GRAIN] = Goods("Marsh Grain")

    -- A trade good a quest takes two of and another toon's recipe takes (the mock values of
    -- scenarios/ingredients.lua).
    ITEMS[SILK] = { name = "Camp Silk", quality = 1, level = 20, minLevel = 0, type = "Tradeskill", subType = "Cloth",
        stack = 20, equipLoc = "INVTYPE_NON_EQUIP_IGNORE", price = 10, classID = 7, subClassID = 5, bindType = 0,
        tooltip = {} }

    -- For the tooltip's quest lines: taken by a quest that asks for a level the toon has not,
    -- started by nothing but the item itself, and taken by five quests.
    ITEMS[HIDE] = Goods("Thick Hide")
    ITEMS[NOTE] = Goods("Torn Note")
    ITEMS[BEAD] = Goods("Glass Bead")

    local BANK = 6

    -- QuestieDB's quests: an item objective has no count ({ item, text, icon }).
    local QUESTIE = {
        [1581] = { name = "Elixirs for the Bladeleafs", requiredLevel = 4, questLevel = 8, startedBy = { { 2083 } },
            objectives = { [3] = { { ELIXIR } } } },
        [8101] = { name = "Cloth for the Camp", requiredLevel = 4, questLevel = 8, startedBy = { { 11 } },
            objectives = { [3] = { { CLOTH } } } },
        [8102] = { name = "A Charm of Fur", requiredLevel = 4, questLevel = 8, startedBy = { { 12 } },
            objectives = { [3] = { { CHARM } } } },
        [8103] = { name = "Tokens Again", requiredLevel = 4, questLevel = 8, startedBy = { { 13 } }, specialFlags = 1,
            objectives = { [3] = { { TOKEN } } } },
        [8106] = { name = "One More Charm", requiredLevel = 4, questLevel = 8, startedBy = { { 16 } },
            objectives = { [3] = { { CHARM } } } },
        [8104] = { name = "Four Fangs", requiredLevel = 4, questLevel = 8, startedBy = { { 14 } },
            objectives = { [3] = { { FANG } } } },
        [8105] = { name = "The Relic", requiredLevel = 4, questLevel = 8, startedBy = { { 15 } },
            objectives = { [3] = { { RELIC } } } },
        [8107] = { name = "Silk for the Camp", requiredLevel = 4, questLevel = 8, startedBy = { { 17 } },
            objectives = { [3] = { { SILK } } } },
        [8108] = { name = "Hides for Later", requiredLevel = 12, questLevel = 14, startedBy = { { 18 } },
            objectives = { [3] = { { HIDE } } } },
        [8109] = { name = "A Torn Note", requiredLevel = 4, questLevel = 8, startedBy = { [3] = { NOTE } } },
        -- The grain is the objective; the soil is only needed along the way.
        [8116] = { name = "Grain Research", requiredLevel = 4, questLevel = 8, startedBy = { { 26 } },
            objectives = { [3] = { { GRAIN } } }, requiredSourceItems = { SOIL } },
        [8117] = { name = "Soil Samples", requiredLevel = 4, questLevel = 8, startedBy = { { 27 } },
            objectives = { [3] = { { SOIL } } } },
    }
    for index = 1, 5 do
        QUESTIE[8110 + index] = { name = "Beads " .. index, requiredLevel = 4, questLevel = 8, startedBy = { { 20 + index } },
            objectives = { [3] = { { BEAD } } } }
    end
    -- AllTheThings' quests: what is handed in is the quest's cost, with a count.
    local function Quest(questID, fields)
        fields.questID = questID
        fields.key = "questID"
        return fields
    end
    local ATT = {
        [1581] = Quest(1581, { cost = { { "i", ELIXIR, 2 }, { "i", 2454, 6 } }, lvl = 4 }),
        [8101] = Quest(8101, { cost = { { "i", CLOTH, 99 } }, lvl = 4 }),
        [8103] = Quest(8103, { cost = { { "i", TOKEN, 5 } }, lvl = 4, isDaily = 1 }),
        [8104] = Quest(8104, { cost = { { "i", FANG, 4 } }, lvl = 4 }),
        [8105] = Quest(8105, { cost = { { "i", RELIC, 1 } }, lvl = 4 }),
        [8106] = Quest(8106, { cost = { { "i", CHARM, 1 } }, lvl = 4 }),
        [8107] = Quest(8107, { cost = { { "i", SILK, 2 } }, lvl = 4 }),
        [8108] = Quest(8108, { cost = { { "i", HIDE, 3 } }, lvl = 12 }),
        [8116] = Quest(8116, { cost = { { "i", GRAIN, 10 } }, lvl = 4 }),
        [8117] = Quest(8117, { cost = { { "i", SOIL, 5 } }, lvl = 4 }),
    }
    for index = 1, 5 do
        ATT[8110 + index] = Quest(8110 + index, { cost = { { "i", BEAD, 1 } }, lvl = 4 })
    end

    -- The client's objectives for quest 1581, as a Forever client gave them.
    local BLADELEAF_OBJECTIVES = {
        { type = "item", text = "0/6 Elixir of Minor Strength", numRequired = 6, numFulfilled = 0, finished = false },
        { type = "item", text = "0/2 Elixir of Minor Defense", numRequired = 2, numFulfilled = 0, finished = false },
    }

    -- slots: [bag] = { { id, count }, ... }, changed by the test as it goes.
    -- questie: with QuestieDB beside AllTheThings (WoW Forever), or AllTheThings alone (retail).
    -- options: saved, professions (another toon's recorded recipes and ranks, with the
    -- tooltip feature loaded), change (the settings), noATT (AllTheThings is not installed), objectives (the
    -- client's objectives for quests that are not in the log; without them it names none),
    -- lacks ([quest] = "answers", "refuses" or "silent": the client does not hold the quest's
    -- data and is asked for it; silent, it never answers), levels ([quest] = the level the client says it has; 8 without).
    local function World(flavor, questie, slots, options)
        options = options or {}
        local change = options.change
        local world = { slots = slots, onQuest = { [8101] = true, [8103] = true }, completed = {},
            lacking = {}, requested = {} }
        for questID in pairs(options.lacks or {}) do
            world.lacking[questID] = true
        end
        local log = {
            { questID = 8101, objectives = { { type = "item", text = "Bolt of Cloth: 3/10", numRequired = 10,
                numFulfilled = 3 } } },
            { questID = 8103, objectives = { { type = "item", text = "Camp Token: 0/5", numRequired = 5,
                numFulfilled = 0 } } },
        }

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
        -- Where the copy of a GUID lies, as the one above names it.
        game:Set("C_Item.GetItemLocation", function(guid)
            local bag, slot = tostring(guid):match("^Item%-1%-0%-0000(%d)00(%d+)$")
            if bag and Pile(tonumber(bag), tonumber(slot)) then
                return world.client.env.ItemLocation:CreateFromBagAndSlot(tonumber(bag), tonumber(slot))
            end
        end)
        -- The toon's own professions, where a case has them: { { name, skill line, rank, cap } }.
        if options.ownProfessions then
            game:Set("GetProfessions", function()
                local indexes = {}
                for index in ipairs(options.ownProfessions) do
                    indexes[index] = index
                end
                return unpack(indexes)
            end)
            game:Set("GetProfessionInfo", function(index)
                local profession = options.ownProfessions[index]
                if profession then
                    return profession[1], 134400, profession[3], profession[4], 0, 0, profession[2]
                end
            end)
        end
        -- features/Tooltip.lua registers with it as it loads.
        game:Set("TooltipDataProcessor.AddTooltipPostCall", function() end)
        game:Set("TooltipDataProcessor.AddTooltipPreCall", function() end)
        game:Set("TooltipDataProcessor.AddLinePreCall", function() end)
        game:Set("TooltipUtil.GetDisplayedItem", function(tooltip)
            if tooltip.shownID then
                return ITEMS[tooltip.shownID].name, game.Link(tooltip.shownID)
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
        game:Set("C_Spell.GetSpellDescription", function() return "Increases armor by 50 for 1 hour." end)
        game:Set("C_Bank.FetchPurchasedBankTabIDs", function(bankType) return bankType == 0 and { BANK } or {} end)

        -- AllTheThings, as its caches hold the quests.
        local caches = { questID = {}, itemIDAsCost = {}, qItemID = {} }
        for questID, quest in pairs(ATT) do
            caches.questID[questID] = { quest }
            for _, entry in pairs(quest.cost or {}) do
                caches.itemIDAsCost[entry[2]] = caches.itemIDAsCost[entry[2]] or {}
                table.insert(caches.itemIDAsCost[entry[2]], quest)
            end
        end
        -- The grain as AllTheThings lists it: inside a casing, inside a pouch with a cost.
        local pouch = { itemID = POUCH, key = "itemID", cost = { { "i", SEEDS, 1 }, { "i", SOIL, 2 } } }
        local casing = { itemID = CASING, key = "itemID", parent = pouch }
        caches.itemID = { [GRAIN] = { { itemID = GRAIN, key = "itemID", parent = casing } } }
        local app = {}
        function app.GetRawField(field, id) return caches[field] and caches[field][id] or nil end
        function app.GetRawFieldContainer(field) return caches[field] end
        function app.GetRelativeValue(group, field)
            while type(group) == "table" do
                local value = rawget(group, field)
                if value ~= nil then
                    return value
                end
                group = rawget(group, "parent")
            end
        end
        function app.AddEventHandler() end
        if not options.noATT then
            game:Set("AllTheThings", app)
        end

        if questie then
            local ids = {}
            for questID in pairs(QUESTIE) do
                ids[#ids + 1] = questID
            end
            table.sort(ids)
            game:Set("LibQuestieDB.RequireContract", function() return true end)
            game:Set("LibQuestieDB.Quest.GetAllIds", function() return ids end)
            game:Set("LibQuestieDB.Quest.Get", function(questID, field) return QUESTIE[questID] and QUESTIE[questID][field] end)
            game:Set("LibQuestieDB.Enum", { classKeys = { HUNTER = 4 }, raceMaskById = { [3] = 4 } })
        end
        game:Set("C_QuestLog.IsOnQuest", function(questID) return world.onQuest[questID] == true end)
        game:Set("C_QuestLog.IsQuestFlaggedCompleted", function(questID) return world.completed[questID] == true end)
        -- The client's title for a quest is the quest's name: the one QuestieDB has for it
        -- where that is in this world, as in the game.
        game:Set("C_QuestLog.GetTitleForQuestID", function(questID)
            return questie and QUESTIE[questID] and QUESTIE[questID].name or ("Quest " .. tostring(questID))
        end)
        game:Set("C_QuestLog.IsQuestTrivial", function() return false end)
        game:Set("C_QuestLog.GetQuestDifficultyLevel", function(questID)
            return options.levels and options.levels[questID] or 8
        end)
        -- The colour the client gives a quest of a level: here one that names the level.
        game:Set("GetQuestDifficultyColor", function(level) return { r = level / 100, g = 0.5, b = 0.5 } end)
        game:Set("HaveQuestData", function(questID) return not world.lacking[questID] end)
        game:Set("C_QuestLog.RequestLoadQuestByID", function(questID)
            world.requested[questID] = (world.requested[questID] or 0) + 1
            local how = options.lacks and options.lacks[questID]
            if how == "silent" then
                return
            end
            world.client.env.C_Timer.After(0.3, function()
                if how == "answers" then
                    world.lacking[questID] = nil
                end
                world.client:Fire("QUEST_DATA_LOAD_RESULT", questID, how == "answers")
            end)
        end)
        game:Set("C_QuestLog.GetNumQuestLogEntries", function() return #log end)
        game:Set("C_QuestLog.GetInfo", function(index)
            local entry = log[index]
            return entry and world.onQuest[entry.questID] and { questID = entry.questID, isHeader = false } or nil
        end)
        game:Set("C_QuestLog.GetQuestObjectives", function(questID)
            for _, entry in ipairs(log) do
                if entry.questID == questID then
                    return entry.objectives
                end
            end
            return options.objectives and options.objectives[questID] or nil
        end)
        game:Set("C_QuestLog.IsWorldQuest", function() return false end)
        game:Set("QuestInfoFrame", {})
        game:Set("GetNumQuestRewards", function() return 0 end)
        game:Set("GetNumQuestChoices", function() return 0 end)
        game:Set("GetInstanceInfo", function() return "Elsewhere", "none" end)
        game:Set("C_AddOns.GetAddOnInfo", function(name) return name, name, "", true, nil, "INSECURE" end)
        game:Set("PLAYER_FACTION_GROUP", { [0] = "Horde", [1] = "Alliance" })

        local client = H.Client.New({ flavor = flavor, provider = game })
        game.client = client
        world.client = client
        H.LoadBlizzardBase(client)
        local namespace = H.LoadAddon(client, "CaerdonWardrobe", H.addonDir)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "config/Config.lua", namespace)
        local config = H.DeepCopy(namespace:GetDefaultConfig())
        if change then
            change(config)
        end
        rawset(client.env, "CaerdonWardrobeConfig", config)
        if options.saved then
            rawset(client.env, "CaerdonRecipeData", H.DeepCopy(options.saved))
            rawset(client.env, "CaerdonProfessionData", H.DeepCopy(options.professions))
        end
        client:Fire("ADDON_LOADED", "CaerdonWardrobe")
        client:Fire("VARIABLES_LOADED")
        client:Fire("PLAYER_LOGIN")
        client:Fire("PLAYER_ENTERING_WORLD", true, false)
        client:Fire("QUEST_LOG_UPDATE")
        client:Tick(40)
        client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "features/DebugFrame.lua", namespace)
        if options.saved then
            client:LoadAddonFile("CaerdonWardrobe", H.addonDir, "features/Tooltip.lua", namespace)
        end
        world.client, world.env = client, client.env
        -- The lines the addon adds when the client fills a tooltip with an item: of the copy
        -- in a slot (the tooltip's data names it by its GUID), or of the item's link.
        -- A row with two sides is "left => right". The quest rows' icons are written as
        -- (!) for the addon's quest icon, (?) for the client's mark of a quest in progress and
        -- ( ) for the blank as wide as one; the blank of one pixel on the right of a row with
        -- no count is (nothing). world.rows has the last tooltip's rows with their
        -- colours, world.iconSizes the sizes its icons were written with.
        local function Plain(line)
            local function Mark(mark)
                return function(height, width)
                    world.iconSizes[#world.iconSizes + 1] = height .. "x" .. width
                    return mark
                end
            end
            -- The quest icon is drawn from two pixels beyond each edge of its 32.
            line = tostring(line):gsub("|TInterface\\MINIMAP\\MapQuestHub_Icon32:(%d+):(%d+):0:0:32:32:%-2:34:%-2:34|t",
                Mark("(!)"))
            line = line:gsub("|TInterface\\GossipFrame\\ActiveQuestIcon:(%d+):(%d+)|t", Mark("(?)"))
            line = line:gsub("|TInterface\\Common\\spacer:1:1|t", "(nothing)")
            line = line:gsub("|TInterface\\Common\\spacer:(%d+):(%d+)|t", Mark("( )"))
            -- The rows that name toons have icons of their own.
            return H.PlainRowIcons(line)
        end
        function world.TooltipOf(itemID, bag, slot)
            local tooltip = { lines = {}, shownID = itemID }
            world.rows, world.iconSizes = {}, {}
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
        function world.QuestRows()
            return table.concat(namespace.Tooltip:GetQuestRowsReport(), "\n")
        end
        function world.TooltipsSeen()
            return table.concat(namespace.Tooltip:GetTooltipsSeenReport(), "\n")
        end
        -- The index is built after the first question, over the next frames. Asked about an
        -- item no quest takes, so that no quest is asked of the client before the test does.
        client.env.CaerdonQuestItems:GetItemQuestInfo(PLAIN, ITEMS[PLAIN].name)
        client:Tick(40)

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
            local item = Loaded(client.env.CaerdonItem:CreateFromBagAndSlot(bag, slot))
            return Judge(item), item
        end
        -- One question, with no waiting: whether the verdict is ready, and what it waits for.
        function world.Now(bag, slot)
            local item = Loaded(client.env.CaerdonItem:CreateFromBagAndSlot(bag, slot))
            local ready, _, waitsFor = item:GetCaerdonStatus()
            return ready, waitsFor
        end
        -- One question, with no waiting: whether the verdict is ready, and the status.
        function world.StatusNow(bag, slot)
            local item = Loaded(client.env.CaerdonItem:CreateFromBagAndSlot(bag, slot))
            local ready, status = item:GetCaerdonStatus()
            return ready, status
        end
        function world.Quest(bag, slot, questID)
            local info = select(2, world.At(bag, slot)):GetQuestItemInfo()
            for _, entry in ipairs(info and info.quests or {}) do
                if entry.questID == questID then
                    return entry, info
                end
            end
            return {}, info
        end
        function world.ByLink(id)
            return Judge(Loaded(client.env.CaerdonItem:CreateFromItemID(id)))
        end
        function world.OpenBank()
            world.bankOpen = true
            client:Fire("BANKFRAME_OPENED")
            client:Tick(5)
        end
        function world.CloseBank()
            world.bankOpen = false
            client:Fire("BANKFRAME_CLOSED")
            client:Tick(5)
        end
        function world.BagsChanged()
            client:Fire("BAG_UPDATE_DELAYED")
            client:Tick(5)
        end
        function world.PileRefreshes()
            return client.env.CaerdonQuestPiles:GetDebugState().refreshes
        end
        function world.Row(bag, slot, label)
            local feature = client.env.CaerdonWardrobe:GetFeature("DebugFrame")
            local payload = feature:BuildClipboardPayload(Loaded(client.env.CaerdonItem:CreateFromBagAndSlot(bag, slot)))
            for line in (payload .. "\n"):gmatch("(.-)\n") do
                if line:find(label, 1, true) then
                    return line
                end
            end
            return "<no line with " .. label .. ">"
        end
        function world.NoErrors(label)
            Equal(#client.errors, 0, label .. "no error reached the error handler")
            for _, message in ipairs(client.errors) do
                print("        error: " .. tostring(message))
            end
        end
        return world
    end

    for _, case in ipairs({ { "forever", true }, { "retail", false } }) do
        local flavor, questie = case[1], case[2]
        local label = flavor .. ", "

        ------------------------------------------------------------------------------------------
        -- The export's case: twenty and three in the bank, none carried, two taken.
        ------------------------------------------------------------------------------------------
        local world = World(flavor, questie, {
            [0] = { { PLAIN, 20 } },
            [BANK] = { { ELIXIR, 20 }, { ELIXIR, 3 } },
        })
        local At = world.At
        world.OpenBank()

        local plain = At(0, 1)
        Check(plain ~= "quest" and plain ~= "<not ready>", label .. "an elixir no quest takes has its own status (" .. plain .. ")")
        local info = select(2, At(BANK, 2)):GetQuestItemInfo()
        Check(info and info.hasQuestValue and info.isUpcoming, label .. "elixir: a quest still to come takes it")
        Equal(info and info.needed, 2, label .. "elixir: its quest takes two, by AllTheThings' cost")
        Equal(At(BANK, 2), "quest", label .. "elixir: the stack of three keeps the quest icon")
        Equal(At(BANK, 1), plain, label .. "elixir: the stack of twenty is what an elixir no quest takes is")
        Equal(world.ByLink(ELIXIR), "quest", label .. "elixir: a copy that lies in no slot is no pile and has the quest icon")
        local _, three = At(BANK, 2)
        local _, twenty = At(BANK, 1)
        Check(three:GetStatusCacheKey() ~= twenty:GetStatusCacheKey(), label .. "elixir: the two piles do not share a verdict")
        Equal(twenty:GetStatusCacheKey():sub(-2), "|p", label .. "elixir: the pile left over is marked in its key")
        -- Asked in the other order after a refresh: the first pile judged is the one left over.
        world.env.CaerdonWardrobe:RefreshItems()
        Equal(At(BANK, 1), plain, label .. "elixir: the stack of twenty, judged first after a refresh")
        Equal(At(BANK, 2), "quest", label .. "elixir: and the stack of three after it")

        -- The export.
        local row = world.Row(BANK, 1, "How Many Its Quests Take")
        Check(row:find(": 2 ", 1, true) ~= nil, label .. "export: how many its quests take (" .. row .. ")")
        row = world.Row(BANK, 1, "This Pile")
        Check(row:find("left over", 1, true) ~= nil, label .. "export: the stack of twenty is left over (" .. row .. ")")
        row = world.Row(BANK, 2, "This Pile")
        Check(row:find("make up", 1, true) ~= nil, label .. "export: the stack of three is not (" .. row .. ")")
        row = world.Row(BANK, 2, "- 1581")
        Check(row:find("takes 2 by AllTheThings", 1, true) ~= nil, label .. "export: the quest's line has the count (" .. row .. ")")

        -- An elixir drunk from the three: two are left, which still covers, and nothing is
        -- refreshed. Another: the one left does not cover, and the twenty is the quest's now.
        local before = world.PileRefreshes()
        world.slots[BANK][2][2] = 2
        world.BagsChanged()
        Equal(world.PileRefreshes(), before, label .. "change: a pile that still covers refreshes nothing")
        Equal(At(BANK, 2), "quest", label .. "change: the stack of two keeps the quest icon")
        world.slots[BANK][2][2] = 1
        world.BagsChanged()
        Equal(world.PileRefreshes(), before + 1, label .. "change: a choice that moved is one refresh")
        Equal(At(BANK, 1), "quest", label .. "change: the stack of twenty is the quest's now")
        Equal(At(BANK, 2), plain, label .. "change: and the one elixir is left over")

        -- What is carried comes first: one in the bags is the quest's, and the bank makes up
        -- the one that is missing with its smallest pile that covers it.
        world.slots[0][2] = { ELIXIR, 1 }
        world.slots[BANK][2][2] = 3
        world.BagsChanged()
        Equal(At(0, 2), "quest", label .. "carried: the one in the bags is the quest's")
        Equal(At(BANK, 2), "quest", label .. "carried: the bank's three make up the rest")
        Equal(At(BANK, 1), plain, label .. "carried: the bank's twenty are left over")
        -- The bags cover it alone: nothing in the bank is the quest's.
        world.slots[0][2][2] = 5
        world.BagsChanged()
        Equal(At(0, 2), "quest", label .. "carried: five in the bags cover it")
        Equal(At(BANK, 1), plain, label .. "carried: so the bank's twenty are left over")
        Equal(At(BANK, 2), plain, label .. "carried: and its three")

        -- The bank closed: its slots cannot be read, and what was chosen there stands. The
        -- bags' pile gone meanwhile; the bank's piles are chosen again when it is opened.
        world.CloseBank()
        before = world.PileRefreshes()
        world.slots[0][2] = nil
        world.BagsChanged()
        Equal(world.PileRefreshes(), before, label .. "closed: nothing in the bank is chosen again while it is closed")
        world.OpenBank()
        Equal(world.PileRefreshes(), before + 1, label .. "closed: opening it chooses again, and the choice moved")
        Equal(At(BANK, 2), "quest", label .. "closed: the bank's three are the quest's again")
        Equal(At(BANK, 1), plain, label .. "closed: its twenty left over")

        -- The quest done: no pile is a quest's.
        world.completed[1581] = true
        world.client:Fire("QUEST_TURNED_IN")
        world.client:Tick(60)
        Equal(At(BANK, 2), plain, label .. "done: the stack of three is no quest's")
        Equal(At(BANK, 1), plain, label .. "done: nor the stack of twenty")
        world.NoErrors(label .. "elixir: ")

        ------------------------------------------------------------------------------------------
        -- Other counts, in the bags.
        ------------------------------------------------------------------------------------------
        world = World(flavor, questie, {
            [0] = {
                -- A quest in the log takes ten, by its own objective (AllTheThings says 99).
                { CLOTH, 20 }, { CLOTH, 12 }, { CLOTH, 4 },
                -- Of its two quests one does not say how many.
                { CHARM, 5 }, { CHARM, 1 },
                -- A quest in the log that can be done again.
                { TOKEN, 9 }, { TOKEN, 5 },
                -- Four are taken and no pile has four.
                { FANG, 3 }, { FANG, 3 }, { FANG, 1 },
                -- A quest's item by its class.
                { RELIC, 1 }, { RELIC, 1 },
            },
        })
        At = world.At

        info = select(2, At(0, 1)):GetQuestItemInfo()
        Check(info and info.isActive, label .. "cloth: a quest in the log takes it")
        Equal(info and info.needed, 10, label .. "cloth: ten, by the log's objective and not by AllTheThings")
        Equal(world.Quest(0, 1, 8101).countSource, "the quest log", label .. "cloth: read with the log's names")
        Equal(At(0, 2), "quest", label .. "cloth: the smallest pile that covers ten keeps the quest icon")
        Check(At(0, 1) ~= "quest", label .. "cloth: the stack of twenty is left over")
        Check(At(0, 3) ~= "quest", label .. "cloth: the stack of four is left over")

        if questie then
            info = select(2, At(0, 4)):GetQuestItemInfo()
            Check(info and info.hasQuestValue and info.needed == nil,
                label .. "charm: two quests take it, and one of them does not say how many")
            Equal(At(0, 4), "quest", label .. "charm: every pile keeps the quest icon")
            Equal(At(0, 5), "quest", label .. "charm: the small one too")
        end

        info = select(2, At(0, 6)):GetQuestItemInfo()
        Check(info and info.isActive and info.needed == nil, label .. "token: a quest that can be done again has no number")
        Equal(At(0, 6), "quest", label .. "token: every pile keeps the quest icon")
        Equal(At(0, 7), "quest", label .. "token: the one that would cover too")

        info = select(2, At(0, 8)):GetQuestItemInfo()
        Equal(info and info.needed, 4, label .. "fang: four are taken")
        local kept = 0
        for slot = 8, 9 do
            if At(0, slot) == "quest" then
                kept = kept + 1
            end
        end
        Equal(kept, 1, label .. "fang: one of the two threes keeps the quest icon")
        Equal(At(0, 9), "quest", label .. "fang: the later of them, as the largest pile is taken from the end")
        Equal(At(0, 10), "quest", label .. "fang: and the one that makes up the fourth")

        Equal(At(0, 11), "quest", label .. "relic: a quest's item by its class keeps the quest icon")
        Equal(At(0, 12), "quest", label .. "relic: on the second of two where one is taken, too")
        world.NoErrors(label .. "counts: ")

        ------------------------------------------------------------------------------------------
        -- The quest icon switched off: no pile is told apart, and none is a quest's.
        ------------------------------------------------------------------------------------------
        world = World(flavor, questie, { [0] = { { ELIXIR, 20 }, { ELIXIR, 3 }, { PLAIN, 20 } } },
            { change = function(config) config.Icon.ShowQuestItems = false end })
        Equal(world.At(0, 1), world.At(0, 3), label .. "off: the stack of twenty is as an elixir no quest takes")
        Equal(world.At(0, 2), world.At(0, 3), label .. "off: and the stack of three")
        world.NoErrors(label .. "off: ")

        ------------------------------------------------------------------------------------------
        -- The client's own objectives for a quest that is not in the log come first.
        ------------------------------------------------------------------------------------------
        local PILES = { [0] = { { ELIXIR, 20 }, { ELIXIR, 3 }, { PLAIN, 20 }, { FANG, 3 }, { FANG, 3 }, { FANG, 1 } } }
        -- It holds the quest's data: read with nothing asked for. For the fangs it says three
        -- in the other layout of the text, where AllTheThings says four.
        world = World(flavor, questie, H.DeepCopy(PILES), { objectives = {
            [1581] = BLADELEAF_OBJECTIVES,
            [8104] = { { type = "item", text = "Wolf Fang: 0/3", numRequired = 3 } },
        } })
        local plainNow = world.At(0, 3)
        local entry, entryInfo = world.Quest(0, 2, 1581)
        Equal(entry.count, 2, label .. "client: the quest's own objective says two")
        Equal(entry.countSource, "the client's objectives for the quest", label .. "client: and it is the client's word")
        Equal(entryInfo and entryInfo.needed, 2, label .. "client: two are needed")
        Equal(world.At(0, 2), "quest", label .. "client: the stack of three keeps the quest icon")
        Equal(world.At(0, 1), plainNow, label .. "client: the stack of twenty is left over")
        Equal(world.requested[1581], nil, label .. "client: nothing was asked for, the data was there")
        entry, entryInfo = world.Quest(0, 4, 8104)
        Equal(entryInfo and entryInfo.needed, 3, label .. "client: three fangs by the client, whatever AllTheThings says")
        Equal(world.At(0, 4), "quest", label .. "client: one pile of three covers them")
        Check(world.At(0, 5) ~= "quest" and world.At(0, 6) ~= "quest", label .. "client: the other two are left over")
        row = world.Row(0, 2, "- 1581")
        Check(row:find("takes 2 by the client's objectives", 1, true) ~= nil, label .. "client: the export says so (" .. row .. ")")
        -- The client drops the quest's data again: what it said of the count stands.
        world.lacking[1581] = true
        world.env.CaerdonWardrobe:RefreshItems()
        Equal(world.Quest(0, 2, 1581).countSource, "the client's objectives for the quest",
            label .. "kept: what the client said stands when it has dropped the quest's data")
        Equal(world.At(0, 1), plainNow, label .. "kept: and the stack of twenty is still left over")
        world.NoErrors(label .. "client: ")

        -- It does not hold the data: it is asked, the icon waits, and the answer brings both
        -- the count and the draw.
        world = World(flavor, questie, H.DeepCopy(PILES), { objectives = { [1581] = BLADELEAF_OBJECTIVES },
            lacks = { [1581] = "answers" } })
        local ready, waitsFor = world.Now(0, 1)
        Equal(ready, false, label .. "asked: the verdict waits while the client is asked for the quest")
        Equal(waitsFor, "quest:1581", label .. "asked: and names the quest it waits for")
        Equal(world.At(0, 2), "quest", label .. "asked: with the answer the stack of three keeps the quest icon")
        Equal(world.At(0, 1), world.At(0, 3), label .. "asked: and the stack of twenty is left over")
        Equal(world.requested[1581], 1, label .. "asked: the quest was asked for once")
        Equal(world.Quest(0, 2, 1581).countSource, "the client's objectives for the quest", label .. "asked: by the client's word")
        world.NoErrors(label .. "asked: ")

        -- It never answers: AllTheThings' cost is what is left to go by.
        world = World(flavor, questie, H.DeepCopy(PILES), { objectives = { [1581] = BLADELEAF_OBJECTIVES },
            lacks = { [1581] = "silent" } })
        Equal(world.At(0, 2), "quest", label .. "silent: the stack of three keeps the quest icon")
        Equal(world.At(0, 1), world.At(0, 3), label .. "silent: the stack of twenty is left over")
        Equal(world.Quest(0, 2, 1581).countSource, "AllTheThings", label .. "silent: by AllTheThings' cost")
        Equal(world.Quest(0, 2, 1581).refusedByClient, false, label .. "silent: no answer is no refusal")
        world.NoErrors(label .. "silent: ")

        -- It refuses: the quest is not in the game now, whichever source judges it, and no
        -- pile is one a quest takes. The piles waited for the answer and are drawn with it:
        -- asked frame by frame for two seconds, the stack of three never has the quest icon.
        world = World(flavor, questie, H.DeepCopy(PILES), { objectives = { [1581] = BLADELEAF_OBJECTIVES },
            lacks = { [1581] = "refuses" } })
        local refusedReady, refusedWaitsFor = world.Now(0, 2)
        Equal(refusedReady, false, label .. "refused: the verdict waits while the client is asked for the quest")
        Equal(refusedWaitsFor, "quest:1581", label .. "refused: and names the quest it waits for")
        local readyAt, sawQuest = nil, false
        for frame = 1, 40 do
            local ready, status = world.StatusNow(0, 2)
            if ready then
                readyAt = readyAt or frame
                sawQuest = sawQuest or status == "quest"
            end
            world.client:Tick(1)
        end
        Check(readyAt ~= nil and readyAt > 1, label .. "refused: the verdict is ready once the client has answered")
        Check(not sawQuest, label .. "refused: and from then on the stack of three never has the quest icon")
        Equal(world.At(0, 2), world.At(0, 3), label .. "refused: the stack of three is as an elixir no quest takes")
        Equal(world.At(0, 1), world.At(0, 3), label .. "refused: and so is the stack of twenty")
        local refusedEntry, refusedInfo = world.Quest(0, 2, 1581)
        Equal(refusedEntry.reason, "not in the game now", label .. "refused: the quest's line says why")
        Equal(refusedEntry.refusedByClient, true, label .. "refused: and that it is the client's refusal")
        Equal(refusedEntry.over, false, label .. "refused: which is not for good")
        Check(refusedInfo ~= nil and not refusedInfo.hasQuestValue, label .. "refused: the elixir has no quest value")
        Equal(world.requested[1581], 1, label .. "refused: the quest was asked for once")
        row = world.Row(0, 2, "- 1581")
        Check(row:find("the client refused its data, which keeps the quest out whichever source judges it", 1, true) ~= nil,
            label .. "refused: the export says so (" .. row .. ")")
        world.NoErrors(label .. "refused: ")

        -- A pile left over that another toon's recipes take is one to send, and the tooltip
        -- of that pile names the toon. The tooltip's item is made from its link and lies
        -- nowhere: the lines are asked of the copy the tooltip's data names.
        do
            local saved = { globalRecipeNameToID = {}, Farrealm = {
                Mira = { knownRecipes = {}, scannedProfessions = {}, tools = {}, recipes = {
                    Tailoring = { skillLine = 197, rank = 80, maxRank = 150, line = "Tailoring", complete = true, build = "70938",
                        recipes = { [9101] = { name = "Camp Bag", learned = true, difficulty = 1, maxTrivialLevel = 120,
                            reagents = { [SILK] = 3 } } } } } },
            } }
            world = World(flavor, questie, { [0] = { { SILK, 2 }, { SILK, 20 }, { FANG, 1 } } },
                { saved = saved, professions = { Farrealm = { Mira = { Tailoring = { skillLevel = 80 } } } } })
            Equal(world.At(0, 1), "quest", label .. "send: the pile of two is the quest's")
            Equal(world.At(0, 2), "send", label .. "send: the pile left over is one for the toon whose recipe takes it")
            Equal(world.TooltipOf(SILK, 0, 2), "(mail) Mira => Tailoring 80",
                label .. "send: the tooltip of the pile left over names the toon")
            Check(world.TooltipsSeen():find("(the copy in bag 0 slot 2)", 1, true) ~= nil,
                label .. "send: and the export says which copy the tooltip was of (" .. world.TooltipsSeen() .. ")")
            local silkQuest = "(!) [8] " .. (questie and "Silk for the Camp" or "Quest 8107") .. " => 22/2"
            Equal(world.TooltipOf(SILK, 0, 1), silkQuest, label .. "send: the tooltip of the quest's pile names the quest and nobody")
            Equal(world.TooltipOf(SILK), silkQuest, label .. "send: and so does a tooltip of the item's link, which is no pile")
            Check(world.TooltipsSeen():find("(its data names no copy)", 1, true) ~= nil, label .. "send: which the export says too")
            -- The slot the copy's name leads to holds something else: nothing is asked of it.
            Equal(world.TooltipOf(SILK, 0, 3), silkQuest, label .. "send: a copy that is another item is not asked")
            Check(world.TooltipsSeen():find("another item than the one shown", 1, true) ~= nil, label .. "send: and the export says so")
            world.NoErrors(label .. "send: ")
        end

        -- A pile left over that a recipe of the toon's own takes is kept, with no icon, and
        -- the tooltip of that pile names the recipe (features/Tooltip.lua,
        -- AddIngredientKeptFor). The row is the copy's: the quest's pile has the quest's
        -- rows, and a tooltip of the link is of no pile the toon keeps.
        do
            local saved = { globalRecipeNameToID = {}, Farrealm = {
                [TOON.name] = { knownRecipes = {}, scannedProfessions = {}, tools = {}, recipes = {
                    Tailoring = { skillLine = 197, rank = 80, maxRank = 150, line = "Tailoring", complete = true, build = "70938",
                        recipes = { [9101] = { name = "Camp Bag", learned = true, difficulty = 1, maxTrivialLevel = 120,
                            reagents = { [SILK] = 3 } } } } } },
            } }
            world = World(flavor, questie, { [0] = { { SILK, 2 }, { SILK, 20 }, { FANG, 1 } } },
                { saved = saved, professions = {}, ownProfessions = { { "Tailoring", 197, 80, 150 } } })
            Equal(world.At(0, 1), "quest", label .. "kept: the pile of two is the quest's")
            Equal(world.At(0, 2), "", label .. "kept: the pile left over, which a recipe of the toon's takes, has no icon")
            Equal(world.TooltipOf(SILK, 0, 2), "(profession 134400) Kept for Camp Bag => (nothing)",
                label .. "kept: the tooltip of the pile left over names the recipe it is kept for")
            local silkQuest = "(!) [8] " .. (questie and "Silk for the Camp" or "Quest 8107") .. " => 22/2"
            Equal(world.TooltipOf(SILK, 0, 1), silkQuest, label .. "kept: the tooltip of the quest's pile names the quest alone")
            Equal(world.TooltipOf(SILK), silkQuest, label .. "kept: and so does a tooltip of the item's link, which is no pile")
            world.NoErrors(label .. "kept: ")
        end

        -- The tooltip names the quests an item is for (features/Tooltip.lua, AddQuestNames):
        -- the quest icon alone does not say which, and the client's tooltip names none for an
        -- item that is no quest's by its class. A quest's name is QuestieDB's; without it the
        -- client's title, which the hand-made client makes from the ID.
        do
            local saved = { globalRecipeNameToID = {}, Farrealm = {} }
            local function Name(questID, name)
                return questie and name or ("Quest " .. questID)
            end
            local function Colour(colour)
                return colour and table.concat({ tostring(colour[1]), tostring(colour[2]), tostring(colour[3]) }, " ") or "none"
            end
            local YELLOW, WHITE, GREEN, GRAY = "1 0.82 0", "1 1 1", "0.1 1 0.1", "0.6 0.6 0.6"
            local function Names(change)
                return World(flavor, questie, { [0] = {
                    { CLOTH, 12 }, { CLOTH, 20 }, { ELIXIR, 3 }, { ELIXIR, 20 }, { HIDE, 1 }, { BEAD, 1 }, { PLAIN, 1 },
                    { NOTE, 1 }, { CHARM, 1 }, { SOIL, 7 } } },
                    { saved = saved, professions = { Farrealm = {} }, change = change,
                        levels = { [8108] = 14, [8106] = 0 } })
            end
            world = Names()
            -- One quest: its row has what is held against what it takes.
            Equal(world.At(0, 1), "quest", label .. "names: the pile of twelve is the quest's")
            Equal(world.TooltipOf(CLOTH, 0, 1), "(?) [8] " .. Name(8101, "Cloth for the Camp") .. " => 32/10",
                label .. "names: a quest in the log, with its mark, its level and what is held of what it takes")
            Equal(Colour(world.rows[1].left), "0.08 0.5 0.5", label .. "names: in the colour the client gives a quest of that level")
            Equal(Colour(world.rows[1].right), GREEN, label .. "names: and what is held in green, as it makes up what is taken")
            Check(world.At(0, 2) ~= "quest", label .. "names: the pile of twenty is left over")
            Equal(world.TooltipOf(CLOTH, 0, 2), "", label .. "names: and its tooltip names no quest")
            local toCome = "(!) [8] " .. Name(1581, "Elixirs for the Bladeleafs") .. " => 23/2"
            Equal(world.TooltipOf(ELIXIR, 0, 3), toCome, label .. "names: a quest not picked up yet, with the addon's quest icon")
            Equal(world.TooltipOf(ELIXIR, 0, 4), "", label .. "names: not on the pile that quest leaves over")
            Equal(world.TooltipOf(ELIXIR), toCome, label .. "names: on a tooltip of the link, which is no pile")
            Equal(world.TooltipOf(HIDE, 0, 5), "(!) [14] " .. Name(8108, "Hides for Later") .. " => 1/3",
                label .. "names: the quest's own level, and one held of three")
            Equal(Colour(world.rows[1].left), "0.14 0.5 0.5", label .. "names: coloured by that level")
            Equal(Colour(world.rows[1].right), WHITE, label .. "names: and what is held in white while it falls short")

            -- Several quests: each has how many it takes, and a last row what is held of all.
            Equal(world.TooltipOf(BEAD, 0, 6), table.concat({
                "(!) [8] " .. Name(8111, "Beads 1") .. " => x1",
                "(!) [8] " .. Name(8112, "Beads 2") .. " => x1",
                "(!) [8] " .. Name(8113, "Beads 3") .. " => x1",
                "( ) and 2 more quests",
                "(!) Collected for quests => 1/5" }, " | "),
                label .. "names: three quests of five, how many more, and what is held of all")
            Equal(table.concat(world.iconSizes, " "), "12x12 12x12 12x12 12x12 12x12",
                label .. "names: every icon and blank of the text's height, twelve where nothing says it")
            Equal(Colour(world.rows[1].right), WHITE, label .. "names: a quest's count in white")
            Equal(Colour(world.rows[4].left), GRAY, label .. "names: the row of the rest in gray")
            Equal(Colour(world.rows[5].left) .. ", " .. Colour(world.rows[5].right), WHITE .. ", " .. WHITE,
                label .. "names: the last row white, and what is held white while it falls short")
            -- The tooltip's own text says how large an icon is.
            rawset(world.env, "ScenarioTooltipTextLeft2", { GetFont = function() return "font", 14, "" end })
            world.TooltipOf(HIDE, 0, 5)
            Equal(table.concat(world.iconSizes, " "), "14x14", label .. "names: an icon of fourteen beside text of fourteen")
            rawset(world.env, "ScenarioTooltipTextLeft2", { GetFont = function() return "font", 6, "" end })
            world.TooltipOf(HIDE, 0, 5)
            Equal(table.concat(world.iconSizes, " "), "8x8", label .. "names: and never below eight")
            rawset(world.env, "ScenarioTooltipTextLeft2", nil)
            Equal(world.TooltipOf(PLAIN, 0, 7), "", label .. "names: nothing for an item no quest takes")
            -- The export has the rows last added, to measure their lines by.
            world.TooltipOf(BEAD, 0, 6)
            local report = world.QuestRows()
            Check(report:find("ScenarioTooltip: item " .. BEAD, 1, true) ~= nil and
                report:find("a quest not taken, two sides", 1, true) ~= nil and
                report:find("how many more quests, one side", 1, true) ~= nil and
                report:find("collected for quests, two sides", 1, true) ~= nil,
                label .. "names: the rows last added are noted for the export (" .. report .. ")")
            Check(world.Row(0, 6, "Quest Rows Last Added To A Tooltip") ~= nil and
                world.Row(0, 6, "collected for quests, two sides"):find("<no line", 1, true) == nil,
                label .. "names: and the export has them")
            if questie then
                -- A row with no count has two sides all the same: a host addon that draws
                -- the lines itself draws a line of one side as a sentence, and the icon in
                -- one sat above its text.
                Equal(world.TooltipOf(NOTE, 0, 8), "(!) [8] A Torn Note => (nothing)",
                    label .. "names: the quest an item starts (its status: " .. tostring(world.At(0, 8)) .. ")")
                Check(world.rows[1].right ~= nil and world.QuestRows():find("a quest not taken, two sides, the right one blank", 1, true) ~= nil,
                    label .. "names: its row has two sides, the right one blank (" .. world.QuestRows() .. ")")
                -- Two quests, one of which no source has a count for: what is held is against
                -- what the other takes at the least, "1/1+", and that is never green.
                Equal(world.TooltipOf(CHARM, 0, 9),
                    "(!) [8] A Charm of Fur => (nothing) | (!) [8] One More Charm => x1 | (!) Collected for quests => 1/1+",
                    label .. "names: a quest with no count has none, and the last row has the least the others take")
                Equal(Colour(world.rows[3].right), WHITE, label .. "names: in white, though that much is held")
                Check(world.Row(0, 9, "What Its Quests Take At The Least") ~= nil and
                    world.Row(0, 9, "What Its Quests Take At The Least"):find("1 (", 1, true) ~= nil,
                    label .. "names: and the export has that least (" .. tostring(world.Row(0, 9, "What Its Quests Take At The Least")) .. ")")
                -- An item one quest takes five of, and that another quest's own item is made
                -- of, two a try, ten of them: twenty at the least for that one, which makes no
                -- number known, and twenty-five at the least in all.
                local soil = world.TooltipOf(SOIL, 0, 10)
                Check(soil:find("(!) [8] Grain Research => x20+", 1, true) ~= nil and
                    soil:find("(!) [8] Soil Samples => x5", 1, true) ~= nil and
                    soil:find(" | (!) Collected for quests => 7/25+", 1, true) ~= nil,
                    label .. "names: what a quest's items are made of counts at the least (" .. soil .. ")")
                Equal(world.At(0, 10), "quest", label .. "names: and its pile keeps the quest icon, with no number known")
                Check(world.Row(0, 10, "8116 Grain Research") ~= nil and
                    world.Row(0, 10, "8116 Grain Research"):find("takes at least 20 (AllTheThings", 1, true) ~= nil,
                    label .. "names: the export says where the twenty are from (" .. tostring(world.Row(0, 10, "8116 Grain Research")) .. ")")
            else
                -- AllTheThings alone has the soil for the quest that takes it, and not for
                -- the one that takes what is made of it.
                Equal(world.TooltipOf(SOIL, 0, 10), "(!) [8] Quest 8117 => 7/5",
                    label .. "names: without QuestieDB the soil is one quest's")
                -- The client has no level for the quest and AllTheThings has none at all.
                Equal(world.TooltipOf(CHARM, 0, 9), "(!) Quest 8106 => 1/1",
                    label .. "names: a quest with no level known has no bracket")
                Equal(Colour(world.rows[1].left), YELLOW, label .. "names: and the quest log's yellow")
            end
            world.NoErrors(label .. "names: ")

            -- One quest more than the rows there are: that row is in the singular.
            world = Names()
            world.completed[8115] = true
            Check(world.TooltipOf(BEAD, 0, 6):find(" | ( ) and 1 more quest | (!) Collected for quests => 1/4", 1, true) ~= nil,
                label .. "names: one more quest (" .. world.TooltipOf(BEAD, 0, 6) .. ")")
            -- As many as the rows: none is added.
            world = Names()
            world.completed[8114], world.completed[8115] = true, true
            Check(world.TooltipOf(BEAD, 0, 6):find("more quest", 1, true) == nil and
                world.TooltipOf(BEAD, 0, 6):find(Name(8113, "Beads 3") .. " => x1 | (!) Collected for quests => 1/3", 1, true) ~= nil,
                label .. "names: three quests are three rows and the last (" .. world.TooltipOf(BEAD, 0, 6) .. ")")

            -- The quests' rows switched off: the last row stands alone, with the quest icon,
            -- for one quest as for several, and only where what the quests take is known.
            world = Names(function(config) config.Tooltip.ShowQuestNames = false end)
            Equal(world.At(0, 1), "quest", label .. "names off: the icon is as it was")
            Equal(world.TooltipOf(CLOTH, 0, 1), "(!) Collected for quests => 32/10",
                label .. "names off: one quest's item has what is held of what it takes, alone")
            Equal(Colour(world.rows[1].left) .. ", " .. Colour(world.rows[1].right), WHITE .. ", " .. GREEN,
                label .. "names off: in white, and what is held in green")
            Equal(world.TooltipOf(BEAD, 0, 6), "(!) Collected for quests => 1/5", label .. "names off: five quests' item the same")
            Equal(world.TooltipOf(CLOTH, 0, 2), "", label .. "names off: nothing on the pile left over")
            Equal(world.TooltipOf(NOTE, 0, 8), "", label .. "names off: nothing for an item that only starts a quest")
            if questie then
                Equal(world.TooltipOf(CHARM, 0, 9), "(!) Collected for quests => 1/1+",
                    label .. "names off: where a quest does not say how many, the least the others take")
            end
            world.NoErrors(label .. "names off: ")

            -- The last row switched off: a lone quest's row has how many it takes again.
            world = Names(function(config) config.Tooltip.ShowQuestTotal = false end)
            Equal(world.TooltipOf(CLOTH, 0, 1), "(?) [8] " .. Name(8101, "Cloth for the Camp") .. " => x10",
                label .. "total off: one quest's row has how many it takes")
            Equal(world.TooltipOf(BEAD, 0, 6), table.concat({
                "(!) [8] " .. Name(8111, "Beads 1") .. " => x1",
                "(!) [8] " .. Name(8112, "Beads 2") .. " => x1",
                "(!) [8] " .. Name(8113, "Beads 3") .. " => x1",
                "( ) and 2 more quests" }, " | "), label .. "total off: several quests' rows, and no last row")
            world.NoErrors(label .. "total off: ")

            -- Both off, and the quest icon's own switch.
            world = Names(function(config)
                config.Tooltip.ShowQuestNames, config.Tooltip.ShowQuestTotal = false, false
            end)
            Equal(world.TooltipOf(CLOTH, 0, 1), "", label .. "both off: the tooltip has no row")
            world = Names(function(config) config.Icon.ShowQuestItems = false end)
            Equal(world.TooltipOf(CLOTH, 0, 1), "", label .. "icon off: nothing is told of a quest")
            world.NoErrors(label .. "names off: ")
        end

        -- With no AllTheThings: the client's word alone does it, where QuestieDB names the
        -- quest for the item (WoW Forever), and with no word every pile keeps the icon.
        if questie then
            world = World(flavor, questie, H.DeepCopy(PILES), { noATT = true, objectives = { [1581] = BLADELEAF_OBJECTIVES } })
            Equal(world.At(0, 2), "quest", label .. "alone: the stack of three keeps the quest icon")
            Equal(world.At(0, 1), world.At(0, 3), label .. "alone: the stack of twenty is left over")
            world.NoErrors(label .. "alone: ")
            world = World(flavor, questie, H.DeepCopy(PILES), { noATT = true })
            Equal(world.At(0, 2), "quest", label .. "no word: the stack of three keeps the quest icon")
            Equal(world.At(0, 1), "quest", label .. "no word: and so does the stack of twenty")
            world.NoErrors(label .. "no word: ")
        end
    end
end
