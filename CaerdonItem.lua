local ADDON_NAME, NS = ...
local L = NS.L

CaerdonItem = {}
CaerdonItemMixin = {}

local version, build, date, tocversion = GetBuildInfo()
local isWarWithin = select(4, GetBuildInfo()) >= 110000
local ITEM_CLASS_HOUSING = (Enum.ItemClass and Enum.ItemClass.Housing) or nil

-- Should not be translated - used to provide me with screenshots for debugging.
CaerdonItemType = {
    Empty = "Empty",
    Unknown = "Unknown",
    Unhandled = "Unhandled",
    BattlePet = "Battle Pet",       -- pets that have been caged
    CompanionPet = "Companion Pet", -- unlearned pets
    Conduit = "Conduit",
    Consumable = "Consumable",
    Currency = "Currency",
    Equipment = "Equipment",
    Miscellaneous = "Miscellaneous",
    Mount = "Mount",
    Housing = "Housing",
    Profession = "Profession",
    Recipe = "Recipe",
    Quest = "Quest",
    Toy = "Toy"
}

CaerdonItemBind = {
    None = "None",
    BindOnAccount = "Bind on Account",
    BindOnPickup = "Bind on Pickup",
    BindOnEquip = "Bind on Equip",
    BindOnUse = "Bind on Use",
    QuestItem = "Quest Item",
    Unknown = "Unknown",
    WarboundUntilEquip = "Warbound until Equip"
}

-- A tooltip's binding line that says the item is, or will be, bound to the account. The line
-- carries what it says as a number (`bonding`, Enum.TooltipDataItemBinding), which is read
-- first; the four texts are for a line that has no such field.
local ACCOUNT_BONDING = {}
do
    local bondings = Enum.TooltipDataItemBinding
    if bondings then
        for _, name in ipairs({ "Account", "BnetAccount", "BindToAccount", "BindToBnetAccount" }) do
            if bondings[name] ~= nil then
                ACCOUNT_BONDING[bondings[name]] = true
            end
        end
    end
end
local bindTextTable = {
    [ITEM_ACCOUNTBOUND]        = L["BoA"],
    [ITEM_BNETACCOUNTBOUND]    = L["BoA"],
    [ITEM_BIND_TO_ACCOUNT]     = L["BoA"],
    [ITEM_BIND_TO_BNETACCOUNT] = L["BoA"]
}

-- What a tooltip line says the toon does not meet right now. A requirement line says it as
-- a field (`usable`), the slot line as two (`isValidInvSlot` for the slot on the left,
-- `isValidItemType` for the armor or weapon type on the right); those are read first. Every
-- other line has its colour alone, as has a line of those two types that lacks its field:
-- red is the client's RED_FONT_COLOR.
local RED_HEX = (RED_FONT_COLOR and RED_FONT_COLOR.GenerateHexColor and RED_FONT_COLOR:GenerateHexColor()) or "ffff2020"
local function IsUnmet(field, hex)
    if field ~= nil then
        return field == false
    end
    return hex == RED_HEX
end
-- The client's word that it is met: the field, or a colour that is not red.
local function IsMet(field, hex)
    if field ~= nil then
        return field == true
    end
    return hex ~= nil and hex ~= RED_HEX
end

-- Module-level cache for GetCaerdonStatus results, keyed by itemLink (+ bound state, and what
-- else GetCaerdonStatus adds to the key). An entry is { isReady, mogStatus, bindingStatus,
-- bindingResult, transmogInfo, verdictMark }: the transmog info of a piece of equipment is kept
-- with the verdict made from it, so drawing reads the same table and it is computed once per
-- entry; verdictMark is the small mark the verdict puts on the icon ("sellable" or "auction"
-- on a quest's icon, "quest" on the star or the grey gear of an item that starts a quest).
-- Invalidated by CaerdonItem:InvalidateStatusCache() on transmog/equipment events
local statusCache = {}

-- The statuses that give way to the quest icon in GetCaerdonStatus, beside an empty one.
local QUEST_REPLACES = {
    collected = true, sellable = true, send = true, oldexpansion = true,
    own = true, ownPlus = true, other = true, otherPlus = true, otherNoLoot = true,
    lowSkill = true, lowSkillPlus = true, transform = true, train = true, ingredient = true,
}

-- The rules that make an item one to sell or to send, by the name a verdict carries
-- (bindingResult.spareRule; GetCaerdonStatus, Spare): the status each gives, and why in a few
-- words, as a row that lists such an item says it. A new rule of that kind gets a name here.
local SPARE_RULES = {
    gear = { status = "sellable", text = L["Not an upgrade"] },
    toy = { status = "sellable", text = L["Toy you already have"] },
    junk = { status = "sellable", text = L["Does nothing when worn"] },
    pickedLock = { status = "sellable", text = L["Already picked"] },
    questDone = { status = "sellable", text = L["Its quests are done"] },
    bag = { status = "sellable", text = L["No bigger than your bags"] },
    otherClass = { status = "sellable", text = L["For another class"] },
    recipeKnown = { status = "sellable", text = L["Recipe already known"] },
    recipeSetAside = { status = "sellable", text = L["Profession set aside"] },
    recipeOutOfReach = { status = "sellable", text = L["Profession not learned"] },
    food = { status = "sellable", text = L["Outgrown food or drink"] },
    potion = { status = "sellable", text = L["Outgrown potion"] },
    bandage = { status = "sellable", text = L["Outgrown bandage"] },
    ingredientOutgrown = { status = "sellable", text = L["Outgrown by your recipes"] },
    ingredientUnused = { status = "sellable", text = L["No toon has a use for it"] },
    questForToon = { status = "send", text = L["Another toon still hands it in"] },
    taughtForToon = { status = "send", text = L["Another toon can learn it"] },
    recipeForToon = { status = "send", text = L["Another toon can learn it"] },
    ingredientForToon = { status = "send", text = L["Another toon's recipes take it"] },
    -- The player's own word for the item (CaerdonItemRules), which comes before every rule.
    itemRuleSell = { status = "sellable", text = L["Your rule: sell"] },
    itemRuleMail = { status = "send", text = L["Your item rule: mail it to a toon"] },
    -- No rule that changes a status: a bound piece with a look to learn that would be one to
    -- sell with the look known keeps its star, and the list at a vendor takes it for this
    -- (bindingResult.lookBySale; where a sale teaches the look).
    lookBySale = { text = L["Selling teaches its look"] },
}
-- The statuses of a look to learn.
local LOOK_STATUSES = { own = true, ownPlus = true, other = true, otherPlus = true }

-- A rule's name in words, nil for a name that is none. Second value: the status it gives.
function CaerdonItem:GetSpareRuleText(rule)
    local entry = rule and SPARE_RULES[rule]
    if entry then
        return entry.text, entry.status
    end
    return nil
end

local copySpellCache = {} -- item link -> combine facts of its use spell, see GetCopySpellFacts
local copySpellLoads = {} -- spell ID -> "asked" or "answered": its data was asked for this session
-- spell ID -> true: a kept verdict rests on whether the toon knows this spell (a class book, a
-- rune; LearnableByTeachingLine). Learning one of them is a reason to judge again.
local taughtSpellsJudged = {}
function CaerdonItem:InvalidateStatusCache()
    wipe(statusCache)
    wipe(copySpellCache)
    wipe(taughtSpellsJudged)
end

-- Whether a kept verdict rests on the toon not knowing this spell yet.
function CaerdonItem:IsTaughtSpellJudged(spellID)
    return spellID ~= nil and taughtSpellsJudged[spellID] == true
end

-- Whether the copy of an item in a bag slot is locked (a lockbox that has not been opened).
-- The lock belongs to the copy, so it is read from the slot's own tooltip: the tooltip of the
-- bare link cannot know whether this box has been unlocked. The text is compared on every
-- line, because which line type carries it is not the same in every client build.
-- Returns nil when the slot's tooltip cannot be read yet.
local function IsBagSlotLocked(bag, slot)
    local data = C_TooltipInfo and C_TooltipInfo.GetBagItem(bag, slot)
    if not data or not data.lines then
        return nil
    end
    for _, line in ipairs(data.lines) do
        local text = line.leftText and tostring(line.leftText) or nil
        if text == RETRIEVING_ITEM_INFO then
            return nil
        elseif text == LOCKED then
            return true
        end
    end
    return false
end

-- Locks that are there to be picked and hold nothing: picked, there is nothing left to do with
-- one. By item ID, and not "a lock with no loot": a lockbox wrongly taken for one would be
-- sold with what is in it.
local PRACTICE_LOCKS = {
    [6712] = true, -- Practice Lock (Engineering)
}

-- Whether this is the copy of such a lock in a bag slot and it has been picked. Not while the
-- slot's tooltip cannot be read.
local function IsPickedPracticeLock(item)
    if not PRACTICE_LOCKS[item:GetItemID() or 0] then
        return false
    end
    local itemLocation = item:GetItemLocation()
    if not (itemLocation and itemLocation:IsBagAndSlot()) then
        return false
    end
    return IsBagSlotLocked(itemLocation:GetBagAndSlot()) == false
end

-- The skill's name and the rank of a requirement line, "Requires Cooking (125)": the line
-- read back through the client's own ITEM_MIN_SKILL (NS.FormatPattern). Made at the first
-- skill requirement line, since the locale's strings are there by then. nil for a line that
-- is not of that format.
local skillRequirementMatcher
local function ReadSkillRequirement(lineText)
    if skillRequirementMatcher == nil then
        skillRequirementMatcher = NS.FormatPattern.Compile(ITEM_MIN_SKILL, { anywhere = true }) or false
    end
    if not skillRequirementMatcher then
        return nil
    end
    return skillRequirementMatcher:Match(lineText)
end

-- An "Equip:" line that is a plain stat, not an effect. WoW Forever writes what classic gear
-- gives beyond the primary stats (spell power, attack power, crit, mana per 5 sec) as green
-- "Equip:" lines. It builds them from its own TOOLTIP_ITEM_STAT_* strings and hands them out
-- as type None, while an effect that is a spell (a quiver's attack speed) comes as
-- ItemSpellTriggerOnEquip with a spell ID. A stat is weighed like any other stat (item level,
-- Pawn) and is no reason to keep a piece; an effect is.
--   * A profession's skill bonus (TOOLTIP_ITEM_STAT_SKILL_*, "Increased Fishing +3") is left
--     out on purpose: it stays an effect, since it is what the piece is carried for. A weapon
--     skill's ("Increased Two-Handed Maces +1") is a combat stat, outgrown like a chance to
--     hit, and is named (EQUIP_STAT_WEAPON_SKILLS).
--   * A line is only a stat when it matches one of these strings in full, as the client has
--     it, so a family the list lacks, and a family the client has no string for, stays an
--     effect. Retail has only those against a creature and of healing and damage together,
--     since 12.1.7, in words of its own ("when fighting Beasts"; Forever "against Beasts").
--   * The names are built here, which the static check cannot see: the recorder gets them
--     from CaerdonItem:GetEquipStatStringNames().
local EQUIP_STAT_PREFIX = "TOOLTIP_ITEM_STAT_"
local EQUIP_STAT_FAMILIES = {
    "ATTACK_POWER", "RANGED_ATTACK_POWER", "WEAPON_DAMAGE", "ARMOR_PENETRATION",
    "CRIT_PERCENT", "HIT_PERCENT", "HASTE_PCT", "EXPERTISE_PCT",
    "DEFENSE", "DODGE_PCT", "PARRY_PCT", "BLOCK_CHANCE", "BLOCK_VALUE",
    "HEALTH_REGEN", "MANA_REGEN",
    "SPELL_POWER", "SPELL_DAMAGE", "SPELL_HEALING", "SPELL_PENETRATION",
    "ARCANE_DAMAGE", "FIRE_DAMAGE", "FROST_DAMAGE", "HOLY_DAMAGE", "NATURE_DAMAGE", "SHADOW_DAMAGE",
    "ARCANE_PENETRATION", "FIRE_PENETRATION", "FROST_PENETRATION", "NATURE_PENETRATION", "SHADOW_PENETRATION",
}
-- Attack power and spell damage against one kind of creature: AP_VS_BEAST, SD_VS_UNDEAD.
local EQUIP_STAT_CREATURES = { "BEAST", "DEMON", "DRAGONKIN", "ELEMENTAL", "GIANT", "HUMANOID", "MECHANICAL", "UNDEAD" }
-- The weapon skills, of the client's skill bonuses (the hyphen is the client's). A skill this
-- list lacks stays an effect. Written with "SKILL_": a skill's bare name is a global string
-- of WoW Forever by itself, which the static check would ask about.
local EQUIP_STAT_WEAPON_SKILLS = {
    "SKILL_AXES", "SKILL_BOWS", "SKILL_CROSSBOWS", "SKILL_DAGGERS", "SKILL_DUAL_WIELDING", "SKILL_FIST_WEAPONS",
    "SKILL_GUNS", "SKILL_MACES", "SKILL_POLEARMS", "SKILL_STAVES", "SKILL_SWORDS", "SKILL_THROWN_WEAPONS",
    "SKILL_WANDS", "SKILL_TWO-HANDED_AXES", "SKILL_TWO-HANDED_MACES", "SKILL_TWO-HANDED_SWORDS",
}
-- Healing and damage in one line, each with its own direction.
local EQUIP_STAT_OTHERS = {
    "SPELL_HEALING_INCREASE_DAMAGE_INCREASE", "SPELL_HEALING_INCREASE_DAMAGE_DECREASE",
    "SPELL_HEALING_DECREASE_DAMAGE_INCREASE", "SPELL_HEALING_DECREASE_DAMAGE_DECREASE",
}

local equipStatStringNames
function CaerdonItem:GetEquipStatStringNames()
    if not equipStatStringNames then
        local names = {}
        local function AddFamily(family)
            names[#names + 1] = EQUIP_STAT_PREFIX .. family .. "_INCREASE"
            names[#names + 1] = EQUIP_STAT_PREFIX .. family .. "_DECREASE"
        end
        for _, family in ipairs(EQUIP_STAT_FAMILIES) do
            AddFamily(family)
        end
        for _, creature in ipairs(EQUIP_STAT_CREATURES) do
            AddFamily("AP_VS_" .. creature)
            AddFamily("SD_VS_" .. creature)
        end
        for _, skill in ipairs(EQUIP_STAT_WEAPON_SKILLS) do
            AddFamily(skill)
        end
        for _, name in ipairs(EQUIP_STAT_OTHERS) do
            names[#names + 1] = EQUIP_STAT_PREFIX .. name
        end
        equipStatStringNames = names
    end
    return equipStatStringNames
end

-- "Equip: Improves your chance to hit by %1$.1f%%." is matched as the whole line. A number
-- is matched loosely (digits and separators), since how a locale writes one is not known.
local EQUIP_STAT_OPTIONS = { capture = false, every = "[%d%.,]+" }

local equipStatPatterns
local equipStatLines = {} -- line text -> whether it is a stat line; a tooltip's lines repeat
local function IsEquipStatLine(lineText)
    local isStat = equipStatLines[lineText]
    if isStat == nil then
        if not equipStatPatterns then
            equipStatPatterns = {}
            for _, name in ipairs(CaerdonItem:GetEquipStatStringNames()) do
                local matcher = NS.FormatPattern.Compile(_G[name], EQUIP_STAT_OPTIONS)
                if matcher then
                    equipStatPatterns[#equipStatPatterns + 1] = matcher.pattern
                end
            end
        end
        isStat = false
        for index = 1, #equipStatPatterns do
            if strfind(lineText, equipStatPatterns[index]) then
                isStat = true
                break
            end
        end
        equipStatLines[lineText] = isStat
    end
    return isStat
end

-- Whether an untyped line is an "Equip:" line: it starts with the client's word for one
-- (ITEM_SPELL_TRIGGER_ONEQUIP), or with what one of its stat strings starts with. The two are
-- not the same in every language: the French Forever client has "Equipé :" for the word and
-- writes its stats "Équiper : ..." and "Équipé : ...", the Brazilian one has "Equipado:" and
-- "Equipar: ...". A plain compare, no pattern.
local FULL_WIDTH_COLON = "\239\188\154"
local equipWords
local function IsEquipLine(lineText)
    if not equipWords then
        equipWords = {}
        local seen = {}
        local function Add(word)
            if type(word) == "string" and word ~= "" and not seen[word] then
                seen[word] = true
                equipWords[#equipWords + 1] = word
            end
        end
        Add(ITEM_SPELL_TRIGGER_ONEQUIP)
        for _, name in ipairs(CaerdonItem:GetEquipStatStringNames()) do
            local format = _G[name]
            if type(format) == "string" then
                local _, colonEnd = format:find(":", 1, true)
                local _, wideEnd = format:find(FULL_WIDTH_COLON, 1, true)
                if wideEnd and (not colonEnd or wideEnd < colonEnd) then
                    colonEnd = wideEnd
                end
                local word = colonEnd and format:sub(1, colonEnd)
                -- What stands before the colon is a word only where no argument is in it.
                if word and not word:find("%", 1, true) then
                    Add(word)
                end
            end
        end
    end
    for index = 1, #equipWords do
        local word = equipWords[index]
        if lineText:sub(1, #word) == word then
            return true
        end
    end
    return false
end

-- Reusable table for GetTooltipData output to avoid per-call allocation.
-- Safe because GetTooltipData is only called synchronously within GetCaerdonStatus.
local recycledTooltipData = {}
local function ResetTooltipData(embeddedLink)
    local t = recycledTooltipData
    t.canLearn = false
    t.canCombine = false
    t.hasEquipEffect = false
    t.hasEquipEffectBeyondStats = false
    t.isRelearn = false
    t.bindingStatus = nil
    t.isRetrieving = false
    t.isKnownSpell = false
    t.isLocked = false
    t.hasLockLine = false
    t.isOpenable = false
    t.supercedingSpellNotKnown = false
    t.foundRedRequirements = false
    t.requiredTradeSkillMissingOrUnleveled = false
    t.requiredTradeSkillTooLow = false
    t.raceClassRestricted = false
    t.skillRequirementMet = false
    t.hasSkillRequirement = false
    t.upgradeLevelDisabled = false
    t.teachesSpell = nil
    t.ownClassUnmet = false
    t.ownLevelUnmet = false
    t.ownSkillLine = false
    t.embeddedLink = embeddedLink
    return t
end

local function EnsureProfessionsFrameLoaded()
    local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("Blizzard_Professions"))
        or (IsAddOnLoaded and IsAddOnLoaded("Blizzard_Professions"))
    if (not isLoaded) and ProfessionsFrame_LoadUI then
        ProfessionsFrame_LoadUI()
    end
end

-- An item finds its methods through its metatable: CaerdonItemMixin first, then Blizzard's
-- ItemMixin. Every window makes a new item per button and request, and copying both mixins
-- into each one (CreateFromMixins) was 76 fields a time. The lookup is live: a method added to
-- or replaced on CaerdonItemMixin later (the signal modules' entry points, the counters'
-- wrappers) is there for every item, made before or after. An item's own table holds only
-- its data.
setmetatable(CaerdonItemMixin, { __index = ItemMixin })
local itemMetatable = { __index = CaerdonItemMixin }

local function CreateItem()
    return setmetatable({ customDataLoaded = false }, itemMetatable)
end

--[[static]]
function CaerdonItem:CreateFromItemLink(itemLink, extraData)
    if type(itemLink) ~= "string" then
        error("Usage: CaerdonItem:CreateFromItemLink(itemLinkString)", 2);
    end

    local item = CreateItem()
    item:SetItemLink(itemLink)
    item.extraData = extraData

    return item;
end

--[[static]]
function CaerdonItem:CreateFromItemID(itemIDCheck)
    local itemID = tonumber(itemIDCheck)
    if type(itemID) ~= "number" then
        error("Usage: CaerdonItem:CreateFromItemID(itemID)", 2);
    end

    local item = CreateItem()
    item:SetItemID(itemID)
    return item;
end

--[[static]]
function CaerdonItem:CreateFromItemLocation(itemLocation)
    if type(itemLocation) ~= "table" or type(itemLocation.HasAnyLocation) ~= "function" or not itemLocation:HasAnyLocation() then
        error("Usage: Item:CreateFromItemLocation(notEmptyItemLocation)", 2);
    end
    local item = CreateItem()
    item:SetItemLocation(itemLocation);
    return item;
end

--[[static]]
function CaerdonItem:CreateFromBagAndSlot(bagID, slotIndex)
    if type(bagID) ~= "number" or type(slotIndex) ~= "number" then
        error("Usage: Item:CreateFromBagAndSlot(bagID, slotIndex)", 2);
    end
    local item = CreateItem()
    item:SetItemLocation(ItemLocation:CreateFromBagAndSlot(bagID, slotIndex));
    return item;
end

--[[static]]
function CaerdonItem:CreateFromEquipmentSlot(equipmentSlotIndex)
    if type(equipmentSlotIndex) ~= "number" then
        error("Usage: Item:CreateFromEquipmentSlot(equipmentSlotIndex)", 2);
    end
    local item = CreateItem()
    item:SetItemLocation(ItemLocation:CreateFromEquipmentSlot(equipmentSlotIndex));
    return item;
end

--[[static]]
function CaerdonItem:CreateFromSpeciesInfo(speciesID, level, quality, health, power, speed, customName, petID)
    -- TODO: This is a terrible hack until Blizzard gives me more to work with (mostly for tooltips where I don't have an itemLink).
    if type(speciesID) ~= "number" then
        error(
            "Usage: CaerdonItem:CreateFromSpeciesInfo(speciesID, level, quality, health, power, speed, customName, petID)",
            2);
    end

    local name, _, _, _, _, _, _, _, _, _, _, displayID = C_PetJournal.GetPetInfoBySpeciesID(speciesID);
    local itemLink = format("|cff0070dd|Hbattlepet:%d:%d:%d:%d:%d:%d:%x:%d|h[%s]|h|r", speciesID, level, quality, health,
        power, speed, petID or 0, displayID, customName or name)
    return CaerdonItem:CreateFromItemLink(itemLink)
end

--[[static]]
function CaerdonItem:CreateFromItemGUID(itemGUID)
    if type(itemGUID) ~= "string" then
        error("Usage: CaerdonItem:CreateFromItemGUID(itemGUIDString)", 2);
    end

    local item = CreateItem();
    item:SetItemGUID(itemGUID);
    return item;
end

function CaerdonItemMixin:Clear()
    ItemMixin.Clear(self)
    self.caerdonItemType = nil
    self.caerdonItemData = nil
    self.customDataLoaded = false
end

function CaerdonItemMixin:IsItemDataCached() -- Checks for both item and any custom data
    return self:IsItemCached() and self.customDataLoaded;
end

function CaerdonItemMixin:IsItemCached()
    local isItemCached = true

    if self:GetStaticBackingItem() then
        isItemCached = C_Item.IsItemDataCachedByID(self:GetStaticBackingItem());
    end

    if not isItemCached and not self:IsItemEmpty() then
        if self:HasItemLocation() then
            isItemCached = C_Item.IsItemDataCached(self:GetItemLocation());
        else
            isItemCached = false
        end
    end

    -- print("Item ID: " .. self:GetItemID() .. " IsItemCached: " .. tostring(isItemCached))
    return isItemCached;
end

-- Add a callback to be executed when item data is loaded, if the item data is already loaded then execute it immediately
function CaerdonItemMixin:ContinueOnItemLoad(callbackFunction)
    if type(callbackFunction) ~= "function" then
        error("Usage: ContinueOnLoad(callbackFunction)", 2);
    end

    local function ProcessTheItem()
        -- TODO: Update things and delay callback if needed for tooltip data
        -- Make sure any dependent data is loaded
        local itemData = self:GetItemData()

        -- Allows for override of continue return if additional data needs to get loaded from a specific mixin (i.e. equipment sources)
        if itemData then
            itemData:ContinueOnItemDataLoad(GenerateClosure(function()
                self.customDataLoaded = true
                callbackFunction()
            end))
        else
            self.customDataLoaded = true
            callbackFunction()
        end
    end

    local function FailTheItem()
        self.customDataLoaded = false
        -- TODO: Should I provide an errorCallback in this case?
        if CaerdonWardrobeConfig and CaerdonWardrobeConfig.Debug and CaerdonWardrobeConfig.Debug.Enabled then print("ITEM LOAD FAILED: " .. self:GetItemID()) end
        callbackFunction()
    end

    if not self:IsItemCached() then
        if not self:IsItemEmpty() then
            CaerdonItemEventListener:AddCallback(self:GetItemID(), GenerateClosure(ProcessTheItem), FailTheItem)
        elseif self:GetCaerdonItemType() == CaerdonItemType.Quest then
            local linkType, linkOptions, name = LinkUtil.ExtractLink(self:GetItemLink());
            local questID = tonumber(strsplit(":", linkOptions), 10)
            -- If quest data is already cached, process directly. AddCallback calls
            -- RequestLoadQuestByID which fires QUEST_DATA_LOAD_RESULT synchronously
            -- for cached quests, running Blizzard's own QuestEventListener callbacks
            -- under addon taint.
            if HaveQuestData and HaveQuestData(questID) then
                ProcessTheItem()
            else
                CaerdonQuestEventListener:AddCallback(questID, GenerateClosure(ProcessTheItem), FailTheItem)
            end
        else
            -- Item is empty and not cached - nothing to load, just call callback
            self.customDataLoaded = true
            callbackFunction()
        end
    else
        ProcessTheItem()
    end
end

-- Same as ContinueOnItemLoad, except it returns a function that when called will cancel the continue
function CaerdonItemMixin:ContinueWithCancelOnItemLoad(callbackFunction)
    if type(callbackFunction) ~= "function" then
        error("Usage: ContinueWithCancelOnItemLoad(callbackFunction)", 2);
    end

    -- Callers (Blizzard's ContinuableContainer in particular) expect exactly one
    -- completion per registration. CaerdonEquipmentMixin:LoadSources deliberately
    -- reports completion immediately and then again once its source items arrive
    -- (see the `#waitingForItems` note in CLAUDE.md). Collapse that into a single
    -- call: a late duplicate decrements a container that has already fired and
    -- cleared its state, which crashes in ContinuableContainer:CheckIfSatisfied.
    -- This shows up readily on a fresh client cache such as a new WoW Forever install.
    local originalCallback = callbackFunction
    local completed = false
    callbackFunction = function(...)
        if completed then
            return
        end
        completed = true
        return originalCallback(...)
    end

    if not self:IsItemEmpty() then
        -- If WoW item data is already cached, process directly instead of going
        -- through the event listener. AddCancelableCallback calls
        -- RequestLoadItemDataByID which can fire ITEM_DATA_LOAD_RESULT
        -- synchronously for cached items, tainting Blizzard's event handlers.
        if self:IsItemCached() then
            local itemDataCancel
            local itemData = self:GetItemData()
            if itemData then
                itemDataCancel = itemData:ContinueWithCancelOnItemDataLoad(function()
                    self.customDataLoaded = true
                    callbackFunction()
                end)
            else
                self.customDataLoaded = true
                callbackFunction()
            end
            return function()
                if type(itemDataCancel) == "function" then
                    itemDataCancel()
                end
            end
        end

        local itemDataCancel
        local itemCancel = CaerdonItemEventListener:AddCancelableCallback(self:GetItemID(), function()
            -- TODO: Update things and delay callback if needed for tooltip data
            local itemData = self:GetItemData()
            if itemData then
                itemDataCancel = itemData:ContinueWithCancelOnItemDataLoad(function()
                    self.customDataLoaded = true
                    callbackFunction()
                end)
            else
                self.customDataLoaded = true
                callbackFunction()
            end
        end, function()
            self.customDataLoaded = false
            -- TODO: Should I provide an errorCallback in this case?
            if CaerdonWardrobeConfig and CaerdonWardrobeConfig.Debug and CaerdonWardrobeConfig.Debug.Enabled then print("ITEM LOAD FAILED: " .. self:GetItemID()) end
            callbackFunction()
        end);

        return function()
            if type(itemDataCancel) == "function" then
                itemDataCancel()
            end

            itemCancel()
        end;
    elseif self:GetCaerdonItemType() == CaerdonItemType.Quest then
        local linkType, linkOptions, name = LinkUtil.ExtractLink(self:GetItemLink());
        local questID = tonumber(strsplit(":", linkOptions), 10);

        -- Same as the item path above: skip the listener when quest data is already
        -- cached so RequestLoadQuestByID doesn't fire QUEST_DATA_LOAD_RESULT
        -- synchronously under addon taint.
        if HaveQuestData and HaveQuestData(questID) then
            local itemDataCancel
            local itemData = self:GetItemData()
            if itemData then
                itemDataCancel = itemData:ContinueWithCancelOnItemDataLoad(function()
                    self.customDataLoaded = true
                    callbackFunction()
                end)
            else
                self.customDataLoaded = true
                callbackFunction()
            end
            return function()
                if type(itemDataCancel) == "function" then
                    itemDataCancel()
                end
            end
        end

        local itemDataCancel
        local itemCancel = CaerdonQuestEventListener:AddCancelableCallback(questID, function()
            -- TODO: Update things and delay callback if needed for tooltip data
            local itemData = self:GetItemData()
            if itemData then
                itemDataCancel = itemData:ContinueWithCancelOnItemDataLoad(function()
                    self.customDataLoaded = true
                    callbackFunction()
                end)
            else
                self.customDataLoaded = true
                callbackFunction()
            end
        end, function()
            self.customDataLoaded = false
            -- TODO: Should I provide an errorCallback in this case?
            if CaerdonWardrobeConfig and CaerdonWardrobeConfig.Debug and CaerdonWardrobeConfig.Debug.Enabled then print("QUEST ITEM LOAD FAILED: " .. self:GetItemID()) end
            callbackFunction()
        end);

        return function()
            if type(itemDataCancel) == "function" then
                itemDataCancel()
            end

            itemCancel()
        end;
    else
        self.customDataLoaded = true
        callbackFunction()
        return function() end
    end
end

function CaerdonItemMixin:SetItemLink(itemLink)
    ItemMixin.SetItemLink(self, itemLink)
    self.cachedTeleportUse = nil
    self.cachedIsRecraftable = nil
end

function CaerdonItemMixin:SetItemID(itemID)
    -- Used for embedded item tooltip rewards
    ItemMixin.SetItemID(self, itemID)
    self.cachedTeleportUse = nil
    self.cachedIsRecraftable = nil
end

function CaerdonItemMixin:SetItemLocation(itemLocation)
    ItemMixin.SetItemLocation(self, itemLocation)
    self.cachedTeleportUse = nil
    self.cachedIsRecraftable = nil
end

-- local itemID, itemType, itemSubType, itemEquipLoc, icon, itemTypeID, itemSubClassID = C_Item.GetItemInfoInstant(self:GetStaticBackingItem())

-- TODO: Find lint rule - always need parens around select to reduce to single value
function CaerdonItemMixin:GetItemType()
    if not self:IsItemEmpty() then
        return (select(2, C_Item.GetItemInfoInstant(self:GetItemID())))
    end
end

function CaerdonItemMixin:GetItemSubType()
    if not self:IsItemEmpty() then
        return (select(3, C_Item.GetItemInfoInstant(self:GetItemID())))
    end
end

function CaerdonItemMixin:GetEquipLocation()
    if not self:IsItemEmpty() then
        local equipLocation = (select(4, C_Item.GetItemInfoInstant(self:GetItemID())))
        if equipLocation == "" then
            return nil
        end
        return equipLocation
    end

    return nil
end

function CaerdonItemMixin:GetItemTypeID()
    if not self:IsItemEmpty() then
        return (select(6, C_Item.GetItemInfoInstant(self:GetItemID())))
    end
end

function CaerdonItemMixin:GetItemSubTypeID()
    if not self:IsItemEmpty() then
        return (select(7, C_Item.GetItemInfoInstant(self:GetItemID())))
    end
end

function CaerdonItemMixin:GetHasUse() -- requires item data to be loaded
    if not self:IsItemEmpty() then
        local spellName, spellID = C_Item.GetItemSpell(self:GetItemID())
        return spellID ~= nil
    end
end

local teleportKeywords = {
    string.lower(L["teleport"]),
    string.lower(L["portal"]),
    string.lower(L["waygate"]),
    string.lower(L["waystone"]),
    string.lower(L["gateway"])
}

local function MatchesTeleportKeyword(text)
    if not text or text == "" then
        return false
    end

    local lowerText = string.lower(text)
    for _, keyword in ipairs(teleportKeywords) do
        if keyword ~= "" and string.find(lowerText, keyword, 1, true) then
            return true
        end
    end

    return false
end

-- The item's use has to be aimed at an enemy: the client's own answer, the one it takes to
-- colour an action button out of range. Such a use is a combat effect (Torch of Holy Flame
-- 7344, "Decrease the armor of target by 50"), while what is fun or special about an item is
-- mostly cast on oneself, on a friend or on nothing at all.
function CaerdonItemMixin:HasHostileUse() -- requires item data to be loaded
    if self:IsItemEmpty() or not self:GetHasUse() then
        return false
    end
    return C_Item.IsHarmfulItem(self:GetItemID()) == true
end

-- The item binds as a quest's item does: the client's own word (the item info's bind type; the
-- tooltip's "Quest Item" line and the quest border of Blizzard's bags say the same). Its class
-- may still be Armor or Weapon where the quest's tool is held or worn (Torch of Retribution
-- 10515, a two-handed "weapon" of item level 1 that is used on the Sentry Braziers), so the
-- class alone does not tell a quest's piece from gear.
function CaerdonItemMixin:IsQuestBound() -- requires item data to be loaded
    return not self:IsItemEmpty() and self:GetBinding() == CaerdonItemBind.QuestItem
end

-- The spell of an effect the item's tooltip does not show, or nil. The client names a spell
-- for an item whatever its tooltip says (C_Item.GetFirstTriggeredSpellForItem); one that is
-- not the item's use and that no line of the tooltip carries is an effect the player cannot
-- read off the piece: the Argent Dawn Commission 12846 lets its wearer loot Scourgestones and
-- says nothing of it. A line the client writes for a spell has the spell's ID.
-- linkTooltip: the tooltip of the item's link where the caller has it (the status has).
function CaerdonItemMixin:GetUnshownSpellID(linkTooltip) -- requires item data to be loaded
    if self:IsItemEmpty() then
        return nil
    end
    local itemID, quality = self:GetItemID(), self:GetItemQuality()
    if not itemID or not quality then
        return nil
    end
    -- Both clients have the function. A recording from before the addon asked it does not,
    -- and is replayed as a client that says nothing.
    local ask = C_Item.GetFirstTriggeredSpellForItem
    local spellID = ask and ask(itemID, quality) or nil
    if not spellID then
        return nil
    end
    local _, useSpellID = C_Item.GetItemSpell(itemID)
    if spellID == useSpellID then
        return nil
    end
    local data = linkTooltip or self:GetLinkTooltip(self:GetItemLink())
    if type(data) ~= "table" or type(data.lines) ~= "table" then
        -- Without its tooltip nothing says the spell is not on it.
        return nil
    end
    for _, line in ipairs(data.lines) do
        local lineSpellID = line.spellID
        if lineSpellID ~= nil and not issecretvalue(lineSpellID) and lineSpellID == spellID then
            return nil
        end
    end
    return spellID
end

function CaerdonItemMixin:HasTeleportUse()
    if self.cachedTeleportUse ~= nil then
        return self.cachedTeleportUse
    end

    self.cachedTeleportUse = false
    if not self:GetHasUse() or self:IsItemEmpty() then
        return false
    end

    local spellName, spellID = C_Item.GetItemSpell(self:GetItemID())
    if MatchesTeleportKeyword(spellName) then
        self.cachedTeleportUse = true
        return true
    end

    if spellID then
        local description = C_Spell and C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(spellID)
        if MatchesTeleportKeyword(description) then
            self.cachedTeleportUse = true
        end
    end

    return self.cachedTeleportUse
end

function CaerdonItemMixin:IsRecraftable()
    if self.cachedIsRecraftable ~= nil then
        return self.cachedIsRecraftable
    end

    self.cachedIsRecraftable = false

    if not (C_TradeSkillUI and C_TradeSkillUI.GetOriginalCraftRecipeID) then
        return false
    end

    EnsureProfessionsFrameLoaded()

    local itemLocation = self:GetItemLocation()
    if not (itemLocation and itemLocation:IsValid() and C_Item and C_Item.DoesItemExist(itemLocation)) then
        return false
    end

    local itemGUID = C_Item.GetItemGUID and C_Item.GetItemGUID(itemLocation)
    if not itemGUID then
        return false
    end

    local recipeID = select(1, C_TradeSkillUI.GetOriginalCraftRecipeID(itemGUID))
    if recipeID then
        self.cachedIsRecraftable = true
        return true
    end

    return false
end

-- local itemName, itemLinkInfo, itemRarity, itemLevel, itemMinLevel, itemType, itemSubType, itemStackCount,
-- itemEquipLoc, iconFileDataID, itemSellPrice, itemTypeID, itemSubTypeID, bindType, expacID, itemSetID,
-- isCraftingReagent = C_Item.GetItemInfo(self:GetItemLink())
function CaerdonItemMixin:GetMinLevel() -- requires item data to be loaded
    if not self:IsItemEmpty() then
        return (select(5, C_Item.GetItemInfo(self:GetItemLink())))
    end
end

function CaerdonItemMixin:GetBinding() -- requires item data to be loaded
    local caerdonType = self:GetCaerdonItemType()
    local binding = CaerdonItemBind.Unknown

    if not self:IsItemEmpty() then
        local bindType = (select(14, C_Item.GetItemInfo(self:GetItemLink())))
        if bindType == 0 then
            binding = CaerdonItemBind.None
        elseif bindType == 1 then        -- BoP
            binding = CaerdonItemBind.BindOnPickup
        elseif bindType == 2 then        -- BoE
            local isWarboundUntilEquip = C_Item.IsItemBindToAccountUntilEquip(self:GetItemLink())
            if isWarboundUntilEquip then -- WuE
                if caerdonType == CaerdonItemType.Currency then
                    binding = CaerdonItemBind.None
                else
                    binding = CaerdonItemBind.WarboundUntilEquip
                end
            else
                binding = CaerdonItemBind.BindOnEquip
            end
        elseif bindType == 3 then -- BoU
            binding = CaerdonItemBind.BindOnUse
        elseif bindType == 4 then -- Quest
            binding = CaerdonItemBind.QuestItem
        elseif bindType == 7 then -- Enum.ItemBind.ToWoWAccount
            binding = CaerdonItemBind.BindOnAccount
        elseif bindType == 8 then -- BoA, apparently
            -- TODO: This was working... and then seemingly not... keep an eye out.
            binding = CaerdonItemBind.BindOnAccount
        elseif bindType == 9 then -- WuE
            binding = CaerdonItemBind.WarboundUntilEquip
        elseif bindType ~= nil then
            print("Caerdon: " .. self:GetItemLink() .. ": Please report - Unknown binding type " .. tostring(bindType))
        end
    else
        binding = CaerdonItemBind.None
    end

    return binding
end

function CaerdonItemMixin:HasItemLocationBankOrBags()
    local itemLocation = self:GetItemLocation()
    if itemLocation and itemLocation:IsBagAndSlot() then
        return true
    else
        return false
    end
end

function CaerdonItemMixin:IsSoulbound()
    if self:IsItemInPlayersControl() then
        return C_Item.IsBound(self:GetItemLocation())
    else
        return false
    end
end

function CaerdonItemMixin:GetExpansionID() -- requires item data to be loaded
    if not self:IsItemEmpty() then
        return (select(15, C_Item.GetItemInfo(self:GetItemLink())))
    end
end

function CaerdonItemMixin:GetSetID()
    if not self:IsItemEmpty() then
        return (select(16, C_Item.GetItemInfo(self:GetItemLink())))
    end
end

function CaerdonItemMixin:GetIsCraftingReagent() -- requires item data to be loaded
    if not self:IsItemEmpty() then
        return (select(17, C_Item.GetItemInfo(self:GetItemLink())))
    else
        return false
    end
end

local function IsUnhandledType(typeID, subTypeID)
    return typeID == Enum.ItemClass.Container or
        typeID == Enum.ItemClass.Gem or
        typeID == Enum.ItemClass.Reagent or
        typeID == Enum.ItemClass.Projectile or
        typeID == Enum.ItemClass.Tradegoods or
        typeID == Enum.ItemClass.ItemEnhancement or
        typeID == Enum.ItemClass.Quiver or
        typeID == Enum.ItemClass.Key or
        typeID == Enum.ItemClass.Glyph or
        typeID == Enum.ItemClass.WoWToken or
        typeID == nil
end

function CaerdonItemMixin:GetCaerdonItemType()
    local itemLink = self:GetItemLink()
    if not itemLink then
        return CaerdonItemType.Empty
    end

    -- TODO: Keep an eye on this - caching type now that I'm handling ItemLocation may not be a good idea
    -- if I want to support swapping the item out
    if not self.caerdonItemType then
        local caerdonType = CaerdonItemType.Unknown
        local tempLink = itemLink:gsub(" |A:.*|a]", "]") -- TODO: Temp hack to remove quality from link that breaks ExtractLink

        local linkType, linkOptions, displayText = LinkUtil.ExtractLink(tempLink)
        local typeID = self:GetItemTypeID()
        local subTypeID = self:GetItemSubTypeID()

        local toylink = typeID and C_ToyBox.GetToyLink(self:GetItemID())
        local isConduit = C_Soulbinds.IsItemConduitByItemInfo(itemLink)

        if toylink then
            caerdonType = CaerdonItemType.Toy
        elseif isConduit then
            caerdonType = CaerdonItemType.Conduit
        elseif linkType == "battlepet" then
            caerdonType = CaerdonItemType.BattlePet
        elseif linkType == "quest" then
            caerdonType = CaerdonItemType.Quest
        elseif linkType == "currency" then
            caerdonType = CaerdonItemType.Currency
        elseif linkType == "mount" then
            caerdonType = CaerdonItemType.Mount
        elseif linkType == "item" or linkType == nil then -- Assuming item if we don't have a linkType
            -- TODO: Switching to just checking type for equipment
            -- instead of using GetEquipLocation (since containers are equippable)
            -- Keep an eye on this
            if IsUnhandledType(typeID, subTypeID) then
                caerdonType = CaerdonItemType.Unhandled
            elseif typeID == Enum.ItemClass.Armor or typeID == Enum.ItemClass.Weapon then
                caerdonType = CaerdonItemType.Equipment
            elseif typeID == Enum.ItemClass.Battlepet then
                caerdonType = CaerdonItemType.BattlePet
            elseif typeID == Enum.ItemClass.Consumable then
                -- Some recipes (e.g. Engineering schematics) have itemClassID=0
                -- (Consumable) instead of 9 (Recipe). Detect them by name prefix.
                local itemName = self:GetItemName()
                if itemName and (
                    strmatch(itemName, "^Recipe: ") or
                    strmatch(itemName, "^Schematic: ") or
                    strmatch(itemName, "^Design: ") or
                    strmatch(itemName, "^Plans: ") or
                    strmatch(itemName, "^Pattern: ") or
                    strmatch(itemName, "^Technique: ") or
                    strmatch(itemName, "^Formula: ")
                ) then
                    caerdonType = CaerdonItemType.Recipe
                else
                    caerdonType = CaerdonItemType.Consumable
                end
            elseif typeID == Enum.ItemClass.Miscellaneous then
                if subTypeID == Enum.ItemMiscellaneousSubclass.CompanionPet then
                    local name, icon, petType, creatureID, sourceText, description, isWild, canBattle, isTradeable, isUnique, isObtainable, displayID, speciesID =
                        C_PetJournal.GetPetInfoByItemID(self:GetItemID());
                    if creatureID and displayID then
                        caerdonType = CaerdonItemType.CompanionPet
                    else
                        caerdonType = CaerdonItemType.Unhandled
                    end
                elseif subTypeID == Enum.ItemMiscellaneousSubclass.Mount or subTypeID == Enum.ItemMiscellaneousSubclass.MountEquipment then
                    caerdonType = CaerdonItemType.Mount
                elseif subTypeID == Enum.ItemMiscellaneousSubclass.Other then
                    caerdonType = CaerdonItemType.Miscellaneous
                else
                    caerdonType = CaerdonItemType.Unhandled
                end
            elseif typeID == Enum.ItemClass.Questitem then
                caerdonType = CaerdonItemType.Quest
            elseif typeID == Enum.ItemClass.Recipe then
                caerdonType = CaerdonItemType.Recipe
            elseif typeID == Enum.ItemClass.Profession then
                caerdonType = CaerdonItemType.Profession
            elseif ITEM_CLASS_HOUSING and typeID == ITEM_CLASS_HOUSING then
                caerdonType = CaerdonItemType.Housing
            else
                print("Caerdon: Unknown item type " ..
                    tostring(typeID) .. ", " .. tostring(linkType) .. " (unknown): " .. itemLink)
            end
        elseif linkType == "achievement" then
            caerdonType = CaerdonItemType.Unhandled
        elseif linkType == "journal" then
            caerdonType = CaerdonItemType.Unhandled
        elseif linkType == "keystone" then
            caerdonType = CaerdonItemType.Unhandled
        elseif linkType == "spell" then
            caerdonType = CaerdonItemType.Unhandled
        else
            print("Caerdon: Unknown type " ..
                tostring(typeID) .. ", " .. tostring(linkType) .. " (unknown): " .. itemLink)
        end

        self.caerdonItemType = caerdonType
    end

    return self.caerdonItemType
end

-- The item a caged battle pet is while it is not a battle pet link (in the mail, in a guild
-- bank): one item for every pet, so its link says nothing about the pet and its tooltip has to
-- come from the place it lies in. Known by its ID, which is the same in every language (it
-- was known by its English name); the name is asked only of an item that has no ID.
local PET_CAGE_ITEM_ID = 82800
local function IsPetCage(item)
    local itemID = item:GetItemID()
    if itemID then
        return itemID == PET_CAGE_ITEM_ID
    end
    return item:GetItemName() == L["Pet Cage"]
end

function CaerdonItemMixin:GetTooltipData(data)
    if not data then
        data = C_TooltipInfo and C_TooltipInfo.GetHyperlink(self:GetItemLink()) or nil
    end

    if not data then return ResetTooltipData(nil) end

    -- tooltipData is recycled to avoid per-call allocation
    local tooltipData = ResetTooltipData(data.hyperlink)

    -- TODO: Hack to handle Pet Cage - need to move down into BattlePetMixin and get CaerdonItem to handle it upfront if needed.
    local isBattlePet = self:GetCaerdonItemType() == CaerdonItemType.BattlePet
    if isBattlePet then
        if data.battlePetSpeciesID then
            -- local item = CaerdonItem:CreateFromSpeciesInfo(data.battlePetSpeciesID, data.battlePetLevel, data.battlePetBreedQuality, data.battlePetMaxHealth, data.battlePetPower, data.battlePetSpeed, data.battlePetName, battlePetID)
            local numCollected = C_PetJournal.GetNumCollectedInfo(data.battlePetSpeciesID)
            if numCollected == 0 then
                tooltipData.canLearn = true
            end
        end
    end

    local itemSpellName, itemSpellID = C_Item.GetItemSpell(self:GetItemLink())
    local isStudyItem = itemSpellName ==
        L
        ["Studying"] -- A bunch of these so working off name for now: itemSpellID == 450824 or itemSpellID == 462909 --Spell: "Studying"
    local isRecipe = self:GetCaerdonItemType() == CaerdonItemType.Recipe
    local isMiscellaneousStudy = self:GetCaerdonItemType() == CaerdonItemType.Miscellaneous and isStudyItem
    for lineIndex, line in ipairs(data.lines or {}) do
        local lineText = line.leftText and tostring(line.leftText) or nil

        -- The client has no tooltip for the item yet. Asked of every line, before anything is read
        -- from one: the line's type is not the same in every build (an ErrorLine in retail 12.1.5,
        -- which the text checks below never see), and it is red, which would read as a requirement
        -- the toon does not meet.
        if lineText == RETRIEVING_ITEM_INFO then
            tooltipData.isRetrieving = true
            break
        end

        -- A recipe's rank that the toon cannot learn before the one below it. Asked of every
        -- line for the same reason: an ErrorLine in retail 12.1.5, which the text checks below
        -- never see, so the recipe had the star.
        if lineText == TOOLTIP_SUPERCEDING_SPELL_NOT_KNOWN then
            tooltipData.supercedingSpellNotKnown = true
        end

        -- What the item itself teaches ("Use: Teaches you ...", with the spell). A tooltip
        -- holds the lines of an item it makes before its own, so what stood above this line
        -- was the made item's and what follows is the item's own: its class, its level, the
        -- skill it asks for. With several such lines the last is the item's.
        if line.type == Enum.TooltipDataLineType.ItemSpellTriggerLearn and line.type ~= nil then
            local taught = line.spellID
            tooltipData.teachesSpell = (not issecretvalue(taught) and type(taught) == "number") and taught or true
            tooltipData.ownClassUnmet, tooltipData.ownLevelUnmet, tooltipData.ownSkillLine = false, false, false
        end

        -- A line that says the toon does not meet something right now: level, class, skill,
        -- reputation, "Already known" (UsageRequirement, by its field), the slot or the armor /
        -- weapon proficiency (the EquipSlot line, by its fields: "Wrist | Mail" on a hunter below
        -- 40 on WoW Forever is the right column), and red text on any other line, which has no
        -- field ("Locked", a tool's line). Asked of every line and both columns here, not inside
        -- the type-filtered branch below, which most of those lines never reach.
        -- TODO: Provide option to show stars on BoE recipes that aren't for current toon
        local leftHex = line.leftColor and line.leftColor.GenerateHexColor and line.leftColor:GenerateHexColor()
        local rightHex = line.rightColor and line.rightColor.GenerateHexColor and line.rightColor:GenerateHexColor()
        local leftUnmet, rightUnmet
        if line.type == Enum.TooltipDataLineType.UsageRequirement then
            leftUnmet, rightUnmet = IsUnmet(line.usable, leftHex), rightHex == RED_HEX
        elseif line.type == Enum.TooltipDataLineType.EquipSlot then
            leftUnmet, rightUnmet = IsUnmet(line.isValidInvSlot, leftHex), IsUnmet(line.isValidItemType, rightHex)
        else
            leftUnmet, rightUnmet = leftHex == RED_HEX, rightHex == RED_HEX
        end
        if leftUnmet or rightUnmet then
            tooltipData.foundRedRequirements = true
        end
        -- The lock's line, whatever its type (an ErrorLine for a toon that cannot pick it).
        if lineText == LOCKED then
            tooltipData.hasLockLine = true
        end
        -- Since 12.0 the "Use:" / "Equip:" / "Use: Teaches you" lines carry their own
        -- types instead of None, so they must be included here or the text checks
        -- below (equip effects, re-learn, reputation, customization unlocks) never run.
        -- The ItemSpellTrigger* enum entries are nil on 11.x clients, which is harmless.
        if line.type == Enum.TooltipDataLineType.None or
            line.type == Enum.TooltipDataLineType.ItemEnchantmentPermanent or
            line.type == Enum.TooltipDataLineType.ItemBinding or
            line.type == Enum.TooltipDataLineType.ItemSpellTriggerLearn or
            line.type == Enum.TooltipDataLineType.ItemSpellTriggerOnUse or
            line.type == Enum.TooltipDataLineType.ItemSpellTriggerOnEquip then
            if line.type == Enum.TooltipDataLineType.ItemSpellTriggerOnEquip then
                tooltipData.hasEquipEffect = true
                tooltipData.hasEquipEffectBeyondStats = true
            end

            if lineText then
                -- An "Equip:" line the client does not type: a plain stat on WoW Forever (see
                -- IsEquipStatLine), a skill bonus, retail's PVP floor. Only an untyped line is
                -- read by its text, and only where it starts with the client's word for it
                -- (IsEquipLine).
                if line.type == Enum.TooltipDataLineType.None and IsEquipLine(lineText) then
                    tooltipData.hasEquipEffect = true
                    if not IsEquipStatLine(lineText) then
                        tooltipData.hasEquipEffectBeyondStats = true
                    end
                end

                -- NOTE: I had removed the check for isRecipe for some reason... but then things like Reaves would get flagged as canLearn.
                -- Keep an eye out and figure out what to do if needed
                if isRecipe or isMiscellaneousStudy then
                    -- TODO: Don't like matching this hard-coded string but not sure how else
                    -- to prevent the expensive books from showing as learnable when I don't
                    -- know how to tell if they have recipes you need.
                    if strmatch(lineText, L["Use: Re%-learn .*"]) then
                        tooltipData.isRelearn = true
                    end

                    -- TODO: Not tagging a few items like this - GetItemSpell returns nil
                    -- if self:GetItemID() == 224423 then
                    -- 	DevTools_Dump(data)
                    -- end

                    if data.hyperlink and C_Item.GetItemInfoInstant(data.hyperlink) ~= self:GetItemID() then -- Skip self-referential items for now
                        local spellName, spellID = C_Item.GetItemSpell(data.hyperlink)
                        if spellID then
                            -- local isUsable = C_Spell.IsSpellUsable(spellID)
                            -- print(tostring(spellName) .. tostring(spellID) .. self:GetItemLink())
                            local recipeInfo = C_TradeSkillUI.GetRecipeInfo(spellID)
                            if not recipeInfo then
                                -- The client knows no recipe for this spell: nothing to add here.
                            elseif recipeInfo.learned then
                                tooltipData.canLearn = false
                                -- print(self:GetItemLink() .. " already learned")
                            else
                                -- Also verify the player has the required profession - old recipes
                                -- may lack a RestrictedSkill tooltip line so the profession check
                                -- in that handler never fires.
                                tooltipData.canLearn = C_TradeSkillUI.IsRecipeProfessionLearned(recipeInfo.recipeID)
                                -- print("Can learn " .. self:GetItemLink() .. " creates " .. data.hyperlink)
                            end
                            -- TODO: Likely don't need this now that profession data load is handled upfront.
                            -- else
                            -- 	-- TODO: Assume it's learnable for the moment since some items don't give the data
                            -- 	tooltipData.canLearn = true
                        end
                    else
                        -- No related item so do checks on known learnables
                        if strmatch(lineText, L["Use: Study to increase your .*"]) then -- reward from Artisans
                            -- TODO: Could validate profession in lineText but I think you only receive these items if you have the profession
                            tooltipData.canLearn = true
                        end
                    end
                end

                -- TODO: Keeping for a bit but I have this handled at my overrides at the end that check usable spells from items
                -- if (self:GetCaerdonItemType() == CaerdonItemType.Consumable or self:GetCaerdonItemType() == CaerdonItemType.Quest) and self:HasItemLocation() then
                -- 	local location = self:GetItemLocation()
                -- 	local maxStackCount = C_Item.GetItemMaxStackSize(location)
                -- 	local currentStackCount = C_Item.GetStackCount(location)

                -- 	local combineCount = tonumber((strmatch(lineText, L["Use: Combine (%d+)"]) or 0))
                -- 	if combineCount > 1 then
                -- 		tooltipData.canCombine = true
                -- 		if combineCount <= currentStackCount then
                -- 			tooltipData.readyToCombine = true
                -- 		end
                -- 	end
                -- end

                if not tooltipData.bindingStatus then
                    if line.bonding ~= nil then
                        if ACCOUNT_BONDING[line.bonding] then
                            tooltipData.bindingStatus = L["BoA"]
                        end
                    else
                        tooltipData.bindingStatus = bindTextTable[lineText]
                    end
                end

                if strmatch(lineText, L["Use: .* ([%d,]+) reputation"]) then
                    if CaerdonWardrobeConfig.Binding.ShowBoARepItems then
                        tooltipData.canLearn = true
                    end
                elseif strmatch(lineText, L["Use: Marks your map with the location"]) then
                    tooltipData.canLearn = true
                elseif strmatch(lineText, L["Use: Unlocks this customization"]) then
                    tooltipData.canLearn = true
                    -- TODO: Review - removed because I think this is handled by recipe management
                    -- elseif strmatch(lineText, L["Use: Study to increase your"]) then
                    -- 	tooltipData.canLearn = true
                elseif lineText == ITEM_SPELL_KNOWN then
                    tooltipData.isKnownSpell = true
                elseif lineText == LOCKED then
                    tooltipData.isLocked = true
                elseif lineText == ITEM_OPENABLE then
                    tooltipData.isOpenable = true
                end
            end
        elseif line.type == Enum.TooltipDataLineType.Blank then
        elseif line.type == Enum.TooltipDataLineType.UnitName then
        elseif line.type == Enum.TooltipDataLineType.GemSocket then
        elseif line.type == Enum.TooltipDataLineType.AzeriteEssenceSlot then
        elseif line.type == Enum.TooltipDataLineType.AzeriteEssencePower then
            -- elseif line.type == Enum.TooltipDataLineType.LearnableSpell then
        elseif line.type == Enum.TooltipDataLineType.UnitThreat then
        elseif line.type == Enum.TooltipDataLineType.QuestObjective then
        elseif line.type == Enum.TooltipDataLineType.AzeriteItemPowerDescription then
        elseif line.type == Enum.TooltipDataLineType.RuneforgeLegendaryPowerDescription then
        elseif line.type == Enum.TooltipDataLineType.SellPrice then
        elseif line.type == Enum.TooltipDataLineType.ProfessionCraftingQuality then
        elseif line.type == Enum.TooltipDataLineType.SpellName then
        elseif line.type == Enum.TooltipDataLineType.CurrencyTotal then
        elseif line.type == Enum.TooltipDataLineType.ItemEnchantmentPermanent then
        elseif line.type == Enum.TooltipDataLineType.UnitOwner then
        elseif line.type == Enum.TooltipDataLineType.QuestTitle then
        elseif line.type == Enum.TooltipDataLineType.QuestPlayer then
        elseif line.type == Enum.TooltipDataLineType.NestedBlock then
        elseif line.type == Enum.TooltipDataLineType.UsageRequirement then
            -- UsageRequirement (type 43) consolidates the old Restricted* line types.
            -- line.requirementType maps to Enum.TooltipDataUsageRequirementType.
            -- line.usable is false when the requirement is not met (the text is red then).
            local reqType = line.requirementType
            if reqType == Enum.TooltipDataUsageRequirementType.NotAlreadyKnown then
                tooltipData.canLearn = false
                tooltipData.isKnownSpell = true
            elseif reqType == Enum.TooltipDataUsageRequirementType.RaceClass then
                -- "Classes: Mage" / "Races: ..." not met: unlike a level or skill shortfall this
                -- never changes for the toon, so the item is permanently unusable here.
                if leftUnmet then
                    tooltipData.raceClassRestricted = true
                    if tooltipData.teachesSpell then
                        tooltipData.ownClassUnmet = true
                    end
                end
            elseif reqType == Enum.TooltipDataUsageRequirementType.Level then
                if leftUnmet and tooltipData.teachesSpell then
                    tooltipData.ownLevelUnmet = true
                end
            elseif reqType == Enum.TooltipDataUsageRequirementType.Skill then
                tooltipData.hasSkillRequirement = true
                if tooltipData.teachesSpell then
                    tooltipData.ownSkillLine = true
                end
                -- "Requires Engineering (50)" met: the client's own verdict that this toon has
                -- the skill at that rank.
                local skillMet = IsMet(line.usable, leftHex)
                if skillMet then
                    tooltipData.skillRequirementMet = true
                end
                local requiredSkill, requiredRank
                if lineText then
                    requiredSkill, requiredRank = ReadSkillRequirement(lineText)
                end
                if requiredSkill then
                    -- An item asks for a rank of this skill, so its rank is one to watch
                    -- (CaerdonRefresh.lua: a weapon skill is otherwise read as there or not).
                    NS.Refresh:NoteSkillRequirement(requiredSkill)
                end
                if isRecipe or isMiscellaneousStudy then
                    if requiredSkill then
                        local hasSkillLine, meetsMinRank, rank, maxRank = CaerdonRecipe:GetPlayerSkillInfo(self,
                            requiredSkill, requiredRank)
                        -- print(self:GetItemLink() .. "hasSkillLine: " .. tostring(hasSkillLine) .. ", meetsMinRank: " .. tostring(meetsMinRank))

                        -- A line the client calls met is its own verdict that the toon has the skill
                        -- at the required rank. Trust it over the cached profession data, which is
                        -- only refreshed while trade skill data is ready and can lag behind
                        -- skill-ups. An unmet line still goes through the cache to tell "rank too
                        -- low" from "no profession".
                        if skillMet then
                            hasSkillLine = true
                            meetsMinRank = true
                        end

                        tooltipData.requiredTradeSkillMissingOrUnleveled = not hasSkillLine
                        tooltipData.requiredTradeSkillTooLow = hasSkillLine and not meetsMinRank
                        tooltipData.canLearn = hasSkillLine
                    end
                end
            end
        elseif line.type == Enum.TooltipDataLineType.EquipSlot then
        elseif line.type == Enum.TooltipDataLineType.ItemName then
        elseif line.type == Enum.TooltipDataLineType.ItemLevel then
        elseif line.type == Enum.TooltipDataLineType.ItemUpgradeLevel then
            -- Greyed out: a track the game no longer raises (a past season's piece).
            if leftHex == "ff808080" or (lineText and lineText:find("|c[fF][fF]808080")) then
                tooltipData.upgradeLevelDisabled = true
            end
        elseif line.type == Enum.TooltipDataLineType.FlavorText then
        elseif line.type == Enum.TooltipDataLineType.ErrorLine then
        elseif line.type == Enum.TooltipDataLineType.DisabledLine then
        elseif line.type == Enum.TooltipDataLineType.ItemSpellTriggerOnProc then
            -- "Chance on hit: ..." with its spell. No equip effect: it does something only
            -- against an enemy, a combat effect that is outgrown like a stat, as a use that
            -- has to be aimed at one is (HasHostileUse). It never kept a piece.
        else
            if CaerdonWardrobeConfig.Debug.Enabled then
                print("Caerdon: TOOLTIP PROCESSING NEEDED: " .. self:GetItemLink() .. ", type: " .. tostring(line.type))
                -- DevTools_Dump(line)
            end
        end
    end

    -- if self:GetItemID() == 224418 then
    -- 	DevTools_Dump(tooltipData)
    -- end
    -- DevTools_Dump(tooltipData)
    return tooltipData
end

-- { Name = "None", Type = "TooltipDataLineType", EnumValue = 0 },
-- { Name = "Blank", Type = "TooltipDataLineType", EnumValue = 1 },
-- { Name = "UnitName", Type = "TooltipDataLineType", EnumValue = 2 },
-- { Name = "GemSocket", Type = "TooltipDataLineType", EnumValue = 3 },
-- { Name = "AzeriteEssenceSlot", Type = "TooltipDataLineType", EnumValue = 4 },
-- { Name = "AzeriteEssencePower", Type = "TooltipDataLineType", EnumValue = 5 },
-- { Name = "LearnableSpell", Type = "TooltipDataLineType", EnumValue = 6 },
-- { Name = "UnitThreat", Type = "TooltipDataLineType", EnumValue = 7 },
-- { Name = "QuestObjective", Type = "TooltipDataLineType", EnumValue = 8 },
-- { Name = "AzeriteItemPowerDescription", Type = "TooltipDataLineType", EnumValue = 9 },
-- { Name = "RuneforgeLegendaryPowerDescription", Type = "TooltipDataLineType", EnumValue = 10 },
-- { Name = "SellPrice", Type = "TooltipDataLineType", EnumValue = 11 },
-- { Name = "ProfessionCraftingQuality", Type = "TooltipDataLineType", EnumValue = 12 },
-- { Name = "SpellName", Type = "TooltipDataLineType", EnumValue = 13 },
-- { Name = "CurrencyTotal", Type = "TooltipDataLineType", EnumValue = 14 },
-- { Name = "ItemEnchantmentPermanent", Type = "TooltipDataLineType", EnumValue = 15 },
-- { Name = "UnitOwner", Type = "TooltipDataLineType", EnumValue = 16 },
-- { Name = "QuestTitle", Type = "TooltipDataLineType", EnumValue = 17 },
-- { Name = "QuestPlayer", Type = "TooltipDataLineType", EnumValue = 18 },
-- { Name = "NestedBlock", Type = "TooltipDataLineType", EnumValue = 19 },
-- { Name = "ItemBinding", Type = "TooltipDataLineType", EnumValue = 20 },

function CaerdonItemMixin:IsSellable()
    local itemID = self:GetItemID()
    local isSellable = itemID ~= nil
    if itemID == 23192 then      -- Tabard of the Scarlet Crusade needs to be worn for a vendor at Darkmoon Faire
        isSellable = false
    elseif itemID == 116916 then -- Gorepetal's Gentle Grasp allows faster herbalism in Draenor
        isSellable = false
    end
    return isSellable
end

-- Quests that take this item even though it is not a Quest-class item: the ones in the quest log
-- and, when QuestieDB is loaded, the ones this toon has not accepted yet. nil when there are none.
-- For a copy in a bag slot the quest the client says it starts is one of them, whatever the
-- quest data knows. See CaerdonQuestItems:GetItemQuestInfo for the fields.
function CaerdonItemMixin:GetQuestItemInfo()
    local itemID = self:GetItemID()
    if not itemID then
        return nil
    end
    -- The quest the client names for the copy's slot, false where it answered and named
    -- none, nil for a copy in no slot.
    local slotQuestInfo = self:GetSlotQuestInfo()
    local startsQuestID = nil
    if slotQuestInfo then
        startsQuestID = type(slotQuestInfo.questID) == "number" and slotQuestInfo.questID > 0 and slotQuestInfo.questID or false
    end
    local info = CaerdonQuestItems:GetItemQuestInfo(itemID, self:GetItemName(), startsQuestID)

    -- What the toon's Waylaid Crates take of the item (CaerdonCrates.lua) is kept as what a
    -- quest takes is, so it is told here, where everything that asks about an item's quests
    -- reads it: the verdict, the piles left over, what is spare for the auction house, the
    -- ingredient rule, the tooltip.
    --   crates       CaerdonCrates:GetMaterialInfo's answer
    --   crateNeed    the crates give this copy quest value: a copy in a slot of the toon's
    --                while they take some of what it owns, a copy anywhere else (a vendor's,
    --                an auction, a mail) while they still lack some
    --   needed       with what the crates take of what is owned added, where the quests' own
    --                number is known (questsNeeded) or no quest takes the item
    local material = CaerdonCrates:GetMaterialInfo(itemID)
    if not material then
        return info
    end
    local itemLocation = self:GetItemLocation()
    local inSlot = itemLocation ~= nil and itemLocation:IsBagAndSlot()
    local wanted
    if inSlot then
        wanted = material.reserved > 0
    else
        wanted = material.short > 0
    end
    if not wanted then
        if info then
            info.crates = material
        end
        return info
    end
    info = info or { hasQuestValue = false, isActive = false, isUpcoming = false, isOver = false, quests = {} }
    info.crates = material
    info.crateNeed = true
    if info.hasQuestValue then
        if info.needed then
            info.questsNeeded = info.needed
            info.needed = info.needed + material.reserved
        end
    else
        info.hasQuestValue = true
        info.needed = material.reserved > 0 and material.reserved or nil
    end
    return info
end

-- A Waylaid Crate as the toon's plan for its crates has it: whether it is wanted, its bundles
-- and which of them it takes, how many of its copies have a whole one. nil for anything else.
-- See CaerdonCrates:GetCrateInfo for the fields. Second value: whether this copy lies in a
-- slot of the toon's bags or bank.
function CaerdonItemMixin:GetCrateInfo()
    local itemID = self:GetItemID()
    if not itemID or not CaerdonCrates:IsCrate(itemID) then
        return nil, false
    end
    local itemLocation = self:GetItemLocation()
    return CaerdonCrates:GetCrateInfo(itemID), itemLocation ~= nil and itemLocation:IsBagAndSlot()
end

-- Whether this copy is a pile its quests leave over: they take a known number of the item
-- (the quest info's needed), and other piles the toon holds make that up (CaerdonQuestPiles).
-- Only of a copy that lies in a slot of the toon's bags or bank. Second value: the plan.
-- questInfo: the item's quest info where the caller has it.
function CaerdonItemMixin:GetQuestPileInfo(questInfo)
    local itemLocation = self:GetItemLocation()
    if not (itemLocation and itemLocation:IsBagAndSlot()) then
        return false, nil
    end
    if questInfo == nil then
        questInfo = self:GetQuestItemInfo()
    end
    if not (questInfo and questInfo.needed) then
        return false, nil
    end
    local bag, slot = itemLocation:GetBagAndSlot()
    return CaerdonQuestPiles:IsLeftOver(self:GetItemID(), questInfo.needed, bag, slot)
end

-- What the client says about this copy in its bag slot: whether it is a quest's item, the
-- quest it starts and whether that quest is in the log. nil for an item that lies in no bag
-- slot. See CaerdonQuestItems:GetSlotQuestInfo.
function CaerdonItemMixin:GetSlotQuestInfo()
    local itemLocation = self:GetItemLocation()
    if not (itemLocation and itemLocation:IsBagAndSlot()) then
        return nil
    end
    return CaerdonQuestItems:GetSlotQuestInfo(itemLocation:GetBagAndSlot())
end

-- What the player's item rules say of this item, and of this copy where it lies in a bag
-- slot: nil for an item that has no rule. See CaerdonItemRules:GetItemInfo for the fields;
-- isKept is whether this copy is one that is neither sold nor sent. Added here, where the
-- copy is known:
--   forced   "sell" or "mail": the copy goes the rule's way, whatever it would have been
--   blocked  why it cannot: "bound" for a mail of a copy that is bound or binds when picked
--            up, "noBuyer" for a sale of one that no vendor buys and the auction house does
--            not pay enough for. The rule does not reach such a copy (author decision): it
--            is neither forced nor kept, and is judged as though the item had no rule.
function CaerdonItemMixin:GetItemRuleInfo()
    local itemID = self:GetItemID()
    if not itemID or not CaerdonItemRules:IsListed(itemID) then
        return nil
    end
    local bag, slot
    local itemLocation = self:GetItemLocation()
    if itemLocation and itemLocation:IsBagAndSlot() then
        bag, slot = itemLocation:GetBagAndSlot()
    end
    local info = CaerdonItemRules:GetItemInfo(itemID, bag, slot)
    if not (info and info.wants) then
        return info
    end
    if info.wants == "mail" then
        if self:IsSoulbound() or self:GetBinding() == CaerdonItemBind.BindOnPickup then
            info.blocked = "bound"
        end
    else
        local sellPrice = select(11, C_Item.GetItemInfo(self:GetItemLink()))
        if not (type(sellPrice) == "number" and sellPrice > 0) then
            -- No vendor buys it: one to auction where the auction house pays, as the verdict
            -- asks it for any item to sell.
            local auctionInfo = CaerdonWardrobeConfig.Icon.ShowAuctionValue and not self:IsConsumableKeptFromAuction() and
                self:GetAuctionValueInfo() or nil
            if not (auctionInfo and auctionInfo.shouldAuction) then
                info.blocked = "noBuyer"
            end
        end
    end
    if not info.blocked then
        info.forced = info.wants
    end
    return info
end

-- What the sell list makes of this copy (CaerdonSellList.lua): whether it is one the list
-- sells at a vendor, and why not. nil for a copy that lies in no bag the toon carries: the
-- list sells from those alone. feature and locationInfo are GetCaerdonStatus'. See
-- CaerdonSellList:JudgeCopy for the fields.
function CaerdonItemMixin:GetSellInfo(feature, locationInfo)
    local itemLocation = self:GetItemLocation()
    if not (itemLocation and itemLocation:IsBagAndSlot()) then
        return nil
    end
    local bag, slot = itemLocation:GetBagAndSlot()
    if not CaerdonSellList:IsCarried(bag) then
        return nil
    end
    local isReady, status, _, bindingResult, _, smallMark = self:GetCaerdonStatus(feature, locationInfo)
    return CaerdonSellList:JudgeCopy(self, bag, slot, isReady, status, bindingResult, smallMark)
end

-- What the mail list makes of this copy (CaerdonMailList.lua): whether it is one the list
-- sends from a mailbox, to which toons, and why not. nil for a copy that lies in no bag the
-- toon carries: the list sends from those alone. feature and locationInfo are
-- GetCaerdonStatus'. See CaerdonMailList:JudgeCopy for the fields.
function CaerdonItemMixin:GetMailInfo(feature, locationInfo)
    local itemLocation = self:GetItemLocation()
    if not (itemLocation and itemLocation:IsBagAndSlot()) then
        return nil
    end
    local bag, slot = itemLocation:GetBagAndSlot()
    if not CaerdonMailList:IsCarried(bag) then
        return nil
    end
    local isReady, status, _, bindingResult = self:GetCaerdonStatus(feature, locationInfo)
    return CaerdonMailList:JudgeCopy(self, bag, slot, isReady, status, bindingResult)
end

-- The toons a copy with the mail icon is for, by the rule that gave it the icon (the
-- verdict's spareRule), the one it goes to first (author decisions):
--   an ingredient         the toons a recipe that takes it would give skill, the highest rank
--                         of the profession first; then those it merely counts for, the same
--                         way. A toon with two such professions stands by the better one.
--   a quest's item        the toons that can hand it in now, the highest level first; then
--                         those still below the level the quest asks for.
--   a recipe              the toons that lack it and have no copy, those of the rank it asks
--                         for first.
--   a book or a rune      the toons that can learn it and have no copy, those that can now first.
--   the player's own rule the rule's toon.
-- Ties by name. The order is the one the tooltip's rows have, which read the same lists.
--   { { toon = the name its records are filed under, fact = what a row says of it } ... }
function CaerdonItemMixin:GetMailCandidates(rule, bindingResult)
    local candidates, listed = {}, {}
    local function Add(toon, fact)
        if type(toon) == "string" and toon ~= "" and not listed[toon] then
            listed[toon] = true
            candidates[#candidates + 1] = { toon = toon, fact = fact }
        end
    end
    if rule == "itemRuleMail" then
        Add(type(bindingResult) == "table" and bindingResult.sendTo or nil)
    elseif rule == "ingredientForToon" then
        local info = self:GetIngredientInfo()
        for _, toon in ipairs(info and info.wantedBy or {}) do
            Add(toon.name, string.format("%s %s", tostring(toon.professionName), tostring(toon.rank)))
        end
    elseif rule == "questForToon" then
        for _, toon in ipairs(self:GetQuestSendInfo() or {}) do
            Add(toon.name, toon.level and string.format(L["level %d"], toon.level) or nil)
        end
    elseif rule == "recipeForToon" then
        local info = self:GetRecipeOtherToonInfo()
        for _, toons in ipairs(info and { info.missing, info.tooLow } or {}) do
            for _, toon in ipairs(toons) do
                if not toon.covered then
                    Add(toon.name, string.format("%s %s", tostring(info.professionName), tostring(toon.rank)))
                end
            end
        end
    elseif rule == "taughtForToon" then
        local info = self:GetLearnerInfo()
        for _, names in ipairs(info and { info.now, info.later } or {}) do
            for _, name in ipairs(names) do
                Add(name)
            end
        end
    end
    return candidates
end

-- Food and drink: what kind it is and whether a better one is carried. nil for anything else.
-- See CaerdonFoodDrink:GetItemInfo for the fields.
function CaerdonItemMixin:GetFoodDrinkInfo()
    local itemID = self:GetItemID()
    if not itemID then
        return nil
    end
    return CaerdonFoodDrink:GetItemInfo(itemID, self:GetItemLink())
end

-- A potion that restores health or mana, or a bandage: what kind it is, how many better ones
-- of that kind are carried, and for a copy in a bag slot whether its pile is one of those
-- kept. nil for anything else. See CaerdonFoodDrink:GetPotionInfo for the fields.
function CaerdonItemMixin:GetPotionInfo()
    local itemID = self:GetItemID()
    if not itemID then
        return nil
    end
    local bag, slot
    local itemLocation = self:GetItemLocation()
    if itemLocation and itemLocation:IsBagAndSlot() then
        bag, slot = itemLocation:GetBagAndSlot()
    end
    return CaerdonFoodDrink:GetPotionInfo(itemID, self:GetItemLink(), bag, slot)
end

-- A tool of a profession this toon has (Mining Pick, Blacksmith Hammer, Arclight Spanner):
-- nil for anything else. See CaerdonProfessionTools:GetItemInfo for the fields.
function CaerdonItemMixin:GetProfessionToolInfo()
    local itemID = self:GetItemID()
    if not itemID then
        return nil
    end
    return CaerdonProfessionTools:GetItemInfo(itemID, self:GetItemName())
end

-- A bag (ordinary, reagent or profession bag) held against the bag slots it fits: whether it
-- belongs in one now (a slot is empty or holds a bag it improves on) or is a spare. nil for
-- anything else. Quivers are bags here too. See CaerdonBagSlots:GetItemInfo for the fields.
-- A spare ordinary bag is held against the bank's bag slots as the copy in its slot, where it
-- lies in one: the bank's places go to one bag each.
function CaerdonItemMixin:GetBagSlotInfo()
    local itemID = self:GetItemID()
    if not itemID then
        return nil
    end
    local itemLocation = self:GetItemLocation()
    if itemLocation and itemLocation:IsBagAndSlot() then
        return CaerdonBagSlots:GetItemInfo(itemID, self:GetItemLink(), itemLocation:GetBagAndSlot())
    end
    return CaerdonBagSlots:GetItemInfo(itemID, self:GetItemLink())
end

-- A weapon that trains a weapon skill (WoW Forever): the skill with its rank and cap, and
-- whether this copy is the one to keep for training it. nil for anything else and on a client
-- without weapon skills. See CaerdonWeaponSkills:GetItemInfo for the fields. The verdict is a
-- copy's in its slot: one weapon is kept for a skill, the best in the bags and the bank.
function CaerdonItemMixin:GetWeaponSkillInfo()
    local itemID = self:GetItemID()
    if not itemID then
        return nil
    end
    local itemLocation = self:GetItemLocation()
    if itemLocation and itemLocation:IsBagAndSlot() then
        return CaerdonWeaponSkills:GetItemInfo(itemID, self:GetItemLink(), itemLocation:GetBagAndSlot())
    end
    return CaerdonWeaponSkills:GetItemInfo(itemID, self:GetItemLink())
end

-- An upgrade in the bags or the bank, where only the best keeps its arrow (Icon.BestUpgradeOnly):
-- whether this copy lost its arrow to a better piece, and which pieces keep theirs. nil with
-- the setting off, for a copy in no slot of the bags or the bank, and for one that is no
-- ranked upgrade. See CaerdonBestUpgrades:GetCopyInfo for the fields. The drawing goes by
-- CaerdonBestUpgrades:IsOutdone, from the verdict it already has.
function CaerdonItemMixin:GetBestUpgradeInfo()
    return CaerdonBestUpgrades:GetCopyInfo(self)
end

-- An ingredient of a recipe, as recorded when the profession windows were open: this toon's
-- recipes that take it and whether one still gives skill, and the other toons whose recipes
-- do. nil when no recorded recipe takes it. See CaerdonIngredients:GetItemInfo for the fields.
function CaerdonItemMixin:GetIngredientInfo()
    local itemID = self:GetItemID()
    if not itemID then
        return nil
    end
    return CaerdonIngredients:GetItemInfo(itemID)
end

-- A look the piece would gain by being raised on its upgrade track or converted at the
-- Catalyst: nil when there is none. sourceID: the piece's own source, where the caller has
-- it. upgradeDisabled: its tooltip's upgrade line is greyed out. See
-- CaerdonTransformLooks:GetItemInfo for the fields.
-- trace: a list the answers behind it are written to, a line each (for the export).
function CaerdonItemMixin:GetTransformLookInfo(sourceID, upgradeDisabled, trace)
    if self:IsItemEmpty() then
        return nil
    end
    return CaerdonTransformLooks:GetItemInfo(self, sourceID, upgradeDisabled, trace)
end

-- Whether vendors everywhere sell the item, as far as anything says: nil when nothing does
-- (neither AllTheThings nor QuestieDB is loaded). See CaerdonVendorGoods:GetItemInfo for the
-- fields.
function CaerdonItemMixin:GetVendorInfo()
    local itemID = self:GetItemID()
    if not itemID then
        return nil
    end
    return CaerdonVendorGoods:GetItemInfo(itemID)
end

-- What wearing the piece would do to the bonuses of the item sets the toon wears pieces of (a
-- tier set's and the like): a list, or nil where it would do nothing, with why as the second
-- value. For a tooltip; no status reads it. See CaerdonSetBonuses:GetChanges for the entries.
function CaerdonItemMixin:GetSetBonusChanges()
    if self:IsItemEmpty() then
        return nil
    end
    return CaerdonSetBonuses:GetChanges(self)
end

-- The skill and rank the item's tooltip asks for, to hold another toon's saved rank against
-- (CaerdonRecipe:GetOtherToonRecipeInfo). nil when it names no skill with a rank, otherwise
--   { skillName, rank = the "Requires Cooking (125)" line,
--     useNumber = the number in its "Use:" line, where that line has exactly one }
-- A book that raises a profession's cap says the new cap in its use line and nowhere else
-- ("... allowing a maximum of 225 cooking skill", Expert Cookbook 16072). What the number
-- means is the caller's to say; a line with a colour or plural escape has more than one run
-- of digits and gives none.
function CaerdonItemMixin:GetSkillRequirement()
    local itemLink = self:GetItemLink()
    local data = itemLink and C_TooltipInfo and C_TooltipInfo.GetHyperlink(itemLink)
    if type(data) ~= "table" or type(data.lines) ~= "table" then
        return nil
    end
    local lineTypes, requirementTypes = Enum.TooltipDataLineType, Enum.TooltipDataUsageRequirementType
    local skillName, rank, useNumber
    for _, line in ipairs(data.lines) do
        local lineText = line.leftText and tostring(line.leftText) or nil
        if not lineText then
            -- Nothing to read.
        elseif line.type == lineTypes.UsageRequirement then
            if not rank and requirementTypes and line.requirementType == requirementTypes.Skill then
                local name, number = ReadSkillRequirement(lineText)
                if name and tonumber(number) then
                    skillName, rank = name, tonumber(number)
                end
            end
        elseif lineTypes.ItemSpellTriggerOnUse and line.type == lineTypes.ItemSpellTriggerOnUse and not useNumber then
            local count, found = 0, nil
            for number in lineText:gmatch("%d+") do
                count, found = count + 1, number
            end
            if count == 1 then
                useNumber = tonumber(found)
            end
        end
    end
    if not rank then
        return nil
    end
    return { skillName = skillName, rank = rank, useNumber = useNumber }
end

-- Whether this toon can learn what an item teaches, for an item that is no profession's
-- recipe: a class's spell book ("Tome of Enchanted Flare", "Classes: Hunter"), a rune. By the
-- tooltip's own lines, as the client judges them: "own" where the item has a teaching line of
-- its own, the tooltip does not say "Already known" and no class line of the item's own is
-- unmet; "lowSkill" where its own level line is unmet. nil where there is nothing for this
-- toon to learn, and for an item that asks for a skill: that is a profession's and has its
-- own rules. The client is asked about the spell as well (C_SpellBook.IsSpellKnown), which
-- agreed with "Already known" on every recipe item of a WoW Forever client; a learned book
-- or rune has not been seen there, so either word is taken.
--
-- Second, for every item the rule judges (nil for one it does not): this toon's answer as its
-- other toons are told it (CaerdonLearners): "own", "lowSkill", "known", or "never" where a
-- class line of the item's own is unmet.
local function LearnableByTeachingLine(tooltipData)
    local spellID = tooltipData and tooltipData.teachesSpell
    if not spellID or tooltipData.ownSkillLine then
        return nil, nil
    end
    local known = tooltipData.isKnownSpell
    if type(spellID) == "number" then
        taughtSpellsJudged[spellID] = true
        known = known or C_SpellBook.IsSpellKnown(spellID) == true
    end
    if known then
        return nil, "known"
    elseif tooltipData.ownClassUnmet then
        return nil, "never"
    elseif tooltipData.ownLevelUnmet then
        return "lowSkill", "lowSkill"
    end
    return "own", "own"
end

-- What the item's own teaching line and the lines below it say, and what the rule above
-- makes of them, for the export and for the toon's answer to its other toons
-- (CaerdonLearners): nil for an item whose tooltip teaches nothing, and nil with true where
-- the client has no tooltip for the item yet.
--   { spellID, classUnmet, levelUnmet, asksForSkill, saysKnown, spellKnown, status,
--     answer = the rule's second value }
function CaerdonItemMixin:GetTeachingInfo()
    local tooltipData = self:GetItemLink() and self:GetTooltipData() or nil
    if tooltipData and tooltipData.isRetrieving then
        return nil, true
    end
    local spellID = tooltipData and tooltipData.teachesSpell
    if not spellID then
        return nil
    end
    local info = {
        spellID = type(spellID) == "number" and spellID or nil,
        classUnmet = tooltipData.ownClassUnmet,
        levelUnmet = tooltipData.ownLevelUnmet,
        asksForSkill = tooltipData.ownSkillLine,
        saysKnown = tooltipData.isKnownSpell,
    }
    if info.spellID then
        info.spellKnown = C_SpellBook.IsSpellKnown(info.spellID) == true
    end
    info.status, info.answer = LearnableByTeachingLine(tooltipData)
    return info
end

-- The spell a recipe item teaches: the spellID of its tooltip's "Use: Teaches you how to ..."
-- line (ItemSpellTriggerLearn), which is the recipe's ID in the profession's list. nil where
-- the tooltip has no such line (a book that raises a profession's cap has a plain use line)
-- or is not there yet. It follows from the item, so a spell that was found is kept by item ID.
--
-- The last such line, not the first: a recipe's tooltip holds the lines of the item it makes
-- before its own use line, and the made item may teach something itself (Schematic: Lil'
-- Smoky 11827 has the pet's "teaches you to summon" 15049 and then the recipe 15633).
local taughtSpellByItem = {}
function CaerdonItemMixin:GetTaughtSpellID()
    local itemID = self:GetItemID()
    local kept = itemID and taughtSpellByItem[itemID]
    if kept then
        return kept
    end
    local learnLine = Enum.TooltipDataLineType.ItemSpellTriggerLearn
    local itemLink = self:GetItemLink()
    local data = learnLine and itemLink and C_TooltipInfo and C_TooltipInfo.GetHyperlink(itemLink)
    if type(data) ~= "table" or type(data.lines) ~= "table" then
        return nil
    end
    local taught
    for _, line in ipairs(data.lines) do
        if line.type == learnLine then
            local spellID = line.spellID
            if not issecretvalue(spellID) and type(spellID) == "number" then
                taught = spellID
            end
        end
    end
    if taught and itemID then
        taughtSpellByItem[itemID] = taught
    end
    return taught
end

-- A Miscellaneous / Junk item that a recorded recipe takes, and that is nothing else: no use
-- and no equipment slot. A material as much as a trade good is, though the client calls it no
-- crafting reagent (Coarse Gorilla Hair 4096 of WoW Forever, which a Leatherworking recipe
-- takes). The class holds hearthstones, lockboxes and the trophy fish too, so the recipe is
-- what tells it: without a recording that names it, nothing is said of the item.
function CaerdonItemMixin:IsJunkMaterial()
    local itemID = self:GetItemID()
    if not itemID or not Enum.ItemMiscellaneousSubclass then
        return false
    end
    local _, _, _, equipLoc, _, classID, subClassID = C_Item.GetItemInfoInstant(itemID)
    if classID ~= Enum.ItemClass.Miscellaneous or subClassID ~= Enum.ItemMiscellaneousSubclass.Junk then
        return false
    end
    if equipLoc and equipLoc ~= "" and equipLoc ~= "INVTYPE_NON_EQUIP_IGNORE" then
        return false
    end
    if C_Item.GetItemSpell(itemID) ~= nil then
        return false
    end
    -- nil where no recorded recipe of any toon takes it.
    return self:GetIngredientInfo() ~= nil
end

-- What to do with an ingredient this toon has no use for. Returns the status that replaces an
-- empty one, or nil, and the ingredient info where it was read:
--   "send":     a recipe of another toon of the realm that counts for that toon takes it
--               (which recipes count is said per toon and profession on the Toons page:
--               CaerdonToons, CaerdonIngredients), and the item can be handed over. Not what
--               vendors everywhere sell (thread, spices, a vial): the other toon buys that
--               where it stands.
--   "sellable": this toon's own recipes take it, none of them counts, and a vendor pays.
--   "ingredient": a recipe of this toon's that counts takes it, and the player asked for a
--               mark on what a toon keeps (Icon.ShowKeptIngredients): the icon of the
--               profession most of those recipes are of (the info's keptFor). Whatever else
--               is true of it (a tool, the pet's food): it is kept all the same.
-- Only for an item that is a material and nothing else: a trade good, what the client itself
-- calls a crafting reagent, or a junk item a recorded recipe takes that has no use and goes in
-- no slot (IsJunkMaterial). A recipe can take anything, and an item of another class
-- has a use of its own that no recipe says anything about: a hunter's arrows are what an
-- engineer's Explosive Arrow is made of (Razor Arrow 3030, class Projectile).
-- Neither for an ingredient a recipe of its own counts for, one a recipe of its own could
-- not be read for, a profession tool, or food kept for a hunter's pet. And neither for one a
-- quest takes, one in the log or one still to come: a quest comes before another toon. The
-- quest module is asked itself, since "has quest value" in GetCaerdonStatus follows the quest
-- icon's settings and this must hold with that icon switched off too.
-- petAside: what the rule would say were the item not kept for the pet. The food module asks
-- that while it chooses the pet's food (a kind to send is not kept as the second one), so the
-- pet's food is not asked for here: it is not chosen yet.
--
-- And, where the player asked for it, "sellable" for a trade good no toon has a use for: no
-- recipe of this toon's takes it and none of another toon's counts for it, which is said of
-- an item no recorded recipe takes at all (no ingredient info). That rests on what is not in
-- the recordings, so it is held to more than the rest: an item of the class Trade Goods that
-- the client itself calls a crafting reagent and that has no use of its own (an engineer's
-- explosives are trade goods) or a junk material, which only a recorded recipe that counts
-- for no toon leaves without a use (with no recording that names it, it is no material); no
-- optional slot of a recorded recipe takes it; and every profession of every toon of the
-- realm has a recording of all its recipes (CaerdonIngredients:GetUnusedFacts). The third
-- value is then "unused".
--
-- A class reagent (GetClassReagentInfo) counts as a material here, unless a spell of this
-- toon's class takes it, which keeps it. One no toon's spell is seen to take is one of the
-- items the unused rule speaks of; one another class's spell takes is the class reagent
-- rule's (GetClassReagentStatus), after this one.
function CaerdonItemMixin:GetIngredientStatus(petAside)
    local iconConfig = CaerdonWardrobeConfig.Icon
    local showSend = iconConfig.ShowIngredientsForOtherToons == true
    local showOutgrown = iconConfig.ShowOutgrownIngredients == true
    local showKept = iconConfig.ShowKeptIngredients == true
    local showUnused = iconConfig.ShowUnusedTradeGoods == true
    if not (showSend or showOutgrown or showKept or showUnused) then
        return nil, nil
    end
    local itemID = self:GetItemID()
    local info = self:GetIngredientInfo()
    if not itemID or (not info and not showUnused) then
        return nil, nil
    end
    if info and (info.hasUse or info.undecided > 0) and not (showKept and info.hasUse) then
        return nil, info
    end
    local _, _, _, _, _, itemClassID = C_Item.GetItemInfoInstant(itemID)
    -- A class reagent is a material too, unless a spell of this toon's class takes it: then
    -- it is the class's, and kept (CaerdonClassReagents).
    local reagentInfo = self:GetClassReagentInfo()
    if reagentInfo and reagentInfo.keptByClass then
        return nil, info
    end
    local junkMaterial = false
    if itemClassID ~= Enum.ItemClass.Tradegoods and not self:GetIsCraftingReagent() and not reagentInfo then
        junkMaterial = self:IsJunkMaterial()
        if not junkMaterial then
            return nil, info
        end
    end
    if info and info.hasUse then
        return "ingredient", info
    end
    local questInfo = self:GetQuestItemInfo()
    if questInfo and (questInfo.isActive or questInfo.isUpcoming or questInfo.starts or questInfo.crateNeed) then
        -- But for a pile its quests leave over, which the verdict judges without them; with
        -- the quest icon switched off no pile is told apart there, and none is here.
        if not (iconConfig.ShowQuestItems and self:GetQuestPileInfo(questInfo)) then
            return nil, info
        end
    end
    if self:GetProfessionToolInfo() ~= nil or (not petAside and CaerdonFoodDrink:IsKeptForPet(itemID)) then
        return nil, info
    end

    if info and showSend and not self:IsSoulbound() and self:GetBinding() ~= CaerdonItemBind.BindOnPickup then
        if #info.wantedBy > 0 then
            -- Asked last: it is the one question here that goes to another addon's data.
            local vendorInfo = self:GetVendorInfo()
            if not (vendorInfo and vendorInfo.isCommon) then
                return "send", info
            end
        end
    end
    if info and showOutgrown and info.isOutgrown then
        local itemLink = self:GetItemLink()
        local sellPrice = itemLink and select(11, C_Item.GetItemInfo(itemLink))
        if sellPrice and sellPrice > 0 then
            return "sellable", info
        end
    end
    -- A class reagent no spell is seen to take is one no toon is known to have a use for; one
    -- a spell of another class takes is that rule's (GetClassReagentStatus). A junk material
    -- is one by its recording, so only a recipe that counts for no toon leaves it unused.
    local unusedKind = (itemClassID == Enum.ItemClass.Tradegoods and self:GetIsCraftingReagent()) or
        (reagentInfo ~= nil and not reagentInfo.known) or junkMaterial
    if showUnused and (info == nil or info.isUnused) and unusedKind and C_Item.GetItemSpell(itemID) == nil then
        -- Asked last: it walks every toon's professions the first time.
        local facts = CaerdonIngredients:GetUnusedFacts(itemID)
        if facts and facts.heldBack == 0 and not facts.optional then
            local itemLink = self:GetItemLink()
            local sellPrice = itemLink and select(11, C_Item.GetItemInfo(itemLink))
            if sellPrice and sellPrice > 0 then
                return "sellable", info, "unused"
            end
        end
    end
    return nil, info
end

-- The recipes an ingredient is kept for, where the rule above is what keeps it: a material a
-- recipe of this toon's that counts takes, which for that has the mark of an ingredient that
-- is kept, or else neither the mail icon nor the sell icon, nor the auction icon where trade
-- goods kept for a recipe have none. nil for anything else, and with all four of those
-- switched off: nothing is kept from anything then. Otherwise the ingredient info's keptFor
-- (CaerdonIngredients:GetItemInfo): per profession the recipe to name and how many more
-- count, the profession with the most first, which is the one the mark is the icon of. For
-- the tooltip, which says what the mark is for, or why the item has no icon.
function CaerdonItemMixin:GetIngredientKeptFor()
    local iconConfig = CaerdonWardrobeConfig.Icon
    local keptFromAuction = iconConfig.ShowAuctionValue and iconConfig.AuctionTradeGoods == "skill"
    if not (iconConfig.ShowKeptIngredients == true or iconConfig.ShowIngredientsForOtherToons == true or
        iconConfig.ShowOutgrownIngredients == true or keptFromAuction) then
        return nil
    end
    local itemID = self:GetItemID()
    local info = itemID and self:GetIngredientInfo()
    if not (info and info.hasUse and info.keptFor) then
        return nil
    end
    local _, _, _, _, _, itemClassID = C_Item.GetItemInfoInstant(itemID)
    if itemClassID ~= Enum.ItemClass.Tradegoods and not self:GetIsCraftingReagent() and not self:IsJunkMaterial() then
        return nil
    end
    return info.keptFor
end

-- Whether the auction icon stays off a trade good because the toon keeps it as an ingredient
-- (the setting Icon.AuctionTradeGoods):
--   "all":         never: any trade good that pays is marked.
--   "skill":       one a recipe of this toon's that counts takes: what it keeps as an
--                  ingredient (the Toons page says which recipes count; the name is from when
--                  those were the ones that give skill).
--   "none":        every one: no trade good is marked for its price alone.
-- There was a third, "professions": one any recorded recipe of this toon's takes, whether it
-- counts or not. It took the auction icon off an ingredient the toon does not keep, which
-- then had no icon at all; "Every recipe, known or not" on the Toons page keeps those, and
-- says so to the sell and the mail icon too. A saved "professions" reads as "skill"
-- (config/Config.lua).
function CaerdonItemMixin:IsIngredientKeptFromAuction()
    local setting = CaerdonWardrobeConfig.Icon.AuctionTradeGoods
    if setting == "none" then
        return true
    elseif setting ~= "skill" then
        return false
    end
    local info = self:GetIngredientInfo()
    if not info or #info.recipes == 0 then
        return false
    end
    return info.hasUse or info.undecided > 0
end

-- Whether the auction icon stays off this item because it is a consumable and the player wants
-- none on those (the setting Icon.AuctionConsumables): one that would be sold keeps the sell
-- icon. A recipe the client files under Consumable is a recipe here, as everywhere else.
function CaerdonItemMixin:IsConsumableKeptFromAuction()
    return CaerdonWardrobeConfig.Icon.AuctionConsumables == false and
        self:GetCaerdonItemType() == CaerdonItemType.Consumable
end

-- Miscellaneous / Junk items that go in an equipment slot but do nothing there: no stats shown
-- as an equip effect, no use, no appearance to learn. The trophy fish are the classic case
-- (15 Pound Mud Snapper 6295, "Held In Off-hand", vendors for 15s). Not Equipment as far as the
-- type detection goes, so the collected / sellable logic never sees them. Deliberately narrow:
-- plenty of Miscellaneous / Junk items that are not equippable are worth keeping.
function CaerdonItemMixin:IsEquippableJunk(bindingResult)
    local itemLink = self:GetItemLink()
    if not itemLink or self:GetCaerdonItemType() ~= CaerdonItemType.Unhandled then
        return false
    end

    local _, _, _, _, _, _, _, _, equipLoc, _, sellPrice, classID, subClassID = C_Item.GetItemInfo(itemLink)
    if classID ~= Enum.ItemClass.Miscellaneous or subClassID ~= Enum.ItemMiscellaneousSubclass.Junk then
        return false
    end
    if not equipLoc or equipLoc == "" or equipLoc == "INVTYPE_NON_EQUIP_IGNORE" then
        return false
    end
    if not sellPrice or sellPrice <= 0 then
        return false
    end
    if self:GetHasUse() or (bindingResult and bindingResult.hasEquipEffect) then
        return false
    end
    -- Something with an appearance may still be worth learning; leave it unmarked.
    local appearanceID, sourceID = C_TransmogCollection.GetItemInfo(itemLink)
    if appearanceID or sourceID then
        return false
    end
    return self:IsSellable()
end

-- A Quest-class item with nothing left to it once its quests are behind the toon (the caller
-- says they are): it has no use, goes in no equipment slot and has no equip effect. Anything
-- that can be used or worn may be kept for the fun of it and is left unmarked. Most such
-- items have no vendor price and can only be destroyed; the icon is the same, since what it
-- says is that nothing is left to do with the item. A copy that can be read shows that in its
-- bag slot instead (GetCopyStatus).
-- A Quest-class item that looks like one no quest takes: what is left in the game of a quest
-- that is not (an Undamaged Hippogryph Feather of WoW Forever: a hippogryph's drop that
-- stacks, is traded at auction and that a vendor pays for). For the export alone. No verdict
-- rests on it (author's question, and the reason): the quest data knows nothing of what is
-- hidden in the game, and WoW Forever gave the feather three creatures of its own new zone to
-- drop from, so "no quest known" is not "nothing takes it", and an icon that says "sell" on
-- that would be the one mistake to keep from. The item keeps its class's quest icon, and its
-- tooltip says that no quest is known for it (TooltipMixin:AddQuestNames). What it reads:
--   no quest names it     in any quest data that is loaded, with at least one source ready
--                         (questItemInfo is nil: nor does a quest in the log, nor the client
--                         for the copy's slot)
--   it binds to nothing   the item's own bind type is none; a quest's item binds to its
--                         quest or when picked up
--   a vendor pays for it
--   the client            does not call the copy in a bag slot a quest's item, where it lies
--                         in one (GetSlotQuestInfo's isQuestItem)
function CaerdonItemMixin:IsQuestItemOfNoQuest(questItemInfo)
    if questItemInfo ~= nil or not CaerdonQuestItems:HasQuestData() then
        return false
    end
    local itemLink = self:GetItemLink()
    if not itemLink then
        return false
    end
    local _, _, _, _, _, _, _, _, _, _, sellPrice, classID, _, bindType = C_Item.GetItemInfo(itemLink)
    if classID ~= Enum.ItemClass.Questitem or type(sellPrice) ~= "number" or sellPrice <= 0 or
        bindType ~= (Enum.ItemBind and Enum.ItemBind.None or 0) then
        return false
    end
    local slotQuestInfo = self:GetSlotQuestInfo()
    return not (slotQuestInfo and slotQuestInfo.isQuestItem == true)
end

function CaerdonItemMixin:IsSpentQuestItem(bindingResult)
    local itemLink = self:GetItemLink()
    if not itemLink then
        return false
    end
    local equipLoc = select(9, C_Item.GetItemInfo(itemLink))
    if equipLoc and equipLoc ~= "" and equipLoc ~= "INVTYPE_NON_EQUIP_IGNORE" then
        return false
    end
    if self:GetHasUse() or (bindingResult and bindingResult.hasEquipEffect) then
        return false
    end
    return self:IsSellable()
end

-- Consumables whose tooltip carries a red race / class requirement ("Classes: Mage" on a hunter).
-- A level or skill shortfall can be fixed; this cannot, so the item is only worth selling. Kept
-- to Consumables: class-restricted equipment has its own appearance logic, and recipes have
-- theirs. Account-bound items are left alone because another toon on the account may use them.
function CaerdonItemMixin:IsOtherClassConsumable(bindingResult)
    if not (bindingResult and bindingResult.raceClassRestricted) then
        return false
    end
    if self:GetCaerdonItemType() ~= CaerdonItemType.Consumable then
        return false
    end
    local binding = self:GetBinding()
    if binding == CaerdonItemBind.BindOnAccount or binding == CaerdonItemBind.WarboundUntilEquip then
        return false
    end
    local itemLink = self:GetItemLink()
    local sellPrice = itemLink and select(11, C_Item.GetItemInfo(itemLink))
    if not sellPrice or sellPrice <= 0 then
        return false
    end
    return self:IsSellable()
end

-- A class reagent: an item of the client's reagent classes (Reagent, and Miscellaneous /
-- Reagent, where WoW Forever has Shiny Fish Scales, Fish Oil and Light Feather), with what
-- the toons' records say of the spells that take it (CaerdonClassReagents). nil for any
-- other item, otherwise
--   { takenBy = { { class, toon, realm, isPlayer, spell, source, level, kind } ... } or nil,
--     known = some class's spell is seen to take it,
--     classes = { the class names whose spells take it, sorted },
--     ownClass = this toon's class,
--     keptByClass = a spell of this toon's class takes it }
function CaerdonItemMixin:GetClassReagentInfo()
    local itemID = self:GetItemID()
    if not itemID then
        return nil
    end
    local _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(itemID)
    local itemClass = Enum.ItemClass
    local isReagent = (classID == itemClass.Reagent and Enum.ItemReagentSubclass and
        subClassID == Enum.ItemReagentSubclass.Reagent) or
        (classID == itemClass.Miscellaneous and Enum.ItemMiscellaneousSubclass and
        subClassID == Enum.ItemMiscellaneousSubclass.Reagent)
    if not isReagent then
        return nil
    end
    local takenBy = CaerdonClassReagents:GetRecordedClasses(itemID)
    local ownClass = CaerdonClassReagents:GetOwnClass()
    local info = { takenBy = takenBy, known = false, classes = {}, ownClass = ownClass, keptByClass = false }
    local seen = {}
    for _, entry in ipairs(type(takenBy) == "table" and takenBy or {}) do
        if type(entry) == "table" and type(entry.class) == "string" then
            info.known = true
            if entry.class == ownClass then
                info.keptByClass = true
            end
            if not seen[entry.class] then
                seen[entry.class] = true
                info.classes[#info.classes + 1] = entry.class
            end
        end
    end
    table.sort(info.classes)
    return info
end

-- "sellable" for a class reagent another class's spell takes and no spell of this toon's
-- class does, and nil otherwise; second value: the info above. Not where a recipe of the
-- toon's that counts takes it, or nothing says whether one does (the ingredient rule keeps
-- it), and not where no vendor pays. A quest that takes it comes after and replaces the coin.
function CaerdonItemMixin:GetClassReagentStatus()
    local info = self:GetClassReagentInfo()
    if not (info and info.known) or info.keptByClass then
        return nil, info
    end
    local ingredient = self:GetIngredientInfo()
    if ingredient and (ingredient.hasUse or (ingredient.undecided or 0) > 0) then
        return nil, info
    end
    local itemLink = self:GetItemLink()
    local sellPrice = itemLink and select(11, C_Item.GetItemInfo(itemLink))
    if not sellPrice or sellPrice <= 0 then
        return nil, info
    end
    return "sellable", info
end

-- The player's other toons on this realm that have this recipe item's profession and whether
-- they know the recipe (see CaerdonRecipe:GetOtherToonRecipeInfo for the fields). nil for
-- anything that is not a recipe, for a recipe that cannot be handed over (soulbound or bind on
-- pickup), and when no other toon has the profession. The icon and the tooltip both use this.
--
-- Each toon that lacks the recipe (missing, tooLow) also has what the ledger last saw of the
-- item with it: held (CaerdonLedger:GetHeld, nil for a toon the ledger has no record of) and
-- covered (it has a copy in its bags or its mailbox, or one was sent to it). Asked on every
-- call, since a mail sent changes it.
function CaerdonItemMixin:GetRecipeOtherToonInfo()
    if self:GetCaerdonItemType() ~= CaerdonItemType.Recipe then
        return nil
    end
    if self:IsSoulbound() or self:GetBinding() == CaerdonItemBind.BindOnPickup then
        return nil
    end
    local itemData = self:GetItemData()
    if not (itemData and itemData.GetOtherToonRecipeInfo) then
        return nil
    end
    local info = itemData:GetOtherToonRecipeInfo()
    if info then
        local itemID = self:GetItemID()
        for _, toons in ipairs({ info.missing, info.tooLow }) do
            for _, toon in ipairs(toons) do
                -- Asked of that toon's client when it is next played: a copy in its bank.
                CaerdonLedger:NoteWanted(toon.name, itemID)
                toon.held = CaerdonLedger:GetHeld(toon.name, itemID)
                toon.covered = toon.held ~= nil and toon.held.covered == true
            end
        end
    end
    return info
end

-- How many of the toons lack a copy as far as the ledger knows.
local function CountWithoutCopy(toons)
    local count = 0
    for _, toon in ipairs(toons) do
        if not toon.covered then
            count = count + 1
        end
    end
    return count
end

-- A copy this toon does not hold (an auction, a vendor's, loot not taken) of something its
-- other toons could learn is no longer one to get for them once it has a copy for each toon
-- that wants one, beside the one it keeps to learn itself (author decision, 2026-11-23: as
-- the star leaves a second copy of what it learns itself). The copies it holds keep the mail
-- icon: they are the ones to send.
-- wanting: how many other toons could learn it and have no copy.
-- True where it has enough; bindingResult.spareCopies then says what it has
-- ({ bags, bank, mail, coming, total, spare, wanting }), for the tooltip.
function CaerdonItemMixin:HasEnoughToSend(wanting, bindingResult)
    if wanting <= 0 or self:IsOwnCopy() then
        return false
    end
    local itemID = self:GetItemID()
    -- How many it has decides here, so a changed count judges again (CaerdonLedger).
    CaerdonLedger:NoteCountJudged(itemID)
    local kept = bindingResult and bindingResult.ownCopies or nil
    local copies = kept or CaerdonLedger:GetOwnCopies(itemID)
    local spare = copies.total - (kept and 1 or 0)
    if spare < wanting then
        return false
    end
    if bindingResult then
        bindingResult.spareCopies = { bags = copies.bags, bank = copies.bank, mail = copies.mail,
            coming = copies.coming, total = copies.total, spare = spare, wanting = wanting }
    end
    return true
end

-- The player's other toons on this realm and what each said of an item that teaches and asks
-- for no skill (a class's spell book, a rune; see CaerdonLearners:GetItemInfo for the fields).
-- nil for an item the teaching rule does not judge, for one that cannot be handed over
-- (soulbound or bind on pickup), and when no other toon has a record. The icon, the tooltip
-- and the export use this.
-- answer: this toon's own, where the caller has it (GetCaerdonStatus); else the tooltip is read.
function CaerdonItemMixin:GetLearnerInfo(answer)
    if answer == nil then
        local teaching = self:GetItemLink() and self:GetTeachingInfo() or nil
        answer = teaching and teaching.answer or nil
    end
    if not answer then
        return nil
    end
    if self:IsSoulbound() or self:GetBinding() == CaerdonItemBind.BindOnPickup then
        return nil
    end
    return CaerdonLearners:GetItemInfo(self:GetItemID(), answer)
end

-- A quest's item this toon has given up with its factions (the quest info's givenUp: every
-- quest left for it is a turn-in for factions the toon has moved to Inactive) and that can be
-- handed over: the player's other toons that would still hand it in, each as its reputation
-- was last read (the quest info's wantedBy: { name, level, questID, factionID }). nil where
-- there is none, or the mail icon for them is switched off (Icon.ShowQuestItemsForOtherToons).
function CaerdonItemMixin:GetQuestSendInfo(questItemInfo)
    if CaerdonWardrobeConfig.Icon.ShowQuestItemsForOtherToons == false then
        return nil
    end
    if questItemInfo == nil then
        questItemInfo = self:GetQuestItemInfo()
    end
    if not questItemInfo or not questItemInfo.givenUp or not questItemInfo.wantedBy then
        return nil
    end
    if self:IsSoulbound() or self:GetBinding() == CaerdonItemBind.BindOnPickup then
        return nil
    end
    return questItemInfo.wantedBy
end

-- An item that teaches, asks for no skill and that this toon has no use for (another class's,
-- or learned): "send" where it can be handed over and another toon of the realm said it can
-- learn it, now or once it has the level, and has no copy that the ledger knows of
-- (CaerdonLedger: in its bags, in its mailbox, or sent to it). nil to leave the status.
-- Second: the learner info where it was read.
-- A copy the toon does not hold is left alone once it has one for each of those toons
-- (HasEnoughToSend; bindingResult is the verdict's, where the caller has it).
-- The switch is the one of the recipes for other toons (Icon.ShowRecipesForOtherToons): one
-- switch for all that another toon could learn (author decision, 2026-11-22).
function CaerdonItemMixin:GetLearnerStatus(answer, bindingResult)
    if CaerdonWardrobeConfig.Icon.ShowRecipesForOtherToons == false then
        return nil, nil
    end
    local info = self:GetLearnerInfo(answer)
    if info and (#info.now > 0 or #info.later > 0) then
        if self:HasEnoughToSend(#info.now + #info.later, bindingResult) then
            return nil, info
        end
        return "send", info
    end
    return nil, info
end

-- The item subclasses of the primary professions' recipes. A secondary profession (Cooking,
-- First Aid, Fishing) can be learned beside whatever the toon has, so its recipe is never
-- out of reach; a Book is not said to be any profession's. A subclass a later build adds
-- stays out until it is named here.
local primaryRecipeSubclasses
local function IsPrimaryRecipeSubclass(subClassID)
    if not primaryRecipeSubclasses then
        primaryRecipeSubclasses = {}
        local subclasses = Enum.ItemRecipeSubclass or {}
        for _, name in ipairs({ "Leatherworking", "Tailoring", "Engineering", "Blacksmithing", "Alchemy",
            "Enchanting", "Jewelcrafting", "Inscription" }) do
            if subclasses[name] then
                primaryRecipeSubclasses[subclasses[name]] = true
            end
        end
    end
    return subClassID ~= nil and primaryRecipeSubclasses[subClassID] == true
end

-- A recipe this toon cannot learn and cannot hand over: the copy is bound to it, and it is of
-- a primary profession the toon has not, with both of its primary profession slots taken
-- (Plans: Shining Mithril Helm 251395 with a tailor and alchemist). Returns whether it is,
-- and the reason in words for the export.
--   * While a slot is open the toon may yet take the profession, so nothing is said.
--   * "Has not" is the tooltip's unmet skill line with no rank of the skill saved, and the
--     client's own word for the spell the recipe teaches. A rank that is too low is not this.
--   * The player may keep such recipes for a change of profession (Icon.ShowUnlearnableRecipes).
function CaerdonItemMixin:IsRecipeOutOfReach(bindingResult)
    if self:GetCaerdonItemType() ~= CaerdonItemType.Recipe then
        return false, "no recipe"
    end
    if CaerdonWardrobeConfig.Icon.ShowUnlearnableRecipes == false then
        return false, "switched off"
    end
    if not self:IsSoulbound() then
        return false, "no copy bound to this toon"
    end
    if not bindingResult or bindingResult.alreadyKnown then
        return false, "already known"
    end
    if not (bindingResult.hasSkillRequirement and bindingResult.unusableItem) or bindingResult.needsItem or
        bindingResult.skillTooLow or bindingResult.skillRequirementMet then
        return false, "the toon has the skill it asks for, or it asks for none"
    end
    local itemLink = self:GetItemLink()
    local subClassID = itemLink and select(13, C_Item.GetItemInfo(itemLink))
    if not IsPrimaryRecipeSubclass(subClassID) then
        return false, "not a primary profession's (one that can always be learned, or a book)"
    end
    local taughtSpellID = self:GetTaughtSpellID()
    if not taughtSpellID then
        return false, "its tooltip names no spell it teaches"
    end
    if C_TradeSkillUI.IsRecipeProfessionLearned(taughtSpellID) ~= false then
        return false, "the client does not say the toon lacks its profession"
    end
    local first, second = GetProfessions()
    if not (first and second) then
        return false, "a primary profession slot is open"
    end
    return true, "bound to this toon, of a primary profession it has not, both slots taken"
end

-- A recipe item this toon has no use for: it already knows the recipe (Pattern: Woolen Reagent
-- Bag 253668 on a tailor who knows it) or cannot learn it. Returns the status that replaces
-- "collected", or nil to leave it:
--   "send":      it can still be handed over and another toon on the realm has the
--                profession and the recipe in its recorded list as one not learned
--                (CaerdonRecipe:GetOtherToonRecipeInfo), at the rank the item asks for or
--                below it, and has no copy that the ledger knows of (CaerdonLedger): mail
--                it. The same status an ingredient another toon can use gets. Not on a
--                copy the toon does not hold once it has one for each of those toons
--                (HasEnoughToSend): that copy is left as it is, and not called sellable.
--   "sellable":  this toon knows it and nobody else wants it, or every toon that does has
--                a copy; needs a vendor price.
--                Or it can neither learn it nor hand it over (IsRecipeOutOfReach): the
--                copy is bound to it and of a primary profession it has not, with both
--                primary profession slots taken.
--                Or it could learn it and the player set its profession aside for the toon
--                (bindingResult.professionSetAside; author decision): nothing to learn
--                here by the player's own word, so with nobody to send it to it is a spare
--                as a known one is.
-- For "sellable" only the client's own tooltip verdict counts as known; the name-based recipe
-- lookup cannot tell recipe ranks that share a name apart, which is fine for hiding a star or
-- picking the icon colour but not for saying "sell this". Account-bound recipes are never
-- called sellable: another toon on the account may learn them, and the saved data only covers
-- this realm.
-- Second value: which of those it is, as the verdict's rule (SPARE_RULES).
function CaerdonItemMixin:GetUnneededRecipeStatus(bindingResult)
    if self:GetCaerdonItemType() ~= CaerdonItemType.Recipe then
        return nil
    end
    local alreadyKnown = (bindingResult and bindingResult.alreadyKnown) or false
    -- Nothing in it for this toon: known, or of a profession set aside for it.
    local noUse = alreadyKnown or (bindingResult and bindingResult.professionSetAside ~= nil) or false
    if CaerdonWardrobeConfig.Icon.ShowRecipesForOtherToons ~= false then
        local otherToons = self:GetRecipeOtherToonInfo()
        if otherToons then
            -- A toon below the rank counts as well: the ledger keeps a second copy from
            -- being sent while it waits for the first.
            local wanting = CountWithoutCopy(otherToons.missing) + CountWithoutCopy(otherToons.tooLow)
            if wanting > 0 then
                if self:HasEnoughToSend(wanting, bindingResult) then
                    return nil
                end
                return "send", "recipeForToon"
            end
            if noUse and (#otherToons.unknown > 0 or #otherToons.notInList > 0) then
                -- A toon with the profession whose recipes were never recorded, or whose
                -- recorded list has no such recipe and nothing else says whether it has what
                -- the item teaches: it may need this one, so do not call it sellable, but
                -- there is nothing to claim either.
                return nil
            end
        end
    end
    -- Known or set aside, or one the toon can neither learn nor hand over.
    if not noUse and not self:IsRecipeOutOfReach(bindingResult) then
        return nil
    end
    local binding = self:GetBinding()
    if binding == CaerdonItemBind.BindOnAccount or binding == CaerdonItemBind.WarboundUntilEquip then
        return nil
    end
    local itemLink = self:GetItemLink()
    local sellPrice = itemLink and select(11, C_Item.GetItemInfo(itemLink))
    if not sellPrice or sellPrice <= 0 then
        return nil
    end
    if not self:IsSellable() then
        return nil
    end
    return "sellable", (alreadyKnown and "recipeKnown") or (noUse and "recipeSetAside") or "recipeOutOfReach"
end

-- Whether listing this item on the auction house beats vendoring it. Always returns the full
-- breakdown (see CaerdonAuctionValue:GetItemAuctionInfo); `shouldAuction` is the verdict.
function CaerdonItemMixin:GetAuctionValueInfo()
    local itemLink = self:GetItemLink()
    if not itemLink then
        return nil
    end

    local blockedReason
    local binding = self:GetBinding()
    if self:IsSoulbound() then
        blockedReason = "soulbound"
    elseif binding == CaerdonItemBind.BindOnPickup then
        blockedReason = "binds on pickup"
    elseif binding == CaerdonItemBind.BindOnAccount then
        blockedReason = "account bound"
    elseif binding == CaerdonItemBind.QuestItem then
        blockedReason = "quest item"
    end

    local _, _, _, _, _, _, _, maxStack, _, _, vendorPrice = C_Item.GetItemInfo(itemLink)
    local options
    if maxStack and maxStack > 1 then
        local quantity, quantityOf, countAgain = self:GetAuctionQuantity()
        options = {
            stackable = true,
            itemID = self:GetItemID(),
            quantity = quantity,
            quantityOf = quantityOf,
            countAgain = countAgain
        }
    end
    return CaerdonAuctionValue:GetItemAuctionInfo(itemLink, vendorPrice, blockedReason, options)
end

-- How many of a stackable item its auction verdict is made for. Everything the toon owns, bank
-- included: that is what one trip to the auction house would list. Not so for a pile in a slot
-- that is spare while other piles of the item are kept: the kept ones are not for sale, and
-- counted in they lifted the spare pile over the profit the verdict asks for. Such a pile is
-- judged on the spare piles alone:
--   a pile the item's quests leave over (CaerdonQuestPiles): what they leave over, in the bags
--     and the bank
--   an outgrown pile of potions or bandages beside piles that are kept (CaerdonFoodDrink):
--     the outgrown piles, which are carried ones
--   a pile that is both: the piles that are both
-- And the piles that make up the amount the player's item rules keep of the item
-- (CaerdonItemRules) are counted out of whichever it is, for every copy of the item: they are
-- kept, and a copy beside them is judged on what is left.
-- Returns the quantity; what it is, in words, for the export; and for spare piles a function
-- that counts them again, for the stacks watched for a change (CaerdonAuctionValue).
function CaerdonItemMixin:GetAuctionQuantity()
    local itemID = self:GetItemID()
    local itemLocation = self:GetItemLocation()
    -- How many lie in the piles the item rules keep; among: of those piles, the ones to count.
    local function KeptCount(among)
        local count = 0
        for _, pile in ipairs(itemID and CaerdonItemRules:GetKeptPiles(itemID) or {}) do
            if not among or among(pile) then
                count = count + pile.count
            end
        end
        return count
    end
    local lessKept = KeptCount() > 0 and ", less what the item rules keep" or ""
    local function Owned()
        if lessKept == "" then
            return CaerdonAuctionValue:GetOwnedQuantity(itemID), "everything owned"
        end
        local function Count()
            return math.max(1, CaerdonAuctionValue:GetOwnedQuantity(itemID) - KeptCount())
        end
        return Count(), "everything owned" .. lessKept, Count
    end
    if not (itemID and itemLocation and itemLocation:IsBagAndSlot()) then
        return Owned()
    end
    local bag, slot = itemLocation:GetBagAndSlot()

    -- As the verdict has it (GetCaerdonStatus): never so for a quest's item by its class, and
    -- with the quest icon off no pile is the quests'.
    local need
    if CaerdonWardrobeConfig.Icon.ShowQuestItems and self:GetItemTypeID() ~= Enum.ItemClass.Questitem then
        local questInfo = self:GetQuestItemInfo()
        if questInfo and questInfo.hasQuestValue and not questInfo.waitingFor and self:GetQuestPileInfo(questInfo) then
            need = questInfo.needed
        end
    end
    local outgrown = CaerdonFoodDrink:PotionPileKeyPart(itemID, bag, slot) ~= nil and
        CaerdonFoodDrink:GetSparePotionPiles(itemID) ~= nil

    if outgrown then
        local function Count()
            local count = 0
            for _, pile in ipairs(CaerdonFoodDrink:GetSparePotionPiles(itemID) or {}) do
                if (not need or CaerdonQuestPiles:IsLeftOver(itemID, need, pile.bag, pile.slot)) and
                    not CaerdonItemRules:KeyPart(itemID, pile.bag, pile.slot) then
                    count = count + pile.count
                end
            end
            return math.max(1, count)
        end
        return Count(), (need and "the outgrown piles its quests leave over" or "the outgrown piles") .. lessKept, Count
    elseif need then
        local function Count()
            return math.max(1, (CaerdonQuestPiles:GetLeftOverCount(itemID, need) or 1) - KeptCount(function(pile)
                return CaerdonQuestPiles:IsLeftOver(itemID, need, pile.bag, pile.slot)
            end))
        end
        return Count(), "the piles its quests leave over" .. lessKept, Count
    end
    return Owned()
end

function CaerdonItemMixin:IsCollectible()
    local caerdonType = self:GetCaerdonItemType()
    return caerdonType == CaerdonItemType.BattlePet or
        caerdonType == CaerdonItemType.CompanionPet or
        caerdonType == CaerdonItemType.Mount or
        caerdonType == CaerdonItemType.Housing or
        caerdonType == CaerdonItemType.Recipe or
        caerdonType == CaerdonItemType.Toy
end

function CaerdonItemMixin:GetBindingStatus(tooltipData)
    local itemID = self:GetItemID()
    local itemLink = self:GetItemLink()
    local itemData = self:GetItemData()
    local caerdonType = self:GetCaerdonItemType()

    local bindingStatus
    local needsItem = true
    local professionSetAside = nil
    local hasEquipEffect = false

    local isBindOnPickup = false
    local isBindOnUse = false
    local unusableItem = false
    local skillTooLow = false
    local foundRedRequirements = false
    local isLocked = false
    local isOpenable = false
    local raceClassRestricted = false

    local isCollectionItem = self:IsCollectible()

    local itemName, itemLinkInfo, itemRarity, itemLevel, itemMinLevel, itemType, itemSubType, itemStackCount,
    itemEquipLoc, iconFileDataID, itemSellPrice, itemClassID, itemSubClassID, bindType, expacID, itemSetID,
    isCraftingReagent = C_Item.GetItemInfo(itemLink)

    local binding = self:GetBinding()

    if binding == CaerdonItemBind.None then
        bindingStatus = ""
    elseif binding == CaerdonItemBind.BindOnPickup then
        isBindOnPickup = true
    elseif binding == CaerdonItemBind.BindOnEquip then
        bindingStatus = L["BoE"]
    elseif binding == CaerdonItemBind.WarboundUntilEquip then
        bindingStatus = L["WuE"]
    elseif binding == CaerdonItemBind.BindOnUse then
        isBindOnUse = true
        bindingStatus = L["BoE"]
    elseif binding == CaerdonItemBind.QuestItem then
        bindingStatus = ""
    elseif binding == CaerdonItemBind.BindOnAccount then
        bindingStatus = L["BoA"]
    end

    if self:IsSoulbound() then
        isBindOnPickup = true
        bindingStatus = nil
    end

    if tooltipData then
        hasEquipEffect = tooltipData.hasEquipEffect

        if tooltipData.isRelearn then
            needsItem = false
        end

        if not bindingStatus then
            bindingStatus = tooltipData.bindingStatus
        end

        if caerdonType ~= CaerdonItemType.Recipe then -- ignore red on recipes for now... should be handling correctly through the recipe checks
            if tooltipData.foundRedRequirements then  -- TODO: See about getting rid of this eventually and having specific checks (if possible)
                unusableItem = true
                if caerdonType ~= CaerdonItemType.Recipe then
                    skillTooLow = true
                end
            end
        end

        if tooltipData.isKnownSpell then
            needsItem = false
            unusableItem = true
            skillTooLow = false
        end

        isLocked = tooltipData.isLocked
        isOpenable = tooltipData.isOpenable
        raceClassRestricted = tooltipData.raceClassRestricted

        if tooltipData.supercedingSpellNotKnown then
            unusableItem = true
            skillTooLow = true
        end

        if tooltipData.requiredTradeSkillMissingOrUnleveled then
            unusableItem = true
            -- if isBindOnPickup then -- assume all unknown not needed for now
            needsItem = false
            -- end
        else
            if tooltipData.requiredTradeSkillTooLow then
                unusableItem = true
                skillTooLow = true
                needsItem = true -- still need this but need to rank up
            else
                needsItem = true
            end
        end
    end

    if not bindingStatus and (isCollectionItem or isLocked or isOpenable) then
        -- TODO: This can be useful on everything but needs to be configurable per type before doing so
        if not isBindOnPickup then
            bindingStatus = L["BoE"]
        end
    end

    if caerdonType == CaerdonItemType.Conduit then
        local conduitInfo = itemData:GetConduitInfo()
        if conduitInfo then
            needsItem = conduitInfo.needsItem
        end
    elseif caerdonType == CaerdonItemType.CompanionPet or caerdonType == CaerdonItemType.BattlePet then
        local petInfo =
            (caerdonType == CaerdonItemType.CompanionPet and itemData:GetCompanionPetInfo()) or
            (caerdonType == CaerdonItemType.BattlePet and itemData:GetBattlePetInfo())
        if petInfo then
            needsItem = petInfo.needsItem
        end
    elseif caerdonType == CaerdonItemType.Recipe then
        local recipeInfo = itemData:GetRecipeInfo()
        -- DevTools_Dump(recipeInfo)
        if (recipeInfo and recipeInfo.learned) or tooltipData.isKnownSpell then
            needsItem = false
        elseif tooltipData.canLearn or (recipeInfo and recipeInfo.canLearn) then
            -- tooltipData.canLearn is set by RestrictedSkill tooltip lines (modern recipes).
            -- recipeInfo.canLearn is from the RecipeMixin's name-based lookup and handles
            -- old-world recipes that lack RestrictedSkill lines in their tooltip data.
            needsItem = true
            -- A profession the player set aside for this toon (CaerdonToons, the Toons page)
            -- counts for nothing: its recipe is nothing to learn here, as on a toon without
            -- the profession, and the steps after the type's decide (one to send to a toon
            -- that works on it).
            local professionName = self:GetItemSubType()
            if not CaerdonToons:CountsOwnProfession(professionName) then
                needsItem = false
                professionSetAside = professionName
            end
        else
            needsItem = false
        end
    end

    -- Haven't seen a reason for this, yet, and should be handled in each type
    -- if isCollectionItem and unusableItem then
    -- 	if not isRecipe then
    -- 		needsItem = false
    -- 	end
    -- end

    return {
        bindingStatus = bindingStatus,
        needsItem = needsItem,
        -- A recipe the toon could learn, of a profession the player set aside for it: the
        -- profession's name (needsItem is false for it).
        professionSetAside = professionSetAside,
        -- Any "Equip:" line, and whether one of them is more than a plain stat (spell power and
        -- the like on WoW Forever, see IsEquipStatLine). Only the second keeps a piece.
        hasEquipEffect = hasEquipEffect,
        hasEquipEffectBeyondStats = (tooltipData and tooltipData.hasEquipEffectBeyondStats) or false,
        isBindOnPickup = isBindOnPickup,
        unusableItem = unusableItem,
        isLocked = isLocked,
        -- The item is one with a lock: its link's tooltip says "Locked", in a line of any type.
        -- Whether a copy still is locked is its slot's to say (GetCopyStatus).
        hasLockLine = (tooltipData and tooltipData.hasLockLine) or false,
        skillTooLow = skillTooLow,
        -- Red race / class requirement line: this toon can never use the item.
        raceClassRestricted = raceClassRestricted,
        -- The tooltip has a skill requirement line ("Requires Engineering (50)") that is met.
        skillRequirementMet = (tooltipData and tooltipData.skillRequirementMet) or false,
        -- The tooltip has a skill requirement line at all, met or not.
        hasSkillRequirement = (tooltipData and tooltipData.hasSkillRequirement) or false,
        -- The tooltip's upgrade line is greyed out: the piece can no longer be raised.
        upgradeLevelDisabled = (tooltipData and tooltipData.upgradeLevelDisabled) or false,
        -- The tooltip carries the client's "Already known" line.
        alreadyKnown = (tooltipData and tooltipData.isKnownSpell) or false
    }
end

-- What a use spell's text says about combining: { spellID, combineCount }, or nil for a text
-- that says nothing of it (a potion's, a food's, none at all).
local function ReadCombineText(spellID, spellDescription)
    -- local isCollectDescription = string.find(spellDescription, L["^Collect .* appearances.*"]) ~= nil
    local isCombineDescription = string.find(spellDescription, L["^Combine"]) ~= nil
    local isArrangeDescription = string.find(spellDescription, L["^Arrange %d+"]) ~= nil
    if isCombineDescription or isArrangeDescription then
        return {
            spellID = spellID,
            combineCount = tonumber((strmatch(spellDescription, L["Combine (%d+)"]) or strmatch(spellDescription, L["Arrange (%d+)"]) or 0)),
        }
    end
    return nil
end

-- A use spell whose text the client has not loaded reads as an empty description, which is the
-- answer for a spell with nothing to combine. Kept, that answer left the item without its icon
-- until something else refreshed (retail client: after a login the combine icon was missing on
-- whichever bank items' spells had not been loaded, and there after a reload). So such an
-- answer is not kept: the spell's data is asked for, once a session, and the items are drawn
-- again when a text is here that says something of combining. True while the answer is still
-- on its way.
--
-- Any other text changes nothing: until it came the item read as one with nothing to combine,
-- which is what that text makes of it. Refreshing for every text that came was a full refresh
-- for each potion, food and scroll in the bags after the game was started (WoW Forever
-- client: 19 in one login, none of them for an icon).
local function IsCopySpellLoading(spellID)
    if C_Spell.IsSpellDataCached(spellID) then
        return false
    end
    local state = copySpellLoads[spellID]
    if state == nil then
        copySpellLoads[spellID] = "asked"
        CaerdonSpellEventListener:AddCallback(spellID, function()
            copySpellLoads[spellID] = "answered"
            if ReadCombineText(spellID, C_Spell.GetSpellDescription(spellID) or "") then
                CaerdonWardrobe:RefreshItems("spell text", "spell " .. tostring(spellID))
            end
        end, function()
            -- The client has no data for it: the empty description is the answer after all.
            copySpellLoads[spellID] = "answered"
        end)
        -- The client may have answered from inside the call.
        state = copySpellLoads[spellID]
    end
    return state == "asked"
end

-- What an item's use spell says about combining, which follows from the link: false for an item
-- with no such spell. Kept until the status cache is wiped (copySpellCache, at the top).
local function GetCopySpellFacts(itemLink)
    local facts = copySpellCache[itemLink]
    if facts == nil then
        facts = false
        local spellName, spellID = C_Item.GetItemSpell(itemLink)
        if spellID then
            if spellID == 433080 or spellID == 439058 then -- Breaking Down / Attuning Stone Wing (if in bags)
                -- TODO: Better to figure out a way to identify spells that create currency if possible
                facts = { spellID = spellID, makesCurrency = true }
            else
                local spellDescription = C_Spell.GetSpellDescription(spellID) or ""
                if spellDescription == "" and IsCopySpellLoading(spellID) then
                    return false
                end
                facts = ReadCombineText(spellID, spellDescription) or false
            end
        end
        copySpellCache[itemLink] = facts
    end
    return facts
end

-- What a lock with nothing behind it replaces (GetCopyStatus).
local LOCK_REPLACES = { [""] = true, collected = true, oldexpansion = true }

-- The part of the status that belongs to one copy of an item in its bag slot: something to
-- open, locked, readable, refundable, or a stack that can be combined. GetCaerdonStatus keeps
-- its verdict per link, and none of this follows from the link, so it is added here, after the
-- cache lookup, on every call. Otherwise a verdict first asked for outside the bags (the mail,
-- a loot window, a vendor) would stand for the copy in the bags, and two copies in different
-- states would share one.
--
-- The quest icon stays on a copy that can be read: that the item belongs to a quest says more
-- than that it has text, and what can be read is what gets sold or deleted unread. That it can
-- be read is the second value then ("readable"), which the drawing puts on the quest icon as
-- its small mark. The readable icon is back once every quest known for the item is behind the
-- toon. An item that starts a quest (verdictMark "quest": the star or the grey gear with the
-- quest icon as its small mark) keeps that the same way, and its one small mark is the quest's.
--
-- A lock with nothing behind it (a rogue's practice lock: no loot by the client's word) is
-- locked until it is picked, but only where the item would show nothing else to act on: there
-- is nothing in it to lose, so a quest that takes it, a sale or a mail says more.
function CaerdonItemMixin:GetCopyStatus(mogStatus, bindingResult, verdictMark)
    if not self:HasItemLocationBankOrBags() then
        return mogStatus
    end

    local copyMark = nil

    local itemLocation = self:GetItemLocation()

    local bag, slot = itemLocation:GetBagAndSlot()

    local containerID = bag
    local containerSlot = slot

    local itemCount, locked, quality, readable, lootable
    local containerItemInfo = C_Container.GetContainerItemInfo(containerID, containerSlot)
    if containerItemInfo then
        itemCount = containerItemInfo.stackCount
        locked = containerItemInfo.isLocked
        quality = containerItemInfo.quality
        readable = containerItemInfo.isReadable
        lootable = containerItemInfo.hasLoot
    end

    if lootable then
        -- A cooldown on the container is not looked at: the client draws its own spiral on the
        -- button. (A test for one stood here since 2018 and could never be true.)
        local isLocked = IsBagSlotLocked(containerID, containerSlot)
        if isLocked == nil then
            isLocked = bindingResult.isLocked
        end
        if isLocked then
            mogStatus = "locked"
        else
            mogStatus = "openable"
        end
    elseif bindingResult and bindingResult.hasLockLine and LOCK_REPLACES[mogStatus or ""] and
        IsBagSlotLocked(containerID, containerSlot) then
        mogStatus = "locked"
    elseif readable then
        if mogStatus == "quest" then
            copyMark = "readable"
        elseif verdictMark ~= "quest" then
            mogStatus = "readable"
        end
    else
        local isEquipped = false
        local money, itemCount, refundSec, currencyCount, hasEnchants
        if C_Container and C_Container.GetContainerItemPurchaseInfo then
            local info = C_Container.GetContainerItemPurchaseInfo(bag, slot, isEquipped)
            money = info and info.money
            itemCount = info and info.itemCount
            refundSec = info and info.refundSeconds
            currencyCount = info and info.currencyCount
            hasEnchants = info and info.hasEnchants
        else
            money, itemCount, refundSec, currencyCount, hasEnchants = GetContainerItemPurchaseInfo(bag, slot,
                isEquipped)
        end
        if refundSec then
            mogStatus = "refundable"
        end
    end

    -- TODO: C_Item.GetItemLearnTransmogSet

    local spellFacts = GetCopySpellFacts(self:GetItemLink())
    if spellFacts then
        if spellFacts.makesCurrency then
            mogStatus = "own"
        else
            local CheckUsable = C_Spell and C_Spell.IsSpellUsable or IsUsableSpell
            local currentStackCount = C_Item.GetStackCount(itemLocation)
            local combineCount = spellFacts.combineCount
            if combineCount > 1 then
                mogStatus = "canCombine"
                if combineCount <= currentStackCount then
                    mogStatus = "readyToCombine"
                end
            elseif CheckUsable(spellFacts.spellID) then
                mogStatus = "readyToCombine"
            else
                mogStatus = "canCombine"
            end
        end
    end

    if copyMark and mogStatus ~= "quest" then
        copyMark = nil
    end
    return mogStatus, copyMark
end

-- A quest's item no quest is known for, whose own required level is beyond the range of levels
-- the player chose for quests still to come: the level is all that says how far off its quest
-- is (the two halves of a book that starts a quest at 50, on an auction). Second value: the
-- level it asks for.
function CaerdonItemMixin:IsQuestItemBeyondRange()
    local link = self:GetItemLink()
    local minLevel = link and select(5, C_Item.GetItemInfo(link))
    if type(minLevel) ~= "number" or minLevel <= 0 then
        return false, minLevel
    end
    return minLevel > (UnitLevel("player") or 0) + CaerdonQuestItems:GetUpcomingLevelWindow(), minLevel
end

-- Whether this is a copy the toon holds: one that lies in a slot of its own (bags, bank,
-- worn), or one a window says is the toon's (extraData.ownCopy: its mailbox).
function CaerdonItemMixin:IsOwnCopy()
    return self:IsItemInPlayersControl() == true or (self.extraData ~= nil and self.extraData.ownCopy == true)
end

-- The classes of what is learned by using it up: a recipe, a class's spell book (class
-- Recipe), a rune (class Consumable).
local function IsLearnedByUse(classID)
    return classID == Enum.ItemClass.Recipe or classID == Enum.ItemClass.Consumable
end

-- The key of an item's entry in the status cache: its link, and whatever else about this copy
-- changes the verdict or the transmog info kept with it. Copies with one key are served one
-- entry, whichever of them was judged first.
local function StatusCacheKey(item, itemLink)
    local key = item:IsSoulbound() and (itemLink .. "|B") or itemLink
    -- Whether a piece can be recrafted is asked of the copy (its GUID), and that keeps it from
    -- being called junk. A bare link has no copy to ask, so a crafted piece that lies somewhere
    -- does not share an entry with its link (the mail, a buyback row, a chat link). A crafted
    -- piece's link ends in its maker's GUID.
    if itemLink:find(":Player-", 1, true) and item:IsItemInPlayersControl() then
        key = key .. "|c"
    end
    -- Whether the Catalyst takes a piece is asked of the copy as well, and it decides whether
    -- the piece is a look to learn. Only a season's armor in a slot the Catalyst takes.
    if CaerdonTransformLooks:MayBeConverted(item, itemLink) then
        key = key .. "|x"
    end
    -- Which equipment sets hold a piece is asked of the copy too, and it decides the binding
    -- text and whether the piece is judged a spare. So of two copies with one link, the one a
    -- set names has an entry of its own, and so has each of two sets' copies.
    -- Only of something that can be worn: nothing else is in a set, and the asking is not
    -- free (the sets are walked once for every frame in which anything asks). It was asked of
    -- every item, a bank's 213 for its 60 pieces of equipment. Both clients answer
    -- "INVTYPE_NON_EQUIP_IGNORE" for what cannot be worn, and not an empty text (seen in the
    -- recordings of both; a first try that went by the empty text asked of everything still).
    local equipLocation = item:GetEquipLocation()
    local equipmentSets = equipLocation ~= nil and equipLocation ~= "INVTYPE_NON_EQUIP_IGNORE" and
        CaerdonEquipment:GetEquipmentSetsOf(item) or nil
    if equipmentSets then
        key = key .. "|e" .. table.concat(equipmentSets, "\1")
    end
    -- A copy the toon does not hold of something it learns by using it has no star while it
    -- has a copy already (GetCaerdonStatus), and the copy it holds keeps its own. So the two
    -- do not share an entry.
    if IsLearnedByUse(select(6, C_Item.GetItemInfoInstant(itemLink))) and not item:IsOwnCopy() then
        key = key .. "|f"
    end
    -- Which quest a copy starts is the client's word for the copy in its bag slot, and makes
    -- it one to act on where no quest data names the quest. A copy the client names a quest
    -- for does not share an entry with the bare link (the mail, an auction).
    -- Nor does a copy in a slot the client names no quest for, of an item the quest data has
    -- as one that starts a quest: that copy has the quest icon with no star, and the bare
    -- link goes by the data.
    local slotQuestInfo = item:GetSlotQuestInfo()
    if slotQuestInfo and type(slotQuestInfo.questID) == "number" and slotQuestInfo.questID > 0 then
        key = key .. "|q" .. tostring(slotQuestInfo.questID)
    elseif slotQuestInfo and select(2, CaerdonQuestItems:GetIndexedQuests(item:GetItemID())) then
        key = key .. "|q0"
    end
    -- A stackable item's auction verdict depends on how many are owned.
    if CaerdonWardrobeConfig.Icon.ShowAuctionValue then
        local maxStack = select(8, C_Item.GetItemInfo(itemLink))
        if maxStack and maxStack > 1 then
            key = key .. "|n" .. CaerdonAuctionValue:GetOwnedQuantity(item:GetItemID())
        end
    end
    -- What a window knows about this copy beyond its link and passes in (an auction row's
    -- item level and suffix, the source a set or dressing room entry stands for) decides the transmog
    -- info, so two rows that share a link do not share an entry.
    local extraData = item.extraData
    if extraData then
        if extraData.appearanceSourceID then
            key = key .. "|s" .. tostring(extraData.appearanceSourceID)
        end
        if extraData.overrideItemLevel then
            key = key .. "|l" .. tostring(extraData.overrideItemLevel)
        end
        if extraData.keySuffix then
            key = key .. "|k" .. tostring(extraData.keySuffix)
        end
    end
    local itemLocation = item:GetItemLocation()
    -- A pile of a healing or mana potion, or of a bandage, that is outgrown while other piles
    -- of the same one are kept (CaerdonFoodDrink.lua) does not share an entry with those.
    if (CaerdonWardrobeConfig.Icon.ShowOutgrownPotions or CaerdonWardrobeConfig.Icon.ShowOutgrownBandages) and
        itemLocation and itemLocation:IsBagAndSlot() then
        local potionPart = CaerdonFoodDrink:PotionPileKeyPart(item:GetItemID(), itemLocation:GetBagAndSlot())
        if potionPart then
            key = key .. potionPart
        end
    end
    -- A spare bag in a slot that the bank has a place for is no spare, and another of its link
    -- may be one, or have another kind of place (CaerdonBagSlots.lua).
    if itemLocation and itemLocation:IsBagAndSlot() then
        local bagPart = CaerdonBagSlots:KeyPart(item:GetItemID(), itemLocation:GetBagAndSlot())
        if bagPart then
            key = key .. bagPart
        end
    end
    -- The weapon in a slot that is the one to train its skill with is kept, and another of
    -- its link is not, nor is the bare link (CaerdonWeaponSkills.lua).
    if itemLocation and itemLocation:IsBagAndSlot() then
        local weaponPart = CaerdonWeaponSkills:KeyPart(item:GetItemID(), itemLocation:GetBagAndSlot())
        if weaponPart then
            key = key .. weaponPart
        end
    end
    -- A pile in a slot that makes up the amount the player's item rules keep of its item is
    -- never one to sell or to send, and another pile of the item is judged as before
    -- (CaerdonItemRules.lua).
    if itemLocation and itemLocation:IsBagAndSlot() then
        local keepPart = CaerdonItemRules:KeyPart(item:GetItemID(), itemLocation:GetBagAndSlot())
        if keepPart then
            key = key .. keepPart
        end
    end
    -- A practice lock that has been picked is one to sell, and one still locked is not: the
    -- link is the same.
    if IsPickedPracticeLock(item) then
        key = key .. "|u"
    end
    -- A Waylaid Crate, and what the toon's crates take, where a copy that lies in no slot of
    -- the toon's is judged another way than one that does (CaerdonCrates.lua).
    local cratePart = CaerdonCrates:KeyPart(item:GetItemID(), itemLocation ~= nil and itemLocation:IsBagAndSlot())
    if cratePart then
        key = key .. cratePart
    end
    -- A pile the item's quests leave over is judged without them, and the piles they need
    -- keep the quest icon. Last in the key: the verdict that finds a pile left over adds the
    -- mark itself, for the first of them judged after a refresh (GetCaerdonStatus).
    if itemLocation and itemLocation:IsBagAndSlot() then
        local pilePart = CaerdonQuestPiles:KeyPart(item:GetItemID(), itemLocation:GetBagAndSlot())
        if pilePart then
            key = key .. pilePart
        end
    end
    return key
end

-- nil for an item with no link and for a Pet Cage, which is judged anew every time. For the
-- test addon, whose contract compares the copies that share an entry.
function CaerdonItemMixin:GetStatusCacheKey()
    local itemLink = self:GetItemLink()
    if not itemLink or IsPetCage(self) then
        return nil
    end
    return StatusCacheKey(self, itemLink)
end

-- The link's tooltip, asked of the client. A method of its own so that the counters can say
-- what the asking costs apart from the rest of a verdict (CaerdonCounters:Attach): it was
-- counted with GetTooltipData before the status took it over, and with nothing after.
function CaerdonItemMixin:GetLinkTooltip(itemLink)
    return C_TooltipInfo and C_TooltipInfo.GetHyperlink(itemLink) or nil
end

-- Where it is not ready, the second value says what it waits for in words (for the counters),
-- and the third names it for the queue, which asks this button again when that has come and
-- not when anything has (CaerdonWardrobe:RetryWaitingFor): a tooltip's instance as a number,
-- "item:<ID>" for a set piece's data, "conversion:<GUID>" for the client's word on a copy,
-- "gear" for the pieces it is compared with, "quest:<ID>" for the client's word on a quest.
-- nil where nothing says when (the timer asks).
-- Returns isReady, mogStatus, bindingStatus, bindingResult, transmogInfo, smallMark. transmogInfo
-- is what GetTransmogInfo() said when the verdict was made (equipment only, otherwise nil); it
-- is shared by every copy the cache entry stands for, so read it and do not ask the item data
-- again. smallMark is what the item is beside its status, for the small mark on its icon. On
-- the quest icon: "sellable" or "auction" from the verdict (a quest that can be done again
-- still takes an item with nothing else to it), or else "readable" for this copy in its bag
-- slot (GetCopyStatus). On the star or the grey gear: "quest" for an item that starts a quest
-- the toon has neither done nor taken.
--
-- feature and locationInfo are for a Pet Cage alone: its link is the same for every pet, so
-- the tooltip of the place it lies in is asked of the feature (FeatureMixin:GetTooltipData).
-- Every other item is judged from its link's tooltip.
function CaerdonItemMixin:GetCaerdonStatus(feature, locationInfo)
    local itemLink = self:GetItemLink()
    if not itemLink then
        -- Requiring an itemLink for now unless I find a reason not to
        if CaerdonCounters.on then CaerdonCounters:Mark("no link") end
        return
    end

    -- Pet Cage results depend on feature/location so they can't be cached by itemLink alone
    local isPetCage = IsPetCage(self)
    local statusCacheKey
    if not isPetCage then
        statusCacheKey = StatusCacheKey(self, itemLink)
        local cached = statusCache[statusCacheKey]
        if cached then
            if CaerdonCounters.on then CaerdonCounters:Mark("cache hit") end
            local copyStatus, copyMark = self:GetCopyStatus(cached[2], cached[4], cached[6])
            return cached[1], copyStatus, cached[3], cached[4], cached[5],
                (copyStatus == cached[2] and cached[6]) or copyMark
        end
    end

    local data = nil
    if isPetCage then
        -- Where the feature has nothing for the place, the link's tooltip below is all there is.
        data = C_TooltipInfo and feature and feature:GetTooltipData(self, locationInfo) or nil
    end

    -- The link's tooltip is asked for here and not inside GetTooltipData, so that the one answer
    -- also serves the equipment code, which reads the PVP floor from it (GetTransmogInfo).
    local linkTooltip = nil
    if not data then
        linkTooltip = self:GetLinkTooltip(itemLink)
        data = linkTooltip
    end

    local tooltipData = self:GetTooltipData(data)

    if tooltipData and tooltipData.isRetrieving then -- Tooltip data isn't loaded yet....
        if CaerdonCounters.on then CaerdonCounters:Mark("tooltip not ready") end
        -- Don't cache: result will change once tooltip data loads. Third: the tooltip's
        -- instance, by which the client says that what it was looking up is there
        -- (TOOLTIP_DATA_UPDATE; CaerdonWardrobe:RetryWhenTooltipComes).
        return false, "its tooltip", type(data) == "table" and data.dataInstanceID or nil
    end

    local itemID = self:GetItemID()
    local caerdonType = self:GetCaerdonItemType()
    local itemData = self:GetItemData()
    local itemLocation = self:GetItemLocation()
    local isArtifactItem = false

    local bindingResult = self:GetBindingStatus(tooltipData)
    local bindingStatus = bindingResult.bindingStatus
    local playerCanEquipItem = not bindingResult.unusableItem
    local playerCanEquipItem = not bindingResult.unusableItem

    -- The player's item rules (CaerdonItemRules.lua): an item that is kept, or of one with an
    -- amount the piles in the bags that make the amount up, is never one to sell or to send. Each rule
    -- that would say so goes through Spare, which leaves the status as it was for a kept one:
    -- the item shows what it would without that rule.
    -- The rule that did say so is kept with the verdict (bindingResult.spareRule, one of
    -- SPARE_RULES), for whatever lists the items to sell or to send and says why of each; for
    -- a kept one the first rule that was held back (bindingResult.keptFrom).
    local keepInfo = self:GetItemRuleInfo()
    local isKept = keepInfo ~= nil and keepInfo.isKept == true
    -- A copy the player's rule says to sell or to mail ("sell", "mail"): it is judged like
    -- any other up to the quests, and then is what the rule says.
    local forcedRule = keepInfo ~= nil and keepInfo.forced or nil
    local function Spare(status, rule, before)
        if isKept then
            bindingResult.keptFrom = bindingResult.keptFrom or rule
            return before
        end
        bindingResult.spareRule = rule
        return status
    end

    local itemName, itemLinkInfo, itemRarity, itemLevel, itemMinLevel, itemType, itemSubType, itemStackCount,
    itemEquipLoc, iconFileDataID, itemSellPrice, itemClassID, itemSubClassID, bindType, expacID, itemSetID,
    isCraftingReagent = C_Item.GetItemInfo(itemLink)

    -- A piece of an item set: what its tooltip shows of the set's bonuses is kept for the
    -- tooltip line about bonuses gained and lost (CaerdonSetBonuses). No part of the verdict.
    if itemSetID and linkTooltip then
        CaerdonSetBonuses:NoteTooltip(itemSetID, linkTooltip)
    end

    local playerLevel = UnitLevel("player")

    local mogStatus = ""
    local isReady = true
    -- The look a piece gains at the Catalyst could not be told: the data of the set's piece is
    -- not in the client's cache just now (CaerdonTransformLooks, pending). No verdict then.
    local lookPending = false
    -- The equipment branch's transmog info, kept with the verdict and returned.
    local statusTransmogInfo = nil
    -- This toon's answer for an item the teaching rule judged (LearnableByTeachingLine), and
    -- the spell the item teaches.
    local teachingAnswer, teachingSpell = nil, nil

    if not self:IsCollectible() and caerdonType ~= CaerdonItemType.Conduit and caerdonType ~= CaerdonItemType.Equipment then
        local expansionID = expacID
        if expansionID and expansionID >= 0 and expansionID < GetExpansionLevel() then
            local shouldShowExpansion = false

            if expansionID > 0 or CaerdonWardrobeConfig.Icon.ShowOldExpansion.Unknown then
                if isCraftingReagent and CaerdonWardrobeConfig.Icon.ShowOldExpansion.Reagents then
                    shouldShowExpansion = true
                elseif self:GetHasUse() and CaerdonWardrobeConfig.Icon.ShowOldExpansion.Usable then
                    shouldShowExpansion = true
                elseif not isCraftingReagent and not self:GetHasUse() and CaerdonWardrobeConfig.Icon.ShowOldExpansion.Other then
                    shouldShowExpansion = true
                end
            end

            if shouldShowExpansion then
                mogStatus = "oldexpansion"
            end
        end
    end

    local isQuestItem = itemClassID == Enum.ItemClass.Questitem
    -- Items of any class that an unfinished quest takes (a vendor drink, cloth, a crafted
    -- weapon). Applied after the type-specific status below, which would otherwise overwrite it.
    local hasQuestValue = false
    -- A Quest-class item has the quest icon by its class, until every quest known for it is
    -- behind the toon (turned in, or never to be taken): then it is judged as what is left of
    -- it. One no quest is known for keeps the icon, since nothing says it is done with: not
    -- that it looks like an item no quest takes either (IsQuestItemOfNoQuest). That
    -- is asked with the quest icon off too: what is left of the item does not hang on it.
    local questsOver = false
    -- Among them one that can be done again and was set aside (the item was handed over by a
    -- quest that is done): the quest icon stays, with what is left of the item as the small
    -- mark on it, since that quest can still take it.
    local questRepeats = false
    -- One given up with its factions that another of the player's toons would still hand in
    -- (GetQuestSendInfo): one to send where it would be one to sell.
    local questSendTo = nil
    -- The item starts a quest the toon has neither done nor taken, and that is all its quests
    -- have left for it (the quest info's starts): one to act on, applied where quest value is.
    local questStarter = nil
    -- A Waylaid Crate, as the plan for the toon's crates has it; applied where quest value is.
    local crateInfo, crateHeld = self:GetCrateInfo()
    if isQuestItem or CaerdonWardrobeConfig.Icon.ShowQuestItems then
        local questItemInfo = self:GetQuestItemInfo()
        -- The client was asked about one of its quests and nothing else says whether that
        -- quest is trivial: not ready, and asked again when the answer is in (the quest
        -- client names the quest to the queue), so no icon is drawn to be taken away.
        if questItemInfo ~= nil and questItemInfo.waitingFor and CaerdonWardrobeConfig.Icon.ShowQuestItems then
            return false, "the client's word on a quest", "quest:" .. tostring(questItemInfo.waitingFor)
        end
        -- So is one whose every quest left is a turn-in for factions the toon has moved to
        -- Inactive (givenUp): the player's own word that the toon is done with them.
        questsOver = isQuestItem and questItemInfo ~= nil and
            (questItemInfo.isOver == true or questItemInfo.givenUp == true)
        questSendTo = questsOver and self:GetQuestSendInfo(questItemInfo) or nil
        questRepeats = questsOver and questItemInfo.repeatableLeft == true and
            CaerdonWardrobeConfig.Icon.ShowQuestItems == true
        if CaerdonWardrobeConfig.Icon.ShowQuestItems then
            hasQuestValue = questItemInfo ~= nil and questItemInfo.hasQuestValue == true
            -- Its quests take a known number of it, and other piles the toon holds make that
            -- up: this pile is judged as though no quest took the item, and has an entry of
            -- its own for it. Not for a quest's item by its class, which has the quest icon
            -- whatever its quests take.
            if hasQuestValue and not isQuestItem and self:GetQuestPileInfo(questItemInfo) then
                hasQuestValue = false
                if statusCacheKey and statusCacheKey:sub(-2) ~= "|p" then
                    statusCacheKey = statusCacheKey .. "|p"
                end
            end
            questStarter = questItemInfo ~= nil and questItemInfo.starts or nil
            -- Not where the item's own tooltip has its class or race line unmet: the client
            -- names the quest a copy starts whoever holds the copy, and this toon cannot use
            -- the item to start it (another class's token in the warband bank, retail).
            if questStarter and bindingResult and bindingResult.raceClassRestricted then
                questStarter = nil
            end
            -- By its class, unless the player's own options keep every quest left for it out
            -- (beyond the range of levels chosen, or trivial): in the bags as on an auction.
            -- One no quest is known for goes by the level the item itself asks for.
            if isQuestItem and not questsOver and
                not (questItemInfo ~= nil and questItemInfo.keptOutByOptions == true) and
                not (questItemInfo == nil and self:IsQuestItemBeyondRange()) then
                mogStatus = "quest"
            end
        end
    end

    if caerdonType == CaerdonItemType.CompanionPet or caerdonType == CaerdonItemType.BattlePet then
        local petInfo =
            (caerdonType == CaerdonItemType.CompanionPet and itemData:GetCompanionPetInfo()) or
            (caerdonType == CaerdonItemType.BattlePet and itemData:GetBattlePetInfo())
        if (petInfo and petInfo.needsItem) or tooltipData.canLearn then
            if bindingResult.unusableItem then
                mogStatus = "other"
            else
                mogStatus = "own"
            end
        end
    elseif caerdonType == CaerdonItemType.Conduit then
        if bindingResult.needsItem then
            local conduitInfo = itemData:GetConduitInfo()
            if conduitInfo and conduitInfo.isUpgrade then
                mogStatus = "upgradeNonEquipment"
            else
                mogStatus = "own"
            end
        elseif tooltipData.canLearn then
            if bindingResult.skillTooLow then
                mogStatus = "lowSkill"
            else
                mogStatus = "own"
            end
        end
    elseif caerdonType == CaerdonItemType.Consumable then
        local consumableInfo = itemData:GetConsumableInfo()
        if consumableInfo.isNotReady then
            -- Transmog source data not yet available; defer to avoid caching a wrong result.
            isReady = false
            return isReady, "the collection's answer"
        end
        if consumableInfo.needsItem then
            -- Use canEquip instead of validForCharacter to handle ensembles with cross-class sources
            if consumableInfo.canEquip then
                mogStatus = "own"
            else
                mogStatus = "other"
            end
        elseif consumableInfo.lowSkillItem then
            mogStatus = "lowSkill"
        elseif consumableInfo.lowSkillPlusItem then
            mogStatus = "lowSkillPlus"
        elseif consumableInfo.otherNoLootItem then
            mogStatus = "otherNoLoot"
        elseif consumableInfo.ownPlusItem then
            -- Completionist - has collectible items for own class but not the primary purpose
            -- Example: Mail ensemble with cloak for a cloth wearer
            mogStatus = "ownPlus"
        elseif consumableInfo.otherNeedsItem then
            mogStatus = "other"
        elseif tooltipData.canCombine then
            mogStatus = "canCombine"
            if tooltipData.readyToCombine then
                mogStatus = "readyToCombine"
            end
            -- TODO: Keep an eye on this - should be able to incorporate info GetConsumableInfo as needed
            -- elseif tooltipData.canLearn then
            -- 	if bindingResult.skillTooLow then
            -- 		mogStatus = "lowSkill"
            -- 	else
            -- 		mogStatus = "own"
            -- 	end
        else
            -- Something that teaches this toon a spell it does not know (a rune).
            local learnable
            learnable, teachingAnswer = LearnableByTeachingLine(tooltipData)
            teachingSpell = tooltipData.teachesSpell
            mogStatus = learnable or "collected"
        end
    elseif caerdonType == CaerdonItemType.Currency then
        local currencyInfo = itemData:GetCurrencyInfo()
        if currencyInfo.needsItem then
            mogStatus = "own"
        elseif currencyInfo.otherNeedsItem then
            mogStatus = "other"
        end
    elseif caerdonType == CaerdonItemType.Housing then
        local housingInfo = itemData and itemData.GetHousingInfo and itemData:GetHousingInfo()
        if housingInfo then
            if housingInfo.isPending then
                -- Defer icon decisions until housing data finishes loading so we don't show locks erroneously.
                isReady = false
                return isReady, "housing data"
            end

            local isServiceItem = housingInfo.isServiceItem
            local isDye = housingInfo.isDye

            -- Dyes are one-time-use consumables, not collectible — skip icon entirely.
            if not isDye then
                local treatAsUnowned = housingInfo.isUnowned
                if isServiceItem and bindingResult and bindingResult.alreadyKnown then
                    -- A service item that teaches something (the Harvesting Hatchet's "Find
                    -- Lumber") and whose tooltip says the toon knows it: nothing to get from it,
                    -- wherever the copy lies. The counts cannot say that; a copy in the warband
                    -- bank is not even counted.
                elseif treatAsUnowned then
                    mogStatus = "own"
                else
                    local atCap = housingInfo.maxStack and housingInfo.maxStack > 0 and
                        housingInfo.totalOwned >= housingInfo.maxStack
                    if not atCap or housingInfo.totalOwned == 0 then
                        mogStatus = "housingOwned"
                    end
                end
            end
        end
    elseif caerdonType == CaerdonItemType.Equipment then
        local sameLevelBehavior = CaerdonWardrobeConfig.Icon.SameLevelBehavior or "none"
        local transmogInfo = itemData:GetTransmogInfo(linkTooltip)
        if transmogInfo then
            if transmogInfo.isNotReady then
                isReady = false
                if transmogInfo.comparedGearMissing then
                    -- "gear": what the equipment code asks the queue to listen for (ComparedPieceThere).
                    return isReady, "the data of gear it is compared with", "gear"
                end
                return isReady, "the collection's answer"
            end
            statusTransmogInfo = transmogInfo
            if transmogInfo.canEquipForPlayer == nil then
                transmogInfo.canEquipForPlayer = playerCanEquipItem
            end
            -- The red-text tooltip scan is authoritative for "can this toon equip it right now".
            -- The transmog source APIs report mail as usable for a low-level hunter (the class can
            -- eventually collect the appearance), so without this an unequippable piece gets an
            -- upgrade arrow. Level-only shortfalls keep the upgradeLowSkill path via hasMetRequirements.
            local isUpgrade = transmogInfo.isUpgrade
            if bindingResult.unusableItem then
                transmogInfo.canEquipForPlayer = false
                -- Said in its own field for the equal-level test here and in the drawing:
                -- canEquipForPlayer is read there with canEquip as its fallback, which is true
                -- for such a piece (the class can use it one day).
                transmogInfo.unusableNow = true
                if transmogInfo.hasMetRequirements then
                    isUpgrade = nil
                end
            end
            -- The upgrade verdict as it is used below, kept for the caller: when a look to learn
            -- ends up as the status, the icon still gets a small upgrade arrow on it.
            bindingResult.upgradeStatus = isUpgrade and
                (transmogInfo.hasMetRequirements and "upgrade" or "upgradeLowSkill") or nil
            if transmogInfo.isArtifactItem then
                isArtifactItem = true
            end
            -- An uncollected appearance the class can use while the collect APIs say "nobody can
            -- collect this": on WoW Forever, cloth on a hunter (Spellbinder Vest 2969, wearable,
            -- nothing red in the tooltip) and mail on a hunter under 40 (red armor type). That
            -- used to read as "collected" and then "sellable". Selling the piece to a vendor
            -- teaches the appearance straight away (confirmed in game on WoW Forever), so it is
            -- learnable now, whether or not the toon can wear it yet.
            --
            -- A piece the class has no proficiency for at all (a wand on a hunter, Blazing Wand
            -- 5212) is also learned by selling it: the source reports ItemProficiency and both
            -- collect APIs say no. The API names the reason itself, so no red text is required.
            -- It is "other", not "own": "own" is strictly for appearances this toon can transmog
            -- into, and a hunter never can use a wand's.
            local learnableLaterStatus
            if transmogInfo.validSourceNotCollectable then
                if not transmogInfo.validSourceNotCollectableKnownLook then
                    learnableLaterStatus = "own"
                elseif CaerdonWardrobeConfig.Icon.ShowLearnable.SameLookDifferentItem then
                    learnableLaterStatus = "ownPlus"
                end
            elseif transmogInfo.proficiencySourceNotCollectable then
                if not transmogInfo.proficiencySourceNotCollectableKnownLook then
                    learnableLaterStatus = "other"
                elseif CaerdonWardrobeConfig.Icon.ShowLearnable.SameLookDifferentItem then
                    learnableLaterStatus = "otherPlus"
                end
            end
            -- Where a piece whose own look is known is taken for a look it would gain: raised
            -- on its upgrade track, or converted at the Catalyst (CaerdonTransformLooks). nil
            -- where there is none. Kept on the transmog info (transformLook, with route and
            -- secondRoute) for the drawing, which has an icon for each of the two places,
            -- and for the export.
            --
            -- Where the player does not want these marked (Icon.ShowLooksAfterChange), nothing
            -- is asked. Nor for a gear set's piece: the set keeps it from being sold and it
            -- shows the set's own mark. It is marked once it is out of every set (a set's
            -- change refreshes the icons).
            local function FindLookRoute()
                if CaerdonWardrobeConfig.Icon.ShowLooksAfterChange == false or itemData:GetEquipmentSets() then
                    return nil
                end
                -- What the client answered is kept with the verdict (transformLookWhy, and
                -- when): the export asks afresh, and what the client says then is not what
                -- it said when the verdict was made.
                local why = {}
                local transformLook = self:GetTransformLookInfo(transmogInfo.sourceID,
                    bindingResult.upgradeLevelDisabled, why)
                transmogInfo.transformLook = transformLook
                transmogInfo.transformLookWhy, transmogInfo.transformLookAt = why, GetTime()
                if transformLook and transformLook.pending then
                    -- What it waits for, where the look's code names it (a key), else true.
                    lookPending = transformLook.pending
                    return nil
                end
                -- The Catalyst's answer is for this toon. A look gained by raising the piece
                -- counts where the toon's class can use it.
                local route, secondRoute = CaerdonTransformLooks:GetRoute(transformLook,
                    CaerdonWardrobeConfig.Icon.ShowLearnable.SameLookDifferentItem, transmogInfo.canEquip)
                if route then
                    transformLook.route, transformLook.secondRoute = route, secondRoute
                end
                return route
            end
            if transmogInfo.isTransmog then
                if transmogInfo.needsItem then
                    -- A look the toon can collect is one to learn now, whatever the piece asks
                    -- for (a level, a standing): selling the piece to a vendor teaches its look,
                    -- with nothing put on, in both clients (author decision, 2026-11-19, from
                    -- play; no export shows a sale of a piece above the toon's level, and one
                    -- that taught nothing would bring "lowSkill" back here). Until then such a
                    -- look was one for later, the gear, by its level or any red line.
                    if not transmogInfo.isCompletionistItem then
                        mogStatus = "own"
                    elseif CaerdonWardrobeConfig.Icon.ShowLearnable.SameLookDifferentItem then
                        mogStatus = "ownPlus"
                    end
                elseif transmogInfo.otherNeedsItem then
                    -- Another toon can learn it. isCompletionistItem here: the look is already
                    -- known from a source this toon cannot use, which is the best sign there is
                    -- that the toon who would learn this one has the look. That makes it a Plus
                    -- whether or not this toon could wear the piece (a shield on a mage used to
                    -- read "other" whatever was known). Known only from a source this toon can
                    -- use, it stays "other": the other toon may well not have the look.
                    if not transmogInfo.isCompletionistItem then
                        mogStatus = "other"
                    elseif CaerdonWardrobeConfig.Icon.ShowLearnable.SameLookDifferentItem then
                        mogStatus = "otherPlus"
                    end
                elseif learnableLaterStatus then
                    mogStatus = learnableLaterStatus
                elseif isUpgrade then
                    if transmogInfo.hasMetRequirements then
                        mogStatus = "upgrade"
                    else
                        mogStatus = "upgradeLowSkill"
                    end
                    -- An upgrade stays one, and its arrow stands. Where the arrow is not
                    -- drawn (switched off, or not shown by a window) the drawing puts the
                    -- mark for a look to gain in its place, so that is worked out here too.
                    FindLookRoute()
                else
                    -- Not "lowSkill" for a known piece of a level the toon has not reached:
                    -- too much noise.
                    mogStatus = "collected"
                    -- The piece's own look is known. Raised on its upgrade track or converted
                    -- at the Catalyst it has another one, and where the collection lacks that
                    -- the piece is marked to be kept for it: "transform", a quiet mark, since
                    -- the look takes crests or a charge and may be a while off. Not "own",
                    -- which says "learn it now". It stands in place of "collected", so the
                    -- piece is not offered for sale.
                    if FindLookRoute() then
                        mogStatus = "transform"
                    end
                end
            elseif isUpgrade then
                if transmogInfo.hasMetRequirements then
                    mogStatus = "upgrade"
                else
                    mogStatus = "upgradeLowSkill"
                end
            else
                -- A piece with no look (a ring, a trinket, a relic, a thrown weapon) that is no
                -- upgrade: nothing to learn and nothing to gain. Not "lowSkill" where the toon
                -- has not its level yet (author decision): the gear is the star's stand-in for
                -- what can be learned later, and this piece has nothing to learn at any level.
                -- One that would be an upgrade then has the status above. A piece with a look
                -- that is known has no gear in that state either.
                mogStatus = "collected"
            end

            local equipmentSets = itemData:GetEquipmentSets()
            if equipmentSets then
                if #equipmentSets > 1 then
                    bindingStatus = "*" .. equipmentSets[1]
                else
                    bindingStatus = equipmentSets[1]
                end
            else
                -- A piece that does exactly what the equipped one does (same tooltip lines) is a
                -- duplicate: nothing to weigh, whatever the same-level setting says, and its use
                -- or equip effect is one the toon already has.
                local identicalToEquipped = transmogInfo and transmogInfo.identicalToEquipped
                local redundantForPlayer = transmogInfo and
                    (transmogInfo.uniqueUpgradeBlocked or transmogInfo.betterItemEquipped or identicalToEquipped)
                -- A piece the toon cannot wear now (red text: mail before the proficiency) is not
                -- kept for its equal item level: by the time it can be worn it has been outgrown.
                local canEquipEqualItem = transmogInfo and not transmogInfo.unusableNow and
                    (transmogInfo.canEquipForPlayer or transmogInfo.canEquip)
                local matchesCurrentSpec = transmogInfo and (transmogInfo.matchesLootSpec ~= false)
                local protectEqualItemLevel = false
                if sameLevelBehavior ~= "sellable" and transmogInfo and transmogInfo.equalItemLevelEquipped and
                    not identicalToEquipped and
                    canEquipEqualItem and
                    matchesCurrentSpec and
                    transmogInfo.hasMetRequirements then
                    protectEqualItemLevel = true
                end
                local equipLocation = self:GetEquipLocation()
                if equipLocation == "INVTYPE_TABARD" or equipLocation == "INVTYPE_BODY" then
                    protectEqualItemLevel = false
                end

                local hasUseEffect = self:GetHasUse()
                local preserveUtility = equipLocation == "INVTYPE_TABARD" and hasUseEffect
                local isLegendaryItem = itemRarity == Enum.ItemQuality.Legendary
                local preserveLegendary = isLegendaryItem and (hasUseEffect or bindingResult.hasEquipEffect)
                local hasTeleportUse = self:HasTeleportUse()
                local isCosmeticArmor = itemClassID == Enum.ItemClass.Armor and
                    itemSubClassID == Enum.ItemArmorSubclass.Cosmetic
                local preserveCosmeticEquipEffect = isCosmeticArmor and bindingResult.hasEquipEffect
                -- A fishing pole is a tool: it loses every item level comparison against a real
                -- weapon and has no use or equip effect line, yet fishing needs it.
                local isFishingPole = itemClassID == Enum.ItemClass.Weapon and
                    itemSubClassID == Enum.ItemWeaponSubclass.Fishingpole
                -- So is a tool of one of the toon's professions, which lives in the bags on a
                -- client without profession gear slots: a known tool or one the toon's recipes
                -- name (Mining Pick, Blacksmith Hammer), or a weapon that needs a profession
                -- skill the toon has (Arclight Spanner 6219, "Requires Engineering (50)").
                local isProfessionTool = (itemClassID == Enum.ItemClass.Weapon and
                    bindingResult.skillRequirementMet) or self:GetProfessionToolInfo() ~= nil
                local protectRecraftPotential = transmogInfo and transmogInfo.isRecraftable
                if protectRecraftPotential then
                    redundantForPlayer = false
                end
                -- An equip effect keeps a piece; an "Equip:" line that is only a stat (spell
                -- power on WoW Forever) does not, where a vendor pays for the piece. Without a
                -- vendor price it is kept as before: a quest's piece (Cursed Eye of Paleth
                -- 2944, traded in for the cleansed one) has none.
                local keptForEquipEffect = bindingResult.hasEquipEffectBeyondStats or
                    (bindingResult.hasEquipEffect and not (itemSellPrice and itemSellPrice > 0))
                -- A use keeps a piece, so that nothing fun or special is marked for sale. A use
                -- that has to be aimed at an enemy is a combat effect, outgrown like a stat,
                -- and does not. Kept whatever the use: a trinket and a piece that asks for a
                -- skill (an engineer's gadgets are aimed at enemies too), and a piece no vendor
                -- pays for (a quest's tool: Morbent's Bane 7297). The client is asked last.
                local keptForUseEffect = hasUseEffect and not (
                    equipLocation ~= "INVTYPE_TRINKET" and
                    not bindingResult.hasSkillRequirement and
                    itemSellPrice and itemSellPrice > 0 and
                    self:HasHostileUse())
                -- A trinket with a use or an effect is not outdone by item level alone: its
                -- level says little of what it is carried for (Carrot on a Stick 11122 below
                -- two better trinkets). A duplicate of a worn one, and one that a better piece
                -- of its unique family shuts out, stay redundant; so does one whose "Equip:"
                -- lines are stats.
                if redundantForPlayer and equipLocation == "INVTYPE_TRINKET" and
                    (keptForUseEffect or keptForEquipEffect) then
                    redundantForPlayer = (transmogInfo.uniqueUpgradeBlocked or identicalToEquipped) and true or false
                end

                -- No exception for a piece that only has a level gain to show (the arrow for a
                -- higher item level switched off): the player said item level alone is no
                -- upgrade, so the piece is judged like any other that is none.
                -- A bound piece with a look to learn, where a sale teaches the look: it can go
                -- nowhere but to a vendor, and going there is what teaches it. One that is no
                -- upgrade and would be one to sell with its look known keeps its star and is
                -- one for the list at a vendor (CaerdonSellList; author decision). Not a piece
                -- bound to the account, which another toon can still have.
                local lookBySale = LOOK_STATUSES[mogStatus] == true and bindingResult.upgradeStatus == nil and
                    CaerdonAPI:IsLookLearnedBySale() and self:IsSoulbound()
                if lookBySale then
                    local binding = self:GetBinding()
                    lookBySale = binding ~= CaerdonItemBind.BindOnAccount and binding ~= CaerdonItemBind.WarboundUntilEquip
                end
                if (mogStatus == "collected" or lookBySale) and
                    self:IsSellable() and
                    not isArtifactItem and
                    not isFishingPole and
                    not isProfessionTool and
                    not preserveLegendary and
                    not preserveUtility and
                    not preserveCosmeticEquipEffect and
                    not hasTeleportUse and
                    not protectEqualItemLevel and
                    not protectRecraftPotential and
                    (redundantForPlayer or (not keptForUseEffect and
                        not self:GetSetID() and
                        not keptForEquipEffect)) and
                    -- A piece that binds as a quest's item is a quest's tool and no gear: a
                    -- better piece worn says nothing of it, and the quests known for it being
                    -- done does not say it is done with (Torch of Retribution 10515). Left
                    -- unmarked, as a Quest-class item that goes in a slot is (IsSpentQuestItem).
                    not self:IsQuestBound() and
                    -- An effect the tooltip does not show (Argent Dawn Commission 12846) keeps
                    -- a piece against a better one worn too: it is carried for that effect,
                    -- and its item level, which is all "better" goes by, says nothing of it.
                    -- Asked last, so only of a piece that would be marked.
                    not self:GetUnshownSpellID(linkTooltip) then
                    if not lookBySale then
                        mogStatus = Spare("sellable", "gear", mogStatus)
                    elseif isKept then
                        bindingResult.keptFrom = bindingResult.keptFrom or "lookBySale"
                    else
                        bindingResult.lookBySale = true
                    end
                end
                -- A weapon whose skill the toon has still to train, where none of that skill
                -- is worn and this is the best of it in the bags and the bank, is the one to
                -- train with (CaerdonWeaponSkills.lua): marked for it or, by the player's
                -- choice, kept with no icon. One that would be sold, and one with no icon:
                -- a weapon kept for its use (Rusty Propeller Blade 275729, the toon's one
                -- two-handed sword) is the one to train with all the same, and unmarked it
                -- looked as though the skill had no weapon. Not a profession's tool, which
                -- is carried for the profession.
                local weaponToTrain = CaerdonWeaponSkills:GetSetting()
                if weaponToTrain ~= "sell" and (mogStatus == "sellable" or mogStatus == "collected") and
                    itemClassID == Enum.ItemClass.Weapon and not isProfessionTool then
                    local weaponSkillInfo = self:GetWeaponSkillInfo()
                    if weaponSkillInfo and weaponSkillInfo.isKept then
                        mogStatus = weaponToTrain == "keep" and "collected" or "train"
                    end
                elseif bindingResult.lookBySale and weaponToTrain ~= "sell" and
                    itemClassID == Enum.ItemClass.Weapon and not isProfessionTool then
                    -- The weapon to train with is kept, star or not.
                    local weaponSkillInfo = self:GetWeaponSkillInfo()
                    if weaponSkillInfo and weaponSkillInfo.isKept then
                        bindingResult.lookBySale = nil
                    end
                end
            end
        end
    elseif caerdonType == CaerdonItemType.Mount then
        local mountInfo = itemData:GetMountInfo()
        if mountInfo.needsItem then
            local factionGroup = nil
            local playerFactionGroup = nil
            if mountInfo.isFactionSpecific then
                factionGroup = PLAYER_FACTION_GROUP[mountInfo.factionID]
                playerFactionGroup = UnitFactionGroup("player")
            end

            if (not itemMinLevel or playerLevel >= itemMinLevel) and (factionGroup == playerFactionGroup) then
                mogStatus = "own"
            else
                mogStatus = "other"
            end
        end
    elseif caerdonType == CaerdonItemType.Profession then
        local professionInfo = itemData:GetProfessionInfo()
        if professionInfo.needsItem then
            mogStatus = "needForProfession"
        end
    elseif caerdonType == CaerdonItemType.Quest then
        if tooltipData.canCombine then
            mogStatus = "canCombine"
            if tooltipData.readyToCombine then
                mogStatus = "readyToCombine"
            end
        end
    elseif caerdonType == CaerdonItemType.Recipe then
        if tooltipData.canCombine then
            mogStatus = "canCombine"
            if tooltipData.readyToCombine then
                mogStatus = "readyToCombine"
            end
        elseif bindingResult.needsItem then
            if bindingResult.unusableItem then
                if bindingResult.skillTooLow then
                    mogStatus = "lowSkill"
                end
                -- Don't show these for now
                -- mogStatus = "other"
            else
                mogStatus = "own"
            end

            -- Let's just ignore the Librams for now until I decide what to do about them
            if itemID == 11732 or
                itemID == 11733 or
                itemID == 11734 or
                itemID == 11736 or
                itemID == 11737 or
                itemID == 18332 or
                itemID == 18333 or
                itemID == 18334 or
                itemID == 21288 then
                if CaerdonWardrobeConfig.Icon.ShowOldExpansion.Usable then
                    mogStatus = "oldexpansion"
                else
                    mogStatus = nil
                end
            end
            -- else
            -- 	local recipeInfo = itemData:GetRecipeInfo()

            -- 	if tooltipData.canLearn then
            -- 		if bindingResult.skillTooLow then
            -- 			mogStatus = "lowSkill"
            -- 		else
            -- 			mogStatus = "own"
            -- 		end
            -- 	end
        else
            -- No profession's recipe for this toon. An item of this class may still teach it
            -- something: a class's spell book asks for no skill.
            local learnable
            learnable, teachingAnswer = LearnableByTeachingLine(tooltipData)
            teachingSpell = tooltipData.teachesSpell
            mogStatus = learnable or "collected"
        end
    elseif caerdonType == CaerdonItemType.Toy then
        local toyInfo = itemData:GetToyInfo()
        if toyInfo.needsItem then
            mogStatus = "own"
        else
            mogStatus = Spare("sellable", "toy", mogStatus)
        end
    elseif tooltipData and tooltipData.canLearn then
        if bindingResult.skillTooLow then
            mogStatus = "lowSkill"
        else
            mogStatus = "own"
        end
    end

    if (mogStatus == nil or mogStatus == "") and self:IsEquippableJunk(bindingResult) then
        mogStatus = Spare("sellable", "junk", mogStatus)
    end

    -- A practice lock that has been picked. What the item's quests take of it keeps the quest
    -- icon below (a Craftsman's Writ asks for one).
    local isPickedLock = IsPickedPracticeLock(self)
    if isPickedLock and (mogStatus == nil or mogStatus == "" or mogStatus == "oldexpansion") and
        itemSellPrice and itemSellPrice > 0 then
        mogStatus = Spare("sellable", "pickedLock", mogStatus)
    end

    -- A quest's item whose quests are all behind the toon, and that does nothing else.
    if questsOver and (mogStatus == nil or mogStatus == "" or mogStatus == "oldexpansion") and
        self:IsSpentQuestItem(bindingResult) then
        mogStatus = Spare(questSendTo and "send" or "sellable", questSendTo and "questForToon" or "questDone", mogStatus)
    end

    -- Bags (ordinary, reagent and profession bags, quivers) against the toon's own bag slots: one that
    -- belongs in a slot now (a slot it fits is empty or holds a bag it improves on) gets the
    -- learnable icon, wherever it is seen; one that would improve none of them, with every
    -- slot filled, is a spare to sell (the auction step below decides between the vendor and
    -- the auction house). An ordinary bag the bank has a place for is no spare: it
    -- belongs in a slot where the place is one to fill now, and has no icon from this where
    -- it is kept for a slot still to be bought.
    if (mogStatus == nil or mogStatus == "" or mogStatus == "oldexpansion") and
        (itemClassID == Enum.ItemClass.Container or itemClassID == Enum.ItemClass.Quiver) then
        local bagInfo = self:GetBagSlotInfo()
        if bagInfo then
            if bagInfo.isUpgrade then
                -- A red class line (a soul bag on a priest) means this toon can never equip it.
                if CaerdonWardrobeConfig.Icon.ShowBagUpgrades ~= false and
                    not bindingResult.raceClassRestricted then
                    -- Any other red text in the tooltip: a level this toon has not reached yet.
                    mogStatus = bindingResult.unusableItem and "lowSkill" or "own"
                end
            elseif bagInfo.isSpare and CaerdonWardrobeConfig.Icon.ShowSpareBags ~= false and
                itemSellPrice and itemSellPrice > 0 and self:IsSellable() then
                mogStatus = Spare("sellable", "bag", mogStatus)
            end
        end
    end

    -- Something this toon learns by using it (a recipe, a spell book, a rune) and already has
    -- a copy of: in its bags or its bank by the client's count, in its mailbox as last seen,
    -- or bought at the auction house and not yet fetched (CaerdonLedger:GetOwnCopies). A copy
    -- it does not hold (an auction, a vendor's, loot) has no star and no gear then: one is
    -- enough, and it is not bought twice (author decision, 2026-11-22). The copy it holds
    -- keeps its icon. What follows may still make it one to send to another toon.
    -- Asked for the copy it holds as well: what the client counts is written down for the
    -- toon's other toons as it is asked (GetOwnCopies).
    if (mogStatus == "own" or mogStatus == "lowSkill") and IsLearnedByUse(itemClassID) and
        (caerdonType == CaerdonItemType.Recipe or teachingAnswer ~= nil) then
        local copies = CaerdonLedger:GetOwnCopies(itemID)
        if copies.total > 0 and not self:IsOwnCopy() then
            bindingResult.ownCopies = copies
            mogStatus = "collected"
        end
    end

    -- What teaches a spell and asks for no skill (a class's spell book, a rune): this toon's
    -- answer is kept for its other toons, and one it has no use for that another of them
    -- could learn is one to send. Before the next step, which would call another class's
    -- rune sellable.
    if teachingAnswer then
        CaerdonLearners:NoteOwnAnswer(itemID, teachingAnswer, teachingSpell)
        if mogStatus == "collected" then
            local learnerStatus = self:GetLearnerStatus(teachingAnswer, bindingResult)
            if learnerStatus then
                mogStatus = Spare(learnerStatus, "taughtForToon", mogStatus)
            end
        end
    end

    -- Consumables this toon's class or race can never use (Scroll: STHENIC LUNATE 211855,
    -- "Classes: Mage" on a hunter): nothing to do with them here but sell, and the auction step
    -- below decides between the vendor and the auction house.
    if (mogStatus == nil or mogStatus == "" or mogStatus == "collected") and
        self:IsOtherClassConsumable(bindingResult) then
        mogStatus = Spare("sellable", "otherClass", mogStatus)
    end

    -- Recipes this toon has no use for: one another toon can still learn gets the "send"
    -- icon, a known one nobody wants is sold or listed.
    if mogStatus == "collected" then
        local recipeStatus, recipeRule = self:GetUnneededRecipeStatus(bindingResult)
        if recipeStatus then
            mogStatus = Spare(recipeStatus, recipeRule, mogStatus)
        end
    end

    -- Food and drink the toon has outgrown: a better one of the same kind is in the bags.
    if caerdonType == CaerdonItemType.Consumable and CaerdonWardrobeConfig.Icon.ShowOutdatedFood and
        (mogStatus == nil or mogStatus == "" or mogStatus == "collected") then
        local foodDrinkInfo = self:GetFoodDrinkInfo()
        if foodDrinkInfo and foodDrinkInfo.isOutdated then
            mogStatus = Spare("sellable", "food", mogStatus)
        end
    end

    -- Healing and mana potions the toon has outgrown, and bandages: enough better ones of the
    -- kind are in the bags, or for a pile in a bag slot enough with larger piles of its own
    -- (docs/dev-notes.md, Outgrown Potions). Each sort has its option (ruleOn).
    if caerdonType == CaerdonItemType.Consumable and
        (CaerdonWardrobeConfig.Icon.ShowOutgrownPotions or CaerdonWardrobeConfig.Icon.ShowOutgrownBandages) and
        (mogStatus == nil or mogStatus == "" or mogStatus == "collected") then
        local potionInfo = self:GetPotionInfo()
        if potionInfo and potionInfo.isOutdated and potionInfo.ruleOn then
            mogStatus = Spare("sellable", potionInfo.kind == "bandage" and "bandage" or "potion", mogStatus)
        end
    end

    -- Ingredients this toon has no use for: one another toon's recipes take is one to send,
    -- one its own recipes have outgrown is sold or listed, and so is a trade good no toon
    -- has a use for where the player asked for that (docs/dev-notes.md, Ingredients).
    -- And one it keeps for a recipe of its own, where the player wants those marked: the
    -- icon of the profession most of the recipes that count are of, kept with the verdict
    -- for the drawing (bindingResult.keptIcon), and the profession's skill line, by which an
    -- icon theme has its own picture of it (bindingResult.keptLine).
    if mogStatus == nil or mogStatus == "" then
        local ingredientStatus, ingredientInfo, ingredientWhy = self:GetIngredientStatus()
        if ingredientStatus == "send" then
            mogStatus = Spare("send", "ingredientForToon", mogStatus)
        elseif ingredientStatus == "sellable" then
            mogStatus = Spare("sellable", ingredientWhy == "unused" and "ingredientUnused" or "ingredientOutgrown", mogStatus)
        else
            mogStatus = ingredientStatus or mogStatus
        end
        if ingredientStatus == "ingredient" and ingredientInfo.keptFor then
            bindingResult.keptIcon = CaerdonIngredients:GetProfessionIcon(ingredientInfo.keptFor[1].professionName)
            bindingResult.keptLine = CaerdonIngredients:GetProfessionSkillLine(ingredientInfo.keptFor[1].professionName)
        end
    end

    -- A class reagent another class's spell takes and none of this toon's class does: one to
    -- sell, as a consumable for another class is (docs/dev-notes.md, Class Reagents).
    if (mogStatus == nil or mogStatus == "") and self:GetClassReagentStatus() == "sellable" then
        mogStatus = Spare("sellable", "otherClass", mogStatus)
    end

    -- Quest value replaces the "nothing left to do with this" results, something to send to
    -- another toon, and anything to learn: the item has to be there at the turn-in, and the
    -- learnable icon is read as "sell it, use it or send it". An upgrade keeps its arrow; one
    -- that was also a look to learn gets the arrow as a badge on the quest icon (the drawing
    -- reads bindingResult.upgradeStatus).
    --
    -- An item that starts a quest the toon has neither done nor taken is one to act on
    -- instead (author decision): the star, or the grey gear while the quest or the item asks
    -- for a level the toon has not, with the quest icon as the small mark on it. It replaces
    -- what quest value replaces, and the quest icon the item's class gave it.
    --
    -- A Waylaid Crate is a quest's thing while the sealed crate it becomes is wanted
    -- (CaerdonCrates.lua): the quest icon, and for a copy the toon holds, once it owns a whole
    -- bundle of what fills the crate, the same star: one to fill and hand in.
    local starterMark = nil
    if questStarter and questStarter.carried and
        (not mogStatus or mogStatus == "" or mogStatus == "quest" or QUEST_REPLACES[mogStatus]) then
        -- The copy in a bag slot that the client names no quest for: using it starts nothing,
        -- and it is brought to where the quest is offered (a sealed crate). The quest icon,
        -- with no star to say "use it".
        mogStatus = "quest"
    elseif questStarter and (not mogStatus or mogStatus == "" or mogStatus == "quest" or QUEST_REPLACES[mogStatus]) then
        local belowLevel = questStarter.belowLevel or
            (type(itemMinLevel) == "number" and type(playerLevel) == "number" and itemMinLevel > playerLevel)
        mogStatus = belowLevel and "lowSkill" or "own"
        starterMark = "quest"
    elseif crateInfo and crateInfo.wanted and (not mogStatus or mogStatus == "" or QUEST_REPLACES[mogStatus]) then
        if crateHeld and crateInfo.fillable > 0 then
            local belowLevel = type(itemMinLevel) == "number" and type(playerLevel) == "number" and
                itemMinLevel > playerLevel
            mogStatus = belowLevel and "lowSkill" or "own"
            starterMark = "quest"
        else
            mogStatus = "quest"
        end
    elseif hasQuestValue and (not mogStatus or mogStatus == "" or QUEST_REPLACES[mogStatus]) then
        mogStatus = "quest"
    end

    -- The player's own rule for the item (CaerdonItemRules): one to sell or to mail is that,
    -- whatever it came out as, a quest's item, an upgrade and a look to learn included. It is
    -- the player's word about this one item, and the rules above are the addon's guess about
    -- every item. A sold one still goes to the auction house below where that pays more.
    if forcedRule == "sell" then
        mogStatus = "sellable"
        starterMark = nil
        bindingResult.spareRule = "itemRuleSell"
    elseif forcedRule == "mail" then
        mogStatus = "send"
        starterMark = nil
        bindingResult.spareRule = "itemRuleMail"
        bindingResult.sendTo = keepInfo.toon
    end

    -- Auction value replaces "sellable" (the item is still one to get rid of, the icon just says
    -- the auction house pays enough more than a vendor to list it) and marks trade goods that
    -- have no status of their own. Anything with another status keeps it.
    if CaerdonWardrobeConfig.Icon.ShowAuctionValue then
        local isSellable = mogStatus == "sellable"
        -- A tool the toon's own recipes name (an enchanting rod) is not stock to list.
        -- Nor is an ingredient the toon keeps for its own recipes; where the player has the
        -- auction icon on those as well, the mark of a kept ingredient gives way to it.
        -- Nor is what the player's item rules keep: kept is not for sale, at a vendor or here.
        -- Nor a spell reagent the toon's class keeps (a Light Feather is a crafting reagent to
        -- the client, and a priest's all the same).
        -- A junk item a recorded recipe takes is such a good too (IsJunkMaterial).
        local classReagentInfo = isCraftingReagent and self:GetClassReagentInfo() or nil
        local isPlainTradeGood = not isKept and
            (mogStatus == nil or mogStatus == "" or mogStatus == "ingredient") and
            (itemClassID == Enum.ItemClass.Tradegoods or isCraftingReagent or self:IsJunkMaterial()) and
            not (classReagentInfo and classReagentInfo.keptByClass) and
            self:GetProfessionToolInfo() == nil and not self:IsIngredientKeptFromAuction()
        -- A consumable is left as it came where the player wants no auction icon on those.
        -- Nor is a picked practice lock: the auction house's price is for one still to pick.
        if (isSellable or isPlainTradeGood) and not isPickedLock and not self:IsConsumableKeptFromAuction() then
            local auctionInfo = self:GetAuctionValueInfo()
            if auctionInfo and auctionInfo.shouldAuction then
                -- "auction" still draws as sellable where the auction icon is off;
                -- "auctionGoods" draws nothing there.
                mogStatus = isSellable and "auction" or "auctionGoods"
            end
        end
    end

    -- A quest's item whose one quest left can be done again: the quest icon, and what the
    -- item came out as ("sellable", "auction") beside it for the small mark. One with a use or
    -- an equip effect came out as nothing and has the quest icon alone.
    local questMark = nil
    if questRepeats and not forcedRule then
        if mogStatus == "sellable" or mogStatus == "auction" then
            questMark = mogStatus
            mogStatus = "quest"
        elseif mogStatus == nil or mogStatus == "" or mogStatus == "oldexpansion" or mogStatus == "ingredient" then
            mogStatus = "quest"
        end
    end

    if lookPending then
        -- Not ready, and nothing kept: the queue asks again, and the data is here by then.
        if CaerdonCounters.on then CaerdonCounters:Mark("look data not ready") end
        return false, "the Catalyst's answer", type(lookPending) == "string" and lookPending or nil
    end

    -- The rule that made it one to sell or to send stays with the verdict only where the
    -- verdict is still that: a quest that takes the item, or the weapon to train with, came
    -- after it.
    if bindingResult.spareRule and not (mogStatus == "sellable" or mogStatus == "send" or mogStatus == "auction" or
        questMark ~= nil) then
        bindingResult.spareRule = nil
    end

    -- Nor is a piece one to sell for its look where the star is no longer the look's: a quest
    -- takes the piece or it starts one, or the player's own rule spoke.
    if bindingResult.lookBySale and (starterMark ~= nil or not LOOK_STATUSES[mogStatus]) then
        bindingResult.lookBySale = nil
    end

    -- Everything up to here follows from the link and the toon, and is kept per link. What
    -- belongs to this copy in its bag slot is added after the lookup (GetCopyStatus).
    -- The verdict's small mark: a quest's icon has the one, a starter's star the other.
    local verdictMark = questMark or starterMark
    if statusCacheKey then
        statusCache[statusCacheKey] = {isReady, mogStatus, bindingStatus, bindingResult, statusTransmogInfo, verdictMark}
    end

    local copyStatus, copyMark = self:GetCopyStatus(mogStatus, bindingResult, verdictMark)
    return isReady, copyStatus, bindingStatus, bindingResult, statusTransmogInfo,
        (copyStatus == mogStatus and verdictMark) or copyMark
end

function CaerdonItemMixin:GetItemData()
    if not self.caerdonItemData then
        local caerdonType = self:GetCaerdonItemType()

        if caerdonType == CaerdonItemType.BattlePet then
            self.caerdonItemData = CaerdonBattlePet:CreateFromCaerdonItem(self)
        elseif caerdonType == CaerdonItemType.CompanionPet then
            self.caerdonItemData = CaerdonCompanionPet:CreateFromCaerdonItem(self)
        elseif caerdonType == CaerdonItemType.Conduit then
            self.caerdonItemData = CaerdonConduit:CreateFromCaerdonItem(self)
        elseif caerdonType == CaerdonItemType.Consumable then
            self.caerdonItemData = CaerdonConsumable:CreateFromCaerdonItem(self)
        elseif caerdonType == CaerdonItemType.Currency then
            self.caerdonItemData = CaerdonCurrency:CreateFromCaerdonItem(self)
        elseif caerdonType == CaerdonItemType.Housing then
            self.caerdonItemData = CaerdonHousing:CreateFromCaerdonItem(self)
        elseif caerdonType == CaerdonItemType.Equipment then
            self.caerdonItemData = CaerdonEquipment:CreateFromCaerdonItem(self)
        elseif caerdonType == CaerdonItemType.Mount then
            self.caerdonItemData = CaerdonMount:CreateFromCaerdonItem(self)
        elseif caerdonType == CaerdonItemType.Profession then
            self.caerdonItemData = CaerdonProfession:CreateFromCaerdonItem(self)
        elseif caerdonType == CaerdonItemType.Quest then
            self.caerdonItemData = CaerdonQuest:CreateFromCaerdonItem(self)
        elseif caerdonType == CaerdonItemType.Recipe then
            self.caerdonItemData = CaerdonRecipe:CreateFromCaerdonItem(self)
        elseif caerdonType == CaerdonItemType.Toy then
            self.caerdonItemData = CaerdonToy:CreateFromCaerdonItem(self)
        end
    end

    return self.caerdonItemData
end

function CaerdonItemMixin:GetForDebugUse()
    if self:GetItemLink() then
        local linkType, linkOptions, displayText = LinkUtil.ExtractLink(self:GetItemLink())
        local forDebugUse = CaerdonWardrobeConfig.Debug.Enabled and {
            linkType = linkType,
            linkOptions = linkOptions,
            linkDisplayText = displayText
        }

        return forDebugUse
    end
end
