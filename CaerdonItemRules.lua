-- The player's item rules.
--
-- What the player says of single items, whatever the rules make of them (author decision: one
-- list of items, each with the state it is always to be in):
--   keep   neither sold nor mailed away: never "sellable" or "send" (nor "auction", which is a
--          sellable one). It is judged as though the rule that would have said so were not
--          there (GetCaerdonStatus: each such rule is left out), so it shows what it would
--          without it.
--   sell   always one to sell: "sellable", and "auction" where the auction house pays enough
--          more, whatever it would have been.
--   mail   it belongs with one toon: that toon keeps it, and on every other toon of its realm
--          it is "send" (author decision: the list stays one for the account; the rule names
--          the toon and its realm, and does nothing on another realm).
-- A copy that cannot go the way its rule says (a bound one for a mail, one no vendor buys and
-- no auction pays for) is kept: CaerdonItemMixin:GetItemRuleInfo, which knows the copy.
--
-- One list for the account, by item ID (author decisions): it is the player's word about an
-- item and not about a toon. Saved in a table of its own (CaerdonItemRulesData) and not with
-- the settings: it is a list that grows as the game is played, and the settings are what the
-- pages hold.
--
-- An entry of an item that stacks may carry an amount (author decision): "keep two stacks".
-- It means the same under each rule: how many stay at hand. Only the piles that make the
-- amount up are kept; every other copy of the item is judged as before under "keep", and goes
-- the rule's way under "sell" and "mail":
--   - Counted on each toon, in the bags it carries alone (author decision): what is kept is
--     what is at hand, and nothing is sold for what lies in the bank. A pile in the bank, and
--     a copy that lies in no slot of the toon's (a vendor's, an auction, the mail), is none of
--     them.
--   - Whole piles, the largest first, until they hold the amount: nothing is split, so the
--     amount is rounded up to piles. Twenty and five for an amount of twenty: the twenty.
--     Twelve and twelve: both. Where the bags hold less than the amount, every pile.
--   - Chosen from the item alone: whether a pile is one a quest takes or a potion that is not
--     outgrown is not asked. A pile that would be kept anyway may be one of them.
-- Without an amount every copy is kept under "keep", wherever it lies, and none is under
-- "sell" and "mail".
--
-- A slot's verdict is kept by its link with a mark for a pile of the amount (the status
-- cache's key, "|h"), and only the slots that changed are drawn again when the bags do, so a
-- change in the bags that moves the choice refreshes everything; one that does not refreshes
-- nothing. A change to the list refreshes everything.

local ADDON_NAME, NS = ...
local L = NS.L

CaerdonItemRules = {}

-- Saved: CaerdonItemRulesData = { items = { [itemID] = { name = the item's name when it was put on
-- the list, amount = how many are kept, in items; nil for all of it under "keep" and for none
-- under the others, rule = "sell" or "mail" (nil: keep), realm and toon = whom a mail is for
-- (CaerdonAPI:GetRealmKey, GetToonKey) } } }
-- No version: a reader checks the type at each level, and an entry that is no table is none.

-- itemID -> { amount, piles = { { bag, slot, count, kept } ... }, kept = { [slot key] = true },
--             held (in the bags), keptCount, signature }
local plans = {}
-- For the export: the refreshes asked for a choice that moved, and the last one's item.
local history = { refreshes = 0, lastItem = nil }

local function SlotKey(bag, slot)
    return bag * 1000 + slot
end

local function LastBag()
    return NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
end

local function Items(create)
    if type(CaerdonItemRulesData) ~= "table" then
        if not create then
            return nil
        end
        CaerdonItemRulesData = {}
    end
    if type(CaerdonItemRulesData.items) ~= "table" then
        if not create then
            return nil
        end
        CaerdonItemRulesData.items = {}
    end
    return CaerdonItemRulesData.items
end

local function Entry(itemID)
    local items = itemID and Items()
    local entry = items and items[itemID]
    return type(entry) == "table" and entry or nil
end

-- The amount of an entry: a whole number above nothing, or nil for all of it.
local function Amount(entry)
    local amount = entry and tonumber(entry.amount)
    if amount and amount >= 1 then
        return math.floor(amount)
    end
    return nil
end

-- An entry's rule: "keep", "sell" or "mail". A mail that names no toon is none.
local function Rule(entry)
    if entry.rule == "sell" then
        return "sell"
    end
    if entry.rule == "mail" and type(entry.toon) == "string" and entry.toon ~= "" and type(entry.realm) == "string" then
        return "mail"
    end
    return "keep"
end

local function RealmKey()
    return CaerdonAPI and CaerdonAPI.GetRealmKey and CaerdonAPI:GetRealmKey() or nil
end

local function ToonKey()
    return CaerdonAPI and CaerdonAPI.GetToonKey and CaerdonAPI:GetToonKey() or nil
end

-- The player's toons on this realm by name, as the Toons page has them (CaerdonToons): a mail
-- is for one of them. Read once for every refresh; a toon forgotten refreshes.
local knownToons = nil
local function IsKnownToon(name)
    if not knownToons then
        knownToons = {}
        for _, toon in ipairs(CaerdonToons and CaerdonToons.GetToons and CaerdonToons:GetToons() or {}) do
            knownToons[toon.name] = true
        end
    end
    return knownToons[name] == true
end

-- Where an entry's rule stands on the toon that is played:
--   "keep"       every copy is kept, or the piles of the amount are
--   "sell"       every copy that is not kept goes to a vendor or the auction house
--   "mail"       every copy that is not kept goes to the rule's toon
--   "recipient"  a mail's rule on the toon it is for: kept whole
--   "noToon"     a mail's rule for a toon this realm's records no longer have: kept whole,
--                nothing is mailed to a name the addon cannot stand for
--   "elsewhere"  a mail's rule of another realm: it does nothing here
local function Standing(entry)
    local rule = Rule(entry)
    if rule ~= "mail" then
        return rule
    end
    if entry.realm ~= RealmKey() then
        return "elsewhere"
    end
    if entry.toon == ToonKey() then
        return "recipient"
    end
    if not IsKnownToon(entry.toon) then
        return "noToon"
    end
    return "mail"
end
local HAS_PILES = { keep = true, sell = true, mail = true }

-- Who wants to hear that the list changed (the settings page, which shows it).
local listeners = {}

local function Refresh(detail)
    wipe(plans)
    knownToons = nil
    if CaerdonWardrobe and CaerdonWardrobe.RefreshItems then
        CaerdonWardrobe:RefreshItems("item rules", detail)
    end
    for _, listener in ipairs(listeners) do
        listener()
    end
end

-- Why this toon can mail no copy of an item, for a list's menu: "pickup" where the item
-- binds when it is picked up, so that no copy ever can be; "bound" where the toon carries
-- copies of it and every one is bound (a piece that binds when equipped, worn since); nil
-- where a mail may take it: a copy that is not bound, or none in the bags, which another
-- toon may have or a later day bring. It goes by what the verdict goes by for a copy
-- (CaerdonItemMixin:GetItemRuleInfo's "bound"), so a menu offers no rule that every copy
-- here would be kept from.
function CaerdonItemRules:GetMailBar(itemID)
    if type(itemID) ~= "number" then
        return nil
    end
    -- 1: binds when picked up, as CaerdonItemMixin:GetBinding reads it.
    if select(14, C_Item.GetItemInfo(itemID)) == 1 then
        return "pickup"
    end
    local held = 0
    for bag = 0, LastBag() do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            if C_Container.GetContainerItemID(bag, slot) == itemID then
                if not C_Item.IsBound(ItemLocation:CreateFromBagAndSlot(bag, slot)) then
                    return nil
                end
                held = held + 1
            end
        end
    end
    return held > 0 and "bound" or nil
end

-- Calls listener after every change to the list, whoever made it (the key, a page, a drop).
function CaerdonItemRules:OnListChanged(listener)
    listeners[#listeners + 1] = listener
end

-- The item's piles in the bags that are carried: the backpack, the bag slots, the reagent bag.
local function ReadPiles(itemID)
    local piles = {}
    for bag = 0, LastBag() do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            if C_Container.GetContainerItemID(bag, slot) == itemID then
                local info = C_Container.GetContainerItemInfo(bag, slot)
                local count = info and tonumber(info.stackCount) or 1
                piles[#piles + 1] = { bag = bag, slot = slot, count = count > 0 and count or 1 }
            end
        end
    end
    return piles
end

-- The largest first; of two as large, the one that lies first.
local function BySize(left, right)
    if left.count ~= right.count then
        return left.count > right.count
    end
    if left.bag ~= right.bag then
        return left.bag < right.bag
    end
    return left.slot < right.slot
end

local function Build(itemID, amount)
    local plan = { amount = amount, piles = ReadPiles(itemID), kept = {}, held = 0, keptCount = 0 }
    table.sort(plan.piles, BySize)
    local keys = {}
    for _, pile in ipairs(plan.piles) do
        plan.held = plan.held + pile.count
        pile.kept = plan.keptCount < amount
        if pile.kept then
            plan.keptCount = plan.keptCount + pile.count
            local key = SlotKey(pile.bag, pile.slot)
            plan.kept[key] = true
            keys[#keys + 1] = key
        end
    end
    table.sort(keys)
    plan.signature = table.concat(keys, ",")
    return plan
end

-- The plan of an item of which an amount is kept, nil for any other: one with no amount, and
-- one whose rule keeps every copy or does nothing on this toon.
local function PlanFor(itemID)
    local entry = Entry(itemID)
    local amount = Amount(entry)
    if not amount or not HAS_PILES[Standing(entry)] then
        return nil
    end
    local plan = plans[itemID]
    if not (plan and plan.amount == amount) then
        plan = Build(itemID, amount)
        plans[itemID] = plan
    end
    return plan
end

function CaerdonItemRules:IsListed(itemID)
    return Entry(itemID) ~= nil
end

-- A rule in a few words, for the export: "keep", "sell", "mail to <toon> (<realm>)".
local function RuleWords(entry)
    local rule = Rule(entry)
    if rule == "mail" then
        return string.format("mail to %s (%s)", entry.toon, entry.realm)
    end
    return rule
end

-- What the list says of an item, and of the copy in a slot of the toon's where bag and slot
-- name one: nil for an item that is not on it, else
--   { rule ("keep", "sell", "mail"), toon and realm (a mail's), standing (see Standing),
--     amount (in items; nil: all of it under "keep", none under the others),
--     isKept (this copy is one that is neither sold nor sent),
--     wants ("sell" or "mail": this copy is to go that way, where it can; nil for a kept one
--            and for a rule that does nothing here),
--     held, keptCount (for an amount: how many the bags hold, and how many the kept piles do),
--     reason (in words, for the export) }
function CaerdonItemRules:GetItemInfo(itemID, bag, slot)
    local entry = Entry(itemID)
    if not entry then
        return nil
    end
    local rule, standing, amount = Rule(entry), Standing(entry), Amount(entry)
    local info = { rule = rule, standing = standing, amount = amount, isKept = false }
    if rule == "mail" then
        info.toon, info.realm = entry.toon, entry.realm
    end
    local words = RuleWords(entry)
    if standing == "elsewhere" then
        info.reason = string.format("rule: %s; that is another realm, and the rule does nothing here", words)
        return info
    elseif standing == "recipient" then
        info.isKept = true
        info.reason = string.format("rule: %s; this is that toon, which keeps it", words)
        return info
    elseif standing == "noToon" then
        info.isKept = true
        info.reason = string.format("rule: %s; the addon has no record of that toon here, so it is kept", words)
        return info
    end
    local goes = rule ~= "keep" and rule or nil
    if not amount then
        info.isKept = goes == nil
        info.wants = goes
        info.reason = string.format("rule: %s, all of it", words)
        return info
    end
    local plan = PlanFor(itemID)
    info.held, info.keptCount = plan.held, plan.keptCount
    info.wants = goes
    if bag == nil or slot == nil then
        info.reason = string.format("rule: %s, %d kept; a copy that lies in no bag slot is none of them", words, amount)
    elseif plan.kept[SlotKey(bag, slot)] then
        info.isKept = true
        info.wants = nil
        info.reason = string.format("rule: %s, %d kept; this pile is one that makes them up (%d kept of %d in the bags)",
            words, amount, plan.keptCount, plan.held)
    elseif bag < 0 or bag > LastBag() then
        info.reason = string.format("rule: %s, %d kept; only the bags that are carried are counted", words, amount)
    else
        info.reason = string.format("rule: %s, %d kept; larger piles make them up (%d kept of %d in the bags)",
            words, amount, plan.keptCount, plan.held)
    end
    return info
end

-- For the status cache's key: "|h" for a bag slot whose pile is one that makes up the amount
-- kept of an item, nil for any other (an item with no amount has no pile to tell apart: the
-- list's change refreshes).
function CaerdonItemRules:KeyPart(itemID, bag, slot)
    if itemID == nil or bag == nil or slot == nil then
        return nil
    end
    local plan = PlanFor(itemID)
    if plan and plan.kept[SlotKey(bag, slot)] then
        return "|h"
    end
    return nil
end

-- The piles in the bags that make up the amount kept of an item: { { bag, slot, count } },
-- nil for an item with no amount or no rule. They are not for sale, so a pile beside them is
-- judged for the auction house without them (CaerdonItemMixin:GetAuctionQuantity).
function CaerdonItemRules:GetKeptPiles(itemID)
    local plan = itemID and PlanFor(itemID)
    if not plan then
        return nil
    end
    local kept = {}
    for _, pile in ipairs(plan.piles) do
        if pile.kept then
            kept[#kept + 1] = pile
        end
    end
    return kept
end

local function ItemName(itemID)
    local name = C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID) or nil
    return type(name) == "string" and name ~= "" and name or nil
end

-- A change in words, for the refresh that follows it.
local function ChangeDetail(itemID, entry)
    local amount = Amount(entry)
    local rule = Rule(entry)
    if rule == "keep" then
        return string.format("item %d kept, %s", itemID, amount and tostring(amount) or "all of it")
    end
    return string.format("item %d to %s, %s", itemID, rule == "sell" and "sell" or ("mail to " .. entry.toon),
        amount and ("all but " .. amount) or "all of it")
end

-- Puts an item on the list, or changes how many of it are kept; its rule stays, and is
-- "keep" for an item that was not on it. amount: in items, nil for all of it. Returns
-- whether anything changed.
function CaerdonItemRules:Set(itemID, amount)
    if type(itemID) ~= "number" then
        return false
    end
    amount = Amount({ amount = amount })
    local items = Items(true)
    local entry = type(items[itemID]) == "table" and items[itemID] or nil
    if entry and Amount(entry) == amount then
        return false
    end
    local name = ItemName(itemID) or (entry and entry.name) or nil
    local now = { name = name, amount = amount }
    if entry and Rule(entry) ~= "keep" then
        now.rule, now.realm, now.toon = entry.rule, entry.realm, entry.toon
    end
    items[itemID] = now
    Refresh(ChangeDetail(itemID, now))
    return true
end

-- Says what is to happen with an item: rule "keep", "sell" or "mail", and for a mail the toon
-- of this realm it is for. The amount stays; an item that was not on the list is put on it.
-- Returns whether anything changed.
function CaerdonItemRules:SetRule(itemID, rule, toon)
    if type(itemID) ~= "number" or not (rule == "keep" or rule == "sell" or rule == "mail") then
        return false
    end
    local realm = nil
    if rule == "mail" then
        realm = RealmKey()
        if type(toon) ~= "string" or toon == "" or not realm then
            return false
        end
    else
        toon = nil
    end
    local items = Items(true)
    local entry = type(items[itemID]) == "table" and items[itemID] or nil
    if entry and Rule(entry) == rule and (rule ~= "mail" or (entry.toon == toon and entry.realm == realm)) then
        return false
    end
    local now = { name = ItemName(itemID) or (entry and entry.name) or nil, amount = Amount(entry) }
    if rule ~= "keep" then
        now.rule, now.realm, now.toon = rule, realm, toon
    end
    items[itemID] = now
    Refresh(ChangeDetail(itemID, now))
    return true
end

-- Takes an item off the list. Returns whether it was on it, and the entry it had, for
-- Restore.
function CaerdonItemRules:Remove(itemID)
    local items = Items()
    if not (items and items[itemID] ~= nil) then
        return false
    end
    local entry = type(items[itemID]) == "table" and items[itemID] or nil
    items[itemID] = nil
    Refresh(string.format("item %d has no rule any more", itemID))
    return true, entry
end

-- Puts back what Remove took: the entry as it was, rule, toon and amount. An item that has
-- a rule again by now keeps that one. Returns whether it was put back.
function CaerdonItemRules:Restore(itemID, entry)
    if type(itemID) ~= "number" or type(entry) ~= "table" then
        return false
    end
    local items = Items(true)
    if items[itemID] ~= nil then
        return false
    end
    items[itemID] = { name = entry.name, amount = entry.amount, rule = entry.rule, realm = entry.realm, toon = entry.toon }
    Refresh(ChangeDetail(itemID, items[itemID]))
    return true
end

-- Keeps an item whole, whatever its rule was: for a list of what is to go, where "keep" on a
-- row means that none of it goes (the sell list). Returns whether anything changed, and the
-- entry the item had (nil: none), for Replace.
function CaerdonItemRules:KeepAll(itemID)
    if type(itemID) ~= "number" then
        return false
    end
    local items = Items(true)
    local entry = type(items[itemID]) == "table" and items[itemID] or nil
    if entry and Rule(entry) == "keep" and Amount(entry) == nil then
        return false, entry
    end
    items[itemID] = { name = ItemName(itemID) or (entry and entry.name) or nil }
    Refresh(ChangeDetail(itemID, items[itemID]))
    return true, entry
end

-- Puts an entry in the place of whatever the item has now, in one refresh: the entry KeepAll
-- handed back, or nil for an item that had none, which takes it off the list.
function CaerdonItemRules:Replace(itemID, entry)
    if type(itemID) ~= "number" then
        return false
    end
    local items = Items(true)
    if type(entry) == "table" then
        items[itemID] = { name = entry.name, amount = entry.amount, rule = entry.rule, realm = entry.realm, toon = entry.toon }
        Refresh(ChangeDetail(itemID, items[itemID]))
    else
        if items[itemID] == nil then
            return false
        end
        items[itemID] = nil
        Refresh(string.format("item %d has no rule any more", itemID))
    end
    return true
end

-- An item's name for a line about it: the client's, else the one saved with its entry.
function CaerdonItemRules:GetItemName(itemID)
    local entry = Entry(itemID)
    return ItemName(itemID) or (entry and type(entry.name) == "string" and entry.name) or
        string.format(L["item %d"], itemID)
end

-- Puts an item on the list whole, for the ways of adding one that name it (typed, dropped):
-- to keep, or by the rule that is given (rule, and toon for a mail: see SetRule). Returns
-- what came of it, and the item:
--   "added"    it is on the list now
--   "listed"   it was on it already, and is left as it was (its rule and an amount stay)
--   "unknown"  the client has no item of that ID
--   "none"     no item was named
function CaerdonItemRules:Add(itemID, rule, toon)
    if type(itemID) ~= "number" then
        return "none"
    end
    if C_Item.DoesItemExistByID and not C_Item.DoesItemExistByID(itemID) then
        return "unknown", itemID
    end
    if Entry(itemID) then
        return "listed", itemID
    end
    -- An item no mail takes from this toon is not put on the list to be mailed: "bound".
    if rule == "mail" and self:GetMailBar(itemID) then
        return "bound", itemID
    end
    -- A rule that cannot be saved (a mail that names no toon) is to keep.
    if not self:SetRule(itemID, rule or "keep", toon) then
        self:SetRule(itemID, "keep")
    end
    return "added", itemID
end

-- The item a text names: its ID alone, or a link or an item string that holds one.
function CaerdonItemRules:AddFromText(text, rule, toon)
    local itemID
    if type(text) == "string" then
        itemID = tonumber(text:match("item:(%d+)") or text:match("^%s*(%d+)%s*$"))
    end
    return self:Add(itemID, rule, toon)
end

-- The item the pointer carries (picked up from a bag): it is added and put back where it
-- was. A pointer that carries anything else is left alone.
function CaerdonItemRules:AddFromCursor(rule, toon)
    local kind, itemID = GetCursorInfo()
    if kind ~= "item" or type(itemID) ~= "number" then
        return "none"
    end
    ClearCursor()
    return self:Add(itemID, rule, toon)
end

-- What came of adding an item, in words for the player, and whether it is one to notice
-- (nothing was added).
function CaerdonItemRules:GetAddText(result, itemID)
    if result == "added" then
        return string.format(L["%s is on your list"], self:GetItemName(itemID)), false
    elseif result == "listed" then
        return string.format(L["%s is already on your list"], self:GetItemName(itemID)), true
    elseif result == "unknown" then
        return string.format(L["The game has no item %d"], itemID), true
    elseif result == "bound" then
        return string.format(L["%s is soulbound and can't be mailed"], self:GetItemName(itemID)), true
    end
    return L["That names no item: an item's ID or a link of it does"], true
end

-- How many an item stacks to, nil while the client has not its data.
local function StackSize(itemID)
    local size = select(8, C_Item.GetItemInfo(itemID))
    return type(size) == "number" and size > 0 and size or nil
end

-- An amount in words, as the rule has it: under "keep" how many are kept, "2 stacks (40)"
-- where it is whole stacks, else the number; under "sell" and "mail" what goes, "All but 2
-- stacks (40)". Without an amount "All of it" under each.
function CaerdonItemRules:GetAmountText(amount, stackSize, rule)
    if not amount then
        return L["All of it"]
    end
    local goes = rule == "sell" or rule == "mail"
    if stackSize and stackSize > 1 and amount % stackSize == 0 then
        local stacks = amount / stackSize
        if goes then
            return string.format(stacks == 1 and L["All but %d stack (%d)"] or L["All but %d stacks (%d)"], stacks, amount)
        end
        return string.format(stacks == 1 and L["%d stack (%d)"] or L["%d stacks (%d)"], stacks, amount)
    end
    if goes then
        return string.format(L["All but %d"], amount)
    end
    return tostring(amount)
end

-- A rule in words for the player: "Keep", "Sell or auction", "Mail to <toon>".
function CaerdonItemRules:GetRuleText(rule, toon)
    if rule == "sell" then
        return L["Sell or auction"]
    elseif rule == "mail" then
        return string.format(L["Mail to %s"], tostring(toon))
    end
    return L["Keep"]
end

-- The toons a mail can be for: the player's toons on this realm by name, the one that is
-- played among them (on it the item is kept, and every other toon mails it there).
--   { { name, isPlayer } ... }
function CaerdonItemRules:GetMailToons()
    local toons = {}
    for _, toon in ipairs(CaerdonToons and CaerdonToons.GetToons and CaerdonToons:GetToons() or {}) do
        toons[#toons + 1] = { name = toon.name, isPlayer = toon.isPlayer == true }
    end
    table.sort(toons, function(left, right)
        return left.name < right.name
    end)
    return toons
end

-- An entry as a row of the settings page's list:
--   { itemID, name, icon, quality (nil while the client has not the item's data), rule,
--     toon, realm (a mail's), standing (see Standing),
--     ruleText (the rule in words), amount (nil: all of it), stackSize (nil while the client
--     has not the item's data), text (the amount in words) }
-- An item whose data the client has not is asked for, so that it has its name the next time.
local function ListRow(self, itemID, entry)
    local name = ItemName(itemID)
    if not name and C_Item.RequestLoadItemDataByID then
        C_Item.RequestLoadItemDataByID(itemID)
    end
    local amount, stackSize, rule = Amount(entry), StackSize(itemID), Rule(entry)
    local row = {
        itemID = itemID,
        name = name or (type(entry.name) == "string" and entry.name) or string.format(L["item %d"], itemID),
        icon = C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemID) or nil,
        quality = C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(itemID) or nil,
        rule = rule,
        standing = Standing(entry),
        amount = amount,
        stackSize = stackSize,
        text = self:GetAmountText(amount, stackSize, rule),
    }
    if rule == "mail" then
        row.toon, row.realm = entry.toon, entry.realm
    end
    row.ruleText = self:GetRuleText(rule, row.toon)
    return row
end

-- The list for the settings page, by name: a row an item (ListRow).
function CaerdonItemRules:GetList()
    local list = {}
    for itemID, entry in pairs(Items() or {}) do
        if type(itemID) == "number" and type(entry) == "table" then
            list[#list + 1] = ListRow(self, itemID, entry)
        end
    end
    table.sort(list, function(left, right)
        if left.name ~= right.name then
            return left.name < right.name
        end
        return left.itemID < right.itemID
    end)
    return list
end

-- One item's row of that list, nil for an item that has no rule.
function CaerdonItemRules:GetListRow(itemID)
    local entry = Entry(itemID)
    return entry and ListRow(self, itemID, entry) or nil
end

-- The item the game's tooltip shows: the ID its data names, which for a recipe is the recipe
-- and not what it makes.
local function TooltipItemID()
    local tooltip = GameTooltip
    if not (tooltip and tooltip.IsShown and tooltip:IsShown() and tooltip.GetPrimaryTooltipData) then
        return nil
    end
    local data = tooltip:GetPrimaryTooltipData()
    if type(data) ~= "table" or data.type ~= Enum.TooltipDataType.Item or type(data.id) ~= "number" then
        return nil
    end
    return data.id
end

-- The item of what the debug key would open (CaerdonAPI:GetHoveredItemContext): a button
-- whose window has a tooltip of its own, or none. A context names the item by its ID, by a
-- link, by a bag slot or by a copy's GUID.
local function ContextItemID(context)
    if type(context) ~= "table" then
        return nil
    end
    if type(context.itemID) == "number" then
        return context.itemID
    end
    if type(context.itemLink) == "string" then
        local itemID = C_Item.GetItemInfoInstant(context.itemLink)
        if type(itemID) == "number" then
            return itemID
        end
    end
    if type(context.bag) == "number" and type(context.slot) == "number" then
        local itemID = C_Container.GetContainerItemID(context.bag, context.slot)
        if type(itemID) == "number" then
            return itemID
        end
    end
    if type(context.guid) == "string" and context.guid ~= "" then
        local location = C_Item.GetItemLocation(context.guid)
        if location and C_Item.DoesItemExist(location) then
            return C_Item.GetItemID(location)
        end
    end
    return nil
end

-- The item under the pointer: the game's tooltip first, which is what the player reads; where
-- it shows no item, what the debug key finds.
local function HoveredItemID()
    local itemID = TooltipItemID()
    if itemID then
        return itemID
    end
    if CaerdonAPI and CaerdonAPI.GetHoveredItemContext then
        return ContextItemID(CaerdonAPI:GetHoveredItemContext())
    end
    return nil
end

-- The key binding: the rules to choose from for the item under the pointer, as a menu at the
-- pointer (author decision: the key chooses a rule, it does not switch "keep" on and off).
-- The menu is the settings' (NS.ItemRuleMenu in config/Items.lua): what a row of the list
-- offers. Returns the item the menu is of, nil where the pointer is on none or no menu came.
function CaerdonItemRules:ChooseHovered()
    local itemID = HoveredItemID()
    local menu = NS.ItemRuleMenu
    if not (itemID and menu and menu.Open and menu.Open(itemID)) then
        return nil
    end
    return itemID
end

-- A choice was made in that menu. What the item's rule is now is said where the game says
-- such things, since the item may have had no icon to change; and the game's tooltip, where
-- it still shows the item, is filled again, for its row.
function CaerdonItemRules:SayChosen(itemID)
    local entry = Entry(itemID)
    local text
    if entry then
        local rule, amount = Rule(entry), Amount(entry)
        text = string.format(L["%s: %s"], self:GetItemName(itemID), self:GetRuleText(rule, entry.toon))
        if amount then
            text = text .. ", " .. self:GetAmountText(amount, StackSize(itemID), rule)
        end
    else
        text = string.format(L["%s: back to the default"], self:GetItemName(itemID))
    end
    if UIErrorsFrame and UIErrorsFrame.AddMessage then
        UIErrorsFrame:AddMessage(text, 1, 0.82, 0)
    end
    if TooltipItemID() == itemID and GameTooltip.RefreshData then
        GameTooltip:RefreshData()
    end
end

-- A full refresh has thrown every verdict away (CaerdonWardrobe:RefreshItems), and the plans
-- go with them: a pile that is drawn again is judged by what the bags hold then.
function CaerdonItemRules:InvalidateCaches()
    wipe(plans)
    knownToons = nil
end

-- The bags changed: every plan is made again from what lies there now, and where the piles
-- kept are not the same ones the icons are drawn again. A method, so that the counters can
-- time it (CaerdonCounters.lua, Attach).
function CaerdonItemRules:OnPilesChanged()
    if not next(plans) then
        return
    end
    local moved = nil
    for itemID, plan in pairs(plans) do
        local now = Build(itemID, plan.amount)
        if now.signature ~= plan.signature and (moved == nil or itemID < moved) then
            moved = itemID
        end
        plans[itemID] = now
    end
    if moved then
        history.refreshes = history.refreshes + 1
        history.lastItem = moved
        wipe(plans)
        if CaerdonWardrobe and CaerdonWardrobe.RefreshItems then
            CaerdonWardrobe:RefreshItems("item rules",
                string.format("item %d: the piles that make up what is kept are not the ones they were", moved))
        end
    end
end

-- For the Debug Frame export: how many items the list has, what this module has done this
-- session, and the item's entry and plan as they stand.
function CaerdonItemRules:GetDebugState(itemID)
    local state = { listed = 0, refreshes = history.refreshes, lastItem = history.lastItem }
    for _, entry in pairs(Items() or {}) do
        if type(entry) == "table" then
            state.listed = state.listed + 1
        end
    end
    local entry = Entry(itemID)
    if entry then
        state.entry = { name = entry.name, amount = Amount(entry), rule = RuleWords(entry), standing = Standing(entry) }
        local plan = PlanFor(itemID)
        if plan then
            state.held, state.keptCount = plan.held, plan.keptCount
            state.piles = {}
            for _, pile in ipairs(plan.piles) do
                state.piles[#state.piles + 1] = { bag = pile.bag, slot = pile.slot, count = pile.count,
                    kept = pile.kept == true }
            end
            table.sort(state.piles, function(left, right)
                if left.bag ~= right.bag then
                    return left.bag < right.bag
                end
                return left.slot < right.slot
            end)
        end
    end
    return state
end

local eventFrame = CreateFrame("Frame")
eventFrame:SetScript("OnEvent", function()
    CaerdonItemRules:OnPilesChanged()
end)
pcall(eventFrame.RegisterEvent, eventFrame, "BAG_UPDATE_DELAYED")
