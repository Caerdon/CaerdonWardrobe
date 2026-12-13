-- Sales and mails made from code: what the client does with them.
--
-- Three things are not known of a client, and nothing in Blizzard's code says them:
--
--   whether a sale to a merchant (C_Container.UseContainerItem) and a mail (SendMail) go
--   through when the call has no click and no key press behind it;
--   when the game asks to confirm a mail as one to a stranger (SECURE_TRANSFER_CONFIRM_SEND_MAIL)
--   where the mail goes to one of the player's own toons;
--   what the merchant's buyback rows hold once more piles were sold than they have room for.
--
-- Unlike the other probes this one acts: it sells piles and sends a pile by mail. So it does
-- nothing by itself. A sale needs /cwtest sell with a number or an item, a mail needs
-- /cwtest mail with a toon and an item, and a mail goes only to a toon of this realm the
-- addon has a record of, by the spelling of that record: a name typed wrong is no stranger's.
--
-- A toon of WoW Forever has two names, and a mail to the first alone is refused ("Please
-- enter a full character name"). The addon's records have the first. So the name a mail goes
-- to is the one the client itself lists among the account's characters for that first name
-- (C_AutoComplete, the list the game's own "To:" box offers), and a second name typed with
-- the command has to be one of those where the client lists any.
--
-- The calls are made from a job, which runs in an OnUpdate a second and a half after the
-- command: no click or key press is behind them. "direct" makes the first call in the
-- command's own handler instead, with the key press that sent it, for a client that refuses
-- the other.
--
-- One thing is recorded without a command: the buyback rows whenever a merchant's window
-- opens, beside what they held when one last closed, which says whether they last from one
-- merchant to the next and over a reload.
--
-- Stored under db.transfers; tools/test-results.lua prints it (transfers).

local _, T = ...

local KEEP_RUNS = 20
local KEEP_EVENTS = 40
local SETTLE = 1.5         -- seconds between the command and a job's first call
local SALE_TIMEOUT = 4     -- seconds a pile may take to leave its slot
local SEND_TIMEOUT = 8     -- seconds a mail may take to be answered
local CONFIRM_TIMEOUT = 60 -- seconds the game's question may stand open
local BUYBACK_READ = 14    -- rows asked for: two more than the window shows

local function Store()
    local store = T.db.transfers
    store.sells = store.sells or {}
    store.mails = store.mails or {}
    store.buyback = store.buyback or {}
    return store
end

local function ItemIDOf(link)
    return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
end

local function Coins(amount)
    return C_CurrencyInfo.GetCoinTextureString(math.max(0, amount or 0))
end

------------------------------------------------------------------------------------------
-- What comes while a call is waited for
------------------------------------------------------------------------------------------

-- The record that is being made. Every event below that comes meanwhile is kept with it, by
-- the milliseconds since its call, and the ones that answer the call are marked on it.
local watching

local MARKS = {
    ADDON_ACTION_FORBIDDEN = "forbidden",
    ADDON_ACTION_BLOCKED = "forbidden",
    MERCHANT_CONFIRM_TRADE_TIMER_REMOVAL = "confirm",
    SECURE_TRANSFER_CONFIRM_SEND_MAIL = "confirm",
    SECURE_TRANSFER_CANCEL = "cancelled",
    MAIL_SEND_SUCCESS = "sent",
    MAIL_FAILED = "failed",
}

local function OnWatched(event, ...)
    local record = watching
    if not record then
        return
    end
    local now = T.Milliseconds()
    local mark = MARKS[event]
    if mark and not record[mark] then
        record[mark] = math.floor(now - record.startedMs + 0.5)
    end
    if event == "UI_ERROR_MESSAGE" then
        local _, message = ...
        record.errorText = T.Plain(message)
    elseif event == "ADDON_ACTION_FORBIDDEN" or event == "ADDON_ACTION_BLOCKED" then
        local addon, name = ...
        record.forbiddenCall = ("%s: %s"):format(tostring(T.Plain(addon)), tostring(T.Plain(name)))
    end
    if #record.events < KEEP_EVENTS then
        local entry = { ms = math.floor(now - record.startedMs + 0.5), event = event }
        if select("#", ...) > 0 then
            entry.args = T.Plain({ ... }, 2)
        end
        record.events[#record.events + 1] = entry
    end
end

for _, event in ipairs({
    "ADDON_ACTION_FORBIDDEN", "ADDON_ACTION_BLOCKED", "UI_ERROR_MESSAGE", "UI_INFO_MESSAGE",
    "MERCHANT_CONFIRM_TRADE_TIMER_REMOVAL", "MERCHANT_UPDATE", "PLAYER_MONEY", "ITEM_LOCKED", "ITEM_UNLOCKED",
    "BAG_UPDATE_DELAYED", "MAIL_SEND_INFO_UPDATE", "MAIL_SEND_SUCCESS", "MAIL_FAILED",
    "MAIL_LOCK_SEND_ITEMS", "MAIL_UNLOCK_SEND_ITEMS", "SECURE_TRANSFER_CONFIRM_SEND_MAIL", "SECURE_TRANSFER_CANCEL",
}) do
    T.RegisterEvent(event, OnWatched)
end

local function Watch(record)
    record.events = {}
    record.startedMs = T.Milliseconds()
    watching = record
end

-- The stopwatch's own reading means nothing in the file.
local function Unwatch(record)
    if watching == record then
        watching = nil
    end
    record.startedMs = nil
end

-- A call that does not wait, so pcall may be around it. Its error is kept with the record.
local function Call(record, name, fn, ...)
    local ok, problem = pcall(fn, ...)
    if not ok then
        record.callErrors = record.callErrors or {}
        record.callErrors[#record.callErrors + 1] = name .. ": " .. tostring(problem)
    end
    return ok
end

------------------------------------------------------------------------------------------
-- The two windows
------------------------------------------------------------------------------------------

local merchantOpen, mailOpen = false, false
local merchantName -- of the window that is open or was last: the unit is gone once it closes

-- The buyback rows as the client has them now: rows[index] = "<item ID>:<count>", with what
-- each sells for and the items' names beside them. More rows are asked for than the window
-- shows, in case the client holds more.
local function ReadBuyback()
    local read = { count = GetNumBuybackItems() or 0, rows = {}, prices = {}, names = {} }
    for index = 1, BUYBACK_READ do
        local name, _, price, quantity = GetBuybackItemInfo(index)
        local link = GetBuybackItemLink(index)
        if name or link then
            local itemID = ItemIDOf(link) or 0
            read.rows[index] = ("%d:%d"):format(itemID, quantity or 0)
            read.prices[index] = price
            read.names[tostring(itemID)] = name
        end
    end
    return read
end

-- Pure: what left a list of rows and what is new in it, each with its place.
-- Returns { { row = "<item ID>:<count>", at = index, alike = how many rows were like it,
-- where more than one } ... } twice: gone and come.
function T.BuybackDifference(before, after)
    local function Counted(rows)
        local counts = {}
        for index = 1, BUYBACK_READ do
            if rows[index] then
                counts[rows[index]] = (counts[rows[index]] or 0) + 1
            end
        end
        return counts
    end
    local function Missing(from, counts)
        local left, found = {}, {}
        for index = 1, BUYBACK_READ do
            local row = from[index]
            if row then
                found[row] = (found[row] or 0) + 1
                if found[row] > (counts[row] or 0) then
                    left[#left + 1] = { row = row, at = index }
                end
            end
        end
        -- Of several rows that are alike the last counts as the one without a match, which is
        -- a guess: such an entry says how many were alike, and its place is then no finding.
        for _, entry in ipairs(left) do
            if found[entry.row] > 1 then
                entry.alike = found[entry.row]
            end
        end
        return left
    end
    return Missing(before, Counted(after)), Missing(after, Counted(before))
end

local function SameRows(a, b)
    for index = 1, BUYBACK_READ do
        if a[index] ~= b[index] then
            return false
        end
    end
    return true
end

local function NoteLastRows(read)
    Store().lastRows = { at = GetServerTime(), session = T.session and T.session.at, rows = read.rows,
        count = read.count, merchant = merchantName }
end

T.RegisterEvent("MERCHANT_SHOW", function()
    merchantOpen = true
    merchantName = T.Plain((UnitName("npc")))
    local store, read = Store(), ReadBuyback()
    local last = store.lastRows
    -- Nothing to tell where no rows were left behind and none are here.
    if last and (last.count > 0 or read.count > 0) then
        T.Push(store.buyback, {
            at = GetServerTime(),
            build = T.GetClient().build,
            toon = T.GetToon().key,
            merchant = merchantName,
            lastMerchant = last.merchant,
            count = read.count,
            lastCount = last.count,
            same = SameRows(read.rows, last.rows),
            seconds = GetServerTime() - last.at,
            sameSession = last.session == (T.session and T.session.at),
        }, KEEP_RUNS)
    end
end)

T.RegisterEvent("MERCHANT_CLOSED", function()
    if merchantOpen then
        NoteLastRows(ReadBuyback())
    end
    merchantOpen = false
end)

T.RegisterEvent("MAIL_SHOW", function() mailOpen = true end)
T.RegisterEvent("MAIL_CLOSED", function() mailOpen = false end)
-- On WoW Forever a mailbox closes with no MAIL_CLOSED (seen there): the interaction manager's
-- word of it, which the game's own mail window goes by in both clients, closes it as well.
T.RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(_, kind)
    if Enum.PlayerInteractionType and kind == Enum.PlayerInteractionType.MailInfo then
        mailOpen = false
    end
end)

------------------------------------------------------------------------------------------
-- The piles in the bags
------------------------------------------------------------------------------------------

-- Every filled bag slot: { bag, slot, link, itemID, count, price = what one sells for,
-- locked, bound, noValue }.
local function ReadPiles()
    local piles = {}
    for bag = Enum.BagIndex.Backpack, Enum.BagIndex.ReagentBag do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.hyperlink then
                piles[#piles + 1] = { bag = bag, slot = slot, link = info.hyperlink, itemID = info.itemID,
                    count = info.stackCount or 1, price = select(11, C_Item.GetItemInfo(info.hyperlink)) or 0,
                    locked = info.isLocked == true, bound = info.isBound == true, noValue = info.hasNoValue == true }
            end
        end
    end
    return piles
end

local function StillThere(pile)
    local info = C_Container.GetContainerItemInfo(pile.bag, pile.slot)
    return info ~= nil and info.hyperlink == pile.link and (info.stackCount or 1) == pile.count
end

local function Sellable(pile)
    return not pile.locked and not pile.noValue and pile.price > 0
end

-- The least first: the first pile sold is the one a sale too many would take out of the
-- buyback rows for good.
local function ByWorth(a, b)
    local worthA, worthB = a.price * a.count, b.price * b.count
    if worthA ~= worthB then
        return worthA < worthB
    elseif a.bag ~= b.bag then
        return a.bag < b.bag
    end
    return a.slot < b.slot
end

-- Inside a job: the piles the addon has the plain coin on (`sellable`, which leaves out an
-- auction price and a quest's item with the coin as its small mark), the least worth first.
local function CoinPiles()
    local feature = CaerdonWardrobe:GetFeature("Bags")
    local found, waiting = {}, 0
    for _, pile in ipairs(ReadPiles()) do
        if Sellable(pile) then
            local item = CaerdonItem:CreateFromBagAndSlot(pile.bag, pile.slot)
            local loaded = false
            item:ContinueOnItemLoad(function() loaded = true end)
            local isReady, status
            if T.WaitUntil(function() return loaded end, 5) then
                isReady, status = T.GetVerdict(item, feature, { bag = pile.bag, slot = pile.slot }, 6)
            end
            if not isReady then
                waiting = waiting + 1
            elseif status == "sellable" then
                found[#found + 1] = pile
            end
        end
    end
    table.sort(found, ByWorth)
    return found, waiting
end

-- The piles of some items, whatever the addon shows on them.
local function ItemPiles(itemIDs)
    local wanted, found = {}, {}
    for _, itemID in ipairs(itemIDs) do
        wanted[itemID] = true
    end
    for _, pile in ipairs(ReadPiles()) do
        if wanted[pile.itemID] and Sellable(pile) then
            found[#found + 1] = pile
        end
    end
    table.sort(found, ByWorth)
    return found
end

local function PrintPiles(piles, limit)
    for index = 1, math.min(#piles, limit or #piles) do
        local pile = piles[index]
        print(("  %d. %s x%d  %s  (bag %d, slot %d)"):format(index, pile.link, pile.count,
            Coins(pile.price * pile.count), pile.bag, pile.slot))
    end
    if limit and #piles > limit then
        print(("  ... and %d more"):format(#piles - limit))
    end
end

------------------------------------------------------------------------------------------
-- Selling
------------------------------------------------------------------------------------------

-- What a merchant's question about a piece is asked of: the lines of the slot's own tooltip.
local function SlotLines(pile)
    local lines = {}
    local data = C_TooltipInfo.GetBagItem(pile.bag, pile.slot)
    for index, line in ipairs(data and data.lines or {}) do
        lines[index] = { type = T.Plain(line.type), text = T.Plain(line.leftText) }
    end
    return lines
end

local function NewSale(index, pile)
    return { index = index, bag = pile.bag, slot = pile.slot, itemID = pile.itemID, count = pile.count,
        price = pile.price, moneyBefore = GetMoney(), rowsBefore = ReadBuyback() }
end

-- Inside a job: what became of a sale whose call has been made.
local function FinishSale(sale, pile)
    T.WaitUntil(function()
        return not StillThere(pile) or sale.confirm ~= nil or sale.forbidden ~= nil
    end, SALE_TIMEOUT)
    sale.ms = math.floor(T.Milliseconds() - sale.startedMs + 0.5)
    local left = not StillThere(pile)
    if left then
        -- The coins and the rows come a moment after the slot is empty.
        T.WaitUntil(function() return GetMoney() ~= sale.moneyBefore end, 1)
        T.Sleep(0.2)
    end
    Unwatch(sale)
    local before = sale.rowsBefore
    local after = ReadBuyback()
    sale.gained = GetMoney() - sale.moneyBefore
    sale.moneyBefore = nil
    sale.rowsBefore = nil
    sale.countBefore, sale.countAfter = before.count, after.count
    sale.rows = after.rows
    sale.gone, sale.come = T.BuybackDifference(before.rows, after.rows)
    if left then
        sale.result = "sold"
    elseif sale.confirm then
        sale.result = "confirm"
        sale.slotLines = SlotLines(pile)
    elseif sale.forbidden then
        sale.result = "refused"
    else
        sale.result = "nothing happened"
    end
    return after
end

local function Named(names, row)
    local itemID, count = row:match("^(%d+):(%d+)$")
    return ("%s x%s"):format(tostring(names[itemID] or ("item " .. tostring(itemID))), tostring(count))
end

local function TellSale(sale, names)
    if sale.result ~= "sold" then
        T.Print("sale %d: |cffff4040%s|r%s%s", sale.index, sale.result,
            sale.forbiddenCall and (" (" .. sale.forbiddenCall .. ")") or "",
            sale.errorText and (" - " .. tostring(sale.errorText)) or "")
        return
    end
    local parts = { ("sale %d: sold in %d ms, rows %d -> %d"):format(sale.index, sale.ms, sale.countBefore,
        sale.countAfter) }
    for _, entry in ipairs(sale.come) do
        parts[#parts + 1] = ("new at row %d"):format(entry.at)
    end
    for _, entry in ipairs(sale.gone) do
        if entry.alike then
            parts[#parts + 1] = ("|cffffd100gone: %s, one of %d rows alike|r"):format(Named(names, entry.row), entry.alike)
        else
            parts[#parts + 1] = ("|cffffd100gone from row %d: %s|r"):format(entry.at, Named(names, entry.row))
        end
    end
    T.Print(table.concat(parts, ", "))
end

-- Inside a job. piles: what to sell, in order. first: a sale whose call the command's
-- handler has made already (direct), for the first of the piles.
local function SellPiles(piles, how, first)
    local run = { at = GetServerTime(), build = T.GetClient().build, toon = T.GetToon().key, how = how,
        merchant = merchantName, asked = #piles, sales = {}, names = {} }
    T.Push(Store().sells, run, KEEP_RUNS)
    local last
    for index, pile in ipairs(piles) do
        run.names[tostring(pile.itemID)] = pile.link:match("%[(.-)%]")
        local sale
        if index == 1 and first then
            sale = first
        else
            if not merchantOpen then
                run.stopped = "the merchant's window closed"
                break
            elseif not StillThere(pile) then
                run.stopped = ("the pile in bag %d, slot %d is no longer the one listed"):format(pile.bag, pile.slot)
                break
            end
            sale = NewSale(index, pile)
            Watch(sale)
            -- At a merchant this sells. Anywhere else it would use the item, which is why the
            -- window is asked about on the line before and not once for the run.
            Call(sale, "UseContainerItem", C_Container.UseContainerItem, pile.bag, pile.slot)
        end
        run.sales[#run.sales + 1] = sale
        last = FinishSale(sale, pile)
        for itemID, name in pairs(last.names) do
            run.names[itemID] = run.names[itemID] or name
        end
        TellSale(sale, run.names)
        if sale.result ~= "sold" then
            run.stopped = "sale " .. index .. ": " .. sale.result
            if sale.result == "confirm" then
                T.Print("the game asks about that piece: answer it yourself (Cancel keeps the piece).")
            end
            break
        end
    end
    run.sold = 0
    for _, sale in ipairs(run.sales) do
        run.sold = run.sold + (sale.result == "sold" and 1 or 0)
    end
    if last then
        NoteLastRows(last)
    end
    T.Print("%d of %d sold (%s)%s. Buy back what you want to keep, then /reload to save the record.", run.sold,
        run.asked, how == "direct" and "the first with the command's key press behind it" or "no click behind any",
        run.stopped and ("; stopped: " .. run.stopped) or "")
end

local sellList -- the piles of the last listing, for "direct"

local function SellStatus()
    T.Start("sell: list", function()
        local piles, waiting = CoinPiles()
        sellList = piles
        local read = ReadBuyback()
        T.Print("%d piles with the plain coin, the least worth first%s; the merchant's window is %s, %d buyback rows.",
            #piles, waiting > 0 and (" (%d without a verdict yet)"):format(waiting) or "",
            merchantOpen and "open" or "not open", read.count)
        PrintPiles(piles, 20)
        print("  /cwtest sell <count> - sell that many of them, in this order")
        print("  /cwtest sell item <ID or link> ... [count] - sell the piles of those items instead, whatever they show")
        print("  /cwtest sell direct - sell the first one in the command's own handler (after a listing)")
    end)
end

function T.SellCommand(rest)
    rest = rest or ""
    if rest == "" then
        return SellStatus()
    end
    if not merchantOpen then
        T.Print("open a merchant's window first.")
        return
    elseif T.IsBusy() then
        T.Print("something else is running (%s); try again in a moment.", tostring(T.ActiveJob() or "queued"))
        return
    end

    local direct = rest == "direct" or rest:find("%sdirect$") ~= nil
    rest = rest:gsub("%s*direct$", "")
    local itemIDs, count
    local items = rest:match("^item%s+(.+)$")
    if items then
        itemIDs = {}
        for itemID in items:gmatch("item:(%d+)") do
            itemIDs[#itemIDs + 1] = tonumber(itemID)
        end
        local plain = items:gsub("|c.-|r", " ")
        local numbers = {}
        for number in plain:gmatch("%d+") do
            numbers[#numbers + 1] = tonumber(number)
        end
        if #itemIDs == 0 then
            -- Bare numbers: item IDs, and a last one of two digits or fewer is how many piles.
            if #numbers > 1 and numbers[#numbers] < 100 then
                count = table.remove(numbers)
            end
            itemIDs = numbers
        else
            count = numbers[#numbers]
        end
        if #itemIDs == 0 then
            T.Print("name the items: /cwtest sell item 2589, or with a link.")
            return
        end
    elseif rest ~= "" then
        count = tonumber(rest)
        if not count or count < 1 then
            T.Print("/cwtest sell alone lists what would be sold and how to say it.")
            return
        end
    end

    if direct then
        local piles = itemIDs and ItemPiles(itemIDs) or sellList or {}
        local pile = piles[1]
        if not pile or not StillThere(pile) then
            T.Print("nothing to sell: list the piles first with /cwtest sell, or name an item.")
            return
        end
        -- Here and nowhere else the call has the command's key press behind it.
        local sale = NewSale(1, pile)
        Watch(sale)
        Call(sale, "UseContainerItem", C_Container.UseContainerItem, pile.bag, pile.slot)
        T.Start("sell: direct", function()
            SellPiles({ pile }, "direct", sale)
        end)
        return
    end

    T.Start("sell", function()
        local piles = itemIDs and ItemPiles(itemIDs) or CoinPiles()
        while count and #piles > count do
            table.remove(piles)
        end
        if #piles == 0 then
            T.Print("nothing to sell: no pile of that kind in the bags.")
            return
        end
        T.Print("selling %d piles from a timer, hands off the keys:", #piles)
        PrintPiles(piles)
        -- Past any key press of the command's.
        T.Sleep(SETTLE)
        SellPiles(piles, "timer")
    end)
end

------------------------------------------------------------------------------------------
-- Mailing
------------------------------------------------------------------------------------------

-- A character's name in its parts: "Zzalt Farname", or "Zzalt-Farname" as a link has it.
local function SplitName(full)
    local first, second = full:match("^([^%s%-]+)[%s%-]+(.+)$")
    return first or full, second
end

-- The realm's toons of that first name by the addon's own records, not the one that is
-- played. A record is filed under both names where the toon has two and was played since
-- records are, under the first alone otherwise.
local function OwnToons(first)
    local wanted, found = string.lower(first), {}
    for _, toon in ipairs(CaerdonToons:GetToons()) do
        if not toon.isPlayer and string.lower((SplitName(toon.name))) == wanted then
            found[#found + 1] = toon
        end
    end
    return found
end

-- The one of them a command means: the toon of that second name, else the only one. Or nil
-- and what to say.
local function OwnToon(first, second)
    local found = OwnToons(first)
    if #found == 0 then
        return nil, ("%s is no toon of this realm the addon has a record of: log it in once with the addon, then try again. /cwtest mail lists the ones it has.")
            :format(first)
    end
    local legacy, names = nil, {}
    for _, toon in ipairs(found) do
        local _, toonSecond = SplitName(toon.name)
        names[#names + 1] = toon.name
        if not toonSecond then
            legacy = toon
        elseif second and second ~= "" and string.lower(toonSecond) == string.lower(second) then
            return toon
        end
    end
    if #found == 1 then
        return found[1]
    elseif second and second ~= "" and legacy then
        -- Its record is from before both names were kept.
        return legacy
    end
    return nil, ("the addon has records of several toons called %s: %s. Say which: /cwtest mail %s <second name> <item>.")
        :format(first, table.concat(names, ", "), first)
end

-- The characters of the account that the client lists for a first name, as it names them.
local function AccountCharacters(first)
    local found = {}
    local ok, results = pcall(C_AutoComplete.GetAutoCompleteResults, first, 20, #first, true,
        Enum.AutoCompleteEntryFlag.AccountCharacter, 0)
    for _, result in ipairs(ok and type(results) == "table" and results or {}) do
        local name = T.Plain(result.name)
        if type(name) == "string" and string.lower((SplitName(name))) == string.lower(first) then
            found[#found + 1] = name
        end
    end
    return found
end

-- Whether toons have a second name here: the played one has.
local function HasSecondNames()
    local _, second = UnitName("player")
    return type(second) == "string" and second ~= ""
end

-- What the client says of names, for the record: of the toon that is played by each of the
-- functions that name it, and of every toon the addon has a record of by the account's list.
local function NoteNames()
    local store = Store()
    store.names = store.names or {}
    local record = { at = GetServerTime(), build = T.GetClient().build,
        unitName = T.Plain({ UnitName("player") }), unmodified = T.Plain({ UnitNameUnmodified("player") }),
        fullName = T.Plain({ UnitFullName("player") }), realmName = T.Plain(GetRealmName()),
        regionalUnique = RegionalUniqueNamesEnabled() == true, account = {} }
    record.toonKey = T.Plain({ CaerdonAPI:GetToonKey() })
    for _, toon in ipairs(CaerdonToons:GetToons()) do
        record.account[toon.name] = AccountCharacters((SplitName(toon.name)))
    end
    store.names[T.GetToon().key] = record
    return record
end

-- The name a mail to a toon of record goes to, and how it was come by: "client" (the
-- account's list has it), "typed" (the list has nothing for the toon, the second name is as
-- typed), "record" (the name the addon's record is filed under: both names, or the one name
-- toons have here). Or nil and what to say.
local function Recipient(toon, second)
    local first, kept = SplitName(toon.name)
    local listed = AccountCharacters(first)
    -- A record filed under both names says the second.
    if (not second or second == "") and kept then
        for _, name in ipairs(listed) do
            local _, listedSecond = SplitName(name)
            if listedSecond and string.lower(listedSecond) == string.lower(kept) then
                return name, "client"
            end
        end
        if #listed > 0 then
            return nil, ("the addon's record is of %s, and the client lists no character of this account by that name; it has %s.")
                :format(toon.name, table.concat(listed, ", "))
        end
        return toon.name, "record"
    end
    if second and second ~= "" then
        local typed = first .. " " .. second
        if #listed == 0 then
            return typed, "typed"
        end
        for _, name in ipairs(listed) do
            local _, listedSecond = SplitName(name)
            if listedSecond and string.lower(listedSecond) == string.lower(second) then
                return name, "client"
            end
        end
        return nil, ("the client lists no character of this account as %s; it has %s."):format(typed,
            table.concat(listed, ", "))
    end
    if #listed == 1 then
        return listed[1], "client"
    elseif #listed > 1 then
        return nil, ("the client lists several characters of this account for %s: %s. Say which: /cwtest mail %s <second name> <item>.")
            :format(first, table.concat(listed, ", "), first)
    elseif HasSecondNames() then
        return nil, ("toons have a second name here and the client lists none of this account for %s. Give it: /cwtest mail %s <second name> <item>.")
            :format(first, first)
    end
    return toon.name, "record"
end

local function AttachedSlots()
    local slots = {}
    for index = 1, ATTACHMENTS_MAX_SEND do
        if HasSendMailItem(index) then
            slots[#slots + 1] = index
        end
    end
    return slots
end

local function SentBefore(target)
    local ever, thisSession = 0, 0
    for _, record in ipairs(Store().mails) do
        if record.target == target and record.result == "sent" then
            ever = ever + 1
            if record.session == (T.session and T.session.at) then
                thisSession = thisSession + 1
            end
        end
    end
    return ever, thisSession
end

-- target: the name the mail goes to; nameBy: how it was come by (Recipient).
local function NewMail(toon, target, nameBy, pile, how)
    local ever, thisSession = SentBefore(target)
    return { at = GetServerTime(), session = T.session and T.session.at, build = T.GetClient().build,
        toon = T.GetToon().key, how = how, target = target, nameBy = nameBy, targetFirst = (SplitName(toon.name)),
        targetRecord = toon.name,
        targetRecords = toon.saved,
        friend = C_FriendList.GetFriendInfo(target) ~= nil, inGuild = IsInGuild() == true,
        sentBefore = ever, sentBeforeThisSession = thisSession,
        itemID = pile.itemID, name = pile.link:match("%[(.-)%]"), count = pile.count,
        sendTabShown = SendMailFrame ~= nil and SendMailFrame:IsVisible() == true, steps = {} }
end

-- The three calls of a mail with one pile. wait(predicate, seconds) waits between them, or
-- is nil where they are made in one go. Returns the step that did not take, or nil.
local function MailCalls(record, pile, wait)
    Call(record, "PickupContainerItem", C_Container.PickupContainerItem, pile.bag, pile.slot)
    if wait then
        wait(function() return CursorHasItem() or record.forbidden ~= nil end, 1)
    end
    record.steps.pickup = CursorHasItem() == true
    if not record.steps.pickup then
        return "pickup"
    end
    Call(record, "ClickSendMailItemButton", ClickSendMailItemButton, 1)
    if wait then
        wait(function() return HasSendMailItem(1) or record.forbidden ~= nil end, 2)
    end
    record.steps.attach = HasSendMailItem(1) == true
    if not record.steps.attach then
        return "attach"
    end
    record.postage = GetSendMailPrice()
    Call(record, "SendMail", SendMail, record.target, record.name or "Caerdon tests", "")
    record.steps.send = true
end

-- Inside a job: what became of a mail whose calls have been made. failedStep: the call that
-- did not take.
local function FinishMail(record, failedStep)
    local function Answered()
        return record.sent ~= nil or record.failed ~= nil
    end
    if failedStep then
        record.result = (record.forbidden and "refused at " or "nothing happened at ") .. failedStep
    else
        T.WaitUntil(function() return Answered() or record.confirm ~= nil or record.forbidden ~= nil end, SEND_TIMEOUT)
        if record.confirm and not Answered() then
            T.Print("|cffffd100the game asks to confirm the mail as one to a stranger.|r Accept it or decline it; waiting a minute for the answer.")
            T.WaitUntil(Answered, CONFIRM_TIMEOUT)
            record.answeredMs = math.floor(T.Milliseconds() - record.startedMs + 0.5)
        end
        if record.sent then
            record.result = record.confirm and "sent after the confirmation" or "sent"
        elseif record.failed then
            record.result = "failed"
        elseif record.confirm then
            record.result = "confirmation declined or not answered"
        elseif record.forbidden then
            record.result = "refused at send"
        else
            record.result = "nothing happened at send"
        end
    end
    Unwatch(record)
    -- A pile left on the cursor or on the unsent mail goes back to its slot, unless the game
    -- still has its question open: taking the pile from under that is not this probe's to do.
    if CursorHasItem() then
        ClearCursor()
        record.cursorCleared = true
    end
    if not record.sent and HasSendMailItem(1) then
        if record.confirm then
            record.leftAttached = true
        else
            Call(record, "ClickSendMailItemButton", ClickSendMailItemButton, 1, true)
            record.detached = true
        end
    end
    if record.result == "sent after the confirmation" then
        -- "sent" is what counts a mail as one sent before; how it went is kept beside it.
        record.result, record.confirmed = "sent", true
    end
    local good = record.result == "sent"
    T.Print("mail to %s: %s%s|r%s%s%s", record.target, good and "|cff40ff40" or "|cffff4040", record.result,
        record.confirmed and " (after the game's confirmation)" or (good and " with no confirmation" or ""),
        record.forbiddenCall and (" (" .. record.forbiddenCall .. ")") or "",
        record.errorText and (" - " .. tostring(record.errorText)) or "")
    if record.leftAttached then
        T.Print("the pile is still on the unsent mail: /cwtest mail clear takes it back once the game's question is gone.")
    end
    T.Print("/reload saves the record.")
end

local function MailStatus()
    local record = NoteNames()
    local names = {}
    for _, toon in ipairs(CaerdonToons:GetToons()) do
        if not toon.isPlayer then
            local listed = record.account[toon.name] or {}
            names[#names + 1] = ("%s (%s)"):format(toon.name,
                #listed > 0 and ("the client: " .. table.concat(listed, ", ")) or "the client lists none of this account")
        end
    end
    T.Print("the mailbox is %s; toons of this realm the addon has a record of: %s.", mailOpen and "open" or "not open",
        #names > 0 and table.concat(names, "; ") or "none")
    print("  /cwtest mail <toon> [second name] <item ID or link> - send the first unbound pile of that item to that toon, from a timer")
    print("  /cwtest mail <toon> [second name] <item ID or link> direct - the same in the command's own handler")
    print("  /cwtest mail clear - take back what is attached to the unsent mail")
end

function T.MailCommand(rest)
    rest = rest or ""
    if rest == "" then
        return MailStatus()
    end
    if not mailOpen then
        T.Print("open a mailbox first.")
        return
    end
    if rest == "clear" then
        local slots = AttachedSlots()
        for _, index in ipairs(slots) do
            pcall(ClickSendMailItemButton, index, true)
        end
        T.Print("%d taken back from the unsent mail.", #slots)
        return
    end
    if T.IsBusy() then
        T.Print("something else is running (%s); try again in a moment.", tostring(T.ActiveJob() or "queued"))
        return
    end

    local direct = rest:find("%sdirect$") ~= nil
    rest = rest:gsub("%s*direct$", "")
    -- The names first, then the item: a link, or a number at the end.
    local who, what
    local linkAt = rest:find("|c", 1, true) or rest:find("|H", 1, true)
    if linkAt then
        who, what = rest:sub(1, linkAt - 1), rest:sub(linkAt)
    else
        who, what = rest:match("^(.-)%s+(%d+)$")
    end
    local itemID = what and (ItemIDOf(what) or tonumber(what))
    local name, second = (who or ""):match("^%s*(%S+)%s*(%S*)%s*$")
    if name and second == "" and name:find("-", 1, true) then
        name, second = SplitName(name)
    end
    if not name or not itemID then
        T.Print("say who and what: /cwtest mail <toon> [second name] <item ID or link>.")
        return
    end
    local toon, problem = OwnToon(name, second)
    if not toon then
        T.Print(problem)
        return
    end
    if #AttachedSlots() > 0 or CursorHasItem() then
        T.Print("something is attached to the unsent mail or on the cursor: send or clear that first.")
        return
    end
    local pile
    for _, candidate in ipairs(ReadPiles()) do
        if candidate.itemID == itemID and not candidate.locked and not candidate.bound then
            pile = candidate
            break
        end
    end
    if not pile then
        T.Print("no unbound pile of item %d in the bags.", itemID)
        return
    end
    NoteNames()
    local target, nameBy = Recipient(toon, second)
    if not target then
        T.Print(nameBy)
        return
    end

    if direct then
        -- Here the three calls have the command's key press behind them.
        local record = NewMail(toon, target, nameBy, pile, "direct")
        T.Push(Store().mails, record, KEEP_RUNS)
        Watch(record)
        local failedStep = MailCalls(record, pile, nil)
        T.Start("mail: direct", function()
            FinishMail(record, failedStep)
        end)
        return
    end

    T.Print("sending %s x%d to %s (%s) from a timer, hands off the keys...", pile.link, pile.count, target,
        nameBy == "client" and "as the client names it" or nameBy == "typed" and "the second name as you typed it"
        or "by the addon's record")
    T.Start("mail", function()
        -- Past any key press of the command's.
        T.Sleep(SETTLE)
        if not mailOpen then
            T.Print("the mailbox closed; nothing was sent.")
            return
        elseif not StillThere(pile) or #AttachedSlots() > 0 or CursorHasItem() then
            T.Print("the bags or the unsent mail changed meanwhile; nothing was sent.")
            return
        end
        local record = NewMail(toon, target, nameBy, pile, "timer")
        T.Push(Store().mails, record, KEEP_RUNS)
        Watch(record)
        FinishMail(record, MailCalls(record, pile, T.WaitUntil))
    end)
end
