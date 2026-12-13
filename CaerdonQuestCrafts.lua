-- What a quest in the log takes by way of a recipe of the toon's.
--
-- A quest asks for an item the toon can make (a Craftsman's Writ for an elixir its alchemist
-- knows): what that recipe takes is the quest's too, as much as the toon still has to make.
-- The quest module adds it to each reagent's quests as an entry of its own (crafted), so the
-- reagent has the quest icon, its count and its rows as any quest's item, whatever the
-- ingredient rule made of it (author decision: the alchemist's herbs had the sell icon and
-- the mail icon while the writ that wants the elixir was in the log).
--
--   which quests   those in the log alone, by their item objectives (the quest log's own
--                  counts): a quest not taken may never be, as the crates have it
--   which recipes  this toon's, learned when its profession was last recorded
--                  (CaerdonRecipe:GetRecordedRecipes), whose item has the objective's name.
--                  A profession the player has said counts for nothing (the Toons page) is no
--                  exception: that is about what to keep materials for, and the quest is in
--                  the log. One step only: what the reagents are made of is not followed.
--   how many       what the objectives still lack once what the toon holds of the item is
--                  counted (bags and bank), made in as many makings as that takes, each giving
--                  what its schematic says at the least (one where the recording does not say),
--                  times what one making takes of the reagent. Of several quests after one
--                  item, what is held goes to the lowest quest ID first.
--
-- Made once a quest log reading, and again when what is held of an item it plans for changes
-- (CaerdonQuestItems:OnBagsChanged asks), which is a refresh where the plan comes out another
-- way: a reagent left over once the elixir is made is no longer the quest's.

local ADDON_NAME, NS = ...

local QuestCrafts = {}
NS.QuestCrafts = QuestCrafts

local function Held(itemID)
    local count = C_Item.GetItemCount(itemID, true, false, true, true)
    return type(count) == "number" and count > 0 and count or 0
end

-- The item's name where the client has its data, and nothing asked for where it has not: a
-- plan looks at every recipe recorded, and a recipe is named for what it makes all the same.
local function ItemName(itemID)
    if C_Item.IsItemDataCachedByID and not C_Item.IsItemDataCachedByID(itemID) then
        return nil
    end
    local name = C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID) or nil
    return type(name) == "string" and name ~= "" and name or nil
end

-- The toon's learned recipes that make an item, by the item's name and by the recipe's (the
-- client may not have the item's name; a recipe is named for what it makes):
-- name -> { { professionName, recipeID, recipe }, ... }, for the names in wanted alone.
local function MakersByName(wanted)
    local recorded = CaerdonRecipe and CaerdonRecipe.GetRecordedRecipes and CaerdonRecipe:GetRecordedRecipes()
    local byName = {}
    local function Note(name, maker)
        if name and wanted[name] then
            local makers = byName[name]
            if not makers then
                makers = {}
                byName[name] = makers
            end
            for _, known in ipairs(makers) do
                if known.recipeID == maker.recipeID then
                    return
                end
            end
            makers[#makers + 1] = maker
        end
    end
    for professionName, entry in pairs(type(recorded) == "table" and recorded or {}) do
        for recipeID, recipe in pairs(type(entry) == "table" and type(entry.recipes) == "table" and entry.recipes or {}) do
            if type(recipe) == "table" and recipe.learned == true and type(recipe.output) == "number" and
                type(recipe.reagents) == "table" then
                local maker = { professionName = professionName, recipeID = recipeID, recipe = recipe }
                Note(ItemName(recipe.output), maker)
                Note(type(recipe.name) == "string" and recipe.name ~= "" and recipe.name or nil, maker)
            end
        end
    end
    return byName
end

local function SortMakers(a, b)
    return a.recipeID < b.recipeID
end

-- The plan for a quest log reading: itemCounts is the log's objective name -> { [questID] =
-- how many the objective asks for }.
--   byReagent  reagent item -> { { questID, product (item), productName, recipeID, recipeName,
--              professionName, count (of the reagent), makings, perMaking, made }, ... }
--   products   product item -> what was held of it when the plan was made
--   rows       for the export: { { questID, productName, product, asked, held, makings, recipeID } }
function QuestCrafts:Build(itemCounts)
    local plan = { byReagent = {}, products = {}, rows = {} }
    if type(itemCounts) ~= "table" or not next(itemCounts) then
        return plan
    end
    local makersByName = MakersByName(itemCounts)
    local names = {}
    for name in pairs(itemCounts) do
        if makersByName[name] then
            names[#names + 1] = name
        end
    end
    table.sort(names)
    for _, name in ipairs(names) do
        local makers = makersByName[name]
        table.sort(makers, SortMakers)
        -- Of several recipes for one item, the first by ID: one is enough to make it.
        local maker = makers[1]
        local recipe = maker.recipe
        local product = recipe.output
        if plan.products[product] == nil then
            plan.products[product] = Held(product)
        end
        local left = plan.products[product]
        local quests = {}
        for questID in pairs(itemCounts[name]) do
            quests[#quests + 1] = questID
        end
        table.sort(quests)
        local made = type(recipe.made) == "number" and recipe.made > 0 and recipe.made or 1
        for _, questID in ipairs(quests) do
            local asked = itemCounts[name][questID]
            local fromHeld = math.min(left, asked)
            left = left - fromHeld
            local short = asked - fromHeld
            local makings = math.ceil(short / made)
            plan.rows[#plan.rows + 1] = { questID = questID, productName = name, product = product, asked = asked,
                held = fromHeld, makings = makings, recipeID = maker.recipeID }
            if makings > 0 then
                for reagentID, perMaking in pairs(recipe.reagents) do
                    if type(reagentID) == "number" and type(perMaking) == "number" and perMaking > 0 then
                        local uses = plan.byReagent[reagentID]
                        if not uses then
                            uses = {}
                            plan.byReagent[reagentID] = uses
                        end
                        uses[#uses + 1] = { questID = questID, product = product, productName = name,
                            recipeID = maker.recipeID, recipeName = recipe.name, professionName = maker.professionName,
                            count = makings * perMaking, makings = makings, perMaking = perMaking, made = made }
                    end
                end
            end
        end
    end
    return plan
end

-- Whether what is held of an item the plan counted is not what it was: the plan is then made
-- again. The first such item, with what it was and is, for the refresh's reason.
function QuestCrafts:HeldChanged(plan)
    for product, was in pairs(plan and plan.products or {}) do
        local is = Held(product)
        if is ~= was then
            return product, was, is
        end
    end
    return nil
end

-- The bags or the bank changed: the quest module holds what was held of each item it planned
-- for against what is held now. Once for a frame's changes, and after the client has its
-- counts.
local watch = CreateFrame("Frame")
local changed = false
watch:SetScript("OnEvent", function()
    if changed then
        return
    end
    changed = true
    C_Timer.After(0, function()
        changed = false
        if CaerdonQuestItems and CaerdonQuestItems.OnCraftStockChanged then
            CaerdonQuestItems:OnCraftStockChanged()
        end
    end)
end)
for _, event in ipairs({ "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED", "PLAYERBANKSLOTS_CHANGED" }) do
    pcall(watch.RegisterEvent, watch, event)
end

-- A plan as text, to compare two of them: which reagents, for which quests, how many.
function QuestCrafts:Signature(plan)
    local parts = {}
    for reagentID, uses in pairs(plan and plan.byReagent or {}) do
        for _, use in ipairs(uses) do
            parts[#parts + 1] = string.format("%d:%d=%d", reagentID, use.questID, use.count)
        end
    end
    table.sort(parts)
    return table.concat(parts, ";")
end
