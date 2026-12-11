-- Vendor goods.
--
-- Whether vendors everywhere sell an item. The ingredient rule asks: thread, spices or a vial
-- are what any toon buys where it stands, so one another toon's recipes take is not worth the
-- mail (CaerdonItemMixin:GetIngredientStatus, in CaerdonItem.lua).
--
-- The client has no answer to "does a vendor sell this" away from the vendor's own window. So
-- the answer is another addon's data, where one is loaded, and each has it in a form of its
-- own:
--   AllTheThings  lists what the vendors of every town sell once, under one header (Common
--                 Vendor Items, the one right under Outdoor Zones), in its retail data and in
--                 WoW Forever's. An item under it is common. The header of that name under a
--                 holiday or an expansion's feature is what those vendors have in common, and
--                 no word here. An item not under the world's is one it has no word on: it
--                 lists the vendors of the things it tracks, which never come to many (11 at
--                 the most for one item in WoW Forever's data), and of a material little but
--                 that list (CaerdonQuestSourceATT.lua, IsCommonVendorItem).
--   QuestieDB     names the NPCs that sell an item (its library's Item, field "vendors").
--                 Common is by their number: the data does not say whether a vendor's stock
--                 is limited, and the materials a few vendors sell a handful of (leather,
--                 herbs, enchanting dust) are worth sending. In its WoW Forever data those
--                 have 1 to 12 vendors and the supplies every trade vendor sells have 21 and
--                 more.
-- AllTheThings is asked first, as it is for a quest, and QuestieDB's count for an item that
-- list does not have. In WoW Forever's data the two say the same of every supply both know
-- (docs/dev-notes.md, Ingredients). With neither loaded nothing is known and nothing is said.
--
-- CaerdonItemMixin:GetVendorInfo() is the entry point for callers; the Debug Frame export
-- prints both sources' words in "[Ingredients]".

local ADDON_NAME, NS = ...

CaerdonVendorGoods = {}

-- From this many vendors on, an item is one any toon buys for itself (QuestieDB's count).
local COMMON_VENDOR_COUNT = 20

local ATT_REASONS = {
    missing = "AllTheThings is not loaded",
    ["not ready"] = "AllTheThings has no data yet",
}

-- QuestieDB's item data, or nil and why not. The library is the one the quest module reads,
-- asked for once for both (CaerdonQuestieDB.lua), which also keeps it.
local function ResolveItems()
    local lib, reason = CaerdonQuestieDB:Get()
    if not lib then
        return nil, reason == "missing" and "QuestieDB is not loaded" or "this QuestieDB is not one the addon can read"
    end
    local items = lib.Item
    if type(items) ~= "table" or type(items.Get) ~= "function" then
        return nil, "this QuestieDB is not one the addon can read"
    end
    return items
end

-- Whether AllTheThings lists the item under the world's Common Vendor Items: true or false,
-- or nil and why it is not known. false is no word that few vendors sell it.
--
-- Not kept here, as the count below is not: the status made from it is cached with the item.
function CaerdonVendorGoods:IsListedAsCommon(itemID)
    local listed, reason = NS.QuestSourceATT:IsCommonVendorItem(itemID)
    if listed == nil then
        return nil, ATT_REASONS[reason] or "this AllTheThings is not one the addon can read"
    end
    return listed
end

-- How many vendors sell the item by QuestieDB (0 for none), or nil and why it is not known.
--
-- Not kept here: the status made from it is cached with the item, and the test addon's
-- recorder needs every run to ask the library again.
function CaerdonVendorGoods:GetVendorCount(itemID)
    local items, reason = ResolveItems()
    if not items then
        return nil, reason
    end
    local ok, vendors = pcall(items.Get, itemID, "vendors")
    if not ok then
        return nil, "QuestieDB gave an error: " .. tostring(vendors)
    end
    return type(vendors) == "table" and #vendors or 0
end

-- nil when nothing says who sells the item (neither addon is loaded), otherwise
--   { isCommon = vendors everywhere sell it, so any toon buys it for itself,
--     source = whose word that is: "AllTheThings" by its list, "QuestieDB" by its count,
--     listed = AllTheThings has it under Common Vendor Items (nil where that is not known),
--     vendorCount = how many vendors sell it by QuestieDB (nil where it was not asked or
--                   is not loaded: an item AllTheThings lists is not counted),
--     commonFrom = the count that takes }
-- With AllTheThings alone an item it does not list is not common, as far as anything says.
function CaerdonVendorGoods:GetItemInfo(itemID)
    if not itemID then
        return nil
    end
    local listed = self:IsListedAsCommon(itemID)
    if listed then
        return { isCommon = true, source = "AllTheThings", listed = true, commonFrom = COMMON_VENDOR_COUNT }
    end
    -- Asked last, and only for what AllTheThings has no word on.
    local count = self:GetVendorCount(itemID)
    if count then
        return {
            isCommon = count >= COMMON_VENDOR_COUNT,
            source = "QuestieDB",
            listed = listed,
            vendorCount = count,
            commonFrom = COMMON_VENDOR_COUNT,
        }
    end
    if listed == false then
        return { isCommon = false, source = "AllTheThings", listed = false, commonFrom = COMMON_VENDOR_COUNT }
    end
    return nil
end

-- For the Debug Frame export: each source's word on the item, whichever of them the answer
-- is made from, and why one has none.
--   { listed, listedUnknownReason, vendorCount, countUnknownReason, commonFrom }
function CaerdonVendorGoods:GetDebugState(itemID)
    local listed, listedReason = self:IsListedAsCommon(itemID)
    local count, countReason = self:GetVendorCount(itemID)
    return {
        listed = listed,
        listedUnknownReason = listedReason,
        vendorCount = count,
        countUnknownReason = countReason,
        -- Why nothing is known about the item, when nothing is.
        unknownReason = listed == nil and count == nil and (tostring(countReason) .. ", " .. tostring(listedReason)) or nil,
        commonFrom = COMMON_VENDOR_COUNT,
    }
end
