-- The mail list: what the toon carries that has the mail icon, and its mailing to the toons it
-- is for.
--
-- At a mailbox the piles in the carried bags are judged, each by its own verdict
-- (CaerdonItemMixin:GetMailInfo), and the ones to send are listed by the toon each goes to,
-- with the rule that made each one to send (the verdict's spareRule). A click mails them
-- (author decisions):
--
--   Only the mail icon. "send" as the copy in its slot shows it: not a copy that is something
--   else where it lies (to open, to read), not a verdict that is not made yet.
--
--   A rule picks one toon for the whole pile, the first of those the rule names
--   (CaerdonItemMixin:GetMailCandidates, which has them in the order the tooltip's rows have).
--   The player can give a pile to another of them on its row; that holds while the mailbox is
--   open. Of something a toon learns once (a recipe, a book, a rune) each toon that lacks one
--   gets one pile, and a pile beyond those is left off the list.
--
--   Only to a toon the game itself names among the account's characters, by the name it lists
--   (on WoW Forever a toon has two names, and the first alone is refused). Where the game
--   lists none of that first name, to a toon the addon has seen played lately (the ledger's
--   stamp): a toon that was deleted or renamed stays in the saved data until it is forgotten,
--   and its name may be a stranger's by now. Any other toon's piles are listed and not sent.
--
--   A recipient is stopped at its first failure, until the mailbox is opened again: a toon
--   that cannot receive mail refuses every mail the same way.
--
-- The mailing itself is the game's own way, a step at a time (seen on WoW Forever from a
-- timer, with no click behind a call and the Send tab not shown; a mail of several piles is
-- read in Blizzard's code and not seen): a pile is picked up, put into the unsent mail's next
-- slot, and with twelve in it or the toon's last pile the mail is sent
-- (ATTACHMENTS_MAX_SEND), one mail after another, each waited for until the game says it
-- went or did not. A mail begins only while the unsent mail is empty and nothing is on the
-- pointer, and each pile is judged again right before it is picked up. Only while a mailbox
-- is open, which is asked at every step.
--
-- A mailbox is open from MAIL_SHOW or the interaction manager's word of a mailbox, whichever
-- comes first, and closed by MAIL_CLOSED or the interaction manager's, whichever comes first:
-- on WoW Forever a mailbox closes with no MAIL_CLOSED at all (seen), and the game's own mail
-- window goes by the interaction manager in both clients.
--
-- Where the game asks before it sends (a recipient it takes for a stranger), the mail is
-- left alone until the player has answered.
--
-- Where the player switched it on, the piles are mailed as the mailbox opens, with no click
-- (author decisions): what a click on "Send all" would send, by the first list of the visit
-- that waits for no verdict, once a visit, of the piles that lay in the bags as the mailbox
-- opened (one taken out of the inbox is listed and waits for a click), and only to a toon
-- the game itself lists among
-- the account's characters: a toon mailed by its record waits for its button. A toon such a
-- mail failed for gets no automatic mail again while the game runs. And only where the
-- postage of all of it is a small share of what the toon carries (AUTO_SHARE): a toon with
-- little money keeps it, and its list waits for a click. What went stays listed for the
-- visit, under its toon, after a click's mails too: a mail cannot be taken back.
--
-- Nothing is drawn here: the window is CaerdonMailWindow.lua, which listens (OnChanged).

local ADDON_NAME, NS = ...
local L = NS.L

CaerdonMailList = {}

local VERDICT_TIMEOUT = 3  -- seconds a pile's verdict may take where it is asked again before it is sent
local VERDICT_RETRY = 0.1  -- seconds between two looks at a pile whose verdict is waited for
local RETRY_EVERY = 0.5    -- seconds between two looks while verdicts are waited for
local PICKUP_TIMEOUT = 1   -- seconds a pile may take to be on the pointer
local ATTACH_TIMEOUT = 2   -- seconds a pile may take to be in the unsent mail
local SEND_TIMEOUT = 8     -- seconds the game may take to say what came of a mail
local BUSY_TIMEOUT = 10    -- seconds a mail waits for a mail command of the game's under way
local ERROR_GRACE = 1.5    -- seconds after the game said something during a send with no word of the mail
local CONFIRM_TIMEOUT = 60 -- seconds the game's question about a recipient is waited on
local CLEAR_TIMEOUT = 2    -- seconds the unsent mail may take to be empty again
local SEEN_DAYS = 30       -- a toon played within these days was seen lately
local AUTO_WAIT = 5        -- seconds an automatic mailing waits for the verdicts of a visit's first list
local AUTO_SHARE = 0.05    -- the share of the toon's money an automatic mailing's postage may come to
local POSTAGE_FLOOR = 30   -- copper a pile, where the game names less for a mail with nothing in it
local SUBJECT_LENGTH = 64  -- what a mail's subject holds

-- Why a copy is not on the list, in words for the export.
local WHY = {
    waiting = "its verdict is not made yet",
    status = "it has not the mail icon",
    gone = "no item lies in that slot",
    locked = "its slot is locked: the game is moving it",
    noToon = "its rule names no toon to send it to",
    spare = "every toon that wants one gets another pile of it",
}

-- Why a toon's piles are listed and not sent, in words for the export.
local BLOCKED = {
    notListed = "the game lists characters of this account by that first name, and this toon is not among them",
    ambiguous = "its record has one name, and the game lists several characters of this account by it",
    incomplete = "its record has one name, toons have two here, and the game lists none of this account by it",
    unseen = "the game lists no character of this account by that name, and the addon has not seen the toon played lately",
    self = "it is the toon that is played",
}

-- The rules that send a thing a toon learns once: one pile a toon.
local ONE_A_TOON = { recipeForToon = true, taughtForToon = true }

local mailOpen = false
-- The mailboxes opened this session: what a window closed during one visit goes by.
local visit = 0
-- The visit during which the player closed the list.
local dismissedVisit = nil
-- Whether a window shows the list (CaerdonMailWindow): then it is made though it does not
-- open by itself.
local watched = false
local dirty = false
local nextLook = 0
-- groups: the toons with their piles, by name: { toon, recipient (the name a mail goes to),
--   how ("client" or "record"), blocked (a key of BLOCKED where there is no such name),
--   stopped ({ reason, text } once a mail to it failed during this visit), rows, mails }
-- rows: every pile of the groups, in their order; left: piles with the mail icon that are not
-- on the list ({ bag, slot, itemID, why }); waiting: piles whose verdict is not made;
-- sendable: the piles a click on "Send all" would send, to `toons` toons.
local list = { groups = {}, rows = {}, left = {}, waiting = 0, sendable = 0, toons = 0 }
-- The mails that are being sent (see Begin).
local run = nil
-- What came of the last run of this visit.
local lastResult = nil
local listeners = {}
-- The toon the player gave a pile to, while the mailbox is open: [slot key] = { itemID, count, toon }.
local choices = {}
-- The toons a mail failed for during this visit: [toon] = { reason, text }.
local stopped = {}
-- The names found for this visit's toons: [toon] = { name, how }.
local recipients = {}
-- The piles that went during this visit: [toon] = { recipient, rows }, a row with what the
-- list had of the pile.
local sent = {}
-- When the mailbox of this visit opened, and the visit whose automatic mailing is behind it:
-- done, or not to be.
local visitAt = 0
local autoVisit = nil
-- The toons an automatic mail failed for: none again while the game runs. [toon] = why.
local autoFailed = {}
-- This visit's automatic mailing did not begin for its postage: { piles, postage, money }.
-- Gone once mails are begun by a click, and with the mailbox.
local held = nil
-- The piles the carried bags held as this visit's mailbox opened: [slot key] = { itemID,
-- count, link }. An automatic mailing takes only these: what reaches the bags during the
-- visit (out of the inbox) waits for a click.
local opening = {}
-- What came of the automatic mailing of the last few mailboxes, for the export (see
-- NoteAutomatic); `autoRecord` is this visit's.
local autoRecords = {}
local autoRecord = nil
-- For the export.
local history = { builds = 0, runs = 0, mails = 0, piles = 0, postage = 0, failed = 0, skipped = 0, automatic = 0,
    held = 0 }
-- What was heard of mailboxes opening and closing and of the window, the last few with their
-- time, for the export: the list comes and goes by these.
local heard = {}

local function Note(what)
    heard[#heard + 1] = { at = GetTime(), what = what }
    if #heard > 16 then
        table.remove(heard, 1)
    end
end

-- Each mailing's steps and what the game said of mail meanwhile, for the export: the last few
-- mailings, whichever mailbox they were at. A mailing that ends with no word from the game
-- (a timeout) says nothing of why by its end alone. { began, visit, sinceOpen, automatic,
-- reason, steps = { { at, what, count, lastAt } }, dropped }; a step the same as the one
-- before it is counted on that one.
local MAX_TRACES, MAX_STEPS = 4, 60
local traces = {}

local function Step(what, ...)
    local trace = run and run.trace
    if not trace then
        return
    end
    if select("#", ...) > 0 then
        what = string.format(what, ...)
    end
    local now = GetTime()
    local steps = trace.steps
    local last = steps[#steps]
    if last and last.what == what then
        last.count, last.lastAt = last.count + 1, now
    elseif #steps >= MAX_STEPS then
        trace.dropped = trace.dropped + 1
    else
        steps[#steps + 1] = { at = now, what = what, count = 1, lastAt = now }
    end
end

-- Whether the game has a mail command of the toon's under way (C_Mail.IsCommandPending; the
-- game's own "open all" waits for it to be done before the next one), as words.
local function PendingText()
    if not (C_Mail and C_Mail.IsCommandPending) then
        return "the game cannot be asked for a mail command under way"
    end
    return C_Mail.IsCommandPending() and "a mail command under way" or "no mail command under way"
end

-- Whether the game itself has the toon at a mailbox: true or false, nil where it cannot be
-- asked.
local function GameAtMailbox()
    local kind = Enum.PlayerInteractionType and Enum.PlayerInteractionType.MailInfo
    if C_PlayerInteractionManager and C_PlayerInteractionManager.IsInteractingWithNpcOfType and kind ~= nil then
        local word = C_PlayerInteractionManager.IsInteractingWithNpcOfType(kind)
        if word ~= nil then
            return word == true
        end
    end
    return nil
end

local function LastBag()
    return NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
end

-- How many piles a mail takes.
local function MaxAttachments()
    local size = ATTACHMENTS_MAX_SEND
    return type(size) == "number" and size >= 1 and math.floor(size) or 12
end

local function SlotKey(bag, slot)
    return bag * 1000 + slot
end

local function Tell()
    for _, listener in ipairs(listeners) do
        listener()
    end
end

-- Calls listener whenever the list, the progress of the mails or the mailbox changed.
function CaerdonMailList:OnChanged(listener)
    listeners[#listeners + 1] = listener
end

-- Whether the list opens by itself at a mailbox: the player's switch, on unless it was
-- switched off. Where the icon is shown is no part of it: the list goes by the verdict, which
-- an item has whether or not its window draws the mail icon.
function CaerdonMailList:IsEnabled()
    if type(CaerdonWardrobeConfig) ~= "table" then
        return false
    end
    local mail = CaerdonWardrobeConfig.Mail
    return not (type(mail) == "table" and mail.ShowMailList == false)
end

-- Whether the piles are mailed by themselves at a mailbox: the player's switch, off unless it
-- was switched on.
function CaerdonMailList:IsAutomatic()
    local mail = type(CaerdonWardrobeConfig) == "table" and CaerdonWardrobeConfig.Mail or nil
    return type(mail) == "table" and mail.AutoSend == true
end

-- Whether a bag is one the toon carries: the backpack, the bag slots, the reagent bag.
function CaerdonMailList:IsCarried(bag)
    return type(bag) == "number" and bag >= 0 and bag <= LastBag()
end

function CaerdonMailList:GetReasonText(why)
    return why and WHY[why] or nil
end

function CaerdonMailList:GetBlockedText(blocked)
    return blocked and BLOCKED[blocked] or nil
end

-- What the list makes of the copy in a carried bag's slot, from its verdict (GetCaerdonStatus'
-- first values, as the copy in its slot has them):
--   { listed (it is one to send from here), why (a key of WHY where it is not), waitsFor (what
--     an unmade verdict waits for), status, rule (the verdict's spareRule), count,
--     candidates (the toons the rule names, the one it goes to first: { { toon, fact } ... }) }
-- Asked through CaerdonItemMixin:GetMailInfo, which knows the copy. Which of the toons a pile
-- goes to, and whether it is left off for the piles before it, is the list's to say
-- (GetCopyState).
function CaerdonMailList:JudgeCopy(item, bag, slot, isReady, status, bindingResult)
    local info = { listed = false, bag = bag, slot = slot }
    if not isReady then
        info.why, info.waitsFor = "waiting", status
        return info
    end
    info.status = status
    info.rule = type(bindingResult) == "table" and bindingResult.spareRule or nil
    if status ~= "send" then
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
    info.candidates = item:GetMailCandidates(info.rule, bindingResult)
    if slotInfo.isLocked then
        info.why = "locked"
    elseif #info.candidates == 0 then
        info.why = "noToon"
    else
        info.listed = true
    end
    return info
end

------------------------------------------------------------------------------------------
-- The name a mail goes to
------------------------------------------------------------------------------------------

-- A character's name in its parts: "Zzalt Farname", or "Zzalt-Farname" as a link has it; on a
-- client of one name the second part is a realm.
local function SplitName(full)
    local first, second = full:match("^([^%s%-]+)[%s%-]+(.+)$")
    return first or full, second
end

-- Whether toons have a second name here: the played one has.
local function HasSecondNames()
    local _, second = UnitName("player")
    return type(second) == "string" and second ~= ""
end

-- The characters of the account that the client lists for a first name, as it names them.
local function AccountCharacters(first)
    local found = {}
    local flag = Enum.AutoCompleteEntryFlag and Enum.AutoCompleteEntryFlag.AccountCharacter
    if not (flag and C_AutoComplete and C_AutoComplete.GetAutoCompleteResults) then
        return found
    end
    local ok, results = pcall(C_AutoComplete.GetAutoCompleteResults, first, 20, #first, true, flag, 0)
    local wanted = first:lower()
    for _, result in ipairs(ok and type(results) == "table" and results or {}) do
        local name = type(result) == "table" and result.name or nil
        if name ~= nil and not issecretvalue(name) and type(name) == "string" and SplitName(name):lower() == wanted then
            found[#found + 1] = name
        end
    end
    return found
end

-- A realm's name as it is compared: without its spaces and dashes, in lower case.
local function PlainRealm(name)
    return type(name) == "string" and name:gsub("[%s%-']", ""):lower() or nil
end

-- The name a mail to a toon of the realm's records goes to, and how it was come by: "client"
-- (the account's list has it) or "record" (the list has nothing of that first name, and the
-- toon was seen lately). Or nil and a key of BLOCKED.
local function ResolveRecipient(toon)
    if toon == CaerdonAPI:GetToonKey() then
        return nil, "self"
    end
    local first, second = CaerdonAPI:SplitToonKey(toon)
    local listed = AccountCharacters(first)
    if HasSecondNames() then
        if second then
            for _, name in ipairs(listed) do
                local _, listedSecond = SplitName(name)
                if listedSecond and listedSecond:lower() == second:lower() then
                    return name, "client"
                end
            end
            if #listed > 0 then
                return nil, "notListed"
            end
        elseif #listed == 1 then
            -- A record from before both names were kept, and one character it can be.
            return listed[1], "client"
        elseif #listed > 1 then
            return nil, "ambiguous"
        else
            return nil, "incomplete"
        end
    else
        local ownRealm = PlainRealm(GetNormalizedRealmName and GetNormalizedRealmName() or nil)
        for _, name in ipairs(listed) do
            local _, realm = SplitName(name)
            if realm == nil or (ownRealm ~= nil and PlainRealm(realm) == ownRealm) then
                return name, "client"
            end
        end
        if #listed > 0 then
            return nil, "notListed"
        end
    end
    local seenAt = CaerdonLedger:GetSeenAt(toon)
    if seenAt and time() - seenAt < SEEN_DAYS * 24 * 60 * 60 then
        return toon, "record"
    end
    return nil, "unseen"
end

-- The same, kept for the visit once the game's list had the name: a toon that has none, or
-- only the name of its records, is asked about again with every list, since the game's list
-- may have it a moment later.
local function Recipient(toon)
    local found = recipients[toon]
    if found then
        return found.name, found.how
    end
    local name, how = ResolveRecipient(toon)
    if name and how == "client" then
        recipients[toon] = { name = name, how = how }
    end
    return name, how
end

------------------------------------------------------------------------------------------
-- The list
------------------------------------------------------------------------------------------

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

local function HasCandidate(candidates, toon)
    for _, candidate in ipairs(candidates or {}) do
        if candidate.toon == toon then
            return true
        end
    end
    return false
end

-- Which toon each pile goes to. The player's choice for a pile first, while the pile lies
-- there as it did and the rule still names that toon; then the first toon the rule names. Of
-- a thing learned once a toon gets one pile: a later pile goes to the next toon that has
-- none, and is left off where every one has.
local function Assign(piles)
    local given = {}
    local function Give(pile, toon, chosen)
        if ONE_A_TOON[pile.rule] then
            given[pile.itemID] = given[pile.itemID] or {}
            if given[pile.itemID][toon] then
                return false
            end
            given[pile.itemID][toon] = true
        end
        pile.toon, pile.chosen = toon, chosen
        return true
    end
    for _, pile in ipairs(piles) do
        local choice = choices[SlotKey(pile.bag, pile.slot)]
        if choice and choice.itemID == pile.itemID and choice.count == pile.count and
            HasCandidate(pile.candidates, choice.toon) then
            Give(pile, choice.toon, true)
        end
    end
    local rows, left = {}, {}
    for _, pile in ipairs(piles) do
        if not pile.toon then
            for _, candidate in ipairs(pile.candidates) do
                if Give(pile, candidate.toon, false) then
                    break
                end
            end
        end
        if pile.toon then
            rows[#rows + 1] = pile
        else
            left[#left + 1] = { bag = pile.bag, slot = pile.slot, itemID = pile.itemID, why = "spare" }
        end
    end
    return rows, left
end

local function ByName(left, right)
    if left.name ~= right.name then
        return left.name < right.name
    elseif left.bag ~= right.bag then
        return left.bag < right.bag
    end
    return left.slot < right.slot
end

-- Makes the list from what the carried bags hold now. A method, so that the counters can time
-- it (CaerdonCounters.lua, Attach).
function CaerdonMailList:BuildMailList()
    history.builds = history.builds + 1
    dirty = false
    nextLook = GetTime() + RETRY_EVERY
    local piles, waiting, lying = {}, 0, {}
    local feature = CaerdonWardrobe and CaerdonWardrobe.GetFeature and CaerdonWardrobe:GetFeature("Bags") or nil
    for bag = 0, LastBag() do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local itemID = C_Container.GetContainerItemID(bag, slot)
            if itemID then
                lying[SlotKey(bag, slot)] = itemID
                local item = LoadedItem(bag, slot, MarkDirty)
                local info = item and item:GetMailInfo(feature, { bag = bag, slot = slot })
                if not info or info.why == "waiting" then
                    waiting = waiting + 1
                elseif info.listed then
                    local slotInfo = C_Container.GetContainerItemInfo(bag, slot)
                    piles[#piles + 1] = {
                        bag = bag, slot = slot, itemID = itemID,
                        link = item:GetItemLink(),
                        name = item:GetItemName() or tostring(itemID),
                        icon = slotInfo and slotInfo.iconFileID or
                            (C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemID)) or nil,
                        quality = slotInfo and slotInfo.quality or nil,
                        -- A row is a toon and a number; the number is the pile's.
                        count = info.count, number = info.count,
                        rule = info.rule, ruleText = CaerdonItem:GetSpareRuleText(info.rule),
                        -- The player's own rule for the item, which a row marks with the pin.
                        byRule = info.rule == "itemRuleMail",
                        candidates = info.candidates,
                    }
                end
            end
        end
    end
    -- A choice for a pile that lies there no more is no choice for the next one that does.
    for key, choice in pairs(choices) do
        if lying[key] ~= choice.itemID then
            choices[key] = nil
        end
    end

    local rows, left = Assign(piles)
    local groups, byToon = {}, {}
    for _, row in ipairs(rows) do
        local group = byToon[row.toon]
        if not group then
            local name, how = Recipient(row.toon)
            group = { toon = row.toon, rows = {}, stopped = stopped[row.toon] }
            if name then
                group.recipient, group.how = name, how
            else
                group.blocked = how
            end
            byToon[row.toon] = group
            groups[#groups + 1] = group
        end
        group.rows[#group.rows + 1] = row
    end
    table.sort(groups, function(a, b) return a.toon < b.toon end)
    local ordered, sendable, toons = {}, 0, 0
    for _, group in ipairs(groups) do
        table.sort(group.rows, ByName)
        group.mails = math.ceil(#group.rows / MaxAttachments())
        group.sendable = group.recipient ~= nil and not group.stopped
        if group.sendable then
            sendable = sendable + #group.rows
            toons = toons + 1
        end
        for _, row in ipairs(group.rows) do
            ordered[#ordered + 1] = row
        end
    end
    list = { groups = groups, rows = ordered, left = left, waiting = waiting, sendable = sendable, toons = toons }
    return list
end

-- Whether anybody wants the list made: a window shows it, or it is to open by itself and the
-- player has not closed it during this visit.
local function Wanted()
    return watched or (CaerdonMailList:IsEnabled() and dismissedVisit ~= visit) or
        (CaerdonMailList:IsAutomatic() and autoVisit ~= visit)
end

-- The switch for the automatic mailing, set from the list's window. Switched on during a
-- visit it holds from the next mailbox on: the list on screen is mailed by its buttons.
function CaerdonMailList:SetAutomatic(on)
    if type(CaerdonWardrobeConfig) ~= "table" then
        return
    end
    if type(CaerdonWardrobeConfig.Mail) ~= "table" then
        CaerdonWardrobeConfig.Mail = {}
    end
    CaerdonWardrobeConfig.Mail.AutoSend = on and true or false
    if on and mailOpen then
        autoVisit = visit
    end
    Tell()
end

-- Whether an automatic mailing leaves a toon out: a mail of one failed for it since the game
-- began.
function CaerdonMailList:HasAutomaticFailed(toon)
    return autoFailed[toon] ~= nil
end

-- A full refresh has thrown every verdict away (CaerdonWardrobe:RefreshItems): the list is
-- made again, a frame later and only at a mailbox.
function CaerdonMailList:InvalidateCaches()
    dirty = true
end

-- A window shows the list, or no longer does.
function CaerdonMailList:SetWatched(shown)
    shown = shown and true or false
    if watched ~= shown then
        watched = shown
        Note(shown and "a window shows the list" or "no window shows the list")
        if shown then
            dirty = true
        end
    end
end

-- The player closed the list: it does not come back by itself before the next mailbox.
function CaerdonMailList:Dismiss()
    dismissedVisit = visit
    Note(string.format("the window was closed with mailbox %d open: it stays away until the next", visit))
end

-- The list as it stands, for a window:
--   { open (a mailbox is), visit, enabled, opensItself (it is to be on screen: enabled, not
--     closed by the player during this visit, with a row), groups, rows, waiting, sendable,
--     toons, sending ({ toon, sent, total, mails } while mails are sent), last (the last
--     run's result), automatic (the switch), sent (what went during this visit, by toon and
--     by name: { toon, recipient, rows }), sentPiles, held ({ piles, postage, money, share }
--     where this visit's automatic mailing did not begin for its postage) }
-- While mails are sent the groups hold the piles that are still to go.
function CaerdonMailList:GetState()
    local state = {
        open = mailOpen, visit = visit, enabled = self:IsEnabled(),
        groups = list.groups, rows = list.rows, waiting = list.waiting,
        sendable = list.sendable, toons = list.toons, last = lastResult,
        automatic = self:IsAutomatic(), sent = {}, sentPiles = 0, held = held,
    }
    for toon, went in pairs(sent) do
        state.sent[#state.sent + 1] = { toon = toon, recipient = went.recipient, rows = went.rows }
        state.sentPiles = state.sentPiles + #went.rows
    end
    table.sort(state.sent, function(a, b) return a.toon < b.toon end)
    if run then
        local groups, rows = {}, {}
        for _, group in ipairs(list.groups) do
            local left = {}
            for _, row in ipairs(group.rows) do
                if not row.done then
                    left[#left + 1] = row
                    rows[#rows + 1] = row
                end
            end
            if #left > 0 then
                groups[#groups + 1] = { toon = group.toon, recipient = group.recipient, how = group.how,
                    blocked = group.blocked, stopped = stopped[group.toon], rows = left,
                    mails = math.ceil(#left / MaxAttachments()), sendable = group.sendable and not stopped[group.toon] }
            end
        end
        state.groups, state.rows = groups, rows
        local current = run.queue[run.at]
        state.sending = { toon = current and current.toon or nil, sent = run.sent, total = run.total, mails = run.mails }
    end
    state.opensItself = state.open and state.enabled and dismissedVisit ~= visit and #state.rows > 0
    return state
end

-- Makes the list now, for one who asks for it by hand at a mailbox. Returns the state.
function CaerdonMailList:Look()
    if mailOpen and not run then
        self:BuildMailList()
    end
    return self:GetState()
end

-- What the list as it stands makes of the pile in a slot, for the export: nil where it is
-- not on it and was not left off it, else
--   { toon, recipient, how, blocked, stopped, chosen } or { left = a key of WHY }
function CaerdonMailList:GetCopyState(bag, slot)
    for _, group in ipairs(list.groups) do
        for _, row in ipairs(group.rows) do
            if row.bag == bag and row.slot == slot then
                return { toon = group.toon, recipient = group.recipient, how = group.how, blocked = group.blocked,
                    stopped = group.stopped, chosen = row.chosen == true }
            end
        end
    end
    for _, pile in ipairs(list.left) do
        if pile.bag == bag and pile.slot == slot then
            return { left = pile.why }
        end
    end
    return nil
end

-- The player gives a pile to another of the toons its rule names: for as long as the mailbox
-- is open and the pile lies there. Returns whether that is a toon it can go to.
function CaerdonMailList:SetToon(row, toon)
    if run or not mailOpen or type(row) ~= "table" or not HasCandidate(row.candidates, toon) then
        return false
    end
    choices[SlotKey(row.bag, row.slot)] = { itemID = row.itemID, count = row.count, toon = toon }
    self:BuildMailList()
    Tell()
    return true
end

------------------------------------------------------------------------------------------
-- The mailing
------------------------------------------------------------------------------------------

-- Whether the pile a row was made of still lies in its slot as it was.
local function SameCopy(row)
    local info = C_Container.GetContainerItemInfo(row.bag, row.slot)
    if not info or info.itemID ~= row.itemID or (tonumber(info.stackCount) or 1) ~= row.count then
        return false
    end
    return type(info.hyperlink) ~= "string" or type(row.link) ~= "string" or info.hyperlink == row.link
end

-- Whether the unsent mail holds a pile.
local function AnyAttached()
    for index = 1, MaxAttachments() do
        if HasSendMailItem(index) then
            return true
        end
    end
    return false
end

local function FirstFreeSlot()
    for index = 1, MaxAttachments() do
        if not HasSendMailItem(index) then
            return index
        end
    end
    return nil
end

-- A mail's subject: its first pile, and how many more.
local function Subject(rows)
    local first = rows[1]
    local name = tostring(first.name)
    local one = first.count > 1 and string.format("%s (%d)", name, first.count) or name
    local subject = #rows > 1 and string.format(L["%s and %d more"], name, #rows - 1) or one
    if #subject > SUBJECT_LENGTH then
        subject = #name <= SUBJECT_LENGTH and name or "Caerdon Wardrobe"
    end
    return subject
end

local driver = CreateFrame("Frame")
-- The mailbox is closed, by whichever word of it came (below, with the events).
local MailboxClosed

local function Finish(reason, row)
    driver:UnregisterEvent("UI_ERROR_MESSAGE")
    Step("ended: %s%s", reason, AnyAttached() and "; piles left in the unsent mail" or "")
    run.trace.reason = reason
    lastResult = { reason = reason, sent = run.sent, mails = run.mails, skipped = run.skipped, postage = run.postage,
        asked = run.total, failed = run.failed, name = row and row.name or nil, text = run.endText,
        skippedText = run.skippedText, leftAttached = AnyAttached(), automatic = run.automatic == true }
    run = nil
    -- The list as the bags are now, and once more a frame later: what plans piles may not
    -- have heard of the last mail yet.
    if mailOpen then
        CaerdonMailList:BuildMailList()
    end
    dirty = true
    Tell()
end

-- Takes this code's piles back out of the unsent mail, and waits for it to be empty.
local function Clear(now)
    Step("this code's piles taken back out of the unsent mail")
    for _, row in ipairs(run.attached) do
        if row.mailSlot and HasSendMailItem(row.mailSlot) then
            ClickSendMailItemButton(row.mailSlot, true)
        end
    end
    run.attached = {}
    run.state, run.clearAt = "clearing", now
end

-- The run ends: with nothing of it left in the unsent mail, where that can be had.
local function End(reason, row, now)
    if #run.attached > 0 then
        run.ending = run.ending or { reason = reason, row = row }
        Clear(now)
    else
        Finish(reason, row)
    end
end

-- A pile that is not sent after all: it changed, its verdict did, or the game did not take it.
local function Skip(row, text)
    Step("%s x%d left out%s", tostring(row.name), row.count or 1, text and (": " .. text) or "")
    row.done = true
    run.skipped = run.skipped + 1
    history.skipped = history.skipped + 1
    run.skippedText = text or run.skippedText
    run.waitingSince = nil
    Tell()
end

-- The mail to the toon whose turn it is did not go: no more is sent to it during this visit.
local function ToonFailed(reason, text, now)
    local group = run.queue[run.at]
    Step("the mail to %s did not go: %s%s", group.toon, reason, text and (" (" .. text .. ")") or "")
    local entry = { reason = reason, text = text }
    stopped[group.toon] = entry
    if run.automatic then
        autoFailed[group.toon] = reason
    end
    run.failed[#run.failed + 1] = { toon = group.toon, reason = reason, text = text }
    history.failed = history.failed + 1
    run.at = run.at + 1
    run.confirm = nil
    Clear(now)
    Tell()
end

-- The mail went: its piles are sent.
local function MailSent()
    local group = run.queue[run.at]
    Step("the mail to %s went", group.toon)
    local went = sent[group.toon]
    if not went then
        went = { recipient = group.recipient, rows = {} }
        sent[group.toon] = went
    end
    for _, row in ipairs(run.attached) do
        row.done, row.sent = true, true
        went.rows[#went.rows + 1] = { sent = true, toon = group.toon, itemID = row.itemID, link = row.link,
            name = row.name, icon = row.icon, quality = row.quality, count = row.count, number = row.number,
            rule = row.rule, ruleText = row.ruleText, byRule = row.byRule, automatic = run.automatic == true }
    end
    run.sent = run.sent + #run.attached
    run.mails = run.mails + 1
    run.postage = run.postage + (run.price or 0)
    history.piles = history.piles + #run.attached
    history.mails = history.mails + 1
    history.postage = history.postage + (run.price or 0)
    run.attached = {}
    run.confirm = nil
    run.state, run.beginAt = "begin", nil
    Tell()
end

-- One step of the mails that are being sent.
local function SendOn(now)
    if not mailOpen then
        return Finish("closed")
    elseif GameAtMailbox() == false then
        -- No event said so: the game does, and nothing is picked up or sent past it.
        return MailboxClosed("asked at a step of the mailing: the game is at no mailbox")
    end
    if run.forbidden then
        return Finish("refused", run.current)
    end
    -- The game asks about a pile that was put into the mail (one that can still be refunded):
    -- the answer is the player's, and so is the mail from there on.
    if run.asked then
        return Finish("asked", run.current)
    end
    local state = run.state

    if state == "sending" then
        if run.answer == "sent" then
            return MailSent()
        elseif run.answer == "failed" then
            return ToonFailed("failed", run.errorText, now)
        elseif run.answer == "cancelled" then
            return ToonFailed("cancelled", nil, now)
        elseif run.confirm then
            -- The game asks whether to send to this recipient: the mail is left alone.
            Step("the game asks about the recipient: left alone")
            if now - run.confirm >= CONFIRM_TIMEOUT then
                if run.automatic then
                    autoFailed[run.queue[run.at].toon] = "confirm"
                end
                return Finish("confirm")
            end
        elseif run.errorAt and now - run.errorAt >= ERROR_GRACE then
            -- The game said something and neither that the mail went nor that it failed: it
            -- did not take the mail (a name it does not accept).
            return ToonFailed("said", run.errorText, now)
        elseif now - run.sentAt >= SEND_TIMEOUT then
            -- No word at all: nothing more is sent before the player has looked.
            Step("no word of the mail for %d s: %s; %s", SEND_TIMEOUT, PendingText(),
                AnyAttached() and "piles still in the unsent mail" or "the unsent mail empty")
            local group = run.queue[run.at]
            stopped[group.toon] = { reason = "timeout" }
            if run.automatic then
                autoFailed[group.toon] = "timeout"
            end
            run.failed[#run.failed + 1] = { toon = group.toon, reason = "timeout" }
            history.failed = history.failed + 1
            return End("timeout", nil, now)
        end
        Step("waiting for word of the mail: %s", PendingText())
        return
    end

    if state == "clearing" then
        local empty = not AnyAttached()
        if empty or now - run.clearAt >= CLEAR_TIMEOUT then
            if run.ending then
                return Finish(run.ending.reason, run.ending.row)
            elseif not empty then
                return Finish("attached")
            end
            run.state, run.beginAt = "begin", nil
        end
        return
    end

    if state == "pickup" then
        if CursorHasItem() then
            Step("on the pointer: into mail slot %d", run.current.mailSlot)
            run.state, run.stepAt = "attach", now
            run.calling = true
            ClickSendMailItemButton(run.current.mailSlot)
            run.calling = nil
        elseif now - run.stepAt >= PICKUP_TIMEOUT then
            Skip(run.current, run.errorText)
            run.state = "fill"
        end
        return
    end

    if state == "attach" then
        local row = run.current
        if HasSendMailItem(row.mailSlot) then
            Step("in the unsent mail")
            run.attached[#run.attached + 1] = row
            run.state = "fill"
        elseif now - run.stepAt >= ATTACH_TIMEOUT then
            -- The game did not take it into the mail: back from the pointer to its slot.
            if CursorHasItem() then
                ClearCursor()
            end
            row.mailSlot = nil
            Skip(row, run.errorText)
            run.state = "fill"
        end
        return
    end

    -- From here on something new begins: not after the player's stop, and not in combat.
    if run.stop then
        return End("stopped", nil, now)
    elseif InCombatLockdown and InCombatLockdown() then
        return End("combat", nil, now)
    end

    local group = run.queue[run.at]
    if state == "begin" then
        if not group then
            return Finish("done")
        elseif group.index > #group.rows then
            run.at = run.at + 1
            return
        end
        -- A mail begins with the unsent mail empty: the one before may still be leaving it.
        if AnyAttached() then
            Step("waiting for the unsent mail to be empty")
            run.beginAt = run.beginAt or now
            if now - run.beginAt >= CLEAR_TIMEOUT then
                return Finish("attached")
            end
            return
        end
        run.attached = {}
        run.state, run.beginAt = "fill", nil
        Tell()
        return
    end

    -- "fill": the toon's next pile into the mail, or the mail on its way.
    local row = group.rows[group.index]
    if not row or #run.attached >= MaxAttachments() then
        if #run.attached == 0 then
            run.state = "begin"
            return
        end
        -- The game takes one mail command at a time and drops a mail sent while another is
        -- under way, with no word of it (the inbox a mailbox opens with, seen in the WoW
        -- Forever client): the mail waits for it, as the game's own "open all" does.
        if C_Mail and C_Mail.IsCommandPending and C_Mail.IsCommandPending() then
            run.busySince = run.busySince or now
            if now - run.busySince >= BUSY_TIMEOUT then
                return End("busy", nil, now)
            end
            Step("waiting for the mail command under way")
            return
        end
        run.busySince = nil
        local price = tonumber(GetSendMailPrice()) or 0
        if (tonumber(GetMoney()) or 0) < price then
            return End("money", nil, now)
        end
        run.price = price
        run.state, run.sentAt = "sending", now
        run.answer, run.errorAt, run.errorText, run.confirm = nil, nil, nil, nil
        Step("SendMail to %s: %d piles, postage %dc; %s", tostring(group.recipient), #run.attached, price, PendingText())
        run.calling = true
        SendMail(group.recipient, Subject(run.attached), "")
        run.calling = nil
        Tell()
        return
    end
    if now < (run.nextAt or 0) then
        return
    end
    if not SameCopy(row) then
        group.index = group.index + 1
        return Skip(row)
    end
    -- Judged again right before it is picked up: the player may have kept it or moved it since
    -- the list was made, and a mail that went changes what the next toon still lacks.
    local item = LoadedItem(row.bag, row.slot)
    local info = item and item:GetMailInfo(CaerdonWardrobe:GetFeature("Bags"), { bag = row.bag, slot = row.slot })
    if not info or info.why == "waiting" then
        Step("waiting for the verdict of %s x%d", tostring(row.name), row.count or 1)
        run.waitingSince = run.waitingSince or now
        if now - run.waitingSince >= VERDICT_TIMEOUT then
            group.index = group.index + 1
            return Skip(row)
        end
        run.nextAt = now + VERDICT_RETRY
        return
    elseif not info.listed or not HasCandidate(info.candidates, group.toon) then
        group.index = group.index + 1
        return Skip(row)
    elseif GetCursorInfo() ~= nil then
        -- Something is on the pointer: what is done with it there is not this code's to do.
        return End("cursor", row, now)
    end
    local mailSlot = FirstFreeSlot()
    if not mailSlot then
        return End("attached", row, now)
    end
    run.waitingSince = nil
    group.index = group.index + 1
    row.mailSlot = mailSlot
    run.current = row
    run.state, run.stepAt, run.errorText = "pickup", now, nil
    Step("%s x%d picked up from bag %d slot %d, for mail slot %d", tostring(row.name), row.count or 1, row.bag, row.slot,
        mailSlot)
    run.calling = true
    C_Container.PickupContainerItem(row.bag, row.slot)
    run.calling = nil
end

-- What the carried bags hold now, slot by slot.
local function ReadCarried()
    local piles = {}
    for bag = 0, LastBag() do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID then
                piles[SlotKey(bag, slot)] = { itemID = info.itemID, count = tonumber(info.stackCount) or 1,
                    link = info.hyperlink }
            end
        end
    end
    return piles
end

-- Whether a row's pile lay in its slot as the mailbox opened, as it does now: not one taken
-- out of the inbox since, nor a pile that grew by one.
local function LayAtOpening(row)
    local was = opening[SlotKey(row.bag, row.slot)]
    if not was or was.itemID ~= row.itemID or was.count ~= row.count then
        return false
    end
    return type(was.link) ~= "string" or type(row.link) ~= "string" or was.link == row.link
end

-- Whether an automatic mailing takes a toon's piles: one the game lists among the account's
-- characters, that no automatic mail failed for since the game began.
local function AutomaticTakes(group)
    return group.sendable and #group.rows > 0 and group.how == "client" and not autoFailed[group.toon]
end

-- The piles of a toon that an automatic mailing takes: those that lay in the bags as the
-- mailbox opened.
local function AutomaticRows(group)
    local rows = {}
    if AutomaticTakes(group) then
        for _, row in ipairs(group.rows) do
            if LayAtOpening(row) then
                rows[#rows + 1] = row
            end
        end
    end
    return rows
end

-- What mailing the piles an automatic mailing would take costs, and how many they are: the
-- game's price for a mail of one pile, which is what it names while the unsent mail is
-- empty, a pile. Nothing where the unsent mail holds something: no mailing begins then.
local function AutomaticPostage()
    if AnyAttached() then
        return 0, 0
    end
    local piles = 0
    for _, group in ipairs(list.groups) do
        piles = piles + #AutomaticRows(group)
    end
    return piles * math.max(tonumber(GetSendMailPrice()) or 0, POSTAGE_FLOOR), piles
end

-- What came of this visit's automatic mailing, for the export: when, how (`outcome`: began,
-- held, late, or why Send did not begin), and the list it went by, toon by toon (how the
-- name was come by, how many piles it had and how many the mailing took; `arrived`, the
-- piles left to a click for reaching the bags after the mailbox opened). `later` is the
-- first list after it with piles it would have taken and had not seen, which says that
-- verdicts or names came after it had looked.
local function NoteAutomatic(now, outcome)
    local record = { visit = visit, at = now - visitAt, outcome = outcome, waiting = list.waiting,
        rows = #list.rows, taken = 0, arrived = 0, groups = {}, seen = {} }
    for _, group in ipairs(list.groups) do
        local rows = AutomaticRows(group)
        for _, row in ipairs(rows) do
            record.seen[SlotKey(row.bag, row.slot)] = true
        end
        local taken = #rows
        local arrived = AutomaticTakes(group) and #group.rows - taken or 0
        record.taken, record.arrived = record.taken + taken, record.arrived + arrived
        record.groups[#record.groups + 1] = { toon = group.toon, how = group.how, blocked = group.blocked,
            stopped = group.stopped and group.stopped.reason or nil, failed = autoFailed[group.toon],
            rows = #group.rows, taken = taken, arrived = arrived }
    end
    autoRecord = record
    autoRecords[#autoRecords + 1] = record
    if #autoRecords > 6 then
        table.remove(autoRecords, 1)
    end
end

-- Whether a list made after this visit's automatic mailing has piles it would have taken
-- that it had not seen.
local function WatchAfterAutomatic(now)
    local record = autoRecord
    if not record or record.visit ~= visit or record.later then
        return
    end
    local piles = 0
    for _, group in ipairs(list.groups) do
        for _, row in ipairs(AutomaticRows(group)) do
            if not record.seen[SlotKey(row.bag, row.slot)] then
                piles = piles + 1
            end
        end
    end
    if piles > 0 then
        record.later = { at = now - visitAt, piles = piles }
    end
end

-- The automatic mailing of this visit: by the first list that waits for no verdict, once. A
-- list whose verdicts do not come is left to the buttons, and so is one that could not begin
-- (in combat, something on the pointer or in the unsent mail) or whose postage is more than
-- a small share of the toon's money.
local function TryAutomatic(now)
    if autoVisit == visit or not CaerdonMailList:IsAutomatic() then
        return
    elseif now - visitAt >= AUTO_WAIT then
        -- Too long after the mailbox opened to be what the player expects of opening it.
        autoVisit = visit
        NoteAutomatic(now, "late")
        return
    elseif list.waiting > 0 then
        return
    end
    autoVisit = visit
    local postage, piles = AutomaticPostage()
    local money = tonumber(GetMoney()) or 0
    if piles > 0 and postage > money * AUTO_SHARE then
        held = { piles = piles, postage = postage, money = money, share = AUTO_SHARE }
        history.held = history.held + 1
        NoteAutomatic(now, "held")
        Tell()
        return
    end
    NoteAutomatic(now, "began")
    local began, why = CaerdonMailList:Send(nil, true)
    if began then
        history.automatic = history.automatic + 1
    else
        autoRecord.outcome = why
    end
end

local function OnUpdate()
    local now = GetTime()
    if run then
        SendOn(now)
        return
    end
    if mailOpen and Wanted() and (dirty or (list.waiting > 0 and now >= nextLook)) then
        CaerdonMailList:BuildMailList()
        Tell()
        if autoVisit == visit then
            WatchAfterAutomatic(now)
        end
        TryAutomatic(now)
    end
end

-- Sends the piles of the list: to one toon, or with no toon named to every one a mail can go
-- to. Returns whether it began, and why not: "sending", "noMailbox", "combat", "cursor",
-- "attached" (the unsent mail holds something), "nothing". An automatic mailing goes only to
-- the toons the game lists among the account's characters, and to none a mail of one failed
-- for since the game began, and takes only the piles that lay in the bags as the mailbox
-- opened.
function CaerdonMailList:Send(toon, automatic)
    if run then
        return false, "sending"
    elseif not mailOpen then
        return false, "noMailbox"
    elseif GameAtMailbox() == false then
        MailboxClosed("asked before a mailing: the game is at no mailbox")
        return false, "noMailbox"
    elseif InCombatLockdown and InCombatLockdown() then
        return false, "combat"
    elseif GetCursorInfo() ~= nil then
        return false, "cursor"
    elseif AnyAttached() then
        return false, "attached"
    end
    local queue, total = {}, 0
    for _, group in ipairs(list.groups) do
        if (toon == nil or group.toon == toon) and group.sendable and #group.rows > 0 then
            local rows = {}
            if automatic then
                rows = AutomaticRows(group)
            else
                for index, row in ipairs(group.rows) do
                    rows[index] = row
                end
            end
            if #rows > 0 then
                queue[#queue + 1] = { toon = group.toon, recipient = group.recipient, rows = rows, index = 1 }
                total = total + #rows
            end
        end
    end
    if #queue == 0 then
        return false, "nothing"
    end
    local now = GetTime()
    run = { queue = queue, at = 1, state = "begin", total = total, sent = 0, mails = 0, skipped = 0, postage = 0,
        failed = {}, attached = {}, automatic = automatic == true,
        trace = { began = now, visit = visit, sinceOpen = now - visitAt, automatic = automatic == true, steps = {}, dropped = 0 } }
    traces[#traces + 1] = run.trace
    if #traces > MAX_TRACES then
        table.remove(traces, 1)
    end
    Step("began %s: %d piles for %d toons; %s", automatic and "by itself" or "by a click", total, #queue, PendingText())
    lastResult = nil
    held = nil
    history.runs = history.runs + 1
    pcall(driver.RegisterEvent, driver, "UI_ERROR_MESSAGE")
    Tell()
    return true
end

-- Ends the mailing after the mail that is under way.
function CaerdonMailList:Stop()
    if run then
        run.stop = true
    end
end

function CaerdonMailList:IsSending()
    return run ~= nil
end

-- The mailings' records for the export, with their times from now and from each one's start.
local function CopyTraces(now)
    local copies = {}
    for index, trace in ipairs(traces) do
        local steps = {}
        for stepIndex, step in ipairs(trace.steps) do
            steps[stepIndex] = { at = step.at - trace.began, what = step.what, count = step.count, over = step.lastAt - step.at }
        end
        copies[index] = { ago = now - trace.began, visit = trace.visit, sinceOpen = trace.sinceOpen, automatic = trace.automatic,
            reason = trace.reason, steps = steps, dropped = trace.dropped }
    end
    return copies
end

-- For the Debug Frame export: the module's state.
function CaerdonMailList:GetDebugState()
    local blocked, stoppedToons, arrived = 0, 0, 0
    for _, group in ipairs(list.groups) do
        for _, row in ipairs(group.rows) do
            if not LayAtOpening(row) then
                arrived = arrived + 1
            end
        end
        if group.blocked then
            blocked = blocked + 1
        end
        if group.stopped then
            stoppedToons = stoppedToons + 1
        end
    end
    -- Whether the game itself has the toon at a mailbox, beside what the events said.
    local interacting = GameAtMailbox()
    local now, events = GetTime(), {}
    for index, entry in ipairs(heard) do
        events[index] = { ago = now - entry.at, what = entry.what }
    end
    return {
        interacting = interacting, heard = events, wanted = Wanted(),
        looking = driver:GetScript("OnUpdate") ~= nil,
        open = mailOpen, enabled = self:IsEnabled(), watched = watched,
        dismissed = dismissedVisit ~= nil and dismissedVisit == visit, visit = visit,
        rows = #list.rows, groups = #list.groups, waiting = list.waiting, left = #list.left,
        sendable = list.sendable, toons = list.toons, blocked = blocked, stopped = stoppedToons,
        attachments = MaxAttachments(), sending = run ~= nil, state = run and run.state or nil,
        builds = history.builds, runs = history.runs, mails = history.mails, piles = history.piles,
        postage = history.postage, failed = history.failed, skipped = history.skipped,
        last = lastResult, seenDays = SEEN_DAYS, traces = CopyTraces(now),
        automatic = self:IsAutomatic(), automaticDone = autoVisit ~= nil and autoVisit == visit,
        automaticRuns = history.automatic, automaticFailed = autoFailed, sentToons = sent,
        held = held, heldBack = history.held, automaticShare = AUTO_SHARE,
        automaticRecords = autoRecords, automaticWait = AUTO_WAIT, arrived = arrived,
    }
end

local EVENTS = {}

-- A mailbox is open: by the word of it that came first.
local function MailboxOpened(by)
    if mailOpen then
        Note(by .. ", not counted: a mailbox was open already")
        return
    end
    mailOpen = true
    visit = visit + 1
    visitAt = GetTime()
    Note(string.format("%s: mailbox %d", by, visit))
    lastResult = nil
    held = nil
    autoRecord = nil
    opening = ReadCarried()
    wipe(sent)
    wipe(stopped)
    wipe(recipients)
    wipe(choices)
    dirty = true
    driver:SetScript("OnUpdate", OnUpdate)
    Tell()
end

MailboxClosed = function(by)
    if not mailOpen then
        Note(by .. ", not counted: none was open")
        return
    end
    mailOpen = false
    Note(string.format("%s: mailbox %d closed", by, visit))
    if run then
        -- A pile of this code's on the pointer goes back to its slot; what is in the unsent
        -- mail the game gives back as the mailbox closes.
        if (run.state == "pickup" or run.state == "attach") and CursorHasItem() then
            ClearCursor()
        end
        Finish("closed")
    end
    list = { groups = {}, rows = {}, left = {}, waiting = 0, sendable = 0, toons = 0 }
    dirty = false
    driver:SetScript("OnUpdate", nil)
    Tell()
end

function EVENTS.BAG_UPDATE_DELAYED()
    dirty = true
end

-- Heard for a mailing's record alone (TRACED, below).
local function OnlyNoted() end
EVENTS.MAIL_SUCCESS = OnlyNoted
EVENTS.MAIL_SEND_INFO_UPDATE = OnlyNoted
EVENTS.MAIL_INBOX_UPDATE = OnlyNoted
EVENTS.MAIL_UNLOCK_SEND_ITEMS = OnlyNoted

function EVENTS.MAIL_SEND_SUCCESS()
    if run and run.state == "sending" then
        run.answer = "sent"
    end
end

function EVENTS.MAIL_FAILED()
    if run and run.state == "sending" then
        run.answer = run.answer or "failed"
    end
end

-- What the game says while a mail is made is of that mail: why a pile was not taken, why a
-- recipient was not. Heard only while mails are sent.
function EVENTS.UI_ERROR_MESSAGE(_, message)
    if not run or message == nil or issecretvalue(message) or type(message) ~= "string" then
        return
    end
    run.errorText = message
    if run.state == "sending" and not run.errorAt then
        run.errorAt = GetTime()
    end
end

-- The game asks before it sends to this recipient.
function EVENTS.SECURE_TRANSFER_CONFIRM_SEND_MAIL()
    if run and run.state == "sending" then
        run.confirm = GetTime()
    end
end

function EVENTS.SECURE_TRANSFER_CANCEL()
    if run and run.state == "sending" and run.confirm then
        run.answer = run.answer or "cancelled"
    end
end

-- The game asks about a pile in the unsent mail (CONFIRM_MAIL_ITEM_UNREFUNDABLE).
function EVENTS.MAIL_LOCK_SEND_ITEMS()
    if run then
        run.asked = true
    end
end

function EVENTS.MAIL_SHOW()
    MailboxOpened("MAIL_SHOW")
end

function EVENTS.MAIL_CLOSED()
    MailboxClosed("MAIL_CLOSED")
end

-- What the game's own mail window opens and closes by, in both clients. On WoW Forever it is
-- the only word of a mailbox closing.
function EVENTS.PLAYER_INTERACTION_MANAGER_FRAME_SHOW(kind)
    if Enum.PlayerInteractionType and kind == Enum.PlayerInteractionType.MailInfo then
        MailboxOpened("the game's own word")
    end
end

function EVENTS.PLAYER_INTERACTION_MANAGER_FRAME_HIDE(kind)
    if Enum.PlayerInteractionType and kind == Enum.PlayerInteractionType.MailInfo then
        MailboxClosed("the game's own word")
    end
end

-- The client refused a call of this addon's.
local function OnRefused(addon)
    if run and addon == ADDON_NAME then
        run.forbidden = true
    end
end
EVENTS.ADDON_ACTION_FORBIDDEN = OnRefused
EVENTS.ADDON_ACTION_BLOCKED = OnRefused

-- What the game says of mail while a mailing runs, for its record (Step).
local TRACED = { MAIL_SEND_SUCCESS = true, MAIL_FAILED = true, MAIL_SUCCESS = true, MAIL_SEND_INFO_UPDATE = true,
    MAIL_INBOX_UPDATE = true, UI_ERROR_MESSAGE = true, SECURE_TRANSFER_CONFIRM_SEND_MAIL = true,
    SECURE_TRANSFER_CANCEL = true, MAIL_LOCK_SEND_ITEMS = true, MAIL_UNLOCK_SEND_ITEMS = true,
    ADDON_ACTION_FORBIDDEN = true, ADDON_ACTION_BLOCKED = true }

driver:SetScript("OnEvent", function(_, event, ...)
    if run and TRACED[event] then
        local said = {}
        for index = 1, math.min(select("#", ...), 2) do
            local value = (select(index, ...))
            said[index] = (issecretvalue(value) and "(secret)") or tostring(value)
        end
        Step("heard %s%s", event, #said > 0 and (" " .. table.concat(said, ", ")) or "")
    end
    local handler = EVENTS[event]
    if handler then
        handler(...)
    end
end)
for event in pairs(EVENTS) do
    if event ~= "UI_ERROR_MESSAGE" then
        pcall(driver.RegisterEvent, driver, event)
    end
end
