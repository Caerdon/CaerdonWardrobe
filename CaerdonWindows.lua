local ADDON_NAME, NS = ...

-- The addon's own windows (the sell list, the mail list, the window to drop items on): where
-- one stands when the player has not put it somewhere, and whose look it has.
--
-- By itself a window is the game's template, and one that belongs to a window of the game's
-- (the sell list to the vendor's, the mail list to the mailbox) stands beside that one. An
-- interface addon that has windows of its own in the game's place says two things here, through
-- its integration:
--   * a host: which window stands where the game's would (`SetHostFinder`). The addon's window
--     is then hung on that one, flush with its top and as tall as it is, on the side the
--     screen has room on, and follows it as it moves and as it changes its height.
--   * a look: how a window and its pieces are dressed (`SetLook`), for the windows made before
--     it came and after.
-- With neither, nothing here differs from the game's.
local Windows = {}
NS.Windows = Windows

-- Between the game's window and this addon's, and how far below its top.
local GAME_GAP = 12
-- How near its own place a window has to be let go to stand there by itself again.
local SNAP = 32
-- A window hung on a host is as tall as the host, within these.
local MIN_HEIGHT, MAX_HEIGHT = 300, 760

local added = {}     -- [index] = { frame = , kind = }
local parts = {}     -- [index] = { part = , frame = }: the pieces made after their window
local look, hostFinder

local function Contained(func, ...)
    return xpcall(func, geterrorhandler(), ...)
end

local function DressWindow(entry)
    if look and type(look.Window) == "function" then
        Contained(look.Window, entry.frame, entry.kind)
    end
end

local function DressPart(entry)
    if look and type(look.Part) == "function" then
        Contained(look.Part, entry.part, entry.frame)
    end
end

-- A window of this addon's, as it is built. `kind`: "sell", "mail" or "items".
function Windows:Add(frame, kind)
    local entry = { frame = frame, kind = kind }
    added[#added + 1] = entry
    DressWindow(entry)
end

-- A piece of a window that is made after it (a row of its list).
function Windows:AddPart(part, frame)
    local entry = { part = part, frame = frame }
    parts[#parts + 1] = entry
    DressPart(entry)
end

-- How windows are dressed from now on: { Window = function(frame, kind), Part =
-- function(part, frame) }, each called once for a frame, for those made before as well.
function Windows:SetLook(given)
    look = given
    for _, entry in ipairs(added) do
        DressWindow(entry)
    end
    for _, entry in ipairs(parts) do
        DressPart(entry)
    end
end

function Windows:HasLook()
    return look ~= nil
end

-- Which window stands in the place of the game's: function(kind) -> that window and the gap
-- to leave beside it, while it is on screen or about to be (it opens a moment after the game's
-- window would; a window hung on it then does not stand somewhere else first).
function Windows:SetHostFinder(finder)
    hostFinder = finder
end

-- The host, the gap, and whether the host is on screen now.
function Windows:GetHost(kind)
    if not hostFinder then
        return nil
    end
    local ok, host, gap = Contained(hostFinder, kind)
    if ok and type(host) == "table" and type(host.IsVisible) == "function" then
        return host, type(gap) == "number" and gap or GAME_GAP, host:IsVisible() == true
    end
    return nil
end

-- A window of the game's that the player sees: one that an interface addon holds aside for a
-- window of its own is shown too, see-through or shrunk to nothing.
local function IsOnScreen(window)
    if type(window) ~= "table" or type(window.IsVisible) ~= "function" or not window:IsVisible() then
        return false
    end
    local alpha = type(window.GetEffectiveAlpha) == "function" and window:GetEffectiveAlpha() or 1
    local scale = type(window.GetEffectiveScale) == "function" and window:GetEffectiveScale() or 1
    return alpha > 0.01 and scale > 0.01
end

local function FirstOnScreen(...)
    for index = 1, select("#", ...) do
        local window = select(index, ...)
        if IsOnScreen(window) then
            return window
        end
    end
    return nil
end

-- Whether the screen has room for the window on the host's right.
local function HasRoomOnRight(frame, host, gap)
    local right, left = host:GetRight(), host:GetLeft()
    local hostScale, scale = host:GetEffectiveScale(), frame:GetEffectiveScale()
    local screen = GetScreenWidth() * UIParent:GetEffectiveScale()
    if type(right) ~= "number" or type(left) ~= "number" then
        return true
    end
    local needed = (gap + frame:GetWidth()) * scale
    if right * hostScale + needed <= screen then
        return true
    end
    -- No room on the right: the left where that has it, else the right all the same.
    return left * hostScale - needed < 0
end

-- The height that makes the window as tall as its host.
local function HeightBeside(frame, host)
    local height = host:GetHeight()
    if type(height) ~= "number" or height <= 0 then
        return nil
    end
    height = height * host:GetEffectiveScale() / frame:GetEffectiveScale()
    return math.max(MIN_HEIGHT, math.min(MAX_HEIGHT, height))
end

-- Puts a window where it stands by itself: on its host where there is one, else beside the
-- first of the game's windows that is on screen (`gameWindows`, a function that returns them),
-- else left of the middle. `ownHeight` is the height it has away from a host; `withoutHost`
-- leaves the host out (it did not come). Returns what it stands beside: the host, the game's
-- window, or nothing.
function Windows:PlaceBeside(frame, kind, gameWindows, ownHeight, withoutHost)
    frame:ClearAllPoints()
    local host, gap
    if not withoutHost then
        host, gap = self:GetHost(kind)
    end
    if host then
        if HasRoomOnRight(frame, host, gap) then
            frame:SetPoint("TOPLEFT", host, "TOPRIGHT", gap, 0)
        else
            frame:SetPoint("TOPRIGHT", host, "TOPLEFT", -gap, 0)
        end
        frame:SetHeight(HeightBeside(frame, host) or ownHeight)
        return host
    end
    frame:SetHeight(ownHeight)
    local window = gameWindows and FirstOnScreen(gameWindows()) or nil
    if window then
        frame:SetPoint("TOPLEFT", window, "TOPRIGHT", GAME_GAP, -GAME_GAP)
        return window
    end
    frame:SetPoint("CENTER", UIParent, "CENTER", -120, 60)
    return nil
end

-- While a window that stands by itself is on screen: it is placed again when its host comes,
-- goes or changes its height (a host grows and shrinks with its pages). A host that is about
-- to open and has not after HOST_WAIT is not coming: the window then stands as it would
-- without one. `place(withoutHost)` places it (PlaceBeside); `isOwn()` is true while the
-- player's own place holds, and the window is left alone.
local HOST_WAIT = 0.5

function Windows:Follow(frame, kind, place, isOwn)
    local watcher = CreateFrame("Frame", nil, frame)
    local beside, height, waited, givenUp
    local function Look()
        local host, _, visible = self:GetHost(kind)
        return host, host and host:GetHeight() or nil, visible
    end
    watcher:SetScript("OnShow", function()
        beside, height = Look()
        waited, givenUp = 0, beside == nil
    end)
    watcher:SetScript("OnUpdate", function(_, elapsed)
        if isOwn() then
            return
        end
        local nowBeside, nowHeight, visible = Look()
        if nowBeside and not visible then
            waited = (waited or 0) + (elapsed or 0)
            if waited >= HOST_WAIT then
                nowBeside, nowHeight = nil, nil
            end
        else
            waited = 0
        end
        local without = nowBeside == nil
        if nowBeside ~= beside or nowHeight ~= height or without ~= givenUp then
            beside, height, givenUp = nowBeside, nowHeight, without
            place(without)
        end
    end)
    return watcher
end

-- The player let go of a window they dragged. Where that is close to its own place beside a
-- window (`place()`, as for Follow), it is put there and stands by itself again: true. Else
-- it stays where it was let go.
function Windows:SnapsBack(frame, place)
    local point, _, relativePoint, x, y = frame:GetPoint(1)
    local left, top = frame:GetLeft(), frame:GetTop()
    local height = frame:GetHeight()
    local beside = place()
    local ownLeft, ownTop = frame:GetLeft(), frame:GetTop()
    if beside and type(left) == "number" and type(top) == "number" and type(ownLeft) == "number" and
        type(ownTop) == "number" and math.abs(left - ownLeft) <= SNAP and math.abs(top - ownTop) <= SNAP then
        return true
    end
    frame:ClearAllPoints()
    frame:SetHeight(height)
    if type(point) == "string" and type(x) == "number" and type(y) == "number" then
        frame:SetPoint(point, UIParent, type(relativePoint) == "string" and relativePoint or point, x, y)
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", -120, 60)
    end
    return false
end

-- For the Debug Frame export.
function Windows:Describe()
    local kinds = {}
    for index, entry in ipairs(added) do
        kinds[index] = entry.kind
    end
    return { windows = kinds, parts = #parts, look = look ~= nil, hostFinder = hostFinder ~= nil }
end
