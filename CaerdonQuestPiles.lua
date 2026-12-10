-- Which of the piles of an item the toon holds its quests need, where the quests say how many
-- they take (CaerdonQuestItems: the quest info's needed).
--
-- A quest that takes two of an elixir gave the quest icon to every pile of it, a stack of
-- twenty beside a stack of three. Here the piles that make up the number are chosen, and the
-- rest are left over: a pile left over is judged as though no quest took the item
-- (GetCaerdonStatus), so it has whatever icon it would have had.
--
-- The choice:
--   - What is carried comes first: the turn-in takes the item from the bags, and what the
--     bags hold is known wherever the toon stands. The bank's piles are chosen only for what
--     the bags lack, and only while the bank is open, since the client cannot be asked what
--     lies in it otherwise.
--   - Within a place, the smallest pile that covers what is still needed; where no single pile
--     does, the largest, and on with the rest in the same way. Twenty and three for a need of
--     two: the three. Three, three and one for a need of four: a three and the one.
--
-- A copy that lies in no slot of the toon's (a vendor's, an auction, the mail) is no pile, and
-- nothing here is asked about it.
--
-- A plan is made when an item's verdict asks for one and kept until the next full refresh.
-- A slot's verdict is kept by its link with a mark for a pile left over (the status cache's
-- key, "|p"), and only the slots that changed are drawn again when the bags do, so a change
-- in the bags or the bank that moves the choice refreshes everything; one that does not
-- (another elixir drunk from a pile that still covers) refreshes nothing.

local ADDON_NAME, NS = ...

CaerdonQuestPiles = {}

-- itemID -> { need, bags = { pile, ... }, bank = { pile, ... }, bankNeed, bankRead,
--             leftOver = { [slot key] = true }, signature }
-- pile: { bag, slot, count, kept }
local plans = {}
local bankOpen = false
-- For the export: the refreshes asked for a choice that moved, and the last one's item.
local history = { refreshes = 0, lastItem = nil }

local function SlotKey(bag, slot)
    return bag * 1000 + slot
end

local function LastBag()
    return NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
end

-- The bags that are carried: the backpack, the bag slots, the reagent bag.
local function CarriedContainers()
    local list = {}
    for bag = 0, LastBag() do
        list[#list + 1] = bag
    end
    return list
end

-- The bank: the toon's tabs and the account's.
local function BankContainers()
    local list = {}
    local fetch = C_Bank and C_Bank.FetchPurchasedBankTabIDs
    local bankTypes = Enum.BankType
    if not (fetch and bankTypes) then
        return list
    end
    for _, name in ipairs({ "Character", "Account" }) do
        if bankTypes[name] ~= nil then
            local ok, tabs = pcall(fetch, bankTypes[name])
            if ok and type(tabs) == "table" then
                for _, bag in ipairs(tabs) do
                    list[#list + 1] = bag
                end
            end
        end
    end
    return list
end

-- The piles of the wanted items in the containers: itemID -> { pile, ... }.
local function ReadPiles(wanted, containers)
    local found = {}
    for _, bag in ipairs(containers) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local itemID = C_Container.GetContainerItemID(bag, slot)
            if itemID and wanted[itemID] then
                local info = C_Container.GetContainerItemInfo(bag, slot)
                local count = info and tonumber(info.stackCount) or 1
                found[itemID] = found[itemID] or {}
                table.insert(found[itemID], { bag = bag, slot = slot, count = count > 0 and count or 1 })
            end
        end
    end
    return found
end

local function BySize(left, right)
    if left.count ~= right.count then
        return left.count < right.count
    end
    if left.bag ~= right.bag then
        return left.bag < right.bag
    end
    return left.slot < right.slot
end

-- Marks the piles that make up the number (kept) and returns what they leave uncovered.
local function Choose(piles, need)
    table.sort(piles, BySize)
    local free = {}
    for index, pile in ipairs(piles) do
        pile.kept = false
        free[index] = pile
    end
    local left = need
    while left > 0 and #free > 0 do
        -- The smallest that covers what is left, or else the largest there is.
        local pick = #free
        for index, pile in ipairs(free) do
            if pile.count >= left then
                pick = index
                break
            end
        end
        local pile = table.remove(free, pick)
        pile.kept = true
        left = left - pile.count
    end
    return left > 0 and left or 0
end

-- previous: the item's plan before, whose bank part stands while the bank cannot be read.
local function Build(need, carried, banked, previous)
    local plan = { need = need, bags = carried or {}, leftOver = {} }
    plan.bankNeed = Choose(plan.bags, need)
    if banked then
        plan.bank, plan.bankRead = banked, true
        Choose(plan.bank, plan.bankNeed)
    else
        plan.bank = previous and previous.bank or {}
        plan.bankRead = false
    end
    local keys = {}
    for _, piles in ipairs({ plan.bags, plan.bank }) do
        for _, pile in ipairs(piles) do
            if not pile.kept then
                local key = SlotKey(pile.bag, pile.slot)
                plan.leftOver[key] = true
                keys[#keys + 1] = key
            end
        end
    end
    table.sort(keys)
    plan.signature = table.concat(keys, ",")
    return plan
end

local function PlanFor(itemID, need)
    local plan = plans[itemID]
    if plan and plan.need == need then
        return plan
    end
    local wanted = { [itemID] = true }
    local carried = ReadPiles(wanted, CarriedContainers())[itemID]
    local banked = bankOpen and (ReadPiles(wanted, BankContainers())[itemID] or {}) or nil
    plan = Build(need, carried, banked, plan)
    plans[itemID] = plan
    return plan
end

-- Whether the pile in a slot of the toon's is one its quests leave over, where they take
-- `need` of the item all told. Second value: the plan, for the export.
function CaerdonQuestPiles:IsLeftOver(itemID, need, bag, slot)
    if type(itemID) ~= "number" or type(need) ~= "number" or need <= 0 or bag == nil or slot == nil then
        return false, nil
    end
    local plan = PlanFor(itemID, need)
    return plan.leftOver[SlotKey(bag, slot)] == true, plan
end

-- How many of the item lie in the piles its quests leave over, where they take `need` of it
-- all told: what the toon has to spare of it, in its bags and its bank. That is what a pile
-- left over is judged for the auction house on (CaerdonItemMixin:GetAuctionQuantity); the
-- piles the quests take are not for sale. While the bank cannot be read, what the client
-- counts there beyond what the bags leave the quests to take from it.
function CaerdonQuestPiles:GetLeftOverCount(itemID, need)
    if type(itemID) ~= "number" or type(need) ~= "number" or need <= 0 then
        return nil
    end
    local plan = PlanFor(itemID, need)
    local count = 0
    for _, pile in ipairs(plan.bags) do
        if not pile.kept then
            count = count + pile.count
        end
    end
    if plan.bankRead then
        for _, pile in ipairs(plan.bank) do
            if not pile.kept then
                count = count + pile.count
            end
        end
    else
        local withBank, carried = C_Item.GetItemCount(itemID, true), C_Item.GetItemCount(itemID)
        if type(withBank) == "number" and type(carried) == "number" then
            count = count + math.max(0, withBank - carried - plan.bankNeed)
        end
    end
    return count
end

-- For the status cache's key: "|p" for a slot whose pile is left over by a plan made since the
-- last refresh, nil for any other. Nothing is read here: a plan is made by a verdict.
function CaerdonQuestPiles:KeyPart(itemID, bag, slot)
    local plan = itemID and plans[itemID]
    if plan and bag ~= nil and slot ~= nil and plan.leftOver[SlotKey(bag, slot)] then
        return "|p"
    end
    return nil
end

-- A full refresh has thrown every verdict away (CaerdonWardrobe:RefreshItems), and the plans
-- go with them: an item that is drawn again is judged again, with what its quests take then.
function CaerdonQuestPiles:InvalidateCaches()
    wipe(plans)
end

-- The bags or the bank changed, or the bank was opened: every plan is made again from what
-- lies there now, and where the piles left over are not the same ones the icons are drawn
-- again. A method, so that the counters can time it (CaerdonCounters.lua, Attach).
function CaerdonQuestPiles:OnPilesChanged()
    if not next(plans) then
        return
    end
    local wanted = {}
    for itemID in pairs(plans) do
        wanted[itemID] = true
    end
    local carried = ReadPiles(wanted, CarriedContainers())
    local banked = bankOpen and ReadPiles(wanted, BankContainers()) or nil
    local moved = nil
    for itemID, plan in pairs(plans) do
        local now = Build(plan.need, carried[itemID], banked and (banked[itemID] or {}) or nil, plan)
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
            CaerdonWardrobe:RefreshItems("quest piles",
                string.format("item %d: the piles its quests leave over are not the ones they were", moved))
        end
    end
end

-- For the Debug Frame export: the item's plan as it stands (nil where none was made since the
-- last refresh), and what this module has done this session.
function CaerdonQuestPiles:GetDebugState(itemID)
    local plan = itemID and plans[itemID] or nil
    local state = { bankOpen = bankOpen, refreshes = history.refreshes, lastItem = history.lastItem, plans = 0 }
    for _ in pairs(plans) do
        state.plans = state.plans + 1
    end
    if plan then
        state.need = plan.need
        state.bankNeed = plan.bankNeed
        state.bankRead = plan.bankRead
        state.piles = {}
        for place, piles in pairs({ bags = plan.bags, bank = plan.bank }) do
            for _, pile in ipairs(piles) do
                state.piles[#state.piles + 1] = { place = place, bag = pile.bag, slot = pile.slot,
                    count = pile.count, kept = pile.kept == true }
            end
        end
        table.sort(state.piles, function(left, right)
            if left.place ~= right.place then
                return left.place == "bags"
            end
            if left.bag ~= right.bag then
                return left.bag < right.bag
            end
            return left.slot < right.slot
        end)
    end
    return state
end

local eventFrame = CreateFrame("Frame")
eventFrame:SetScript("OnEvent", function(_, event)
    if event == "BANKFRAME_OPENED" then
        bankOpen = true
    elseif event == "BANKFRAME_CLOSED" then
        -- What was chosen in the bank stands until it is opened again.
        bankOpen = false
        return
    end
    CaerdonQuestPiles:OnPilesChanged()
end)
for _, event in ipairs({ "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED" }) do
    pcall(eventFrame.RegisterEvent, eventFrame, event)
end
