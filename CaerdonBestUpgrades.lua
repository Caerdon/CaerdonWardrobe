-- Only the best upgrade in the bags and the bank keeps its arrow (Icon.BestUpgradeOnly, off by
-- default: the arrow has been on every upgrade, and the player asks for this).
--
-- Of the upgrades for one slot, the one the toon would put on keeps the arrow and the others
-- lose it. Only the drawing changes: each piece's status stays the upgrade it is, as for an
-- upgrade for another spec whose arrow is off, so a lesser upgrade is never offered for sale
-- while the player is still choosing, and once the best is worn the others are no upgrades
-- and are judged as any piece is.
--
-- The bags come first: the best piece in the bags keeps its arrow whatever the bank holds,
-- since the bank is not always at hand. A piece in the bank keeps its arrow only where it
-- would be chosen with the bags counted in, so an open bank shows what is better than the
-- bags have. The bank's containers answer only while it is open, and its buttons are only
-- on screen then; nothing is remembered of it.
--
-- What is ranked is what the equipment code says each arrow was decided by (upgradeRanks on
-- the transmog info, UpgradeRanks in types/EquipmentMixin.lua): the addon's own comparison
-- for what is worn, by Pawn's values, and a higher item level. Two pieces are ranked against
-- each other only where they were measured the same way against the same gear (an entry's
-- measure, scale, slots and what is in each slot). The slots are filled in order: the best
-- piece replaces the weakest of them, the next is compared with what is left, so two rings
-- can both keep their arrows where both are worth wearing. An arrow that cannot be ranked so
-- stays: Pawn's own verdict with no numbers, the unique rule, an arrow for gear the toon is
-- not wearing, a weapon weighed with a partner, a weapon by its level. While a piece of
-- equipment in the bags or the bank has no verdict yet, every arrow stays, and the ranking is
-- made again shortly (Recheck). An upgrade the toon is not of the level for is ranked among
-- such pieces alone, so it never takes the arrow from one it can wear now.
--
-- A piece does not compete where its arrow would not be drawn: the player's item rule gives it
-- the sell or the mail icon, or it is a gear set's piece and the arrow is off for those.
local ADDON_NAME, NS = ...

CaerdonBestUpgrades = {}

local function IsOn()
    local iconConfig = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Icon
    return iconConfig ~= nil and iconConfig.BestUpgradeOnly == true
end

function CaerdonBestUpgrades:IsOn()
    return IsOn()
end

-- What can be worn and has no arrow to rank.
local NOT_RANKED = {
    [""] = true,
    INVTYPE_NON_EQUIP_IGNORE = true,
    INVTYPE_BAG = true,
    INVTYPE_QUIVER = true,
    INVTYPE_TABARD = true,
    INVTYPE_BODY = true,
}

-- Statuses whose icon is not the arrow, given by the player's rule for the item.
local NOT_DRAWN = { sellable = true, auction = true, auctionGoods = true, send = true }

-- The containers: the bags, then the bank's tabs, the toon's and the account's. Both clients
-- name nine of each (Enum.BagIndex.CharacterBankTab_1 to _9, AccountBankTab_1 to _9); one not
-- bought, and every one while the bank is closed, answers with no slots.
local BANK_PREFIXES = { "CharacterBankTab_", "AccountBankTab_" }
local BANK_TABS = 9

local function Containers()
    local list = {}
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do
        list[#list + 1] = { bag = bag, stored = false }
    end
    local bagIndex = Enum.BagIndex
    if bagIndex then
        for _, prefix in ipairs(BANK_PREFIXES) do
            for tab = 1, BANK_TABS do
                local bag = bagIndex[prefix .. tab]
                if type(bag) == "number" then
                    list[#list + 1] = { bag = bag, stored = true }
                end
            end
        end
    end
    return list
end

local function Key(bag, slot)
    return tostring(bag) .. ":" .. tostring(slot)
end

-- The pieces of equipment in the bags and the bank: { bag, slot, key, itemID, link, stored },
-- and a text that changes when any of them does.
local function ReadCopies()
    local copies, parts = {}, {}
    for _, container in ipairs(Containers()) do
        local bag = container.bag
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local itemID = C_Container.GetContainerItemID(bag, slot)
            if itemID then
                local _, _, _, equipLocation = C_Item.GetItemInfoInstant(itemID)
                if equipLocation and not NOT_RANKED[equipLocation] then
                    local link = C_Container.GetContainerItemLink(bag, slot)
                    copies[#copies + 1] = { bag = bag, slot = slot, key = Key(bag, slot), itemID = itemID, link = link,
                        stored = container.stored }
                    parts[#parts + 1] = Key(bag, slot) .. "=" .. tostring(link)
                end
            end
        end
    end
    return copies, table.concat(parts, ",")
end

-- What the ranking holds now; nil until a draw or a tooltip asks, and after a refresh.
--   copies, signature   ReadCopies'
--   byKey               the copies by Key
--   waiting             a piece of equipment that has no verdict yet: every arrow stays
--   groups              group key -> { entries, kept }
local context
-- How often the ranking was made again for a piece with no verdict, since the last that had
-- them all.
local rechecks = 0
local MAX_RECHECKS = 20
local RECHECK_SECONDS = 0.25
local recheckDue = false

-- Whether a gear set's piece has the arrow at all (Icon.ShowUpgradeOnGearSets).
local function ArrowOnSetPieces()
    local iconConfig = CaerdonWardrobeConfig and CaerdonWardrobeConfig.Icon
    return not (iconConfig and iconConfig.ShowUpgradeOnGearSets == false)
end

-- One copy's verdict, as every button of it is drawn from (GetCaerdonStatus, from the status
-- cache where it is there). false where the copy has no verdict yet; nil where it is gone.
local function Judge(copy, onLoaded)
    local item = CaerdonItem:CreateFromBagAndSlot(copy.bag, copy.slot)
    if item:IsItemEmpty() then
        return nil
    end
    if not item:IsItemDataCached() then
        local now = true
        item:ContinueOnItemLoad(function()
            if not now then
                onLoaded()
            end
        end)
        now = false
        if not item:IsItemDataCached() then
            return false
        end
    end
    local ok, isReady, status, _, _, transmogInfo = xpcall(function()
        return item:GetCaerdonStatus()
    end, geterrorhandler())
    if not ok or not isReady then
        return false
    end
    copy.item, copy.status, copy.info = item, status, transmogInfo
    return true
end

local function GroupKey(later, rank)
    local against = {}
    for index, value in ipairs(rank.against) do
        against[index] = string.format("%.4f", value)
    end
    local slots = {}
    for index, slot in ipairs(rank.slots) do
        slots[index] = tostring(slot)
    end
    return table.concat({ later and "later" or "now", rank.measure, tostring(rank.scale), table.concat(slots, ","),
        table.concat(against, ",") }, "|")
end

-- The better of two entries: the higher value, then the one in the bags, then the first by
-- container and slot, so that the answer stays the same from one reading to the next.
local function Better(left, right)
    if left.value ~= right.value then
        return left.value > right.value
    end
    if left.copy.stored ~= right.copy.stored then
        return not left.copy.stored
    end
    if left.copy.bag ~= right.copy.bag then
        return left.copy.bag < right.copy.bag
    end
    return left.copy.slot < right.copy.slot
end

-- The entries that would be put on, best first, into the slots as they hold now (against):
-- each replaces the weakest piece left, while it beats it.
local function Fill(entries, against)
    table.sort(entries, Better)
    local held = {}
    for index, value in ipairs(against) do
        held[index] = value
    end
    local chosen = {}
    for _, entry in ipairs(entries) do
        local weakest = 1
        for index = 2, #held do
            if held[index] < held[weakest] then
                weakest = index
            end
        end
        local base = held[weakest] or 0
        if not (entry.value > 0 and entry.value > base * entry.threshold) then
            break
        end
        chosen[entry] = true
        held[weakest] = entry.value
    end
    return chosen
end

local function ScheduleRecheck()
    if recheckDue or rechecks >= MAX_RECHECKS then
        return
    end
    recheckDue = true
    C_Timer.After(RECHECK_SECONDS, function()
        recheckDue = false
        rechecks = rechecks + 1
        CaerdonBestUpgrades:Recheck("a piece of equipment had no verdict yet")
    end)
end

local function BuildContext(copies, signature)
    local ctx = { copies = copies, signature = signature, byKey = {}, groups = {}, waiting = false }
    for _, copy in ipairs(copies) do
        ctx.byKey[copy.key] = copy
        local judged = Judge(copy, ScheduleRecheck)
        if judged == false then
            ctx.waiting = true
        elseif judged then
            local info = copy.info
            local ranks = info and info.isUpgrade and info.upgradeRanks
            local drawn = ranks and not NOT_DRAWN[copy.status]
            if drawn and not ArrowOnSetPieces() then
                local itemData = copy.item:GetItemData()
                local sets = itemData and itemData.GetEquipmentSets and itemData:GetEquipmentSets()
                drawn = not (sets and #sets > 0)
            end
            if drawn then
                local later = copy.status == "upgradeLowSkill" or info.upgradeStatus == "upgradeLowSkill"
                copy.entries = {}
                for _, rank in ipairs(ranks) do
                    local key = GroupKey(later, rank)
                    local group = ctx.groups[key]
                    if not group then
                        group = { against = rank.against, entries = {} }
                        ctx.groups[key] = group
                    end
                    local entry = { copy = copy, value = rank.value, threshold = rank.threshold, group = group }
                    group.entries[#group.entries + 1] = entry
                    copy.entries[#copy.entries + 1] = entry
                end
            end
        end
    end

    for _, group in pairs(ctx.groups) do
        local carried = {}
        for _, entry in ipairs(group.entries) do
            if not entry.copy.stored then
                carried[#carried + 1] = entry
            end
        end
        -- The bags' best, whatever the bank holds; the bank's, where it beats them.
        local fromBags = Fill(carried, group.against)
        local fromAll = Fill(group.entries, group.against)
        group.kept = {}
        for _, entry in ipairs(group.entries) do
            if (entry.copy.stored and fromAll[entry]) or (not entry.copy.stored and fromBags[entry]) then
                group.kept[#group.kept + 1] = entry
                entry.kept = true
            end
        end
        table.sort(group.kept, Better)
    end

    for _, copy in ipairs(copies) do
        if copy.entries and #copy.entries > 0 then
            local outdone = true
            for _, entry in ipairs(copy.entries) do
                if entry.kept then
                    outdone = false
                end
            end
            copy.outdone = outdone and not ctx.waiting
        end
    end

    if ctx.waiting then
        ScheduleRecheck()
    else
        rechecks = 0
    end
    return ctx
end

local function GetContext()
    if not context then
        context = BuildContext(ReadCopies())
    end
    return context
end

function CaerdonBestUpgrades:InvalidateCaches()
    context = nil
    rechecks = 0
end

-- The keys of the copies that lost their arrow.
local function OutdoneKeys(ctx)
    local keys = {}
    if ctx then
        for _, copy in ipairs(ctx.copies) do
            if copy.outdone then
                keys[copy.key] = copy.itemID
            end
        end
    end
    return keys
end

-- The ranking made again, and the buttons whose arrow it gives or takes away asked for again
-- (CaerdonWardrobe:AskAgainAtSlots). Nothing is judged anew that the status cache has.
function CaerdonBestUpgrades:Recheck(why)
    if not IsOn() or not context then
        return
    end
    local before = OutdoneKeys(context)
    context = BuildContext(ReadCopies())
    local after = OutdoneKeys(context)
    local changed = {}
    for key in pairs(before) do
        if after[key] == nil then
            changed[key] = true
        end
    end
    for key in pairs(after) do
        if before[key] == nil then
            changed[key] = true
        end
    end
    if next(changed) and CaerdonWardrobe and CaerdonWardrobe.AskAgainAtSlots then
        CaerdonWardrobe:AskAgainAtSlots(changed, why)
    end
end

-- The copy's place in the ranking, for a copy in a slot of the bags or the bank; nil for any
-- other item, with the setting off, and for a copy that is no ranked upgrade.
--   outdone   the copy loses its arrow: another piece is better (false while a piece of
--             equipment has no verdict yet)
--   waiting   a piece of equipment in the bags or the bank has no verdict yet
--   better    the pieces that keep their arrows in its place, the best first: { item ID,
--             link, stored }
--   entries   what it was ranked by: { measure, scale, slots, against, value, kept }
local function CopyOf(item)
    if not IsOn() or not item or item:IsItemEmpty() or not item:HasItemLocationBankOrBags() then
        return nil
    end
    local bag, slot = item:GetItemLocation():GetBagAndSlot()
    local ctx = GetContext()
    local copy = ctx.byKey[Key(bag, slot)]
    if not copy or copy.itemID ~= item:GetItemID() then
        return nil
    end
    return copy, ctx
end

function CaerdonBestUpgrades:IsOutdone(item)
    local copy = CopyOf(item)
    return copy ~= nil and copy.outdone == true
end

function CaerdonBestUpgrades:GetCopyInfo(item)
    local copy, ctx = CopyOf(item)
    if not copy or not copy.entries then
        return nil
    end
    local info = { outdone = copy.outdone == true, waiting = ctx.waiting, better = {}, entries = {} }
    local named = {}
    for _, entry in ipairs(copy.entries) do
        for _, kept in ipairs(entry.group.kept) do
            if kept.copy ~= copy and not named[kept.copy] then
                named[kept.copy] = true
                info.better[#info.better + 1] = { itemID = kept.copy.itemID, link = kept.copy.link,
                    stored = kept.copy.stored, bag = kept.copy.bag, slot = kept.copy.slot, value = kept.value }
            end
        end
    end
    table.sort(info.better, function(left, right) return left.value > right.value end)
    for _, rank in ipairs(copy.info.upgradeRanks) do
        info.entries[#info.entries + 1] = { measure = rank.measure, scale = rank.scale, slots = rank.slots,
            against = rank.against, value = rank.value }
    end
    for index, entry in ipairs(copy.entries) do
        if info.entries[index] then
            info.entries[index].kept = entry.kept == true
        end
    end
    return info
end

-- For the Debug Frame export: how many pieces of equipment were read, how many groups were
-- ranked, and whether every piece had its verdict.
function CaerdonBestUpgrades:GetDebugState()
    if not IsOn() then
        return nil
    end
    local ctx = GetContext()
    local groups, outdone = 0, 0
    for _ in pairs(ctx.groups) do
        groups = groups + 1
    end
    for _, copy in ipairs(ctx.copies) do
        if copy.outdone then
            outdone = outdone + 1
        end
    end
    return { copies = #ctx.copies, groups = groups, outdone = outdone, waiting = ctx.waiting, rechecks = rechecks }
end

-- A piece looted, bought, sold, moved, or put in the bank or taken out changes which piece is
-- the best, and only the slots that changed are drawn again by their windows. The ranking is
-- made again where the pieces of equipment held are not the ones read, and the buttons whose
-- arrow that changes are asked for again. What is worn refreshes by itself.
local eventFrame = CreateFrame("Frame")
for _, event in ipairs({ "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED", "PLAYERBANKSLOTS_CHANGED" }) do
    eventFrame:RegisterEvent(event)
end
eventFrame:SetScript("OnEvent", function()
    if not IsOn() or not context then
        -- Nothing was drawn by the ranking since the last refresh, so nothing can be stale.
        return
    end
    local _, signature = ReadCopies()
    if signature ~= context.signature then
        rechecks = 0
        CaerdonBestUpgrades:Recheck("the equipment held changed")
    end
end)
