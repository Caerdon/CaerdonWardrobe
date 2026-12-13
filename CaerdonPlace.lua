local ADDON_NAME, NS = ...

-- Where the toon stands (NS.Place): at a vendor, at the auction house, at a mailbox.
--
-- Each of the three is where one icon is acted on: the coin is sold at a vendor, the gavel is
-- listed at the auction house, the envelope is mailed at a mailbox. Everywhere else those are
-- the small, still marks beside a star; while the toon stands at the place they are what it
-- came for, and the drawing gives them the size and the alpha a star has
-- (SetItemButtonStatus in CaerdonWardrobe.lua asks IsFor), on every button that shows one:
-- the bags, and a list of the bags' items in the place's own window. They move there as
-- well, as a star does elsewhere, and on the toon's own items nothing else does (IsOpen):
-- what is looked at with the bags alone (a look to learn, something to open) is not what
-- the toon is at the place for. What the place offers moves as ever.
--
-- No part of a verdict: an item's status is what it was and nothing is judged again. A place
-- that opens or closes has the buttons that show its icon, and those of the toon's own items
-- whose icon moves, asked for again as they were last asked for
-- (CaerdonWardrobe:AskAgainShowing), which draws them from the verdicts in hand, and no other
-- button.
--
-- A place is open by the first word of it and closed by the first word of that: its window's
-- own event, and the interaction manager's with the place's kind. Both are heard because one
-- client leaves one out (a mailbox on WoW Forever closes with no MAIL_CLOSED), and a word of
-- what is so already changes nothing.

local Place = {}
NS.Place = Place

-- name: for the export. kind: Enum.PlayerInteractionType's name of it.
local PLACES = {
    { key = "vendor", name = "a vendor", kind = "Merchant", shown = "MERCHANT_SHOW", closed = "MERCHANT_CLOSED",
        statuses = { sellable = true } },
    { key = "auction", name = "the auction house", kind = "Auctioneer", shown = "AUCTION_HOUSE_SHOW",
        closed = "AUCTION_HOUSE_CLOSED", statuses = { auction = true, auctionGoods = true } },
    { key = "mailbox", name = "a mailbox", kind = "MailInfo", shown = "MAIL_SHOW", closed = "MAIL_CLOSED",
        statuses = { send = true } },
}

-- How many open places each status is the icon of, and how many places are open.
local atHand = {}
local openPlaces = 0
local history = { changes = 0, asked = 0 }

local function KindOf(place)
    return Enum.PlayerInteractionType and Enum.PlayerInteractionType[place.kind]
end

-- Whether the game itself has the toon at the place: true or false, nil where it cannot be
-- asked.
local function GameAt(place)
    local kind = KindOf(place)
    if C_PlayerInteractionManager and C_PlayerInteractionManager.IsInteractingWithNpcOfType and kind ~= nil then
        local word = C_PlayerInteractionManager.IsInteractingWithNpcOfType(kind)
        if word ~= nil then
            return word == true
        end
    end
    return nil
end

local function Set(place, open)
    if (place.open == true) == open then
        return
    end
    place.open = open
    openPlaces = openPlaces + (open and 1 or -1)
    history.changes = history.changes + 1
    for status in pairs(place.statuses) do
        local count = (atHand[status] or 0) + (open and 1 or -1)
        atHand[status] = count > 0 and count or nil
    end
    -- In a fight the buttons are asked for all the same: the queue draws nothing until its end.
    local core = CaerdonWardrobe
    if core and core.AskAgainShowing then
        history.asked = history.asked + (core:AskAgainShowing(place.statuses, true) or 0)
    end
end

-- Whether a status's icon is the one the place the toon is at is for.
function Place:IsFor(status)
    return status ~= nil and atHand[status] ~= nil
end

-- Whether the toon is at any of the places.
function Place:IsOpen()
    return openPlaces > 0
end

-- For the export: where the toon is, in words, and what came of it this session.
--   open     the places' names
--   changes  how often a place opened or closed
--   asked    how many buttons were asked for again for that
function Place:Describe()
    local open = {}
    for _, place in ipairs(PLACES) do
        if place.open then
            open[#open + 1] = place.name
        end
    end
    return { open = open, changes = history.changes, asked = history.asked }
end

local EVENTS = {}
for _, place in ipairs(PLACES) do
    EVENTS[place.shown] = function() Set(place, true) end
    EVENTS[place.closed] = function() Set(place, false) end
end

local function OfKind(kind)
    if kind ~= nil then
        for _, place in ipairs(PLACES) do
            if KindOf(place) == kind then
                return place
            end
        end
    end
    return nil
end

function EVENTS.PLAYER_INTERACTION_MANAGER_FRAME_SHOW(kind)
    local place = OfKind(kind)
    if place then
        Set(place, true)
    end
end

function EVENTS.PLAYER_INTERACTION_MANAGER_FRAME_HIDE(kind)
    local place = OfKind(kind)
    if place then
        Set(place, false)
    end
end

-- A loading screen ends what the toon was at, and its closing word may not have come: the
-- game is asked, and a place it says the toon is not at is closed.
function EVENTS.PLAYER_ENTERING_WORLD()
    for _, place in ipairs(PLACES) do
        if place.open and GameAt(place) == false then
            Set(place, false)
        end
    end
end

local listener = CreateFrame("Frame")
for event in pairs(EVENTS) do
    listener:RegisterEvent(event)
end
listener:SetScript("OnEvent", function(_, event, ...)
    EVENTS[event](...)
end)
