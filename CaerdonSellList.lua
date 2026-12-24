-- The sell list: what the toon carries that has the plain coin, and its sale to a vendor.
--
-- At a vendor the piles in the carried bags are judged, each by its own verdict
-- (CaerdonItemMixin:GetSellInfo), and the ones to sell are listed with the rule that made each
-- one to sell (the verdict's spareRule). A click sells a batch of them (author decisions):
--
--   Only the plain coin. "sellable" as the copy in its slot shows it: not "auction" (it sells
--   for more elsewhere), not a quest's item with the coin as its small mark, not a copy that is
--   something else where it lies (to open, to refund), not a verdict that is not made yet.
--
--   Not a piece the game would ask about first. A piece that can still be traded to those who
--   were there when it dropped loses that with the sale, and buying it back does not undo it
--   (CONFIRM_MERCHANT_TRADE_TIMER_REMOVAL). Such a copy is told by its slot's tooltip, which
--   has a line of a type of its own for the time left, and is left off the list.
--
--   At most as many as the vendor's buyback holds (BUYBACK_ITEMS_PER_PAGE, 12 in both clients;
--   a pile is one row there), so that everything of one batch can be bought back. The buyback
--   holds the last ones sold, across vendors: a batch pushes out what was there before it.
--
--   The list is made again after each batch, and each pile is judged again right before its
--   own sale: selling one pile changes what is kept of the others (potions, food).
--
-- The sale itself is C_Container.UseContainerItem on the slot, which sells at a vendor and
-- uses the item anywhere else. So it is called only while a vendor's window is open: between
-- MERCHANT_SHOW and MERCHANT_CLOSED, and with the game's own word that the toon is at a
-- vendor, which is asked before every sale. An event that does not come must not make a sale
-- a use, and WoW Forever closes a mailbox with no event of that kind. One pile after another,
-- each waited for until it has left its slot. A batch ends at the first pile that does not
-- leave, at the game's question about a piece, where the client refuses the call, and when
-- the window closes.
--
-- Automatic (a setting, off as the addon comes): the first list of a visit that waits for no
-- verdict is sold as a click would sell it, once a visit and only in its first seconds, so
-- never more than the buyback holds, and only the piles that lay in the bags as the window
-- opened: one bought since is listed and waits for a click. What was sold is remembered while the game runs (the sold records), and found again
-- among the buyback's rows by item and count, read anew each time: the rows keep no place.
-- A record that leaves the rows right after the game was asked to buy a row of its kind back
-- (BuybackItem, whoever called it) was bought back: its item is not sold automatically again
-- while the game runs, and those who listen are told, once an item, so that the player can be
-- asked whether to keep it (author decisions). One that leaves them otherwise was pushed out
-- by a later sale.
--
-- Nothing is drawn here: the window is CaerdonSellWindow.lua, which listens (OnChanged,
-- OnBoughtBack).

local ADDON_NAME, NS = ...

CaerdonSellList = {}

local SALE_TIMEOUT = 4    -- seconds a pile may take to leave its slot
local VERDICT_TIMEOUT = 3 -- seconds a pile's verdict may take where it is asked again before its sale
local SALE_PACE = 0.15    -- seconds between two sales sent
local MAX_UNDER_WAY = 4   -- sales sent and not answered yet; with 1 each is waited for before the next
local VERDICT_RETRY = 0.1 -- seconds between two looks at a pile whose verdict is waited for
local RETRY_EVERY = 0.5   -- seconds between two looks while verdicts are waited for
local AUTO_WAIT = 5       -- seconds an automatic sale waits for the verdicts of a visit's first list
local BACK_TIMEOUT = 5    -- seconds a row asked back may take to leave the buyback
local ROW_GRACE = 1       -- seconds a sale's row may take to turn up in the buyback

-- Why a copy is not on the list, in words for the export.
-- The statuses of a look to learn (CaerdonItem.lua's).
local LOOK_STATUSES = { own = true, ownPlus = true, other = true, otherPlus = true }

local WHY = {
    waiting = "its verdict is not made yet",
    status = "it has not the plain coin",
    gone = "no item lies in that slot",
    locked = "its slot is locked: the game is moving or selling it",
    noPrice = "no vendor buys it",
    tradeTimer = "the game would ask before the sale: it can still be traded to those who were there when it dropped, and selling it ends that even if it is bought back",
}

local merchantOpen = false
-- The vendor windows opened this session: what a window closed during one visit goes by.
local visit = 0
-- The visit during which the player closed the list.
local dismissedVisit = nil
-- Whether a window shows the list (CaerdonSellWindow): then it is made though it does not
-- open by itself.
local watched = false
local dirty = false
local nextLook = 0
-- rows: the piles to sell, the most worth first; waiting: piles whose verdict is not made;
-- batch: how many of the rows a click sells; worth: what those bring; total: what all do.
local list = { rows = {}, waiting = 0, batch = 0, worth = 0, total = 0 }
-- The batch that is being sold: { rows, index, sold, earned, skipped, current (the row whose
-- sale is waited for), startedAt, goneAt, settled, confirm, forbidden, stop, nextAt, waitingSince }
local sale = nil
-- What came of the last batch of this visit: { reason, sold, earned, skipped, asked, itemID, name }
local lastResult = nil
local listeners = {}
local backListeners = {}
-- For the export.
local history = { builds = 0, batches = 0, sold = 0, earned = 0, automatic = 0, back = 0, pushedOut = 0 }
-- When the vendor's window of this visit opened, and the visit whose automatic sale is behind
-- it (made, or not to be made).
local visitAt = 0
local autoVisit = nil
-- The piles the carried bags held as this visit's window opened: [slot key] = { itemID,
-- count, link }. An automatic sale takes only these: what was bought during the visit waits
-- for a click.
local opening = {}
-- What this code sold and may still be in the buyback: { itemID, link, name, icon, quality,
-- count, price, worth, rule, ruleText, byRule, visit, automatic, soldAt, seen (a row of its
-- kind was there since), buying (when it was asked back from here) }, in the order sold.
local soldRecords = {}
-- Rows the game was asked to buy back, by kind: [key] = { count, at }.
local pendingBack = {}
-- The buyback's rows as last read: [index] = key.
local lastRows = {}
-- Items bought back after this code sold them: not sold automatically again while the game
-- runs. And the ones the listeners were told of, which is once an item.
local boughtBack = {}
local toldBack = {}
local backHooked = false
local nextBackLook = 0
-- A sale whose row was not among the buyback's yet: its kind is looked at again.
local lookAgain = false

-- Whether the game itself has the toon at a vendor: true or false, nil where it cannot be
-- asked.
local function GameAtVendor()
    local kind = Enum.PlayerInteractionType and Enum.PlayerInteractionType.Merchant
    if C_PlayerInteractionManager and C_PlayerInteractionManager.IsInteractingWithNpcOfType and kind ~= nil then
        local word = C_PlayerInteractionManager.IsInteractingWithNpcOfType(kind)
        if word ~= nil then
            return word == true
        end
    end
    return nil
end

-- The vendor's window is closed: by its event, or by the game's word where it was asked
-- (below, with the events).
local VendorClosed

local function LastBag()
    return NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
end

-- How many piles a batch sells: what the buyback holds.
local function BatchSize()
    local size = BUYBACK_ITEMS_PER_PAGE
    return type(size) == "number" and size >= 1 and math.floor(size) or 12
end

local function Tell()
    for _, listener in ipairs(listeners) do
        listener()
    end
end

-- Calls listener whenever the list, a batch's progress or the vendor's window changed.
function CaerdonSellList:OnChanged(listener)
    listeners[#listeners + 1] = listener
end

-- Whether the list opens by itself at a vendor: the player's switch, on unless it was
-- switched off. Where the icon is shown is no part of it (author decision): the list goes by
-- the verdict, which an item has whether or not its window draws the coin.
function CaerdonSellList:IsEnabled()
    if type(CaerdonWardrobeConfig) ~= "table" then
        return false
    end
    local merchant = CaerdonWardrobeConfig.Merchant
    return not (type(merchant) == "table" and merchant.ShowSellList == false)
end

-- Whether a batch is sold by itself at a vendor: the player's switch, off unless it was
-- switched on.
function CaerdonSellList:IsAutomatic()
    local merchant = type(CaerdonWardrobeConfig) == "table" and CaerdonWardrobeConfig.Merchant or nil
    return type(merchant) == "table" and merchant.AutoSell == true
end

-- Whether a bag is one the toon carries: the backpack, the bag slots, the reagent bag.
function CaerdonSellList:IsCarried(bag)
    return type(bag) == "number" and bag >= 0 and bag <= LastBag()
end

function CaerdonSellList:GetReasonText(why)
    return why and WHY[why] or nil
end

-- Whether the slot's tooltip has the line of a piece that can still be traded for a while.
local function HasTradeTimer(bag, slot)
    local lineType = Enum.TooltipDataLineType and Enum.TooltipDataLineType.TradeTimeRemaining
    if lineType == nil or not (C_TooltipInfo and C_TooltipInfo.GetBagItem) then
        return false
    end
    local data = C_TooltipInfo.GetBagItem(bag, slot)
    for _, line in ipairs(type(data) == "table" and data.lines or {}) do
        if line.type == lineType then
            return true
        end
    end
    return false
end

-- What the list makes of the copy in a carried bag's slot, from its verdict (GetCaerdonStatus'
-- first values, as the copy in its slot has them):
--   { listed (it is one to sell here), why (a key of WHY where it is not), waitsFor (what an
--     unmade verdict waits for), status, rule (the verdict's spareRule), count, price (a
--     vendor's, for one), worth (for the pile) }
-- Asked through CaerdonItemMixin:GetSellInfo, which knows the copy.
function CaerdonSellList:JudgeCopy(item, bag, slot, isReady, status, bindingResult, smallMark)
    local info = { listed = false, bag = bag, slot = slot }
    if not isReady then
        info.why, info.waitsFor = "waiting", status
        return info
    end
    info.status = status
    info.rule = type(bindingResult) == "table" and bindingResult.spareRule or nil
    -- A bound piece that keeps its star and is sold for the look the sale teaches: the star
    -- as the verdict gave it, with no mark of a copy's own on it (a quest it starts).
    local forLook = type(bindingResult) == "table" and bindingResult.lookBySale == true and smallMark == nil and
        LOOK_STATUSES[status] == true
    if forLook then
        info.rule = "lookBySale"
    elseif status ~= "sellable" then
        info.why = "status"
        return info
    end
    local slotInfo = C_Container.GetContainerItemInfo(bag, slot)
    if not slotInfo then
        info.why = "gone"
        return info
    end
    local count = tonumber(slotInfo.stackCount) or 1
    info.count = count > 0 and count or 1
    local price = select(11, C_Item.GetItemInfo(item:GetItemLink()))
    info.price = type(price) == "number" and price or 0
    info.worth = info.price * info.count
    if slotInfo.hasNoValue or info.price <= 0 then
        info.why = "noPrice"
    elseif slotInfo.isLocked then
        info.why = "locked"
    elseif HasTradeTimer(bag, slot) then
        info.why = "tradeTimer"
    else
        info.listed = true
    end
    return info
end

-- The most worth first: what a wrong sale would cost most is what is read first. Then by
-- name, and by where it lies.
local function ByWorth(left, right)
    if left.worth ~= right.worth then
        return left.worth > right.worth
    elseif left.name ~= right.name then
        return left.name < right.name
    elseif left.bag ~= right.bag then
        return left.bag < right.bag
    end
    return left.slot < right.slot
end

-- The item in a carried slot with its data, or nil while the client has not all of it; then
-- `late` runs once it has.
local function LoadedItem(bag, slot, late)
    local item = CaerdonItem:CreateFromBagAndSlot(bag, slot)
    local loaded, returned = false, false
    item:ContinueOnItemLoad(function()
        loaded = true
        if returned and late then
            late()
        end
    end)
    returned = true
    return loaded and item or nil
end

local function MarkDirty()
    dirty = true
end

-- Makes the list from what the carried bags hold now. A method, so that the counters can time
-- it (CaerdonCounters.lua, Attach).
function CaerdonSellList:BuildSellList()
    history.builds = history.builds + 1
    dirty = false
    nextLook = GetTime() + RETRY_EVERY
    local rows, waiting = {}, 0
    local feature = CaerdonWardrobe and CaerdonWardrobe.GetFeature and CaerdonWardrobe:GetFeature("Bags") or nil
    for bag = 0, LastBag() do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local itemID = C_Container.GetContainerItemID(bag, slot)
            if itemID then
                local item = LoadedItem(bag, slot, MarkDirty)
                local info = item and item:GetSellInfo(feature, { bag = bag, slot = slot })
                if not info or info.why == "waiting" then
                    waiting = waiting + 1
                elseif info.listed then
                    local slotInfo = C_Container.GetContainerItemInfo(bag, slot)
                    local ruleText = CaerdonItem:GetSpareRuleText(info.rule)
                    rows[#rows + 1] = {
                        bag = bag, slot = slot, itemID = itemID,
                        link = item:GetItemLink(),
                        name = item:GetItemName() or tostring(itemID),
                        icon = slotInfo and slotInfo.iconFileID or
                            (C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemID)) or nil,
                        quality = slotInfo and slotInfo.quality or nil,
                        count = info.count, price = info.price, worth = info.worth,
                        rule = info.rule, ruleText = ruleText,
                        -- The player's own rule for the item, which a row marks with the pin.
                        byRule = info.rule == "itemRuleSell",
                    }
                end
            end
        end
    end
    table.sort(rows, ByWorth)
    local batch, worth, total = math.min(#rows, BatchSize()), 0, 0
    for index, row in ipairs(rows) do
        row.inBatch = index <= batch
        total = total + row.worth
        if row.inBatch then
            worth = worth + row.worth
        end
    end
    list = { rows = rows, waiting = waiting, batch = batch, worth = worth, total = total }
    return list
end

-- Whether anybody wants the list made: a window shows it, or it is to open by itself and the
-- player has not closed it during this visit.
local function Wanted()
    return watched or (CaerdonSellList:IsEnabled() and dismissedVisit ~= visit) or
        (CaerdonSellList:IsAutomatic() and autoVisit ~= visit)
end

-- The switch for the automatic sale, set from the list's window. Switched on during a visit
-- it holds from the next vendor on: the list on screen is sold by its button.
function CaerdonSellList:SetAutomatic(on)
    if type(CaerdonWardrobeConfig) ~= "table" then
        return
    end
    if type(CaerdonWardrobeConfig.Merchant) ~= "table" then
        CaerdonWardrobeConfig.Merchant = {}
    end
    CaerdonWardrobeConfig.Merchant.AutoSell = on and true or false
    if on and merchantOpen then
        autoVisit = visit
    end
    Tell()
end

-- A full refresh has thrown every verdict away (CaerdonWardrobe:RefreshItems): the list is
-- made again, a frame later and only at a vendor.
function CaerdonSellList:InvalidateCaches()
    dirty = true
end

-- A window shows the list, or no longer does.
function CaerdonSellList:SetWatched(shown)
    shown = shown and true or false
    if watched ~= shown then
        watched = shown
        if shown then
            dirty = true
        end
    end
end

-- The player closed the list: it does not come back by itself before the next vendor.
function CaerdonSellList:Dismiss()
    dismissedVisit = visit
end

-- The list as it stands, for a window:
--   { open (a vendor's window is), visit, enabled, opensItself (it is to be on screen: enabled,
--     not closed by the player during this visit, with a row), rows, waiting, batch, worth,
--     total, selling ({ index, total, sold } while a batch is), last (the last batch's result) }
-- While a batch is sold the rows are the batch's that are still to go.
function CaerdonSellList:GetState()
    local state = {
        open = merchantOpen, visit = visit, enabled = self:IsEnabled(),
        rows = list.rows, waiting = list.waiting, batch = list.batch, worth = list.worth, total = list.total,
        last = lastResult,
    }
    if sale then
        local rows, worth = {}, 0
        for _, row in ipairs(sale.rows) do
            if not row.done then
                rows[#rows + 1] = row
                worth = worth + row.worth
            end
        end
        state.rows, state.batch, state.worth, state.total = rows, #rows, worth, worth
        state.selling = { index = math.min(sale.index, #sale.rows), total = #sale.rows, sold = sale.sold }
    end
    state.opensItself = state.open and state.enabled and dismissedVisit ~= visit and #state.rows > 0
    state.automatic = self:IsAutomatic()
    -- What was sold during this visit and can be bought back, in the order sold.
    state.sold = {}
    for _, record in ipairs(soldRecords) do
        if record.visit == visit and merchantOpen then
            state.sold[#state.sold + 1] = record
        end
    end
    -- The next batch's sales push the buyback's oldest rows out. Rows that are not this
    -- visit's go first; after them this visit's, the first sold first: those are marked, as
    -- piles that can be bought back now and not after the next click.
    local lastChance = 0
    if not sale and #state.sold > 0 and state.batch > 0 then
        local held = tonumber(GetNumBuybackItems()) or 0
        local pushed = held + state.batch - BatchSize()
        local older = math.max(0, held - #state.sold)
        lastChance = math.max(0, math.min(#state.sold, pushed - older))
    end
    for index, record in ipairs(state.sold) do
        record.lastChance = index <= lastChance
    end
    state.lastChance = lastChance
    return state
end

-- Makes the list now, for one who asks for it by hand at a vendor. Returns the state.
function CaerdonSellList:Look()
    if merchantOpen and not sale then
        self:BuildSellList()
    end
    return self:GetState()
end

-- What the carried bags hold now, slot by slot.
local function ReadCarried()
    local piles = {}
    for bag = 0, LastBag() do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID then
                piles[bag * 1000 + slot] = { itemID = info.itemID, count = tonumber(info.stackCount) or 1,
                    link = info.hyperlink }
            end
        end
    end
    return piles
end

-- Whether a row's pile lay in its slot as the vendor's window opened, as it does now: not one
-- bought since, nor a pile that grew by one.
local function LayAtOpening(row)
    local was = opening[row.bag * 1000 + row.slot]
    if not was or was.itemID ~= row.itemID or was.count ~= row.count then
        return false
    end
    return type(was.link) ~= "string" or type(row.link) ~= "string" or was.link == row.link
end

-- Whether the pile a row was made of still lies in its slot as it was.
local function SameCopy(row)
    local info = C_Container.GetContainerItemInfo(row.bag, row.slot)
    if not info or info.itemID ~= row.itemID or (tonumber(info.stackCount) or 1) ~= row.count then
        return false
    end
    return type(info.hyperlink) ~= "string" or type(row.link) ~= "string" or info.hyperlink == row.link
end

-- A kind of buyback row: an item and a count. Rows of one kind are alike.
local function Key(itemID, count)
    return tostring(itemID) .. ":" .. tostring(count)
end

local function ItemIDOfLink(link)
    return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
end

-- The buyback's rows as they are now: [index] = { key, link }, and how many of each kind.
local function ReadBuyback()
    local rows, kinds = {}, {}
    local last = math.max(tonumber(GetNumBuybackItems()) or 0, BatchSize())
    for index = 1, last do
        local link = GetBuybackItemLink(index)
        local itemID = ItemIDOfLink(link)
        if itemID then
            local _, _, _, quantity = GetBuybackItemInfo(index)
            local key = Key(itemID, tonumber(quantity) or 1)
            rows[index] = { key = key, link = link }
            kinds[key] = (kinds[key] or 0) + 1
        end
    end
    return rows, kinds
end

-- The row a record can be bought back by: one with its link, else one of its kind.
local function FindRow(record, rows)
    local key, ofKind = Key(record.itemID, record.count), nil
    for index, row in pairs(rows) do
        if row.key == key then
            if row.link == record.link then
                return index
            end
            ofKind = ofKind and math.min(ofKind, index) or index
        end
    end
    return ofKind
end

local function ForgetRecord(record)
    for index, other in ipairs(soldRecords) do
        if other == record then
            table.remove(soldRecords, index)
            return
        end
    end
end

-- A pile this code sold is back in the bags.
local function BoughtBack(record)
    history.back = history.back + 1
    boughtBack[record.itemID] = true
    local ask = not toldBack[record.itemID]
    toldBack[record.itemID] = true
    for _, listener in ipairs(backListeners) do
        listener({ itemID = record.itemID, name = record.name, link = record.link, count = record.count,
            automatic = record.automatic == true, ask = ask })
    end
end

-- Holds the sold records against the buyback's rows. A kind with fewer rows than records that
-- were seen there has lost some: as many as the game was just asked to buy back of it were
-- bought back (the one asked from here first, else the oldest), the others pushed out by
-- later sales, the oldest first, as the rows go.
local function Reconcile()
    if not merchantOpen then
        return
    elseif #soldRecords == 0 then
        pendingBack = {}
        return
    end
    local rows, kinds = ReadBuyback()
    lastRows = {}
    for index, row in pairs(rows) do
        lastRows[index] = row.key
    end
    local now = GetTime()
    local byKind = {}
    for _, record in ipairs(soldRecords) do
        local key = Key(record.itemID, record.count)
        byKind[key] = byKind[key] or {}
        table.insert(byKind[key], record)
    end
    local changed = false
    lookAgain = false
    for key, records in pairs(byKind) do
        local there = kinds[key] or 0
        -- A sale of a moment ago whose row may not be among them yet: with fewer rows than
        -- records nothing says which are missing, so the kind waits.
        local newest = records[#records]
        if there < #records and not newest.seen and now - newest.soldAt < ROW_GRACE then
            there = nil
            lookAgain = true
        end
        -- The newest are the ones that are there: mark as many as there are rows.
        for index = #records, math.max(1, #records - (there or 0) + 1), -1 do
            records[index].seen = true
        end
        -- One of an earlier visit had its time to turn up among the rows.
        local seen = {}
        for _, record in ipairs(records) do
            if record.seen or record.visit ~= visit then
                seen[#seen + 1] = record
            end
        end
        local left = there and (#seen - there) or 0
        local pending = pendingBack[key]
        while left > 0 do
            local record = nil
            if pending and pending.count > 0 then
                for index, candidate in ipairs(seen) do
                    if candidate.buying then
                        record = table.remove(seen, index)
                        break
                    end
                end
                record = record or table.remove(seen, 1)
                pending.count = pending.count - 1
                ForgetRecord(record)
                BoughtBack(record)
            else
                record = table.remove(seen, 1)
                history.pushedOut = history.pushedOut + 1
                ForgetRecord(record)
            end
            left = left - 1
            changed = true
        end
        if pending and pending.count <= 0 then
            pendingBack[key] = nil
        end
    end
    -- A row asked back that did not leave (no room in the bags): the asking is over.
    for key, pending in pairs(pendingBack) do
        if now - pending.at >= BACK_TIMEOUT then
            pendingBack[key] = nil
            changed = true
        end
    end
    for _, record in ipairs(soldRecords) do
        if record.buying and now - record.buying >= BACK_TIMEOUT then
            record.buying = nil
            changed = true
        end
    end
    if changed then
        Tell()
    end
end

-- The game was asked to buy a row back, by this code or by the vendor's own window.
local function OnBuybackAsked(index)
    if #soldRecords == 0 or type(index) ~= "number" then
        return
    end
    -- The row as it was last read: by now it may have left, and another may have its place.
    local key = lastRows[index]
    if not key then
        local itemID = ItemIDOfLink(GetBuybackItemLink(index))
        if itemID then
            local _, _, _, quantity = GetBuybackItemInfo(index)
            key = Key(itemID, tonumber(quantity) or 1)
        end
    end
    if key then
        local pending = pendingBack[key] or { count = 0 }
        pending.count, pending.at = pending.count + 1, GetTime()
        pendingBack[key] = pending
    end
end

-- Hooked once something was sold from here: before that there is nothing to tell apart.
local function EnsureBuybackHook()
    if not backHooked and type(BuybackItem) == "function" then
        backHooked = true
        hooksecurefunc("BuybackItem", OnBuybackAsked)
    end
end

-- Calls listener({ itemID, name, link, count, automatic, ask }) when a pile this code sold was
-- bought back; `ask` is true the first time for an item while the game runs.
function CaerdonSellList:OnBoughtBack(listener)
    backListeners[#backListeners + 1] = listener
end

-- Whether an item is left out of the automatic sale: it was bought back since the game began.
function CaerdonSellList:WasBoughtBack(itemID)
    return boughtBack[itemID] == true
end

-- Buys back a pile this code sold (a record of GetState().sold). Returns whether the game was
-- asked, and why not: "selling", "noVendor", "gone" (no such row any more; the record is dropped).
function CaerdonSellList:BuyBack(record)
    if sale then
        return false, "selling"
    elseif not merchantOpen then
        return false, "noVendor"
    elseif GameAtVendor() == false then
        VendorClosed()
        return false, "noVendor"
    end
    EnsureBuybackHook()
    local rows = ReadBuyback()
    local index = FindRow(record, rows)
    if not index then
        ForgetRecord(record)
        Tell()
        return false, "gone"
    end
    lastRows = {}
    for at, row in pairs(rows) do
        lastRows[at] = row.key
    end
    record.buying = GetTime()
    BuybackItem(index)
    Tell()
    return true
end

local driver = CreateFrame("Frame")

local function Finish(reason, row)
    lastResult = { reason = reason, sold = sale.sold, earned = sale.earned, skipped = sale.skipped,
        asked = #sale.rows, itemID = row and row.itemID or nil, name = row and row.name or nil,
        automatic = sale.automatic == true }
    sale = nil
    -- The list as the bags are now, and once more a frame later: what plans piles may not
    -- have heard of the last sale yet.
    if merchantOpen then
        CaerdonSellList:BuildSellList()
    end
    dirty = true
    Tell()
end

-- A pile that is not sold after all: it changed, or its verdict did.
local function Skip(row)
    row.done = true
    sale.skipped = sale.skipped + 1
    sale.index = sale.index + 1
    sale.waitingSince = nil
    Tell()
end

-- A pile that left its slot was sold.
local function Sold(row, now)
    row.done = true
    sale.sold = sale.sold + 1
    sale.earned = sale.earned + row.worth
    history.sold = history.sold + 1
    history.earned = history.earned + row.worth
    EnsureBuybackHook()
    soldRecords[#soldRecords + 1] = {
        itemID = row.itemID, link = row.link, name = row.name, icon = row.icon, quality = row.quality,
        count = row.count, price = row.price, worth = row.worth,
        rule = row.rule, ruleText = row.ruleText, byRule = row.byRule,
        visit = visit, automatic = sale.automatic == true, soldAt = now, sold = true,
    }
end

-- No further pile is sent, and the batch ends with this once every sale that is under way has
-- been answered. The first reason stands.
local function End(reason, row)
    sale.ending = sale.ending or { reason = reason, row = row }
end

-- A sale under way that the game did not make: the pile is taken out of those waited for.
local function Failed(row)
    for index, sent in ipairs(sale.underWay) do
        if sent == row then
            table.remove(sale.underWay, index)
            return
        end
    end
end

-- One step of the batch that is being sold. The sales are sent at a steady pace and not each
-- waited for before the next (a batch of twelve, each waited for, took four to seven seconds
-- in a client: a quarter to half a second a sale). So a few are under way at a time, and a
-- sale that goes wrong ends the sending, not the ones already sent: those are waited for and
-- counted, and every one of them is in the buyback.
local function SellOn(now)
    local underWay = sale.underWay
    -- What was answered since the last step.
    local answered = false
    local index = 1
    while underWay[index] do
        local row = underWay[index]
        if not SameCopy(row) then
            table.remove(underWay, index)
            Sold(row, now)
            answered = true
        else
            index = index + 1
        end
    end
    if answered then
        -- The rows changed with the sales, before there was a record of them: what they
        -- pushed out is found now.
        Reconcile()
        Tell()
    end
    if not merchantOpen then
        return Finish("closed")
    elseif GameAtVendor() == false then
        -- No event said so: the game does, and no pile is sent past it. Away from a vendor
        -- the call would use the item.
        return VendorClosed()
    end
    -- The game asks about a piece, with the piece on the pointer: the answer is the player's,
    -- and so is whatever is sold after it.
    if sale.confirm then
        Failed(sale.confirm)
        End("confirm", sale.confirm)
        sale.confirm = nil
    end
    if sale.forbidden then
        Failed(sale.forbidden)
        End("refused", sale.forbidden)
        sale.forbidden = nil
    end
    local oldest = underWay[1]
    if oldest and now - oldest.sentAt >= SALE_TIMEOUT then
        table.remove(underWay, 1)
        End("timeout", oldest)
    end

    if sale.stop then
        End("stopped")
    elseif InCombatLockdown and InCombatLockdown() then
        End("combat")
    end
    if sale.ending then
        if #underWay == 0 then
            return Finish(sale.ending.reason, sale.ending.row)
        end
        return
    elseif now < (sale.nextAt or 0) or #underWay >= MAX_UNDER_WAY then
        return
    end
    local row = sale.rows[sale.index]
    if not row then
        if #underWay == 0 then
            return Finish("done")
        end
        return
    elseif not SameCopy(row) then
        return Skip(row)
    end
    -- Judged again right before its sale: the player may have kept it or moved it since the
    -- list was made.
    local item = LoadedItem(row.bag, row.slot)
    local info = item and item:GetSellInfo(CaerdonWardrobe:GetFeature("Bags"), { bag = row.bag, slot = row.slot })
    if not info or info.why == "waiting" then
        sale.waitingSince = sale.waitingSince or now
        if now - sale.waitingSince >= VERDICT_TIMEOUT then
            return Skip(row)
        end
        sale.nextAt = now + VERDICT_RETRY
        return
    elseif not info.listed then
        return Skip(row)
    elseif GetCursorInfo() ~= nil then
        -- Something is on the pointer: a sale with it there is not this code's to make.
        return End("cursor", row)
    end
    sale.waitingSince = nil
    sale.index = sale.index + 1
    sale.nextAt = now + SALE_PACE
    row.sentAt = now
    underWay[#underWay + 1] = row
    -- At a vendor this sells. Anywhere else it would use the item, which is why the window is
    -- asked about at the head of every step and not once for the batch. What the game says
    -- during the call itself is of this pile.
    sale.calling = row
    C_Container.UseContainerItem(row.bag, row.slot)
    sale.calling = nil
end

-- The automatic sale of this visit: the first list that waits for no verdict, once. A list
-- whose verdicts do not come is left to the button.
local function TryAutomatic(now)
    if autoVisit == visit or not CaerdonSellList:IsAutomatic() then
        return
    elseif now - visitAt >= AUTO_WAIT then
        -- Too long after the window opened to be what the player expects of opening it.
        autoVisit = visit
        return
    elseif list.waiting > 0 then
        return
    end
    autoVisit = visit
    if CaerdonSellList:SellBatch(true) then
        history.automatic = history.automatic + 1
    end
end

local function OnUpdate()
    local now = GetTime()
    if sale then
        SellOn(now)
        return
    end
    if merchantOpen and Wanted() and (dirty or (list.waiting > 0 and now >= nextLook)) then
        CaerdonSellList:BuildSellList()
        Tell()
        TryAutomatic(now)
    end
    -- Something asked back and not answered yet is looked after until its time is up, and so
    -- is a sale whose row had not turned up.
    if (lookAgain or next(pendingBack)) and now >= nextBackLook then
        nextBackLook = now + RETRY_EVERY
        Reconcile()
    end
end

-- Sells the batch: the rows of the list that are in it, as they were shown. Returns whether
-- it began, and why not: "selling", "noVendor", "combat", "nothing". An automatic batch is the
-- first of the rows, as many, whose item was not bought back since the game began and that lay
-- in the bags as the window opened.
function CaerdonSellList:SellBatch(automatic)
    if sale then
        return false, "selling"
    elseif not merchantOpen then
        return false, "noVendor"
    elseif GameAtVendor() == false then
        VendorClosed()
        return false, "noVendor"
    elseif InCombatLockdown and InCombatLockdown() then
        return false, "combat"
    end
    local rows = {}
    for _, row in ipairs(list.rows) do
        if automatic then
            if not boughtBack[row.itemID] and LayAtOpening(row) and #rows < BatchSize() then
                rows[#rows + 1] = row
            end
        elseif row.inBatch then
            rows[#rows + 1] = row
        end
    end
    if #rows == 0 then
        return false, "nothing"
    end
    sale = { rows = rows, index = 1, sold = 0, earned = 0, skipped = 0, automatic = automatic == true,
        underWay = {} }
    lastResult = nil
    history.batches = history.batches + 1
    Tell()
    return true
end

-- Ends the batch after the sale that is under way.
function CaerdonSellList:Stop()
    if sale then
        sale.stop = true
    end
end

function CaerdonSellList:IsSelling()
    return sale ~= nil
end

-- For the Debug Frame export: the module's state.
function CaerdonSellList:GetDebugState()
    local interacting = GameAtVendor()
    local arrived = 0
    for _, row in ipairs(list.rows) do
        if not LayAtOpening(row) then
            arrived = arrived + 1
        end
    end
    return {
        open = merchantOpen, interacting = interacting, enabled = self:IsEnabled(), watched = watched,
        dismissed = dismissedVisit ~= nil and dismissedVisit == visit, visit = visit,
        rows = #list.rows, waiting = list.waiting, batch = list.batch, batchSize = BatchSize(),
        worth = list.worth, total = list.total, selling = sale ~= nil,
        builds = history.builds, batches = history.batches, sold = history.sold, earned = history.earned,
        last = lastResult,
        automatic = self:IsAutomatic(),
        automaticDone = autoVisit ~= nil and autoVisit == visit, automaticBatches = history.automatic,
        records = #soldRecords, back = history.back, pushedOut = history.pushedOut,
        boughtBack = boughtBack, backHooked = backHooked, arrived = arrived,
    }
end

local EVENTS = {}

function EVENTS.MERCHANT_SHOW()
    merchantOpen = true
    visit = visit + 1
    visitAt = GetTime()
    opening = ReadCarried()
    lastResult = nil
    dirty = true
    driver:SetScript("OnUpdate", OnUpdate)
    -- What was sold at an earlier vendor and is no longer among the rows is forgotten.
    Reconcile()
    Tell()
end

function EVENTS.MERCHANT_CLOSED()
    VendorClosed()
end

VendorClosed = function()
    if not merchantOpen then
        return
    end
    merchantOpen = false
    if sale then
        Finish("closed")
    end
    list = { rows = {}, waiting = 0, batch = 0, worth = 0, total = 0 }
    dirty = false
    driver:SetScript("OnUpdate", nil)
    Tell()
end

function EVENTS.BAG_UPDATE_DELAYED()
    dirty = true
    Reconcile()
end

-- The vendor's rows changed, the buyback's among them.
function EVENTS.MERCHANT_UPDATE()
    Reconcile()
end

-- The game asks before it sells a piece that can still be traded.
function EVENTS.MERCHANT_CONFIRM_TRADE_TIMER_REMOVAL()
    -- Of the pile whose call is being made, else of the one sent last.
    local row = sale and (sale.calling or sale.underWay[#sale.underWay])
    if row then
        sale.confirm = sale.confirm or row
    end
end

-- The client refused a call of this addon's.
local function OnRefused(addon)
    local row = sale and addon == ADDON_NAME and (sale.calling or sale.underWay[#sale.underWay])
    if row then
        sale.forbidden = sale.forbidden or row
    end
end
EVENTS.ADDON_ACTION_FORBIDDEN = OnRefused
EVENTS.ADDON_ACTION_BLOCKED = OnRefused

driver:SetScript("OnEvent", function(_, event, ...)
    local handler = EVENTS[event]
    if handler then
        handler(...)
    end
end)
for event in pairs(EVENTS) do
    pcall(driver.RegisterEvent, driver, event)
end
