-- A weapon to train a weapon skill with.
--
-- On a client whose weapon skills go up by use (WoW Forever) a weapon that is no upgrade and
-- whose look is known is still the means to train its skill. This module says, for a weapon,
-- whether it is the one to train with (the equipment branch of GetCaerdonStatus marks it,
-- where it would be sold or would have no icon):
--
--   the toon has the weapon's skill, the player wants it trained on this toon, and its rank is
--   below where training stops (the cap, or as many points short of it as the player chose);
--   no weapon of that skill is worn (the worn one is what is trained with);
--   the toon is of the weapon's level;
--   and of the weapons of that skill in the bags and the bank it is the best, by item level.
--
-- One weapon for a skill, so the verdict belongs to a weapon in its slot (KeyPart). Of two as
-- good the one in the bank is the one: it was put away to be kept. Then the first by bag and
-- slot. A copy in no slot of the toon's (a vendor's, an auction, a mail) is never one: the
-- mark says "keep this", and there is nothing there to keep.
--
-- The bank is read while it is open, and what it held then is remembered for the toon
-- (CaerdonWeaponSkillData, saved per character): a weapon put away until its skill is trained
-- is why a lesser one in the bags is not kept. With the bank closed the client does not say
-- what the bank holds, only how many of an item the toon has with the bank counted in
-- (C_Item.GetItemCount; CaerdonLedger.lua has the same finding), so a remembered weapon the
-- client no longer counts there is left out. A bank that was never read counts for nothing.
--
-- Which skill a weapon trains is Blizzard's own table, a local of its Forever paper doll
-- (Blizzard_UIPanels_Game/Camelot/PaperDollFrameStats.lua: WEAPON_SUBCLASS_TO_SKILL_ID), so
-- it is copied here. A skill is asked for by its ID (C_SkillInfo.GetSkillLineInfoByID, as
-- that file does), not found in the skill list: the list leaves out the lines under a header
-- the player has folded.
--
-- Retail has no weapon skill to train (each answers at 1 of 1, at its cap), so no weapon is
-- kept by this there, and the setting is not offered (IsAvailable).
local ADDON_NAME, NS = ...

CaerdonWeaponSkills = {}

local WEAPON_CLASS = Enum.ItemClass and Enum.ItemClass.Weapon or 2

local SKILL_OF_SUBCLASS = {
    [Enum.ItemWeaponSubclass.Sword1H] = 43,    -- Swords
    [Enum.ItemWeaponSubclass.Axe1H] = 44,      -- Axes
    [Enum.ItemWeaponSubclass.Bows] = 45,       -- Bows
    [Enum.ItemWeaponSubclass.Guns] = 46,       -- Guns
    [Enum.ItemWeaponSubclass.Mace1H] = 54,     -- Maces
    [Enum.ItemWeaponSubclass.Sword2H] = 55,    -- Two-Handed Swords
    [Enum.ItemWeaponSubclass.Staff] = 136,     -- Staves
    [Enum.ItemWeaponSubclass.Mace2H] = 160,    -- Two-Handed Maces
    [Enum.ItemWeaponSubclass.Axe2H] = 172,     -- Two-Handed Axes
    [Enum.ItemWeaponSubclass.Dagger] = 173,    -- Daggers
    [Enum.ItemWeaponSubclass.Thrown] = 176,    -- Thrown
    [Enum.ItemWeaponSubclass.Crossbow] = 226,  -- Crossbows
    [Enum.ItemWeaponSubclass.Wand] = 228,      -- Wands
    [Enum.ItemWeaponSubclass.Polearm] = 229,   -- Polearms
    [Enum.ItemWeaponSubclass.Unarmed] = 162,   -- Fist Weapons
}

-- The skills of the table, in the order of their IDs.
local SKILL_IDS = {}
for _, skillID in pairs(SKILL_OF_SUBCLASS) do
    SKILL_IDS[#SKILL_IDS + 1] = skillID
end
table.sort(SKILL_IDS)

-- The slots a weapon is worn in: both hands, and the ranged slot of classic equipment.
local WEAPON_SLOTS = { INVSLOT_MAINHAND or 16, INVSLOT_OFFHAND or 17, INVSLOT_RANGED or 18 }

-- The containers of the toon's own bank: from its first tab to the one before the account's.
-- More tabs than any client has where the account's are not named; a tab that is not bought
-- answers with no slots.
local FIRST_BANK_BAG = Enum.BagIndex and Enum.BagIndex.CharacterBankTab_1
local LAST_BANK_BAG = FIRST_BANK_BAG and ((Enum.BagIndex.AccountBankTab_1 or (FIRST_BANK_BAG + 12)) - 1)

-- What the player chose for such a weapon (config/Icons.lua): "mark" keeps it and puts the
-- mark on it, "keep" keeps it with no icon, "sell" leaves it to the other rules.
local function Setting()
    local iconConfig = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Icon
    local value = iconConfig and iconConfig.WeaponToTrain
    if value == "keep" or value == "sell" then
        return value
    end
    return "mark"
end

function CaerdonWeaponSkills:GetSetting()
    return Setting()
end

-- How many points short of its cap a skill's training stops (Icon.WeaponTrainMargin, a
-- dropdown's text: "0", "1", ...). The last points come slowest, and come by themselves with a
-- weapon the toon wears for its own sake, so a player may leave them to that. Points, not a
-- rank: the cap is five a level, and "295" would mean nothing below level 59.
local MAX_MARGIN = 20
local function Margin()
    local iconConfig = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Icon
    local margin = tonumber(iconConfig and iconConfig.WeaponTrainMargin)
    if not margin or margin < 0 then
        return 0
    end
    return math.min(math.floor(margin), MAX_MARGIN)
end

function CaerdonWeaponSkills:GetMargin()
    return Margin()
end

-- Whether the player wants this skill trained on this toon (the Icons page's list, kept with
-- the toon: CaerdonWardrobeCharacterConfig.Icon.TrainWeaponSkills, skill ID = false for one
-- not wanted). Nothing there: every skill is, so a skill learned later is wanted from the
-- start. Per toon, as only this toon's bags are judged by it: a hunter who never throws, an
-- alt that trains nothing.
local function IsWanted(skillID)
    local icon = type(CaerdonWardrobeCharacterConfig) == "table" and CaerdonWardrobeCharacterConfig.Icon
    local chosen = type(icon) == "table" and icon.TrainWeaponSkills
    return not (type(chosen) == "table" and chosen[skillID] == false)
end

function CaerdonWeaponSkills:IsWanted(skillID)
    return IsWanted(skillID)
end

local function SkillInfoByID()
    local skillInfo = C_SkillInfo
    return skillInfo and skillInfo.GetSkillLineInfoByID or nil
end

-- Whether the client has weapon skills that are trained: where it has not, the setting is no
-- choice. The function alone does not say: retail has it since 12.1.7 and answers for a
-- weapon skill with a rank of 1 of 1, which no use raises (a retail export). On WoW Forever a
-- skill's cap is five a level, so never 1. A cap above 1 says yes, and a client that answers
-- with caps of 1 alone says no; both are kept. Where no skill answers yet (the skills not
-- loaded at login) it says no and asks again the next time.
local trainedSkills

function CaerdonWeaponSkills:IsAvailable()
    if trainedSkills ~= nil then
        return trainedSkills
    end
    local byID = SkillInfoByID()
    if not byID then
        trainedSkills = false
        return false
    end
    local answered = false
    for _, skillID in ipairs(SKILL_IDS) do
        local info = byID(skillID)
        local maxRank = type(info) == "table" and tonumber(info.maxRank) or nil
        if maxRank and maxRank > 0 then
            if maxRank > 1 then
                trainedSkills = true
                return true
            end
            answered = true
        end
    end
    if answered then
        trainedSkills = false
    end
    return false
end

-- The skill a weapon trains; nil for anything else (a fishing pole, a shield) and for an item
-- the client does not know.
local function SkillOf(item)
    if not item then
        return nil
    end
    local _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(item)
    if classID ~= WEAPON_CLASS or subClassID == nil then
        return nil
    end
    return SKILL_OF_SUBCLASS[subClassID]
end

-- The toon's skill as the client has it: { skillID, name, rank, maxRank, modifier, learned,
-- stopAt, short, wanted }. learned: the client answers for it with a cap above none. stopAt:
-- the rank its training stops at (the cap less the player's margin). short: its rank is below
-- that. wanted: the player wants it trained on this toon. What the client answers for a skill
-- the toon has not is not on record, so the answer is kept as it came (raw) for the export.
local function ReadSkill(skillID)
    local byID = SkillInfoByID()
    local skill = { skillID = skillID, learned = false, short = false, wanted = IsWanted(skillID) }
    if not byID then
        return skill
    end
    local info = byID(skillID)
    skill.raw = info
    if type(info) ~= "table" then
        return skill
    end
    skill.name = info.name
    skill.rank = type(info.rank) == "number" and info.rank or nil
    skill.maxRank = type(info.maxRank) == "number" and info.maxRank or nil
    skill.modifier = type(info.modifier) == "number" and info.modifier or nil
    skill.learned = skill.rank ~= nil and skill.maxRank ~= nil and skill.maxRank > 0
    if skill.learned then
        skill.stopAt = skill.maxRank - Margin()
        skill.short = skill.rank < skill.stopAt
    end
    return skill
end

local function SlotKey(bag, slot)
    return bag * 1000 + slot
end

local function CarriedBags()
    return NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
end

-- A weapon's item level and the level it asks for, by its link.
local function LevelsOf(itemLink)
    local level = C_Item.GetDetailedItemLevelInfo and C_Item.GetDetailedItemLevelInfo(itemLink) or nil
    local minLevel = select(5, C_Item.GetItemInfo(itemLink))
    return type(level) == "number" and level or 0, type(minLevel) == "number" and minLevel or 0
end

-- The better of two weapons to train with: the one the toon is of a level for, then the
-- higher item level, then the one in the bank (it was put away to be kept), then the first
-- by bag and slot, so that the answer is one weapon and stays the same from one reading to
-- the next.
local function Better(left, right)
    if left.usable ~= right.usable then
        return left.usable
    end
    if left.level ~= right.level then
        return left.level > right.level
    end
    if left.stored ~= right.stored then
        return left.stored
    end
    if left.bag ~= right.bag then
        return left.bag < right.bag
    end
    return left.slot < right.slot
end

-- The weapons with a skill in these containers: { { bag, slot, itemID, itemLink, level,
-- minLevel, skillID } }; second value: how many slots the containers have in all.
local function ReadWeapons(firstBag, lastBag)
    local weapons, slots = {}, 0
    for bag = firstBag, lastBag do
        local count = C_Container.GetContainerNumSlots(bag) or 0
        slots = slots + count
        for slot = 1, count do
            local itemID = C_Container.GetContainerItemID(bag, slot)
            local skillID = itemID and SkillOf(itemID)
            if skillID then
                local itemLink = C_Container.GetContainerItemLink(bag, slot)
                local level, minLevel = 0, 0
                if itemLink then
                    level, minLevel = LevelsOf(itemLink)
                end
                weapons[#weapons + 1] = { bag = bag, slot = slot, itemID = itemID, itemLink = itemLink,
                    level = level, minLevel = minLevel, skillID = skillID }
            end
        end
    end
    return weapons, slots
end

-- The toon's record (saved per character): { bank = { weapons as ReadWeapons gives them },
-- readAt = the time() of that reading }.
local function Record()
    if type(CaerdonWeaponSkillData) ~= "table" then
        CaerdonWeaponSkillData = {}
    end
    return CaerdonWeaponSkillData
end

-- The client's count of an item in the bank (CaerdonLedger.lua, ClientCounts).
local function CountInBank(itemID)
    local bags = tonumber(C_Item.GetItemCount(itemID)) or 0
    local all = tonumber(C_Item.GetItemCount(itemID, true, false, true)) or 0
    return math.max(all - bags, 0)
end

-- The weapons in the bank: as it is now where its containers answer (it is open), which is
-- written down for the toon, and as last written down where they do not, less what the
-- client no longer counts there. Second value: "now", "remembered" or "never".
local function BankWeapons()
    if not FIRST_BANK_BAG then
        return {}, "never"
    end
    local weapons, slots = ReadWeapons(FIRST_BANK_BAG, LAST_BANK_BAG)
    local record = Record()
    if slots > 0 then
        local saved = {}
        for index, weapon in ipairs(weapons) do
            saved[index] = { bag = weapon.bag, slot = weapon.slot, itemID = weapon.itemID, itemLink = weapon.itemLink,
                level = weapon.level, minLevel = weapon.minLevel, skillID = weapon.skillID }
        end
        record.bank, record.readAt = saved, time()
        return weapons, "now"
    end
    if type(record.bank) ~= "table" then
        return {}, "never"
    end
    local left, remembered = {}, {}
    for _, weapon in ipairs(record.bank) do
        -- The skill is asked again: the table of skills is the code's and may have changed.
        local skillID = type(weapon) == "table" and SkillOf(weapon.itemID)
        if skillID and type(weapon.bag) == "number" and type(weapon.slot) == "number" then
            if left[weapon.itemID] == nil then
                left[weapon.itemID] = CountInBank(weapon.itemID)
            end
            if left[weapon.itemID] > 0 then
                left[weapon.itemID] = left[weapon.itemID] - 1
                remembered[#remembered + 1] = { bag = weapon.bag, slot = weapon.slot, itemID = weapon.itemID,
                    itemLink = weapon.itemLink, level = tonumber(weapon.level) or 0,
                    minLevel = tonumber(weapon.minLevel) or 0, skillID = skillID }
            end
        end
    end
    return remembered, "remembered"
end

-- The skills a verdict was made from this session: skill ID -> true. Only these are part of
-- what the refresh watcher reads (AddSkillReading). Kept across refreshes: a skill that left
-- the reading with every refresh and came back with the next verdict would be a change each
-- time.
local skillsRead = {}

-- What the rule goes by, as last read:
--   { available = the client has weapon skills,
--     skills = { [skill ID] = ReadSkill's answer, with worn = a weapon of it is worn, weapons
--       = those of it in the bags and the bank, the best first (each with stored = it is the
--       bank's, usable = the toon is of its level), and best = the first where it is usable },
--     kept = { [slot key] = the weapon that is the one to train its skill with },
--     bank = "now", "remembered" or "never", bankReadAt, signature }
local context

local function BuildContext()
    local ctx = { available = SkillInfoByID() ~= nil, skills = {}, kept = {}, signature = "", bank = "never" }
    if not ctx.available then
        return ctx
    end

    for _, skillID in ipairs(SKILL_IDS) do
        local skill = ReadSkill(skillID)
        skill.worn = false
        skill.weapons = {}
        ctx.skills[skillID] = skill
    end

    if GetInventoryItemID then
        for _, inventorySlot in ipairs(WEAPON_SLOTS) do
            local skillID = SkillOf(GetInventoryItemID("player", inventorySlot))
            if skillID then
                ctx.skills[skillID].worn = true
            end
        end
    end

    local playerLevel = UnitLevel("player") or 1
    local function Add(weapons, stored)
        for _, weapon in ipairs(weapons) do
            weapon.stored = stored
            weapon.usable = weapon.minLevel <= playerLevel
            local list = ctx.skills[weapon.skillID].weapons
            list[#list + 1] = weapon
        end
    end
    Add((ReadWeapons(0, CarriedBags())), false)
    local banked
    banked, ctx.bank = BankWeapons()
    Add(banked, true)
    ctx.bankReadAt = Record().readAt

    local parts = {}
    for _, skillID in ipairs(SKILL_IDS) do
        local skill = ctx.skills[skillID]
        table.sort(skill.weapons, Better)
        local best = skill.weapons[1]
        if best and not best.usable then
            best = nil
        end
        skill.best = best
        if best and skill.wanted and skill.short and not skill.worn then
            ctx.kept[SlotKey(best.bag, best.slot)] = best
        end
        parts[#parts + 1] = string.format("%d:%s:%s:%s", skillID,
            not skill.learned and "none" or not skill.wanted and "unwanted" or skill.short and "short" or "stop",
            skill.worn and "worn" or "-",
            best and string.format("%d.%d:%d:%d", best.bag, best.slot, best.itemID, best.level) or "-")
    end
    ctx.signature = table.concat(parts, ",")
    return ctx
end

local function GetContext()
    if not context then
        context = BuildContext()
    end
    return context
end

function CaerdonWeaponSkills:InvalidateCaches()
    context = nil
end

-- The verdict for one weapon; nil for anything that trains no weapon skill, and on a client
-- without weapon skills. bag, slot: where the copy lies, for one in a slot.
--   skillID, skillName, rank, maxRank, modifier: the skill, as the client has it
--   learned, short: the toon has it; its rank is below where training stops
--   stopAt, margin: that rank; how many points short of the cap it is
--   wanted: the player wants the skill trained on this toon
--   worn: a weapon of the skill is worn
--   usable: the toon is of the weapon's level
--   level: its item level
--   best: the weapon of the skill in the bags and the bank that is the one to train with
--   weapons: every weapon of the skill in the bags and the bank, the best first
--   inSlot: the copy lies in a slot of the toon's
--   isKept: this copy is the one to train the skill with
--   reason: why, or why not, in words
function CaerdonWeaponSkills:GetItemInfo(itemID, itemLink, bag, slot)
    local ctx = GetContext()
    if not ctx.available then
        return nil
    end
    local skillID = SkillOf(itemID)
    if not skillID then
        return nil
    end
    local skill = ctx.skills[skillID]

    local level, minLevel = 0, 0
    if itemLink then
        level, minLevel = LevelsOf(itemLink)
    end
    local info = {
        skillID = skillID, skillName = skill.name, rank = skill.rank, maxRank = skill.maxRank,
        modifier = skill.modifier, learned = skill.learned, short = skill.short, worn = skill.worn,
        stopAt = skill.stopAt, margin = Margin(), wanted = skill.wanted,
        level = level, minLevel = minLevel, usable = minLevel <= (UnitLevel("player") or 1),
        best = skill.best, weapons = skill.weapons, raw = skill.raw,
        inSlot = bag ~= nil and slot ~= nil,
        isKept = false,
    }

    if not skill.learned then
        info.reason = "the toon has not this skill"
        return info
    end
    if not skill.wanted then
        info.reason = "the player does not want this skill trained on this toon"
        return info
    end
    -- From here on the verdict follows from the skill's rank against where its training stops,
    -- so the refresh watcher reads that for this skill (AddSkillReading).
    if not skill.worn then
        skillsRead[skillID] = true
    end
    if not skill.short then
        info.reason = info.margin > 0 and
            string.format("the skill is %d or less short of its cap, where the player stops training it", info.margin) or
            "the skill is at its cap"
    elseif skill.worn then
        info.reason = "a weapon of this skill is worn, and that is the one it is trained with"
    elseif not info.usable then
        info.reason = "the toon is not of its level yet"
    elseif not info.inSlot then
        info.reason = "not a copy in a slot of the toon's, so there is nothing to keep"
    else
        local kept = ctx.kept[SlotKey(bag, slot)]
        if kept and kept.itemID == itemID then
            info.isKept = true
            info.reason = "the best weapon of this skill in the bags and the bank"
        elseif skill.best then
            info.reason = string.format("a weapon of this skill in the %s is as good or better",
                skill.best.stored and "bank" or "bags")
        else
            info.reason = "not among the weapons read in the bags and the bank"
        end
    end
    return info
end

-- For the status cache's key: "|w" for a copy in a slot that is the one to train its skill
-- with, nil for any other. Two weapons of one link do not share a verdict where one of them
-- is kept, and a copy in a slot does not share the bare link's.
function CaerdonWeaponSkills:KeyPart(itemID, bag, slot)
    if not itemID or bag == nil or slot == nil or Setting() == "sell" then
        return nil
    end
    -- Asked for every item in a slot: the table of the kept says it.
    local kept = GetContext().kept[SlotKey(bag, slot)]
    return kept and kept.itemID == itemID and "|w" or nil
end

-- For the refresh watcher (CaerdonRefresh.lua, the skills watch): whether each skill a
-- verdict was made from is below where its training stops. Not its rank: a weapon skill gains
-- a point with every few swings, and only reaching that point changes a verdict. A level
-- gained raises the cap, which is a change here too. A skill the player does not want trained
-- is no part of it. (A change of the margin on the settings page refreshes by itself, and the
-- next skill event finds the reading changed with it: one refresh more, once.)
function CaerdonWeaponSkills:AddSkillReading(reading)
    if Setting() == "sell" or not SkillInfoByID() then
        return
    end
    for skillID in pairs(skillsRead) do
        local skill = ReadSkill(skillID)
        if skill.learned and skill.wanted then
            reading["weapon skill " .. tostring(skillID)] = skill.short and "below where training stops" or
                "where training stops"
        end
    end
end

-- For the Icons page: the weapon skills the toon has, in the order of their names, each
-- { skillID, name, rank, maxRank, wanted }. nil on a client without weapon skills to train.
function CaerdonWeaponSkills:GetSkills()
    if not self:IsAvailable() then
        return nil
    end
    local skills = {}
    for _, skillID in ipairs(SKILL_IDS) do
        local skill = ReadSkill(skillID)
        if skill.learned then
            skills[#skills + 1] = { skillID = skillID, name = tostring(skill.name or skillID), rank = skill.rank,
                maxRank = skill.maxRank, wanted = skill.wanted }
        end
    end
    table.sort(skills, function(left, right) return left.name < right.name end)
    return skills
end

-- For the Debug Frame export: every weapon skill as the client has it, the ones worn, the
-- weapons of each in the bags and the bank and the one kept. nil on a client without weapon
-- skills.
--   { setting, bank = how the bank was read, in words, skills = { text }, read = { skill ID } }
function CaerdonWeaponSkills:GetDebugState()
    local ctx = GetContext()
    if not ctx.available then
        return nil
    end
    local state = { setting = Setting(), margin = Margin(), skills = {}, read = {} }
    state.bank = ctx.bank == "now" and "read now (its containers answer)" or
        ctx.bank == "remembered" and string.format(
            "as written down while it was open (%s), less what the client no longer counts there",
            ctx.bankReadAt and date("%Y-%m-%d %H:%M", ctx.bankReadAt) or "at a time not noted") or
        "never read for this toon, so it counts for nothing"
    for _, skillID in ipairs(SKILL_IDS) do
        local skill = ctx.skills[skillID]
        local text
        if type(skill.raw) ~= "table" then
            text = string.format("skill %d: the client answers %s", skillID, tostring(skill.raw))
        else
            text = string.format("skill %d %s: rank %s of %s (modifier %s)%s%s", skillID, tostring(skill.name),
                tostring(skill.rank), tostring(skill.maxRank), tostring(skill.modifier),
                not skill.learned and "; not one the toon has" or
                    not skill.wanted and "; not to be trained on this toon, by the player's choice" or
                    string.format("; training stops at %s, %s", tostring(skill.stopAt),
                        skill.short and "below that" or "reached"),
                skill.worn and "; a weapon of it is worn" or "")
        end
        local weapons = {}
        for _, weapon in ipairs(skill.weapons) do
            weapons[#weapons + 1] = string.format("%s %d slot %d: %s (item %d, level %d%s)%s",
                weapon.stored and "bank container" or "bag", weapon.bag, weapon.slot,
                tostring(C_Item.GetItemNameByID and C_Item.GetItemNameByID(weapon.itemID) or "unknown"),
                weapon.itemID, weapon.level,
                weapon.usable and "" or string.format(", asks for level %d", weapon.minLevel),
                ctx.kept[SlotKey(weapon.bag, weapon.slot)] == weapon and ", the one to train with" or "")
        end
        if #weapons > 0 then
            text = text .. "; its weapons, the best first: " .. table.concat(weapons, "; ")
        end
        state.skills[#state.skills + 1] = text
    end
    for skillID in pairs(skillsRead) do
        state.read[#state.read + 1] = skillID
    end
    table.sort(state.read)
    return state
end

-- A weapon looted, bought, sold, moved or put in the bank changes which one is the best of
-- its skill, and only the slot that changed is redrawn. Refresh everything when what the rule
-- goes by changed. The bank's events are here for its being read as it opens: what it holds
-- may not be what was written down. What is worn and the toon's level refresh by themselves,
-- and a skill's cap is the refresh watcher's to read (AddSkillReading); they are in the
-- signature for a change it has not read yet.
local eventFrame = CreateFrame("Frame")
for _, event in ipairs({ "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED", "PLAYERBANKSLOTS_CHANGED" }) do
    eventFrame:RegisterEvent(event)
end
eventFrame:SetScript("OnEvent", function()
    if not SkillInfoByID() or Setting() == "sell" then
        return
    end
    local previous = context
    if not previous then
        -- Nothing was judged since the last refresh, so nothing on screen can be stale. The
        -- bank is written down all the same while it is open: that is the only time it is.
        BankWeapons()
        return
    end
    local current = BuildContext()
    if current.signature ~= previous.signature then
        context = nil
        if CaerdonWardrobe and CaerdonWardrobe.RefreshItems then
            CaerdonWardrobe:RefreshItems("weapons held")
        end
    else
        context = current
    end
end)
