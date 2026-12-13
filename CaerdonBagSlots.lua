-- Bags for the toon's bag slots.
--
-- A bag is worth equipping when a slot it fits is empty or holds something it improves on,
-- and worth nothing to this toon once it would improve none of them. This module holds a bag
-- item against every bag slot it fits, as those slots are right now:
--
--   upgrade: a slot it fits is empty, or it is better than the bag in one of them.
--   spare:   every slot it fits is filled and it is better than none of them.
--   neither: a comparison that cannot be decided stands in the way (see below).
--
-- Three kinds of bag (item class Container):
--   bag:        an ordinary bag (subclass Bag). Fits the normal bag slots.
--   reagent:    a reagent bag (subclass Reagent). Fits the reagent bag slot.
--   profession: every other subclass (herb, engineering, mining, soul, ...). Fits the normal
--               bag slots, and on WoW Forever the reagent bag slot as well (seen in game: an
--               engineering bag and a herb bag were equipped there, the herb bag in a normal
--               slot too). Retail's reagent slot does not take them, and no API says which it
--               is, so that slot counts for a profession bag where the classic ranged slot is
--               shown (the stand-in for "classic equipment rules" used elsewhere) or once a
--               profession bag has been seen in it.
--
-- What is in a slot is read from the item that is really there, never assumed from the slot.
--
-- Better than the bag in a slot:
--   same kind (and for profession bags the same subclass): more slots. Equal is no gain.
--   an ordinary bag against a profession or reagent bag: at least as many slots, because it
--     holds everything the other one does and more.
--   a reagent bag against a profession bag: more slots.
-- Not better: the same pairs the other way round, and a profession bag against an ordinary
--   bag at least as big.
-- Cannot be decided, so no verdict in either direction: a reagent bag against a profession bag
--   with as much room or more, a profession bag against a reagent bag or a profession bag of
--   another subclass, and a profession bag against a smaller ordinary bag (more room for fewer
--   kinds of items). What a reagent bag holds compared with a profession bag is not known.
--
-- Quivers and ammo pouches (item class Quiver, kind "quiver") are compared with their own
-- subclass only: a bigger quiver beats a smaller quiver, and one no bigger than a quiver that
-- is equipped is a spare. Against every other kind of bag, in both directions, the slot is
-- skipped: on classic-era rules a quiver is worn for what it does (ranged attack speed), not
-- for its room, so room says nothing about a quiver against a bag. They fit the normal bag
-- slots only: on WoW Forever a quiver will not go in the reagent bag slot (tried in game).
--
-- A bag that only holds some kinds of items is no use to a toon that has none of them, so an
-- empty slot only makes one an upgrade when the toon has a use for it (info.hasUse):
--   a quiver: the weapon for it is equipped right now, a bow or crossbow for a quiver, a gun
--     for an ammo pouch (a priest's ranged weapon is a wand). Read from the equipped item,
--     not from a list of classes.
--   a profession bag: the toon has a profession that deals in what the bag holds. The bag's
--     subclass names it (Herb, Mining, Engineering, ...); PROFESSION_BAG_USERS adds the
--     professions that use those materials. A soul bag is a warlock's.
-- A bag of the same kind already equipped counts as having a use for one. Ordinary bags and
-- reagent bags hold what every toon carries and are not asked.
--
-- No API gives the size of a bag that is not equipped, so the tooltip's "6 Slot Bag" line is
-- read (the CONTAINER_SLOTS format). Equipped bags are read from the container API.
--
-- CaerdonItemMixin:GetBagSlotInfo() is the entry point for callers; the Debug Frame export
-- prints the slots and the comparison ("[Bag Slots]").

local ADDON_NAME, NS = ...

CaerdonBagSlots = {}

local CONTAINER_CLASS = Enum.ItemClass and Enum.ItemClass.Container or 1
local BAG_SUBCLASS = Enum.ItemContainerSubclass and Enum.ItemContainerSubclass.Bag or 0
local REAGENT_SUBCLASS = Enum.ItemContainerSubclass and Enum.ItemContainerSubclass.Reagent or 11
local QUIVER_CLASS = Enum.ItemClass and Enum.ItemClass.Quiver or 11
local QUIVER_SUBCLASS = Enum.ItemQuiverSubclass and Enum.ItemQuiverSubclass.Quiver or 2
local AMMO_POUCH_SUBCLASS = Enum.ItemQuiverSubclass and Enum.ItemQuiverSubclass.Ammopouch or 3
local WEAPON_CLASS = Enum.ItemClass and Enum.ItemClass.Weapon or 2
local BOW_SUBCLASS = Enum.ItemWeaponSubclass and Enum.ItemWeaponSubclass.Bows or 2
local GUN_SUBCLASS = Enum.ItemWeaponSubclass and Enum.ItemWeaponSubclass.Guns or 3
local CROSSBOW_SUBCLASS = Enum.ItemWeaponSubclass and Enum.ItemWeaponSubclass.Crossbow or 18

-- Base profession skill lines, as select(7, GetProfessionInfo(index)) reports them.
local BLACKSMITHING, LEATHERWORKING, ALCHEMY, HERBALISM, COOKING, MINING = 164, 165, 171, 182, 185, 186
local ENGINEERING, ENCHANTING, FISHING, SKINNING, JEWELCRAFTING, INSCRIPTION = 202, 333, 356, 393, 755, 773

local function ContainerSubclass(name, fallback)
    return Enum.ItemContainerSubclass and Enum.ItemContainerSubclass[name] or fallback
end

-- Container subclass -> the professions that deal in what such a bag holds: the one the
-- subclass is named after, and the ones that craft with the same materials. `names` is for
-- the reason text and the export only.
local PROFESSION_BAG_USERS = {
    [ContainerSubclass("Herb", 2)] = {
        lines = { HERBALISM, ALCHEMY, INSCRIPTION }, names = "Herbalism, Alchemy, Inscription" },
    [ContainerSubclass("Enchanting", 3)] = { lines = { ENCHANTING }, names = "Enchanting" },
    [ContainerSubclass("Engineering", 4)] = { lines = { ENGINEERING }, names = "Engineering" },
    [ContainerSubclass("Gem", 5)] = { lines = { JEWELCRAFTING, MINING }, names = "Jewelcrafting, Mining" },
    [ContainerSubclass("Mining", 6)] = {
        lines = { MINING, BLACKSMITHING, ENGINEERING, JEWELCRAFTING },
        names = "Mining, Blacksmithing, Engineering, Jewelcrafting" },
    [ContainerSubclass("Leatherworking", 7)] = {
        lines = { LEATHERWORKING, SKINNING }, names = "Leatherworking, Skinning" },
    [ContainerSubclass("Inscription", 8)] = { lines = { INSCRIPTION }, names = "Inscription" },
    [ContainerSubclass("Tacklebox", 9)] = { lines = { FISHING }, names = "Fishing" },
    [ContainerSubclass("Cooking", 10)] = { lines = { COOKING }, names = "Cooking" },
}
local SOUL_SUBCLASS = ContainerSubclass("Soul", 1)

-- After a bag event the slots are read at once and again this much later: container sizes
-- can lag behind the event when bags are moved around.
local RECHECK_SECONDS = 0.3

-- itemID -> { size = number, text = tooltip line, matchedBy = "format" | "subtype name" }
local sizes = {}
-- The bag slots as last read: { slots = { ... }, signature = "...", reagentTakesProfession }
local context
local slotsPattern, slotsFormat
-- A profession bag was in the reagent bag slot at some point this session.
local seenProfessionBagInReagentSlot = false

-- "bag", "reagent", "profession" or "quiver" plus the subclass and its name; nil for anything
-- that is neither a Container nor a Quiver. Subclass numbers are only comparable within one
-- kind: quiver subclass 2 (Quiver) is not container subclass 2 (Herb Bag).
local function ClassifyItem(itemInfo)
    if not itemInfo then
        return nil
    end
    local _, _, subTypeName, _, _, classID, subClassID = C_Item.GetItemInfoInstant(itemInfo)
    if classID == QUIVER_CLASS then
        return "quiver", subClassID, subTypeName
    end
    if classID ~= CONTAINER_CLASS then
        return nil
    end
    if subClassID == BAG_SUBCLASS then
        return "bag", subClassID, subTypeName
    elseif subClassID == REAGENT_SUBCLASS then
        return "reagent", subClassID, subTypeName
    end
    return "profession", subClassID, subTypeName
end

-- The tooltip format ("%d Slot %s", or a localized one: "%2$s de %1$d |4casilla:casillas;")
-- as a matcher that hands back the number (NS.FormatPattern).
local function GetSlotsPattern()
    if not slotsPattern then
        slotsFormat = (type(CONTAINER_SLOTS) == "string" and CONTAINER_SLOTS ~= "") and CONTAINER_SLOTS or
            "%d Slot %s"
        slotsPattern = NS.FormatPattern.Compile(slotsFormat, { capture = "numbers" })
    end
    return slotsPattern, slotsFormat
end

-- The number of slots a bag item has, from its tooltip. nil while the tooltip has no such line
-- (item text not loaded yet).
local function ReadSize(itemID, itemLink)
    local known = sizes[itemID]
    if known then
        return known
    end

    local data = C_TooltipInfo and C_TooltipInfo.GetHyperlink and
        C_TooltipInfo.GetHyperlink(itemLink or ("item:" .. itemID))
    if not data or not data.lines then
        return nil
    end

    local slots = GetSlotsPattern()
    local _, _, subTypeName = C_Item.GetItemInfoInstant(itemID)
    local fallback
    for index, line in ipairs(data.lines) do
        local text = line.leftText and tostring(line.leftText) or nil
        if text and text ~= "" then
            local size = tonumber((slots:Match(text)))
            if size and size > 0 then
                known = { size = size, text = text, matchedBy = "format" }
                break
            end
            -- Should the format ever not match (another client's wording): the one line below
            -- the name that has a single number and names the item's subtype ("Bag").
            if not fallback and index > 1 and type(subTypeName) == "string" and subTypeName ~= "" and
                text:find(subTypeName, 1, true) then
                local count, number = 0, nil
                for digits in text:gmatch("%d+") do
                    count = count + 1
                    number = tonumber(digits)
                end
                if count == 1 and number and number > 0 then
                    fallback = { size = number, text = text, matchedBy = "subtype name" }
                end
            end
        end
    end

    known = known or fallback
    if known then
        sizes[itemID] = known
    end
    return known
end

-- The bag family bits of an item: for a bag, what kind of bag it is; for anything else, which
-- kinds of bag take it. Only printed by the export so far.
local function ItemFamily(itemInfo)
    local getter = (C_Item and C_Item.GetItemFamily) or GetItemFamily
    if not getter or not itemInfo then
        return nil
    end
    local ok, family = pcall(getter, itemInfo)
    return ok and family or nil
end

-- One bag slot:
--   bag:   the container index
--   group: "bag" (a normal bag slot) or "reagent" (the reagent bag slot)
--   state: "empty", "filled", or "pending" (an item is in the slot, its size is not known yet)
--   kind:  what fills it: "bag", "reagent", "profession", "quiver", or "other" (an item of
--          some other class, or one the client names no class for); "other" is never compared
--   size, itemID, classID, subClassID, subTypeName, family, itemFamily, isProfessionBag:
--          everything the client says about it; most of it only for the export
local function ReadSlot(bag, group)
    local slot = { bag = bag, group = group, size = C_Container.GetContainerNumSlots(bag) or 0 }

    local inventoryID
    if C_Container.ContainerIDToInventoryID and GetInventoryItemID then
        local ok, result = pcall(C_Container.ContainerIDToInventoryID, bag)
        if ok and result then
            inventoryID = result
            slot.itemID = GetInventoryItemID("player", inventoryID)
        end
    end

    local kind
    if slot.itemID then
        local _
        _, _, slot.subTypeName, _, _, slot.classID, slot.subClassID = C_Item.GetItemInfoInstant(slot.itemID)
        kind = ClassifyItem(slot.itemID)
        slot.itemFamily = ItemFamily(slot.itemID)
        if inventoryID and IsInventoryItemProfessionBag then
            local ok, result = pcall(IsInventoryItemProfessionBag, "player", inventoryID)
            if ok then
                slot.isProfessionBag = result
            end
        end
    end
    if C_Container.GetContainerNumFreeSlots then
        local _, family = C_Container.GetContainerNumFreeSlots(bag)
        slot.family = family
    end

    if slot.size <= 0 then
        slot.state = slot.itemID and "pending" or "empty"
        return slot
    end

    slot.state = "filled"
    if kind then
        slot.kind = kind
    elseif slot.classID then
        -- A known item that is neither a Container nor a Quiver.
        slot.kind = "other"
    elseif group == "reagent" then
        -- No item to ask.
        slot.kind = "reagent"
    else
        -- No item to ask: an ordinary bag reports bag family 0.
        slot.kind = (slot.family == nil or slot.family == 0) and "bag" or "other"
    end
    return slot
end

-- The classic ranged slot stands in for "classic equipment rules": true on WoW Forever, false
-- on retail (types/EquipmentMixin.lua and CaerdonProfessionTools.lua use it the same way).
local function ClassicEquipmentRules()
    return C_PaperDollInfo ~= nil and C_PaperDollInfo.IsRangedSlotShown ~= nil and
        C_PaperDollInfo.IsRangedSlotShown() == true
end

-- The weapons the toon has equipped that shoot ammunition: { arrows, bullets, text }.
-- The ranged slot on classic equipment rules, the main hand where bows and guns go there.
local function ReadAmmoWeapons()
    local result = { arrows = false, bullets = false }
    local found = {}
    if GetInventoryItemID then
        for _, inventorySlot in ipairs({ INVSLOT_RANGED or 18, INVSLOT_MAINHAND or 16 }) do
            local itemID = GetInventoryItemID("player", inventorySlot)
            if itemID then
                local _, _, subTypeName, _, _, classID, subClassID = C_Item.GetItemInfoInstant(itemID)
                if classID == WEAPON_CLASS then
                    if subClassID == BOW_SUBCLASS or subClassID == CROSSBOW_SUBCLASS then
                        result.arrows = true
                    elseif subClassID == GUN_SUBCLASS then
                        result.bullets = true
                    end
                    found[#found + 1] = string.format("slot %d: item %d, weapon subclass %s \"%s\"",
                        inventorySlot, itemID, tostring(subClassID), tostring(subTypeName))
                end
            end
        end
    end
    result.text = #found > 0 and table.concat(found, "; ") or "no weapon in the ranged or main hand slot"
    return result
end

-- The toon's professions right now: { lines = { [skill line] = true }, text, signature }.
local function ReadProfessions()
    local result = { lines = {} }
    local names, ids = {}, {}
    if GetProfessions and GetProfessionInfo then
        for _, professionIndex in pairs({ GetProfessions() }) do
            local name, _, _, _, _, _, skillLine = GetProfessionInfo(professionIndex)
            if skillLine and not result.lines[skillLine] then
                result.lines[skillLine] = true
                names[#names + 1] = string.format("%s (%d)", tostring(name), skillLine)
                ids[#ids + 1] = skillLine
            end
        end
    end
    table.sort(names)
    table.sort(ids)
    result.text = #names > 0 and table.concat(names, ", ") or "none"
    result.signature = table.concat(ids, "/")
    return result
end

-- What a call answers, or nil with the call's refusal as text: a client without the kind of
-- bank that is asked about may refuse the question.
local function Answer(fn, ...)
    if not fn then
        return nil, "no such function"
    end
    local ok, first, second = pcall(fn, ...)
    if not ok then
        return nil, "refused"
    end
    return first, nil, second
end

------------------------------------------------------------------------------------------
-- The bank's bag slots, and the spare bags kept for them
------------------------------------------------------------------------------------------
--
-- On WoW Forever the bank's tabs after the first are bag slots: each is bought, and holds one
-- of the toon's bags, whose room is the tab's (Blizzard's Camelot/BankFrame.lua;
-- C_Bank.ShouldUsePlayerBagsInBank). Retail's tabs are of a fixed size and take no bag, so
-- none of this is asked there.
--
-- An ordinary bag that is a spare for the worn slots is no spare while the bank has a place
-- for it. A place to fill now makes it an upgrade, as an empty or a lesser worn slot does:
--   a bought slot that is empty;
--   a bought slot whose ordinary bag is smaller.
-- A place that is none yet keeps it, with no icon:
--   a bought slot whose bag is not known yet (its tooltip does not say its room);
--   a slot still to be bought, for a bag as big as the smallest ordinary bag worn. A slot
--     costs gold, and a bag smaller than the ones in use is not what it is bought for.
-- Like is held against like on both sides: an ordinary bag against ordinary bags. The reagent
-- bag, a quiver or a profession bag in a worn slot is no measure of the smallest bag worn,
-- and a bank slot that holds anything but an ordinary bag is no place. Profession bags,
-- reagent bags and quivers are not kept for the bank: what its slots take of them is not known.
--
-- One bag for a place, the biggest first: the spare ordinary bags in the bags each take one,
-- a place to fill now before one that is none yet, and a bag left without one is a spare
-- after all. So the verdict belongs to a bag in its slot (KeyPart). A copy that lies in no
-- carried slot (a vendor's, an auction) is held as one more after the carried ones as big.
--
-- With the bank closed the client says how many tabs are bought, how many there are, and the
-- bag in each bought slot as an item's place (seen on WoW Forever after a reload with the
-- bank never opened). It does not say the tabs' sizes then, so a bag's room is its tooltip's.

-- The bag slot of the bank's first tab holds no bag of the toon's: the tab is the bank itself.
local FIRST_BANK_BAG_SLOT = 2
-- More tabs than any client has; a bound for an answer that makes no sense.
local MOST_BANK_TABS = 12

local function SlotKey(bag, slot)
    return bag * 1000 + slot
end

-- The bag slots of the toon's bank, nil on a client whose bank takes no bags:
--   { bought, unbought = how many are bought and how many are still to buy,
--     free = the bought ones with no bag, unknown = the ones with a bag whose room is not
--       known yet,
--     slots = { { index, state = "empty" | "filled" | "pending", kind, subClassID, subTypeName,
--                 size, itemID } } for the bought ones,
--     bags = the filled ones that hold an ordinary bag, the smallest first }
local function ReadBankSlots()
    local usesBags = C_Bank and C_Bank.ShouldUsePlayerBagsInBank
    local mostTabs = C_Bank and C_Bank.FetchMaxNumBankTabs
    local bankType = Enum.BankType and Enum.BankType.Character
    local slotsBag = Enum.BagIndex and Enum.BagIndex.Characterbanktab
    if not (usesBags and mostTabs and bankType ~= nil and slotsBag and ItemLocation) or Answer(usesBags) ~= true then
        return nil
    end
    local most = tonumber((Answer(mostTabs, bankType)))
    local tabs = tonumber((Answer(C_Bank.FetchNumPurchasedBankTabs, bankType)))
    if not (most and tabs) then
        return nil
    end
    most = math.min(most, MOST_BANK_TABS)
    tabs = math.min(tabs, most)

    local bank = { bought = 0, unbought = math.max(most - math.max(tabs, FIRST_BANK_BAG_SLOT - 1), 0), free = 0,
        unknown = 0, slots = {}, bags = {} }
    for index = FIRST_BANK_BAG_SLOT, tabs do
        local slot = { index = index, state = "empty" }
        local location = ItemLocation:CreateFromBagAndSlot(slotsBag, index)
        if Answer(C_Item.DoesItemExist, location) then
            slot.itemID = Answer(C_Item.GetItemID, location)
            slot.kind, slot.subClassID, slot.subTypeName = ClassifyItem(slot.itemID)
            local known = slot.itemID and ReadSize(slot.itemID) or nil
            if known then
                slot.state, slot.size = "filled", known.size
            else
                slot.state = "pending"
            end
        end
        bank.bought = bank.bought + 1
        bank.slots[#bank.slots + 1] = slot
        if slot.state == "empty" then
            bank.free = bank.free + 1
        elseif slot.state == "pending" then
            bank.unknown = bank.unknown + 1
        elseif slot.kind == "bag" then
            bank.bags[#bank.bags + 1] = slot
        end
    end
    table.sort(bank.bags, function(left, right)
        if left.size ~= right.size then
            return left.size < right.size
        end
        return left.index < right.index
    end)
    return bank
end

-- The biggest first. Of two as big, the one in the earlier slot, and a copy that lies in no
-- slot (extra) after every one that does.
local function ByRoom(left, right)
    if left.size ~= right.size then
        return left.size > right.size
    end
    if (left.extra == true) ~= (right.extra == true) then
        return right.extra == true
    end
    if left.bag ~= right.bag then
        return left.bag < right.bag
    end
    return left.slot < right.slot
end

-- Gives each spare bag its place in the bank, the biggest first. candidate.place is one to
-- fill now, "free" (a bought slot with no bag) or "smaller" (with candidate.replaces, the
-- bank's slot whose bag it beats: the smallest there); or one that is none yet, "unknown" (a
-- bought slot whose bag's room is not known) or "unbought"; or nil for a bag the bank has no
-- place for.
local function Assign(bank, smallestWorn, candidates)
    table.sort(candidates, ByRoom)
    local free, unknown, unbought, nextBag = bank.free, bank.unknown, bank.unbought, 1
    for _, candidate in ipairs(candidates) do
        candidate.place, candidate.replaces = nil, nil
        local smallest = bank.bags[nextBag]
        if free > 0 then
            free = free - 1
            candidate.place = "free"
        elseif smallest and smallest.size < candidate.size then
            nextBag = nextBag + 1
            candidate.place, candidate.replaces = "smaller", smallest
        elseif unknown > 0 then
            unknown = unknown - 1
            candidate.place = "unknown"
        elseif unbought > 0 and smallestWorn and candidate.size >= smallestWorn then
            unbought = unbought - 1
            candidate.place = "unbought"
        end
    end
end

-- The room of the smallest ordinary bag in a worn bag slot; nil where none is worn.
local function SmallestWornBag(ctx)
    local smallest
    for _, slot in ipairs(ctx.slots) do
        if slot.group == "bag" and slot.state == "filled" and slot.kind == "bag" and
            (not smallest or slot.size < smallest) then
            smallest = slot.size
        end
    end
    return smallest
end

local HoldAgainstWorn, WornVerdict

-- Which of the spare ordinary bags in the bags the bank has a place for:
--   { smallestWorn, candidates = { { bag, slot, itemID, size, place, replaces } } the biggest
--     first, bySlot = { [slot key] = candidate }, signature }
local function PlanForBank(ctx)
    local plan = { smallestWorn = SmallestWornBag(ctx), candidates = {}, bySlot = {} }
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local itemID = C_Container.GetContainerItemID(bag, slot)
            local kind, subClassID = ClassifyItem(itemID)
            if kind == "bag" then
                local known = ReadSize(itemID)
                if known and WornVerdict(HoldAgainstWorn(ctx, kind, subClassID, known.size), known) == "spare" then
                    local candidate = { bag = bag, slot = slot, itemID = itemID, size = known.size }
                    plan.candidates[#plan.candidates + 1] = candidate
                    plan.bySlot[SlotKey(bag, slot)] = candidate
                end
            end
        end
    end
    Assign(ctx.bank, plan.smallestWorn, plan.candidates)

    local parts = { string.format("bank:%d/%d", ctx.bank.bought, ctx.bank.unbought) }
    for _, slot in ipairs(ctx.bank.slots) do
        parts[#parts + 1] = string.format("%d:%s:%s:%s", slot.index, slot.state, tostring(slot.kind), tostring(slot.size))
    end
    parts[#parts + 1] = "spares"
    for _, candidate in ipairs(plan.candidates) do
        parts[#parts + 1] = string.format("%d.%d:%d:%s", candidate.bag, candidate.slot, candidate.size,
            tostring(candidate.place))
    end
    plan.signature = table.concat(parts, ",")
    return plan
end

-- The place the bank has for one more ordinary bag of this size, after the carried spares
-- that are as big or bigger have theirs. nil for none; second value: the slot it would beat.
local function PlaceForOneMore(ctx, size)
    local list = {}
    for index, candidate in ipairs(ctx.plan.candidates) do
        list[index] = { bag = candidate.bag, slot = candidate.slot, size = candidate.size }
    end
    local extra = { size = size, extra = true }
    list[#list + 1] = extra
    Assign(ctx.bank, ctx.plan.smallestWorn, list)
    return extra.place, extra.replaces
end

local function BuildContext()
    local bagSlots = NUM_BAG_SLOTS or 4
    local reagentSlots = NUM_REAGENTBAG_SLOTS or 0
    local slots, parts = {}, {}
    for bag = 1, bagSlots + reagentSlots do
        local slot = ReadSlot(bag, bag <= bagSlots and "bag" or "reagent")
        slots[#slots + 1] = slot
        if slot.group == "reagent" and slot.state == "filled" and slot.kind == "profession" then
            seenProfessionBagInReagentSlot = true
        end
        parts[#parts + 1] = string.format("%d:%s:%s:%d:%s", slot.bag, slot.state, tostring(slot.kind),
            slot.size, tostring(slot.itemID or 0))
    end

    local classicRules = ClassicEquipmentRules()
    local professions = ReadProfessions()
    local ctx = {
        slots = slots,
        -- The professions are part of it: learning or dropping one changes which profession
        -- bags the toon has a use for, and nothing else refreshes the icons then.
        signature = table.concat(parts, ",") .. "|professions:" .. professions.signature,
        professions = professions,
        -- Not part of the signature: an equipment change refreshes everything by itself.
        ammoWeapons = ReadAmmoWeapons(),
        reagentTakesProfession = classicRules or seenProfessionBagInReagentSlot,
        reagentTakesProfessionWhy = classicRules and "classic equipment rules (ranged slot shown)" or
            seenProfessionBagInReagentSlot and "a profession bag was seen in it this session" or
            "no: retail equipment rules, and none seen in it this session",
    }
    -- The bank's bag slots and the spare bags kept for them are part of the signature: a slot
    -- bought, a bag put into one, a spare bag gained or moved each change which bag is kept.
    ctx.bank = ReadBankSlots()
    if ctx.bank then
        ctx.plan = PlanForBank(ctx)
        ctx.signature = ctx.signature .. "|" .. ctx.plan.signature
    end
    return ctx
end

local function GetContext()
    if not context then
        context = BuildContext()
    end
    return context
end

function CaerdonBagSlots:InvalidateCaches()
    context = nil
end

local function Fits(kind, slot, ctx)
    if kind == "bag" then
        return slot.group == "bag"
    elseif kind == "reagent" then
        return slot.group == "reagent"
    elseif kind == "quiver" then
        return slot.group == "bag"
    end
    return slot.group == "bag" or ctx.reagentTakesProfession
end

-- How a bag of this kind and size compares with the bag in a filled slot:
--   "better":    it should replace that bag
--   "notBetter": it should not
--   "unknown":   cannot be decided (see the top of the file); blocks both verdicts
--   "skip":      the two are not compared at all (a quiver against anything but a quiver of
--                its own subclass); neither blocks a verdict nor counts towards one
local function Compare(kind, subClassID, size, slot)
    local other, otherSize = slot.kind, slot.size
    if other == "other" then
        return "skip"
    end
    if kind == "quiver" or other == "quiver" then
        if kind == other and slot.subClassID == subClassID then
            return size > otherSize and "better" or "notBetter"
        end
        return "skip"
    end
    if kind == "bag" then
        if other == "bag" then
            return size > otherSize and "better" or "notBetter"
        end
        -- It holds everything a profession or reagent bag does, so the same room is a gain.
        return size >= otherSize and "better" or "notBetter"
    elseif kind == "reagent" then
        if other == "reagent" then
            return size > otherSize and "better" or "notBetter"
        elseif other == "profession" then
            return size > otherSize and "better" or "unknown"
        end
        return "unknown"
    end
    if other == "profession" and slot.subClassID == subClassID then
        return size > otherSize and "better" or "notBetter"
    elseif other == "bag" then
        return size <= otherSize and "notBetter" or "unknown"
    end
    return "unknown"
end

local function SlotLabel(slot)
    if slot.kind == "bag" then
        return "bag"
    elseif slot.kind == "reagent" then
        return "reagent bag"
    elseif slot.kind == "profession" or slot.kind == "quiver" then
        return (type(slot.subTypeName) == "string" and slot.subTypeName ~= "") and slot.subTypeName:lower() or
            (slot.kind == "quiver" and "quiver" or "profession bag")
    end
    return "unknown kind of bag"
end

-- A bag of this kind and size (nil while its tooltip does not say) held against every worn
-- slot it fits: { slotCount, emptySlots, pending, sameKindEquipped, best, blocking,
-- smallestNotBetter, comparisons } (the fields GetItemInfo documents; best, blocking and
-- smallestNotBetter are slots).
HoldAgainstWorn = function(ctx, kind, subClassID, size)
    local tally = { slotCount = 0, emptySlots = 0, pending = false, sameKindEquipped = false, comparisons = {} }
    for _, slot in ipairs(ctx.slots) do
        if Fits(kind, slot, ctx) then
            tally.slotCount = tally.slotCount + 1
            if slot.state == "filled" and slot.kind == kind and slot.subClassID == subClassID then
                tally.sameKindEquipped = true
            end
            local result
            if slot.state == "empty" then
                tally.emptySlots = tally.emptySlots + 1
                result = "empty"
            elseif slot.state == "pending" then
                tally.pending = true
                result = "pending"
            elseif not size then
                result = "size unknown"
            else
                result = Compare(kind, subClassID, size, slot)
                if result == "better" then
                    if not tally.best or slot.size < tally.best.size then
                        tally.best = slot
                    end
                elseif result == "unknown" then
                    tally.blocking = tally.blocking or slot
                elseif result == "notBetter" then
                    if not tally.smallestNotBetter or slot.size < tally.smallestNotBetter.size then
                        tally.smallestNotBetter = slot
                    end
                end
            end
            tally.comparisons[#tally.comparisons + 1] = {
                bag = slot.bag,
                group = slot.group,
                result = result,
                kind = slot.kind,
                size = slot.size,
                itemID = slot.itemID,
                label = slot.state == "filled" and SlotLabel(slot) or nil,
            }
        end
    end
    return tally
end

-- What the worn slots make of a bag, from its tally: "upgrade" or "spare", or why neither
-- ("no slot", "pending", "no use", "no size", "blocked", "not compared"). hasUse: false for a
-- quiver or a profession bag the toon has no use for, which an empty slot does not make an
-- upgrade.
WornVerdict = function(tally, size, hasUse)
    if tally.slotCount == 0 then
        return "no slot"
    elseif tally.pending then
        return "pending"
    elseif tally.emptySlots > 0 and hasUse == false then
        return "no use"
    elseif tally.emptySlots > 0 then
        -- Any bag beats an empty slot, so the size does not have to be readable for this.
        return "upgrade"
    elseif not size then
        return "no size"
    elseif tally.best then
        return "upgrade"
    elseif tally.blocking then
        return "blocked"
    elseif not tally.smallestNotBetter then
        return "not compared"
    end
    return "spare"
end

-- nil for anything that is neither a Container nor a Quiver item, otherwise
--   { kind = "bag" | "reagent" | "profession" | "quiver",
--     subClassID, subTypeName = the item's subclass within its item class,
--     isUpgrade = true when it belongs in a bag slot now,
--     isSpare = true when it would improve none of the slots it fits,
--     reason = why, in words,
--     size, sizeText, sizeMatchedBy = how big it is and the tooltip line that said so,
--     slotCount, emptySlots = the slots it fits,
--     reagentSlotCounts = for a profession bag, whether the reagent bag slot is one of them,
--     hasUse = for a quiver or a profession bag, whether the toon has a use for it (the
--       weapon equipped, a matching profession, or such a bag already equipped); false keeps
--       an empty slot from making it an upgrade. nil when nothing is asked,
--     usedBy = for a quiver or a profession bag, what it takes to have a use for it, in words,
--     replacesBag = the container whose bag it would replace, when it is an upgrade for a
--       filled slot,
--     comparisons = { { bag, group, result, kind, size, itemID, label } } for every slot it
--       fits; result is "empty", "pending", "size unknown" or one of Compare's,
--     bankPlace = for an ordinary bag that is a spare for the worn slots, the place the bank
--       has for it (so isSpare is false): "free" or "smaller", a place to fill now, which
--       makes it an upgrade (isUpgrade, with replacesBankSlot for "smaller"); "unknown" or
--       "unbought", which keep it with neither verdict,
--     bankJudged = where the bank was asked, in words: as which of the bags it was held }
-- bag, slot: the carried slot the copy lies in, for the bank's part, where one bag takes one
-- place. Without them the item is held as one more bag after the carried ones.
function CaerdonBagSlots:GetItemInfo(itemID, itemLink, bag, slot)
    if not itemID then
        return nil
    end
    local kind, subClassID, subTypeName = ClassifyItem(itemID)
    if not kind then
        return nil
    end

    local ctx = GetContext()
    local info = {
        kind = kind,
        subClassID = subClassID,
        subTypeName = subTypeName,
        isUpgrade = false,
        isSpare = false,
        slotCount = 0,
        emptySlots = 0,
        comparisons = {},
    }
    if kind == "profession" then
        info.reagentSlotCounts = ctx.reagentTakesProfession
    end

    local size = ReadSize(itemID, itemLink)
    if size then
        info.size = size.size
        info.sizeText = size.text
        info.sizeMatchedBy = size.matchedBy
    end

    local tally = HoldAgainstWorn(ctx, kind, subClassID, size and size.size or nil)
    info.slotCount, info.emptySlots, info.comparisons = tally.slotCount, tally.emptySlots, tally.comparisons
    local sameKindEquipped = tally.sameKindEquipped

    if kind == "quiver" then
        -- Whether this toon shoots what the quiver holds: the weapon for it is equipped, or a
        -- quiver of the same kind already is. An unknown quiver subclass takes either weapon.
        local weapons = ctx.ammoWeapons
        local hasWeapon
        if subClassID == QUIVER_SUBCLASS then
            hasWeapon = weapons.arrows
        elseif subClassID == AMMO_POUCH_SUBCLASS then
            hasWeapon = weapons.bullets
        else
            hasWeapon = weapons.arrows or weapons.bullets
        end
        info.hasUse = hasWeapon or sameKindEquipped
        info.usedBy = subClassID == QUIVER_SUBCLASS and "a bow or crossbow equipped" or
            subClassID == AMMO_POUCH_SUBCLASS and "a gun equipped" or "a bow, crossbow or gun equipped"
        info.usedByHave = weapons.text
    elseif kind == "profession" then
        -- Whether this toon deals in what the bag holds. A subclass the table does not know is
        -- not asked.
        local users = PROFESSION_BAG_USERS[subClassID]
        local hasProfession
        if subClassID == SOUL_SUBCLASS then
            local _, classFile = UnitClass("player")
            hasProfession = classFile == "WARLOCK"
            info.usedBy = "a warlock"
            info.usedByHave = "class " .. tostring(classFile)
        elseif users then
            hasProfession = false
            for _, skillLine in ipairs(users.lines) do
                if ctx.professions.lines[skillLine] then
                    hasProfession = true
                    break
                end
            end
            info.usedBy = "one of " .. users.names
            info.usedByHave = "professions: " .. ctx.professions.text
        end
        if hasProfession ~= nil then
            info.hasUse = hasProfession or sameKindEquipped
        end
    end

    local best, blocking, smallestNotBetter = tally.best, tally.blocking, tally.smallestNotBetter
    local verdict = WornVerdict(tally, size, info.hasUse)
    if verdict == "no slot" then
        info.reason = "this client has no slot for this kind of bag"
    elseif verdict == "pending" then
        info.reason = "a bag slot's contents are not known yet"
    elseif verdict == "no use" then
        info.reason = string.format("a slot is empty, but this toon has no use for it: it takes %s (%s)",
            tostring(info.usedBy), tostring(info.usedByHave))
    elseif verdict == "upgrade" and info.emptySlots > 0 then
        info.isUpgrade = true
        info.reason = info.emptySlots == 1 and "a slot it fits is empty" or
            string.format("%d slots it fits are empty", info.emptySlots)
    elseif verdict == "no size" then
        info.reason = "the tooltip's slot count is not readable yet"
    elseif verdict == "upgrade" then
        info.isUpgrade = true
        info.replacesBag = best.bag
        info.reason = string.format("%s the %s in container %d (%d slots)",
            size.size > best.size and "bigger than" or "as big as, and holds more than,",
            SlotLabel(best), best.bag, best.size)
    elseif verdict == "blocked" then
        info.reason = string.format(
            "against the %s in container %d (%d slots) it cannot be decided which is worth more, so no verdict",
            SlotLabel(blocking), blocking.bag, blocking.size)
    elseif verdict == "not compared" then
        info.reason = kind == "quiver" and
            "no quiver of its kind is equipped and no slot is empty; a quiver is not compared with bags" or
            "every slot it fits holds a quiver or an unknown kind of bag; not compared"
    else
        info.isSpare = true
        info.reason = string.format("would improve none of the slots it fits (the smallest bag there: %s, %d slots)",
            SlotLabel(smallestNotBetter), smallestNotBetter.size)
    end

    -- A spare for the worn slots that the bank has a place for is no spare (the top of the
    -- bank's part of this file). Ordinary bags only.
    if info.isSpare and kind == "bag" and ctx.bank then
        local candidate = bag ~= nil and slot ~= nil and ctx.plan.bySlot[SlotKey(bag, slot)] or nil
        local place, replaces
        if candidate and candidate.itemID == itemID then
            place, replaces = candidate.place, candidate.replaces
        else
            place, replaces = PlaceForOneMore(ctx, size.size)
        end
        info.bankJudged = candidate and "the spare bag in this slot" or "one more bag, after the spare bags carried"
        info.bankPlace = place
        if place == "free" or place == "smaller" then
            -- A place to fill now: it belongs in a slot, as it would in a worn one.
            info.isSpare, info.isUpgrade = false, true
            info.replacesBankSlot = replaces and replaces.index or nil
            info.reason = "a spare for the worn slots that belongs in the bank: " .. (
                place == "free" and "a bag slot bought there has no bag in it" or
                string.format("bigger than the bag in its bag slot %d (%d slots)", replaces.index, replaces.size))
        elseif place then
            info.isSpare = false
            info.reason = "a spare for the worn slots, kept for the bank: " .. (
                place == "unknown" and "a bag slot bought there holds a bag whose room is not known yet" or
                string.format("a bag slot there is still to be bought, and it is as big as the smallest bag worn (%d slots)",
                    ctx.plan.smallestWorn))
        else
            info.reason = info.reason .. "; and the bank has no place for it"
        end
    end

    return info
end

-- For the status cache's key: for a carried slot whose ordinary bag is a spare for the worn
-- slots that the bank has a place for, "|bn" where the place is one to fill now and "|bl"
-- where it is none yet; nil for any other. Two bags of one link do not share a verdict where
-- the bank's places for them differ.
function CaerdonBagSlots:KeyPart(itemID, bag, slot)
    if not itemID or bag == nil or slot == nil then
        return nil
    end
    -- Asked for every item in a slot: the plan's own table says whether it is one of its bags.
    local ctx = GetContext()
    local candidate = ctx.plan and ctx.plan.bySlot[SlotKey(bag, slot)]
    if not (candidate and candidate.itemID == itemID and candidate.place) then
        return nil
    end
    return (candidate.place == "free" or candidate.place == "smaller") and "|bn" or "|bl"
end

-- For the Debug Frame export: what the rule reads of the bank and makes of the spare bags
-- carried. nil on a client whose bank takes no bags.
--   { bought, unbought, free, unknown, smallestWorn, slots = { text }, spares = { text } }
function CaerdonBagSlots:GetBankPlanDebugState()
    local ctx = GetContext()
    if not ctx.bank then
        return nil
    end
    local state = { bought = ctx.bank.bought, unbought = ctx.bank.unbought, free = ctx.bank.free,
        unknown = ctx.bank.unknown, smallestWorn = ctx.plan.smallestWorn, slots = {}, spares = {} }
    for _, slot in ipairs(ctx.bank.slots) do
        state.slots[#state.slots + 1] = string.format("bag slot %d: %s", slot.index,
            slot.state == "empty" and "empty" or string.format("%s, %s slots (%s, item %s)%s",
                slot.kind == "bag" and "bag" or slot.kind and ("no ordinary bag: " .. slot.kind) or "no bag",
                tostring(slot.size or "?"),
                tostring(slot.itemID and C_Item.GetItemNameByID and C_Item.GetItemNameByID(slot.itemID) or "unknown"),
                tostring(slot.itemID or "?"),
                slot.state == "pending" and "; its room is not known yet, so a bag is kept for it" or
                slot.kind ~= "bag" and "; no place for an ordinary bag" or ""))
    end
    for _, candidate in ipairs(ctx.plan.candidates) do
        state.spares[#state.spares + 1] = string.format("bag %d slot %d: %s (item %d), %d slots: %s", candidate.bag,
            candidate.slot, tostring(C_Item.GetItemNameByID and C_Item.GetItemNameByID(candidate.itemID) or "unknown"),
            candidate.itemID, candidate.size,
            candidate.place == "free" and "belongs in a bought slot with no bag in it" or
            candidate.place == "smaller" and string.format("belongs in bag slot %d, whose bag is smaller (%d slots)",
                candidate.replaces.index, candidate.replaces.size) or
            candidate.place == "unknown" and "kept for a bought slot whose bag's room is not known yet" or
            candidate.place == "unbought" and "kept for a slot still to be bought" or "no place for it")
    end
    return state
end

-- For the Debug Frame export: every slot with what is in it, and how tooltips are read.
function CaerdonBagSlots:GetDebugState()
    local ctx = GetContext()
    local slots, format = GetSlotsPattern()
    local state = {
        format = format,
        formatIsDefault = not (type(CONTAINER_SLOTS) == "string" and CONTAINER_SLOTS ~= ""),
        pattern = slots.pattern,
        reagentTakesProfession = ctx.reagentTakesProfession,
        reagentTakesProfessionWhy = ctx.reagentTakesProfessionWhy,
        ammoWeapons = string.format("arrows %s, bullets %s (%s)", tostring(ctx.ammoWeapons.arrows),
            tostring(ctx.ammoWeapons.bullets), ctx.ammoWeapons.text),
        professions = ctx.professions.text,
        groups = { bag = { slots = {} }, reagent = { slots = {} } },
    }
    for _, slot in ipairs(ctx.slots) do
        local group = state.groups[slot.group]
        local name = slot.itemID and C_Item.GetItemNameByID and C_Item.GetItemNameByID(slot.itemID) or nil
        if slot.state == "empty" then
            group.slots[#group.slots + 1] = string.format("container %d: empty", slot.bag)
        else
            if slot.state == "pending" then
                group.pending = true
            end
            -- Everything the client says about the bag that is really there: what a slot
            -- accepts is not documented, so this is how it gets found out.
            group.slots[#group.slots + 1] = string.format(
                "container %d: %s, %d slots (%s, item %s, class %s / subclass %s \"%s\", container family %s, item family %s, IsInventoryItemProfessionBag %s)",
                slot.bag,
                slot.state == "pending" and "pending" or
                slot.kind == "profession" and "profession bag" or
                slot.kind == "quiver" and "quiver" or
                slot.kind == "other" and "not compared" or SlotLabel(slot),
                slot.size, tostring(name or "unknown"), tostring(slot.itemID or "?"),
                tostring(slot.classID), tostring(slot.subClassID), tostring(slot.subTypeName),
                tostring(slot.family), tostring(slot.itemFamily), tostring(slot.isProfessionBag))
        end
    end
    return state
end

------------------------------------------------------------------------------------------
-- The bank's bag slots, for the export
------------------------------------------------------------------------------------------
--
-- Everything the client says of the bank's bag slots, by each way there is of asking, as it
-- is now and as it was while the bank was last open this session. No verdict reads this: it
-- is how what the client answers with the bank closed was found out (ReadBankSlots is what
-- the verdicts read), and how a change of that would be seen.

local BANK_TYPES = { { key = "Character", label = "the toon's bank", first = "CharacterBankTab_1", slots = "Characterbanktab" },
    { key = "Account", label = "the account's bank", first = "AccountBankTab_1", slots = "Accountbanktab" } }
-- A bank's events come in runs (one for each slot that changed); one reading follows a run.
local BANK_READ_SECONDS = 0.3

local bankOpen, bankOpens = false, 0
-- { lines = { ... }, at = GetTime() } as read while the bank was last open this session.
local bankSeenOpen

local function Said(value, problem)
    if problem then
        return problem
    end
    return tostring(value)
end

-- One bag slot of a bank, by each way the client has of naming what is in it.
local function DescribeBankSlot(bankType, entry, index)
    local parts = {}
    local container = Enum.BagIndex and Enum.BagIndex[entry.first]
    if container then
        container = container + index - 1
        local size, sizeProblem = Answer(C_Container.GetContainerNumSlots, container)
        local free, freeProblem, family = Answer(C_Container.GetContainerNumFreeSlots, container)
        parts[#parts + 1] = string.format("container %d, %s slots (%s free, family %s)", container,
            Said(size, sizeProblem), Said(free, freeProblem), tostring(family))
    else
        parts[#parts + 1] = "no container named for it"
    end

    -- The three ways to the bag in the slot: the slot as an item's place (what the bank's own
    -- button shows), the bank's inventory slot, and the container's.
    local found = {}
    local slotsBag = Enum.BagIndex and Enum.BagIndex[entry.slots]
    if slotsBag and ItemLocation and C_Item.DoesItemExist then
        local location = ItemLocation:CreateFromBagAndSlot(slotsBag, index)
        local exists, problem = Answer(C_Item.DoesItemExist, location)
        local itemID = exists and Answer(C_Item.GetItemID, location) or nil
        found[#found + 1] = { "as an item's place", itemID, problem or (not exists and "nothing there" or nil) }
    end
    local bankSlot = C_Bank.BankBagTypeAndIDToInvSlot
    if bankSlot then
        local inventorySlot, problem = Answer(bankSlot, bankType, index)
        -- Blizzard's own button asks for the slot after the one this names.
        local itemID = type(inventorySlot) == "number" and Answer(GetInventoryItemID, "player", inventorySlot + 1) or nil
        found[#found + 1] = { string.format("by the bank's inventory slot (%s, asked one on)", Said(inventorySlot, problem)),
            itemID, not itemID and "nothing there" or nil }
    end
    if container and C_Container.ContainerIDToInventoryID then
        local inventorySlot, problem = Answer(C_Container.ContainerIDToInventoryID, container)
        local itemID = type(inventorySlot) == "number" and Answer(GetInventoryItemID, "player", inventorySlot) or nil
        found[#found + 1] = { string.format("by the container's inventory slot (%s)", Said(inventorySlot, problem)),
            itemID, not itemID and "nothing there" or nil }
    end
    for _, way in ipairs(found) do
        local itemID = way[2]
        if itemID then
            local kind, _, subTypeName = ClassifyItem(itemID)
            local known = ReadSize(itemID)
            parts[#parts + 1] = string.format("%s: item %d %s (%s \"%s\", %s slots by its tooltip)", way[1], itemID,
                tostring(C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID) or "unknown"),
                tostring(kind or "no bag"), tostring(subTypeName), tostring(known and known.size or "?"))
        else
            parts[#parts + 1] = string.format("%s: %s", way[1], tostring(way[3]))
        end
    end
    return string.format("bag slot %d: %s", index, table.concat(parts, "; "))
end

-- Every bank's bag slots as the client says them right now, as lines of text.
local function ReadBank()
    local lines = {}
    if not (C_Bank and Enum.BankType) then
        lines[1] = "this client has no C_Bank"
        return lines
    end

    local usesBags = C_Bank.ShouldUsePlayerBagsInBank
    lines[#lines + 1] = string.format("the bank's tabs hold the toon's bags: %s",
        usesBags and Said(Answer(usesBags)) or "no (the client has no C_Bank.ShouldUsePlayerBagsInBank)")

    local mostTabs = C_Bank.FetchMaxNumBankTabs
    for _, entry in ipairs(BANK_TYPES) do
        local bankType = Enum.BankType[entry.key]
        if bankType ~= nil then
            local most, mostProblem
            if mostTabs then
                most, mostProblem = Answer(mostTabs, bankType)
            else
                mostProblem = "not said by this client"
            end
            local bought, boughtProblem = Answer(C_Bank.FetchNumPurchasedBankTabs, bankType)
            local nextTab, nextProblem = Answer(C_Bank.FetchNextPurchasableBankTabData, bankType)
            local tabs, tabsProblem = Answer(C_Bank.FetchPurchasedBankTabData, bankType)
            local tabText = tabsProblem
            if type(tabs) == "table" then
                local ids = {}
                for _, tab in ipairs(tabs) do
                    ids[#ids + 1] = tostring(tab.ID)
                end
                tabText = #ids > 0 and table.concat(ids, ", ") or "none"
            elseif not tabsProblem then
                tabText = tostring(tabs)
            end
            lines[#lines + 1] = string.format(
                "%s: can be viewed %s, can be used %s; tabs bought %s of %s (has the most %s, can buy one %s); the next costs %s; tabs named: %s",
                entry.label, Said(Answer(C_Bank.CanViewBank, bankType)), Said(Answer(C_Bank.CanUseBank, bankType)),
                Said(bought, boughtProblem), Said(most, mostProblem),
                Said(Answer(C_Bank.HasMaxBankTabs, bankType)), Said(Answer(C_Bank.CanPurchaseBankTab, bankType)),
                nextProblem or (type(nextTab) == "table" and
                    string.format("%s copper (can afford %s)", tostring(nextTab.tabCost), tostring(nextTab.canAfford)) or
                    "nothing (none is named)"),
                tostring(tabText))

            local count = tonumber(most) or tonumber(bought) or (type(tabs) == "table" and #tabs) or 0
            for index = 1, math.min(count, MOST_BANK_TABS) do
                lines[#lines + 1] = "  - " .. DescribeBankSlot(bankType, entry, index)
            end
        end
    end
    return lines
end

-- For the Debug Frame export: the bank's bag slots now, and as they read while the bank was
-- last open this session ({ open, opens, lines, seenOpen = { lines, at } or nil, same }).
function CaerdonBagSlots:GetBankDebugState()
    local state = { open = bankOpen, opens = bankOpens, lines = ReadBank(), seenOpen = bankSeenOpen }
    if bankSeenOpen then
        state.same = table.concat(state.lines, "\n") == table.concat(bankSeenOpen.lines, "\n")
    end
    return state
end

local bankReadTimer

local function NoteBankWhileOpen()
    bankReadTimer = nil
    if bankOpen then
        bankSeenOpen = { lines = ReadBank(), at = GetTime() }
    end
end

local bankFrame = CreateFrame("Frame")
for _, event in ipairs({ "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED", "BANK_TABS_CHANGED" }) do
    bankFrame:RegisterEvent(event)
end
bankFrame:SetScript("OnEvent", function(_, event)
    if event == "BANKFRAME_OPENED" then
        bankOpen = true
        bankOpens = bankOpens + 1
    elseif event == "BANKFRAME_CLOSED" then
        bankOpen = false
        return
    end
    if bankOpen and not bankReadTimer then
        bankReadTimer = C_Timer.NewTimer(BANK_READ_SECONDS, NoteBankWhileOpen)
    end
end)

-- For the Debug Frame export: the item's bag family bits (see ItemFamily).
function CaerdonBagSlots:GetItemFamily(itemInfo)
    return ItemFamily(itemInfo)
end

-- Equipping, swapping or removing a bag changes the verdict for every other bag on screen,
-- and only the slots that changed are redrawn. Refresh everything when the bag slots changed.
-- The bank's bag slots and the spare bags kept for them are in the signature too.
local recheckTimer

local function CheckForChange()
    if not context then
        -- Nothing was judged since the last refresh, so nothing on screen can be stale.
        return
    end
    local current = BuildContext()
    if current.signature ~= context.signature or
        current.reagentTakesProfession ~= context.reagentTakesProfession then
        CaerdonBagSlots:InvalidateCaches()
        if CaerdonWardrobe and CaerdonWardrobe.RefreshItems then
            CaerdonWardrobe:RefreshItems("bag slots")
        end
    else
        context = current
    end
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("BAG_UPDATE_DELAYED")
-- Fires when a bag slot's content changes; guarded in case a client does not have it.
pcall(eventFrame.RegisterEvent, eventFrame, "BAG_CONTAINER_UPDATE")
-- The bank's bag slots: a bag put into one or taken out, a slot bought, and the bank opened,
-- with which the client may know more than it did.
for _, event in ipairs({ "PLAYERBANKSLOTS_CHANGED", "BANK_TABS_CHANGED", "BANKFRAME_OPENED" }) do
    eventFrame:RegisterEvent(event)
end
-- A profession learned or dropped is not listened for here: the refresh watcher reads the
-- professions on SKILL_LINES_CHANGED and refreshes everything when they changed
-- (CaerdonRefresh.lua). They stay in the signature, for a change the watcher has not read yet.
eventFrame:SetScript("OnEvent", function()
    if not context then
        return
    end
    CheckForChange()
    if recheckTimer then
        recheckTimer:Cancel()
    end
    recheckTimer = C_Timer.NewTimer(RECHECK_SECONDS, function()
        recheckTimer = nil
        CheckForChange()
    end)
end)
