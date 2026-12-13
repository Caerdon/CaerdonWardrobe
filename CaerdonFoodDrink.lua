-- Outdated food and drink.
--
-- A food or drink item counts as outdated - and gets the sellable icon - when the toon carries
-- a better one of the same kind that it can use right now. Comparing against what is carried,
-- rather than against the toon's level alone, means the last stack is never marked just because
-- a better tier exists somewhere at a vendor.
--
--   kind:   "food" (restores health), "drink" (restores mana). Items that restore both are left
--           alone. Nothing in the item API separates the two, so the tooltip's restore line is
--           read: the line that has a number and the client's word for health or mana
--           (RestoreWords). The amount is the number before that word.
--   buff:   food with an extra effect ("well fed") is only ever compared with other buff food.
--   better: a higher required level, or the same required level and a larger restore amount.
--   as good: the same required level and amount. Of those one is kept and the others are
--           outdated as by a better one: the one there is most of in the bags, then one kept
--           for the pet, then the lower item ID. Not among buff food, whose effects may
--           differ, and not with food a vendor pays nothing for (conjured).
--
-- Hunters feed food to their pet. Where the client says what the pet eats (WoW Forever), the
-- food kept for it is chosen from everything carried that it eats, raw meat included: the
-- PET_FOOD_PIECES best pieces that fit in one or two kinds, a piece counting for the square
-- of its item level. Two kinds at most, and the second only while the best one is down to its
-- last few pieces, so that pet food does not fill the bags a few pieces at a time. By item
-- level, because higher food is good for longer; squared, so that the level outweighs the
-- count (counted plainly, ten pieces of level 14 beat four of level 30). Food kept that way is
-- never outdated, and any other food is judged as for another class.
--
-- A kind that would be sent to another toon as an ingredient is not taken as the second one:
-- the pet's best food stays whatever another toon wants, but what only fills it up goes to
-- the toon that gets skill from it (CaerdonItemMixin:GetIngredientStatus).
--
-- Where the client cannot say (retail, or no pet seen yet this session), food must instead sit
-- more than HUNTER_FOOD_LEVEL_GAP item levels below the toon's level to be outdated.
--
-- CaerdonItemMixin:GetFoodDrinkInfo() is the entry point for callers; the Debug Frame export
-- prints the classification and the comparison ("[Food and Drink]").
--
-- Healing and mana potions the toon has outgrown get the sellable icon by a rule of their own
-- (CaerdonItemMixin:GetPotionInfo(), "[Potions]" in the export). A potion is read as food is,
-- by its restore line, and judged against what is carried as well, with two differences:
--
--   kind:    only potions whose use is the same spell by name are of one kind ("Healing
--            Potion" for every healing potion of WoW Forever, "Restore Mana" for its mana
--            potions). Anything else in the Potions subclass whose line happens to name
--            health or mana is of no kind any other potion is, and is left alone.
--   pieces:  one better potion does not make a potion outgrown. Potions come a few at a time
--            and the best are soon drunk, so a stack of a kind is kept (`pieces`), the best first:
--            every pile of the best potion carried, then piles of the next ones, the largest
--            first, until that many are kept. A pile after those is outgrown, so the verdict
--            belongs to a pile in its bag slot and not to the item (two Major Healing Potions,
--            a stack of five Superior and one more Superior: the one is outgrown). With that
--            many better ones carried every pile of a potion is, and so is a copy that lies
--            in no bag slot.
--
-- Bandages go by the potions' rule (the same entry point and the same piles), with what a
-- bandage is in place of what a potion is:
--
--   kind:    the Bandages subclass, and of one kind those whose use is the same spell by name
--            ("First Aid" on WoW Forever). One that binds to the toon is of no kind: a
--            battleground's bandage is used in one place only, and is neither marked nor
--            counted as a better one. Neither is one that asks for no rank of a skill:
--            nothing then says which of two is the better.
--   better:  the one that asks for the higher rank of its skill ("Requires First Aid (50)",
--            read back through the client's ITEM_MIN_SKILL). Not the item level: a Wool Bandage
--            is of item level 1 on WoW Forever, as every bandage below Runecloth is. Not the
--            amount healed either: "Heals 161 damage over 7 sec." has no word that marks it.
--   usable:  what the client says of the tooltip's requirement lines (`usable`), asked again
--            after each refresh, since a rank is gained in play.
--   pieces:  a stack of them, as for a potion.

local ADDON_NAME, NS = ...

CaerdonFoodDrink = {}

local HUNTER_FOOD_LEVEL_GAP = 20
-- How many pieces are kept for the pet. With that many of the best kind there is no second
-- kind, so it is also the number below which a second kind is kept beside it.
local PET_FOOD_PIECES = 4

-- How many potions or bandages of a kind are kept, the best first: a stack, by the item's own
-- stack size, so that a client whose stacks are larger keeps as much (WoW Forever's potions
-- stack by 5, its bandages by 20; retail's are larger). These two are only for an item whose
-- stack size the client does not give.
local POTION_PIECES = 5
local BANDAGE_PIECES = 20

-- The item's stack size where the client gives one, `fallback` otherwise.
local function StackPieces(stackCount, fallback)
    stackCount = tonumber(stackCount)
    if stackCount and stackCount >= 1 then
        return stackCount
    end
    return fallback
end

local FOOD_DRINK_SUBCLASS = Enum.ItemConsumableSubclass and Enum.ItemConsumableSubclass.Fooddrink or 5
local POTION_SUBCLASS = Enum.ItemConsumableSubclass and Enum.ItemConsumableSubclass.Potion or 1
local BANDAGE_SUBCLASS = Enum.ItemConsumableSubclass and Enum.ItemConsumableSubclass.Bandage or 7

-- itemID -> classification (only stored once the tooltip gave a restore line)
local classifications = {}
-- itemID -> classification of a potion, likewise; and of a bandage
local potionClassifications = {}
-- itemID -> whether the toon can use a bandage now, by its tooltip. Dropped with the carried
-- set at every refresh: a rank of the skill is gained in play.
local usableNow = {}
-- Carried food and drink: { items = { [itemID] = classification }, counts = { [itemID] =
-- pieces in the bags }, signature = "...",
-- petFood = nil or { candidates = { { itemID, count, level, bag, slot, forAnotherToon } },
-- kept = { [itemID] = true } },
-- potions = { [itemID] = { potion = classification, count = pieces carried, better = pieces
-- of better potions of its kind carried, piles = { { bag, slot, count, kept } } } },
-- spare = { [slot key] = true } for the potion piles that are outgrown }
local carried
-- itemID -> true / false: what the client said the pet eats, asked while a pet was out. nil
-- until one was. Kept while the pet is away (dismissed, dead, or the toon is mounted), so
-- that its food is not marked for sale and unmarked again each time.
local petEats

local function LowerWord(globalName, fallback)
    local word = _G[globalName]
    if type(word) ~= "string" or word == "" then
        word = fallback
    end
    return word:lower()
end

-- What two of the client's texts differ in, word by word: "%s Health per sec" and "%s Mana
-- per sec" give "health" and "mana". nil where they differ in nothing that is a plain word.
local function DifferingWords(first, second)
    if type(first) ~= "string" or type(second) ~= "string" then
        return nil
    end
    local a, b = {}, {}
    for word in first:gmatch("%S+") do a[#a + 1] = word end
    for word in second:gmatch("%S+") do b[#b + 1] = word end
    local head = 0
    while head < #a and head < #b and a[head + 1] == b[head + 1] do
        head = head + 1
    end
    local tail = 0
    while tail < #a - head and tail < #b - head and a[#a - tail] == b[#b - tail] do
        tail = tail + 1
    end
    local function Rest(words)
        local rest = table.concat(words, " ", head + 1, #words - tail)
        if rest == "" or rest:find("[%%|%d]") then
            return nil
        end
        return rest:lower()
    end
    local restA, restB = Rest(a), Rest(b)
    if restA and restB then
        return restA, restB
    end
    return nil
end

-- The words a restore line names health and mana by. The client's HEALTH and MANA are the
-- words standing alone, which is not how every language writes them after an amount: Russian
-- has "Здоровье" and writes "61 ед. здоровья". So the form after an amount is taken too, from
-- what the client's two "... per sec" cost texts differ in ("%s ед. здоровья в секунду."
-- against "%s ед. маны в секунду."). Lower-cased the way Lua can, which is ASCII: a word in
-- another script is compared as the client writes it.
local restoreWords
local function RestoreWords()
    if not restoreWords then
        local health, mana = { LowerWord("HEALTH", "health") }, { LowerWord("MANA", "mana") }
        local healthForm, manaForm = DifferingWords(_G.HEALTH_COST_PER_TIME_NO_BASE, _G.MANA_COST_PER_TIME_NO_BASE)
        if healthForm and healthForm ~= health[1] then
            health[#health + 1] = healthForm
        end
        if manaForm and manaForm ~= mana[1] then
            mana[#mana + 1] = manaForm
        end
        restoreWords = { health = health, mana = mana }
    end
    return restoreWords
end

-- Where the first of the words stands in the text, nil when none does.
local function FindWord(lower, words)
    local first
    for index = 1, #words do
        local at = lower:find(words[index], 1, true)
        if at and (not first or at < first) then
            first = at
        end
    end
    return first
end

-- The item's subclass where it is a consumable, nil for anything else.
local function ConsumableSubclass(itemID)
    local _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(itemID)
    if classID == Enum.ItemClass.Consumable then
        return subClassID
    end
    return nil
end

local function IsFoodDrinkItem(itemID)
    return ConsumableSubclass(itemID) == FOOD_DRINK_SUBCLASS
end

local function IsPotionItem(itemID)
    return ConsumableSubclass(itemID) == POTION_SUBCLASS
end

local function IsBandageItem(itemID)
    return ConsumableSubclass(itemID) == BANDAGE_SUBCLASS
end

-- Whether the rule for the item's sort is switched on: potions and bandages have an option
-- each.
local function PileRuleOn(subclass)
    local iconConfig = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Icon
    if not iconConfig then
        return false
    end
    if subclass == POTION_SUBCLASS then
        return iconConfig.ShowOutgrownPotions and true or false
    elseif subclass == BANDAGE_SUBCLASS then
        return iconConfig.ShowOutgrownBandages and true or false
    end
    return false
end

-- Reads the restore line out of the tooltip. Returns nil while the tooltip has no such line
-- (item or spell text not loaded yet, or not really food or drink).
local function ReadRestoreLine(itemLink)
    local data = C_TooltipInfo and C_TooltipInfo.GetHyperlink(itemLink)
    if not data or not data.lines then
        return nil
    end

    local words = RestoreWords()

    for _, line in ipairs(data.lines) do
        local text = line.leftText and tostring(line.leftText) or nil
        if text and text:find("%d") then
            local lower = text:lower()
            local hasHealth = FindWord(lower, words.health) ~= nil
            local hasMana = FindWord(lower, words.mana) ~= nil
            if hasHealth or hasMana then
                -- The line ends in a cooldown note, "(1 |4Sec:Sec; Cooldown)" on WoW Forever:
                -- drop it and any plural escape so their digits are not counted as effects.
                local counted = text:gsub("%s*%([^%)]*%)%s*$", ""):gsub("|4[^;]*;", "")
                local kind = hasHealth and hasMana and "both" or hasHealth and "food" or "drink"
                -- The amount is the number before the word: "Restores 61 health over 18 sec",
                -- and "Stellt im Verlauf von 18 Sek. 61 Punkt(e) Gesundheit wieder her", where
                -- the first number of the line is the duration. The line's first number where
                -- none stands before the word.
                local wordAt = FindWord(counted:lower(), hasHealth and words.health or words.mana)
                local numbers, amount = {}, nil
                for at, number in counted:gmatch("()(%d[%d,%.]*)") do
                    local value = tonumber((number:gsub("[,%.]", ""))) or 0
                    numbers[#numbers + 1] = value
                    if wordAt and at < wordAt then
                        amount = value
                    end
                end
                -- An amount and a duration (one more amount when both are restored). Anything
                -- beyond that is an extra effect.
                local expected = kind == "both" and 3 or 2
                return {
                    kind = kind,
                    amount = amount or numbers[1] or 0,
                    isBuff = #numbers > expected,
                    text = text
                }
            end
        end
    end
    return nil
end

-- What the item's restore line and its item info say, and the link they were asked by; nil
-- while either is not available, and for an item whose tooltip has no restore line.
local function ReadItem(itemID, itemLink)
    itemLink = itemLink or select(2, C_Item.GetItemInfo(itemID))
    if not itemLink then
        return nil
    end
    local name, _, _, itemLevel, requiredLevel, _, _, _, _, _, sellPrice, _, _, _, _, _, isCraftingReagent =
        C_Item.GetItemInfo(itemLink)
    if not name then
        return nil
    end

    local restore = ReadRestoreLine(itemLink)
    if not restore then
        return nil
    end

    return {
        itemID = itemID,
        name = name,
        kind = restore.kind,
        amount = restore.amount,
        isBuff = restore.isBuff,
        text = restore.text,
        requiredLevel = requiredLevel or 0,
        itemLevel = itemLevel or 0,
        sellPrice = tonumber(sellPrice) or 0,
        isCraftingReagent = isCraftingReagent == true
    }, itemLink
end

-- kind / amount / isBuff / requiredLevel / itemLevel for a food or drink item; nil for anything
-- else or while its tooltip is not available.
function CaerdonFoodDrink:Classify(itemID, itemLink)
    if not itemID then
        return nil
    end
    local known = classifications[itemID]
    if known then
        return known
    end
    if not IsFoodDrinkItem(itemID) then
        return nil
    end

    local classification = ReadItem(itemID, itemLink)
    if not classification then
        return nil
    end
    classifications[itemID] = classification
    return classification
end

-- The rank of a skill a requirement line asks for, "Requires First Aid (50)": the line read
-- back through the client's own ITEM_MIN_SKILL (NS.FormatPattern). The skill's name and the
-- rank, nil for a line of another format.
local skillMatcher
local function ReadSkillRank(text)
    if skillMatcher == nil then
        skillMatcher = NS.FormatPattern and NS.FormatPattern.Compile(ITEM_MIN_SKILL, { anywhere = true }) or false
    end
    if not skillMatcher or type(text) ~= "string" then
        return nil
    end
    local name, rank = skillMatcher:Match(text)
    return name, tonumber(rank)
end

-- A bandage: kind "bandage", the rank of the skill it asks for as its amount (what orders
-- one bandage against another), its use spell's name and the family it is compared within.
-- nil while its item info or its tooltip is not there. One that binds to the toon has no
-- family and is compared with nothing, and neither has one whose tooltip asks for no rank.
local function ReadBandage(itemID, itemLink)
    itemLink = itemLink or select(2, C_Item.GetItemInfo(itemID))
    if not itemLink then
        return nil
    end
    local name, _, _, itemLevel, requiredLevel, _, _, stackCount, _, _, _, _, _, bindType, _, _, isCraftingReagent =
        C_Item.GetItemInfo(itemLink)
    if not name then
        return nil
    end
    local data = C_TooltipInfo and C_TooltipInfo.GetHyperlink(itemLink)
    if not data or not data.lines or #data.lines < 2 then
        return nil
    end

    local skillName, rank, text
    local requirementTypes = Enum.TooltipDataUsageRequirementType
    for _, line in ipairs(data.lines) do
        if line.type == Enum.TooltipDataLineType.UsageRequirement and requirementTypes and
            line.requirementType == requirementTypes.Skill and line.leftText then
            local readName, readRank = ReadSkillRank(tostring(line.leftText))
            if readName and readRank then
                skillName, rank, text = readName, readRank, tostring(line.leftText)
            end
        end
    end
    if skillName and NS.Refresh and NS.Refresh.NoteSkillRequirement then
        -- Its rank is one to watch: a refresh comes when it is gained.
        NS.Refresh:NoteSkillRequirement(skillName)
    end

    local bandage = {
        itemID = itemID,
        name = name,
        kind = "bandage",
        amount = rank or 0,
        requiredSkill = skillName,
        requiredRank = rank,
        isBuff = false,
        text = text,
        requiredLevel = requiredLevel or 0,
        itemLevel = itemLevel or 0,
        isCraftingReagent = isCraftingReagent == true,
        bound = type(bindType) == "number" and bindType ~= 0,
        pieces = StackPieces(stackCount, BANDAGE_PIECES),
        link = itemLink,
    }
    local spellName, spellID = C_Item.GetItemSpell(itemLink)
    if type(spellName) == "string" and spellName ~= "" then
        bandage.spellName, bandage.spellID = spellName, spellID
        if not bandage.bound and rank then
            bandage.family = "bandage:" .. spellName
        end
    end
    return bandage
end

-- Whether the toon can use the potion or bandage now. A potion by its level. A bandage also
-- by what the client says of its tooltip's requirement lines: `usable`, or a line in red on a
-- client that has no such field.
local function CanUseNow(item, playerLevel)
    if item.requiredLevel > playerLevel then
        return false
    end
    if item.kind ~= "bandage" then
        return true
    end
    local known = usableNow[item.itemID]
    if known ~= nil then
        return known
    end
    local usable = true
    local data = C_TooltipInfo and C_TooltipInfo.GetHyperlink(item.link)
    if not data or not data.lines then
        -- Not there just now: no answer is kept, and none is held against the bandage.
        return true
    end
    for _, line in ipairs(data.lines) do
        if line.type == Enum.TooltipDataLineType.UsageRequirement then
            local colour = line.leftColor
            if line.usable == false or (line.usable == nil and colour and colour.r and colour.r > 0.9 and
                    colour.g < 0.2 and colour.b < 0.2) then
                usable = false
            end
        end
    end
    usableNow[item.itemID] = usable
    return usable
end

-- The same for a potion that restores health or mana, with kind "healing", "mana" or "both"
-- and, beside it, the use spell's name and ID and the family the potion is compared within:
-- the kind and that name. nil for anything else in the Potions subclass (its tooltip has no
-- line with a number and the word for health or mana) and while the tooltip is not available.
--
-- The spell's name is what says two potions are tiers of one thing. The restore line alone
-- cannot: any use that names health with a number reads as one. A potion whose use has no
-- name has no family, and is compared with nothing.
function CaerdonFoodDrink:ClassifyPotion(itemID, itemLink)
    if not itemID then
        return nil
    end
    local known = potionClassifications[itemID]
    if known then
        return known
    end
    if IsBandageItem(itemID) then
        local bandage = ReadBandage(itemID, itemLink)
        if bandage then
            potionClassifications[itemID] = bandage
        end
        return bandage
    end
    if not IsPotionItem(itemID) then
        return nil
    end

    local classification, link = ReadItem(itemID, itemLink)
    if not classification then
        return nil
    end
    classification.pieces = StackPieces(select(8, C_Item.GetItemInfo(link)), POTION_PIECES)
    classification.kind = classification.kind == "food" and "healing" or classification.kind == "drink" and "mana" or "both"
    local spellName, spellID = C_Item.GetItemSpell(link)
    if type(spellName) == "string" and spellName ~= "" then
        classification.spellName, classification.spellID = spellName, spellID
        if classification.kind ~= "both" then
            classification.family = classification.kind .. ":" .. spellName
        end
    end
    potionClassifications[itemID] = classification
    return classification
end

local function IsBetter(candidate, item)
    if candidate.requiredLevel ~= item.requiredLevel then
        return candidate.requiredLevel > item.requiredLevel
    end
    return candidate.amount > item.amount
end

-- Whether two foods or two drinks are as good as each other: the same kind, required level
-- and amount. Not food with an extra effect: two of those may differ in the effect, which is
-- not read. Not one a vendor pays nothing for either: conjured food is gone at the next
-- login, and should neither be marked for sale nor mark what was bought.
local function IsAsGood(candidate, item)
    return candidate.kind == item.kind and not candidate.isBuff and not item.isBuff and
        candidate.requiredLevel == item.requiredLevel and candidate.amount == item.amount and
        candidate.sellPrice > 0 and item.sellPrice > 0
end

-- Of two that are as good as each other, whether `candidate` is kept before `item`, and why:
-- the one there is more of in the bags, then one kept for the pet, then the lower item ID.
-- set: the carried set (counts, petFood).
local function KeptBefore(candidate, item, set)
    local candidateCount, itemCount = set.counts[candidate.itemID] or 0, set.counts[item.itemID] or 0
    if candidateCount ~= itemCount then
        return candidateCount > itemCount, "more of it is carried"
    end
    local kept = set.petFood and set.petFood.kept
    local candidateKept = kept ~= nil and kept[candidate.itemID] == true
    local itemKept = kept ~= nil and kept[item.itemID] == true
    if candidateKept ~= itemKept then
        return candidateKept, "as much of it is carried, and it is kept for the pet"
    end
    return candidate.itemID < item.itemID, "as much of it is carried, and the lower item ID decides"
end

-- Whether carrying `candidate` makes `item` one to sell: it is better, or as good and the one
-- kept of the two. Second: true where it is only as good; third: why it is the one kept then.
local function Outdoes(candidate, item, set)
    if IsBetter(candidate, item) then
        return true, false
    end
    if IsAsGood(candidate, item) then
        local before, why = KeptBefore(candidate, item, set)
        return before, true, why
    end
    return false, false
end

local function SlotKey(bag, slot)
    return bag * 1000 + slot
end

local function LargestFirst(left, right)
    if left.count ~= right.count then
        return left.count > right.count
    end
    if left.bag ~= right.bag then
        return left.bag < right.bag
    end
    return left.slot < right.slot
end

-- Which piles of the carried potions are kept. Per potion: `better`, the pieces of better
-- potions of its family that the toon carries and can drink. With none better every pile is
-- kept: the best potion is never outgrown, however much of it there is, and neither is one the
-- toon cannot drink yet. With a stack (`pieces`) better none is. Between the two its piles are kept,
-- the largest first, until they and the better ones make up that stack. Returns the slot
-- keys of the piles that are not kept.
local function PlanPotions(potions)
    local playerLevel = UnitLevel("player") or 1
    local spare = {}
    for itemID, entry in pairs(potions) do
        local potion = entry.potion
        local better = 0
        if CanUseNow(potion, playerLevel) then
            for otherID, other in pairs(potions) do
                if otherID ~= itemID and other.potion.family == potion.family and
                    CanUseNow(other.potion, playerLevel) and IsBetter(other.potion, potion) then
                    better = better + other.count
                end
            end
        end
        entry.better = better
        table.sort(entry.piles, LargestFirst)
        local kept = 0
        for _, pile in ipairs(entry.piles) do
            pile.kept = better == 0 or better + kept < potion.pieces
            if pile.kept then
                kept = kept + pile.count
            else
                spare[SlotKey(pile.bag, pile.slot)] = true
            end
        end
    end
    return spare
end

-- Per family of carried potions the toon can drink, the one at which the pieces, counted from
-- the best down, reach a stack of it (`pieces`). Every potion of the family below that one has that many
-- better ones above it, carried or not, and none at or above it has: with the piles that are
-- not kept (PlanPotions) the bars are all a verdict depends on, so the two are what the
-- carried signature holds of the potions. Sorted item IDs.
local function PotionBars(potions)
    local playerLevel = UnitLevel("player") or 1
    local families = {}
    for _, entry in pairs(potions) do
        local potion = entry.potion
        if CanUseNow(potion, playerLevel) then
            local list = families[potion.family]
            if not list then
                list = {}
                families[potion.family] = list
            end
            list[#list + 1] = entry
        end
    end

    local bars = {}
    for _, list in pairs(families) do
        table.sort(list, function(a, b)
            if IsBetter(a.potion, b.potion) then
                return true
            elseif IsBetter(b.potion, a.potion) then
                return false
            end
            return a.potion.itemID < b.potion.itemID
        end)
        local pieces = 0
        for _, entry in ipairs(list) do
            pieces = pieces + entry.count
            if pieces >= entry.potion.pieces then
                bars[#bars + 1] = entry.potion.itemID
                break
            end
        end
    end
    table.sort(bars)
    return bars
end

-- The client's pet functions, for a hunter on a client that has them; nil otherwise.
local function PetFoodSource()
    local petInfo = C_PetInfo
    if not (petInfo and petInfo.CanPetEatItem and petInfo.GetPetFoodTypes) then
        return nil
    end
    local _, classFile = UnitClass("player")
    if classFile ~= "HUNTER" then
        return nil
    end
    return petInfo
end

-- A pet that is out and has a diet. Without a diet the client has nothing to answer from, and
-- "eats nothing" would be taken for an answer.
local function PetIsOut(petInfo)
    if not UnitExists("pet") then
        return false
    end
    local diet = petInfo.GetPetFoodTypes()
    return type(diet) == "table" and #diet > 0
end

-- What `first` and, after it, `second` give of the pieces worth carrying: each piece counts
-- for the square of its item level, the higher kind first.
local function PetFoodValue(first, second)
    local taken = math.min(first.count, PET_FOOD_PIECES)
    local value = taken * first.level * first.level
    if second then
        value = value + math.min(second.count, PET_FOOD_PIECES - taken) * second.level * second.level
    end
    return value
end

-- Whether a carried kind is an ingredient this toon would send to another, the pet aside.
-- Asked of the item's own rule, once per kind and only for one that would otherwise be the
-- second kind kept. The first stack seen stands for the kind.
local function IsForAnotherToon(candidate)
    if candidate.forAnotherToon == nil then
        local item = CaerdonItem:CreateFromBagAndSlot(candidate.bag, candidate.slot)
        local petAside = true
        candidate.forAnotherToon = item:GetIngredientStatus(petAside) == "send"
    end
    return candidate.forAnotherToon
end

-- The one or two kinds to keep for the pet out of everything carried that it eats. One kind
-- wins over two that give no more, and a kind to send to another toon is never the second.
local function ChoosePetFood(candidates)
    table.sort(candidates, function(a, b)
        if a.level ~= b.level then
            return a.level > b.level
        elseif a.count ~= b.count then
            return a.count > b.count
        end
        return a.itemID < b.itemID
    end)

    local kept, best = {}, -1
    for i, first in ipairs(candidates) do
        local value = PetFoodValue(first)
        if value > best then
            best, kept = value, { [first.itemID] = true }
        end
        for j = i + 1, #candidates do
            local second = candidates[j]
            value = PetFoodValue(first, second)
            if value > best and not IsForAnotherToon(second) then
                best, kept = value, { [first.itemID] = true, [second.itemID] = true }
            end
        end
    end
    return kept
end

local function BuildCarried()
    local items = {}
    local counts = {}
    local parts = {}
    local seen = {}
    local lastBag = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4

    local petInfo = PetFoodSource()
    local askPet = petInfo ~= nil and PetIsOut(petInfo)
    if askPet then
        petEats = petEats or {}
    end
    local candidates = {}
    local potions = {}
    local subclasses = {}

    for bag = 0, lastBag do
        local slots = C_Container.GetContainerNumSlots(bag) or 0
        for slot = 1, slots do
            local itemID = C_Container.GetContainerItemID(bag, slot)
            local subclass
            if itemID then
                subclass = subclasses[itemID]
                if subclass == nil then
                    subclass = ConsumableSubclass(itemID) or false
                    subclasses[itemID] = subclass
                end
            end
            -- A potion's verdict is its pile's, so every pile of one is noted, with its size.
            -- A bandage's likewise.
            if subclass == POTION_SUBCLASS or subclass == BANDAGE_SUBCLASS then
                local entry = potions[itemID]
                if not entry then
                    local potion = CaerdonFoodDrink:ClassifyPotion(itemID, C_Container.GetContainerItemLink(bag, slot))
                    if potion and potion.family then
                        entry = { potion = potion, count = 0, better = 0, piles = {} }
                        potions[itemID] = entry
                    end
                end
                if entry then
                    local info = C_Container.GetContainerItemInfo(bag, slot)
                    local count = info and tonumber(info.stackCount) or 1
                    count = count > 0 and count or 1
                    entry.count = entry.count + count
                    entry.piles[#entry.piles + 1] = { bag = bag, slot = slot, count = count }
                end
            end
            if itemID and not seen[itemID] then
                seen[itemID] = true
                if subclass == FOOD_DRINK_SUBCLASS then
                    local classification = CaerdonFoodDrink:Classify(itemID, C_Container.GetContainerItemLink(bag, slot))
                    if classification then
                        items[itemID] = classification
                        counts[itemID] = C_Item.GetItemCount(itemID) or 0
                        parts[#parts + 1] = itemID
                    end
                end
                if askPet then
                    petEats[itemID] = petInfo.CanPetEatItem(itemID) and true or false
                end
                if petInfo and petEats and petEats[itemID] then
                    local count = C_Item.GetItemCount(itemID) or 0
                    candidates[#candidates + 1] = {
                        itemID = itemID,
                        count = count > 0 and count or 1,
                        level = math.max(select(4, C_Item.GetItemInfo(itemID)) or 1, 1),
                        bag = bag,
                        slot = slot
                    }
                end
            end
        end
    end

    table.sort(parts)
    local signature = table.concat(parts, ",")

    -- Known only once a pet has answered; until then the level gap decides.
    local petFood
    if petInfo and petEats then
        petFood = { candidates = candidates, kept = ChoosePetFood(candidates) }
        local keptIDs = {}
        for itemID in pairs(petFood.kept) do
            keptIDs[#keptIDs + 1] = itemID
        end
        table.sort(keptIDs)
        signature = signature .. "|pet:" .. table.concat(keptIDs, ",")
    end

    -- Of food as good as each other one is kept, and which one goes by the counts: every
    -- carried food that is kept before another as good and has none kept before it.
    local set = { items = items, counts = counts, petFood = petFood }
    local first = {}
    for itemID, item in pairs(items) do
        local before, behind = false, false
        for otherID, other in pairs(items) do
            if otherID ~= itemID and IsAsGood(other, item) then
                if KeptBefore(other, item, set) then
                    behind = true
                    break
                end
                before = true
            end
        end
        if before and not behind then
            first[#first + 1] = itemID
        end
    end
    if #first > 0 then
        table.sort(first)
        signature = signature .. "|first:" .. table.concat(first, ",")
    end

    local spare = PlanPotions(potions)
    if next(potions) then
        local spareKeys = {}
        for key in pairs(spare) do
            spareKeys[#spareKeys + 1] = key
        end
        table.sort(spareKeys)
        signature = signature .. "|potions:" .. table.concat(PotionBars(potions), ",") ..
            "|spare:" .. table.concat(spareKeys, ",")
    end

    set.signature, set.potions, set.spare = signature, potions, spare
    return set
end

local function GetCarried()
    if not carried then
        carried = BuildCarried()
    end
    return carried
end

function CaerdonFoodDrink:InvalidateCaches()
    carried = nil
    wipe(usableNow)
end

-- Drops what was learned about each food and drink this session as well. Nothing in play
-- calls it: a classification does not change, which is why a refresh keeps it. It is for a
-- test that has to see the addon ask the client everything again (docs/dev-notes.md,
-- Offline Harness).
function CaerdonFoodDrink:ForgetClassifications()
    wipe(classifications)
    wipe(potionClassifications)
    wipe(usableNow)
    carried = nil
    petEats = nil
end

-- For the export: whether the item is of the food and drink class at all, or a potion by its
-- class, and the words a restore line is known by in this client. A food that was not read is
-- one whose tooltip has no line with a number and one of these words; most potions have none.
-- With them what the client says of the toon's mana, which no verdict reads: it is there to
-- show what a toon without mana answers, for a rule about its mana potions that is not written.
function CaerdonFoodDrink:GetDebugState(itemID)
    local words = RestoreWords()
    local _, powerToken = UnitPowerType("player")
    return {
        isFoodDrink = itemID ~= nil and IsFoodDrinkItem(itemID) or false,
        isPotion = itemID ~= nil and IsPotionItem(itemID) or false,
        isBandage = itemID ~= nil and IsBandageItem(itemID) or false,
        healthWords = table.concat(words.health, " / "),
        manaWords = table.concat(words.mana, " / "),
        manaPool = UnitPowerMax("player", Enum.PowerType.Mana),
        powerToken = powerToken,
    }
end

-- The verdict for one item, or nil when it is not food or drink (or not readable yet).
--   isOutdated: mark it sellable
--   reason: why, in words
--   betterItem: the carried item that beats it, when there is one; asGood: true where that
--   one is only as good and kept in its place, with asGoodWhy and both counts (count,
--   betterCount)
--   keptBefore: the carried ones as good that this one is kept in the place of
function CaerdonFoodDrink:GetItemInfo(itemID, itemLink)
    local item = self:Classify(itemID, itemLink)
    if not item then
        return nil
    end

    local info = {
        isOutdated = false,
        kind = item.kind,
        amount = item.amount,
        isBuff = item.isBuff,
        requiredLevel = item.requiredLevel,
        itemLevel = item.itemLevel,
        text = item.text
    }

    local playerLevel = UnitLevel("player") or 1
    if item.kind == "both" then
        info.reason = "restores health and mana; left alone"
        return info
    end
    if item.isCraftingReagent then
        info.reason = "crafting reagent"
        return info
    end
    if item.requiredLevel > playerLevel then
        info.reason = "not usable yet"
        return info
    end

    -- The carried one that is better, or as good and kept in this one's place; and those as
    -- good that this one is kept in the place of.
    local set = GetCarried()
    local better, asGood, why
    for otherID, other in pairs(set.items) do
        if otherID ~= itemID and other.kind == item.kind and other.isBuff == item.isBuff and
            other.requiredLevel <= playerLevel then
            local outdoes, equal, reason = Outdoes(other, item, set)
            if outdoes then
                if not better or Outdoes(other, better, set) then
                    better, asGood, why = other, equal, reason
                end
            elseif IsAsGood(other, item) then
                info.keptBefore = info.keptBefore or {}
                info.keptBefore[#info.keptBefore + 1] = other
            end
        end
    end
    info.count = set.counts[itemID] or 0

    if not better then
        info.reason = info.keptBefore and "nothing better of this kind in the bags, and of those as good this is the one kept" or
            "nothing better of this kind in the bags"
        return info
    end
    info.betterItem = better
    info.betterCount = set.counts[better.itemID] or 0
    info.asGood = asGood
    info.asGoodWhy = asGood and why or nil
    local one = asGood and "one as good carried" or "better one carried"
    local food = asGood and "food as good carried" or "better food carried"

    local _, classFile = UnitClass("player")
    local petFood = set.petFood
    if classFile == "HUNTER" and item.kind == "food" and petFood then
        if petFood.kept[itemID] then
            info.reason = food .. ", but this is kept for the pet"
            return info
        end
        info.isOutdated = true
        info.reason = one .. (petEats[itemID] and ", and the pet has better food" or ", and the pet does not eat it")
        return info
    elseif classFile == "HUNTER" and item.kind == "food" then
        info.hunterLevelGap = HUNTER_FOOD_LEVEL_GAP
        if item.itemLevel >= playerLevel - HUNTER_FOOD_LEVEL_GAP then
            info.reason = string.format("%s, but a hunter's pet still eats this (item level %d, cut-off below %d)",
                food, item.itemLevel, playerLevel - HUNTER_FOOD_LEVEL_GAP)
            return info
        end
    end

    info.isOutdated = true
    info.reason = one
    return info
end

-- The verdict for one potion or bandage, or nil when it is neither a potion that restores
-- health or mana nor a bandage (or not readable yet). bag, slot: where the copy lies, for one
-- in a bag slot; its pile is then what is judged. Without them, and for a slot that is not
-- carried (the bank), the item is.
--   isOutdated: mark it sellable (where ruleOn: its sort's option is switched on)
--   reason: why, in words
--   betterPieces / piecesKept: how many better potions of its kind are carried, and how many
--   of a kind are kept, the best first
--   betterItems: { { potion = classification, count = pieces } }, the best first
--   piles: { { bag, slot, count, kept } } of the item in the bags, the largest first
--   pile: the one of them this copy is, nil for a copy that is none
function CaerdonFoodDrink:GetPotionInfo(itemID, itemLink, bag, slot)
    local item = self:ClassifyPotion(itemID, itemLink)
    if not item then
        return nil
    end

    local info = {
        isOutdated = false,
        kind = item.kind,
        amount = item.amount,
        spellName = item.spellName,
        spellID = item.spellID,
        requiredLevel = item.requiredLevel,
        itemLevel = item.itemLevel,
        text = item.text,
        requiredSkill = item.requiredSkill,
        requiredRank = item.requiredRank,
        piecesKept = item.pieces,
        ruleOn = PileRuleOn(item.kind == "bandage" and BANDAGE_SUBCLASS or POTION_SUBCLASS),
        betterPieces = 0,
        betterItems = {},
        piles = {}
    }

    local playerLevel = UnitLevel("player") or 1
    if item.kind == "both" then
        info.reason = "restores health and mana; left alone"
        return info
    end
    if item.bound then
        info.reason = "binds to the toon (a bandage for one place); left alone, and not counted as a better one"
        return info
    end
    if item.kind == "bandage" and not item.requiredRank then
        info.reason = "asks for no rank of a skill, so nothing says which bandage is the better; left alone"
        return info
    end
    if not item.family then
        info.reason = "its use names no spell, so nothing says which potions are of its kind; left alone"
        return info
    end
    if item.isCraftingReagent then
        info.reason = "crafting reagent"
        return info
    end
    info.usableNow = CanUseNow(item, playerLevel)
    if not info.usableNow then
        info.reason = "not usable yet"
        return info
    end

    local potions = GetCarried().potions
    for otherID, entry in pairs(potions) do
        local other = entry.potion
        if otherID ~= itemID and other.family == item.family and CanUseNow(other, playerLevel) and
            IsBetter(other, item) then
            info.betterPieces = info.betterPieces + entry.count
            info.betterItems[#info.betterItems + 1] = entry
        end
    end
    table.sort(info.betterItems, function(a, b)
        if IsBetter(a.potion, b.potion) then
            return true
        elseif IsBetter(b.potion, a.potion) then
            return false
        end
        return a.potion.itemID < b.potion.itemID
    end)

    local own = potions[itemID]
    if own then
        info.piles = own.piles
        if bag ~= nil and slot ~= nil then
            for _, pile in ipairs(own.piles) do
                if pile.bag == bag and pile.slot == slot then
                    info.pile = pile
                    break
                end
            end
        end
    end

    if info.betterPieces == 0 then
        info.reason = "nothing better of this kind in the bags"
    elseif info.betterPieces >= item.pieces then
        info.isOutdated = true
        info.reason = string.format("%d better of this kind in the bags", info.betterPieces)
    elseif info.pile and not info.pile.kept then
        info.isOutdated = true
        info.reason = string.format("%d better of this kind in the bags, and larger piles of its own make up the %d kept",
            info.betterPieces, item.pieces)
    elseif info.pile then
        info.reason = string.format("%d better of this kind in the bags; this pile is one that makes up the %d kept",
            info.betterPieces, item.pieces)
    else
        info.reason = string.format("%d better of this kind in the bags, and it takes %d", info.betterPieces, item.pieces)
    end
    return info
end

-- For the status cache's key: "|o" for a bag slot whose potion pile is outgrown while other
-- piles of the same potion are kept, nil for any other. Two piles of one potion share a link,
-- and such a pile does not share its verdict with the ones kept.
function CaerdonFoodDrink:PotionPileKeyPart(itemID, bag, slot)
    if not itemID or bag == nil or slot == nil or not PileRuleOn(ConsumableSubclass(itemID)) then
        return nil
    end
    return GetCarried().spare[SlotKey(bag, slot)] and "|o" or nil
end

-- The carried piles of a potion or bandage that are outgrown while other piles of it are
-- kept: { { bag, slot, count } }, the largest first. nil where the item has no such piles:
-- every pile of it is kept, or none is (then the item is outgrown, wherever it lies). They are
-- what such a pile is judged for the auction house on (CaerdonItemMixin:GetAuctionQuantity);
-- the piles that are kept are not for sale.
function CaerdonFoodDrink:GetSparePotionPiles(itemID)
    if not itemID or not PileRuleOn(ConsumableSubclass(itemID)) then
        return nil
    end
    local entry = GetCarried().potions[itemID]
    if not entry then
        return nil
    end
    local spare, kept = {}, false
    for _, pile in ipairs(entry.piles) do
        if pile.kept then
            kept = true
        else
            spare[#spare + 1] = pile
        end
    end
    if not kept or #spare == 0 then
        return nil
    end
    return spare
end

-- Whether the item is one of the kinds kept for a hunter's pet (ChoosePetFood). Raw meat is no
-- food to this module, so the ingredient rule asks before it calls one outgrown or one to
-- send. False where nothing is known of a pet.
function CaerdonFoodDrink:IsKeptForPet(itemID)
    local petFood = GetCarried().petFood
    return petFood ~= nil and petFood.kept[itemID] == true
end

-- What the client says about the hunter's pet and one item, for the export only: no verdict
-- reads it. Asked for any item, since raw meat is a trade good and not food to the rule above.
-- nil for another class and on a client without the pet food functions (retail).
function CaerdonFoodDrink:GetPetFoodDebugState(itemID, itemLink)
    local petInfo = C_PetInfo
    if not (petInfo and petInfo.CanPetEatItem and petInfo.GetPetFoodTypes and petInfo.GetPetHappiness) then
        return nil
    end
    local _, classFile = UnitClass("player")
    if classFile ~= "HUNTER" then
        return nil
    end

    local state = { hasPet = UnitExists("pet") and true or false }
    if state.hasPet then
        state.petName = UnitName("pet")
        state.petLevel = UnitLevel("pet")
    end
    local diet = petInfo.GetPetFoodTypes()
    state.diet = type(diet) == "table" and diet or {}
    state.happiness, state.damagePercentage, state.loyaltyRate = petInfo.GetPetHappiness()
    if itemID then
        state.canEat = petInfo.CanPetEatItem(itemID)
        local link = itemLink or itemID
        state.itemLevel = select(4, C_Item.GetItemInfo(link))
        if petEats then
            state.remembered = petEats[itemID]
        end
    end

    -- What the rule made of the bags: every kind the pet eats, the kept ones marked.
    local petFood = GetCarried().petFood
    state.judged = petFood ~= nil
    if petFood then
        state.pieces = PET_FOOD_PIECES
        state.kept = itemID ~= nil and petFood.kept[itemID] == true
        state.carried = {}
        for _, candidate in ipairs(petFood.candidates) do
            local mark = petFood.kept[candidate.itemID] and "kept: " or
                candidate.forAnotherToon and "one to send to another toon, so not the second kind: " or ""
            state.carried[#state.carried + 1] = string.format("%s%s x%d (item %d, level %d)",
                mark, tostring(C_Item.GetItemNameByID(candidate.itemID)),
                candidate.count, candidate.itemID, candidate.level)
        end
    end
    return state
end

-- Buying or looting a better stack changes the verdict for the stacks already in the bags, and
-- only the slot that changed is redrawn. Refresh everything when the carried set changes. The
-- kinds kept for the pet are part of that set: they change with the counts, and with the pet
-- (another one, or the first one seen this session). So is, per kind of potion, the one below
-- which the potions are outgrown (PotionBars), which changes with the counts too.
local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("BAG_UPDATE_DELAYED")
eventFrame:RegisterUnitEvent("UNIT_PET", "player")
eventFrame:SetScript("OnEvent", function()
    -- The ingredient rule reads the kinds kept for the pet as well (IsKeptForPet).
    local iconConfig = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Icon
    if not (iconConfig and (iconConfig.ShowOutdatedFood or iconConfig.ShowOutgrownPotions or iconConfig.ShowOutgrownBandages or
            iconConfig.ShowOutgrownIngredients or iconConfig.ShowUnusedTradeGoods or
            iconConfig.ShowIngredientsForOtherToons)) then
        return
    end
    local previous = carried
    if not previous then
        -- Nothing was judged since the last refresh, so nothing on screen can be stale.
        return
    end
    local current = BuildCarried()
    if current.signature ~= previous.signature then
        carried = nil
        if CaerdonWardrobe and CaerdonWardrobe.RefreshItems then
            CaerdonWardrobe:RefreshItems("food carried")
        end
    else
        carried = current
    end
end)
